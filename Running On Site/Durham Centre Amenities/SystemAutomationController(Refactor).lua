--[[
  System Automation Controller - Q-SYS Control Script
  Author: Nikolas Smith, Q-SYS
  Version: 2.3 | Date: 2026-12-06
  Firmware Req: 10.4
  Power, audio, video privacy (off.hook), displays, motion, multi-gain, ACPR
  2.3: each decision stated once (presets, config, one-or-all loops, handler wiring)
]]--

-------------------[ Configuration ]-------------------

componentTypes = {
    callSync    = "call_sync",
    videoBridge = "usb_uvc",
    displays    = "%PLUGIN%_bd0a5e74-c1bf-48ee-8574-e42e1e7b2bb9_%FP%_31e2e2d7be2243768d2bd9c853a6295c",
    gains       = "gain",
    systemMute  = "system_mute",
    camACPR     = "%PLUGIN%_6ddbd63b-ebb6-43ed-9c5a-9a7d6dac6f37_%FP%_22bcd2049cd1e9c1f02a4e76655c2db4",
  }
  
  -- room presets: every preset starts from presetBase, then applies its overrides
  presetNames = { "Conference Room", "Huddle Room", "Default", "Custom Room", "User Defined" }
  presetBase = {
    debug = true, warmupTime = 10, cooldownTime = 5, motionTimeout = 300, gracePeriod = 30,
    defaultProgramVolume = 0.7, defaultMicVolume = 0.5, defaultGainVolume = 0.7,
  }
  presetOverrides = {
    ["Conference Room"] = { warmupTime = 15, cooldownTime = 10, motionTimeout = 600, gracePeriod = 60 },
    ["Huddle Room"]     = { debug = false, warmupTime = 5, cooldownTime = 3, defaultProgramVolume = 0.6 },
  }
  
  gainTypeAssignment = {
    ["Conference Room"] = { "Program", "Mic", "Mic", "Mic", "Mic", "Mic", "Mic", "Mic", "Gain", "Gain", "Gain", "Gain" },
    ["Huddle Room"]     = { "Program", "Gain", "Gain", "Gain", "Mic", "Mic", "Mic" },
    ["Custom Room"]     = { "Program", "Mic", "Mic", "Mic", "Gain", "Gain", "Gain", "Gain", "Gain" },
    ["Default"]         = { "Program", "Gain", "Gain", "Gain", "Mic", "Mic", "Mic", "Mic" },
  }
  
  btnMuteShell = "button-square-red-big-icon"
  gainTypeIcon = { Mic = "iconmicoutline", Program = "iconvolumemuteoutline", Gain = "iconvolumemuteoutline" }
  
  motionChoices = { "Motion On/Off", "Motion Off", "Motion Disabled" }
  
  -- User Defined value controls -> config keys
  configValueMaps = {
    { control = "warmupTime",           config = "warmupTime" },
    { control = "cooldownTime",         config = "cooldownTime" },
    { control = "motionTimeout",        config = "motionTimeout" },
    { control = "motionGracePeriod",    config = "gracePeriod" },
    { control = "defaultProgramVolume", config = "defaultProgramVolume" },
    { control = "defaultMicVolume",     config = "defaultMicVolume" },
    { control = "defaultGainVolume",    config = "defaultGainVolume" },
  }
  
  -------------------[ Constant Tables ]-------------------
  
  compInvalid = {}
  compCallSync = nil
  compVideoBridge = {}
  compGains = {}
  compDisplays = {}
  compSystemMute = nil
  compCamACPR = nil
  
  -------------------[ Constants ]-------------------
  
  stateDebug = true
  strClear = "[Clear]"
  roomName = "[Unknown]"
  config = {}         -- active preset; the single source of truth for timings and volumes
  defaultConfigs = {}
  
  timerMotion, timerGrace, timerWarmup, timerCooldown  = Timer.New(), Timer.New(), Timer.New(), Timer.New()
  -------------------[ Functions ]-------------------
  -------------------[ Setup ]-------------------
  
  function debugMsg(str) -- print debug messages if stateDebug is true
    if stateDebug then print(roomName .. " " .. str) end
  end
  
  function asArray(ctrl) -- always return a numeric-indexed list.
    if not ctrl then return {} end
    if type(ctrl) == "table" and ctrl[1] ~= nil then return ctrl end
    return { ctrl }
  end
  
  function forEach(name, fn) -- for Controls[name] normalized via asArray, invoke fn(control, index) for each pin in order.
    for i, ctl in ipairs(asArray(Controls[name])) do fn(ctl, i) end
  end
  
  function eachComp(list, idx, fn) -- for each non-nil entry in a comp* table, call fn(index, component); optional idx limits to one slot.
    for i, comp in pairs(list) do
      if comp ~= nil and (idx == nil or idx == i) then fn(i, comp) end
    end
  end
  
  function validateControls() -- abort init if any required pin is missing from Controls; optional pins are checked where used, not here.
    local missing = {}
    for _, name in ipairs({
      "roomName", "txtStatus","btnSystemOnOff", "btnSystemOn", "btnSystemOff",
      "ledSystemPower", "ledSystemWarming", "ledSystemCooling", "btnAudioPrivacy",
      "ledMotionIn", "ledMotionTimeoutActive", "ledMotionGraceActive", "txtMotionMode",
    }) do
      if not Controls[name] then table.insert(missing, name) end
    end
    if #missing == 0 then return true end
    print("ERROR: Missing controls: " .. table.concat(missing, ", "))
    return false
  end
  -------------------[ Presets ]-------------------
  
  function buildPreset(roomType) -- merge presetBase + room overrides into one table; User Defined also copies current value-pin numbers into that table.
    local preset = {}
    for key, val in pairs(presetBase) do preset[key] = val end
    for key, val in pairs(presetOverrides[roomType] or {}) do preset[key] = val end
    if roomType == "User Defined" then
      for _, map in ipairs(configValueMaps) do
        if Controls[map.control] then preset[map.config] = Controls[map.control].Value end
      end
    end
    return preset
  end
  
  function applyActiveConfig(roomType) -- point global config at the built preset for roomType (or Default) and mirror config.debug into stateDebug.
    config = defaultConfigs[roomType] or defaultConfigs["Default"]
    stateDebug = config.debug ~= false
  end
  
  function updateConfigValueControls(roomType) -- push defaultConfigs[roomType] into each timing/volume value pin; lock pins unless preset is User Defined.
    for _, map in ipairs(configValueMaps) do
      if Controls[map.control] then
        Controls[map.control].Value = defaultConfigs[roomType][map.config]
        Controls[map.control].IsDisabled = roomType ~= "User Defined"
      end
    end
  end
  
  function initConfigPresets() -- pre-build every named preset into defaultConfigs, then activate the room-type selector (or Default).
    for _, name in ipairs(presetNames) do defaultConfigs[name] = buildPreset(name) end
    applyActiveConfig(Controls['selDefaultConfigs'] and Controls['selDefaultConfigs'].String or "Default")
  end
  
  -------------------[ Status ]-------------------
  
  function getStatus() -- txtStatus shows Invalid Components if any compInvalid entry is true, otherwise OK (Value 1/0).
    for _, invalid in pairs(compInvalid) do
      if invalid then
        Controls['txtStatus'].String = "Invalid Components"
        Controls['txtStatus'].Value = 1
        return
      end
    end
    Controls['txtStatus'].String = "OK"
    Controls['txtStatus'].Value = 0
  end
  
  function setComp(ctl, componentType) -- resolve ctl.String with Component.New; empty/clear clears selector, bad name marks compInvalid pink; else return comp ref.
    local name = ctl.String
    if name == "" or name == strClear then
      ctl.String = ""
      ctl.Color = "white"
      compInvalid[componentType] = false
      getStatus()
      debugMsg("No " .. componentType .. " selected")
      return nil
    end
    local comp = Component.New(name)
    if #Component.GetControls(comp) < 1 then
      ctl.String = "[Invalid Component Selected]"
      ctl.Color = "pink"
      compInvalid[componentType] = true
      getStatus()
      debugMsg("ERROR: Invalid " .. componentType .. ": " .. name)
      return nil
    end
    ctl.Color = "white"
    compInvalid[componentType] = false
    getStatus()
    debugMsg("Connected " .. componentType .. ": " .. name)
    return comp
  end
  
  -------------------[ Notifications ]-------------------
  
  function publishNotification() -- build a snapshot table (power, privacy, per-gain level/mute, ACPR) and Notifications.Publish when txtNotificationID is set.
    if not Controls['txtNotificationID'] or Controls['txtNotificationID'].String == "" then return end
    local btnVBs = asArray(Controls['btnVideoPrivacy'])
    local systemState = {
      RoomName      = roomName,
      PowerState    = Controls['ledSystemPower'].Boolean,
      SystemWarming = Controls['ledSystemWarming'].Boolean,
      SystemCooling = Controls['ledSystemCooling'].Boolean,
      AudioPrivacy  = Controls['btnAudioPrivacy'].Boolean,
      VideoPrivacy  = btnVBs[1] ~= nil and btnVBs[1].Boolean or false,
      ACPRState     = compCamACPR ~= nil and compCamACPR["TrackingBypass"].Boolean or false,
      Timestamp     = os.time(),
      GainControls  = {},
    }
    eachComp(compGains, nil, function(i, gain)
      systemState.GainControls[i] = { Level = gain["gain"].Position, Muted = gain["mute"].Boolean }
    end)
    Notifications.Publish(Controls['txtNotificationID'].String, systemState)
  end
  
  -------------------[ Discovery ]-------------------
  
  function getComponentNames() -- match design components to componentTypes, sort names, append [Clear], assign Choices on every selector pin.
    local names = {}
    for key in pairs(componentTypes) do names[key] = {} end
    for _, comp in pairs(Component.GetComponents()) do
      for key, compType in pairs(componentTypes) do
        if comp.Type == compType then table.insert(names[key], comp.Name) end
      end
    end
    for _, list in pairs(names) do table.sort(list); table.insert(list, strClear) end
    if Controls['compCallSync'] then Controls['compCallSync'].Choices = names.callSync end
    if Controls['compSystemMute'] then Controls['compSystemMute'].Choices = names.systemMute end
    if Controls['compACPR'] then Controls['compACPR'].Choices = names.camACPR end
    forEach('compVideoBridge', function(ctl) ctl.Choices = names.videoBridge end)
    forEach('compGains', function(ctl) ctl.Choices = names.gains end)
    forEach('devDisplays', function(ctl) ctl.Choices = names.displays end)
    debugMsg("Discovery: " .. (#names.callSync - 1) .. " callSync, " .. (#names.videoBridge - 1) .. " videoBridge, "
      .. (#names.gains - 1) .. " gains, " .. (#names.displays - 1) .. " displays")
  end
  
  -------------------[ Gain types & visuals ]-------------------
  
  function getGainType(idx) -- get the gain type for the given index
    local types = asArray(Controls['typeGain'])
    if types[idx] then return types[idx].String end
    return idx == 1 and "Program" or "Mic"
  end
  
  function getDefaultVolumeForType(gainType) -- get the default volume % from the config for the given gain type
    if gainType == "Program" then return config.defaultProgramVolume end
    if gainType == "Gain" then return config.defaultGainVolume end
    return config.defaultMicVolume
  end
  
  function setGainTypeAssignments(roomType) -- set the gain type assignments for the active config
    roomType = roomType or (Controls['selDefaultConfigs'] and Controls['selDefaultConfigs'].String) or "Default"
    local assign = gainTypeAssignment[roomType] or gainTypeAssignment["Default"]
    forEach('typeGain', function(ctl, i)
      if assign[i] then
        ctl.String = i == 1 and "Program" or assign[i]
        ctl.IsDisabled = i == 1
      end
    end)
  end
  
  function updateVolumeVisuals(idx) -- update the UI visuals for the gain at index idx
    local fader = asArray(Controls['knbVolumeFader'])[idx]
    local mute = asArray(Controls['btnVolumeMute'])[idx]
    if not fader or not mute then return end
    local meterClass = mute.Boolean and "meter-muted" or "meter"
    local muteClass = btnMuteShell .. " " .. (gainTypeIcon[getGainType(idx)] or gainTypeIcon.Program)
    if fader.CssClass ~= meterClass then fader.CssClass = meterClass end
    if mute.CssClass ~= muteClass then mute.CssClass = muteClass end
  end
  
  function getGainCount() -- count the number of populated gain slots
    local count = 0
    for _ in pairs(compGains) do count = count + 1 end
    return count
  end
  
  -------------------[ Volume ]-------------------
  -- gainIndex = nil means all gains
  
  function applyVolumeDefaults() -- set all gain levels to the active config's default level
    debugMsg("Applying volume defaults from typeGain")
    eachComp(compGains, nil, function(i, gain)
      local gainType = getGainType(i)
      gain["gain"].Position = getDefaultVolumeForType(gainType)
      updateVolumeVisuals(i)
      debugMsg("Default " .. gainType .. " (" .. gain["gain"].Position .. ") -> gain " .. i)
    end)
  end
  
  function setVolume(level, gainIndex) -- set gain level when bound; always drive knbVolumeFader to level so UI matches commanded level.
    eachComp(compGains, gainIndex, function(i, gain)
      gain["gain"].Position = level
      updateVolumeVisuals(i)
    end)
    publishNotification()
  end
  
  function setMute(muteState, gainIndex) -- set gain mute when bound; always drive btnVolumeMute to state so UI matches commanded mute.
    eachComp(compGains, gainIndex, function(i, gain)
      gain["mute"].Boolean = muteState
      updateVolumeVisuals(i)
    end)
    publishNotification()
  end
  
  function setVolumeUpDown(direction, pressed, gainIndex)  -- While held, drive stepper.increase/decrease on gain block(s); first press also clears hardware mute.
    local action = direction == "up" and "stepper.increase" or "stepper.decrease"
    eachComp(compGains, gainIndex, function(i, gain)
      gain[action].Boolean = pressed
      if pressed then gain["mute"].Boolean = false end
      updateVolumeVisuals(i)
    end)
    publishNotification()
  end
  
  function getVolumeLvl(idx) -- copy bound gain's gain.Position to knbVolumeFader[idx] only when different (break handler loop).
    local fader = asArray(Controls['knbVolumeFader'])[idx]
    if compGains[idx] == nil or not fader then return end
    fader.Position = compGains[idx]["gain"].Position
    updateVolumeVisuals(idx)
    publishNotification()
  end
  
  function getVolumeMute(idx) -- copy bound gain's mute.Boolean to btnVolumeMute[idx] only when different (break handler loop).
    local mute = asArray(Controls['btnVolumeMute'])[idx]
    if compGains[idx] == nil or not mute then return end
    local muteState = compGains[idx]["mute"].Boolean
    -- feedback loop: gain mute EventHandler -> this function -> script mute button
    if mute.Boolean ~= muteState then mute.Boolean = muteState end
    updateVolumeVisuals(idx)
    publishNotification()
  end
  
  -------------------[ Call sync & privacy ]-------------------
  
  function getCallSyncMute() -- set call sync mute when bound; always drive btnAudioPrivacy to state so UI matches commanded privacy.
    if compCallSync == nil then return end
    local muteState = compCallSync["mute"].Boolean
    debugMsg("Call Sync mute: " .. tostring(muteState))
    -- feedback loop: call sync mute EventHandler -> script audio privacy button
    if Controls['btnAudioPrivacy'].Boolean ~= muteState then Controls['btnAudioPrivacy'].Boolean = muteState end
  end
  
  function setCallSyncMute(state) -- set call sync mute when bound; always drive btnAudioPrivacy to state so UI matches commanded privacy.
    if compCallSync ~= nil then
      debugMsg("Setting Call Sync mute: " .. tostring(state))
      compCallSync["mute"].Boolean = state
    end
    Controls['btnAudioPrivacy'].Boolean = state
    publishNotification()
  end
  
  function setVideoPrivacy(state, idx) -- Write toggle.privacy on one bridge (idx) or every bound usb_uvc when idx is nil.
    eachComp(compVideoBridge, idx, function(_, bridge) bridge["toggle.privacy"].Boolean = state end)
    publishNotification()
  end
  
  function getVideoBridgePrivacy(idx) -- feedback: bridge privacy EventHandler -> script video privacy button
    if compVideoBridge[idx] == nil then return end
    local privacyState = compVideoBridge[idx]["toggle.privacy"].Boolean
    debugMsg("Video bridge [" .. idx .. "] privacy: " .. tostring(privacyState))
    local btns = asArray(Controls['btnVideoPrivacy'])
    local btn = btns[idx] or (#btns == 1 and btns[1])
    -- feedback loop: bridge privacy EventHandler -> script video privacy button
    if btn and btn.Boolean ~= privacyState then btn.Boolean = privacyState end
  end
  
  function setACPRLegend() -- update ACPR tracking bypass legend based on state/disabled
    local bypass = compCamACPR["TrackingBypass"]
    bypass.Legend = bypass.IsDisabled and "Disabled" or (bypass.Boolean and "Off" or "Auto")
  end
  
  function getCallSyncHook() -- sync call sync off.hook/mute to video bridge privacy and ACPR tracking
    if compCallSync == nil then return end
    local offHook = compCallSync["off.hook"].Boolean
    getCallSyncMute()
    setVideoPrivacy(not offHook)
    for i in pairs(compVideoBridge) do getVideoBridgePrivacy(i) end
    if compCamACPR ~= nil then
      compCamACPR["TrackingBypass"].IsDisabled = not offHook
      compCamACPR["TrackingBypass"].Boolean = not offHook
      setACPRLegend()
    end
    publishNotification()
  end
  
  function endCalls() -- trigger call decline when call sync component is bound
    if compCallSync ~= nil then compCallSync["call.decline"]:Trigger() end
  end
  
  -------------------[ Components ]-------------------
  
  function setcompCallSync() -- bind call sync component; off.hook/mute changes on block refresh script buttons.
    compCallSync = setComp(Controls['compCallSync'], "Call Sync")
    if compCallSync ~= nil then
      compCallSync["off.hook"].EventHandler = getCallSyncHook
      compCallSync["mute"].EventHandler = getCallSyncMute
      getCallSyncHook()
    end
  end
  
  function setcompVideoBridge(idx) -- bind video bridge selector slot idx; privacy changes on block refresh script button.
    compVideoBridge[idx] = setComp(asArray(Controls['compVideoBridge'])[idx], "Video Bridge [" .. idx .. "]")
    if compVideoBridge[idx] ~= nil then
      compVideoBridge[idx]["toggle.privacy"].EventHandler = function() getVideoBridgePrivacy(idx) end
      getVideoBridgePrivacy(idx)
    end
  end
  
  function setcompGain(idx) -- bind gain selector slot idx; level/mute changes on block refresh script fader and mute button.
    compGains[idx] = setComp(asArray(Controls['compGains'])[idx], "Gain [" .. idx .. "]")
    if compGains[idx] ~= nil then
      compGains[idx]["gain"].EventHandler = function() getVolumeLvl(idx) end
      compGains[idx]["mute"].EventHandler = function() getVolumeMute(idx) end
      getVolumeLvl(idx)
      getVolumeMute(idx)
    end
  end
  
  function setcompSystemMute() -- Optional pin: resolve system_mute component only (no block feedback handlers).
    if Controls['compSystemMute'] then compSystemMute = setComp(Controls['compSystemMute'], "System Mute") end
  end
  
  function setcompCamACPR() -- Bind ACPR plugin; TrackingBypass toggles legend; initial state follows call sync off.hook.
    if not Controls['compACPR'] then return end
    compCamACPR = setComp(Controls['compACPR'], "Camera ACPR")
    if compCamACPR ~= nil then
      compCamACPR["TrackingBypass"].EventHandler = function()
        debugMsg("ACPR Tracking Bypass: " .. tostring(compCamACPR["TrackingBypass"].Boolean))
        setACPRLegend()
      end
      getCallSyncHook()
    end
  end
  
  function setcompDisplay(idx) -- Bind display plugin selector slot idx (power triggers only; no ongoing feedback).
    compDisplays[idx] = setComp(asArray(Controls['devDisplays'])[idx], "Display [" .. idx .. "]")
  end
  
  function setSystemMute(state) -- Forward mute Boolean to system_mute component when that optional block is bound.
    if compSystemMute ~= nil then compSystemMute["mute"].Boolean = state end
  end
  
  -------------------[ Displays ]-------------------
  
  function powerDisplays(on) -- Fire PowerOn or PowerOff trigger on every bound display plugin instance.
    local trig = on and "PowerOn" or "PowerOff"
    eachComp(compDisplays, nil, function(_, display) display[trig]:Trigger() end)
  end
  
  -------------------[ System power ]-------------------
  
  function enablePowerControls(enabled) -- Lock or unlock all power buttons (used during warmup/cooldown).
    Controls['btnSystemOnOff'].IsDisabled = not enabled
    Controls['btnSystemOn'].IsDisabled = not enabled
    Controls['btnSystemOff'].IsDisabled = not enabled
  end
  
  function setSystemPowerFB(powerState) -- Set power LED, buttons, and power state feedback.
    Controls['ledSystemPower'].Boolean = powerState
    Controls['btnSystemOnOff'].Boolean = powerState
    Controls['btnSystemOn'].Boolean = powerState
    Controls['btnSystemOff'].Boolean = not powerState
  end
  
  function powerOn(sourceTag) -- Start warmup timer, enable AV (defaults, unmute non-policy paths, audio privacy on, displays on); video privacy stays with off.hook.
    debugMsg("[Power] On (" .. (sourceTag or "User") .. ")")
    if Controls['btnSystemOnTrig'] then Controls['btnSystemOnTrig']:Trigger() end
    enablePowerControls(false)
    Controls['ledSystemWarming'].Boolean = true
    timerWarmup:Start(config.warmupTime)
    setSystemPowerFB(true)
    applyVolumeDefaults()
    setMute(false)
    setCallSyncMute(true)
    powerDisplays(true)
    publishNotification()
  end
  
  function powerOff(sourceTag, manualOff) -- Cooldown timer, power FB off, privacy on, mute all non-Mic gains, displays off, decline calls; Mic mutes unchanged.
    debugMsg("[Power] Off (" .. (sourceTag or "User") .. ")")
    if Controls['btnSystemOffTrig'] then Controls['btnSystemOffTrig']:Trigger() end
    enablePowerControls(false)
    Controls['ledSystemCooling'].Boolean = true
    timerCooldown:Start(config.cooldownTime)
    setSystemPowerFB(false)
    setCallSyncMute(true)
    eachComp(compGains, nil, function(i) if getGainType(i) ~= "Mic" then setMute(true, i) end end)
    powerDisplays(false)
    endCalls()
    -- manualOff: after explicit user off (toggle/off button), block motion power-on until gracePeriod expires
    if manualOff then 
      Controls['ledMotionGraceActive'].Boolean = true
      timerGrace:Start(config.gracePeriod)
    end
    publishNotification()
  end
  
  -------------------[ Motion ]-------------------
  
  function getMotion() -- Check motion mode and power state; if Motion On/Off and power off, power on. If Motion Off, start motion timeout.
    local mode = Controls['txtMotionMode'].String
    debugMsg("[Motion] check")
    if Controls['ledMotionIn'].Boolean then
      Controls['ledMotionTimeoutActive'].Boolean = false
      timerMotion:Stop()
      if mode == "Motion On/Off" and not Controls['ledSystemPower'].Boolean and not Controls['ledMotionGraceActive'].Boolean then
        debugMsg("[Motion] Power on from motion")
        powerOn("Motion")
      end
    elseif mode == "Motion On/Off" or mode == "Motion Off" then
      debugMsg("[Motion] Starting off timer")
      Controls['ledMotionTimeoutActive'].Boolean = true
      timerMotion:Start(config.motionTimeout)
    end
  end
  
  -------------------[ Fire alarm ]-------------------
  
  function setFireAlarm(alarmState) -- system mute on and displays off; clearing alarm restores displays only if room power LED is on.
    if alarmState or Controls['ledSystemPower'].Boolean then
      setSystemMute(alarmState)
      powerDisplays(not alarmState)
    end
  end
  
  -------------------[ Event Handlers ]-------------------
  
  timerMotion.EventHandler = function() -- motionTimeout elapsed: clear timeout LED and powerOff
    debugMsg("[Motion] Timeout")
    Controls['ledMotionTimeoutActive'].Boolean = false
    timerMotion:Stop()
    powerOff("Motion timeout")
  end
  
  timerGrace.EventHandler = function() -- manual-off grace ended: clear grace LED so motion can power on again
    debugMsg("Grace period ended")
    Controls['ledMotionGraceActive'].Boolean = false
    timerGrace:Stop()
  end
  
  timerWarmup.EventHandler = function() -- warmupTime elapsed: clear warming LED, unlock power buttons, notify
    debugMsg("Warmup complete")
    Controls['ledSystemWarming'].Boolean = false
    enablePowerControls(true)
    timerWarmup:Stop()
    publishNotification()
  end
  
  timerCooldown.EventHandler = function() -- cooldownTime elapsed: clear cooling LED, unlock power buttons, notify
    debugMsg("Cooldown complete")
    Controls['ledSystemCooling'].Boolean = false
    enablePowerControls(true)
    timerCooldown:Stop()
    publishNotification()
  end
  
  -- power toggle / on / off buttons
  Controls['btnSystemOnOff'].EventHandler = function(ctl)
    if ctl.Boolean then powerOn("btnSystemOnOff") else powerOff("btnSystemOnOff", true) end
  end
  Controls['btnSystemOn'].EventHandler = function() powerOn("btnSystemOn") end
  Controls['btnSystemOff'].EventHandler = function() powerOff("btnSystemOff", true) end
  
  Controls['btnAudioPrivacy'].EventHandler = function(ctl) setCallSyncMute(ctl.Boolean) end
  
  Controls['roomName'].EventHandler = function(ctl) -- wrap String in brackets for roomName global and republish
    roomName = "[" .. ctl.String .. "]"
    debugMsg("Room name updated to: " .. roomName)
    publishNotification()
  end
  
  Controls['ledMotionIn'].EventHandler = getMotion
  
  Controls['compCallSync'].EventHandler = setcompCallSync
  if Controls['compSystemMute'] then Controls['compSystemMute'].EventHandler = setcompSystemMute end
  if Controls['compACPR'] then Controls['compACPR'].EventHandler = setcompCamACPR end
  forEach('compVideoBridge', function(ctl, i) ctl.EventHandler = function() setcompVideoBridge(i) end end)
  forEach('compGains',       function(ctl, i) ctl.EventHandler = function() setcompGain(i) end end)
  forEach('devDisplays',     function(ctl, i) ctl.EventHandler = function() setcompDisplay(i) end end)
  
  -- Operator override; getCallSyncHook still sets privacy from off.hook when calls change
  forEach('btnVideoPrivacy', function(ctl, i) ctl.EventHandler = function(c) setVideoPrivacy(c.Boolean, i) end end)
  
  forEach('knbVolumeFader', function(ctl, i) ctl.EventHandler = function(c) setVolume(c.Position, i) end end)
  forEach('btnVolumeMute',  function(ctl, i) ctl.EventHandler = function(c) setMute(c.Boolean, i) end end)
  forEach('btnVolumeUp',    function(ctl, i) ctl.EventHandler = function(c) setVolumeUpDown("up", c.Boolean, i) end end)
  forEach('btnVolumeDn',    function(ctl, i) ctl.EventHandler = function(c) setVolumeUpDown("down", c.Boolean, i) end end)
  
  forEach('typeGain', function(ctl, i) -- slot 1 skipped; other slots snap hardware level to new type's default
    if i == 1 then return end -- slot 1 is fixed as Program
    ctl.EventHandler = function(c)
      if compGains[i] ~= nil then
        setVolume(getDefaultVolumeForType(c.String), i)
        debugMsg("Type selector -> gain " .. i .. " (" .. c.String .. ")")
      end
      publishNotification()
    end
  end)
  
  if Controls['selDefaultConfigs'] then
    Controls['selDefaultConfigs'].EventHandler = function(ctl) -- switch active config, value pins, gain types, and volumes
      applyActiveConfig(ctl.String)
      updateConfigValueControls(ctl.String)
      setGainTypeAssignments(ctl.String)
      applyVolumeDefaults()
    end
  end
  
  for _, map in ipairs(configValueMaps) do
    if Controls[map.control] then
      Controls[map.control].EventHandler = function(ctl) -- while User Defined preset selected, write pin into defaultConfigs live
        if Controls['selDefaultConfigs'] and Controls['selDefaultConfigs'].String == "User Defined" then
          defaultConfigs["User Defined"][map.config] = ctl.Value
        end
      end
    end
  end
  
  -------------------[ Always Run ]-------------------
  
  function funcInit() -- one-time: validate pins, presets, discovery, handler wiring, and bind components from current selector strings.
    if not validateControls() then
      if Controls['txtStatus'] then
        Controls['txtStatus'].String = "INIT FAILED"
        Controls['txtStatus'].Value = 2
      end
      return
    end
  
    if Controls['selDefaultConfigs'] then
      Controls['selDefaultConfigs'].Choices = presetNames
      if Controls['selDefaultConfigs'].String == "" then Controls['selDefaultConfigs'].String = "Default" end
    end
    initConfigPresets()
    
    roomName = "[" .. Controls['roomName'].String .. "]"
    debugMsg("=== Initialization Started ===" .. " Debug: " .. tostring(stateDebug) .. " Room Name: " .. roomName)
  
    enablePowerControls(true)
    getComponentNames()
  
    Controls['txtMotionMode'].Choices = motionChoices
    forEach('typeGain', function(ctl) ctl.Choices = { "Mic", "Gain" } end)
  
    if Controls['selDefaultConfigs'] then
      updateConfigValueControls(Controls['selDefaultConfigs'].String)
    end
  
    setGainTypeAssignments()
    setcompCallSync()
    setcompSystemMute()
    setcompCamACPR()
    forEach('compVideoBridge', function(_, i) setcompVideoBridge(i) end)
    forEach('compGains',       function(_, i) setcompGain(i) end)
    forEach('devDisplays',     function(_, i) setcompDisplay(i) end)
  
    if Controls['btnSystemOnOff'].Boolean then powerOn("funcInit()") else powerOff("funcInit()") end
    
    getStatus()
    debugMsg("Ready - " .. getGainCount() .. " gains")
    debugMsg("=== Initialization Completed ===")
  end
  
  funcInit()
  