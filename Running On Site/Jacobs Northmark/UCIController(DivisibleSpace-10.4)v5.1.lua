--[[
  UCI Controller (DivisibleSpace) - Q-SYS Control Script
  Author: Nikolas Smith, Q-SYS
  Version: 5.2 | Date: 2026-11-16
  Firmware Req: 10.4 (GetLayerVisibility per layer in applyDesired)

  Divisible-space UCI. buildDesired → applyDesired; event-driven power progress from room controls.

  Popup copy in Lua: helpCopy (title/heading/body per help key), sourceLabel + discText (HDMI/USB), legendStart.
  Help: one btnHelpOpen (I02-HelpBtn) + one btnHelpClose (I02-Help); copy chosen by the active page's help key
  (layerConfig keySource or keyHelp). I02-Help (txtHelpTitle, txtHelpHeading, txtHelpBody),
  I03-HDMIDisc (txtHDMIDisc), I04-USBDisc (txtUSBDisc).
]]--

-------------------[ Configuration ]-------------------

componentNames = {
    divisibleSpace     = "compDivisibleSpaceControls",
    roomControlsPrefix = "compRoomControls", -- fallback when Uci.Variables['compRoomControls'] is blank: prefix .. page name (no spaces)
}

kLayer = {
    Alarm           = 1,
    IncomingCall    = 2,
    Start           = 3,
    Warming         = 4,
    Cooling         = 5,
    Utilities       = 6,
    PCA             = 7,
    PCB             = 8,
    LaptopA         = 9,
    LaptopB         = 10,
    WirelessA       = 11,
    WirelessB       = 12,
    Routing         = 13,
    Dialer          = 14,
    StreamMusic     = 15,
    RoomCombining   = 16,
    Passcode        = 17,
}
-- Pages the user reaches with btnNavXX (XX = kLayer index). All other kLayer entries are system states.
layerNav = {
    kLayer.Utilities, kLayer.PCA, kLayer.PCB, kLayer.LaptopA, kLayer.LaptopB, kLayer.WirelessA, kLayer.WirelessB,
    kLayer.Routing, kLayer.Dialer, kLayer.StreamMusic, kLayer.RoomCombining,
}

configACPR = { disableACPRShow = false }

layerACPR       = { combined = "J06-ACPRActiveCombine", divided = "J07-ACPRActiveDivide" }
layerACPRBtn    = { combined = "J09-ACPRBtnCombine",    divided = "J10-ACPRBtnDivide" }
layerUtilities  = { combined = "H08-UtilitiesCombine", divided = "H09-UtilitiesDivide" }

layersBase = {"X01-ProgramVolume", "Y01-Navbar", "Z01-Base"}
layersToHide = {
    "A01-Alarm","B01-IncomingCall","C05-Start","D01-ShutdownConfirm",
    "E05-PowerProgress",
    "H01-PasscodeEntry","H04-RoomCombining","H08-UtilitiesCombine","H09-UtilitiesDivide",
    "I01-CallActive", "I02-Help", "I02-HelpBtn","I03-HDMIDisc", "I04-USBDisc",
    "J06-ACPRActiveCombine","J07-ACPRActiveDivide","J08-CamPresetSaved",
    "J09-ACPRBtnCombine","J10-ACPRBtnDivide",
    "J11-CamSelectLaptopA","J12-CamSelectLaptopB","J13-CamSelectPCA","J14-CamSelectPCB",
    "J17-HIDPrivacyRoomA","J18-HIDPrivacyRoomB","J19-HIDPrivacyCombineA","J20-HIDPrivacyCombineB",
    "J21-ConferenceLaptopA","J22-ConferenceLaptopB","J23-ConferencePCA","J24-ConferencePCB",
    "L01-LaptopA", "L02-LaptopB",
    "P01-PCA", "P02-PCB",
    "W01-WirelessA","W02-WirelessB","R10-Routing","S10-StreamMusic","V05-Dialer",
}
confHelpBody = "Auto Camera Preset Recall (ACPR) is enabled by default when a call is active, keeping the cameras positioned automatically.\n\nDisable it using the ACPR toggle to manually pan, tilt, zoom, or save new presets.\n\n\nUse the Directional Pad and the Zoom ( + ) and Zoom ( - ) buttons to adjust the camera image.\n\nPress a Preset button to have the camera move to a preset location (Recall).\n\nPress and Hold a Preset button to (Save) a new location to the selected preset button"
-- Keyed by layerConfig keySource / keyHelp. Pages without a key show no help button.
helpCopy = {
    LaptopA     = { 
        title = "Help Laptop Conferencing", 
        heading = "Please make sure the following devices are selected in the Laptop A's conference settings:\n\nCamera: Laptop A USB\nSpeaker: Laptop A USB\nMicrophone: Laptop A USB",
        body = confHelpBody },
    LaptopB     = { 
        title = "Help Laptop Conferencing", 
        heading = "Please make sure the following devices are selected in the Laptop B's conference settings:\n\nCamera: Laptop B USB\nSpeaker: Laptop B USB\nMicrophone: Laptop B USB",
        body = confHelpBody },
    PCA         = { 
        title = "Help PC Conferencing", 
        heading = "Please make sure the following devices are selected in the PC's conference settings:\n\nCamera: PC A USB\nSpeaker: PC A USB\nMicrophone: PC A USB",
        body = confHelpBody },
    PCB         = { 
        title = "Help PC Conferencing", 
        heading = "Please make sure the following devices are selected in the PC B's conference settings:\n\nCamera: PC B USB\nSpeaker: PC B USB\nMicrophone: PC B USB",
        body = confHelpBody },
    WirelessA    = { 
        title = "Help Wireless", 
        heading = "Wireless A",     
        body = "" },
    WirelessB    = { 
        title = "Help Wireless", 
        heading = "Wireless B",     
        body = "" },
    Routing     = { 
        title = "Help Routing", 
        heading = "Routing",      
        body = "" },
    StreamMusic = { 
        title = "Help Stream Music", 
        heading = "Stream Music", 
        body = "" },
}

