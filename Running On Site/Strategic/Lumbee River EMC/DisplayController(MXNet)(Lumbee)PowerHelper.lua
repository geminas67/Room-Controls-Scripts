--[[
    Simple Display Controller (Refactored)
    Author: Nikolas Smith, Q-SYS
    Version: 2.0 | Date: 2025-11-07
    Firmware Req: 10.0.0
    Description: Simple display power control synced with room power selector.
                 Controls 3 display components (Dec28, Dec29, Dec30) via interlock pattern.
]]

-------------------[ Component References ]-------------------
components = {
    selBoardroomPowerState = Component.New('BDRM Power State_SEL'),
    compDisplayControlsDec28 = Component.New('compDisplayControlsDec28'),
    compDisplayControlsDec29 = Component.New('compDisplayControlsDec29'),
    compDisplayControlsDec30 = Component.New('compDisplayControlsDec30')
}

-------------------[ Control References ]-------------------
controls = {
    btnDisplayPowerOffOn = Controls.btnDisplayPowerOffOn
}

-------------------[ Utility Functions ]-------------------
function isArr(t)
    return type(t) == "table" and t[1] ~= nil
end

function setProp(ctrl, prop, val)
    if not ctrl or ctrl[prop] == val then return false end
    ctrl[prop] = val
    return true
end

function bind(ctrl, handler)
    if ctrl and handler then ctrl.EventHandler = handler end
end

function bindArray(ctrls, handler)
    if not ctrls then return end
    local array = isArr(ctrls) and ctrls or { ctrls }
    for i, ctrl in ipairs(array) do 
        bind(ctrl, function(ctl) handler(i, ctl) end) 
    end
end

-------------------[ Control Validation ]-------------------
function validateControls()
    local missing = {}
    if not controls.btnDisplayPowerOffOn then -- Validate controls
        table.insert(missing, "btnDisplayPowerOffOn")
    end
    
    if not components.selBoardroomPowerState then -- Validate components
        table.insert(missing, "selBoardroomPowerState component")
    end
    
    if #missing > 0 then
        print("ERROR: DisplayController validation failed - Missing:")
        for _, name in ipairs(missing) do
            print("  - " .. name)
        end
        return false
    end
    
    print("DisplayController validation passed")
    return true
end

-------------------[ Control Normalization ]-------------------
function normalizeControlArrays()
    if controls.btnDisplayPowerOffOn and not isArr(controls.btnDisplayPowerOffOn) then
        controls.btnDisplayPowerOffOn = { controls.btnDisplayPowerOffOn }
    end
end

-------------------[ Core Logic ]-------------------
displayComponents = {
    components.compDisplayControlsDec28,
    components.compDisplayControlsDec29,
    components.compDisplayControlsDec30
}

function applyPowerState(index)
    local buttonArray = controls.btnDisplayPowerOffOn
    if not buttonArray then return end
    
    -- Interlock buttons (1 = Off, 2 = On)
    for i = 1, 2 do
        if buttonArray[i] then
            setProp(buttonArray[i], "Boolean", i == index)
        end
    end
    
    -- Set all display components to same state (1 = false/off, 2 = true/on)
    local displayState = (index == 2)
    for _, comp in ipairs(displayComponents) do
        if comp and comp['btnDisplayPowerSingle 1'] then
            setProp(comp['btnDisplayPowerSingle 1'], "Boolean", displayState)
        end
    end
end

-------------------[ Event Handlers ]-------------------
function handlePowerButtonPress(index)
    applyPowerState(index)
end

function handleSelectorChange() -- Sync with room power selector state
    -- Sync with room power selector state
    if components.selBoardroomPowerState['selector.1'].Boolean then
        applyPowerState(2)  -- Power On
    else
        applyPowerState(1)  -- Power Off
    end
end

-------------------[ Initialization ]-------------------
function registerEventHandlers() -- Bind power button array
    bindArray(controls.btnDisplayPowerOffOn, handlePowerButtonPress)    
    -- Bind room power selector
    bind(components.selBoardroomPowerState['selector'], handleSelectorChange)
end

function funcInit()
    if not validateControls() then
        print("ERROR: DisplayController failed to initialize - validation failed")
        return
    end
    
    normalizeControlArrays()
    registerEventHandlers()
    
    print("DisplayController initialized successfully")
end

-------------------[ Main Execution ]-------------------
funcInit()