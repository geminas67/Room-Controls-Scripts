--[[
  ipTVControls - Q-SYS Control Script
  Author: (site original); refactor Nikolas Smith
  Date: 2026-12-08
  Version: 3.0
  Firmware Req: (see design)

  Club IPTV channel keypad, lookup, wall-TV HDMI/IPTV source, UCI feedback.
  Text Controller uses named controls; momentary inputs/outputs are Trigger type.

]]--

-------------------[ Configuration ]-------------------

numTVInput = { IPTV = "153", HDMI = "154" }
idWallTV = { CWL = true, CWR = true }
lenChMax = 2
lookupNaC = "NaC"
timerQuery, timerNaC = 0.1, 1.0

-------------------[ Constant Tables ]-------------------

chanByTV = {
  CWL = { "", "", "IPTV" },
  CWR = { "", "", "IPTV" },
  CBL = { "", "" },
  CBR = { "", "" },
}

-------------------[ Constants ]-------------------

stateDebug = true
roomName = "[ipTV Controls]"
destIPTV = "Tuner"
chanBuffer = ""
udpProtocol = "udp://"
portSuffix = ":2005"
tvCurrent = ""

-------------------[ Functions ]-------------------

-------------------[ Setup ]-------------------

function debugMsg(str)
  if stateDebug then print(roomName .. " " .. str) end
end

function bindTrig(ctl, fn, label)
  if not ctl then
    debugMsg("bindTrig: missing " .. tostring(label))
    return
  end
  ctl.EventHandler = function()
    fn()
  end
end

function pulseTrig(ctl, label)
  if not ctl then
    debugMsg("pulseTrig: missing " .. tostring(label))
    return
  end
  ctl:Trigger()
end

function pulseTrigAfter(ctl, delay, label)
  Timer.CallAfter(function() pulseTrig(ctl, label) end, delay)
end

function bindPadDigits()
  for d = 0, 9 do
    local digit = tostring(d)
    bindTrig(Controls["btnPad " .. d], function()
      if #chanBuffer < lenChMax then setChanBuffer(chanBuffer .. digit) end
    end, "btnPad " .. d)
  end
end

function setChanBuffer(str)
  chanBuffer = str
  Controls['txtChanBuffer'].String = chanBuffer
end

function submitLookup(keyType, value)
  destIPTV = keyType == "Breakaway" and "Breakaway" or destIPTV
  Controls['txtQueryKey'].String = (keyType == "Breakaway") and "Name" or keyType
  Controls['txtQueryValue'].String = value
  debugMsg(string.format(
    "lookup request dest=%s queryKey=%s queryValue=%s tv=%s",
    destIPTV, Controls['txtQueryKey'].String, value, tvCurrent
  ))
  pulseTrigAfter(Controls.pulseQueryReq, timerQuery, "pulseQueryReq")
end

function refreshTvDisplay()
  local row = chanByTV[tvCurrent]
  if not row then return end
  Controls['txtChanBuffer'].String = ""
  Controls['txtClubChan'].String = row[1] .. " - " .. row[2]
  local src = row[3]
  if src == "IPTV" then pulseTrig(Controls['fbITPV'], "fbITPV")
  elseif src == "HDMI" then pulseTrig(Controls.fbHDMI, "fbHDMI") end
end

function selectWallSource(source)
  local row = chanByTV[tvCurrent]
  if not row then
    debugMsg("selectWallSource: unknown tvCurrent=" .. tostring(tvCurrent))
    return
  end
  if not idWallTV[tvCurrent] then
    debugMsg("selectWallSource: " .. tvCurrent .. " is not a wall TV; ignore " .. source)
    return
  end
  if row[3] == source then
    debugMsg(string.format("selectWallSource: %s already on %s", tvCurrent, source))
    return
  end
  debugMsg(string.format(
    "selectWallSource: %s %s -> %s (SelectTVInput %s)",
    tvCurrent, row[3], source, numTVInput[source]
  ))
  row[3] = source
  Controls['txtIPTVChan'].String = numTVInput[source]
  Controls['txtIPTVMethod'].String = "SelectTVInput"
  pulseTrig(Controls['pulseChanEnter'], "pulseChanEnter")
end