-- Disconnect popup copy: sourceLabel[key] is inserted into discText.hdmi / discText.usb
sourceLabel = {
    LaptopA = "Laptop A", LaptopB = "Laptop B", PCA = "PC A", PCB = "PC B",
    WirelessA = "the Wireless A device", WirelessB = "the Wireless B device",
}
discText = {
    hdmi = "Please connect the HDMI cable to %s to present to the display",
    usb  = "Please connect the USB cable to %s to use the room camera, microphone, and speaker",
}
-- keyHDMI and keyUSB drive validateControls() so control names don't drift
-- confNeedsUSB = true: conference layer (and its camera/ACPR) waits for USB; PCs show conference on HDMI alone
configSource = {
    LaptopA = {
        layer = kLayer.LaptopA, keyHDMI = "ledHDMILaptopA", base = "L01-LaptopA",
        -- keyUSB = "ledUSBLaptopA", conf = "J21-ConferenceLaptopA", camera = "J11-CamSelectLaptopA", confNeedsUSB = true,
    },
    LaptopB = {
        layer = kLayer.LaptopB, keyHDMI = "ledHDMILaptopB", base = "L02-LaptopB",
        -- keyUSB = "ledUSBLaptopB", conf = "J22-ConferenceLaptopB", camera = "J12-CamSelectLaptopB", confNeedsUSB = true,
    },
    PCA = {
        layer = kLayer.PCA, keyHDMI = "ledHDMIPCA", keyUSB = "ledUSBPCA",
        base = "P01-PCA", conf = "J23-ConferencePCA", camera = "J13-CamSelectPCA",
        hidPrivDiv = "J17-HIDPrivacyRoomA", hidPrivComb = "J19-HIDPrivacyCombineA",
    },
    PCB = {
        layer = kLayer.PCB, keyHDMI = "ledHDMIPCB", keyUSB = "ledUSBPCB",
        base = "P02-PCB", conf = "J24-ConferencePCB", camera = "J14-CamSelectPCB",
        hidPrivDiv = "J18-HIDPrivacyRoomB", hidPrivComb = "J20-HIDPrivacyCombineB",
    },
    -- WirelessA = {
    --     layer = kLayer.WirelessA, keyHDMI = "ledHDMIWirelessA", keyUSB = "ledUSBWirelessA",
    --     base = "W01-WirelessA", conf = "J25-ConferenceWirelessA", camera = "J15-CamSelectWirelessA", confNeedsUSB = true,
    -- },
    -- WirelessB = {
    --     layer = kLayer.WirelessB, keyHDMI = "ledHDMIWirelessB", keyUSB = "ledUSBWirelessB",
    --     base = "W02-WirelessB", conf = "J26-ConferenceWirelessB", camera = "J16-CamSelectWirelessB", confNeedsUSB = true,
    -- },
}

