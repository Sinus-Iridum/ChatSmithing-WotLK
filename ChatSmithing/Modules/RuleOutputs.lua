-- Rule extensions attach to the existing hit path: no second intake or action evaluation.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionLoader("RuleOutputs",function()
local function library() if LibStub then local ok,v=pcall(LibStub,"LibSink-2.0",true);if ok then return v end end end
CS:RegisterEvolution("outputs",{inlineSpam=false,popupFont="Fonts\\FRIZQT__.TTF",popupSize=16,popupX=0,popupY=-140,popupPoint="TOP",popupLifetime=7,popupAnimation="none",notificationDestination="popup",tabNotifications={},leaderIncoming={},leaderOutgoing={}},function(c)
 if not CS:EvolutionNumber(c.popupSize,4,100) or not CS:EvolutionNumber(c.popupX,-4000,4000) or not CS:EvolutionNumber(c.popupY,-4000,4000) or not CS:EvolutionNumber(c.popupLifetime,1,120) or not CS:EvolutionChoice(c.popupAnimation,{"none","fade","slide"}) or not CS:EvolutionChoice(c.popupPoint,{"TOP","CENTER","BOTTOM"}) or type(c.popupFont)~="string" or #c.popupFont>512 then return nil,"Invalid notification presentation" end
 if type(c.notificationDestination)~="string" or #c.notificationDestination>100 then return nil,"Invalid notification destination" end
 for id,enabled in pairs(c.tabNotifications) do if type(id)~="string" or #id>80 or type(enabled)~="boolean" then return nil,"Invalid tab notification policy" end end
 for _,m in ipairs({c.leaderIncoming,c.leaderOutgoing}) do for k,v in pairs(m) do if not CS:EvolutionChoice(k,{"PARTY_LEADER","RAID_LEADER","BATTLEGROUND_LEADER"}) or type(v)~="string" or #v>512 then return nil,"Invalid leader sound" end end end;return true
end)
function CS:EnsureEvolutionRule(rule)
 rule.output=type(rule.output)=="table" and rule.output or {};local o=rule.output
 if o.sound==nil then o.sound="" end;if o.matchColor==nil then o.matchColor="ffd166" end;if o.highlight==nil then o.highlight=false end;if o.header==nil then o.header=false end;if o.destination==nil then o.destination="popup" end;if o.target==nil then o.target="" end;if o.send==nil then o.send=false end
 return o
end
CS:RegisterEvolutionValidator(function(p)
 for _,r in ipairs(p.filters or {}) do if r.output then local o=r.output;if type(o)~="table" or type(o.sound)~="string" or #o.sound>512 or type(o.matchColor)~="string" or not o.matchColor:match("^%x%x%x%x%x%x$") or type(o.destination)~="string" or #o.destination>100 or type(o.target)~="string" or #o.target>80 or o.target:find("[|%c]") then return nil,"Invalid rule output" end;for _,field in ipairs({"highlight","header","send"}) do if type(o[field])~="boolean" then return nil,"Invalid rule output switch" end end end end;return true
end)
function CS:EvolutionSinkChoices()
 local out={{label="ChatSmithing popup",value="popup"},{label="Blizzard chat",value="chat"},{label="UI errors frame",value="errors"},{label="Raid warning frame",value="raid"}};local l=library()
 if l and type(l.handlers)=="table" then for _,name in ipairs(F.Keys(l.handlers)) do out[#out+1]={label="LibSink: "..name,value="lib:"..name} end end;return out
end
function CS:EmitEvolutionOutput(rule,record)
 local o=self:EnsureEvolutionRule(rule);local text=o.header and tostring(record.text or "") or tostring(record.rawText or record.text or "");local dest=o.destination
 local kind=dest:match("^send:(.+)$");if kind then
  if not o.send then return nil,"Enable deliberate rule sending for this rule" end
  if not CS:EvolutionChoice(kind,{"SAY","YELL","GUILD","OFFICER","PARTY","RAID","WHISPER","CHANNEL"}) then return nil,"Unsupported output channel" end
  if record.direction=="outbound" or F.Lower(record.author or "")==F.Lower(UnitName and UnitName("player") or "") then return nil,"Own/outbound messages cannot be relayed by a rule" end
  local target=o.target;if kind=="WHISPER" and (target=="" or target:find("%s")) then return nil,"Choose a whisper target" end;if kind=="CHANNEL" then target=tonumber(target) or GetChannelName and GetChannelName(target);if not target or target<1 then return nil,"Choose a joined channel" end end
  self.evolutionOutputTimes=self.evolutionOutputTimes or {};local id=rule.id or rule;local now=GetTime();if now-(self.evolutionOutputTimes[id] or -1000)<1 then return nil,"Rule relay is limited to one message per second" end
  local parts,err=self:SplitOutboundText(F.Plain(text),255);if not parts then return nil,err end;self.evolutionOutputTimes[id]=now;return self:QueueOutbound(parts,kind,target)
 end
 if dest=="popup" then return self:ShowForgeNotification(text,"filter-output") end
 if dest=="chat" and DEFAULT_CHAT_FRAME then
  -- Capture is deferred until the next frame, after evolutionEmitting clears.
  -- Exclude this deliberate local echo at intake so it cannot trigger itself.
  local previous=self._printingToDefault;self._printingToDefault=true
  local ok,err=pcall(DEFAULT_CHAT_FRAME.AddMessage,DEFAULT_CHAT_FRAME,text)
  self._printingToDefault=previous;if not ok then error(err) end;return true
 end
 if dest=="errors" and UIErrorsFrame then UIErrorsFrame:AddMessage(F.Plain(text),1,.82,0);return true end
 if dest=="raid" and RaidNotice_AddMessage and RaidWarningFrame then RaidNotice_AddMessage(RaidWarningFrame,text,ChatTypeInfo and ChatTypeInfo.RAID_WARNING or {r=1,g=.82,b=0});return true end
 local name=dest:match("^lib:(.+)$");local l=library();if name and l and l.Pour and l.SetSinkStorage and l.handlers and l.handlers[name] then
  self.evolutionSinkTargets=self.evolutionSinkTargets or {};local t=self.evolutionSinkTargets[rule.id or rule] or {};self.evolutionSinkTargets[rule.id or rule]=t;l.SetSinkStorage(t,{sink20OutputSink=name});l:Pour(t,text,1,1,1);return true
 end
 self:ShowForgeNotification(text,"filter-output");return nil,"Selected output is unavailable; used ChatSmithing popup"
end
local hit=CS.RememberFilterHit
function CS:RememberFilterHit(rule,record,plain)
 hit(self,rule,record,plain);if type(record)~="table" then return end
 local o=self:EnsureEvolutionRule(rule);record.evolutionRuleHits=record.evolutionRuleHits or {};record.evolutionRuleHits[#record.evolutionRuleHits+1]=rule.id or rule
 if self.evolutionRuleContext then self.evolutionRuleContext[#self.evolutionRuleContext+1]={rule=rule,record=record}
 elseif record.direction=="outbound" then if rule.actions and rule.actions.sound and o.sound~="" then self:PlayConfigSound(o.sound) end;if rule.actions and rule.actions.popup then self:EmitEvolutionOutput(rule,record) end end
end
local sound=CS.PlayWatchFilterSound
function CS:PlayWatchFilterSound()
 local ctx=self.evolutionRuleContext;if not ctx then return sound(self) end
 local played,legacy={},false;for _,entry in ipairs(ctx) do local r=entry.rule;local actions=r.actions or {};if actions.sound==true or r.sound==true or actions.sound~=false and r.sound~=false and self.frameDB.watchFiltersSound then local value=self:EnsureEvolutionRule(r).sound;if value=="" then legacy=true elseif not played[value] then self:PlayConfigSound(value);played[value]=true end end end
 if legacy then return sound(self) end
end
local inbound=CS.ApplyInboundFiltersToRecord
function CS:ApplyInboundFiltersToRecord(record)
 local previous=self.evolutionRuleContext;local ctx={};self.evolutionRuleContext=ctx
 local ok,result=pcall(inbound,self,record);self.evolutionRuleContext=previous;if not ok then error(result) end
 for _,entry in ipairs(ctx) do if entry.rule.actions and entry.rule.actions.popup then self:EmitEvolutionOutput(entry.rule,record) end end
 return result
end
local popup=CS.ShowForgeNotification
function CS:ShowForgeNotification(text,source)
 if source=="filter" and self.evolutionRuleContext then return end
 local destination=self.evolutionNotificationDestination or self.forge and self:GetEvolution("outputs").notificationDestination or "popup"
 if self.forge and source~="filter-output" and destination~="popup" then local rule={id="notifications",output={destination=destination}};self:EnsureEvolutionRule(rule);return self:EmitEvolutionOutput(rule,{rawText=text,text=text}) end
 popup(self,text,source);if not self.forgePopup then return end
 local c=self:GetEvolution("outputs");local f=self.forgePopup;f.remaining=c.popupLifetime;f.duration=c.popupLifetime;f:SetAlpha(1);f:ClearAllPoints();f:SetPoint(c.popupPoint,UIParent,c.popupPoint,c.popupX,c.popupY);f.text:SetFont(c.popupFont,c.popupSize,"")
 f:SetScript("OnUpdate",function(owner,elapsed)
  owner.remaining=(owner.remaining or 0)-elapsed;if owner.remaining<=0 then owner:Hide();return end
  local cfg=CS:GetEvolution("outputs");if cfg.popupAnimation=="fade" then owner:SetAlpha(math.min(1,owner.remaining, (owner.duration-owner.remaining)*4)) elseif cfg.popupAnimation=="slide" then local offset=math.max(0,1-(owner.duration-owner.remaining)*4)*24;owner:ClearAllPoints();owner:SetPoint(cfg.popupPoint,UIParent,cfg.popupPoint,cfg.popupX,cfg.popupY+offset) end
 end)
end
function CS:EvolutionHighlightRule(text,rule)
 local o=self:EnsureEvolutionRule(rule);local needle=tostring(rule.match or rule.text or "");if not o.highlight or needle=="" then return text end
 local tint="|cff"..o.matchColor;local current=""
 return F.MapPlain(text,function(run)
  local hay=rule.caseSensitive and run or F.Lower(run);local find=rule.caseSensitive and needle or F.Lower(needle);local out,pos={},1
  while pos<=#run do local ok,a,b;if rule.matchMode=="pattern" then ok,a,b=pcall(string.find,hay,find,pos) else ok=true;a,b=hay:find(find,pos,true) end;if not ok or not a then out[#out+1]=run:sub(pos);break end;if b<a then out[#out+1]=run:sub(pos);break end
   local accept=rule.matchMode~="word" or (a==1 or not hay:sub(a-1,a-1):match("[%w\128-\255_]")) and (b==#hay or not hay:sub(b+1,b+1):match("[%w\128-\255_]"))
   out[#out+1]=run:sub(pos,a-1);out[#out+1]=accept and (tint..run:sub(a,b).."|r"..current) or run:sub(a,b);pos=b+1
  end;return table.concat(out)
 end,function(markup) if markup:match("^|c%x%x%x%x%x%x%x%x$") then current=markup elseif markup=="|r" then current="" end end)
end
local render=CS.GetRenderableLine
function CS:GetRenderableLine(record,...)
 local text=render(self,record,...);if not self.forge or type(record)~="table" then return text end
 for _,id in ipairs(record.evolutionRuleHits or {}) do local rule=type(id)=="table" and id or nil;if not rule then for _,r in ipairs(self:GetWatchFilters()) do if r.id==id then rule=r;break end end end
  if rule and rule.enabled~=false and rule.output and rule.output.highlight then
   -- Player/channel links and the header stay outside the highlighted body.
   local header,body=text:match("^(.-|Hc?s?player:[^|]*|h.-|h[^:]*:%s*)(.*)$");if not header then header,body=text:match("^(.-|H[cs]*player:[^|]*|h.-|h)(.*)$") end
   if header then text=header..self:EvolutionHighlightRule(body,rule) else local stamp=self.EvolutionTimestampPrefix and self:EvolutionTimestampPrefix(text,record);if stamp then text=stamp..self:EvolutionHighlightRule(text:sub(#stamp+1),rule) else text=self:EvolutionHighlightRule(text,rule) end end
  end
 end
 if self:GetEvolution("outputs").inlineSpam and not record.restored and record.event and (record.event=="CHAT_MSG_CHANNEL" or record.event=="CHAT_MSG_YELL") then
  local revision=self.evolutionSpamRevision or 0;if record.evolutionSpamRevision~=revision then record.evolutionSpamRevision=revision;record.evolutionSpamScore=self:SpamProbability(record.rawText or F.Plain(record.text)) end
  local id=tostring(record.messageId or "");self.evolutionSpamRecords=self.evolutionSpamRecords or {};self.evolutionSpamRecords[id]={text=tostring(record.rawText or F.Plain(record.text)),at=GetTime()};local keys=F.Keys(self.evolutionSpamRecords);if #keys>100 then local oldest=keys[1];for _,k in ipairs(keys) do if self.evolutionSpamRecords[k].at<self.evolutionSpamRecords[oldest].at then oldest=k end end;self.evolutionSpamRecords[oldest]=nil end
  text=text.." |cff999999["..(record.evolutionSpamScore and string.format("%.0f%%",record.evolutionSpamScore*100) or "untrained").."]|r |Hcsspam:"..id..":ham|h[Wanted]|h |Hcsspam:"..id..":spam|h[Junk]|h"
 end
 return text
end
local train=CS.TrainSpam
function CS:TrainSpam(...) local a,b=train(self,...);if a then self.evolutionSpamRevision=(self.evolutionSpamRevision or 0)+1 end;return a,b end
local hyperlink=CS.HandleChatHyperlink
function CS:HandleChatHyperlink(payload,text,button,owner)
 local id,kind=tostring(payload or ""):match("^csspam:(%d+):(%a+)$");if id then local record=self.evolutionSpamRecords and self.evolutionSpamRecords[id];if button=="LeftButton" and record and self:GetEvolution("outputs").inlineSpam and (kind=="ham" or kind=="spam") then local ok,why=self:TrainSpam(record.text,kind=="spam");self:ForgeStatus(ok and "Example learned locally." or why,ok);return ok end;return end
 return hyperlink(self,payload,text,button,owner)
end
local observe=CS.ObserveConfigSound
function CS:ObserveConfigSound(record)
 if self.forge and type(record)=="table" and not record.restored and not record._csChannelSoundSeen and self.forge.media.channelSounds then
  local kind=tostring(record.event or ""):match("^CHAT_MSG_(.+_LEADER)$");if kind then local own=UnitName and UnitName("player") or "";local outgoing=F.Lower(record.author or "")==F.Lower(own);local c=self:GetEvolution("outputs");local map=outgoing and c.leaderOutgoing or c.leaderIncoming;local value=map[kind]
   if value~=nil then record._csChannelSoundSeen=true;self.evolutionLeaderTimes=self.evolutionLeaderTimes or {};local k=(outgoing and "out" or "in")..kind;if GetTime()-(self.evolutionLeaderTimes[k] or -1000)>=self.forge.media.cooldown then self.evolutionLeaderTimes[k]=GetTime();self:PlayConfigSound(value) end;return end
  end
 end;return observe(self,record)
end
local notify=CS.ForgeNotifyRecord
function CS:ForgeNotifyRecord(record)
 if self.forge and type(record)=="table" then local map=self:GetEvolution("outputs").tabNotifications;if next(map) then local accepts=false;for _,tab in ipairs(self.tabs or {}) do if map[tab.id]~=false and self:ForgeTabAccepts(tab.id,record,true) then accepts=true;break end end;if not accepts then return end end end;return notify(self,record)
end
CS:RegisterEvolutionRows(function(self,page)
 local rows={};local function field(label,kind,t,k,section,values,lo,hi) local d={label=label,kind=kind,target=t,key=k,section=section,desc="Explicit local output preference.",values=values,min=lo,max=hi,get=function() return t[k] end,set=function(_,v) t[k]=v end};rows[#rows+1]=d;return d end
 if page=="filters" then local rule=self.db.filters[self.forgeSelection.filters or 1];if rule then local o=self:EnsureEvolutionRule(rule);field("Rule sound","sound",o,"sound","Selected rule output").desc="Empty uses the shared rule sound. Playback follows the existing sound action.";field("Color matched text","toggle",o,"highlight","Selected rule output");field("Matched text color","color",o,"matchColor","Selected rule output");field("Include message header in output","toggle",o,"header","Selected rule output");field("Output destination","select",o,"destination","Selected rule output",self:EvolutionSinkChoices());rows[#rows+1]={kind="info",label="Declarative replacement",section="Selected rule output",desc="Literal text and bounded Lua pattern captures are supported. Executable replacement code is not run: original Lua has no safe preemptive timeout for arbitrary loops or protected/global calls."};for _,event in ipairs({"CHAT_MSG_AFK","CHAT_MSG_DND","CHAT_MSG_CHANNEL_NOTICE"}) do local name=event;rows[#rows+1]={kind="action",label="Restrict to "..event,section="Exact event shortcuts",desc="Sets this rule's exact event predicate; edit its existing match/action fields normally.",run=function() rule.eventsCSV=name end} end end
 elseif page=="spam" then field("Show inline probability and training links","toggle",self:GetEvolution("outputs"),"inlineSpam","Local training links").desc="Public Channel/Yell only. Wanted/Junk learns locally after a deliberate click."
 elseif page=="notifications" then local c=self:GetEvolution("outputs");field("Popup font","font",c,"popupFont","Popup presentation");field("Popup font size","number",c,"popupSize","Popup presentation",nil,4,100);field("Popup horizontal position","number",c,"popupX","Popup presentation",nil,-4000,4000);field("Popup vertical position","number",c,"popupY","Popup presentation",nil,-4000,4000);field("Popup lifetime seconds","number",c,"popupLifetime","Popup presentation",nil,1,120);local function values(t) local a={};for _,s in ipairs(t) do a[#a+1]={label=s,value=s} end;return a end;field("Popup anchor","select",c,"popupPoint","Popup presentation",values({"TOP","CENTER","BOTTOM"}));field("Popup animation","select",c,"popupAnimation","Popup presentation",values({"none","fade","slide"}));rows[#rows+1]={kind="action",label="Preview popup position and animation",section="Popup presentation",desc="Click the popup to dismiss; it also expires automatically.",run=function() self:ShowForgeNotification("ChatSmithing notification preview","preview") end}
 elseif page=="sounds" then
  for _,direction in ipairs({"incoming","outgoing"}) do local dir=direction;rows[#rows+1]={kind="action",label="Edit "..dir.." named-channel sounds",section="Named channels",desc="Use channel:lowercase channel name as the key; values are named sounds or existing sound file paths.",run=function() self:OpenConfigMap("Named channel sounds: "..dir,self.forge.media[dir],{limit=100}) end};local map=direction=="incoming" and self:GetEvolution("outputs").leaderIncoming or self:GetEvolution("outputs").leaderOutgoing;for _,kind in ipairs({"PARTY_LEADER","RAID_LEADER","BATTLEGROUND_LEADER"}) do local d=field(direction.." "..kind,"sound",map,kind,"Group leaders");d.get=function() return map[kind] or "" end;d.desc="Separate leader sound; empty is silent when explicitly chosen. An unset value inherits the normal group sound." end end
 elseif page=="tabs" then local id=self.forgeSelection.tabs or self.frameDB.activeTab;if self.db.tabs[id] then local map=self:GetEvolution("outputs").tabNotifications;rows[#rows+1]={label="Notifications for this tab",kind="toggle",section="Tab notification policy",get=function() return map[id]~=false end,set=function(_,enabled) map[id]=enabled end,desc="Keep global match/cooldown rules; suppress notifications if no accepting tab permits them."} end
 end
 if page=="notifications" then field("Notification output destination","select",self:GetEvolution("outputs"),"notificationDestination","Notification output",self:EvolutionSinkChoices()) end
 return rows
end)
local emit=CS.EmitEvolutionOutput
function CS:EmitEvolutionOutput(...)
 if self.evolutionEmitting then return nil,"Recursive notification output suppressed" end
 self.evolutionEmitting=true;local ok,a,b=pcall(emit,self,...);self.evolutionEmitting=nil;if not ok then error(a) end;return a,b
end
local evaluated=CS.ApplyInboundFiltersToRecord
function CS:ApplyInboundFiltersToRecord(record,...)
 if self.evolutionEmitting then return end
 return evaluated(self,record,...)
end
end)
