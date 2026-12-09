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
chBuffer = ""
udpProtocol = "udp://"
portSuffix = ":2005"
tvCurrent = ""

-------------------[ Functions ]-------------------

-------------------[ Setup ]-------------------

function debugMsg(str)
  if stateDebug then print(roomName .. " " .. str) end
end

function bindTrigger(ctl, fn, label)
  if not ctl then
    debugMsg("bindTrigger: missing " .. tostring(label))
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
    bindTrigger(Controls["btnPad " .. d], function()
      if #chBuffer < lenChMax then setChanBuffer(chBuffer .. digit) end
    end, "btnPad " .. d)
  end
end

function setChanBuffer(s)
  chBuffer = s
  Controls.txtChanBuffer.String = chBuffer
end

function submitLookup(keyType, value)
  destIPTV = keyType == "Breakaway" and "Breakaway" or destIPTV
  Controls.txtQueryKey.String = (keyType == "Breakaway") and "Name" or keyType
  Controls.txtQueryValue.String = value
  debugMsg(string.format(
    "lookup request dest=%s queryKey=%s queryValue=%s tv=%s",
    destIPTV, Controls.txtQueryKey.String, value, tvCurrent
  ))
  pulseTrigAfter(Controls.pulseQueryReq, timerQuery, "pulseQueryReq")
end

function refreshTvDisplay()
  local row = chanByTV[tvCurrent]
  if not row then return end
  Controls.txtChanBuffer.String = ""
  Controls.txtClubChan.String = row[1] .. " - " .. row[2]
  local src = row[3]
  if src == "IPTV" then pulseTrig(Controls.trigFbIptv, "trigFbIptv")
  elseif src == "HDMI" then pulseTrig(Controls.trigFbHdmi, "trigFbHdmi") end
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
  Controls.txtIptvChan.String = numTVInput[source]
  Controls.txtIptvMethod.String = "SelectTVInput"
  pulseTrig(Controls.pulseChanEnter, "pulseChanEnter")
end

function onLookupGood()
  debugMsg("lookup good pulse (dest=" .. destIPTV .. ", tv=" .. tvCurrent .. ")")
  if Controls.lookpupCh.String == lookupNaC then
    debugMsg("lookup result: channel not available (NaC)")
    Controls.txtChanBuffer.String = "Not Available"
    Timer.CallAfter(function() setChanBuffer("") end, timerNaC)
    return
  end
  local num = Controls.lookpupCh.String
  local name = Controls.lookupName.String
  local row = chanByTV[tvCurrent]
  debugMsg(string.format("lookup result: chan=%s name=%s addr=%s", num, name, Controls.lookupAddr.String))
  if destIPTV == "Tuner" then
    if row then
      debugMsg(string.format("tuner SelectChannel: tv=%s -> %s - %s", tvCurrent, num, name))
      row[1], row[2] = num, name
    else
      debugMsg("lookup tuner path: no chanByTV row for tv=" .. tostring(tvCurrent) .. "; still sending tune")
    end
    Controls.txtChanBuffer.String = ""
    Controls.txtIptvMethod.String = "SelectChannel"
    Controls.txtIptvChan.String = num
    Controls.txtClubChan.String = num .. " - " .. name
    pulseTrig(Controls.pulseChanEnter, "pulseChanEnter")
  else
    debugMsg(string.format("breakaway feedback: %s - %s", num, name))
    --[[Controls.txtMcast.String = udpProtocol..Controls.lookupAddr.String..portSuffix]]
    Controls.txtBreakawayFb.String = num .. " - " .. name
    Controls.txtIptvMethod.String = "Breakaway"
    Controls.txtIptvChan.String = num
    pulseTrig(Controls.pulseChanEnter, "pulseChanEnter")
  end
end

-------------------[ Event Handlers ]-------------------

bindTrigger(Controls.btnBackspace, function()
  local n = #chBuffer
  setChanBuffer(n > 1 and string.sub(chBuffer, 1, n - 1) or "")
end, "btnBackspace")

bindTrigger(Controls.btnClear, function() setChanBuffer("") end, "btnClear")

bindTrigger(Controls.btnEnter, function()
  destIPTV = "Tuner"
  if chBuffer == "" then
    submitLookup("Name", Controls.txtChanList.String)
  else
    submitLookup("Chan", chBuffer)
  end
  setChanBuffer("")
end, "btnEnter")

bindTrigger(Controls.btnChUp, function()
  Controls.txtIptvMethod.String = "ChannelUp"
  pulseTrig(Controls.pulseChanEnter, "pulseChanEnter")
end, "btnChUp")

bindTrigger(Controls.btnChDn, function()
  Controls.txtIptvMethod.String = "ChannelDown"
  pulseTrig(Controls.pulseChanEnter, "pulseChanEnter")
end, "btnChDn")

Controls.txtTvCurrent.EventHandler = function(c)
  debugMsg("tvCurrent: " .. tostring(tvCurrent) .. " -> " .. c.String)
  tvCurrent = c.String
  refreshTvDisplay()
end

bindTrigger(Controls.btnTVIPTV, function() selectWallSource("IPTV") end, "btnTVIPTV")
bindTrigger(Controls.btnTVHDMI, function() selectWallSource("HDMI") end, "btnTVHDMI")

Controls.txtClubBreakaway.EventHandler = function(c)
  destIPTV = "Breakaway"
  debugMsg("breakaway channel name=" .. c.String)
  submitLookup("Breakaway", c.String)
end

bindTrigger(Controls.pinLookupGood, onLookupGood, "pinLookupGood")

Controls.valSnapshotPower.EventHandler = function(c)
  if c.Value ~= 1 then
    debugMsg("power snapshot (Value=" .. tostring(c.Value) .. "): reset CWL/CWR source to IPTV")
    chanByTV.CWL[3], chanByTV.CWR[3] = "IPTV", "IPTV"
    pulseTrig(Controls.trigFbIptv, "trigFbIptv")
  end
end

-------------------[ Always Run ]-------------------

function funcInit()
  bindPadDigits()
  tvCurrent = Controls.txtTvCurrent.String
  debugMsg("init tvCurrent=" .. tostring(tvCurrent))
  setChanBuffer("")
  Controls.txtClubChan.String = ""
  Controls.txtIptvMethod.String = ""
  Controls.txtIptvChan.String = ""
  Controls.txtQueryKey.String = ""
  Controls.txtQueryValue.String = ""
  Controls.txtMcast.String = ""
  Controls.txtBreakawayFb.String = ""
  if Controls.outMsrEnable then Controls.outMsrEnable.Boolean = true end
end

funcInit()