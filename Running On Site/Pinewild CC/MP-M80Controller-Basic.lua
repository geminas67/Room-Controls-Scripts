--[[
  MP-M80 Zone Control
  Author: Nikolas Smith, Q-SYS
  Date: 2026-12-19
  Version: 1.0
  Firmware requirement: MP-M firmware 1.1.11030+ (API); Q-SYS Designer 10.4+
  Purpose: Control MP-M zone volume/source and scenes over TCP 17999
  Link: https://www.qsys.com/resource-files/productresources/mix/mp-m_series/q_mix_mpm_controlprotocol_refguide.pdf
]]--

-------------------[ Configuration ]-------------------
portM80         = 17999
numZones        = 8
secsResync      = 60
sock            = TcpSocket.New()
sock.ReconnectTimeout = 5
updating = false --pushed value can't be read back from a control. It stops a pushed value from echoing back to the mixer as a new command.

-------------------[ Comms ]-------------------
function send(str)
  if sock.IsConnected then sock:Write(str .. "\n") end
end

function poll()
  for z = 1, numZones do
    send("cg zone" .. z .. " volume")
    send("cg zone" .. z .. " source")
  end
end

function login()
  send('cv global pw "' .. Controls['txtPassword'].String .. '"')
  send("cv global auto 1")
  poll()
end

function parse(line)
  local zone, param, val = line:match("^cv zone(%d) (%a+) (%d+)")
  if zone then
    zone, val = tonumber(zone), tonumber(val)
    updating = true
    if param:lower() == "volume" then Controls['knbVolume'][zone].Value = val
    elseif param:lower() == "source" then Controls['knbSource'][zone].Value = val end
    updating = false
  elseif line:lower() == "nak" then
    Controls['txtStatus'].String = "NAK received"
  end
end

function open()
  Controls['txtStatus'].String = "Connecting"
  sock:Connect(Controls['numIPAddr'].String, portM80)
end

-------------------[ Event Handlers ]-------------------
sock.EventHandler = function(_, evt, err)
  if evt == TcpSocket.Events.Connected then
    Controls['txtStatus'].String = "Connected"
    login()
  elseif evt == TcpSocket.Events.Data then
    local line = sock:ReadLine(TcpSocket.EOL.Any)
    while line do
      if #line > 0 then parse(line) end
      line = sock:ReadLine(TcpSocket.EOL.Any)
    end
  elseif evt == TcpSocket.Events.Closed 
      or evt == TcpSocket.Events.Error
      or evt == TcpSocket.Events.Timeout then
    Controls['txtStatus'].String = "Disconnected: " .. tostring(err)
  end
end

for z = 1, numZones do
  Controls['knbVolume'][z].EventHandler = function(vol)
    if not updating then 
      send(("cv zone%d volume %d"):format(z, math.floor(vol.Value + 0.5))) 
      end
  end
  Controls['knbSource'][z].EventHandler = function(src)
    if not updating then 
      send(("cv zone%d source %d"):format(z, math.floor(src.Value + 0.5))) 
    end
  end
end

Controls['btnSceneRecall'].EventHandler = function() -- trigger button
  send('cv global scene "' .. Controls['txtSceneName'].String .. '"')
end

Controls['btnConnect'].EventHandler = function(btn) --toggle button
  if btn.Boolean then open() else sock:Disconnect() end
end

-- Meters don't push, and a quiet resync catches any missed updates
resync = Timer.New()
resync.EventHandler = function() if sock.IsConnected then poll() end end
resync:Start(60)
