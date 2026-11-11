-- CS-only NPC display policy. Never filter Blizzard events or DBM consumers.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionPage({id="npcdialogue",group="alerts",label="NPC dialogue",desc="Mute a speaker or sentence, snooze NPC speech and suppress repeated dialogue."})
-- Keep this beside ordinary message rules, including when its module is disabled.
for i,p in ipairs(CS.configPages) do
 if p.id=="npcdialogue" then table.remove(CS.configPages,i);break end
end
for i,p in ipairs(CS.configPages) do
 if p.id=="filters" then table.insert(CS.configPages,i+1,CS.Evolution.pages.npcdialogue);break end
end

CS:RegisterEvolutionLoader("NPCDialogue",function()
local ordinary={CHAT_MSG_MONSTER_SAY=true,CHAT_MSG_MONSTER_YELL=true,CHAT_MSG_MONSTER_EMOTE=true}
local events={
 CHAT_MSG_MONSTER_SAY="NPC Say",CHAT_MSG_MONSTER_YELL="NPC Yell",CHAT_MSG_MONSTER_EMOTE="NPC Emote",
 CHAT_MSG_MONSTER_WHISPER="NPC Whisper",CHAT_MSG_MONSTER_PARTY="NPC Party",
 CHAT_MSG_RAID_BOSS_EMOTE="Boss Emote",CHAT_MSG_RAID_BOSS_WHISPER="Boss Whisper",
 CHAT_MSG_BOSS_EMOTE="Boss Emote",CHAT_MSG_BOSS_WHISPER="Boss Whisper",
}
local eventOrder={"CHAT_MSG_MONSTER_SAY","CHAT_MSG_MONSTER_YELL","CHAT_MSG_MONSTER_EMOTE","CHAT_MSG_MONSTER_WHISPER","CHAT_MSG_MONSTER_PARTY","CHAT_MSG_RAID_BOSS_EMOTE","CHAT_MSG_RAID_BOSS_WHISPER"}
local LIMIT,CACHE=100,256
local defaults={enabled=false,includeBoss=false,repeatAll=false,repeatMinutes=10,defaultMinutes=30,defaultScope="area",nextID=1,rules={}}
local function clock() return type(time)=="function" and time() or math.floor(GetTime()) end
local function finite(n,lo,hi) return type(n)=="number" and n==n and n>=lo and n<=hi end
local function safe(s,max) return type(s)=="string" and #s<=max and not s:find("[%z\1-\8\11\12\14-\31]") end
local function nameKey(s) return F.Lower(F.Trim(s or "")) end
local function plain(s) return F.Trim(F.Plain(tostring(s or "")):gsub("%s+"," ")) end
local function boss(event) return event and (event:match("^CHAT_MSG_RAID_BOSS_") or event:match("^CHAT_MSG_BOSS_")) end
local function validRule(r)
 if type(r)~="table" or not safe(r.id,40) or not r.id:match("^npc%-%d+$") or type(r.enabled)~="boolean" then return false end
 if r.mode~="speaker" and r.mode~="line" and r.mode~="repeats" and r.mode~="type" then return false end
 if not safe(r.name,200) or r.name:find("[|%c]") or not finite(r.npcID,0,16777215) or r.npcID%1~=0 or not safe(r.text,4000) then return false end
 if r.event~="" and not events[r.event] then return false end
 if r.scope~="area" and r.scope~="all" then return false end
 if not safe(r.area,512) or not safe(r.areaName,300) or not finite(r.expires,0,100000000000) or type(r.untilLeave)~="boolean" or type(r.session)~="boolean" or not finite(r.repeatMinutes,1,1440) then return false end
 if r.scope=="area" and r.area=="" then return false end
 if r.mode~="type" and r.name=="" and r.npcID==0 then return false end
 if r.mode=="line" and r.text=="" then return false end
 return true
end
CS:RegisterEvolution("npcdialogue",defaults,function(cfg)
 for _,key in ipairs({"enabled","includeBoss","repeatAll"}) do if type(cfg[key])~="boolean" then return nil,"Invalid NPC dialogue switch" end end
 if not finite(cfg.repeatMinutes,1,1440) or not finite(cfg.defaultMinutes,1,10080) or not finite(cfg.nextID,1,2147483646) or cfg.nextID%1~=0 or (cfg.defaultScope~="area" and cfg.defaultScope~="all") then return nil,"Invalid NPC dialogue defaults" end
 if type(cfg.rules)~="table" or #cfg.rules>LIMIT then return nil,"Too many NPC dialogue rules" end
 local seen={};local count=0
 for index,r in pairs(cfg.rules) do
  count=count+1
  if type(index)~="number" or index%1~=0 or index<1 or index>#cfg.rules or not validRule(r) or r.session or seen[r.id] then return nil,"Invalid NPC dialogue rule" end
  seen[r.id]=true
 end
 if count~=#cfg.rules then return nil,"Invalid NPC dialogue rule list" end
 return true
end)

function CS:NPCDialogueID(guid)
 -- Original 30300 creature/vehicle GUIDs encode the creature entry in hex 7..12.
 if type(guid)=="string" and #guid==18 and guid:match("^0[xX][fF]1[35]0%x+$") then
  local id=tonumber(guid:sub(7,12),16);if id and id>0 then return id end
 end
 return 0
end
function CS:NPCDialogueArea()
 local zone=(GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
 local sub=(GetSubZoneText and GetSubZoneText()) or ""
 zone,sub=tostring(zone),tostring(sub)
 if zone=="" then return "","Unknown area" end
 return zone.." / "..sub,sub~="" and (zone.." / "..sub) or zone
end
function CS:PruneNPCDialogueRules()
 local cfg=self:GetEvolution("npcdialogue");local area=self:NPCDialogueArea();local t=clock()
 for _,list in ipairs({cfg.rules,self.npcDialogueSession or {}}) do
  for i=#list,1,-1 do
   local r=list[i]
   if not validRule(r) or (r.expires>0 and r.expires<=t) or (r.untilLeave and r.area~=area) then
    table.remove(list,i);if self.npcDialogueHits and r and r.id then self.npcDialogueHits[r.id]=nil end
   end
  end
 end
 if self.npcDialogueAreaKey~=area then self.npcDialogueRepeats=nil;self.npcDialogueAreaKey=area end
 self.npcDialogueNextPrune=t+30
end
function CS:GetNPCDialogueRules()
 self:PruneNPCDialogueRules()
 local list={};for _,source in ipairs({self:GetEvolution("npcdialogue").rules,self.npcDialogueSession or {}}) do for _,r in ipairs(source) do list[#list+1]=r end end
 return list
end
function CS:ConfigureNPCDialogue()
 local cfg=self:GetEvolution("npcdialogue")
 if self.npcDialogueProfile~=cfg then
  self.npcDialogueProfile=cfg;self.npcDialogueSession=nil;self.npcDialogueRepeats=nil;self.npcDialogueHits=nil;self.npcDialogueHidden=0;self.npcDialogueForm=nil
 end
 if not cfg.enabled then
  self.npcDialogueRepeats=nil
  if self.npcDialogueEvents then for _,e in ipairs({"ZONE_CHANGED","ZONE_CHANGED_INDOORS","ZONE_CHANGED_NEW_AREA","PLAYER_ENTERING_WORLD"}) do self.npcDialogueEvents:UnregisterEvent(e) end end
  return
 end
 self:PruneNPCDialogueRules()
 if not self.npcDialogueEvents then
  local f=CreateFrame("Frame");self.npcDialogueEvents=f
  f:SetScript("OnEvent",function() CS:PruneNPCDialogueRules() end)
 end
 for _,e in ipairs({"ZONE_CHANGED","ZONE_CHANGED_INDOORS","ZONE_CHANGED_NEW_AREA","PLAYER_ENTERING_WORLD"}) do self.npcDialogueEvents:RegisterEvent(e) end
end
function CS:NPCDialogueRuleLabel(r)
 local who=r.mode=="type" and (r.event=="" and "Ordinary NPC dialogue" or events[r.event]) or (r.name~="" and r.name or ("NPC #"..r.npcID))
 local action=({speaker="Mute ",line="Mute sentence: ",repeats="Suppress repeats: ",type="Snooze "})[r.mode] or ""
 return (r.enabled and "" or "[Paused] ")..action..who
end
function CS:NPCDialogueRuleDetail(r)
 local duration=r.expires>0 and (math.max(0,math.ceil((r.expires-clock())/60)).." min remaining") or (r.untilLeave and "Until leaving this area" or (r.session and "Until reload/logout" or "No expiry"))
 return duration.."; "..(r.scope=="area" and r.areaName or "all areas").."; "..(r.event~="" and events[r.event] or "ordinary Say/Yell/Emote")..(r.npcID>0 and ("; NPC #"..r.npcID) or "")
end
function CS:AddNPCDialogueRule(spec)
 if type(spec)~="table" then return nil,"Choose an NPC or message type." end
 self:ConfigureNPCDialogue()
 local cfg=self:GetEvolution("npcdialogue");local count=#self:GetNPCDialogueRules()
 if count>=LIMIT then return nil,"The 100-rule limit is full. Resume or remove an existing rule." end
 local record=spec.record
 if record and not events[record.event] then return nil,"This is not an NPC dialogue event." end
 local area,areaName=self:NPCDialogueArea()
 local duration=spec.duration or "minutes"
 if duration~="minutes" and duration~="leave" and duration~="session" and duration~="permanent" then return nil,"Choose a valid duration." end
 local minutes=tonumber(spec.minutes or cfg.defaultMinutes)
 if duration=="minutes" and not finite(minutes,1,10080) then return nil,"Choose between 1 and 10080 minutes." end
 local requestedID=spec.npcID;if requestedID=="" then requestedID=0 end
 local r={id="npc-"..cfg.nextID,enabled=true,mode=spec.mode or "speaker",name=F.Trim(spec.name or (record and record.author) or ""),npcID=tonumber(requestedID or (record and self:NPCDialogueID(record.guid)) or 0),
  text=plain(spec.text or (record and record.rawText) or ""),event=spec.event or "",scope=spec.scope or cfg.defaultScope,area=area,areaName=areaName,expires=duration=="minutes" and clock()+minutes*60 or 0,untilLeave=duration=="leave",repeatMinutes=tonumber(spec.repeatMinutes or cfg.repeatMinutes),session=duration=="session"}
 if r.untilLeave then r.scope="area" end
 if not validRule(r) then return nil,"Choose a valid NPC name/ID, message, category and area." end
 if r.event~="" and boss(r.event) and not cfg.includeBoss then return nil,"Boss messages are excluded. Enable Include boss messages explicitly first." end
 cfg.nextID=cfg.nextID==2147483646 and 1 or cfg.nextID+1
 for _,old in ipairs(self:GetNPCDialogueRules()) do if old.id==r.id then return nil,"Rule identifier is already in use." end end
 if r.session then self.npcDialogueSession=self.npcDialogueSession or {};self.npcDialogueSession[#self.npcDialogueSession+1]=r else cfg.rules[#cfg.rules+1]=r end
 cfg.enabled=true;self.npcDialogueRepeats=nil;self:ConfigureNPCDialogue()
 self:ForgeStatus(self:NPCDialogueRuleLabel(r).." / "..self:NPCDialogueRuleDetail(r),true)
 return r
end
function CS:ResumeNPCDialogue(id)
 local cfg=self:GetEvolution("npcdialogue")
 if id=="all" then cfg.rules={};cfg.repeatAll=false;cfg.enabled=false;self.npcDialogueSession=nil;self.npcDialogueHits=nil;self.npcDialogueRepeats=nil;self:ConfigureNPCDialogue();return true end
 for _,list in ipairs({cfg.rules,self.npcDialogueSession or {}}) do
  for i,r in ipairs(list) do if r.id==id then table.remove(list,i);self.npcDialogueRepeats=nil;if self.npcDialogueHits then self.npcDialogueHits[id]=nil end;return true end end
 end
 return nil,"This rule has expired or has already been removed."
end
function CS:NPCDialogueRepeat(key,minutes)
 local state=self.npcDialogueRepeats
 if not state then state={map={},order={},head=0};self.npcDialogueRepeats=state end
 local t=clock();local due=state.map[key]
 if due and due>t then return true end
 state.head=state.head%CACHE+1
 local old=state.order[state.head];if old then state.map[old]=nil end
 -- A refreshed key must occupy only one slot in the bounded ring.
 if due then for i,v in pairs(state.order) do if v==key then state.order[i]=nil end end end
 state.order[state.head]=key;state.map[key]=t+minutes*60
 return false
end
function CS:EvaluateNPCDialogue(record)
 if type(record)~="table" or not events[record.event] then return false end
 local cfg=self:GetEvolution("npcdialogue")
 if not cfg.enabled or (boss(record.event) and not cfg.includeBoss) then return false end
 local area=self:NPCDialogueArea();local t=clock()
 if self.npcDialogueAreaKey~=area or t>=(self.npcDialogueNextPrune or 0) then self:PruneNPCDialogueRules() end
 local text=plain(record.rawText);local author=nameKey(record.author);local id=self:NPCDialogueID(record.guid)
 local identity=id>0 and ("#"..id..":"..record.guid) or author
 -- Bound each cache key as well as the key count. Oversized direct-addon
 -- messages can still be speaker-muted, but are never retained as repeat keys.
 local base=#text<=4000 and #author<=200 and #area<=512 and (record.event.."\031"..identity.."\031"..area.."\031"..text) or nil
 local hidden,by=false,nil
 for _,list in ipairs({cfg.rules,self.npcDialogueSession or {}}) do
  for _,r in ipairs(list) do
   if r.enabled and (r.expires==0 or r.expires>t) and (r.scope=="all" or r.area==area) and (r.event==record.event or (r.event=="" and ordinary[record.event])) then
    local same=r.mode=="type" or (r.npcID>0 and id>0 and r.npcID==id) or ((r.npcID==0 or id==0) and r.name~="" and author==nameKey(r.name))
    if same and (r.mode~="line" or text==r.text) then
     if r.mode~="repeats" or (base and self:NPCDialogueRepeat(r.id.."\031"..base,r.repeatMinutes)) then hidden,by=true,r.id;break end
    end
   end
  end
  if hidden then break end
 end
 if not hidden and cfg.repeatAll and ordinary[record.event] and base then hidden=self:NPCDialogueRepeat("all\031"..base,cfg.repeatMinutes);by="all" end
 if hidden then
  self.npcDialogueHidden=math.min(999999999,(self.npcDialogueHidden or 0)+1)
  self.npcDialogueHits=self.npcDialogueHits or {};self.npcDialogueHits[by]=math.min(999999999,(self.npcDialogueHits[by] or 0)+1)
 end
 return not not hidden
end

function CS:FindNPCDialogueRecord(id)
 id=tonumber(id);if not id then return end
 for _,r in ipairs(self.recentColorRecords or {}) do if r.messageId==id and events[r.event] then return r end end
 for _,list in pairs(self.messages or {}) do for _,r in ipairs(list) do if r.messageId==id and events[r.event] then return r end end end
end
function CS:GetRecentNPCDialogue()
 local list,seen={},{}
 for i=#(self.recentColorRecords or {}),1,-1 do
  local r=self.recentColorRecords[i]
  if events[r.event] and not seen[r.messageId] then list[#list+1]=r;seen[r.messageId]=true;if #list>=32 then break end end
 end
 if #list<32 then
  local messages=self.messages[self.frameDB.activeTab] or {}
  for i=#messages,1,-1 do local r=messages[i];if events[r.event] and not seen[r.messageId] then list[#list+1]=r;seen[r.messageId]=true;if #list>=32 then break end end end
 end
 return list
end
function CS:GetNPCDialogueTarget()
 if not UnitExists or not UnitExists("target") or not UnitIsPlayer or UnitIsPlayer("target") then return nil,"Target an NPC first." end
 local name=UnitName("target");if not name or name=="" then return nil,"Target an NPC first." end
 return {event="CHAT_MSG_MONSTER_SAY",author=name,guid=UnitGUID and UnitGUID("target")}
end
function CS:ShowNPCDialogueDurations(record,mode,event,anchor,scope)
 local cfg=self:GetEvolution("npcdialogue")
 local choices={{label="5 minutes",value=5},{label="15 minutes",value=15},{label="30 minutes",value=30},{label="60 minutes",value=60},{label="Custom duration...",value="custom"},{label="Until I leave this area",value="leave"},{label="Until reload/logout",value="session"},{label="Until I resume it",value="permanent"},{label="Cancel",value="cancel"}}
 local function add(value,minutes)
  local r,why=CS:AddNPCDialogueRule({record=record,mode=mode,event=event or "",scope=scope,minutes=minutes or value,duration=type(value)=="number" and "minutes" or value})
  if not r then CS:ForgeStatus(why,false) end
 end
 self:ForgeDropdown(anchor,choices,nil,function(value)
  if value=="cancel" then return end
  if value=="custom" then
   CS:ShowForgeText("NPC mute duration",""..cfg.defaultMinutes,false,function(text)
    local n=tonumber(F.Trim(text));if not finite(n,1,10080) then return nil,"Enter 1 to 10080 minutes." end
    add(n,n);return true
   end)
  else add(value) end
 end)
end
function CS:ShowNPCDialogueMenu(record,anchor)
 if not record or not events[record.event] then return end
 self:HideChatHyperlinkTooltip("npc-menu")
 self:ForgeDropdown(anchor,{
  {label="Mute "..tostring(record.author or "this NPC").."...",value="speaker"},
  {label="Mute this sentence...",value="line"},
  {label="Suppress repeats from this NPC...",value="repeats"},
  {label="Snooze "..events[record.event].."...",value="type"},
  {label="Manage NPC dialogue",value="manage"},{label="Resume all NPC dialogue",value="resume"},{label="Cancel",value="cancel"},
 },nil,function(mode)
  if mode=="manage" then CS:ShowControlCenter();CS:SetControlPage("npcdialogue");return end
  if mode=="resume" then CS:ResumeNPCDialogue("all");CS:ForgeStatus("All NPC dialogue resumed.",true);return end
  if mode=="cancel" then return end
  CS:ForgeDropdown(anchor,{{label="Only in this area",value="area"},{label="In every area",value="all"},{label="Cancel",value="cancel"}},nil,function(scope)
   if scope~="cancel" then CS:ShowNPCDialogueDurations(record,mode,mode=="type" and record.event or "",anchor,scope) end
  end)
 end)
end
function CS:HandleNPCDialogueLink(link,owner)
 local r=self:FindNPCDialogueRecord((tostring(link):match("^csnpc:(%d+)$")))
 if r then return self:ShowNPCDialogueMenu(r,owner) end
 self:ForgeStatus("This NPC message is no longer in the chat buffer. Use NPC dialogue settings or target the NPC.",false)
end
local render=CS.GetRenderableLine
function CS:GetRenderableLine(record,...)
 local line=render(self,record,...)
 if type(record)~="table" or not events[record.event] or type(record.author)~="string" or record.author=="" or not record.messageId or record.author:find("[|%c]") then return line end
 local done=false
 return F.MapPlain(line,function(run)
  if done then return run end
  local a,b=run:find(record.author,1,true);if not a then return run end
  done=true;return run:sub(1,a-1).."|Hcsnpc:"..record.messageId.."|h"..run:sub(a,b).."|h"..run:sub(b+1)
 end)
end

local function row(label,kind,target,key,section,desc,values,lo,hi)
 return {label=label,kind=kind,target=target,key=key,section=section,desc=desc or "",values=values,min=lo,max=hi,noApply=true,get=function() return target[key] end,set=function(_,value) target[key]=value end}
end
local function action(label,section,desc,fn) return {label=label,kind="action",section=section,desc=desc,run=fn} end
local function info(label,section,desc) return {label=label,kind="info",section=section,desc=desc} end
CS:RegisterEvolutionRows(function(self,page)
 if page~="npcdialogue" then return {} end
 local cfg=self:GetEvolution("npcdialogue");local rules=self:GetNPCDialogueRules()
 local form=self.npcDialogueForm
 if not form then form={name="",npcID=0,text="",mode="speaker",event="",scope=cfg.defaultScope,duration="minutes",minutes=cfg.defaultMinutes};self.npcDialogueForm=form end
 local out={info("How to quiet an NPC","Quick start","Right-click an NPC name in CS chat, choose what to mute, choose an area and duration. Nothing is filtered until enabled or a rule is created. Player chat and Blizzard/Prat/DBM event consumers are unchanged. Speech bubbles and NPC voices are separate.")}
 local d=row("Enable NPC dialogue controls","toggle",cfg,"enabled","Policy","Turning this off pauses all NPC rules and frees the repeat cache. Rules are retained.");d.changed=function() self:ConfigureNPCDialogue() end;out[#out+1]=d
 out[#out+1]=row("Include boss messages","toggle",cfg,"includeBoss","Policy","Off by default. Ordinary Say/Yell/Emote rules never include boss events; choose a boss category explicitly to mute one.")
 d=row("Suppress repeated ordinary NPC dialogue","toggle",cfg,"repeatAll","Repeat suppression","Show each NPC sentence once per period. Say, Yell and Emote only; each speaker, area and event is tracked separately.");d.changed=function() cfg.enabled=cfg.enabled or cfg.repeatAll;self.npcDialogueRepeats=nil;self:ConfigureNPCDialogue() end;out[#out+1]=d
 d=row("Show repeats again after (minutes)","number",cfg,"repeatMinutes","Repeat suppression","Fixed period after the first shown line; hidden repeats do not extend it. At most 256 recent keys are retained.",nil,1,1440);d.changed=function() self.npcDialogueRepeats=nil end;out[#out+1]=d
 out[#out+1]=row("Default mute duration (minutes)","number",cfg,"defaultMinutes","Quick defaults","Used by new rules and custom-duration prompts.",nil,1,10080)
 out[#out+1]=row("Default area scope","select",cfg,"defaultScope","Quick defaults","Quick-menu actions also let you choose scope directly.",{{label="Only this area",value="area"},{label="Everywhere",value="all"}})
 out[#out+1]=info("Hidden this session","Active rules",tostring(self.npcDialogueHidden or 0).." NPC lines hidden. Counts are bounded; hidden text is not added to CS chat, transcripts or the archive.")
 local values={};for _,r in ipairs(rules) do values[#values+1]={label=self:NPCDialogueRuleLabel(r).." / "..self:NPCDialogueRuleDetail(r),value=r.id} end
 local selected
 for _,r in ipairs(rules) do if r.id==form.selected then selected=r end end
 if not selected and rules[1] then selected=rules[1];form.selected=selected.id end
 out[#out+1]=row("Active or paused rule","select",form,"selected","Active rules","Remaining time updates when you refresh or reopen the page.",values)
 if selected then
  out[#out+1]=info(self:NPCDialogueRuleLabel(selected),"Selected rule",self:NPCDialogueRuleDetail(selected)..(selected.mode=="line" and (" / "..selected.text) or ""))
  out[#out+1]=row("Rule enabled","toggle",selected,"enabled","Selected rule","Pause this rule while keeping its original expiry time.")
  out[#out+1]=action("Resume / remove selected rule","Selected rule","Restore future messages matched by this rule. Already hidden text is not recovered.",function() self:ResumeNPCDialogue(selected.id);self:RefreshControlCenter() end)
 end
 out[#out+1]=action("Refresh rules and remaining time","Active rules","Remove expired rules and update remaining minutes.",function() self:RefreshControlCenter() end)
 out[#out+1]=action("Resume all NPC dialogue","Active rules","Clear all NPC rules and turn off general NPC repeat suppression.",function() self:ResumeNPCDialogue("all");self:RefreshControlCenter() end)
 out[#out+1]=action("Use my target NPC","Create a rule","Fill the speaker and NPC ID from your target. No message is sent.",function()
  local r,why=self:GetNPCDialogueTarget();if not r then self:ForgeStatus(why,false);return end
  form.name=r.author;form.npcID=self:NPCDialogueID(r.guid);self:RefreshControlCenter()
 end)
 out[#out+1]=action("Choose a recent NPC message","Create a rule","Use one of the last 32 retained NPC lines; also works for a sentence rule.",function()
  local choices={};local recent={}
  for _,r in ipairs(self:GetRecentNPCDialogue()) do recent[r.messageId]=r;choices[#choices+1]={label=tostring(r.author)..": "..plain(r.rawText):sub(1,110),value=r.messageId} end
  if #choices==0 then self:ForgeStatus("No recent NPC messages. Target one or enter its name.",false);return end
  self:ForgeDropdown(self.controlFrame or self.mainWindow,choices,nil,function(id) local r=recent[id];if r then form.name=r.author or "";form.npcID=self:NPCDialogueID(r.guid);form.text=plain(r.rawText);self:RefreshControlCenter() end end)
 end)
 out[#out+1]=row("Action","select",form,"mode","Create a rule","Sentence rules match the full plain sentence exactly.",{{label="Mute this NPC",value="speaker"},{label="Mute this sentence",value="line"},{label="Suppress this NPC's repeated lines",value="repeats"},{label="Snooze a message category",value="type"}})
 out[#out+1]=row("NPC name","text",form,"name","Create a rule","Exact speaker name. Used when an NPC ID is unavailable; never matches a player event.")
 out[#out+1]=row("NPC ID (optional)","text",form,"npcID","Create a rule","Optional creature entry ID, not an individual spawn. Leave blank or 0 to use the name. The target/recent-message buttons fill it when available.")
 out[#out+1]=row("Sentence","text",form,"text","Create a rule","Required only for Mute this sentence. No Lua pattern or script is executed.")
 local categories={{label="Ordinary NPC Say / Yell / Emote",value=""}};for _,event in ipairs(eventOrder) do categories[#categories+1]={label=events[event],value=event} end
 out[#out+1]=row("NPC message category","select",form,"event","Create a rule","Whispers, party speech and boss messages require an explicit category. Boss categories also require Include boss messages.",categories)
 out[#out+1]=row("Area","select",form,"scope","Create a rule","This area means the current zone and subzone. A saved area rule applies again if you return before its expiry.",{{label="Only this area",value="area"},{label="Everywhere",value="all"}})
 out[#out+1]=row("Duration","select",form,"duration","Create a rule","Timed rules survive /reload using a saved expiry. Until leaving ends on an area change. Session rules end on reload/logout.",{{label="Minutes",value="minutes"},{label="Until I leave this area",value="leave"},{label="Until reload/logout",value="session"},{label="Until I resume it",value="permanent"}})
 out[#out+1]=row("Minutes","number",form,"minutes","Create a rule","Used when Duration is Minutes.",nil,1,10080)
 out[#out+1]=action("Create NPC rule","Create a rule","Enable NPC dialogue filtering and add this rule. Existing messages are unchanged.",function() local r,why=self:AddNPCDialogueRule(form);if r then form.selected=r.id;self:RefreshControlCenter() else self:ForgeStatus(why,false) end end)
 out[#out+1]=info("Macro and command fallback","Commands","/cs npc on|off; /cs npc list; /cs npc resume all|<rule ID>; /cs npc mute <minutes> <name>; /cs npc muteid <ID> <minutes>; /cs npc target <minutes>; /cs npc snooze say|yell|emote|whisper|party <minutes>; /cs npc repeats on|off [minutes].")
 return out
end)
CS:RegisterEvolutionInitializer(function(self) self:ConfigureNPCDialogue() end)
CS:RegisterEvolutionApply(function(self) self:ConfigureNPCDialogue() end)
CS:RegisterEvolutionCommand("npc",function(self,args)
 local op,rest=tostring(args or ""):match("^(%S*)%s*(.-)%s*$");op=op:lower();local cfg=self:GetEvolution("npcdialogue")
 if op=="" then self:ShowControlCenter();self:SetControlPage("npcdialogue");return true end
 if op=="on" or op=="off" then cfg.enabled=op=="on";self:ConfigureNPCDialogue();self:ForgeStatus("NPC dialogue controls "..op..".",true);return true end
 if op=="resume" then local ok,why=self:ResumeNPCDialogue(rest);self:ForgeStatus(ok and "NPC dialogue resumed." or why,not not ok);return ok end
 if op=="list" then local rules=self:GetNPCDialogueRules();self:Print("NPC dialogue: "..(cfg.enabled and "enabled" or "paused").."; "..#rules.." rules; "..(self.npcDialogueHidden or 0).." hidden this session.");for _,r in ipairs(rules) do self:Print(r.id.." / "..self:NPCDialogueRuleLabel(r).." / "..self:NPCDialogueRuleDetail(r)) end;return true end
 if op=="repeats" then
  local state,minutes=rest:match("^(%S+)%s*(%S*)$");local n=minutes=="" and cfg.repeatMinutes or tonumber(minutes)
  if (state=="on" or state=="off") and finite(n,1,1440) then cfg.repeatAll=state=="on";cfg.repeatMinutes=n;cfg.enabled=cfg.enabled or cfg.repeatAll;self.npcDialogueRepeats=nil;self:ConfigureNPCDialogue();self:ForgeStatus("General NPC repeat suppression "..state..".",true);return true end
 end
 local spec
 if op=="mute" then local minutes,name=rest:match("^(%S+)%s+(.+)$");spec={minutes=tonumber(minutes),name=name}
 elseif op=="muteid" then local id,minutes=rest:match("^(%S+)%s+(%S+)$");spec={npcID=tonumber(id),minutes=tonumber(minutes)}
 elseif op=="target" then local r,why=self:GetNPCDialogueTarget();if not r then self:ForgeStatus(why,false);return end;spec={record=r,minutes=tonumber(rest)}
 elseif op=="snooze" then local kind,minutes=rest:match("^(%S+)%s+(%S+)$");local event=kind and "CHAT_MSG_MONSTER_"..kind:upper();if events[event] then spec={mode="type",event=event,minutes=tonumber(minutes)} end end
 if spec and spec.minutes then local r,why=self:AddNPCDialogueRule(spec);if not r then self:ForgeStatus(why,false) end;return r~=nil end
 self:ForgeStatus("Use /cs npc to open NPC dialogue settings. See its Commands section for macro syntax.",false);return false
end,"/cs npc: open NPC dialogue settings\n/cs npc resume all: stop all NPC mutes and repeat suppression\n/cs npc list: active NPC rules")
end)
