--[[
  Samsung DisplayController - Q-SYS Control Script
  Author: Nikolas Smith, Q-SYS
  Date: 2026-07-30
  Version: 2.2
  Firmware Req: 10.2.0

  Samsung displays plugin v1.5 — power management and input switching.
  Integrates with SystemAutomationController.
  Per-row On/Off booleans follow reported PowerStatus (setPowerRowState).
]]--

-------------------[ Configuration ]-------------------

compType = {
  displays     = "%PLUGIN%_bd0a5e74-c1bf-48ee-8574-e42e1e7b2bb9_%FP%_31e2e2d7be2243768d2bd9c853a6295c",
  roomControls = "device_controller_script",
}
-- these control .Strings can be changed per display model, but the logic should remain the same.
displayControls = {
  powerOn             = "PowerOn",
  powerOff            = "PowerOff",
  powerStatus         = "PowerStatus",
  inputCurrent        = "Input",        -- read-only
  inputButtons        = "InputButtons", -- InputButtons1 Trigger; HDMI1 = 1
  vol                 = "Volume",       -- integer level
}

inputBtnMap = {
  HDMI1 = 1, HDMI2 = 2, HDMI3 = 3, HDMI4 = 4,
  DisplayPort1 = 5, DisplayPort2 = 6, DisplayPort3 = 7,
  DTV = 8, S_Video = 9, Component = 10, USB_C = 11,
}

-------------------[ Constant Tables ]-------------------

compDisplays = {}
compInvalid = {}
compRoomControls = nil
pendingInput = {}
pendingVolume = {}

-------------------[ Constants ]-------------------

stateDebug = true
strClear = "[Clear]"
roomName = "[Samsung Display]"
maxDisplays = 9
defaultInput = "HDMI1"
volLevel = 0   -- Samsung plugin Volume (integer) after power-on
timerDelay = 5
warmupTime = 7
cooldownTime = 5
lastInput = "HDMI1"
powerState = false
isWarming = false
isCooling = false

timerWarmup = Timer.New()
timerCooldown = Timer.New()
timerPostPower = {}
for idx = 1, maxDisplays do
  timerPostPower[idx] = Timer.New()
end

-------------------[ Functions ]-------------------

-------------------[ Setup ]-------------------

function debugMsg(str) -- print debug messages if stateDebug is true
  if not stateDebug then return end
  print("[" .. roomName .. "] " .. str)
end

function asArray(ctrl) -- always return a numeric-indexed list.
  if not ctrl then return {} end
  if type(ctrl) == "table" and ctrl[1] ~= nil then return ctrl end
  return { ctrl }
end

function forEach(name, fn) -- for Controls[name] normalized via asArray, invoke fn(control, index) for each pin in order.
  for i, ctl in ipairs(asArray(Controls[name])) do fn(ctl, i) end
end

function eachDisplay(idx, fn) -- for each non-nil entry in a comp* table, call fn(index, component); optional idx limits to one slot.
  for i, display in pairs(compDisplays) do
    if display and (idx == nil or idx == i) then fn(i, display) end
  end
end

function getRoomName()
  if Controls['compRoomControls'] and Controls['compRoomControls'].String ~= "" and Controls['compRoomControls'].String ~= strClear then
    local comp = Component.New(Controls['compRoomControls'].String)
    if comp and comp["roomName"] and comp["roomName"].String ~= "" then
      return "[" .. comp["roomName"].String .. "]"
    end
  end
  if Controls.roomName and Controls.roomName.String ~= "" then
    return "[" .. Controls.roomName.String .. "]"
  end
  return "[Samsung Display]"
end

-------------------[ Status ]-------------------

function getStatus() -- txtStatus shows Invalid Components if any compInvalid entry is true, otherwise OK (Value 1/0).
  for _, invalid in pairs(compInvalid) do
    if invalid then
      debugMsg("Invalid components found")
      Controls['txtStatus'].String = "Invalid Components"
      Controls['txtStatus'].Value = 1
      return
    end
  end
  debugMsg("Components are valid")
  Controls['txtStatus'].String = "OK"
  Controls['txtStatus'].Value = 0
end

