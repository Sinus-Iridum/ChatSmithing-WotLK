-- Core clear/count controls stay available when optional attention is disabled.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionRows(function(self,page)
 if page=="history" then return {
  {kind="toggle",label="Clear also erases Transcript history",path="frame.clearTranscript",section="Clear button",desc="On preserves the previous behavior: remove the selected tab's retained messages. Off blanks the chat display while retaining bounded history for Transcript. The display-only clear lasts for this UI session."},
  {kind="toggle",label="Clear Blizzard chat displays too",path="frame.clearBlizzard",section="Clear button",desc="Off by default. CS Clear also clears displayed lines in Blizzard chat windows. Does not reset the native combat-event buffer or any other addon's collected statistics."},
  {kind="action",label="Show retained chat history again",section="Clear button",desc="Restore messages hidden by display-only Clear in all CS tabs and panes.",run=function() self:ShowRetainedChatHistory() end},
 } end
 if page=="tabs" then
  local id=self.forgeSelection.tabs or self.frameDB.activeTab;local cfg=self.db.tabs[id]
  if cfg then return {
   {kind="toggle",label="Show unread message number",section="Unread activity",get=function() return cfg.showUnread~=false end,set=function(_,v) cfg.showUnread=v end,desc="Hide this tab's numerical unread count. Routing, unread highlighting and optional notifications remain available."},
   {kind="number",label="Unread display limit (0 = unlimited)",section="Unread activity",min=0,max=999999999,get=function() return cfg.unreadLimit or 0 end,set=function(_,v) cfg.unreadLimit=math.floor(v) end,desc="For this tab only. A limit of 999 displays 999 from that point onward. The actual unread total and retained messages are unchanged."},
   {kind="toggle",label="Color the unread number at its limit",section="Unread activity",get=function() return cfg.unreadLimitHighlight~=false end,set=function(_,v) cfg.unreadLimitHighlight=v end,desc="Apply the limit color as soon as the unread total reaches the display limit. Requires a limit greater than zero."},
   {kind="color",label="Unread limit color",section="Unread activity",get=function() return cfg.unreadLimitColor or "ff4444" end,set=function(_,v) cfg.unreadLimitColor=v end,desc="Color for the unread number at or above its limit. Red by default; the tab name keeps its own color."},
  } end
 end
 return {}
end)
CS:RegisterEvolutionValidator(function(p)
 for _,tab in pairs(p.tabs or {}) do
  if tab.showUnread~=nil and type(tab.showUnread)~="boolean" then return nil,"Invalid tab unread-count switch" end
  if tab.unreadLimit~=nil and (not CS:EvolutionNumber(tab.unreadLimit,0,999999999) or tab.unreadLimit%1~=0) then return nil,"Invalid tab unread display limit" end
  if tab.unreadLimitHighlight~=nil and type(tab.unreadLimitHighlight)~="boolean" then return nil,"Invalid tab unread limit color switch" end
  if tab.unreadLimitColor~=nil and (type(tab.unreadLimitColor)~="string" or not tab.unreadLimitColor:match("^%x%x%x%x%x%x$")) then return nil,"Invalid tab unread limit color" end
  if tab.kind~=nil and tab.kind~="chat" and tab.kind~="combat" then return nil,"Invalid chat tab content kind" end
 end
 for _,rule in ipairs(p.filters or {}) do if rule.actions and rule.actions.blinkFrame~=nil and type(rule.actions.blinkFrame)~="boolean" then return nil,"Invalid rule frame-blink switch" end end
 return true
end)