powerProgressConfig = {
    {
        mode = "warming", key = "ledSystemWarming", timeKey = "warmupTime", timeDefault = 10,
        text = "Starting the AV system, please wait as the system powers on.",
        startSource = "Room Automation Warming", endSource = "Warmup Complete",
    },
    {
        mode = "cooling", key = "ledSystemCooling", timeKey = "cooldownTime", timeDefault = 5,
        text = "Shutting down the AV system, please wait as the system powers off.",
        startSource = "Room Automation Cooling", endSource = "Cooldown Complete",
    },
}

layerConfig = {
    [kLayer.Alarm]         = { show = {"A01-Alarm"}, hideBase = true },
    [kLayer.IncomingCall]  = { show = {"B01-IncomingCall"} },
    [kLayer.Start]         = { show = {"C05-Start"}, hideBase = true },
    [kLayer.Warming]       = { show = {"E05-PowerProgress"}, hideBase = true },
    [kLayer.Cooling]       = { show = {"E05-PowerProgress"}, hideBase = true },
    [kLayer.Utilities]     = { layerUtilities = true, hide = {"X01-ProgramVolume"} },
    [kLayer.RoomCombining] = { show = {"H04-RoomCombining"}, hideBase = true },
    [kLayer.Passcode]      = { show = {"H01-PasscodeEntry"}, hideBase = true },
    [kLayer.PCA]           = { keySource = "PCA" },
    [kLayer.PCB]           = { keySource = "PCB" },
    [kLayer.LaptopA]       = { keySource = "LaptopA" },
    [kLayer.LaptopB]       = { keySource = "LaptopB" },
    [kLayer.WirelessA]     = { show = {"W01-WirelessA"}, keyHelp = "WirelessA" },
    [kLayer.WirelessB]     = { show = {"W02-WirelessB"}, keyHelp = "WirelessB" },
    [kLayer.Routing]       = { show = {"R10-Routing"}, keyHelp = "Routing" },
    [kLayer.Dialer]        = { show = {"V05-Dialer"} },
    [kLayer.StreamMusic]   = { show = {"S10-StreamMusic"}, keyHelp = "StreamMusic" },
}

kRoom = { RoomA = "RoomA", RoomB = "RoomB" } -- Keys must match roomName.String on each System Automation block.

-- Keys must match roomName.String on each System Automation block.
sideRoomNames = {
    ["Room A"] = kRoom.RoomA,
    ["Room B"] = kRoom.RoomB,
}
sideLayers = { -- source layers this side may show while divided (all others blocked)
    [kRoom.RoomA] = { [kLayer.PCA] = true, [kLayer.LaptopA] = true, [kLayer.WirelessA] = true },
    [kRoom.RoomB] = { [kLayer.PCB] = true, [kLayer.LaptopB] = true, [kLayer.WirelessB] = true },
}
sideHiddenNav = { -- btnNav/txtNav indices hidden while divided
    [kRoom.RoomA] = { 8, 10, 12 },
    [kRoom.RoomB] = { 7, 9, 11},
}

labelConfig = {
    {suffix = "Nav", indices = layerNav},
    {single = {"NavShutdown","RoomNameNav","RoomNameStart","RoutingRooms","RoutingSources","NavTeams"}},
    {suffix = "Routing", count = 12},
    {suffix = "VidSrc", count = 12},
    {suffix = "GainPGM"},
    {suffix = "Gain", count = 10},
    {suffix = "Display", count = 12},
}

-------------------[ Constant Tables ]-------------------

pageUCI = nil
compRoomControls = nil -- compRoomControls block
compRoomMode = nil   -- { btnRoomMode 1..3 } from the Divisible Space block
roomSide = nil       -- kRoom.RoomA / kRoom.RoomB from roomControls.roomName

kLayerName = {}
for name, idx in pairs(kLayer) do kLayerName[idx] = name end

btnNav, txtNav = {}, {} -- keyed by kLayer index; only user-navigable pages (layerNav)
for _, idx in ipairs(layerNav) do
  btnNav[idx] = Controls[("btnNav%02d"):format(idx)]
  txtNav[idx] = Controls[("txtNav%02d"):format(idx)]
end

layerConf = {}
for _, def in pairs(configSource) do
    if def.conf then table.insert(layerConf, def.conf) end
end

-------------------[ Constants ]-------------------