function onLookupGood()
  debugMsg("lookup good pulse (dest=" .. destIPTV .. ", tv=" .. tvCurrent .. ")")
  if Controls['lookpupCh'].String == lookupNaC then
    debugMsg("lookup result: channel not available (NaC)")
    Controls['txtChanBuffer'].String = "Not Available"
    Timer.CallAfter(function() setChanBuffer("") end, timerNaC)
    return
  end
  local num = Controls['lookpupCh'].String
  local name = Controls['lookupName'].String
  local row = chanByTV[tvCurrent]
  debugMsg(string.format("lookup result: chan=%s name=%s addr=%s", num, name, Controls.lookupAddr.String))
  if destIPTV == "Tuner" then
    if row then
      debugMsg(string.format("tuner SelectChannel: tv=%s -> %s - %s", tvCurrent, num, name))
      row[1], row[2] = num, name
    else
      debugMsg("lookup tuner path: no chanByTV row for tv=" .. tostring(tvCurrent) .. "; still sending tune")
    end
    Controls['txtChanBuffer'].String = ""
    Controls['txtIPTVMethod'].String = "SelectChannel" --Set method
    Controls['txtIPTVChan'].String = num
    Controls['txtClubChan'].String = num .. " - " .. name
    pulseTrig(Controls['pulseChanEnter'], "pulseChanEnter") --Send the real Enter Command to IPTV Controller
  else
    debugMsg(string.format("breakaway feedback: %s - %s", num, name))
    --[[Controls['txtMulticast'].String = udpProtocol..Controls.lookupAddr.String..portSuffix]]
    Controls['txtBreakawayFb'].String = num .. " - " .. name
    Controls['txtIPTVMethod'].String = "Breakaway"
    Controls['txtIPTVChan'].String = num
    pulseTrig(Controls['pulseChanEnter'], "pulseChanEnter")
  end
end

-------------------[ Event Handlers ]-------------------

bindTrig(Controls['btnBackspace'], function()
  local n = #chanBuffer
  setChanBuffer(n > 1 and string.sub(chanBuffer, 1, n - 1) or "")
end, "btnBackspace")

bindTrig(Controls['btnClear'], function() setChanBuffer("") end, "btnClear")

bindTrig(Controls['btnEnter'], function()
  destIPTV = "Tuner"
  if chanBuffer == "" then
    submitLookup("Name", Controls.txtChanList.String)
  else
    submitLookup("Chan", chanBuffer)
  end
  setChanBuffer("")
end, "btnEnter")

bindTrig(Controls['btnChUp'], function()
  Controls['txtIPTVMethod'].String = "ChannelUp"
  pulseTrig(Controls['pulseChanEnter'], "pulseChanEnter")
end, "btnChUp")

bindTrig(Controls['btnChDn'], function()
  Controls['txtIPTVMethod'].String = "ChannelDown"
  pulseTrig(Controls['pulseChanEnter'], "pulseChanEnter")
end, "btnChDn")

Controls['txtTvCurrent'].EventHandler = function(ctl)
  debugMsg("tvCurrent: " .. tostring(tvCurrent) .. " -> " .. ctl.String)
  tvCurrent = ctl.String
  refreshTvDisplay()
end

bindTrig(Controls['btnTVIPTV'], function() selectWallSource("IPTV") end, "btnTVIPTV")
bindTrig(Controls['btnTVHDMI'], function() selectWallSource("HDMI") end, "btnTVHDMI")

Controls['txtClubBreakaway'].EventHandler = function(ctl)
  destIPTV = "Breakaway"
  debugMsg("breakaway channel name=" .. ctl.String)
  submitLookup("Breakaway", ctl.String)
end

bindTrig(Controls['pinLookupGood'], onLookupGood, "pinLookupGood")

Controls['valSnapshotPower'].EventHandler = function(ctl)
  if ctl.Value ~= 1 then
    debugMsg("power snapshot (Value=" .. tostring(ctl.Value) .. "): reset CWL/CWR source to IPTV")
    chanByTV.CWL[3], chanByTV.CWR[3] = "IPTV", "IPTV"
    pulseTrig(Controls['fbITPV'], "fbITPV")
  end
end

-------------------[ Always Run ]-------------------

function funcInit()
  bindPadDigits()
  tvCurrent = Controls['txtTvCurrent'].String
  debugMsg("init tvCurrent=" .. tostring(tvCurrent))
  setChanBuffer("")
  Controls['txtClubChan'].String = ""
  Controls['txtIPTVMethod'].String = ""
  Controls['txtIPTVChan'].String = ""
  Controls['txtQueryKey'].String = ""
  Controls['txtQueryValue'].String = ""
  Controls['txtMulticast'].String = ""
  Controls['txtBreakawayFb'].String = ""
  Controls['setMSR'].Boolean = true
end

funcInit()