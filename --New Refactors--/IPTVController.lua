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

numTVInput = { IPTV = "153", HDMI = "154" } -- table of TV input numbers by source
idWallTV = { CWL = true, CWR = true }       -- table of wall TV booleans by name
lenChMax = 2                                -- maximum channel number length
lookupNaC = "NaC"                           -- not available channel name
timerQuery, timerNaC = 0.1, 1.0             -- timer delays for lookup and not available flashes

-------------------[ Constant Tables ]-------------------

chanByTV = { -- table of channel information by TV (CWL/CWR)
  CWL = { "", "", "IPTV" },
  CWR = { "", "", "IPTV" },
  CBL = { "", "" },
  CBR = { "", "" },
}

-------------------[ Constants ]-------------------

stateDebug = true               --True or False to enable debugging
roomName = "[ipTV Controls]"    --Room name for debugging
destIPTV = "Tuner"              --Tuner or Breakaway
chanBuffer = ""                 --Buffer for the channel number to be entered
udpProtocol = "udp://"          --UDP protocol
portSuffix = ":2005"            --Port suffix
tvCurrent = ""                  --Current TV selected from the ListBox

-------------------[ Functions ]-------------------

-------------------[ Setup ]-------------------

function debugMsg(str) -- print roomName-prefixed message to console when stateDebug is true
  if stateDebug then print(roomName .. " " .. str) end
end

function validateControls() -- ensure required script controls and btnPad array (1..9) exist
  local missing = {}
  for _, name in ipairs({
    "btnPad 0", -- zero key is separate; btnPad 1..9 are the array
    "btnBackspace", "btnClear", "btnEnter", "btnChUp", "btnChDn",
    "btnTVIPTV", "btnTVHDMI", "pinLookupGood",
    "txtChanBuffer", "txtChanList", "txtClubChan", "txtClubBreakaway",
    "txtQueryKey", "txtQueryValue", "txtIPTVMethod", "txtIPTVChan",
    "txtTvCurrent", "txtMulticast", "txtBreakawayFb",
    "lookpupCh", "lookupName", "lookupAddr",
    "pulseQueryReq", "pulseChanEnter", "fbIPTV", "fbHDMI",
    "valSnapshotPower", "setMSR",
  }) do
    if not Controls[name] then table.insert(missing, name) end
  end
  for d = 1, 9 do
    local padName = "btnPad " .. d
    if not Controls[padName] then table.insert(missing, padName) end
  end
  if #missing == 0 then return true end
  print("ERROR: " .. roomName .. " validation failed - Missing required controls:")
  for _, name in ipairs(missing) do print("  - " .. name) end
  return false
end

function bindPadDigits() -- wire btnPad 0 (standalone) and btnPad 1..9 (array) to append digits
  Controls['btnPad 0'].EventHandler = function()
    if #chanBuffer < lenChMax then setChanBuffer(chanBuffer .. "0") end
  end
  for d = 1, 9 do
    local digit = tostring(d)
    Controls["btnPad " .. d].EventHandler = function()
      if #chanBuffer < lenChMax then setChanBuffer(chanBuffer .. digit) end
    end
  end
end

function setChanBuffer(str) -- update chanBuffer state and mirror it to txtChanBuffer
  chanBuffer = str
  Controls['txtChanBuffer'].String = chanBuffer
end

function submitLookup(keyType, value) -- set txtQueryKey/txtQueryValue (Breakaway -> Name + destIPTV) and pulse pulseQueryReq after timerQuery
  destIPTV = keyType == "Breakaway" and "Breakaway" or destIPTV
  Controls['txtQueryKey'].String = (keyType == "Breakaway") and "Name" or keyType
  Controls['txtQueryValue'].String = value
  debugMsg(string.format(
    "lookup request dest=%s queryKey=%s queryValue=%s tv=%s",
    destIPTV, Controls['txtQueryKey'].String, value, tvCurrent
  ))
  Timer.CallAfter(function() Controls["pulseQueryReq"]:Trigger() end, timerQuery)
end

function refreshTvDisplay() -- clear txtChanBuffer, sync txtClubChan, and pulse fbIPTV/fbHDMI for tvCurrent from chanByTV
  local row = chanByTV[tvCurrent]
  if not row then return end
  Controls['txtChanBuffer'].String = ""
  Controls['txtClubChan'].String = row[1] .. " - " .. row[2]
  local src = row[3] -- source of the TV
  if src == "IPTV" then Controls["fbIPTV"]:Trigger()
  elseif src == "HDMI" then Controls["fbHDMI"]:Trigger() end
end

function selWallSource(source) -- switch wall TV (CWL/CWR) input to IPTV/HDMI via SelectTVInput + pulseChanEnter; ignore non-wall TVs or no-op
  local row = chanByTV[tvCurrent]
  if not row then
    debugMsg("selWallSource: unknown tvCurrent=" .. tostring(tvCurrent))
    return
  end
  if not idWallTV[tvCurrent] then
    debugMsg("selWallSource: " .. tvCurrent .. " is not a wall TV; ignore " .. source)
    return
  end
  if row[3] == source then
    debugMsg(string.format("selWallSource: %s already on %s", tvCurrent, source))
    return
  end
  debugMsg(string.format(
  "selWallSource: %s %s -> %s (SelectTVInput %s)",
    tvCurrent, row[3], source, numTVInput[source]
  ))
  row[3] = source
  Controls['txtIPTVChan'].String = numTVInput[source]
  Controls['txtIPTVMethod'].String = "SelectTVInput"
  Controls["pulseChanEnter"]:Trigger()