stateDebug = true
layerDefault = tonumber(Uci.Variables.layerDefault and Uci.Variables.layerDefault.Value) or 7
legendStart = { divided = "Start Room", combined = "Start Rooms Combined" }
-- Combined legends; divided drops the trailing " A"/" B"
legendNavSource = { [7] = "Teams PC A", [8] = "Teams PC B", [9] = "Laptop A", [10] = "Laptop B", [11] = "Wireless A", [12] = "Wireless B" }

state = {
    activeLayer = kLayer.Start,
    powerProgress = nil,   -- "warming" / "cooling" / nil
    shutdownConfirm = false,
    helpOpen = false,
    pendingLayer = nil,    -- source layer to land on after warmup (set by ensureSystemIsOn)
}

progressStep = 0
timerProgress = Timer.New()
timerInactivity = Timer.New()

-------------------[ Functions ]-------------------

-------------------[ Setup ]-------------------

function debugPrint(str) -- Prints debug messages to the console if stateDebug is true.
    if stateDebug then print("["..(pageUCI or "UCI").."] "..str) end
end

function getComp(name) -- Returns the component with the given name.
    if not name or name == "" then return nil end
    local comp = Component.New(name)
    local ctrlList = comp and Component.GetControls(comp)
    if not ctrlList or #ctrlList < 1 then return nil end
    return comp
end

-------------------[ Discovery ]-------------------

function resolvePageName() -- Returns the name of the UCI page.
    local pages = Uci.GetUciPages()
    return pages and pages[1] and pages[1].Name
end

function validateControls() -- Validates that all required controls are present.
    local required = {
        "btnStartSystem","btnNavShutdown","btnShutdownCancel","btnShutdownConfirm",
        "knbProgressBar","txtProgressBar","txtPowerProgress",
        "ledOffHook","ledPresetSaved",
        "ledACPRBypassDivide","ledACPRBypassCombine",
        "btnHelpOpen","btnHelpClose","txtHelpTitle","txtHelpHeading","txtHelpBody","txtHDMIDisc","txtUSBDisc",
    }
    for _, idx in ipairs(layerNav) do table.insert(required, string.format("btnNav%02d", idx)) end
    for key, def in pairs(configSource) do
        if def.keyUSB then table.insert(required, def.keyUSB) end
        if def.keyHDMI then table.insert(required, def.keyHDMI) end
    end
    local missing = {}
    for _, name in ipairs(required) do
        if not Controls[name] then table.insert(missing, name) end
    end
    if not Controls['ledTouchActivity'] then debugPrint("Warning: Optional control missing: ledTouchActivity") end
    if #missing == 0 then return true end
    print("ERROR: UCIController validation failed - Missing required controls:")
    for _, name in ipairs(missing) do print("  - "..name) end
    return false
end

