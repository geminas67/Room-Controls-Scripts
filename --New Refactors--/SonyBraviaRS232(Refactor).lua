--[[
  Sony Bravia RS232 — Q-SYS Text Controller (SerialPorts[1])
  Author: Nikolas Smith, Q-SYS
  Date: 2026-12-20
  Version: 2.0 (Refactor)
  Firmware Req: 10.0.0

  Direct RS-232C control for Sony BRAVIA Professional displays (no plugin).
  Command reference:
    https://pro-bravia.sony.net/remote-display-control/serial-control/command

  Display setup:
    Settings > Remotes & Accessories > RS232C control > Via serial port
    9600 8N1, no flow control. RS-232 power-on from standby needs Standby
    Enable sent while the display is ON (enableAutoStandby handles this).

  Required script controls: Enable, Baud Rate, Data Bits, Parity, Status.
  All other controls are optional — exact names are wired in Event Handlers.
]]--

-------------------[ Configuration ]-------------------

intervalPoll        = 2
timeoutResponse     = 1.0
cmdGap              = 0.1
missedMax           = 3
intervalRamp        = 0.25
powerSettle         = 5
enableAutoStandby   = true

serialControls = {
  enable       = "Enable",
  baudRate     = "Baud Rate",
  dataBits     = "Data Bits",
  parity       = "Parity",
  status       = "Status",
  debug        = "Debug",
  lastError    = "Last Error",
  lastResponse = "Last Response",
  rawCommand   = "Raw Command",
}

-- Serial port combo choices (decimal strings for the UI — not Sony protocol bytes)
choicesBaudRate  = { "9600", "14400", "19200", "28800", "38400", "57600", "115200", "230400" }
choicesDataBits  = { "7", "8" }
choicesParity    = { "None", "Even", "Odd" }

-------------------[ Protocol ]-------------------

hdrControl = 0x8C
hdrQuery   = 0x83
hdrAnswer  = 0x70

fn = {
  Power         = 0x00,
  Standby       = 0x01,
  Input         = 0x02,
  Volume        = 0x05,
  Mute          = 0x06,
  Language      = 0x07,
  OffTimer      = 0x0C,
  PictureMode   = 0x20,
  Picture       = 0x23,
  Brightness    = 0x24,
  COLOR         = 0x25,
  Hue           = 0x26,
  Sharpness     = 0x28,
  CineMotion    = 0x2A,
  SoundMode     = 0x30,
  speaker       = 0x36,
  hShift        = 0x41,
  vSize         = 0x42,
  vShift        = 0x43,
  wide          = 0x44,
  autoWide      = 0x45,
  mode43        = 0x46,
  SIRCS         = 0x67,
  productInfo3  = 0x6C,
  productInfo2  = 0x6D,
  productInfo1  = 0x6E,
  ID            = 0x6F,
}

txtAnswer = {
  [0x00] = "Completed",
  [0x01] = "Limit over (upper)",
  [0x02] = "Limit over (lower)",
  [0x03] = "Command canceled",
  [0x04] = "Parse error",
}

inputs = {
  { name = "HDMI 1",      kind = 0x04, num = 0x01 },
  { name = "HDMI 2",      kind = 0x04, num = 0x02 },
  { name = "HDMI 3",      kind = 0x04, num = 0x03 },
  { name = "HDMI 4",      kind = 0x04, num = 0x04 },
  { name = "Video 1",     kind = 0x02, num = 0x01 },
  { name = "Video 2",     kind = 0x02, num = 0x02 },
  { name = "Video 3",     kind = 0x02, num = 0x03 },
  { name = "Component 1", kind = 0x03, num = 0x01 },
  { name = "Component 2", kind = 0x03, num = 0x02 },
  { name = "Component 3", kind = 0x03, num = 0x03 },
  { name = "PC",          kind = 0x05, num = 0x01 },
  { name = "Shared",      kind = 0x07, num = 0x01 },
}

modesPicture = {
  { "Vivid", 0x00 }, { "Standard", 0x01 }, { "Cinema", 0x02 },
  { "Custom", 0x03 }, { "Game", 0x08 }, { "Graphics", 0x09 },
}

modesSound = {
  { "Standard", 0x01 }, { "Cinema", 0x04 }, { "Sports", 0x05 },
  { "Music", 0x06 }, { "Dialogue", 0x08 },
}

