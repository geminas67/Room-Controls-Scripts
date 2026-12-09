--[[
  ipTVControls - Q-SYS Control Script
  Author: (site original); refactor Nikolas Smith
  Date: 2026-12-08
  Version: 2.1
  Firmware Req: (see design)

  Club IPTV channel keypad, lookup, wall-TV HDMI/IPTV source, UCI feedback.

]]--

-------------------[ Configuration ]-------------------

-- Wired pin indices (rename in schematic later → drop this table)
In = {
  backspace     = 1, -- backspace
  clear         = 2, -- clear
  enter         = 3, -- enter (Pads: named Controls["Pad 0"] .. ["Pad 9"], not numbered inputs)
  chanList      = 14, -- channel list
  chanUp        = 15, -- channel up
  chanDn        = 16, -- channel down
  tvCurrent     = 17, -- current TV
  tvIptv        = 18, -- IPTV TV
  tvHdmi        = 19, -- HDMI TV
  breakaway     = 20, -- breakaway input index
  lookupChan    = 21, -- lookup channel
  lookupName    = 22, -- lookup name
  lookupAddr    = 23, -- lookup address
  lookupGood    = 24, -- lookup good
  power         = 25, -- power
}

Out = {
  chanBuffer    = 1, -- channel buffer
  chanEnter     = 2, -- channel enter
  clubChan      = 3, -- club channel
  fbIptv        = 4, -- IPTV feedback
  fbHdmi        = 5, -- HDMI feedback
  iptvMethod    = 6, -- IPTV method
  iptvChan      = 7, -- IPTV channel
  queryKey      = 8, -- query key
  queryValue    = 9, -- query value
  queryRequest  = 10, -- query request
  mcast         = 11, -- multicast
  breakawayFb   = 12, -- breakaway feedback
}

tvInputNum = { IPTV = "153", HDMI = "154" }
wallTvIds = { CWL = true, CWR = true }
maxChanBufferLen = 2
lookupNaC = "NaC"
timerQuery, timerEnter, timerFb, timerNaC = 0.1, 0.2, 0.2, 1.0

-------------------[ Constant Tables ]-------------------

chanByTv = {
  CWL = { "", "", "IPTV" },
  CWR = { "", "", "IPTV" },
  CBL = { "", "" },
  CBR = { "", "" },
}

-------------------[ Constants ]-------------------

stateDebug = true
roomName = "[ipTV Controls]"
IPTVCmdDest = "Tuner"
chanBuffer = ""
udpProtocol = "udp://"
portSuffix = ":2005"
tvCurrent = ""

-------------------[ Functions ]-------------------

-------------------[ Setup ]-------------------

function debugMsg(str)
  if stateDebug then print(roomName .. " " .. str) end
end

function bindPress(ctlOrInputIdx, fn)
  local ctl = type(ctlOrInputIdx) == "number" and Controls.Inputs[ctlOrInputIdx] or ctlOrInputIdx
  ctl.EventHandler = function(c)
    if c.Boolean then fn(c) end
  end
end

function bindPadDigits()
  for d = 0, 9 do
    local digit = tostring(d)
    local pad = Controls["Pad " .. d]
    if not pad then
      debugMsg("bindPadDigits: missing control Pad " .. d)
    else
      bindPress(pad, function()
        if #chanBuffer < maxChanBufferLen then setChanBuffer(chanBuffer .. digit) end
      end)
    end
  end
end

function pulseOut(outIdx, delay)
  Controls.Outputs[outIdx].Boolean = true
  Timer.CallAfter(function() Controls.Outputs[outIdx].Boolean = false end, delay)
end

function setChanBuffer(s)
  chanBuffer = s
  Controls.Outputs[Out.chanBuffer].String = chanBuffer
end

function submitLookup(keyType, value)
  IPTVCmdDest = keyType == "Breakaway" and "Breakaway" or IPTVCmdDest
  Controls.Outputs[Out.queryKey].String = (keyType == "Breakaway") and "Name" or keyType
  Controls.Outputs[Out.queryValue].String = value
  debugMsg(string.format(
    "lookup request dest=%s queryKey=%s queryValue=%s tv=%s",
    IPTVCmdDest, Controls.Outputs[Out.queryKey].String, value, tvCurrent
  ))
  Timer.CallAfter(function() pulseOut(Out.queryRequest, timerQuery) end, timerQuery)
end

function refreshTvDisplay()
  local row = chanByTv[tvCurrent]
  if not row then return end
  Controls.Outputs[Out.chanBuffer].String = ""
  Controls.Outputs[Out.clubChan].String = row[1] .. " - " .. row[2]
  local src = row[3]
  if src == "IPTV" then pulseOut(Out.fbIptv, timerFb)
  elseif src == "HDMI" then pulseOut(Out.fbHdmi, timerFb) end
end

function selectWallSource(source)
  local row = chanByTv[tvCurrent]
  if not row then
    debugMsg("selectWallSource: unknown tvCurrent=" .. tostring(tvCurrent))
    return
  end
  if not wallTvIds[tvCurrent] then
    debugMsg("selectWallSource: " .. tvCurrent .. " is not a wall TV; ignore " .. source)
    return
  end
  if row[3] == source then
    debugMsg(string.format("selectWallSource: %s already on %s", tvCurrent, source))
    return
  end
  debugMsg(string.format(
    "selectWallSource: %s %s -> %s (SelectTVInput %s)",
    tvCurrent, row[3], source, tvInputNum[source]
  ))
  row[3] = source
  Controls.Outputs[Out.iptvChan].String = tvInputNum[source]
  Controls.Outputs[Out.iptvMethod].String = "SelectTVInput"
  pulseOut(Out.chanEnter, timerEnter)
