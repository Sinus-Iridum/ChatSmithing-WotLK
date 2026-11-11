-- Independent optional chat policies and session workflows. Original Lua 5.1.
-- Supplied add-ons informed behavior only; none of their code is loaded here.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS.defaults.profiles.Default.forge.workflow={
 sanctuary=false,
 privacy={enabled=false,friends=true,guild=true,group=true,contact=true,allow={},deny={},notify=false,sound=false,reply=false,replyText="I am currently busy. Please send in-game mail or try again later.",replyCooldown=120,limit=100,blocked=0,accepted=0},
 spam={enabled=false,duplicates=false,normalize=true,crossAuthor=false,window=30,events="CHAT_MSG_CHANNEL,CHAT_MSG_YELL",threshold=.95,model={spam=0,ham=0,words={}}},
 broadcast={enabled=false,jobs={},nextId=1},
 invite={enabled=false,keywords="invite;inv",mode="exact",events="CHAT_MSG_WHISPER",channel="",guildOnly=false,autoRaid=false,maxMembers=25,queue=true,processQueue=false,reply=false,blacklist={},cooldown=10},
 combat={enabled=false,wait=true,zone=false,notify=true,delay=5},
}
local function now() return GetTime() end
local initDB=CS.InitDatabase
function CS:InitDatabase(...)
 local result=initDB(self,...); F.Merge(self.forge,CS.defaults.profiles.Default.forge); return result
end
local function key(name) return F.Lower(F.Trim(name)) end
local function csv(text,value)
 for part in tostring(text or ""):gmatch("[^,;\r\n]+") do if key(part)==key(value) then return true end end
 return false
