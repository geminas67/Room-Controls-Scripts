--[[
  Sony BRAVIA Professional Display - RS-232C control
  Q-SYS Text Controller script (serial port 1)

  Expanded from a community power-only script (2023-10-02) to cover the
  whole Sony RS-232C command set:
    https://pro-bravia.sony.net/remote-display-control/serial-control/command

  DISPLAY SETUP
    * Settings > Remotes & Accessories > RS232C control > "Via serial port"
    * 9600 baud, 8 data bits, no parity, 1 stop bit, no flow control
      (3.5 mm mini-jack on the display; see Sony's page for the pinout)
    * Turning the display on over RS-232 from standby needs the Standby
      command (Enable) sent while the display is ON. With
      AUTO_STANDBY_ENABLE the script sends it the first time it sees the
      display on.

  CONTROLS
    Only the four serial-port controls and Status are needed. Every other
    control is OPTIONAL: add the ones you want to the Text Controller, using
    the exact names below, and the script connects to whatever exists.

    Type key:  [T] Toggle button     [B] Button (Trigger or Momentary)
               [K] Knob (integer)    [C] Combo box
               [S] Text indicator    [I] Text input
    [B] buttons that send a one-shot command (toggles, steps, IR keys)
    react to the press only, so Trigger and Momentary both work. Up/Down
    buttons repeat while held when set to Momentary.

    -- Connection --
      Enable [T]  Baud Rate [C]  Data Bits [C]  Parity [C]  Status (Status)
      Last Error [S]   Debug [T] (overrides DEBUG below)
      Device ID [S]  Product Info 1 [S]  Product Info 2 [S]  Product Info 3 [S]
      Raw Command [I]  hex without checksum, e.g. "8C 00 00 02 01"
      Last Response [S]

    -- Power --  (polled)
      Power [T]   Power On [B]   Power Off [B]   Power Toggle [B]
      Standby Enable [B]  (allow RS-232 power-on from standby)

    -- Input --  (polled)
      Input [C]   Input Toggle [B]
      Input HDMI 1..4, Input Video 1..3, Input Component 1..3,
      Input PC, Input Shared [B or T; lit when that input is active]

    -- Audio --  (Volume and Mute polled)
      Volume [K, 0-100 typical]   Volume Up [B]   Volume Down [B]
      Mute [T]   Mute Toggle [B]
      Sound Mode [C]   Sound Mode Toggle [B]
        Sound Mode Standard / Cinema / Sports / Music / Dialogue [B]
      Speaker [T] (on = TV speakers on)   Speaker Toggle [B]

    -- Picture --  (no query support in the protocol: values are last sent)
      Picture Mode [C]   Picture Mode Toggle [B]
        Picture Mode Vivid / Standard / Cinema / Custom / Game / Graphics [B]
      Contrast [K]    Contrast Up [B]    Contrast Down [B]   (Sony "Picture")
      Brightness [K]  Brightness Up [B]  Brightness Down [B]
      Color [K]       Color Up [B]       Color Down [B]
      Sharpness [K]   Sharpness Up [B]   Sharpness Down [B]
      Hue Red [K]     Hue Red Up [B]     Hue Red Down [B]
      Hue Green [K]   Hue Green Up [B]   Hue Green Down [B]
      Cine Motion [C]  (Off / Auto)

    -- Screen --
      Wide Mode [C]   Wide Mode Toggle [B]
        Wide Mode Wide Zoom / Full / Zoom / Normal / PC Normal /
        PC Full 1 / PC Full 2 [B]
      Auto Wide [T]   Auto Wide Toggle [B]
      4:3 Mode [C]    4:3 Mode Toggle [B]
      H Shift [K, signed]  H Shift Up [B]  H Shift Down [B]
      V Shift [K, signed]  V Shift Up [B]  V Shift Down [B]
      V Size  [K, signed]

    -- Other --
      Sleep Timer [K]  (minutes, regional values)   Sleep Timer Toggle [B]
      Language [C]  (OSD language)

    -- Remote control keys (SIRCS IR emulation) --  all [B]
      Key Power, Key Input, Key Home, Key Return, Key Options, Key Display,
      Key Wide Mode, Key Up, Key Down, Key Left, Key Right, Key Select,
      Key 0 .. Key 9, Key Dot, Key CC, Key Volume Up, Key Volume Down,
      Key Muting, Key Channel Up, Key Channel Down, Key Jump

  NOTES
    * Only Power, Input, Volume, Mute and the ID/product-info commands can
      be queried. Everything else is fire-and-forget; the controls show the
      last value sent.
    * Value ranges (volume, picture, shifts, sleep timer) and toggle cycles
      vary by model and region. Sony answers "Limit over" or "Command
      canceled" for values a model does not accept; those show in Last Error.
    * Sony's published V Shift Up/Down example uses function 0x42 (V Size).
      This script uses 0x43, as Sony's function table says.
]]

------------------------------------------------------------------------
-- SETTINGS
------------------------------------------------------------------------
POLL_INTERVAL       = 2     -- seconds between status polls
RESPONSE_TIMEOUT    = 1.0   -- seconds to wait for an answer
COMMAND_GAP         = 0.1   -- seconds between an answer and the next send
MAX_MISSED          = 3     -- unanswered packets before Status = Missing
RAMP_INTERVAL       = 0.25  -- seconds between steps while Up/Down is held
POWER_SETTLE        = 5     -- seconds after a power command before re-query
AUTO_STANDBY_ENABLE = true  -- send Standby Enable once the display is on
DEBUG               = true  -- print TX/RX (the Debug control overrides it)

------------------------------------------------------------------------
-- PROTOCOL CONSTANTS
------------------------------------------------------------------------
HDR_CONTROL = 0x8C
HDR_QUERY   = 0x83
HDR_ANSWER  = 0x70

FN = {
  POWER         = 0x00,
  STANDBY       = 0x01,
  INPUT         = 0x02,
  VOLUME        = 0x05,
  MUTE          = 0x06,
  LANGUAGE      = 0x07,
  OFF_TIMER     = 0x0C,
  PICTURE_MODE  = 0x20,
  PICTURE       = 0x23,   -- contrast
  BRIGHTNESS    = 0x24,
  COLOR         = 0x25,
  HUE           = 0x26,
  SHARPNESS     = 0x28,
  CINE_MOTION   = 0x2A,
  SOUND_MODE    = 0x30,
  SPEAKER       = 0x36,
  H_SHIFT       = 0x41,
  V_SIZE        = 0x42,
  V_SHIFT       = 0x43,
  WIDE          = 0x44,
  AUTO_WIDE     = 0x45,
  MODE_43       = 0x46,
  SIRCS         = 0x67,
  PRODUCT_INFO3 = 0x6C,
  PRODUCT_INFO2 = 0x6D,
  PRODUCT_INFO1 = 0x6E,
  ID            = 0x6F,
}

ANSWER_TEXT = {
  [0x00] = "Completed",
  [0x01] = "Limit over (upper)",
  [0x02] = "Limit over (lower)",
  [0x03] = "Command canceled",
  [0x04] = "Parse error",
}

INPUTS = {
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

PICTURE_MODES = {
  { "Vivid", 0x00 }, { "Standard", 0x01 }, { "Cinema", 0x02 },
  { "Custom", 0x03 }, { "Game", 0x08 }, { "Graphics", 0x09 },
}

SOUND_MODES = {
  { "Standard", 0x01 }, { "Cinema", 0x04 }, { "Sports", 0x05 },
  { "Music", 0x06 }, { "Dialogue", 0x08 },
}

WIDE_MODES = {
  { "Wide Zoom", 0x00 }, { "Full", 0x01 }, { "Zoom", 0x02 }, { "Normal", 0x03 },
  { "PC Normal", 0x05 }, { "PC Full 1", 0x06 }, { "PC Full 2", 0x07 },
}

MODES_43 = { { "Off", 0x00 }, { "Wide Zoom", 0x03 }, { "Normal", 0x04 } }

CINE_MOTION_MODES = { { "Off", 0x00 }, { "Auto", 0x01 } }

LANGUAGES = {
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

-- SIRCS (IR remote emulation): control name suffix, category, data
SIRCS_KEYS = {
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

INFO_CONTROLS = {
  [FN.ID]            = "Device ID",
  [FN.PRODUCT_INFO1] = "Product Info 1",
  [FN.PRODUCT_INFO2] = "Product Info 2",
  [FN.PRODUCT_INFO3] = "Product Info 3",
}

STATUS = { OK = 0, COMPROMISED = 1, FAULT = 2, NOTPRESENT = 3, MISSING = 4, INITIALIZING = 5 }

BAUD_RATES = { "9600", "14400", "19200", "28800", "38400", "57600", "115200", "230400" }
DATA_BITS  = { "7", "8" }
PARITIES   = { "None", "Even", "Odd" }

------------------------------------------------------------------------
-- CONTROL HELPERS (every control except the serial ones is optional)
------------------------------------------------------------------------
function C(name)
  local ok, ctl = pcall(function() return Controls[name] end)
  if ok then return ctl end
  return nil
end

function setBool(name, v)   local c = C(name); if c then c.Boolean = v end end
function setValue(name, v)  local c = C(name); if c then c.Value = v end end
function setString(name, v) local c = C(name); if c then c.String = v end end
function on(name, handler)  local c = C(name); if c then c.EventHandler = handler end end

function DBG(msg)
  local d = C("Debug")
  if (d and d.Boolean) or (not d and DEBUG) then print(msg) end
end

-- True on the press of a button, false on the release of a Momentary.
-- Works for Trigger buttons too (they fire once with no release).
held = {}
function isPress(ctl)
  if ctl.Boolean then held[ctl] = true; return true end
  if held[ctl] then held[ctl] = nil; return false end
  return true
end

------------------------------------------------------------------------
-- BYTE HELPERS
------------------------------------------------------------------------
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

-- Low byte of the sum of bytes[1..last]
function checksum(bytes, last)
  local s = 0
  for i = 1, (last or #bytes) do s = s + bytes[i] end
  return s & 0xFF
end

function toByte(v)
  v = math.floor((tonumber(v) or 0) + 0.5)
  return math.max(0, math.min(255, v))
end

-- Signed value -> direction byte (0 plus, 1 minus) and magnitude
function signedBytes(v)
  v = math.floor((tonumber(v) or 0) + 0.5)
  if v >= 0 then return 0x00, math.min(v, 255) end
  return 0x01, math.min(-v, 255)
end

-- Returned data as text when printable, otherwise hex
function printable(bytes)
  local s = {}
  for _, b in ipairs(bytes) do
    if b == 0x00 then
      -- padding, skip
    elseif b < 0x20 or b > 0x7E then
      return hex(bytes)
    else
      s[#s + 1] = string.char(b)
    end
  end
  return (table.concat(s):gsub("^%s+", ""):gsub("%s+$", ""))
end

function buildControl(fn, data)
  local p = { HDR_CONTROL, 0x00, fn, #data + 1 }
  for _, b in ipairs(data) do p[#p + 1] = b & 0xFF end
  p[#p + 1] = checksum(p)
  return p
end

function buildQuery(fn)
  local p = { HDR_QUERY, 0x00, fn, 0xFF, 0xFF }
  p[#p + 1] = checksum(p)
  return p
end

------------------------------------------------------------------------
-- STATE
------------------------------------------------------------------------
sp = SerialPorts[1]
pollTimer = Timer.New()
respTimer = Timer.New()

queue   = {}    -- waiting commands
local pending = nil   -- command on the wire, waiting for its answer
local rx      = {}    -- received bytes not yet parsed
local missed  = 0
local online  = false

local state = {
  power       = nil,
  standbySent = false,
  volumeBusy  = false,  -- user is moving the volume knob; ignore poll feedback
  volumeToken = 0,
}

function setStatus(code, msg)
  local c = C("Status")
  if not c then return end
  c.Value = code
  c.String = msg or ""
end

------------------------------------------------------------------------
-- COMMAND QUEUE
-- The display answers one packet at a time and answers carry no function
-- code, so only one packet is on the wire at once.
------------------------------------------------------------------------
local pump

function enqueue(entry)
  -- A newer command with the same key replaces a queued one (knob drags,
  -- repeated polls) instead of piling up behind it.
  if entry.key then
    for i, e in ipairs(queue) do
      if e.key == entry.key then queue[i] = entry; return end
    end
  end
  queue[#queue + 1] = entry
  pump()
end

-- opts: key (coalescing key), onOk (called on a Completed answer)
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

pump = function()
  if pending or #queue == 0 or not sp.IsOpen then return end
  pending = table.remove(queue, 1)
  DBG(string.format("TX [%s]: %s", pending.label, hex(pending.bytes)))
  sp:Write(bytesToString(pending.bytes))
  respTimer:Start(RESPONSE_TIMEOUT)
end

function finishPending()
  respTimer:Stop()
  pending = nil
  Timer.CallAfter(pump, COMMAND_GAP)
end

function resetQueue()
  respTimer:Stop()
  queue, pending, rx = {}, nil, {}
end

respTimer.EventHandler = function()
  respTimer:Stop()
  if pending then DBG("No answer to " .. pending.label) end
  rx = {}
  pending = nil
  missed = missed + 1
  if missed >= MAX_MISSED and online then
    online = false
    setStatus(STATUS.MISSING, "No response from display")
  end
  Timer.CallAfter(pump, COMMAND_GAP)
end

------------------------------------------------------------------------
-- FEEDBACK
------------------------------------------------------------------------
function setListFeedback(prefix, list, selected)
  for _, m in ipairs(list) do setBool(prefix .. " " .. m[1], m[1] == selected) end
end

function updatePower(isOn, fromQuery)
  if state.power ~= isOn then DBG("Power is " .. (isOn and "on" or "off")) end
  state.power = isOn
  setBool("Power", isOn)
  setBool("Power On", isOn)
  setBool("Power Off", not isOn)
  if isOn and fromQuery and AUTO_STANDBY_ENABLE and not state.standbySent then
    sendControl(FN.STANDBY, { 0x01 }, "Standby enable",
      { key = "standby", onOk = function() state.standbySent = true end })
  end
end

function updateInput(kind, num)
  local found
  for _, inp in ipairs(INPUTS) do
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
  if fn == FN.POWER then
    updatePower(data[1] == 0x01, true)
  elseif fn == FN.INPUT then
    updateInput(data[1], data[2])
  elseif fn == FN.VOLUME then
    local v = data[#data]
    if v and not state.volumeBusy then setValue("Volume", v) end
  elseif fn == FN.MUTE then
    updateMute(data[#data] == 0x01)
  elseif INFO_CONTROLS[fn] then
    setString(INFO_CONTROLS[fn], printable(data))
  end
end

function handleAnswer(entry, code)
  if code == 0x00 then
    if entry.onOk then entry.onOk() end
    return
  end
  local msg = string.format("%s: %s", entry.label, ANSWER_TEXT[code] or string.format("answer %02X", code))
  DBG(msg)
  -- Queries are canceled while the display is off; that is expected
  if not (entry.kind == "query" and code == 0x03 and state.power ~= true) then
    setString("Last Error", msg)
  end
end

------------------------------------------------------------------------
-- RECEIVE PARSER
--   Control answer:  70 <answer> <checksum>
--   Query answer:    70 00 <N+1> <data 1..N> <checksum>
--   Query error:     70 <03|04> <checksum>
------------------------------------------------------------------------
function take(n)
  local p = {}
  for i = 1, n do p[i] = table.remove(rx, 1) end
  return p
end

function processRx()
  while true do
    while #rx > 0 and rx[1] ~= HDR_ANSWER do
      DBG(string.format("RX: discarding stray byte %02X", table.remove(rx, 1)))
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

    DBG("RX: " .. hex(packet))
    setString("Last Response", hex(packet))

    if checksum(packet, #packet - 1) ~= packet[#packet] then
      DBG("RX: checksum mismatch, packet ignored")
    elseif not pending then
      DBG("RX: unsolicited packet ignored")
    else
      missed = 0
      if not online then
        online = true
        setStatus(STATUS.OK, "")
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

------------------------------------------------------------------------
-- COMMANDS
------------------------------------------------------------------------
function setPower(isOn)
  sendControl(FN.POWER, { isOn and 0x01 or 0x00 }, isOn and "Power on" or "Power off", {
    key = "power",
    onOk = function()
      updatePower(isOn, false)
      Timer.CallAfter(function() sendQuery(FN.POWER, "Power?") end, POWER_SETTLE)
    end,
  })
end

function selectInput(inp)
  sendControl(FN.INPUT, { inp.kind, inp.num }, "Input " .. inp.name, {
    key = "input",
    onOk = function() updateInput(inp.kind, inp.num) end,
  })
end

function setVolume(v)
  state.volumeBusy = true
  state.volumeToken = state.volumeToken + 1
  local token = state.volumeToken
  Timer.CallAfter(function()
    if state.volumeToken == token then state.volumeBusy = false end
  end, 1.5)
  sendControl(FN.VOLUME, { 0x01, toByte(v) }, "Volume " .. toByte(v), { key = "volume" })
end

function setMute(muted)
  sendControl(FN.MUTE, { 0x01, muted and 0x01 or 0x00 }, muted and "Mute on" or "Mute off", {
    key = "mute",
    onOk = function() updateMute(muted) end,
  })
end

function sendSircs(name, category, code)
  sendControl(FN.SIRCS, { category, code }, "Key " .. name)
end

-- Up/Down buttons: one step per press, repeating while a Momentary is held
function bindStepper(upName, downName, step)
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
  function handler(isUp)
    return function(ctl)
      if isPress(ctl) then
        step(isUp)
        if ctl.Boolean then
          heldCtl, heldUp = ctl, isUp
          rampTimer:Start(RAMP_INTERVAL)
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

-- Up/Down step packet: { 0x00, 0x00 = up | 0x01 = down }
function stepFn(fn, label, extra)
  return function(up)
    local data = { 0x00 }
    if extra then data[#data + 1] = extra end
    data[#data + 1] = up and 0x00 or 0x01
    sendControl(fn, data, label .. (up and " up" or " down"))
  end
end

-- Knob (direct value) + Up/Down buttons
function bindLevel(name, fn)
  on(name, function(ctl)
    sendControl(fn, { 0x01, toByte(ctl.Value) }, name .. " " .. toByte(ctl.Value), { key = name })
  end)
  bindStepper(name .. " Up", name .. " Down", stepFn(fn, name))
end

-- Hue: per colour axis (0x00 red, 0x01 green)
function bindHue(name, axis)
  on(name, function(ctl)
    sendControl(FN.HUE, { 0x01, axis, toByte(ctl.Value) }, name .. " " .. toByte(ctl.Value), { key = name })
  end)
  bindStepper(name .. " Up", name .. " Down", stepFn(FN.HUE, name, axis))
end

-- Signed position knob (H Shift, V Shift, V Size)
function bindShift(name, fn, withSteps)
  on(name, function(ctl)
    local dir, mag = signedBytes(ctl.Value)
    sendControl(fn, { 0x01, dir, mag }, string.format("%s %s%d", name, dir == 0 and "+" or "-", mag), { key = name })
  end)
  if withSteps then bindStepper(name .. " Up", name .. " Down", stepFn(fn, name)) end
end

-- Mode list: combo box, one button per mode, and a Toggle button.
-- noKind: the command takes the mode byte alone (Cine Motion).
function bindModeList(name, fn, list, opts)
  opts = opts or {}
  function choose(m)
    local data = opts.noKind and { m[2] } or { 0x01, m[2] }
    sendControl(fn, data, name .. ": " .. m[1], {
      key = name,
      onOk = function()
        setString(name, m[1])
        setListFeedback(name, list, m[1])
      end,
    })
  end

  local combo = C(name)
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

-- On/Off toggle + Toggle button
function bindOnOff(name, fn)
  on(name, function(ctl)
    sendControl(fn, { 0x01, ctl.Boolean and 0x01 or 0x00 }, name .. (ctl.Boolean and " on" or " off"), { key = name })
  end)
  on(name .. " Toggle", function(ctl)
    if isPress(ctl) then sendControl(fn, { 0x00 }, name .. " toggle") end
  end)
end

------------------------------------------------------------------------
-- CONTROL WIRING
------------------------------------------------------------------------
-- Power
on("Power",        function(ctl) setPower(ctl.Boolean) end)
on("Power On",     function() setPower(true) end)
on("Power Off",    function() setPower(false) end)
on("Power Toggle", function(ctl) if isPress(ctl) then setPower(not state.power) end end)
on("Standby Enable", function(ctl)
  if isPress(ctl) then
    sendControl(FN.STANDBY, { 0x01 }, "Standby enable", { onOk = function() state.standbySent = true end })
  end
end)

-- Input
do
  local combo = C("Input")
  if combo then
    local choices = {}
    for i, inp in ipairs(INPUTS) do choices[i] = inp.name end
    combo.Choices = choices
    combo.EventHandler = function(ctl)
      for _, inp in ipairs(INPUTS) do
        if inp.name == ctl.String then selectInput(inp); return end
      end
    end
  end
  for _, inp in ipairs(INPUTS) do
    on("Input " .. inp.name, function() selectInput(inp) end)
  end
  on("Input Toggle", function(ctl)
    if isPress(ctl) then
      sendControl(FN.INPUT, { 0x00 }, "Input toggle", {
        onOk = function() Timer.CallAfter(function() sendQuery(FN.INPUT, "Input?") end, 1) end,
      })
    end
  end)
end

-- Audio
on("Volume", function(ctl) setVolume(ctl.Value) end)
bindStepper("Volume Up", "Volume Down", stepFn(FN.VOLUME, "Volume"))
on("Mute", function(ctl) setMute(ctl.Boolean) end)
on("Mute Toggle", function(ctl)
  if isPress(ctl) then
    sendControl(FN.MUTE, { 0x00 }, "Mute toggle", {
      onOk = function() sendQuery(FN.MUTE, "Mute?") end,
    })
  end
end)
bindModeList("Sound Mode", FN.SOUND_MODE, SOUND_MODES)
bindOnOff("Speaker", FN.SPEAKER)

-- Picture
bindModeList("Picture Mode", FN.PICTURE_MODE, PICTURE_MODES)
bindLevel("Contrast", FN.PICTURE)
bindLevel("Brightness", FN.BRIGHTNESS)
bindLevel("Color", FN.COLOR)
bindLevel("Sharpness", FN.SHARPNESS)
bindHue("Hue Red", 0x00)
bindHue("Hue Green", 0x01)
bindModeList("Cine Motion", FN.CINE_MOTION, CINE_MOTION_MODES, { noKind = true, noToggle = true })

-- Screen
bindModeList("Wide Mode", FN.WIDE, WIDE_MODES)
bindOnOff("Auto Wide", FN.AUTO_WIDE)
bindModeList("4:3 Mode", FN.MODE_43, MODES_43)
bindShift("H Shift", FN.H_SHIFT, true)
bindShift("V Shift", FN.V_SHIFT, true)
bindShift("V Size", FN.V_SIZE, false)   -- Sony has not published V Size Up/Down

-- Sleep timer
on("Sleep Timer", function(ctl)
  sendControl(FN.OFF_TIMER, { 0x01, toByte(ctl.Value) }, "Sleep timer " .. toByte(ctl.Value), { key = "sleep" })
end)
on("Sleep Timer Toggle", function(ctl)
  if isPress(ctl) then sendControl(FN.OFF_TIMER, { 0x00 }, "Sleep timer toggle") end
end)

-- OSD language: 0x00 then the three ASCII letters
do
  local combo = C("Language")
  if combo then
    local choices = {}
    for i, l in ipairs(LANGUAGES) do choices[i] = l[1] end
    combo.Choices = choices
    combo.EventHandler = function(ctl)
      for _, l in ipairs(LANGUAGES) do
        if l[1] == ctl.String then
          sendControl(FN.LANGUAGE, { 0x00, l[2]:byte(1), l[2]:byte(2), l[2]:byte(3) }, "Language " .. l[1], { key = "language" })
          return
        end
      end
    end
  end
end

-- Remote keys
for _, k in ipairs(SIRCS_KEYS) do
  local name, category, code = k[1], k[2], k[3]
  on("Key " .. name, function(ctl)
    if isPress(ctl) then sendSircs(name, category, code) end
  end)
end

-- Raw command: hex bytes without checksum; 83 = query, anything else = control
on("Raw Command", function(ctl)
  local bytes = {}
  for h in ctl.String:gmatch("%x%x") do bytes[#bytes + 1] = tonumber(h, 16) end
  if #bytes < 3 then
    setString("Last Error", "Raw Command needs at least 3 hex bytes")
    return
  end
  bytes[#bytes + 1] = checksum(bytes)
  enqueue({
    kind  = (bytes[1] == HDR_QUERY) and "query" or "control",
    fn    = bytes[3],
    bytes = bytes,
    label = "Raw",
  })
end)

------------------------------------------------------------------------
-- SERIAL PORT
------------------------------------------------------------------------
function connect()
  resetQueue()
  online = false
  sp:Close()
  if Controls["Enable"].Boolean then
    DBG("Opening serial port")
    setStatus(STATUS.INITIALIZING, "Opening port")
    sp:Open(tonumber(Controls["Baud Rate"].String),
            tonumber(Controls["Data Bits"].String),
            Controls["Parity"].String:sub(1, 1))
  else
    DBG("Port disabled")
    setStatus(STATUS.NOTPRESENT, "Disabled")
  end
end

sp.Connected = function()
  DBG("Port open")
  resetQueue()
  missed = 0
  state.standbySent = false
  setStatus(STATUS.INITIALIZING, "Waiting for display")
  sendQuery(FN.POWER, "Power?")
  sendQuery(FN.ID, "ID?")
  sendQuery(FN.PRODUCT_INFO1, "Product info 1?")
  sendQuery(FN.PRODUCT_INFO2, "Product info 2?")
  sendQuery(FN.PRODUCT_INFO3, "Product info 3?")
end

sp.Reconnect = function()
  DBG("Port reconnecting")
  resetQueue()
  online = false
  setStatus(STATUS.INITIALIZING, "Reconnecting")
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
  DBG("Port closed")
  resetQueue()
  online = false
  setStatus(STATUS.MISSING, "Port closed")
end

sp.Error = function(_, err)
  DBG("Port error: " .. tostring(err))
  resetQueue()
  online = false
  if Controls["Enable"].Boolean then setStatus(STATUS.FAULT, tostring(err)) end
end

sp.Timeout = function()
  DBG("Port timeout")
  resetQueue()
  online = false
  setStatus(STATUS.MISSING, "Port timeout")
end

------------------------------------------------------------------------
-- POLLING
------------------------------------------------------------------------
pollTimer.EventHandler = function()
  if not sp.IsOpen or #queue > 2 then return end
  sendQuery(FN.POWER, "Power?")
  if state.power then
    sendQuery(FN.INPUT, "Input?")
    sendQuery(FN.VOLUME, "Volume?")
    sendQuery(FN.MUTE, "Mute?")
  end
end

------------------------------------------------------------------------
-- STARTUP
------------------------------------------------------------------------
Controls["Baud Rate"].Choices = BAUD_RATES
Controls["Data Bits"].Choices = DATA_BITS
Controls["Parity"].Choices    = PARITIES
if Controls["Baud Rate"].String == "" then Controls["Baud Rate"].String = "9600" end
if Controls["Data Bits"].String == "" then Controls["Data Bits"].String = "8" end
if Controls["Parity"].String == ""    then Controls["Parity"].String = "None" end

Controls["Baud Rate"].EventHandler = connect
Controls["Data Bits"].EventHandler = connect
Controls["Parity"].EventHandler    = connect
Controls["Enable"].EventHandler    = connect

setStatus(STATUS.INITIALIZING, "Starting")
connect()
pollTimer:Start(POLL_INTERVAL)
