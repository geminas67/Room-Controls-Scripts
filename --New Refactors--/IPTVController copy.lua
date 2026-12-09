--[[
-----------INPUTS----------------
*Inputs: 1-13 Keypads:
 1:Backspace | 2:Clear | 3:Enter | 4-13:Pad 0-9
Input 14: ChannelSel from ListBox
*Input 15: ChanUp
*Input 16: ChanDn
*Input 17: Current TV Selected (CWL, CWR, CBL, CBR)
*Input 18: CurTV IPTV Sel (Wall TVS only)
*Input 19: CurTV HDMI Sel (Wall TVS only)
*Input 20: Club IPTV Breakaway Name
Input 21: TV Lookup Chan
Input 22: TV Lookup Name
Input 23: TV Lookup Addr
*Input 24: TV Lookup Response Good

-----------OUTPUTS---------------
Output 1: ChanSel_Buffer
Output 2: ChanSel_Enter
Output 3: Club_CurChan (Feedback box on UCI)
Output 4: CurTV IPTV-sel Feedback (Wall TVS only) 
Output 5: CurTV HDMI-sel Feedback (Wall TVS only) 
Output 6: IPTV Method (ChUp/ChDn/ChSel)
Output 7: IPTV Chan Num
Output 8: Q_Key
Output 9: Q_value
Output 10: Q_REQ
Output 11: Multicast Address for Break-Away Audio Player
Output 12: Break Away Audio Textbox Feedback
Output 13: An always true signal to the Media Stream Rx to make sure it is enabled.
]]

--Init Variables and Constants

IPTVCmdDest = 'Tuner' --'Tuner or Breakaway'
ChannelBuffer =''
Protocol = 'udp://'
Port = ':2005'

CurTV = Controls.Inputs[17].String

--CurChans stores channel number and name for each IPTV Tuner in the Club
CurChans = {{'CWL', {'','','IPTV'}},
            {'CWR', {'','','IPTV'}},
            {'CBL', {'',''}},
            {'CBR', {'',''}}}


Controls.Outputs[1].String = ''
Controls.Outputs[2].Boolean = false 
Controls.Outputs[3].String = ''
Controls.Outputs[4].String = Controls.Inputs[18].String
Controls.Outputs[5].String = Controls.Inputs[19].String
Controls.Outputs[6].String = ''
Controls.Outputs[7].String = ''
Controls.Outputs[8].String = ''
Controls.Outputs[9].String = ''
Controls.Outputs[10].Boolean = false 
Controls.Outputs[11].String = ''
Controls.Outputs[12].String = ''
Controls.Outputs[12].Boolean = true --always want the MSR Enabled

function QueryPulse()
  Controls.Outputs[10].Boolean = true 
  Timer.CallAfter(function() Controls.Outputs[10].Boolean = false end, 0.1)
end 

--Backspace
Controls.Inputs[1].EventHandler = function(ctrl1)
  if ctrl1.Boolean then 
    StrLen = string.len(ChannelBuffer)
    if StrLen > 1 then 
      EoL =  StrLen-1
      TempString = string.sub(ChannelBuffer, 1, EoL)
      ChannelBuffer = TempString
    else 
      ChannelBuffer = ''
    end 
    Controls.Outputs[1].String = ChannelBuffer
  end 
end

--Clear
Controls.Inputs[2].EventHandler = function(ctrl2)
  if ctrl2.Boolean then
    ChannelBuffer = ''
    Controls.Outputs[1].String = ChannelBuffer
  end 
end

--Enter
--If ChannelBuffer is empty, process from List Selection
--If processing a raw channel number from keypad, First check if '00'. If not, Need to check if real channel.
--If not a channel, instead of sending ChannelSel command, give "Not Available" feedback
--for a 2 second count to Club_ChanSel_Buff	(Out 1) before clearing
Controls.Inputs[3].EventHandler = function(ctrl3)
  if ctrl3.Boolean then
    IPTVCmdDest = 'Tuner'
    if ChannelBuffer == '' then
      Controls.Outputs[8].String = 'Name'
      Controls.Outputs[9].String = Controls.Inputs[14].String
      Timer.CallAfter(QueryPulse,0.1)
    else 
      Controls.Outputs[8].String = 'Chan'
      Controls.Outputs[9].String = ChannelBuffer
      Timer.CallAfter(QueryPulse,0.1)
    end     
    ChannelBuffer = ''
    Controls.Outputs[1].String = ChannelBuffer
  end 
end 

Controls.Inputs[4].EventHandler = function(ctrl)
  if ctrl.Boolean then 
    if string.len(ChannelBuffer) < 2 then 
      ChannelBuffer = ChannelBuffer .. '0'
      Controls.Outputs[1].String = ChannelBuffer
    end
  end 
end

