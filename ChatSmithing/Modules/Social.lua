-- Optional per-sender whisper rules and contextual replies. Original 30300 APIs.
local CS,F=ChatSmithing,ChatSmithing.Forge
local defaults=CS.defaults.profiles.Default.forge
defaults.ui.pinPreviews=true
defaults.input.hideChannelWhenNative=false
defaults.workspace.controls.hidden={}
local p=defaults.workflow.privacy
p.trigger={enabled=false,words="",mode="word",respectAllow=true,persist=false,senders={}}
p.replyMode="fixed"; p.replyMessages=""
defaults.workflow.responder={enabled=false,dnd=false,hold=false,nativeFlagReplies=false,notify=false,friends=true,guild=true,group=true,cooldown=120,mode="cycle",messages="I am currently busy. Please try again later.",contexts={
 boss={enabled=false,messages="I am fighting {boss} in {instance}. I will reply after combat."},
 combat={enabled=false,messages="I am in combat in {zone}. I will reply when I can."},
 dungeon={enabled=false,messages="I am in {instance} with a dungeon group. I will reply when I can."},
 raid={enabled=false,messages="I am raiding {instance}. I will reply when I can."},
 arena={enabled=false,messages="I am in an arena match. I will reply after the match."},
 battleground={enabled=false,messages="I am in {instance}. I will reply when I can."},
 afk={enabled=false,messages="I am away. Please try again later."},
 nativeDnd={enabled=false,messages="I am busy. Please try again later."},
 party={enabled=false,messages="I am playing with a group in {zone}. I will reply when I can."},
 world={enabled=false,messages="I am busy in {zone}. I will reply when I can."},
}}
CS.responderContexts={"boss","combat","dungeon","raid","arena","battleground","afk","nativeDnd","party","world"}
CS.responderContextNames={boss="Boss combat",combat="Any combat",dungeon="Dungeon",raid="Raid instance",arena="Arena",battleground="Battleground",afk="Away flag",nativeDnd="Blizzard DND flag",party="In a party or raid",world="Outside instances"}
local function now() return GetTime() end
local function clean(text) return F.Lower(F.Trim(text)) end
function CS:ShouldShowInputChannel()
 return self.frameDB.showChannelSelector~=false and not (self.frameDB.nativeInputMode and self.forge and self.forge.input.hideChannelWhenNative)
end
function CS:ProtectedWhisperSender(name,flags)
 return flags=="GM" or flags=="DEV" or self:WorkflowIdentity(name)==self:WorkflowIdentity(UnitName("player"))
end
function CS:TrustedWhisperSender(name,options)
 local who=self:WorkflowIdentity(name); local o=options or self.forge.workflow.privacy
 if self.forge.workflow.privacy.allow[who] then return true end
 if o.contact and self.workflowContacts and self.workflowContacts[who] then return true end
 if o.friends then for i=1,(GetNumFriends and GetNumFriends() or 0) do local friend=GetFriendInfo(i); if friend and self:WorkflowIdentity(friend)==who then return true end end end
 if o.guild and self:WorkflowGuildMember(name) then return true end
 if o.group and self:WorkflowGroupContains(name) then return true end
 return false
end
function CS:WhisperTriggerMatches(text)
 local o=self.forge.workflow.privacy.trigger; local hay=clean(F.Plain(text))
 for phrase in tostring(o.words):gmatch("[^;\r\n]+") do
  phrase=clean(phrase)
  if phrase~="" then
   if o.mode=="exact" and hay==phrase then return true end
   if o.mode=="contains" and hay:find(phrase,1,true) then return true end
   if o.mode=="word" then
    local word=phrase:gsub("[%p%s]+"," "); local words=" "..hay:gsub("[%p%s]+"," ").." "
    if words:find(" "..word.." ",1,true) then return true end
   end
  end
 end
 return false
end
function CS:TriggeredWhisperSenders()
 local out={}; for who in pairs(self.workflowTriggered or {}) do out[who]=true end
 if self.forge.workflow.privacy.trigger.persist then for who in pairs(self.forge.workflow.privacy.trigger.senders) do out[who]=true end end
 return out