end

function onLookupGood()
  debugMsg("lookup good pulse (dest=" .. IPTVCmdDest .. ", tv=" .. tvCurrent .. ")")
  if Controls.Inputs[In.lookupChan].String == lookupNaC then
    debugMsg("lookup result: channel not available (NaC)")
    Controls.Outputs[Out.chanBuffer].String = "Not Available"
    Timer.CallAfter(function() setChanBuffer("") end, timerNaC)
    return
  end
  local num = Controls.Inputs[In.lookupChan].String
  local name = Controls.Inputs[In.lookupName].String
  local row = chanByTv[tvCurrent]
  debugMsg(string.format("lookup result: chan=%s name=%s addr=%s", num, name, Controls.Inputs[In.lookupAddr].String))
  if IPTVCmdDest == "Tuner" then
    if row then
      debugMsg(string.format("tuner SelectChannel: tv=%s -> %s - %s", tvCurrent, num, name))
      row[1], row[2] = num, name
    else
      debugMsg("lookup tuner path: no chanByTv row for tv=" .. tostring(tvCurrent) .. "; still sending tune")
    end
    Controls.Outputs[Out.chanBuffer].String = ""
    Controls.Outputs[Out.iptvMethod].String = "SelectChannel"
    Controls.Outputs[Out.iptvChan].String = num
    Controls.Outputs[Out.clubChan].String = num .. " - " .. name
    Controls.Outputs[Out.chanEnter].Boolean = true
    pulseOut(Out.chanEnter, timerEnter)
  else
    debugMsg(string.format("breakaway feedback: %s - %s", num, name))
    --[[Controls.Outputs[Out.mcast].String = udpProtocol..Controls.Inputs[In.lookupAddr].String..portSuffix]]
    Controls.Outputs[Out.breakawayFb].String = num .. " - " .. name
    Controls.Outputs[Out.iptvMethod].String = "Breakaway"
    Controls.Outputs[Out.iptvChan].String = num
    Controls.Outputs[Out.chanEnter].Boolean = true
  end
end

-------------------[ Event Handlers ]-------------------

bindPress(In.backspace, function()
  local n = #chanBuffer
  setChanBuffer(n > 1 and string.sub(chanBuffer, 1, n - 1) or "")
end)
bindPress(In.clear, function() setChanBuffer("") end)
bindPress(In.enter, function()
  IPTVCmdDest = "Tuner"
  if chanBuffer == "" then
    submitLookup("Name", Controls.Inputs[In.chanList].String)
  else
    submitLookup("Chan", chanBuffer)
  end
  setChanBuffer("")
end)

bindPress(In.chanUp, function()
  Controls.Outputs[Out.iptvMethod].String = "ChannelUp"
  pulseOut(Out.chanEnter, timerEnter)
end)
bindPress(In.chanDn, function()
  Controls.Outputs[Out.iptvMethod].String = "ChannelDown"
  pulseOut(Out.chanEnter, timerEnter)
end)

Controls.Inputs[In.tvCurrent].EventHandler = function(c)
  debugMsg("tvCurrent: " .. tostring(tvCurrent) .. " -> " .. c.String)
  tvCurrent = c.String
  refreshTvDisplay()
end

bindPress(In.tvIptv, function() selectWallSource("IPTV") end)
bindPress(In.tvHdmi, function() selectWallSource("HDMI") end)

Controls.Inputs[In.breakaway].EventHandler = function(c)
  IPTVCmdDest = "Breakaway"
  debugMsg("breakaway channel name=" .. c.String)
  submitLookup("Breakaway", c.String)
end

bindPress(In.lookupGood, onLookupGood)

Controls.Inputs[In.power].EventHandler = function(c)
  if c.Value ~= 1 then
    debugMsg("power snapshot (Value=" .. tostring(c.Value) .. "): reset CWL/CWR source to IPTV")
    chanByTv.CWL[3], chanByTv.CWR[3] = "IPTV", "IPTV"
    Controls.Outputs[Out.fbIptv].Boolean = true
  end
end

-------------------[ Always Run ]-------------------

function funcInit()
  bindPadDigits()
  tvCurrent = Controls.Inputs[In.tvCurrent].String
  debugMsg("init tvCurrent=" .. tostring(tvCurrent))
  setChanBuffer("")
  Controls.Outputs[Out.chanEnter].Boolean = false
  Controls.Outputs[Out.clubChan].String = ""
  Controls.Outputs[Out.fbIptv].String = Controls.Inputs[In.tvIptv].String
  Controls.Outputs[Out.fbHdmi].String = Controls.Inputs[In.tvHdmi].String
  Controls.Outputs[Out.iptvMethod].String = ""
  Controls.Outputs[Out.iptvChan].String = ""
  Controls.Outputs[Out.queryKey].String = ""
  Controls.Outputs[Out.queryValue].String = ""
  Controls.Outputs[Out.queryRequest].Boolean = false
  Controls.Outputs[Out.mcast].String = ""
  Controls.Outputs[Out.breakawayFb].String = ""
  Controls.Outputs[Out.breakawayFb].Boolean = true
end

funcInit()