Controls.Inputs[5].EventHandler = function(ctrl)
  if ctrl.Boolean then 
    if string.len(ChannelBuffer) < 2 then 
      ChannelBuffer = ChannelBuffer .. '1'
      Controls.Outputs[1].String = ChannelBuffer
    end
  end 
end
Controls.Inputs[6].EventHandler = function(ctrl)
  if ctrl.Boolean then 
    if string.len(ChannelBuffer) < 2 then 
      ChannelBuffer = ChannelBuffer .. '2'
      Controls.Outputs[1].String = ChannelBuffer
    end
  end 
end
Controls.Inputs[7].EventHandler = function(ctrl)
  if ctrl.Boolean then 
    if string.len(ChannelBuffer) < 2 then 
      ChannelBuffer = ChannelBuffer .. '3'
      Controls.Outputs[1].String = ChannelBuffer
    end
  end 
end
Controls.Inputs[8].EventHandler = function(ctrl)
  if ctrl.Boolean then 
    if string.len(ChannelBuffer) < 2 then 
      ChannelBuffer = ChannelBuffer .. '4'
      Controls.Outputs[1].String = ChannelBuffer
    end
  end 
end
Controls.Inputs[9].EventHandler = function(ctrl)
  if ctrl.Boolean then 
    if string.len(ChannelBuffer) < 2 then 
      ChannelBuffer = ChannelBuffer .. '5'
      Controls.Outputs[1].String = ChannelBuffer
    end
  end 
end
Controls.Inputs[10].EventHandler = function(ctrl)
  if ctrl.Boolean then 
    if string.len(ChannelBuffer) < 2 then 
      ChannelBuffer = ChannelBuffer .. '6'
      Controls.Outputs[1].String = ChannelBuffer
    end
  end 
end
Controls.Inputs[11].EventHandler = function(ctrl)
  if ctrl.Boolean then 
    if string.len(ChannelBuffer) < 2 then 
      ChannelBuffer = ChannelBuffer .. '7'
      Controls.Outputs[1].String = ChannelBuffer
    end
  end 
end
Controls.Inputs[12].EventHandler = function(ctrl)
  if ctrl.Boolean then 
    if string.len(ChannelBuffer) < 2 then 
      ChannelBuffer = ChannelBuffer .. '8'
      Controls.Outputs[1].String = ChannelBuffer
    end
  end 
end
Controls.Inputs[13].EventHandler = function(ctrl)
  if ctrl.Boolean then 
    if string.len(ChannelBuffer) < 2 then 
      ChannelBuffer = ChannelBuffer .. '9'
      Controls.Outputs[1].String = ChannelBuffer
    end
  end 
end
--Chan up and Down
Controls.Inputs[15].EventHandler = function(ctrl)
  if ctrl.Boolean then
    Controls.Outputs[6].String = 'ChannelUp'
    Controls.Outputs[2].Boolean = true
    Timer.CallAfter(function() Controls.Outputs[2].Boolean = false end, 0.2) --reset Enter Command
  end
end

Controls.Inputs[16].EventHandler = function(ctrl)
  if ctrl.Boolean then
    Controls.Outputs[6].String = 'ChannelDown'
    Controls.Outputs[2].Boolean = true
    Timer.CallAfter(function() Controls.Outputs[2].Boolean = false end, 0.2) --reset Enter Command
  end
end

--Cur TV Sel Button. Update CurTV variable and the Current Displayed Channel
--If needed, update the HDMI/IPTV selector, too
Controls.Inputs[17].EventHandler = function(ctrl17)
  CurTV = ctrl17.String
  TempChanNum = ''
  TempChanName = ''
  HDMISel = ''
  for k, v in pairs(CurChans) do 
    if v[1] == CurTV then 
      TempChanNum = v[2][1]
      TempChanName = v[2][2]
      if CurTV == 'CWR' or CurTV == 'CWL' then 
        HDMISel = v[2][3]
      end
    end
  end
  Controls.Outputs[1].String = ''
  Controls.Outputs[3].String = TempChanNum.. ' - '..TempChanName
  if HDMISel == 'IPTV' then 
    Controls.Outputs[4].Boolean = true
    Timer.CallAfter(function() Controls.Outputs[4].Boolean = false end, 0.2) 
  elseif HDMISel == 'HDMI' then
    Controls.Outputs[5].Boolean = true
    Timer.CallAfter(function() Controls.Outputs[5].Boolean = false end, 0.2) 
  end
end 