end
local function bounded(list,entry,limit)
 list[#list+1]=entry; while #list>limit do table.remove(list,1) end
end
function CS:WorkflowIdentity(name)
 local full=key(name); local short,realm=full:match("^([^%-]+)%-(.+)$")
 if short and realm==key(GetRealmName and GetRealmName() or ""):gsub("%s","") then return short end
 return full
end
function CS:WorkflowGuildMember(name)
 local wanted=self:WorkflowIdentity(name)
 for i=1,(GetNumGuildMembers and GetNumGuildMembers() or 0) do local member=GetGuildRosterInfo(i); if member and self:WorkflowIdentity(member)==wanted then return true end end
 return false
end
function CS:QuietSanctuary(event,language)
 if not self.forge.workflow.sanctuary or (event~="CHAT_MSG_SAY" and event~="CHAT_MSG_YELL") or not GetZonePVPInfo or GetZonePVPInfo()~="sanctuary" then return false end
 local locale=GetLocale and GetLocale() or "enUS"; local words={deDE={"Gemeinsprache","Orcisch"},frFR={"Commun","Orc"},esES={"Común","Orco"},esMX={"Común","Orco"},ruRU={"Всеобщий","Орочий"},koKR={"공용어","오크어"},zhCN={"通用语","兽人语"},zhTW={"通用語","獸人語"}}
 local pair=words[locale] or {"Common","Orcish"}; local enemy=UnitFactionGroup and UnitFactionGroup("player")=="Alliance" and pair[2] or pair[1]
 return language==enemy
end
function CS:SpamTokens(text)
 local words={}; local count=0
 for word in F.Lower(F.Plain(text)):gmatch("[%a\128-\255][%a\128-\255']+") do
  if #word<=48 and not words[word] then words[word]=true; count=count+1; if count==40 then break end end
 end
 return words
end
function CS:TrainSpam(text,spam)
 local model=self.forge.workflow.spam.model; local side=spam and "spam" or "ham"
 local tokens=self:SpamTokens(text); if not next(tokens) then return nil,"Enter an example message first." end
 if model[side]>=10000 then return nil,"Training limit reached. Reset the model to start again." end
 local total=0; for _ in pairs(model.words) do total=total+1 end
 for word in pairs(tokens) do
  local item=model.words[word]
  if item then item[side]=math.min(10000,(item[side] or 0)+1)
  elseif total<2000 then model.words[word]={spam=spam and 1 or 0,ham=spam and 0 or 1}; total=total+1 end
 end
 model[side]=model[side]+1; return true
end
function CS:SpamProbability(text)
 local model=self.forge.workflow.spam.model
 if model.spam<3 or model.ham<3 then return nil,"Train at least three junk and three wanted examples." end
 local sum,hits=0,0
 for word in pairs(self:SpamTokens(text)) do
  local item=model.words[word]
  if item then
   local s=(item.spam+.5)/(model.spam+1); local h=(item.ham+.5)/(model.ham+1)
   sum=sum+math.log(s/h); hits=hits+1
  end
 end
 if hits<3 then return nil,"Too few trained words in this message." end
 sum=F.Clamp(sum,-30,30); return 1/(1+math.exp(-sum))
end
function CS:SpamDecision(event,text,author)
 local o=self.forge.workflow.spam
 if not (o.enabled or o.duplicates) or not csv(o.events,event) then return false end
 if self:WorkflowIdentity(author)==self:WorkflowIdentity(UnitName("player")) then return false end
 if o.duplicates then
  local value=key(F.Plain(text)); if o.normalize then value=value:gsub("[%d%p%s%c]","") end
  local id=event.."\031"..(o.crossAuthor and "" or key(author)).."\031"..value:sub(1,1000)
  local cache=self.workflowDuplicates or {}; self.workflowDuplicates=cache; local t=now(); local seen=cache[id]
  cache[id]=t; local n=0
  for k,when in pairs(cache) do if t-when>F.Clamp(o.window,1,600) then cache[k]=nil else n=n+1 end end
  if n>500 then self.workflowDuplicates={[id]=t} end
  if seen and t-seen<F.Clamp(o.window,1,600) then return true,"Repeated message" end
 end
 if o.enabled then local probability=self:SpamProbability(text); if probability and probability>=F.Clamp(o.threshold,.5,.999) then return true,"Trained junk filter",probability end end
 return false
end
function CS:EvaluateWorkflowPolicy(event,text,author,language,flags,lineID)
 if not self.forge then return false end
 local o=self.forge.workflow
 if event=="CHAT_MSG_WHISPER_INFORM" then
  local who=self:WorkflowIdentity(author)
  local reply=self.workflowOwnReplies and self.workflowOwnReplies[who.."\031"..tostring(text)]
  if reply and reply>=now() then return true,"Automatic reply" end
  if (o.privacy.enabled or o.privacy.trigger.enabled) and o.privacy.contact then self.workflowContacts=self.workflowContacts or {}; self.workflowContacts[who]=true end
  return false
 end
 local whisper=event=="CHAT_MSG_WHISPER" and (o.privacy.enabled or o.privacy.trigger.enabled or o.responder.enabled)
 if not (o.sanctuary and (event=="CHAT_MSG_SAY" or event=="CHAT_MSG_YELL") or whisper or (o.spam.enabled or o.spam.duplicates) and csv(o.spam.events,event)) then return false end
 local id=event..":"..tostring(lineID and lineID~=0 and lineID or "")..":"..tostring(flags or "")..":"..tostring(language or "")..":"..tostring(author)..":"..tostring(text):sub(1,2000)
 local cache=self.workflowPolicyCache or {}; self.workflowPolicyCache=cache
 local found=cache[id]; if found and now()-found.time<(lineID and lineID~=0 and 2 or .12) then return found.block,found.reason end
 local block,reason=self:QuietSanctuary(event,language),"Sanctuary opposing language"
 local held=false
 if not block and whisper then
  local allowed,why=self:WhisperPermission(author,flags,text); block=not allowed; reason=why
  if not block and o.responder.enabled and o.responder.hold and not self:ProtectedWhisperSender(author,flags) and not self:TrustedWhisperSender(author,o.responder) and self:ReplyContext() then block=true; reason="Do not disturb" end
  held=block
  if held then
   o.privacy.blocked=o.privacy.blocked+1; self.workflowBlocked=self.workflowBlocked or {}
   bounded(self.workflowBlocked,{author=author,text=tostring(text),time=date("%H:%M:%S"),reason=reason},math.floor(F.Clamp(o.privacy.limit,10,500)))
   if o.privacy.notify then self:ShowForgeNotification("Whisper held from "..tostring(author),"privacy") end
   if o.privacy.sound then self:PlayWatchFilterSound() end
  else o.privacy.accepted=o.privacy.accepted+1 end
 end
 if not block then block,reason=self:SpamDecision(event,text,author) end
 cache[id]={time=now(),block=not not block,reason=reason}
 local n=0; for k,item in pairs(cache) do if now()-item.time>2 then cache[k]=nil else n=n+1 end end
 if n>100 then self.workflowPolicyCache={[id]=cache[id]} end
 -- Store the occurrence before any send: several native chat frames and the
 -- event-capture path can all examine this same whisper, even with cooldown 0.
 if whisper and (not block or held) then self:ReplyToWhisper(author,flags,held and reason~="Do not disturb") end
 if block and not held then self.workflowSuppressed=self.workflowSuppressed or {}; bounded(self.workflowSuppressed,{author=author,text=tostring(text),reason=reason,time=date("%H:%M:%S")},100) end
 return block,reason
end
local match=CS.FilterMatchesText
function CS:FilterMatchesText(rule,text,record)
 if not rule then return false end
 if rule.eventsCSV and F.Trim(rule.eventsCSV)~="" and not csv(rule.eventsCSV,record and record.event) then return false end
 local function includes(terms,hay)
  for part in tostring(terms or ""):gmatch("[^;\r\n]+") do part=key(part); if part~="" and key(hay):find(part,1,true) then return true end end
  return false
 end
 if includes(rule.excludes,text) or includes(rule.excludeAuthors,record and record.author) or includes(rule.excludeChannels,record and record.channelString) then return false end
 return match(self,rule,text,record)
end
function CS:NewBroadcastJob()
 local o=self.forge.workflow.broadcast; if #o.jobs>=20 then return nil,"Maximum 20 message schedules." end
 local used={}; for _,job in ipairs(o.jobs) do used[job.id]=true end
 local id; repeat id="message"..o.nextId; o.nextId=o.nextId+1 until not used[id]
 o.jobs[#o.jobs+1]={id=id,name="Message "..#o.jobs+1,text="",kind="SAY",channel="",interval=60,enabled=true,immediate=false,limit=0}
 self.forgeSelection.broadcast=id; return id
end
function CS:StopBroadcast(id)
 if id and self.activeBroadcasts then self.activeBroadcasts[id]=nil else self.activeBroadcasts={} end
end
function CS:StartBroadcast(id)
 local o=self.forge.workflow.broadcast; if not o.enabled then return nil,"Enable timed messages first." end
 for _,job in ipairs(o.jobs) do if job.id==id then
  if not job.enabled or F.Trim(job.text)=="" or #job.text>255 or job.text:sub(1,1)=="/" or job.text:find("[\r\n]") then return nil,"Enter one message of 1–255 bytes, without a slash command." end
  if not ({SAY=true,YELL=true,GUILD=true,OFFICER=true,PARTY=true,RAID=true,CHANNEL=true})[job.kind] then return nil,"Choose a supported chat destination." end
  self.activeBroadcasts=self.activeBroadcasts or {}; self.activeBroadcasts[id]={due=now()+(job.immediate and 0 or F.Clamp(job.interval,5,3600)),sent=0,signature=job.text..job.kind..job.channel..job.interval,profile=ChatSmithingDB.profile}
  self:WakeWorkflow(); return true
 end end
 return nil,"Select a schedule."
end
function CS:SendBroadcast(job)
 local target
 if job.kind=="CHANNEL" then target=GetChannelName and GetChannelName(tonumber(job.channel) or job.channel); if not target or target<1 then return nil,"Channel not joined" end
 elseif job.kind=="GUILD" or job.kind=="OFFICER" then if not IsInGuild or not IsInGuild() then return nil,"Not in a guild" end
 elseif job.kind=="PARTY" then if (GetNumPartyMembers and GetNumPartyMembers() or 0)==0 then return nil,"Not in a party" end
 elseif job.kind=="RAID" then if (GetNumRaidMembers and GetNumRaidMembers() or 0)==0 then return nil,"Not in a raid" end end
 local expanded=job.text:gsub("{player}",function() return UnitName("player") or "" end):gsub("{zone}",function() return GetRealZoneText and GetRealZoneText() or "" end):gsub("{invite}",function() return self.forge.workflow.invite.keywords:match("^[^;]+") or "" end)
 local text,err=self:ApplyOutboundFilters(expanded,job.kind,target); if not text then return nil,err end
 if #text>255 then return nil,"Rewritten message exceeds 255 bytes" end
 SendChatMessage(text,job.kind,self:GetForgeInputLanguage(),target); return true
end
function CS:InviteKeyword(text)
 local o=self.forge.workflow.invite; local hay=key(text)
 for word in o.keywords:gmatch("[^;\r\n]+") do
  word=key(word); if word~="" then
   if o.mode=="exact" and hay==word then return true end
   if o.mode=="contains" and hay:find(word,1,true) then return true end
   if o.mode=="word" and (" "..hay:gsub("%p"," ").." "):find(" "..word.." ",1,true) then return true end
  end
 end
 return false
end
function CS:WorkflowGroupContains(name)
 if not UnitExists then return false end
 for i=1,math.max(4,GetNumRaidMembers and GetNumRaidMembers() or 0) do for _,unit in ipairs({"party"..i,"raid"..i}) do if UnitExists(unit) and self:WorkflowIdentity(UnitName(unit))==self:WorkflowIdentity(name) then return true end end end
 return false
end
function CS:QueueWorkflowInvite(name)
 self.workflowInviteQueue=self.workflowInviteQueue or {}
 for _,entry in ipairs(self.workflowInviteQueue) do if key(entry.author)==key(name) then return true end end
 if #self.workflowInviteQueue>=100 then return nil,"Invitation queue is full." end
 bounded(self.workflowInviteQueue,{author=name,time=now()},100)
 if self.forge.workflow.invite.processQueue then self:WakeWorkflow() end
 return true
end
function CS:QueueOnlineInvitations(kind)
 local count=0
 if kind=="friends" then
  for i=1,(GetNumFriends and GetNumFriends() or 0) do local name,level,class,zone,connected=GetFriendInfo(i); if connected and name and self:WorkflowIdentity(name)~=self:WorkflowIdentity(UnitName("player")) and not self:WorkflowGroupContains(name) then if self:QueueWorkflowInvite(name) then count=count+1 end end end
 elseif kind=="guild" then
  for i=1,(GetNumGuildMembers and GetNumGuildMembers() or 0) do local name,rank,index,level,class,zone,note,officer,connected=GetGuildRosterInfo(i); if connected and name and self:WorkflowIdentity(name)~=self:WorkflowIdentity(UnitName("player")) and not self:WorkflowGroupContains(name) then if self:QueueWorkflowInvite(name) then count=count+1 end end end
 end
 return count
end
function CS:TryWorkflowInvite(name,manual)
 local o=self.forge.workflow.invite
 if not o.enabled or not name or name=="" or self:WorkflowIdentity(name)==self:WorkflowIdentity(UnitName("player")) or o.blacklist[self:WorkflowIdentity(name)] then return nil,"Not eligible" end
 if o.guildOnly and not self:WorkflowGuildMember(name) then return nil,"Guild members only" end
 if self:WorkflowGroupContains(name) then return nil,"Already in the group" end
 if InCombatLockdown and InCombatLockdown() then if o.queue then self:QueueWorkflowInvite(name) end; return nil,"Queued until after combat" end
 local raid=GetNumRaidMembers and GetNumRaidMembers() or 0; local party=GetNumPartyMembers and GetNumPartyMembers() or 0
 if raid>0 and not (IsRaidLeader and IsRaidLeader() or IsRaidOfficer and IsRaidOfficer()) then return nil,"Raid leader or assistant required" end
 if party>0 and raid==0 and IsPartyLeader and not IsPartyLeader() then return nil,"Party leader required" end
 if raid==0 and party>=4 and o.autoRaid and ConvertToRaid then
  self.workflowPendingConversion=self.workflowPendingConversion or {}; self.workflowPendingConversion[self:WorkflowIdentity(name)]=name
  self.workflowConversionDeadline=now()+30; ConvertToRaid(); self:QueueWorkflowInvite(name); self:WakeWorkflow(); return nil,"Converting group to raid"
 end
 local count=raid>0 and raid or party+1; local cap=math.min(math.floor(F.Clamp(o.maxMembers,2,40)),raid>0 and 40 or 5)
 if count>=cap then if o.queue then self:QueueWorkflowInvite(name) end; return nil,"Group full" end
 self.workflowInviteTimes=self.workflowInviteTimes or {}; local who=self:WorkflowIdentity(name); local last=self.workflowInviteTimes[who]
 local entries=0; for id,when in pairs(self.workflowInviteTimes) do if now()-when>600 then self.workflowInviteTimes[id]=nil else entries=entries+1 end end
 if entries>=500 and not last then return nil,"Invitation rate limit" end
 if last and now()-last<F.Clamp(o.cooldown,5,300) then return nil,"Invitation cooldown" end
 if self.workflowLastInvite and now()-self.workflowLastInvite<2 then if o.queue then self:QueueWorkflowInvite(name) end; return nil,"Invitation queue" end
 if not InviteUnit then return nil,"Client invite API unavailable" end
 local ok,err=pcall(InviteUnit,name); if not ok then return nil,tostring(err) end
 self.workflowInviteTimes[who]=now(); self.workflowLastInvite=now()
 if o.reply then self:PolicyReply(name,"Invitation sent.","invite") end
 return true
end
local route=CS.RouteClientEvent
function CS:RouteClientEvent(event,text,author,channel,flags,guid,meta)
 meta=meta or {}
 if self:EvaluateWorkflowPolicy(event,text,author,meta.language,flags,meta.clientArgs and meta.clientArgs[11]) then return end
 local o=self.forge and self.forge.workflow.invite
 if o and o.enabled and csv(o.events,event) and (o.channel=="" or key(channel):find(key(o.channel),1,true)) and self:InviteKeyword(text) then self:TryWorkflowInvite(author) end
 return route(self,event,text,author,channel,flags,guid,meta)
end
function CS:RepairNativeCombatLog(reason)
 if not CombatLogClearEntries then return nil,"Native combat-log recovery API is unavailable." end
 local ok,err=pcall(CombatLogClearEntries); if not ok then return nil,tostring(err) end
 self.workflowLastRepair=now(); self.workflowCombatEvidence=nil; self.workflowCombatPending=nil; self.workflowRepairCount=(self.workflowRepairCount or 0)+1
 if self.forge.workflow.combat.notify then self:ForgeStatus("Native combat buffer reset. ChatSmithing history retained.",true) end
 return true
end
function CS:WorkflowTick()
 local o=self.forge.workflow; local t=now(); local active=false
 for id,state in pairs(self.activeBroadcasts or {}) do
  local job; for _,entry in ipairs(o.broadcast.jobs) do if entry.id==id then job=entry end end
  if not o.broadcast.enabled or not job or not job.enabled or state.profile~=ChatSmithingDB.profile or state.signature~=job.text..job.kind..job.channel..job.interval then self.activeBroadcasts[id]=nil
  elseif not self.workflowLoading and state.due<=t then
   -- One schedule per tick; late frames never send a catch-up burst.
   if not self.workflowLastBroadcast or t-self.workflowLastBroadcast>=1 then
    local ok,err=self:SendBroadcast(job); self.workflowLastBroadcast=t; state.due=t+F.Clamp(job.interval,5,3600)
    if not ok then state.error=err else state.sent=state.sent+1; state.error=nil end
    if job.limit>0 and state.sent>=job.limit then self.activeBroadcasts[id]=nil end
   end
  end
  if self.activeBroadcasts[id] then active=true end
 end
 if not self.workflowLoading and o.invite.enabled and o.invite.processQueue and #(self.workflowInviteQueue or {})>0 then
  active=true
  if not self.workflowQueueCheck or t-self.workflowQueueCheck>=2 then
   self.workflowQueueCheck=t; local entry=self.workflowInviteQueue[1]
   if self:WorkflowGroupContains(entry.author) or self:TryWorkflowInvite(entry.author) then table.remove(self.workflowInviteQueue,1) end
  end
 end
 if next(self.workflowPendingConversion or {}) then
  if not o.invite.enabled or t>(self.workflowConversionDeadline or 0) then self.workflowPendingConversion={}
  else
   active=true
   if not self.workflowLoading and (GetNumRaidMembers and GetNumRaidMembers() or 0)>0 and (not self.workflowConversionCheck or t-self.workflowConversionCheck>=2) then
    self.workflowConversionCheck=t
    for id,name in pairs(self.workflowPendingConversion) do
     if self:WorkflowGroupContains(name) or self:TryWorkflowInvite(name) then
      self.workflowPendingConversion[id]=nil
      for i,e in ipairs(self.workflowInviteQueue or {}) do if self:WorkflowIdentity(e.author)==id then table.remove(self.workflowInviteQueue,i); break end end
     end
     break
    end
   end
  end
 end
 if o.combat.enabled and self.workflowCombatEvidence then
  active=true
  if t-self.workflowCombatEvidence>=F.Clamp(o.combat.delay,3,30) then
   if self.workflowLastCombat and self.workflowLastCombat>=self.workflowCombatEvidence-1 then self.workflowCombatEvidence=nil
   elseif not self.workflowLastRepair or t-self.workflowLastRepair>=30 then
    if o.combat.wait and InCombatLockdown and InCombatLockdown() then self.workflowCombatPending=true; self.workflowCombatEvidence=nil
    else self:RepairNativeCombatLog("Activity without combat-log events") end
   else self.workflowCombatEvidence=nil end
  end
 end
 if not active and self.workflowTimer then self.workflowTimer:Hide() end
end
function CS:WakeWorkflow()
 if not self.workflowTimer then self.workflowTimer=CreateFrame("Frame"); self.workflowTimer:SetScript("OnUpdate",function(owner,elapsed) owner.elapsed=(owner.elapsed or 0)+elapsed; if owner.elapsed>=.2 then owner.elapsed=0; CS:WorkflowTick() end end) end
 self.workflowTimer:Show()
end
function CS:ConfigureWorkflow()
 if not self.workflowEvents then
  local f=CreateFrame("Frame"); self.workflowEvents=f
  f:RegisterEvent("PLAYER_REGEN_ENABLED"); f:RegisterEvent("PLAYER_ENTERING_WORLD"); f:RegisterEvent("PLAYER_LEAVING_WORLD"); f:RegisterEvent("PARTY_MEMBERS_CHANGED"); f:RegisterEvent("RAID_ROSTER_UPDATE")
  f:SetScript("OnEvent",function(_,event,unit,action)
   if event=="COMBAT_LOG_EVENT_UNFILTERED" then CS.workflowLastCombat=now(); CS.workflowCombatEvidence=nil; CS.workflowCombatPending=nil; return end
   local o=CS.forge and CS.forge.workflow; if not o then return end
   if event=="PLAYER_LEAVING_WORLD" then CS.workflowLoading=true; CS.workflowCombatEvidence=nil; CS.workflowCombatPending=nil; return end
   if event=="UNIT_COMBAT" and o.combat.enabled and unit=="player" and action=="WOUND" and not CS.workflowCombatEvidence then CS.workflowCombatEvidence=now(); CS:WakeWorkflow() end
   if event=="PLAYER_REGEN_ENABLED" and o.combat.enabled and CS.workflowCombatPending then CS:RepairNativeCombatLog("Queued recovery") end
   if event=="PLAYER_ENTERING_WORLD" then
    CS.workflowLoading=false; CS.workflowCombatEvidence=nil; CS.workflowCombatPending=nil
    for id,state in pairs(CS.activeBroadcasts or {}) do for _,job in ipairs(o.broadcast.jobs) do if job.id==id then state.due=now()+F.Clamp(job.interval,5,3600) end end end
    local _,kind=IsInInstance(); if o.combat.enabled and o.combat.zone and CS.workflowInstance and CS.workflowInstance~=kind and not (InCombatLockdown and InCombatLockdown()) then CS:RepairNativeCombatLog("Instance transition") end; CS.workflowInstance=kind
   end
   if event=="RAID_ROSTER_UPDATE" and o.invite.enabled and (GetNumRaidMembers and GetNumRaidMembers() or 0)>0 then
    for id,name in pairs(CS.workflowPendingConversion or {}) do if CS:TryWorkflowInvite(name) then CS.workflowPendingConversion[id]=nil; for i,e in ipairs(CS.workflowInviteQueue or {}) do if CS:WorkflowIdentity(e.author)==id then table.remove(CS.workflowInviteQueue,i); break end end end end
   end
   if o.invite.enabled and o.invite.processQueue and #(CS.workflowInviteQueue or {})>0 then CS:WakeWorkflow() end
  end)
 end
 local f=self.workflowEvents
 if self.forge.workflow.combat.enabled then f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED"); f:RegisterEvent("UNIT_COMBAT") else f:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED"); f:UnregisterEvent("UNIT_COMBAT"); self.workflowCombatEvidence=nil; self.workflowCombatPending=nil end
 if not self.workflowFilters and ChatFrame_AddMessageEventFilter then
  self.workflowFilters=true
  local filter=function(_,event,text,author,language,channel,target,flags,zone,index,base,unused,lineID) if CS:EvaluateWorkflowPolicy(event,text,author,language,flags,lineID) then return true end end
  for _,event in ipairs(CS.chatEvents) do if event:match("^CHAT_MSG_") and event~="CHAT_MSG_ADDON" then ChatFrame_AddMessageEventFilter(event,filter) end end
 end
end
local apply=CS.ApplyForgeSettings
function CS:ApplyForgeSettings(...)
 local result=apply(self,...); self:ConfigureWorkflow(); self.workflowPolicyCache={}; self:WorkflowTick(); return result
end
local profile=CS.ApplyProfile
function CS:ApplyProfile(name,...)
 if not ChatSmithingDB.profiles[name] or InCombatLockdown and InCombatLockdown() then return profile(self,name,...) end
 self:StopBroadcast(); self.workflowInviteQueue={}; self.workflowPendingConversion={}; self.workflowContacts={}; self.workflowBlocked={}; self.workflowSuppressed={}; self.workflowReplies={}; self.workflowDuplicates={}; self.workflowPolicyCache={}
 return profile(self,name,...)
end
local initialize=CS.Initialize
function CS:Initialize(...)
 local result=initialize(self,...); self:ConfigureWorkflow(); return result
end