modesWide = {
  { "Wide Zoom", 0x00 }, { "Full", 0x01 }, { "Zoom", 0x02 }, { "Normal", 0x03 },
  { "PC Normal", 0x05 }, { "PC Full 1", 0x06 }, { "PC Full 2", 0x07 },
}

modes43 = { { "Off", 0x00 }, { "Wide Zoom", 0x03 }, { "Normal", 0x04 } }

modesCineMotion = { { "Off", 0x00 }, { "Auto", 0x01 } }

optLanguages = {
  { "Arabic", "ara" }, { "Bulgarian", "bul" }, { "Catalan", "cat" },
  { "Chinese (Simplified)", "CHS" }, { "Chinese (Traditional)", "CHT" },
  { "Croatian", "hrv" }, { "Czech", "cze" }, { "Danish", "dan" },
  { "Dutch", "dut" }, { "English", "eng" }, { "Estonian", "est" },
  { "Finnish", "fin" }, { "French", "fre" }, { "German", "ger" },
  { "Greek", "gre" }, { "Hebrew", "heb" }, { "Hungarian", "hun" },
  { "Indonesian", "ind" }, { "Italian", "ita" }, { "Japanese", "jpn" },
  { "Kazakh", "kaz" }, { "Latvian", "lav" }, { "Lithuanian", "lit" },
  { "Norwegian", "nor" }, { "Persian", "per" }, { "Polish", "pol" },
  { "Portuguese", "por" }, { "Romanian", "rum" }, { "Russian", "rus" },
  { "Slovak", "slo" }, { "Slovenian", "slv" }, { "Spanish", "spa" },
  { "Swahili", "swa" }, { "Swedish", "swe" }, { "Thai", "tha" },
  { "Turkish", "tur" }, { "Ukrainian", "ukr" }, { "Vietnamese", "vie" },
}

keySIRCS = {
  { "Power", 0x01, 0x15 },        { "Input", 0x01, 0x25 },
  { "Home", 0x01, 0x60 },         { "Return", 0x97, 0x23 },
  { "Options", 0x97, 0x36 },      { "Display", 0x01, 0x3A },
  { "Wide Mode", 0xA4, 0x3D },    { "Up", 0x01, 0x74 },
  { "Down", 0x01, 0x75 },         { "Left", 0x01, 0x34 },
  { "Right", 0x01, 0x33 },        { "Select", 0x01, 0x65 },
  { "1", 0x01, 0x00 }, { "2", 0x01, 0x01 }, { "3", 0x01, 0x02 },
  { "4", 0x01, 0x03 }, { "5", 0x01, 0x04 }, { "6", 0x01, 0x05 },
  { "7", 0x01, 0x06 }, { "8", 0x01, 0x07 }, { "9", 0x01, 0x08 },
  { "0", 0x01, 0x09 },            { "Dot", 0x97, 0x1D },
  { "CC", 0xA4, 0x10 },           { "Volume Up", 0x01, 0x12 },
  { "Volume Down", 0x01, 0x13 },  { "Muting", 0x01, 0x14 },
  { "Channel Up", 0x01, 0x10 },   { "Channel Down", 0x01, 0x11 },
  { "Jump", 0x01, 0x3B },
}

info = {
  [fn.ID]            = "Device ID",
  [fn.productInfo1] = "Product Info 1",
  [fn.productInfo2] = "Product Info 2",
  [fn.productInfo3] = "Product Info 3",
}

status = { OK = 0, Compromised = 1, Fault = 2, NotPresent = 3, Missing = 4, Initialized = 5 }

-------------------[ Constant Tables ]-------------------

queue   = {}
pending = nil
rx      = {}
missed  = 0
online  = false
held    = {}

displayState = {
  power       = nil,
  standbySent = false,
  volumeBusy  = false,
  volumeToken = 0,
}

-------------------[ Constants ]-------------------

stateDebug  = true
deviceLabel = "[Sony Bravia RS232]"

sp        = SerialPorts[1]
pollTimer = Timer.New()
respTimer = Timer.New()

-------------------[ Functions ]-------------------

-------------------[ Setup ]-------------------

