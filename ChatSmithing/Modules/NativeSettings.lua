-- Per-tab chat groups mirror the original 30300 settings concepts, not its globals.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS.chatGroupSections={
 {"Player messages",{{"SAY","Say"},{"EMOTE","Emote"},{"YELL","Yell"},{"GUILD","Guild chat"},{"OFFICER","Officer chat"},{"GUILD_ACHIEVEMENT","Guild announcement"},{"ACHIEVEMENT","Achievement"},{"WHISPER","Whisper"},{"BN_WHISPER","Real ID whisper",true},{"PARTY","Party"},{"PARTY_LEADER","Party leader"},{"RAID","Raid"},{"RAID_LEADER","Raid leader"},{"RAID_WARNING","Raid warning"},{"BATTLEGROUND","Battleground"},{"BATTLEGROUND_LEADER","Battleground leader"},{"BN_CONVERSATION","Real ID conversation",true}}},
 {"Progress and loot",{{"COMBAT_XP_GAIN","Experience",true},{"COMBAT_HONOR_GAIN","Honor",true},{"COMBAT_FACTION_CHANGE","Reputation",true},{"SKILL","Skill-ups",true},{"LOOT","Item loot",true},{"MONEY","Money loot",true},{"TRADESKILLS","Tradeskills",true},{"OPENING","Opening",true},{"PET_INFO","Pet info",true},{"COMBAT_MISC_INFO","Misc info",true}}},
 {"World and system",{{"SYSTEM","System messages",true},{"ERRORS","Errors",true},{"IGNORED","Ignored",true},{"CHANNEL","Channel notices",true},{"TARGETICONS","Target icons",true},{"BN_INLINE_TOAST_ALERT","Battle.net alerts",true},{"BG_SYSTEM_HORDE","Battleground Horde",true},{"BG_SYSTEM_ALLIANCE","Battleground Alliance",true},{"BG_SYSTEM_NEUTRAL","Battleground neutral",true}}},
 {"Creature messages",{{"MONSTER_SAY","Creature Say",true},{"MONSTER_EMOTE","Creature Emote",true},{"MONSTER_YELL","Creature Yell",true},{"MONSTER_WHISPER","Creature Whisper",true},{"RAID_BOSS_EMOTE","Boss Emote",true},{"RAID_BOSS_WHISPER","Boss Whisper",true}}},
}
function CS:TabEventGroup(record)
 local event=record.event or ""; if event=="UI_ERROR_MESSAGE" then return "ERRORS" end
 if event=="UI_INFO_MESSAGE" or event=="CS_MIRROR" then return "SYSTEM" end
 if event=="CHAT_MSG_CHANNEL" then return "CHANNEL_MESSAGES" end
 if event:match("^CHAT_MSG_CHANNEL_") then return "CHANNEL" end
 if event=="CHAT_MSG_MONSTER_PARTY" then return "PARTY" end
 if event=="CHAT_MSG_FILTERED" or event=="CHAT_MSG_RESTRICTED" then return "ERRORS" end
 if event:match("^CHAT_MSG_BN_INLINE_TOAST_") then return "BN_INLINE_TOAST_ALERT" end
 if event:match("^CHAT_MSG_BN_CONVERSATION") then return "BN_CONVERSATION" end
 if event=="CHAT_MSG_WHISPER_INFORM" then return "WHISPER" end
 if event=="CHAT_MSG_AFK" or event=="CHAT_MSG_DND" then return "WHISPER" end
 if event=="CHAT_MSG_BN_WHISPER_INFORM" then return "BN_WHISPER" end
 if event=="CHAT_MSG_TEXT_EMOTE" then return "EMOTE" end
 if event=="CHAT_MSG_CURRENCY" or event=="CHAT_MSG_GUILD_ITEM_LOOTED" then return "LOOT" end
 if event=="CHAT_MSG_BOSS_EMOTE" then return "RAID_BOSS_EMOTE" end
 if event=="CHAT_MSG_BOSS_WHISPER" then return "RAID_BOSS_WHISPER" end
 return event:gsub("^CHAT_MSG_","")