end
function CS:UnblockTriggeredSender(name)
 local who=self:WorkflowIdentity(name)
 if who=="all" then self.workflowTriggered={}; self.forge.workflow.privacy.trigger.senders={}
 else if self.workflowTriggered then self.workflowTriggered[who]=nil end; self.forge.workflow.privacy.trigger.senders[who]=nil end
 self.workflowPolicyCache={}; return true
end
function CS:WhisperPermission(name,flags,text)
 local o=self.forge.workflow.privacy
 if self:ProtectedWhisperSender(name,flags) then return true end
 local who=self:WorkflowIdentity(name)
 if o.enabled and o.deny[who] then return false,"Whisper access" end
 local trusted=self:TrustedWhisperSender(name)
 local t=o.trigger
 if t.enabled and not (t.respectAllow and trusted) then
  self.workflowTriggered=self.workflowTriggered or {}
  if self.workflowTriggered[who] or t.persist and t.senders[who] then return false,"Keyword sender block" end
  if self:WhisperTriggerMatches(text) then
   local count=0; for _ in pairs(self:TriggeredWhisperSenders()) do count=count+1 end
   if count<500 then self.workflowTriggered[who]=true; if t.persist then t.senders[who]=true end; return false,"Keyword sender block" end
  end
 end
 if o.enabled and not trusted then return false,"Whisper access" end
 return true
end
function CS:ReplyMessages(text)
 local out={}
 for line in tostring(text or ""):gmatch("[^\r\n]+") do
  line=F.Trim(line); if line~="" and #line<=255 and not line:find("|H") then out[#out+1]=line; if #out==20 then break end end
 end
 return out