function opt(name) -- optional control lookup; missing names are ignored safely
  local ok, ctl = pcall(function() return Controls[name] end)
  if ok then return ctl end
  return nil
end

function debugMsg(str) -- TX/RX and diagnostics; Debug control overrides stateDebug
  local d = opt(serialControls.debug)
  if (d and d.Boolean) or (not d and stateDebug) then
    print(deviceLabel .. " " .. str)
  end
end

function setBool(name, v)
  local c = opt(name)
  if c then c.Boolean = v end
end

function setValue(name, v)
  local c = opt(name)
  if c then c.Value = v end
end

function setString(name, v)
  local c = opt(name)
  if c then c.String = v end
end

function on(name, handler) -- attach handler only when the control exists
  local c = opt(name)
  if c then c.EventHandler = handler end
end

function isPress(ctl) -- true on press; false on momentary release; trigger = one shot
  if ctl.Boolean then held[ctl] = true; return true end
  if held[ctl] then held[ctl] = nil; return false end
  return true
end

function setStatus(code, msg)
  local c = opt(serialControls.status)
  if not c then return end
  c.Value = code
  c.String = msg or ""
end

-------------------[ Protocol ]-------------------

function hex(bytes)
  local t = {}
  for i, b in ipairs(bytes) do t[i] = string.format("%02X", b) end
  return table.concat(t, " ")
end

function bytesToString(bytes)
  local t = {}
  for i, b in ipairs(bytes) do t[i] = string.char(b) end
  return table.concat(t)
end

