--[[
  Samsung DisplayController (Single) - Q-SYS Control Script
  Author: Nikolas Smith, Q-SYS
  Date: 2026-12-31
  Version: 2.2
  Firmware Req: 10.2.0

  One Samsung display plugin instance — power, input switch, volume after warm-up.
  Schematic: scalar devDisplay, btnPowerOn / btnPowerOff / btnPowerToggle.
  Per On/Off booleans follow reported PowerStatus (setPowerRowState).
]]--

-------------------[ Configuration ]-------------------

compType = {
  displays     = "%PLUGIN%_bd0a5e74-c1bf-48ee-8574-e42e1e7b2bb9_%FP%_31e2e2d7be2243768d2bd9c853a6295c",
  roomControls = "device_controller_script",
}

displayControls = {
  powerOn      = "PowerOn",
  powerOff     = "PowerOff",
  powerStatus  = "PowerStatus",
  inputCurrent = "Input",
  inputButtons = "InputButtons",
  vol          = "Volume",
}

inputBtnMap = {
  HDMI1 = 1, HDMI2 = 2, HDMI3 = 3, HDMI4 = 4,
  DisplayPort1 = 5, DisplayPort2 = 6, DisplayPort3 = 7,
  DTV = 8, S_Video = 9, Component = 10, USB_C = 11,
}

-------------------[ Constant Tables ]-------------------

compDisplay = nil
compInvalid = {}
compRoomControls = nil
pendingInput = nil
pendingVolume = false

-------------------[ Constants ]-------------------

stateDebug = true
strClear = "[Clear]"
roomName = "[Samsung Display]"
defaultInput = "HDMI1"
volLevel = 0
timerDelay = 5
warmupTime = 7
cooldownTime = 5
lastInput = "HDMI1"
powerState = false
isWarming = false
isCooling = false

timerWarmup = Timer.New()
timerCooldown = Timer.New()
timerPostPower = Timer.New()

-------------------[ Functions ]-------------------

-------------------[ Setup ]-------------------

function debugMsg(str)
  if not stateDebug then return end
  print("[" .. roomName .. "] " .. str)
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

function getStatus()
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

function setComp(ctl, componentType)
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

  if Controls['devDisplay'] then Controls['devDisplay'].Choices = fillChoiceList(displayNames) end
  debugMsg("Discovery complete - " .. #displayNames .. " display components found")

  if Controls['compRoomControls'] then
    Controls['compRoomControls'].Choices = fillChoiceList(roomNames)
  end
end

-------------------[ Power ]-------------------

function setDisplayOnInput(input)
  if not compDisplay then return end
  local btn = inputBtnMap[input:gsub("USB%-C", "USB_C")]
  if not btn then return end
  local inputBtn = compDisplay[displayControls.inputButtons .. btn]
  if inputBtn then inputBtn:Trigger() end
  pendingInput = input
  timerPostPower:Start(timerDelay)
end

function updateTimerConfig()
  if not compRoomControls then
    debugMsg("No room controls component found - Using default timing values")
    return
  end
  local warmup = compRoomControls.warmupTime and compRoomControls.warmupTime.Value
  local cooldown = compRoomControls.cooldownTime and compRoomControls.cooldownTime.Value
  if warmup and warmup > 0 then warmupTime = warmup end
  if cooldown and cooldown > 0 then cooldownTime = cooldown end
  debugMsg("Timer config - Warmup: " .. warmupTime .. "s, Cooldown: " .. cooldownTime .. "s")
end

function setPowerRowState(poweredOn)
  if Controls['btnPowerOn'] then Controls['btnPowerOn'].Boolean = poweredOn end
  if Controls['btnPowerOff'] then Controls['btnPowerOff'].Boolean = not poweredOn end
end

function powerDisplay(onState)
  debugMsg("Power display: " .. tostring(onState))
  if not compDisplay then return end
  local ctrl = onState and displayControls.powerOn or displayControls.powerOff
  local pin = compDisplay[ctrl]
  if pin then pin:Trigger() end
  if onState then
    setDisplayOnInput(defaultInput)
    lastInput = defaultInput
  end
  powerState = onState
end

function setPowerControlsEnabled(enabled)
  for _, pin in ipairs({"btnPowerOn", "btnPowerOff", "btnPowerToggle"}) do
    if Controls[pin] then Controls[pin].IsDisabled = not enabled end
  end
end

function getPowerFB()
  if not compDisplay then return end
  local powerStatus = compDisplay[displayControls.powerStatus]
  local status = powerStatus and powerStatus.Boolean or false
  setPowerRowState(status)
  if Controls['btnPowerToggle'] then Controls['btnPowerToggle'].Boolean = status end
  if Controls['ledDisplayPower'] then Controls['ledDisplayPower'].Boolean = status end
  powerState = status
  debugMsg("Power feedback: " .. tostring(status))
end

function setPowerWaitLegend(poweringOn)
  local target = poweringOn and Controls['btnPowerOff'] or Controls['btnPowerOn']
  if target then target.Legend = "Please\nwait" end
end

function resetButtonLegends()
  if Controls['btnPowerOn'] then Controls['btnPowerOn'].Legend = "On" end
  if Controls['btnPowerOff'] then Controls['btnPowerOff'].Legend = "Off" end
end

function beginPowerTransition(on)
  debugMsg("Power " .. (on and "on" or "off") .. " (Source: " .. (on and "Power On" or "Power Off") .. ")")
  if on then pendingVolume = true end
  powerDisplay(on)
  setPowerControlsEnabled(false)
  setPowerWaitLegend(on)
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

function endPowerTransition(phase)
  debugMsg((phase == "warmup" and "Warmup" or "Cooldown") .. " period ended (Source: Timer)")
  setPowerControlsEnabled(true)
  resetButtonLegends()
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

function setupDisplayEvents()
  if not compDisplay or not compDisplay[displayControls.powerStatus] then return end
  compDisplay[displayControls.powerStatus].EventHandler = function()
    getPowerFB()
  end
  debugMsg("Registered: power status handler")
end

function setcompDisplay()
  if not Controls['devDisplay'] then return end
  compDisplay = setComp(Controls['devDisplay'], "Display")
  if compDisplay then
    setupDisplayEvents()
    getPowerFB()
  else
    debugMsg("Failed to set up display component")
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

timerPostPower.EventHandler = function()
  local display = compDisplay
  local input = pendingInput
  pendingInput = nil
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
  if display and pendingVolume then
    pendingVolume = false
    debugMsg("Setting volume to " .. volLevel .. " (Source: Timer)")
    local vol = display[displayControls.vol]
    if vol then vol.Value = volLevel end
  end
  timerPostPower:Stop()
end

if Controls['compRoomControls'] then
  Controls['compRoomControls'].EventHandler = setcompRoomControls
end

if Controls['btnPowerOn'] then
  Controls['btnPowerOn'].EventHandler = function() beginPowerTransition(true) end
end
if Controls['btnPowerOff'] then
  Controls['btnPowerOff'].EventHandler = function() beginPowerTransition(false) end
end
if Controls['btnPowerToggle'] then
  Controls['btnPowerToggle'].EventHandler = function(c)
    if c.Boolean then beginPowerTransition(true) else beginPowerTransition(false) end
  end
end
if Controls['devDisplay'] then
  Controls['devDisplay'].EventHandler = setcompDisplay
end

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
  setcompDisplay()
  getPowerFB()

  debugMsg("=== Initialization Complete ===")
  debugMsg("Ready for operation" .. (compDisplay and "" or " (no display bound)"))
end

funcInit()