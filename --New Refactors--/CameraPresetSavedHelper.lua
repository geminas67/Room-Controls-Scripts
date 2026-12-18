--[[
    Camera Preset Saved Helper
    Author: Nikolas Smith, Q-SYS
    Version: 1.0 | Date: 2026-01-31
    Firmware Req: 10.1.0
    Notes:
    - This script is used to help the Camera Preset Controller(JSON)(Refactor).lua script.
]]

-------------------[ Control References ]-------------------
camPresets = Component.New('camPresetsControls')
uciA = Component.New('uciControllerRmA')
uciB = Component.New('uciControllerRmB')
divSpace = Component.New('compDivisibleSpaceControls')

numPresets = 6 -- Number of presets

function anyLedSaved(comp, namePrefix)
  for i = 1, numPresets do
    if comp[namePrefix .. i].Boolean then return true end
  end
  return false
end

function ledPresetSavedRmA()
  uciA['ledPresetSaved'].Boolean = anyLedSaved(camPresets, 'ledPresetSaved1 ')
end

function ledPresetSavedRmB()
  local saved = anyLedSaved(camPresets, 'ledPresetSaved2 ')
  uciB['ledPresetSaved'].Boolean = false
  if not divSpace['btnRoomState 1'].Boolean then
    uciA['ledPresetSaved'].Boolean = saved
    uciB['ledPresetSaved'].Boolean = saved
  else
    uciB['ledPresetSaved'].Boolean = saved
  end
end

for i = 1, numPresets do
  camPresets['ledPresetSaved1 ' .. i].EventHandler = function() ledPresetSavedRmA() end
  camPresets['ledPresetSaved2 ' .. i].EventHandler = function() ledPresetSavedRmB() end
end