function checksum(bytes, last) -- low byte of sum(bytes[1..last])
  local s = 0
  for i = 1, (last or #bytes) do s = s + bytes[i] end
  return s & 0xFF
end

function toByte(v)
  v = math.floor((tonumber(v) or 0) + 0.5)
  return math.max(0, math.min(255, v))
end

function signedBytes(v) -- signed knob -> direction (0 plus, 1 minus) and magnitude
  v = math.floor((tonumber(v) or 0) + 0.5)
  if v >= 0 then return 0x00, math.min(v, 255) end
  return 0x01, math.min(-v, 255)
end

function printable(bytes) -- query text fields: ASCII when printable, else hex
  local s = {}
  for _, b in ipairs(bytes) do
    if b == 0x00 then
      -- padding
    elseif b < 0x20 or b > 0x7E then
      return hex(bytes)
    else
      s[#s + 1] = string.char(b)
    end
  end
  return (table.concat(s):gsub("^%s+", ""):gsub("%s+$", ""))
end

function buildControl(fn, data)
  local p = { hdrControl, 0x00, fn, #data + 1 }
  for _, b in ipairs(data) do p[#p + 1] = b & 0xFF end
  p[#p + 1] = checksum(p)
  return p
end

function buildQuery(fn)
  local p = { hdrQuery, 0x00, fn, 0xFF, 0xFF }
  p[#p + 1] = checksum(p)
  return p
end

-------------------[ Queue ]-------------------

function enqueue(entry) -- same-key entries coalesce (knobs, repeated polls)
  if entry.key then
    for i, e in ipairs(queue) do
      if e.key == entry.key then queue[i] = entry; return end
    end
  end
  queue[#queue + 1] = entry
  pump()
end

function sendControl(fn, data, label, opts)
  opts = opts or {}
  enqueue({
    kind  = "control",
    fn    = fn,
    bytes = buildControl(fn, data),
    label = label or string.format("Function %02X", fn),
    key   = opts.key,
    onOk  = opts.onOk,
  })
end

function sendQuery(fn, label)
  enqueue({
    kind  = "query",
    fn    = fn,
    bytes = buildQuery(fn),
    label = label or string.format("Query %02X", fn),
    key   = "query" .. fn,
  })
end

function pump() -- one packet on the wire at a time; display answers have no function code
  if pending or #queue == 0 or not sp.IsOpen then return end
  pending = table.remove(queue, 1)
  debugMsg(string.format("TX [%s]: %s", pending.label, hex(pending.bytes)))
  sp:Write(bytesToString(pending.bytes))
  respTimer:Start(timeoutResponse)
end

function finishPending()
  respTimer:Stop()
  pending = nil
  Timer.CallAfter(pump, cmdGap)
end

function resetQueue()
  respTimer:Stop()
  queue, pending, rx = {}, nil, {}
end

-------------------[ Feedback ]-------------------

function setListFeedback(prefix, list, selected)
  for _, m in ipairs(list) do setBool(prefix .. " " .. m[1], m[1] == selected) end
end

function updatePower(isOn, fromQuery)
  if displayState.power ~= isOn then debugMsg("Power is " .. (isOn and "on" or "off")) end
  displayState.power = isOn
  setBool("Power", isOn)
  setBool("Power On", isOn)
  setBool("Power Off", not isOn)
  if isOn and fromQuery and enableAutoStandby and not displayState.standbySent then
    sendControl(fn.Standby, { 0x01 }, "Standby enable", {
      key = "standby",
      onOk = function() displayState.standbySent = true end,
    })
  end
end

function updateInput(kind, num)
  local found
  for _, inp in ipairs(inputs) do
    local match = (inp.kind == kind and inp.num == num)
    setBool("Input " .. inp.name, match)
    if match then found = inp end
  end
  if found then
    setString("Input", found.name)
  else
    setString("Input", string.format("Unknown (%02X %02X)", kind or 0, num or 0))
  end
end

function updateMute(muted)
  setBool("Mute", muted)
end

function handleQueryData(entry, data)
  local fn = entry.fn
  if fn == fn.POWER then
    updatePower(data[1] == 0x01, true)
  elseif fn == fn.Input then
    updateInput(data[1], data[2])
  elseif fn == fn.Volume then
    local v = data[#data]
    if v and not displayState.volumeBusy then setValue("Volume", v) end
  elseif fn == fn.Mute then
    updateMute(data[#data] == 0x01)
  elseif info[fn] then
    setString(info[fn], printable(data))
  end
end

function handleAnswer(entry, code)
  if code == 0x00 then
    if entry.onOk then entry.onOk() end
    return
  end
  local msg = string.format("%s: %s", entry.label, txtAnswer[code] or string.format("answer %02X", code))
  debugMsg(msg)
  if not (entry.kind == "query" and code == 0x03 and displayState.power ~= true) then
    setString(serialControls.lastError, msg)
  end
end

-------------------[ Receive ]-------------------

function take(n)
  local p = {}
  for i = 1, n do p[i] = table.remove(rx, 1) end
  return p
end

function processRx()
  while true do
    while #rx > 0 and rx[1] ~= hdrAnswer do
      debugMsg(string.format("RX: discarding stray byte %02X", table.remove(rx, 1)))
    end
    if #rx < 3 then return end

    local code = rx[2]
    local isQueryData = pending ~= nil and pending.kind == "query" and code == 0x00
    local packet
    if isQueryData then
      if #rx < 4 then return end
      local total = 3 + rx[3]
      if #rx < total then return end
      packet = take(total)
    else
      packet = take(3)
    end

    debugMsg("RX: " .. hex(packet))
    setString(serialControls.lastResponse, hex(packet))

    if checksum(packet, #packet - 1) ~= packet[#packet] then
      debugMsg("RX: checksum mismatch, packet ignored")
    elseif not pending then
      debugMsg("RX: unsolicited packet ignored")
    else
      missed = 0
      if not online then
        online = true
        setStatus(status.OK, "")
      end
      local entry = pending
      if isQueryData then
        local data = {}
        for i = 4, #packet - 1 do data[#data + 1] = packet[i] end
        handleQueryData(entry, data)
      else
        handleAnswer(entry, code)
      end
      finishPending()
    end
  end
end

-------------------[ Commands ]-------------------

function setPower(isOn)
  sendControl(fn.POWER, { isOn and 0x01 or 0x00 }, isOn and "Power on" or "Power off", {
    key = "power",
    onOk = function()
      updatePower(isOn, false)
      Timer.CallAfter(function() sendQuery(fn.POWER, "Power?") end, powerSettle)
    end,
  })
end

function selectInput(inp)
  sendControl(fn.Input, { inp.kind, inp.num }, "Input " .. inp.name, {
    key = "input",
    onOk = function() updateInput(inp.kind, inp.num) end,
  })
end

function setVolume(v)
  displayState.volumeBusy = true
  displayState.volumeToken = displayState.volumeToken + 1
  local token = displayState.volumeToken
  Timer.CallAfter(function()
    if displayState.volumeToken == token then displayState.volumeBusy = false end
  end, 1.5)
  sendControl(fn.Volume, { 0x01, toByte(v) }, "Volume " .. toByte(v), { key = "volume" })
end

function setMute(muted)
  sendControl(fn.Mute, { 0x01, muted and 0x01 or 0x00 }, muted and "Mute on" or "Mute off", {
    key = "mute",
    onOk = function() updateMute(muted) end,
  })
end

function sendSircs(name, category, code)
  sendControl(fn.SIRCS, { category, code }, "Key " .. name)
end

function bindStepper(upName, downName, step) -- momentary Up/Down repeat at intervalRamp
  local rampTimer = Timer.New()
  local heldCtl, heldUp
  rampTimer.EventHandler = function()
    if heldCtl and heldCtl.Boolean then
      step(heldUp)
    else
      rampTimer:Stop()
      heldCtl = nil
    end
  end
  local function handler(isUp)
    return function(ctl)
      if isPress(ctl) then
        step(isUp)
        if ctl.Boolean then
          heldCtl, heldUp = ctl, isUp
          rampTimer:Start(intervalRamp)
        end
      else
        rampTimer:Stop()
        heldCtl = nil
      end
    end
  end
  on(upName, handler(true))
  on(downName, handler(false))
end

function stepFn(fn, label, extra) -- Sony step packet: 0x00 [, extra] then 0x00=up / 0x01=down
  return function(up)
    local data = { 0x00 }
    if extra then data[#data + 1] = extra end
    data[#data + 1] = up and 0x00 or 0x01
    sendControl(fn, data, label .. (up and " up" or " down"))
  end
end

function bindLevel(name, fn)
  on(name, function(ctl)
    sendControl(fn, { 0x01, toByte(ctl.Value) }, name .. " " .. toByte(ctl.Value), { key = name })
  end)
  bindStepper(name .. " Up", name .. " Down", stepFn(fn, name))
end

function bindHue(name, axis)
  on(name, function(ctl)
    sendControl(fn.Hue, { 0x01, axis, toByte(ctl.Value) }, name .. " " .. toByte(ctl.Value), { key = name })
  end)
  bindStepper(name .. " Up", name .. " Down", stepFn(fn.Hue, name, axis))
end

function bindShift(name, fn, withSteps)
  on(name, function(ctl)
    local dir, mag = signedBytes(ctl.Value)
    sendControl(fn, { 0x01, dir, mag }, string.format("%s %s%d", name, dir == 0 and "+" or "-", mag), { key = name })
  end)
  if withSteps then bindStepper(name .. " Up", name .. " Down", stepFn(fn, name)) end
end

function bindModeList(name, fn, list, opts) -- opts.noKind: mode byte only (Cine Motion); opts.noToggle: no cycle button
  opts = opts or {}
  local function choose(m)
    local data = opts.noKind and { m[2] } or { 0x01, m[2] }
    sendControl(fn, data, name .. ": " .. m[1], {
      key = name,
      onOk = function()
        setString(name, m[1])
        setListFeedback(name, list, m[1])
      end,
    })
  end

  local combo = opt(name)
  if combo then
    local choices = {}
    for i, m in ipairs(list) do choices[i] = m[1] end
    combo.Choices = choices
    combo.EventHandler = function(ctl)
      for _, m in ipairs(list) do
        if m[1] == ctl.String then choose(m); return end
      end
    end
  end

  for _, m in ipairs(list) do
    on(name .. " " .. m[1], function() choose(m) end)
  end

  if not opts.noToggle then
    on(name .. " Toggle", function(ctl)
      if isPress(ctl) then
        sendControl(fn, { 0x00 }, name .. " toggle", {
          onOk = function() setString(name, ""); setListFeedback(name, list, nil) end,
        })
      end
    end)
  end
end

function bindOnOff(name, fn)
  on(name, function(ctl)
    sendControl(fn, { 0x01, ctl.Boolean and 0x01 or 0x00 }, name .. (ctl.Boolean and " on" or " off"), { key = name })
  end)
  on(name .. " Toggle", function(ctl)
    if isPress(ctl) then sendControl(fn, { 0x00 }, name .. " toggle") end
  end)
end

function wireInputControls()
  local combo = opt("Input")
  if combo then
    local choices = {}
    for i, inp in ipairs(inputs) do choices[i] = inp.name end
    combo.Choices = choices
    combo.EventHandler = function(ctl)
      for _, inp in ipairs(inputs) do
        if inp.name == ctl.String then selectInput(inp); return end
      end
    end
  end
  for _, inp in ipairs(inputs) do
    on("Input " .. inp.name, function() selectInput(inp) end)
  end
  on("Input Toggle", function(ctl)
    if isPress(ctl) then
      sendControl(fn.Input, { 0x00 }, "Input toggle", {
        onOk = function() Timer.CallAfter(function() sendQuery(fn.Input, "Input?") end, 1) end,
      })
    end
  end)
end

function wireLanguageControl()
  local combo = opt("Language")
  if combo then
    local choices = {}
    for i, l in ipairs(optLanguages) do choices[i] = l[1] end
    combo.Choices = choices
    combo.EventHandler = function(ctl)
      for _, l in ipairs(optLanguages) do
        if l[1] == ctl.String then
          sendControl(fn.Language, { 0x00, l[2]:byte(1), l[2]:byte(2), l[2]:byte(3) }, "Language " .. l[1], { key = "language" })
          return
        end
      end
    end
  end
end

function wireSircsKeys()
  for _, k in ipairs(keySIRCS) do
    local name, category, code = k[1], k[2], k[3]
    on("Key " .. name, function(ctl)
      if isPress(ctl) then sendSircs(name, category, code) end
    end)
  end
end

function wireOptionalControls() -- all controls except serial port pins; safe when controls are missing
  on("Power", function(ctl) setPower(ctl.Boolean) end)
  on("Power On", function() setPower(true) end)
  on("Power Off", function() setPower(false) end)
  on("Power Toggle", function(ctl) if isPress(ctl) then setPower(not displayState.power) end end)
  on("Standby Enable", function(ctl)
    if isPress(ctl) then
      sendControl(fn.Standby, { 0x01 }, "Standby enable", { onOk = function() displayState.standbySent = true end })
    end
  end)

  wireInputControls()

  on("Volume", function(ctl) setVolume(ctl.Value) end)
  bindStepper("Volume Up", "Volume Down", stepFn(fn.Volume, "Volume"))
  on("Mute", function(ctl) setMute(ctl.Boolean) end)
  on("Mute Toggle", function(ctl)
    if isPress(ctl) then
      sendControl(fn.Mute, { 0x00 }, "Mute toggle", {
        onOk = function() sendQuery(fn.Mute, "Mute?") end,
      })
    end
  end)
  bindModeList("Sound Mode", fn.SoundMode, modesSound)
  bindOnOff("Speaker", fn.SPEAKER)

  bindModeList("Picture Mode", fn.PictureMode, modesPicture)
  bindLevel("Contrast", fn.Picture)
  bindLevel("Brightness", fn.Brightness)
  bindLevel("Color", fn.COLOR)
  bindLevel("Sharpness", fn.Sharpness)
  bindHue("Hue Red", 0x00)
  bindHue("Hue Green", 0x01)
  bindModeList("Cine Motion", fn.CineMotion, modesCineMotion, { noKind = true, noToggle = true })

  bindModeList("Wide Mode", fn.WIDE, modesWide)
  bindOnOff("Auto Wide", fn.AUTO_WIDE)
  bindModeList("4:3 Mode", fn.MODE_43, modes43)
  bindShift("H Shift", fn.hShift, true)
  bindShift("V Shift", fn.V_SHIFT, true) -- fn 0x43 per Sony table (not 0x42 in some examples)
  bindShift("V Size", fn.V_SIZE, false)

  on("Sleep Timer", function(ctl)
    sendControl(fn.OffTimer, { 0x01, toByte(ctl.Value) }, "Sleep timer " .. toByte(ctl.Value), { key = "sleep" })
  end)
  on("Sleep Timer Toggle", function(ctl)
    if isPress(ctl) then sendControl(fn.OffTimer, { 0x00 }, "Sleep timer toggle") end
  end)

  wireLanguageControl()
  wireSircsKeys()

  on(serialControls.rawCommand, function(ctl)
    local bytes = {}
    for h in ctl.String:gmatch("%x%x") do bytes[#bytes + 1] = tonumber(h, 16) end
    if #bytes < 3 then
      setString(serialControls.lastError, "Raw Command needs at least 3 hex bytes")
      return
    end
    bytes[#bytes + 1] = checksum(bytes)
    enqueue({
      kind  = (bytes[1] == hdrQuery) and "query" or "control",
      fn    = bytes[3],
      bytes = bytes,
      label = "Raw",
    })
  end)
end

-------------------[ Serial ]-------------------

function connect()
  resetQueue()
  online = false
  sp:Close()
  if Controls[serialControls.enable].Boolean then
    debugMsg("Opening serial port")
    setStatus(status.Initialized, "Opening port")
    sp:Open(
      tonumber(Controls[serialControls.baudRate].String),
      tonumber(Controls[serialControls.dataBits].String),
      Controls[serialControls.parity].String:sub(1, 1))
  else
    debugMsg("Port disabled")
    setStatus(status.NotPresent, "Disabled")
  end
end

-------------------[ Event Handlers ]-------------------

respTimer.EventHandler = function()
  respTimer:Stop()
  if pending then debugMsg("No answer to " .. pending.label) end
  rx = {}
  pending = nil
  missed = missed + 1
  if missed >= missedMax and online then
    online = false
    setStatus(status.Missing, "No response from display")
  end
  Timer.CallAfter(pump, cmdGap)
end

pollTimer.EventHandler = function()
  if not sp.IsOpen or #queue > 2 then return end
  sendQuery(fn.POWER, "Power?")
  if displayState.power then
    sendQuery(fn.Input, "Input?")
    sendQuery(fn.Volume, "Volume?")
    sendQuery(fn.Mute, "Mute?")
  end
end

sp.Connected = function()
  debugMsg("Port open")
  resetQueue()
  missed = 0
  displayState.standbySent = false
  setStatus(status.Initialized, "Waiting for display")
  sendQuery(fn.POWER, "Power?")
  sendQuery(fn.ID, "ID?")
  sendQuery(fn.PRODUCT_INFO1, "Product info 1?")
  sendQuery(fn.PRODUCT_INFO2, "Product info 2?")
  sendQuery(fn.PRODUCT_INFO3, "Product info 3?")
end

sp.Reconnect = function()
  debugMsg("Port reconnecting")
  resetQueue()
  online = false
  setStatus(status.Initialized, "Reconnecting")
end

sp.Data = function()
  repeat
    local data = sp:Read(sp.BufferLength)
    if data and #data > 0 then
      for i = 1, #data do rx[#rx + 1] = data:byte(i) end
    end
  until sp.BufferLength == 0 or data == nil
  processRx()
end

sp.Closed = function()
  debugMsg("Port closed")
  resetQueue()
  online = false
  setStatus(status.Missing, "Port closed")
end

sp.Error = function(_, err)
  debugMsg("Port error: " .. tostring(err))
  resetQueue()
  online = false
  if Controls[serialControls.enable].Boolean then setStatus(status.Fault, tostring(err)) end
end

sp.Timeout = function()
  debugMsg("Port timeout")
  resetQueue()
  online = false
  setStatus(status.Missing, "Port timeout")
end

wireOptionalControls()

-------------------[ Always Run ]-------------------

function funcInit()
  debugMsg("=== Initialization Started ===")

  Controls[serialControls.baudRate].Choices = choicesBaudRate
  Controls[serialControls.dataBits].Choices = choicesDataBits
  Controls[serialControls.parity].Choices   = choicesParity

  if Controls[serialControls.baudRate].String == "" then Controls[serialControls.baudRate].String = "9600" end
  if Controls[serialControls.dataBits].String == "" then Controls[serialControls.dataBits].String = "8" end
  if Controls[serialControls.parity].String == ""    then Controls[serialControls.parity].String = "None" end

  Controls[serialControls.baudRate].EventHandler = connect
  Controls[serialControls.dataBits].EventHandler = connect
  Controls[serialControls.parity].EventHandler   = connect
  Controls[serialControls.enable].EventHandler     = connect

  setStatus(status.Initialized, "Starting")
  connect()
  pollTimer:Start(intervalPoll)

  debugMsg("=== Initialization Complete ===")
end

funcInit()