end
function CS:TabChannelKey(name) return F.Lower(tostring(name or ""):gsub("^%d+%.%s*",""):gsub("%s%-%s.*$","")) end
function CS:EnsureTabChatSettings(cfg)
 cfg.routing=cfg.routing or {}; local r=cfg.routing
 r.groupEnabled=r.groupEnabled or {}; r.groupColors=r.groupColors or {}; r.groupClasses=r.groupClasses or {}
 r.channelEnabled=r.channelEnabled or {}; r.channelColors=r.channelColors or {}; r.channelClasses=r.channelClasses or {}
 return r
end
function CS:TabGroupDefault(id,group)
 local event=group=="ERRORS" and "UI_ERROR_MESSAGE" or group=="CHANNEL_MESSAGES" and "CHAT_MSG_CHANNEL" or group=="CHANNEL" and "CHAT_MSG_CHANNEL_NOTICE" or "CHAT_MSG_"..group
 return self:DefaultTabAccepts(id,{event=event,channelString="",rawText="",text=""}) and true or false
end
local accepts=CS.ForgeTabAccepts
function CS:ForgeTabAccepts(id,record,fallback)
 local cfg=self.db.tabs[id]; local r=cfg and cfg.routing
 if r then
  local group=self:TabEventGroup(record); local choice=r.groupEnabled and r.groupEnabled[group]
  local channel; if record.event=="CHAT_MSG_CHANNEL" and r.channelEnabled then channel=r.channelEnabled[self:TabChannelKey(record.channelString)] end
  if channel~=nil then choice=channel end
  if choice==false then return false end
  if choice==true then
   -- Explicit category selection supersedes only the built-in event selection.
   -- The remaining text/author/channel/exclusion refinements still apply.
   local old=r.custom; r.custom=true; local result=accepts(self,id,record,fallback); r.custom=old; return result
  end
 end
 return accepts(self,id,record,fallback)
end
function CS:GetTabPaint(record,id)
 local cfg=self.db.tabs[id or self.frameDB.activeTab]; local r=cfg and cfg.routing; if not r then return end
 local group=self:TabEventGroup(record); local color=r.groupColors and r.groupColors[group]; local classes=r.groupClasses and r.groupClasses[group]
 if record.event=="CHAT_MSG_CHANNEL" then local name=self:TabChannelKey(record.channelString); color=r.channelColors and r.channelColors[name] or color; if r.channelClasses and r.channelClasses[name]~=nil then classes=r.channelClasses[name] end end
 if not color and classes==nil then return end
 return {hex=color and "|cff"..F.Hex(color),classes=classes,event=record.event,channel=record.channelString,sourceColor=record.addMessageHex or record.renderHex}
end
local color=CS.ForgeChatColor
function CS:ForgeChatColor(event,channel)
 if self.tabPaintContext and self.tabPaintContext.hex then return self.tabPaintContext.hex end
 return color(self,event,channel)
end
function CS:GetTabNameColor(author)
 local context=self.tabPaintContext; if not context or context.classes==nil then return end
 if context.classes then
  local class=self.classCache and self.classCache[F.Lower(tostring(author):gsub("%-.+$",""))]
  local rgb=class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if rgb then return string.format("|cff%02x%02x%02x",rgb.r*255,rgb.g*255,rgb.b*255) end
  return "|cffffffff"
 end
 local info=ChatTypeInfo and ChatTypeInfo[tostring(context.event):gsub("^CHAT_MSG_","")]
 return context.hex or color(self,context.event,context.channel) or context.sourceColor or (info and string.format("|cff%02x%02x%02x",info.r*255,info.g*255,info.b*255)) or "|cffffffff"