CS:RegisterEvolutionLoader("TabAttention",function()
local defaults={tabs={},frameRules=false,frameMentions=false,frameSenders=false,senders="",duration=3,cooldown=5,color="73cfff"}
local policyDefaults={sound=false,soundFile="TellMessage",frame=false,active=false,own=false,cooldown=5}
CS:RegisterEvolution("attention",defaults,function(c)
 if type(c.tabs)~="table" or type(c.frameRules)~="boolean" or type(c.frameMentions)~="boolean" or type(c.frameSenders)~="boolean" or type(c.senders)~="string" or #c.senders>2000 or not CS:EvolutionNumber(c.duration,1,15) or not CS:EvolutionNumber(c.cooldown,0,120) or type(c.color)~="string" or not c.color:match("^%x%x%x%x%x%x$") then return nil,"Invalid frame attention settings" end
 local n=0;for id,p in pairs(c.tabs) do
  n=n+1;if n>100 or type(id)~="string" or #id>80 or type(p)~="table" then return nil,"Invalid tab attention settings" end
  F.Merge(p,policyDefaults)
  for key,v in pairs(policyDefaults) do if type(p[key])~=type(v) then return nil,"Invalid tab attention field" end end
  if #p.soundFile>512 or not CS:EvolutionNumber(p.cooldown,0,120) then return nil,"Invalid tab sound or cooldown" end
 end
 return true
end)
local function senderKey(s) return F.Lower(F.Trim(s or "")) end
function CS:GetTabAttentionPolicy(id,create)
 local c=self:GetEvolution("attention");local p=c.tabs[id]
 if not p and create then p=F.Copy(policyDefaults);c.tabs[id]=p end
 return p
end
function CS:PulseChatFrame(reason,preview)
 local c=self:GetEvolution("attention");local t=GetTime()
 if not preview and t-(self.lastChatFramePulse or -1000)<c.cooldown then return false end
 if not self.mainWindow then return false end
 self.lastChatFramePulse=t
 local f=self.chatAttentionFrame
 if not f then
  f=CreateFrame("Frame",nil,self.mainWindow);self.chatAttentionFrame=f;f:SetAllPoints(self.mainWindow);f:EnableMouse(false);f:SetFrameLevel(self.mainWindow:GetFrameLevel()+30);f.edges={}
  for i=1,4 do local edge=f:CreateTexture(nil,"OVERLAY");edge:SetTexture("Interface\\Buttons\\WHITE8X8");f.edges[i]=edge end
  local a=f.edges;a[1]:SetPoint("TOPLEFT",f,"TOPLEFT",0,0);a[1]:SetPoint("TOPRIGHT",f,"TOPRIGHT",0,0);a[1]:SetHeight(2)
  a[2]:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",0,0);a[2]:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",0,0);a[2]:SetHeight(2)
  a[3]:SetPoint("TOPLEFT",f,"TOPLEFT",0,0);a[3]:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",0,0);a[3]:SetWidth(2)
  a[4]:SetPoint("TOPRIGHT",f,"TOPRIGHT",0,0);a[4]:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",0,0);a[4]:SetWidth(2)
  f:SetScript("OnUpdate",function(owner,elapsed)
   owner.elapsed=(owner.elapsed or 0)+elapsed;if owner.elapsed<.08 then return end;owner.elapsed=0
   if GetTime()>=(owner.untilTime or 0) then owner:Hide();return end
   owner:SetAlpha(.15+.85*math.abs(math.sin(GetTime()*math.pi*2)))
  end)
 end
 for _,e in ipairs(f.edges) do e:SetVertexColor(F.RGB(c.color)) end
 f.untilTime=t+c.duration;f.reason=reason;f:SetAlpha(1);f:Show();return true
end
function CS:ObserveTabAttention(id,record)
 if type(record)~="table" or record.restored or record.filterBlocked then return end
 local p=self:GetTabAttentionPolicy(id,false)
 if not p or not (p.sound or p.frame) or (id==self.frameDB.activeTab and not p.active) then return end
 if not p.own and (record.event=="CHAT_MSG_WHISPER_INFORM" or senderKey(record.author)==senderKey(UnitName and UnitName("player") or "")) then return end
 local t=GetTime();self.tabAttentionTimes=self.tabAttentionTimes or {}
 if t-(self.tabAttentionTimes[id] or -1000)<p.cooldown then return end
 self.tabAttentionTimes[id]=t
 if p.sound and not record._csTabSoundPlayed then
  if self:PlayConfigSound(p.soundFile) then record._csTabSoundPlayed=true end
 end
 if p.frame then self:PulseChatFrame("New message: "..tostring(self.tabNames[id] or id)) end
end
local added=CS.ForgeRecordAdded
function CS:ForgeRecordAdded(id,record)
 added(self,id,record);self:ObserveTabAttention(id,record)
end
local notify=CS.ForgeNotifyRecord
function CS:ForgeNotifyRecord(record)
 if type(record)~="table" or record.restored then return notify(self,record) end
 local c=self:GetEvolution("attention");local pulse=false
 if c.frameSenders and not record.filterBlocked then
  local author=senderKey(record.author)
  for name in c.senders:gmatch("[^,;\r\n]+") do if senderKey(name)~="" and author==senderKey(name) then pulse=true;break end end
 end
 if record.filterMatches and #record.filterMatches>0 then
  if c.frameRules and not record.filterBlocked then pulse=true end
  for _,rule in ipairs(self:GetWatchFilters()) do
   if rule.actions and rule.actions.blinkFrame then
    for _,hit in ipairs(record.filterRuleIds or {}) do if rule.id==hit then pulse=true;break end end
   end
  end
 end
 if pulse then self:PulseChatFrame("Sender or message rule") end
 local result=notify(self,record)
 if c.frameMentions and record.forgeMention and not record.filterBlocked then self:PulseChatFrame("Highlighted message") end
 return result