end

function onLookupGood() -- handle lookup result: flash "Not Available" on NaC; else update chanByTV/feedback and send SelectChannel or Breakaway
  debugMsg("lookup good pulse (dest=" .. destIPTV .. ", tv=" .. tvCurrent .. ")")
  if Controls['lookpupCh'].String == lookupNaC then -- if the lookup result is not available, set the channel buffer to "Not Available" and flash it
    debugMsg("lookup result: channel not available (NaC)")
    Controls['txtChanBuffer'].String = "Not Available"
    Timer.CallAfter(function() setChanBuffer("") end, timerNaC) -- clear the channel buffer after the timerNaC delay
    return
  end
  local num = Controls['lookpupCh'].String -- get the channel number from the lookup result
  local name = Controls['lookupName'].String -- get the channel name from the lookup result
  local row = chanByTV[tvCurrent] -- get the channel information from the chanByTV table
  debugMsg(string.format("lookup result: chan=%s name=%s addr=%s", num, name, Controls['lookupAddr'].String))
  if destIPTV == "Tuner" then -- if the destination is Tuner, update the channel information and send the SelectChannel command
    if row then
      debugMsg(string.format("tuner SelectChannel: tv=%s -> %s - %s", tvCurrent, num, name))
      row[1], row[2] = num, name
    else
      debugMsg("lookup tuner path: no chanByTV row for tv=" .. tostring(tvCurrent) .. "; still sending tune")
    end
    Controls['txtChanBuffer'].String = ""
    Controls['txtIPTVMethod'].String = "SelectChannel" -- Set method to SelectChannel
    Controls['txtIPTVChan'].String = num -- Set the channel number to the lookup result
    Controls['txtClubChan'].String = num .. " - " .. name -- Set the club channel name to the lookup result
    Controls["pulseChanEnter"]:Trigger() -- Send the real Enter Command to IPTV Controller
  else
    debugMsg(string.format("breakaway feedback: %s - %s", num, name))
    --[[Controls['txtMulticast'].String = udpProtocol..Controls['lookupAddr'].String..portSuffix]]
    Controls['txtBreakawayFb'].String = num .. " - " .. name
    Controls['txtIPTVMethod'].String = "Breakaway"
    Controls['txtIPTVChan'].String = num
    Controls["pulseChanEnter"]:Trigger()
  end
end

-------------------[ Event Handlers ]-------------------

if not validateControls() then error(roomName .. " missing required controls (see list above)") end

Controls['btnBackspace'].EventHandler = function() -- remove last character from chanBuffer
  local n = #chanBuffer
  setChanBuffer(n > 1 and string.sub(chanBuffer, 1, n - 1) or "")
end

Controls['btnClear'].EventHandler = function()
  setChanBuffer("")
end

Controls['btnEnter'].EventHandler = function() -- lookup buffered channel number, or txtChanList name if buffer is empty
  destIPTV = "Tuner"
  if chanBuffer == "" then
    submitLookup("Name", Controls['txtChanList'].String)
  else
    submitLookup("Chan", chanBuffer)
  end
  setChanBuffer("")
end

Controls['btnChUp'].EventHandler = function() -- send ChannelUp to IPTV controller
  Controls['txtIPTVMethod'].String = "ChannelUp"
  Controls["pulseChanEnter"]:Trigger()
end

Controls['btnChDn'].EventHandler = function() -- send ChannelDown to IPTV controller
  Controls['txtIPTVMethod'].String = "ChannelDown"
  Controls["pulseChanEnter"]:Trigger()
end

Controls['txtTvCurrent'].EventHandler = function(ctl) -- switch active TV and refresh UCI channel/source feedback
  debugMsg("tvCurrent: " .. tostring(tvCurrent) .. " -> " .. ctl.String)
  tvCurrent = ctl.String
  refreshTvDisplay()
end

Controls['btnTVIPTV'].EventHandler = function()
  selWallSource("IPTV")
end

Controls['btnTVHDMI'].EventHandler = function()
  selWallSource("HDMI")
end

Controls['txtClubBreakaway'].EventHandler = function(ctl) -- query breakaway audio channel by name
  destIPTV = "Breakaway"
  debugMsg("breakaway channel name=" .. ctl.String)
  submitLookup("Breakaway", ctl.String)
end

Controls['pinLookupGood'].EventHandler = function()
  onLookupGood()
end

Controls['valSnapshotPower'].EventHandler = function(ctl) -- on snapshot power change (~= 1), reset CWL/CWR source to IPTV and pulse fbIPTV
  if ctl.Value ~= 1 then
    debugMsg("power snapshot (Value=" .. tostring(ctl.Value) .. "): reset CWL/CWR source to IPTV")
    chanByTV.CWL[3], chanByTV.CWR[3] = "IPTV", "IPTV"
    Controls["fbIPTV"]:Trigger()
  end
end

-------------------[ Always Run ]-------------------

function funcInit() -- one-time: wire digit pads, read initial tvCurrent, clear text outputs, and enable MSR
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