function validateLayers() -- Validates that all required layers are present.
    local pageLayers = Uci.GetUciPageLayers(pageUCI)
    if not pageLayers then
        print("ERROR ["..pageUCI.."]: could not retrieve UCI page layers")
        return false
    end
    local inDesign, missing, order = {}, {}, {}
    for _, layer in ipairs(pageLayers) do inDesign[layer.Name] = true end

    -- Accepts a layer name, a list of names, or nil; collects every location a missing layer is used
    local function note(v, ctx)
        if type(v) == "table" then
            for _, name in ipairs(v) do note(name, ctx) end
        elseif v and v ~= "" and not inDesign[v] then
            if not missing[v] then missing[v] = {}; order[#order + 1] = v end
            table.insert(missing[v], ctx)
        end
    end

    note(layersBase,   "layersBase")
    note(layersToHide, "layersToHide")
    note(layerConf,    "layerConf (help hides all conference layers)")

    -- Table-backed layer refs (also listed in layersToHide); validate here so renames drift with a config path, not only "layersToHide"
    for tableName, tbl in pairs({
        layerUtilities = layerUtilities,
        layerACPR = layerACPR,
        layerACPRBtn = layerACPRBtn,
    }) do
        if type(tbl) == "table" then
            for key, name in pairs(tbl) do note(name, tableName.."."..key) end
        end
    end

    for key, def in pairs(configSource) do
        note(def.base,       "configSource."..key..".base")
        note(def.conf,       "configSource."..key..".conf")
        note(def.camera,     "configSource."..key..".camera")
        note(def.hidPrivDiv, "configSource."..key..".hidPrivDiv")
        note(def.hidPrivComb,"configSource."..key..".hidPrivComb")
    end
    for idx, cfg in pairs(layerConfig) do
        local ctx = "layerConfig."..(kLayerName[idx] or tostring(idx))
        note(cfg.show, ctx..".show")
        note(cfg.hide, ctx..".hide")
    end

    if #order == 0 then return true end
    print("ERROR ["..pageUCI.."]: configured layers not found in UCI design:")
    for _, name in ipairs(order) do
        print("  - "..name.."  ←  "..table.concat(missing[name], ", "))
    end
    print("  Fix: add the layer in Designer, or remove/nil that field (or whole configSource entry) in the script.")
    return false
end

-------------------[ Divisible Space ]-------------------

function getRoomState() -- Returns the current room state.
    if not compRoomMode then return "divided" end
    if compRoomMode[1] and compRoomMode[1].Boolean then return "divided" end
    if compRoomMode[2] and compRoomMode[2].Boolean then return "combinedA" end
    if compRoomMode[3] and compRoomMode[3].Boolean then return "combinedB" end
    return "divided"
end

function getPostWarmingLayer() -- Returns the layer to show after warming up.
    local roomState = getRoomState()
    if roomState == "combinedA" then return kLayer.PCA end
    if roomState == "combinedB" then return kLayer.PCB end
    return (roomSide == kRoom.RoomB) and kLayer.PCB or kLayer.PCA
end

-- Divided: only this side's source layers are allowed. Non-source layers are never gated.
function showLayer(layerIndex, roomState) -- Returns true if the layer should be shown.
    if roomState ~= "divided" or not roomSide then return true end
    if not (layerConfig[layerIndex] and layerConfig[layerIndex].keySource) then return true end
    return sideLayers[roomSide][layerIndex] == true
end

function updateRoomUI(roomState)
    local mode = roomState == "divided" and "divided" or "combined"
    local isDivided = mode == "divided"
    Controls['btnStartSystem'].Legend = legendStart[mode]
    for i, legend in pairs(legendNavSource) do
      if txtNav[i] then txtNav[i].String = isDivided and legend:gsub(" [AB]$", "") or legend end
    end
    for _, i in ipairs(sideHiddenNav[roomSide] or {}) do
      if btnNav[i] then btnNav[i].IsInvisible = isDivided end
      if txtNav[i] then txtNav[i].IsInvisible = isDivided end
    end
    debugPrint(("Room state: %s (side=%s)"):format(roomState, tostring(roomSide)))
  end
  
-------------------[ Visibility ]-------------------

function want(desired, names, visible) -- Sets the visibility of the given layers.
    if not names then return end
    if type(names) ~= "table" then names = {names} end
    for _, name in ipairs(names) do
        if name ~= "" then desired[name] = visible end
    end
end

function applyDesired(desired) -- Applies the desired visibility to the layers.
    for name, wantVis in pairs(desired) do
        local visOk, current = pcall(Uci.GetLayerVisibility, pageUCI, name)
        if not visOk then
            print("Layer '"..name.."' not on page: "..tostring(current).." (see validateLayers at init)")
        elseif current ~= wantVis then
            local ok, err = pcall(Uci.SetLayerVisibility, pageUCI, name, wantVis, wantVis and "fade" or "none")
            if ok then debugPrint("Layer '"..name.."' set to "..tostring(wantVis))
            else print("Layer '"..name.."' error: "..tostring(err)) end
        end
    end
end

function activeSourceKey() -- Returns the key of the active source.
    local cfg = layerConfig[state.activeLayer]
    return cfg and cfg.keySource
end

function hdmiConnected(keySource) -- Returns true if the HDMI is connected.
    return Controls[configSource[keySource].keyHDMI].Boolean
end

function usbConnected(keySource) -- Returns true if the USB is connected.
    local def = configSource[keySource]
    return def.keyUSB and Controls[def.keyUSB].Boolean
end

-- Help is evaluated by the page that owns it: closed → I02-HelpBtn, open → I02-Help with that key's copy.
function applyHelp(desired, keyHelp, isSource) -- Applies the help copy to the desired layers.
    local copy = helpCopy[keyHelp]
    if not copy then return end
    if not state.helpOpen then
        want(desired, "I02-HelpBtn", true)
        return
    end
    want(desired, "I02-Help", true)
    Controls['txtHelpTitle'].String   = copy.title or ""
    Controls['txtHelpHeading'].String = copy.heading or ""
    Controls['txtHelpBody'].String    = copy.body or ""
    if isSource then
        want(desired, layerConf, false)
        want(desired, {"I03-HDMIDisc", "I04-USBDisc"}, false)
    end
end

function applySourceOverlay(desired, keySource, roomState) -- Applies the source overlay to the desired layers.
    local def = configSource[keySource]
    if not hdmiConnected(keySource) then
        want(desired, "I03-HDMIDisc", true)
        Controls['txtHDMIDisc'].String = discText.hdmi:format(sourceLabel[keySource] or keySource)
        return
    end
    local usb        = usbConnected(keySource)
    local isCombined = (roomState ~= "divided")
    local mode       = isCombined and "combined" or "divided"
    local acprOn     = not configACPR.disableACPRShow
    want(desired, def.base, true)

    if def.keyUSB and not usb then
        want(desired, "I04-USBDisc", true)
        Controls['txtUSBDisc'].String = discText.usb:format(sourceLabel[keySource] or keySource)
    end

    if def.conf and (usb or not def.confNeedsUSB) then -- single conference gate
        want(desired, def.conf, true)
        if isCombined then want(desired, def.camera, true) end
        if usb then
            if def.hidPrivDiv then want(desired, isCombined and def.hidPrivComb or def.hidPrivDiv, true) end
            if acprOn then want(desired, layerACPRBtn[mode], true) end
        end
        local bypass = isCombined and Controls['ledACPRBypassCombine'] or Controls['ledACPRBypassDivide']
        if acprOn and not bypass.Boolean then want(desired, layerACPR[mode], true) end
    end

    applyHelp(desired, keySource, true) -- last: open help hides conf/USB
end

function buildDesired(roomState) -- Builds the desired visibility for the layers.
    local desired = {}
    want(desired, layersToHide, false)

    local cfg = layerConfig[state.activeLayer]
    if cfg then
        want(desired, layersBase, not cfg.hideBase)
        if cfg.layerUtilities then
            want(desired, (roomState == "divided") and layerUtilities.divided or layerUtilities.combined, true)
        elseif cfg.show then
            want(desired, cfg.show, true)
        end
        want(desired, cfg.hide, false)
    end

    want(desired, "I01-CallActive", Controls['ledCallActive'].Boolean)
    want(desired, "J08-CamPresetSaved", Controls['ledPresetSaved'].Boolean)
    want(desired, "D01-ShutdownConfirm", state.shutdownConfirm)

    local keySource = activeSourceKey()
    if keySource then
        if showLayer(state.activeLayer, roomState) then
            applySourceOverlay(desired, keySource, roomState)
        else
            debugPrint("Layer "..state.activeLayer.." hidden by divisible-space")
        end
    elseif cfg and cfg.keyHelp then
        applyHelp(desired, cfg.keyHelp, false)
    end
    return desired
end

function refreshLayers()
    applyDesired(buildDesired(getRoomState()))
end

function setHelpOpen(isOpen) -- Sets the help open state.
    state.helpOpen = isOpen
    debugPrint("Help → "..(isOpen and "open" or "closed").." (page="..tostring(kLayerName[state.activeLayer])..")")
    refreshLayers()
end

-------------------[ Navigation ]-------------------

function interlockNav() -- Interlocks the navigation buttons.
    for idx, btn in pairs(btnNav) do btn.Boolean = (idx == state.activeLayer) end
end

function goToLayer(layerIndex, source) -- Goes to the given layer.
    source = source or "Navigation"
    local prev = state.activeLayer
    state.activeLayer = layerIndex
    state.shutdownConfirm = false
    state.helpOpen = false
    if layerIndex == kLayer.RoomCombining then resetTouchInactivityTimer() end
    refreshLayers()
    interlockNav()
    debugPrint("Layer "..(kLayerName[prev] or prev).." → "..(kLayerName[layerIndex] or layerIndex).." (Source: "..source..")")
end

function resetTouchInactivityTimer() -- Resets the touch inactivity timer.
    timerInactivity:Stop()
    if state.activeLayer ~= kLayer.RoomCombining then return end
    local timeout = tonumber(Uci.Variables['timeTouchInactivity'] and Uci.Variables['timeTouchInactivity'].Value) or 60
    timerInactivity:Start(timeout > 0 and timeout or 60)
end

function onTouchInactivityTimeout() -- Handles the touch inactivity timeout.
    timerInactivity:Stop()
    if state.activeLayer ~= kLayer.RoomCombining then return end
    goToLayer(kLayer.Start, "Inactivity Timeout")
end

-------------------[ Power Progress ]-------------------

function updateProgressBar(percent) -- Updates the progress bar.
    Controls['knbProgressBar'].Value = percent
    Controls['txtProgressBar'].String = percent.."%"
end

function onProgressTick() -- Handles the progress tick.
    progressStep = progressStep + 1
    updateProgressBar(state.powerProgress == "warming" and progressStep or (100 - progressStep))
    if progressStep >= 100 then timerProgress:Stop() end
end

function onPowerProgress(cfg, active, source) -- Handles the power progress.
    local isWarming = (cfg.mode == "warming")
    timerProgress:Stop()

    if not active then
        if state.powerProgress ~= cfg.mode then return end
        state.powerProgress = nil
        updateProgressBar(isWarming and 100 or 0)
        local target = isWarming and (state.pendingLayer or getPostWarmingLayer()) or kLayer.Start
        state.pendingLayer = nil
        goToLayer(target, source)
        return
    end

    if not isWarming then state.pendingLayer = nil end

    state.powerProgress = cfg.mode
    Controls['txtPowerProgress'].String = cfg.text
    updateProgressBar(isWarming and 0 or 100)
    goToLayer(isWarming and kLayer.Warming or kLayer.Cooling, source)

    local timeCtl = compRoomControls and compRoomControls[cfg.timeKey]
    local duration = math.max(1, math.min(120, tonumber(timeCtl and timeCtl.Value) or cfg.timeDefault))
    progressStep = 0
    timerProgress:Start(duration / 100)
    debugPrint("Power progress started ("..cfg.mode..", "..duration.."s visual)")
end

-------------------[ Room Controls ]-------------------

function setSystemPower(isOn, source) -- Sets the system power and logs the event.
    local btn = compRoomControls and compRoomControls["btnSystemOnOff"]
    if not btn then
        print("ERROR: Power "..(isOn and "on" or "off").." refused — room controls / btnSystemOnOff unavailable")
        return
    end
    btn.Boolean = isOn
    debugPrint("Room → "..(isOn and "ON" or "OFF").." ("..source..")")
end

-- targetLayer nil (Start button): on → layerDefault, off → getPostWarmingLayer() after warmup.
function ensureSystemIsOn(targetLayer) -- Ensures the system is on and goes to the target layer.
    local power = compRoomControls and compRoomControls["ledSystemPower"]
    if power and power.Boolean then
        goToLayer(targetLayer or layerDefault, "Source Active")
        return
    end
    state.pendingLayer = targetLayer
    setSystemPower(true, "System Start")
end

function initRoomControls() -- Initializes the room controls.
    local name = Uci.Variables['compRoomControls'] and Uci.Variables['compRoomControls'].String
    if not name or name == "" then
        local page = pageUCI:match("uci%s+([^(]+)")
        name = page and (componentNames.roomControlsPrefix..page:gsub("%s+", ""))
    end
    compRoomControls = getComp(name)
    if not compRoomControls then
        debugPrint("Room Controls not found: "..tostring(name))
        return false
    end

    local rn = compRoomControls["roomName"] and compRoomControls["roomName"].String
    roomSide = rn and sideRoomNames[rn]
    if rn then debugPrint("Room identity: "..tostring(roomSide).." (roomName='"..rn.."')") end

    for _, cfg in ipairs(powerProgressConfig) do
        local led = compRoomControls[cfg.key]
        if led then
            led.EventHandler = function(ctl)
                onPowerProgress(cfg, ctl.Boolean, ctl.Boolean and cfg.startSource or cfg.endSource)
            end
        end
    end
    return true
end

function initDivisibleSpace() -- Initializes the divisible space.
    local comp = getComp(componentNames.divisibleSpace)
    if not comp then
        debugPrint("DivisibleSpace: component not found (feature disabled)")
        return
    end
    compRoomMode = { comp["btnRoomMode 1"], comp["btnRoomMode 2"], comp["btnRoomMode 3"] }
    for _, btn in ipairs(compRoomMode) do
        btn.EventHandler = function(ctl)
            if not ctl.Boolean then return end
            local roomState = getRoomState()
            updateRoomUI(roomState)
            applyDesired(buildDesired(roomState))
        end
    end
end

function initSyncFromRoomControls() -- Initializes the sync from the room controls.
    if not compRoomControls then return end
    for _, cfg in ipairs(powerProgressConfig) do
        local led = compRoomControls[cfg.key]
        if led and led.Boolean then
            onPowerProgress(cfg, true, "Init Sync")
            return
        end
    end
    local power = compRoomControls["ledSystemPower"]
    if power and power.Boolean then goToLayer(getPostWarmingLayer(), "Init Sync Ready") end
end

-------------------[ Legends ]-------------------

function initLabels() -- Initializes the labels.
    local count, missing = 0, 0
    local function registerLegend(name, required)
        local key = "txt"..name
        local ctrl, var = Controls[key], Uci.Variables[key]
        count = count + 1
        if ctrl and var then
            ctrl.String = var.String or ""
            var.EventHandler = function() ctrl.String = var.String or "" end
        elseif required then
            print("ERROR: Required legend "..(ctrl and "variable" or "control").." missing: "..key)
        else
            missing = missing + 1
        end
    end

    for _, cfg in ipairs(labelConfig) do 
        if cfg.single then
            for _, name in ipairs(cfg.single) do registerLegend(name, true) end
        elseif cfg.indices then
            for _, i in ipairs(cfg.indices) do registerLegend(cfg.suffix..string.format("%02d", i), false) end
        elseif cfg.count then
            for i = 1, cfg.count do registerLegend(cfg.suffix..string.format("%02d", i), false) end
        else
            registerLegend(cfg.suffix, false)
        end
    end
    debugPrint("Legends: "..count.." slots, "..missing.." optional missing")
end

-------------------[ Event Handlers ]-------------------

if not validateControls() then error("UCIController (DivisibleSpace): missing required controls (see list above)") end

for idx, btn in pairs(btnNav) do
    btn.EventHandler = function() goToLayer(idx, "btnNav") end
end

Controls['btnStartSystem'].EventHandler = function() ensureSystemIsOn() end

Controls['btnNavShutdown'].EventHandler = function()
    state.shutdownConfirm = true
    refreshLayers()
end

Controls['btnShutdownCancel'].EventHandler = function()
    state.shutdownConfirm = false
    refreshLayers()
end

Controls['btnShutdownConfirm'].EventHandler = function()
    state.shutdownConfirm = false
    setSystemPower(false, "System Shutdown")
end

Controls['btnHelpOpen'].EventHandler = function() setHelpOpen(true) end
Controls['btnHelpClose'].EventHandler = function() setHelpOpen(false) end

-- HDMI/USB connect: update layers only; do not wake room (ledUSBPCA etc. emulate-connect on script start)
for key, def in pairs(configSource) do
    local function onSourceConnect(ctl)
        refreshLayers()
        if not ctl.Boolean or not showLayer(def.layer, getRoomState()) then return end
        local power = compRoomControls and compRoomControls["ledSystemPower"]
        if power and power.Boolean then goToLayer(def.layer, "Source Active") end
    end
    Controls[def.keyHDMI].EventHandler = onSourceConnect
    if def.keyUSB then Controls[def.keyUSB].EventHandler = onSourceConnect end
end

for _, name in ipairs({"ledACPRBypassDivide", "ledACPRBypassCombine", "ledPresetSaved"}) do
    Controls[name].EventHandler = function() refreshLayers() end
end

if Controls['ledOffHook'] then
    Controls['ledOffHook'].EventHandler = function(ctl)
        if ctl.Boolean then ensureSystemIsOn(layerDefault) else refreshLayers() end
    end
end

if Controls['ledTouchActivity'] then
    Controls['ledTouchActivity'].EventHandler = function() resetTouchInactivityTimer() end
end

timerProgress.EventHandler = onProgressTick
timerInactivity.EventHandler = onTouchInactivityTimeout

-------------------[ Always Run ]-------------------

function funcInit()
    pageUCI = resolvePageName()
    if not pageUCI then
        print("✗ ERROR: UCIController (DivisibleSpace) initialization failed: Uci.GetUciPages returned no pages")
        return
    end
    debugPrint("=== Initialization Started ===")
    if not validateLayers() then error("UCIController: layer validation failed (see list above)") end
    initLabels()
    if not initRoomControls() then print("ERROR: Room controls unavailable — power actions disabled") end
    initDivisibleSpace()
    initSyncFromRoomControls()
    updateRoomUI(getRoomState())
    interlockNav()
    print("✓ UCIController (DivisibleSpace) initialized for "..pageUCI)
end

funcInit()