-------------TV Source Selection--------------------------
--Need to send Source Change commands 'SelectTVInput'
Controls.Inputs[18].EventHandler = function(ctrl18)
  if ctrl18.Boolean then 
    if CurTV == 'CWL' and CurChans[1][2][3] ~= 'IPTV' then
      print(string.format('%s currently on %s, changing to IPTV', CurTV,CurChans[1][2][3]))
      CurChans[1][2][3] = 'IPTV'
      Controls.Outputs[7].String = '153'
      Controls.Outputs[6].String = 'SelectTVInput'
      Controls.Outputs[2].Boolean = true
      Timer.CallAfter(function() Controls.Outputs[2].Boolean = false end, 0.2) --reset Enter Command
    elseif  CurTV == 'CWR' and CurChans[2][2][3] ~= 'IPTV' then
      CurChans[2][2][3] = 'IPTV'
      print(string.format('%s currently on %s, changing to IPTV', CurTV,CurChans[2][2][3]))
      Controls.Outputs[7].String = '153'
      Controls.Outputs[6].String = 'SelectTVInput'
      Controls.Outputs[2].Boolean = true
      Timer.CallAfter(function() Controls.Outputs[2].Boolean = false end, 0.2) --reset Enter Command
    end
  end 
end

Controls.Inputs[19].EventHandler = function(ctrl19)
  if ctrl19.Boolean then 
    if CurTV == 'CWL'and CurChans[1][2][3] ~= 'HDMI'then 
      print(string.format('%s currently on %s, changing to HDMI', CurTV,CurChans[1][2][3]))
      CurChans[1][2][3] = 'HDMI'
      Controls.Outputs[7].String = '154'
      Controls.Outputs[6].String = 'SelectTVInput'
      Controls.Outputs[2].Boolean = true
      Timer.CallAfter(function() Controls.Outputs[2].Boolean = false end, 0.2) --reset Enter Command
    elseif  CurTV == 'CWR' and CurChans[2][2][3] ~= 'HDMI'then
      print(string.format('%s currently on %s, changing to HDMI', CurTV,CurChans[2][2][3]))
      CurChans[2][2][3] = 'HDMI'
      Controls.Outputs[7].String = '154'
      Controls.Outputs[6].String = 'SelectTVInput'
      Controls.Outputs[2].Boolean = true
      Timer.CallAfter(function() Controls.Outputs[2].Boolean = false end, 0.2) --reset Enter Command
    end
  end
end

--------------Breakaway-----------------------------------
Controls.Inputs[20].EventHandler = function(ctrl20)
  IPTVCmdDest = 'Breakaway'
  BA_TempChan = ctrl20.String
  Controls.Outputs[8].String = 'Name'
  Controls.Outputs[9].String = BA_TempChan
  Timer.CallAfter(QueryPulse,0.1)
end 


--The Channel Lookup has returned results, act on them.
--Need to update info on what channel TVs are tuned to.
Controls.Inputs[24].EventHandler = function(ctrl24)
  if ctrl24.Boolean then
    if Controls.Inputs[21].String ~= 'NaC' then
      TempChanNum = Controls.Inputs[21].String
      TempChanName = Controls.Inputs[22].String
      if IPTVCmdDest == 'Tuner' then 
        for k, v in pairs(CurChans) do 
          if v[1] == CurTV then 
            v[2][1] = TempChanNum
            v[2][2] = TempChanName
          end
        end
        Controls.Outputs[1].String = ''
        Controls.Outputs[6].String = 'SelectChannel' --Set Method
        Controls.Outputs[7].String = TempChanNum
        Controls.Outputs[2].Boolean = true --Send the real Enter Command to IPTV Controller
        Controls.Outputs[3].String = TempChanNum..' - '..TempChanName --Update FB on iPad
        Timer.CallAfter(function() Controls.Outputs[2].Boolean = false end, 0.2) --reset Enter Command
      else --Changed Temporarly until MCast Audio works
        --[[McastBuff = Protocol..Controls.Inputs[23].String..Port
        Controls.Outputs[11].String = McastBuff]]
        Controls.Outputs[12].String = TempChanNum..' - '..TempChanName
        Controls.Outputs[6].String = 'Breakaway' --Code Method for changing the Dummy Audio SP2
        Controls.Outputs[7].String = TempChanNum
        Controls.Outputs[2].Boolean = true
      end 
    else 
      Controls.Outputs[1].String = 'Not Available'
      Timer.CallAfter(function(CurVal)
            ChannelBuffer = ''
            Controls.Outputs[1].String = ChannelBuffer
            end,1.0)
    end
  end
end

--System Power, comes from Load State of Snapshot 1. 
--2 (just loaded) turns everything on. 0 (something else loaded) turns stuff off.
--All this needs to do is reset the IPTV/HDMI variable. All other commands are handled in IPTV Ctrl
Controls.Inputs[25].EventHandler = function(ctrl)
  if ctrl.Value ~= 1 then 
    CurChans[1][2][3] = 'IPTV'
    CurChans[2][2][3] = 'IPTV'
    Controls.Outputs[4].Boolean = true
  end
end