end
local delete=CS.DeleteForgeTab
function CS:DeleteForgeTab(id,...)
 local ok,why=delete(self,id,...)
 if ok then self:GetEvolution("attention").tabs[id]=nil;if self.tabAttentionTimes then self.tabAttentionTimes[id]=nil end end
 return ok,why
end
CS:RegisterEvolutionApply(function(self)
 self.tabAttentionTimes={}
 if self.chatAttentionFrame then self.chatAttentionFrame:Hide() end
end)
local function field(label,kind,target,key,section,desc,values,lo,hi)
 return {label=label,kind=kind,target=target,key=key,section=section,desc=desc or "",values=values,min=lo,max=hi,get=function() return target[key] end,set=function(_,v) target[key]=v end}
end
CS:RegisterEvolutionRows(function(self,page)
 local out={};local c=self:GetEvolution("attention")
 if page=="tabs" then
  local id=self.forgeSelection.tabs or self.frameDB.activeTab
  if self.db.tabs[id] then local p=self:GetTabAttentionPolicy(id,true)
   out[#out+1]=field("Sound for new messages in this tab","toggle",p,"sound","Tab notifications","Off by default. One sound per incoming record, even if it reaches multiple sound-enabled tabs. The first accepting tab in tab order chooses the sound.")
   out[#out+1]=field("This tab's notification sound","sound",p,"soundFile","Tab notifications","Choose a named sound or a shared-media sound file.")
   out[#out+1]=field("Blink CS frame for this tab","toggle",p,"frame","Tab notifications","Off by default. Pulse the CS frame border when this tab receives a new message.")
   out[#out+1]=field("Notify while this tab is selected","toggle",p,"active","Tab notifications","Off by default. Otherwise sounds/frame blinking apply to messages arriving in other tabs.")
   out[#out+1]=field("Include my own messages","toggle",p,"own","Tab notifications","Off by default. Restored history never triggers these notifications.")
   out[#out+1]=field("Tab notification cooldown","number",p,"cooldown","Tab notifications","Minimum seconds between this tab's sounds/frame notifications.",nil,0,120)
   out[#out+1]={kind="action",label="Preview this tab's sound",section="Tab notifications",desc="Play the selected sound once without changing the enabled switch.",run=function() self:PlayConfigSound(p.soundFile) end}
  end
 elseif page=="notifications" then
  out[#out+1]=field("Blink CS frame on matching rules","toggle",c,"frameRules","CS frame blinking","Off by default. Unblocked message-rule matches can pulse the CS border. An individual rule can also explicitly request a pulse.")
  out[#out+1]=field("Blink CS frame on highlighted messages","toggle",c,"frameMentions","CS frame blinking","Off by default. Uses the existing Highlights & alerts matching options.")
  out[#out+1]=field("Blink CS frame for specific senders","toggle",c,"frameSenders","CS frame blinking","Off by default. Match exact sender names below.")
  out[#out+1]=field("Sender names","text",c,"senders","CS frame blinking","Exact names separated by commas, semicolons or newlines.")
  out[#out+1]=field("Frame blink duration","number",c,"duration","CS frame blinking","One shared, temporary animation; no permanent update timer.",nil,1,15)
  out[#out+1]=field("Frame blink cooldown","number",c,"cooldown","CS frame blinking","Minimum seconds between pulses, including different tabs/triggers.",nil,0,120)
  out[#out+1]=field("Frame blink color","color",c,"color","CS frame blinking","Border pulse color; existing frame opacity and text stay unchanged.")
  out[#out+1]={kind="action",label="Preview CS frame blink",section="CS frame blinking",run=function() self:PulseChatFrame("Preview",true) end}
 elseif page=="filters" then
  local rule=self.db.filters[self.forgeSelection.filters or 1]
  if rule then rule.actions=rule.actions or {};out[#out+1]=field("Blink CS frame on this rule","toggle",rule.actions,"blinkFrame","Selected rule output","Off by default. Explicitly pulse even if this rule also blocks the matching message.") end
 end
 return out
end)
CS:RegisterEvolutionCommand("attention",function(self,args)
 if args=="preview" then return self:PulseChatFrame("Preview",true) end
 self:ShowControlCenter();self:SetControlPage("notifications");return true
end,"/cs attention: frame blinking settings\n/cs attention preview: test the CS border pulse")
end)