end
local render=CS.GetRenderableLine
function CS:GetRenderableLine(record,tabId)
 if type(record)~="table" then return render(self,record) end
 local context=self:GetTabPaint(record,tabId)
 if not context then return render(self,record) end
 local copy={}; for k,v in pairs(record) do copy[k]=v end; copy._displayRevision=nil
 if context.hex then copy.renderHex=context.hex; copy.addMessageHex=context.hex end
 local previous=self.tabPaintContext; self.tabPaintContext=context
 local ok,result=pcall(render,self,copy); self.tabPaintContext=previous
 if not ok then error(result) end
 return result
end
function CS:NativeChatGroupRows(id,channelsOnly)
 local cfg=self.db.tabs[id]; if not cfg then return {} end
 local r=self:EnsureTabChatSettings(cfg); local rows={}
 local function group(group,label,section,channel,noClass)
  local enabled=channel and r.channelEnabled or r.groupEnabled; local colors=channel and r.channelColors or r.groupColors; local classes=channel and r.channelClasses or r.groupClasses
  local current=enabled[group]; if current==nil then if channel then current=self:TabGroupDefault(id,"CHANNEL_MESSAGES") else current=self:TabGroupDefault(id,group) end end
  local d={kind="chatgroup",label=label,section=section,group=group,channel=channel,noClass=noClass,fullWidth=true,maxWidth=440,uid="category:"..id..":"..group}
  d.get=function() return CS:ForgeGetOption(d.enabled) end
  d.enabled={kind="toggle",label="Receive "..label,target=enabled,key=group,get=function() local v=enabled[group]; if v==nil then return current end; return v end,set=function(_,v) enabled[group]=v end}
  local colorKey=channel and ("CHANNEL"..(label:match("^(%d+)") or "")) or group
  local info=ChatTypeInfo and ChatTypeInfo[colorKey]; local default=info and string.format("%02x%02x%02x",info.r*255,info.g*255,info.b*255) or "ffffff"
  d.color={kind="color",label=label.." color",target=colors,key=group,get=function() return colors[group] or default end,set=function(_,v) colors[group]=v end}
  d.classes={kind="toggle",label=label.." class names",target=classes,key=group,get=function() if classes[group]==nil then return CS.frameDB.nameColorMode~="white" end; return classes[group] end,set=function(_,v) classes[group]=v end}
  for _,setting in ipairs({d.enabled,d.color,d.classes}) do setting.applyTab=id; setting.applyKind=setting==d.enabled and "routing" or "paint" end
  rows[#rows+1]=d
 end
 if channelsOnly then
  local names={}; if GetChannelList then local values={GetChannelList()}; for i=1,#values,2 do local name=values[i+1]; if type(name)=="string" then names[self:TabChannelKey(name)]=values[i]..". "..name end end end
  for name in pairs(r.channelEnabled) do names[name]=names[name] or name end
  for name in pairs(r.channelColors) do names[name]=names[name] or name end
  for _,name in ipairs(F.Keys(names)) do group(name,names[name],"Joined channels",true,false) end
  if not next(names) then rows[#rows+1]={kind="info",label="No joined channels",desc="Join a chat channel in the game; its switches and color controls appear here.",section="Joined channels"} end
 else for _,section in ipairs(self.chatGroupSections) do for _,entry in ipairs(section[2]) do group(entry[1],entry[2],section[1],false,entry[3]) end end end
 return rows
end
local row=CS.RenderForgeRow
function CS:RenderForgeRow(widget,d,y,width)
 if widget.groupUI then widget.groupUI:Hide() end
 if d.kind~="chatgroup" then return row(self,widget,d,y,width) end
 widget.updating=true; widget.descriptor=d; widget:ClearAllPoints(); widget:SetPoint("TOPLEFT",widget:GetParent(),"TOPLEFT",0,-y); widget:SetWidth(width); widget:SetHeight(32)
 for _,part in ipairs({widget.label,widget.desc,widget.button,widget.edit,widget.slider,widget.extra,widget.swatch,widget.check}) do part:Hide() end
 if not widget.groupUI then
  local g=CreateFrame("Frame",nil,widget); widget.groupUI=g; g:SetAllPoints(widget)
  g.receive=self:ConfigButton(g,"",20,20); g.receive:SetPoint("LEFT",g,"LEFT",2,0)
  g.mark=g.receive:CreateTexture(nil,"OVERLAY"); g.mark:SetAllPoints(g.receive); g.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  g.label=self:ConfigText(g,"",12); g.label:SetPoint("LEFT",g.receive,"RIGHT",8,0); g.label:SetHeight(24)
  g.color=self:ConfigButton(g,"Color",68,24); g.color:SetPoint("RIGHT",g,"RIGHT",-92,0)
  g.swatch=g.color:CreateTexture(nil,"OVERLAY"); g.swatch:SetPoint("LEFT",g.color,"LEFT",5,0); g.swatch:SetWidth(15); g.swatch:SetHeight(15); g.color.text:SetPoint("CENTER",g.color,"CENTER",9,0)
  g.classes=self:ConfigButton(g,"Class",72,24); g.classes:SetPoint("RIGHT",g,"RIGHT",-12,0)
  g.reset=self:ConfigButton(g,"-",16,20); g.reset:SetPoint("RIGHT",g,"RIGHT",5,0); self:ConfigTip(g.reset,"Inherit this category","Remove this row's receive, color and class-name overrides.")
 end
 local g=widget.groupUI; g:Show(); g.label:SetWidth(math.max(65,width-208)); g.label:SetText(d.label)
 if self:ForgeGetOption(d.enabled) then g.mark:Show() else g.mark:Hide() end
 g.receive:SetScript("OnClick",function() CS:ForgeSetOption(d.enabled,not CS:ForgeGetOption(d.enabled)) end)
 g.swatch:SetTexture(F.RGB(self:ForgeGetOption(d.color))); g.color:SetScript("OnClick",function() CS:OpenConfigColor(d.color) end)
 g.classes.text:SetText(self:ForgeGetOption(d.classes) and "Class: on" or "Class: off"); g.classes:SetScript("OnClick",function() CS:ForgeSetOption(d.classes,not CS:ForgeGetOption(d.classes)) end)
 if d.noClass then g.classes:Hide() else g.classes:Show() end
 g.reset:SetScript("OnClick",function() d.enabled.target[d.group]=nil; d.color.target[d.group]=nil; d.classes.target[d.group]=nil; CS.configUndo={}; CS:ApplyForgeTabOption(d.enabled.applyTab,"paint"); CS:BuildForgePage() end)
 self:ConfigTipOnce(g.receive,"Receive messages","Choose whether this tab receives this category. Other tab refinements still apply.")
 widget.updating=nil; widget:Show(); return 36
end
function CS:ConfigTipOnce(owner,title,description) if not owner._csTipOnce then owner._csTipOnce=true; self:ConfigTip(owner,title,description) end end
function CS:OpenNativeChatSettings(frame)
 frame=frame or DEFAULT_CHAT_FRAME or _G.ChatFrame1
 if not ChatConfigFrame or not ShowUIPanel or not frame then return nil,"Native settings are unavailable." end
 if InCombatLockdown and InCombatLockdown() then return nil,"Open native settings after combat." end
 local id=frame.GetID and frame:GetID() or tonumber((frame:GetName() or ""):match("(%d+)$")); if not id or id<1 then return nil,"Native chat frame has no valid ID." end
 if ChatConfigFrame:IsShown() and HideUIPanel then HideUIPanel(ChatConfigFrame) end
 CURRENT_CHAT_FRAME_ID=id; ShowUIPanel(ChatConfigFrame)
 if self.PresentConfigWindow then self:PresentConfigWindow(ChatConfigFrame,true) end
 return true
end
function CS:ShowForgeCombatConfig()
 local source,err=self:EnsureForgeCombatEngine(); if not source then self:ForgeStatus(err,false); return end
 local ok,why=self:OpenNativeChatSettings(source); if not ok then self:ForgeStatus(why,false) end; return ok,why
end