end
function CS:ChooseReply(messages,mode,bucket)
 local list=self:ReplyMessages(messages); if #list==0 then return nil end
 if mode=="random" then return list[math.random(#list)] end
 if mode=="fixed" then return list[1] end
 self.workflowReplySequence=self.workflowReplySequence or {}
 local index=(self.workflowReplySequence[bucket] or 0)%#list+1; self.workflowReplySequence[bucket]=index; return list[index]
end
function CS:CurrentReplyBoss()
 if not UnitAffectingCombat or not UnitAffectingCombat("player") then return nil end
 -- This client has no modern encounter journal/encounter API. Only identify
 -- an observed hostile boss unit that is itself fighting; otherwise omit it.
 for _,unit in ipairs({"target","focus","targettarget","focustarget"}) do
  if UnitExists and UnitExists(unit) and UnitCanAttack and UnitCanAttack("player",unit) and UnitAffectingCombat(unit)
   and (UnitClassification and UnitClassification(unit)=="worldboss" or UnitLevel and UnitLevel(unit)==-1) then
   return UnitName(unit)
  end
 end
end
function CS:ReplyContext()
 local o=self.forge.workflow.responder
 if o.dnd then return "manual",o.messages end
 local inside,kind=false,"none"; if IsInInstance then inside,kind=IsInInstance() end
 local combat=UnitAffectingCombat and UnitAffectingCombat("player")
 local matches={boss=combat and self:CurrentReplyBoss(),combat=combat,dungeon=inside and kind=="party",raid=inside and kind=="raid",arena=kind=="arena",battleground=kind=="pvp",afk=UnitIsAFK and UnitIsAFK("player"),nativeDnd=UnitIsDND and UnitIsDND("player"),party=(GetNumPartyMembers and GetNumPartyMembers() or 0)>0 or (GetNumRaidMembers and GetNumRaidMembers() or 0)>0,world=not inside}
 for _,id in ipairs(self.responderContexts) do if o.contexts[id].enabled and matches[id] then return id,o.contexts[id].messages end end
end
function CS:ExpandReply(text)
 local instance=GetInstanceInfo and GetInstanceInfo() or GetRealZoneText and GetRealZoneText() or "the instance"
 local tokens={player=UnitName("player") or "",zone=GetRealZoneText and GetRealZoneText() or "the area",instance=instance,boss=self:CurrentReplyBoss() or "a boss"}
 return tostring(text):gsub("{([%a]+)}",function(token) return tokens[token] or "{"..token.."}" end)
end
function CS:PolicyReply(name,text,reason,cooldownOverride)
 if not name or name=="" or not text then return false end
 text=self:ExpandReply(text)
 if text=="" or #text>255 or text:find("[\r\n]") or text:find("|H") then return false end
 local who=self:WorkflowIdentity(name); local cache=self.workflowReplies or {}; self.workflowReplies=cache
 local cooldown=cooldownOverride or (reason=="privacy" and F.Clamp(self.forge.workflow.privacy.replyCooldown,0,3600) or 60)
 local n=0; for id,when in pairs(cache) do if now()-when>3600 then cache[id]=nil else n=n+1 end end
 if n>=500 and not cache[who] then return false end
 if cache[who] and now()-cache[who]<cooldown then return false end
 cache[who]=now(); self.workflowOwnReplies=self.workflowOwnReplies or {}; self.workflowOwnReplies[who.."\031"..text]=now()+15
 for id,untilTime in pairs(self.workflowOwnReplies) do if untilTime<now() then self.workflowOwnReplies[id]=nil end end
 SendChatMessage(text,"WHISPER",nil,name); return true
end
function CS:ReplyToWhisper(author,flags,held)
 if self.workflowLoading or self:ProtectedWhisperSender(author,flags) then return end
 local last=self.workflowReplies and self.workflowReplies[self:WorkflowIdentity(author)]
 if held then
  local o=self.forge.workflow.privacy; if not o.reply then return end
  if last and now()-last<F.Clamp(o.replyCooldown,0,3600) then return false end
  local message=o.replyMode=="fixed" and o.replyText or self:ChooseReply(o.replyMessages,o.replyMode,"privacy")
  return self:PolicyReply(author,message,"privacy")
 end
 local o=self.forge.workflow.responder
 if not o.enabled or self:TrustedWhisperSender(author,o) then return end
 if last and now()-last<F.Clamp(o.cooldown,0,3600) then return false end
 local context,messages=self:ReplyContext(); if not context then return end
 -- Blizzard already sends an AFK/DND response; do not add another message.
 if not o.nativeFlagReplies and (UnitIsAFK and UnitIsAFK("player") or UnitIsDND and UnitIsDND("player")) then return end
 local message=self:ChooseReply(messages,o.mode,"context:"..context)
 local sent=self:PolicyReply(author,message,"context",F.Clamp(o.cooldown,0,3600))
 if sent and o.notify then self:ShowForgeNotification("Automatic reply to "..tostring(author).." ("..tostring(self.responderContextNames[context] or "Do not disturb")..")","reply") end
 return sent
end
function CS:OpenHeldWhispers()
 local lines={}; for _,entry in ipairs(self.workflowBlocked or {}) do lines[#lines+1]="["..tostring(entry.time).."] "..tostring(entry.author)..": "..tostring(entry.text).." ("..tostring(entry.reason)..")" end
 self:ShowForgeText("Held whispers",#lines>0 and table.concat(lines,"\n") or "No held whispers in this session.",true)
end
function CS:OpenTriggeredSenders()
 local names=F.Keys(self:TriggeredWhisperSenders()); local items={}
 for _,name in ipairs(names) do local who=name; items[#items+1]={label="Unblock "..who,value=who} end
 items[#items+1]={label="Unblock all keyword-triggered senders",value="all"}
 self:ForgeDropdown(self.controlFrame and self.controlFrame:IsShown() and self.controlFrame or self.mainWindow or UIParent,items,nil,function(who) CS:UnblockTriggeredSender(who); CS:RefreshControlCenter() end)
end
local profile=CS.ApplyProfile
function CS:ApplyProfile(name,...)
 if not ChatSmithingDB.profiles[name] or InCombatLockdown and InCombatLockdown() then return profile(self,name,...) end
 self.workflowTriggered={}; self.workflowReplySequence={}; self.workflowOwnReplies={}
 return profile(self,name,...)
end