function setComp(ctl, componentType) -- resolve ctl.String with Component.New; empty/clear clears selector, bad name marks compInvalid pink; else return comp ref.
  if not ctl then
    compInvalid[componentType] = true
    getStatus()
    return nil
  end
  local name = ctl.String
  if not name or name == "" or name == strClear then
    if name == strClear then ctl.String = "" end
    ctl.Color = "white"
    compInvalid[componentType] = false
    getStatus()
    debugMsg("No " .. componentType .. " component selected")
    return nil
  end
  local comp = Component.New(name)
  local ctrlList = comp and Component.GetControls(comp)
  local valid = ctrlList and #ctrlList > 0
  ctl.Color = valid and "white" or "pink"
  compInvalid[componentType] = not valid
  getStatus()
  if not valid then
    ctl.String = "[Invalid Component Selected]"
    debugMsg("ERROR: Invalid component '" .. name .. "' for " .. componentType)
    return nil
  end
  debugMsg("Connected " .. componentType .. ": " .. name)
  return comp
end

-------------------[ Discovery ]-------------------

function fillChoiceList(names)
  table.sort(names)
  table.insert(names, strClear)
  return names
end

function getCompNames()
  debugMsg("Discovering components...")
  local displayNames, roomNames = {}, {}

  for _, comp in pairs(Component.GetComponents()) do
    if comp.Type == compType.displays then
      table.insert(displayNames, comp.Name)
      debugMsg("  Found display: " .. comp.Name)
    elseif comp.Type == compType.roomControls and comp.Name:match("^compRoomControls") then
      table.insert(roomNames, comp.Name)
    end
  end

  local sortedDisplays = fillChoiceList(displayNames)
  forEach("devDisplay", function(ctl)
    ctl.Choices = sortedDisplays
  end)
  debugMsg("Set choices for " .. #asArray(Controls['devDisplay']) .. " display controls")
  debugMsg("Discovery complete - " .. #displayNames .. " display components found")

  if Controls['compRoomControls'] then
    Controls['compRoomControls'].Choices = fillChoiceList(roomNames)
  end
end

-------------------[ Power ]-------------------

function setDisplayOnInput(index, input) -- display index -> input name (HDMI1, HDMI2, etc.)
  local display = compDisplays[index]
  local btn = inputBtnMap[input:gsub("USB%-C", "USB_C")]
  if not display or not btn then return end
  local inputBtn = display[displayControls.inputButtons .. btn]
  if inputBtn then inputBtn:Trigger() end
  pendingInput[index] = input
  timerPostPower[index]:Start(timerDelay)
end

function getDisplayCount()
  local count = 0
  for _ in pairs(compDisplays) do count = count + 1 end
  return count
end

function updateTimerConfig() -- update the warmup and cooldown times based on the room controls component
  if not compRoomControls then
    debugMsg("No room controls component found - Using default timing values")
    return
  end
  local comp = compRoomControls
  local warmup = comp.warmupTime and comp.warmupTime.Value
  local cooldown = comp.cooldownTime and comp.cooldownTime.Value
  if warmup and warmup > 0 then warmupTime = warmup end
  if cooldown and cooldown > 0 then cooldownTime = cooldown end
  debugMsg("Timer config - Warmup: " .. warmupTime .. "s, Cooldown: " .. cooldownTime .. "s")
end

function setPowerRowState(index, poweredOn) -- display index -> powered on state
  local onRow = asArray(Controls['btnPowerOn'])[index]
  local offRow = asArray(Controls['btnPowerOff'])[index]
  if onRow then onRow.Boolean = poweredOn end
  if offRow then offRow.Boolean = not poweredOn end
end

function powerAll(onState) -- powered on state -> power all displays
  debugMsg("Powering all displays: " .. tostring(onState) .. " (Source: Power All)")
  local ctrl = onState and displayControls.powerOn or displayControls.powerOff
  eachDisplay(nil, function(idx, display)
    local pin = display[ctrl]
    if pin then pin:Trigger() end
    if onState then setDisplayOnInput(idx, defaultInput) end
  end)
  powerState = onState
  if onState then lastInput = defaultInput end
end

function powerSingle(index, onState) -- display index -> powered on state
  debugMsg("Powering display " .. index .. " to: " .. tostring(onState) .. " (Source: Single Display)")
  local display = compDisplays[index]
  local ctrl = onState and displayControls.powerOn or displayControls.powerOff
  if display then
    local pin = display[ctrl]
    if pin then pin:Trigger() end
    if onState then setDisplayOnInput(index, defaultInput) end
  end
end

function setPowerControlsEnabled(scope, enabled) -- scope -> all or single display -> enabled state
  if scope == "all" then
    for _, pin in ipairs({"btnPowerOn", "btnPowerOff", "btnPowerToggle", "btnPowerAll"}) do
      forEach(pin, function(ctl) ctl.IsDisabled = not enabled end)
    end
  else
    for _, pin in ipairs({"btnPowerOn", "btnPowerOff", "btnPowerToggle"}) do
      local row = asArray(Controls[pin])[scope]
      if row then row.IsDisabled = not enabled end
    end
  end
end

function getPowerFB() -- get the power feedback for all displays
  local allOn, count = true, 0
  eachDisplay(nil, function(idx, display)
    count = count + 1
    local powerStatus = display[displayControls.powerStatus]
    local status = powerStatus and powerStatus.Boolean or false
    setPowerRowState(idx, status)
    local toggle = asArray(Controls['btnPowerToggle'])[idx]
    if toggle then toggle.Boolean = status end
    if not status then allOn = false end
  end)
  if count > 0 then
    if Controls['ledDisplayPower'] then Controls['ledDisplayPower'].Boolean = allOn end
    powerState = allOn
    debugMsg("Power feedback updated - Powered: " .. count .. "/" .. getDisplayCount())
  end
end

function setPowerWaitLegend(index, poweringOn) -- display index -> powering on state -> set the wait legend
  local target = poweringOn and Controls['btnPowerOff'] or Controls['btnPowerOn']
  local row = asArray(target)[index]
  if row then row.Legend = "Please\nwait" end
end

function resetButtonLegends(index) -- display index -> reset the button legends
  debugMsg("Resetting button legends for [ Display " .. index .. "]")
  local onRow = asArray(Controls['btnPowerOn'])[index]
  local offRow = asArray(Controls['btnPowerOff'])[index]
  if onRow then onRow.Legend = "On" end
  if offRow then offRow.Legend = "Off" end
end

function beginPowerTransition(scope, on) -- scope -> all or single display -> powering on state
  local allScope = (scope == "all")
  debugMsg("Powering " .. (on and "on" or "off") .. " " .. (allScope and "all displays" or ("display " .. scope))
    .. " (Source: " .. (allScope and "Power All Button" or (on and "Power On Button" or "Power Off Button")) .. ")")
  if on and not allScope then pendingVolume[scope] = true end
  if allScope then powerAll(on) else powerSingle(scope, on) end
  setPowerControlsEnabled(allScope and "all" or scope, false)
  if not allScope then setPowerWaitLegend(scope, on) end
  if on then
    isWarming = true
    if Controls['ledDisplayWarming'] then Controls['ledDisplayWarming'].Boolean = true end
    timerWarmup:Start(warmupTime)
  else
    isCooling = true
    if Controls['ledDisplayCooling'] then Controls['ledDisplayCooling'].Boolean = true end
    timerCooldown:Start(cooldownTime)
  end
end

function endPowerTransition(phase) -- phase -> warmup or cooldown -> end the power transition
  debugMsg((phase == "warmup" and "Warmup" or "Cooldown") .. " period ended (Source: Timer)")
  setPowerControlsEnabled("all", true)
  forEach("devDisplay", function(_, idx) resetButtonLegends(idx) end)
  if phase == "warmup" then
    isWarming = false
    if Controls['ledDisplayWarming'] then Controls['ledDisplayWarming'].Boolean = false end
    timerWarmup:Stop()
  else
    isCooling = false
    if Controls['ledDisplayCooling'] then Controls['ledDisplayCooling'].Boolean = false end
    timerCooldown:Stop()
  end
end

-------------------[ Components ]-------------------

function setupDisplayEvents(index)
  local display = compDisplays[index]
  if not display or not display[displayControls.powerStatus] then return end
  display[displayControls.powerStatus].EventHandler = function()
    getPowerFB()
  end
  debugMsg("Registered: power status handler for display " .. index)
end

function setcompDisplay(index)
  local selector = asArray(Controls['devDisplay'])[index]
  if not selector then return end
  compDisplays[index] = setComp(selector, "Display [" .. index .. "]")
  if compDisplays[index] then
    debugMsg("Successfully set up display component " .. index)
    setupDisplayEvents(index)
    getPowerFB()
  else
    debugMsg("Failed to set up display component " .. index)
  end
end

function setcompRoomControls()
  debugMsg("Setting room controls component")
  compRoomControls = setComp(Controls['compRoomControls'], "Room Controls")
  if compRoomControls then
    updateTimerConfig()
    local roomNameCtrl = compRoomControls["roomName"]
    if roomNameCtrl and roomNameCtrl.String ~= "" then
      roomName = "[" .. roomNameCtrl.String .. "]"
      debugMsg("Room name updated to: " .. roomName)
    end
  end
end

-------------------[ Event Handlers ]-------------------

timerWarmup.EventHandler = function() endPowerTransition("warmup") end
timerCooldown.EventHandler = function() endPowerTransition("cooldown") end

for idx = 1, maxDisplays do
  timerPostPower[idx].EventHandler = function()
    local display = compDisplays[idx]
    local input = pendingInput[idx]
    pendingInput[idx] = nil
    if display and input then
      local btn = inputBtnMap[input:gsub("USB%-C", "USB_C")]
      local expected = input == "USB_C" and "USB-C" or input == "S_Video" and "S-Video" or input:gsub("(%a+)(%d+)", "%1 %2")
      local inputRead = display[displayControls.inputCurrent]
      local current = inputRead and inputRead.String or ""
      if btn and current ~= expected then
        local retryBtn = display[displayControls.inputButtons .. btn]
        if retryBtn then retryBtn:Trigger() end
      end
    end
    if display and pendingVolume[idx] then
      pendingVolume[idx] = nil
      debugMsg("Setting volume to " .. volLevel .. " for display " .. idx .. " (Source: Timer)")
      local vol = display[displayControls.vol]
      if vol then vol.Value = volLevel end
    end
    timerPostPower[idx]:Stop()
  end
end

if Controls['compRoomControls'] then
  Controls['compRoomControls'].EventHandler = setcompRoomControls
end

if Controls['btnPowerAll'] then
  Controls['btnPowerAll'].EventHandler = function(ctl)
    if ctl.Boolean then beginPowerTransition("all", true) else beginPowerTransition("all", false) end
  end
end

forEach("btnPowerOn", function(ctl, i)
  ctl.EventHandler = function() beginPowerTransition(i, true) end
end)
forEach("btnPowerOff", function(ctl, i)
  ctl.EventHandler = function() beginPowerTransition(i, false) end
end)
forEach("btnPowerToggle", function(ctl, i)
  ctl.EventHandler = function(c)
    if c.Boolean then beginPowerTransition(i, true) else beginPowerTransition(i, false) end
  end
end)
forEach("devDisplay", function(ctl, i)
  ctl.EventHandler = function() setcompDisplay(i) end
end)

-------------------[ Always Run ]-------------------

function funcInit()
  roomName = getRoomName()
  debugMsg("=== Initialization Started ===")
  debugMsg("Configuration: roomName=" .. roomName .. ", debugging=" .. tostring(stateDebug))

  if not Controls['txtStatus'] or not Controls['devDisplay'] then
    print("ERROR: Missing required controls (txtStatus, devDisplay)")
    if Controls['txtStatus'] then
      Controls['txtStatus'].String = "INIT FAILED"
      Controls['txtStatus'].Value = 2
    end
    return
  end

  getCompNames()
  setcompRoomControls()
  forEach("devDisplay", function(_, idx) setcompDisplay(idx) end) -- "_" == only need index, control is ignored
  getPowerFB()

  debugMsg("=== Initialization Complete ===")
  debugMsg("Ready for operation - " .. getDisplayCount() .. " displays")
end

funcInit()
