-- Narrow read-only contracts for supplied original-client add-ons. Never invoke
-- foreign event filters: Peace sends/stores, and WIM delegates/delays delivery.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionLoader("InteropPlus",function()
local defaults={ouro=true,trivia=true,stfu=true,broker=true,peace=false,wimDisplay="mirror"}
CS:RegisterEvolution("interop",defaults,function(cfg)
 for _,key in ipairs({"ouro","trivia","stfu","broker","peace"}) do if type(cfg[key])~="boolean" then return nil,"Invalid add-on interoperability switch" end end
 if cfg.wimDisplay~="mirror" and cfg.wimDisplay~="wim" then return nil,"Invalid WIM display owner" end
 return true
end)
local function loaded(name)
 if IsAddOnLoaded then local ok,value=pcall(IsAddOnLoaded,name);if ok and value then return true end end
 return type(_G[name])=="table"
end
local function ouro()
 if not LibStub then return end
 local ok,ace=pcall(function() return LibStub("AceAddon-3.0",true) end)
 if not ok or type(ace)~="table" or type(ace.GetAddon)~="function" then return end
 local good,addon=pcall(ace.GetAddon,ace,"Ouro Loot",true)
 if good and type(addon)=="table" then return addon end
end
function CS:HandleOuroRaidLink(payload)
 if type(payload)~="string" or not payload:match("^OuroRaid:") then return false end
 if not self:GetEvolution("interop").ouro then return false end
 local action=payload:match("^OuroRaid:([%a]+)$")
 if not action or not ({openloot=true,help=true,bcaston=true,waferthin=true})[action] then self:ForgeStatus("Invalid or unsupported Ouro Loot chat link.",false);return true end
 local addon=ouro()
 if not addon then self:ForgeStatus("Ouro Loot is not loaded or does not expose its public add-on entry point.",false);return true end
 if action=="openloot" or action=="help" then
  if type(addon.BuildMainDisplay)~="function" then self:ForgeStatus("This Ouro Loot version does not expose its display action.",false);return true end
  local ok=pcall(addon.BuildMainDisplay,addon,action=="help" and "help" or nil)
  if not ok then self:ForgeStatus("Ouro Loot could not open its display.",false) end
  return true
 end
 -- These actions alter private g_rebroadcast/g_wafer_thin state. Do not emulate
 -- it or replay a native handler chain. Hand the original action to its owner.
 local frame=DEFAULT_CHAT_FRAME
 if not frame or type(frame.AddMessage)~="function" then self:ForgeStatus("Native Ouro Loot handoff is unavailable.",false);return true end
 self:RestoreBlizzardChat()
 if FCF_SelectDockFrame then pcall(FCF_SelectDockFrame,frame) end
 if frame.Show then frame:Show() end
 frame:AddMessage("Ouro Loot: click in this native window to continue |HOuroRaid:"..action.."|h["..(action=="bcaston" and "Enable rebroadcast" or "Decline rebroadcast").."]|h",.55,.8,1)
 self:ForgeStatus("Native chat restored. Click the Ouro Loot action there; Ouro Loot owns its private rebroadcast state.",true)
 return true
end
local hyperlink=CS.HandleChatHyperlink
function CS:HandleChatHyperlink(payload,text,button,owner)
 if not (IsModifiedClick and IsModifiedClick("CHATLINK")) and self:HandleOuroRaidLink(payload) then return end
 return hyperlink(self,payload,text,button,owner)
end
local function peaceDecision(author,flags)
 local options=_G.Peace_Options
 if type(options)~="table" or not options[1] or flags=="GM" or type(author)~="string" then return false end
 if type(_G.Peace_IsAuthorised)~="function" or type(_G.Peace_IsIgnored)~="function" then return false end
 -- Verified pure read predicates in supplied Peace.lua:210/222. Never call its
 -- incoming filter, copy its lists or mutate authorization/stats/history.
 local ok,allowed=pcall(Peace_IsAuthorised,author:lower())
 local good,ignored=pcall(Peace_IsIgnored,author:lower())
 return ok and good and (not allowed or ignored) or false
end
local function peaceOutgoing(message)
 if type(_G.Peace_Options)~="table" or not Peace_Options[1] then return false end
 if type(_G.Peace_CustomMsg)=="table" and message==Peace_CustomMsg[2] or message==_G.PEACE_ADVERT then return true end
 if type(_G.MSG_BLOCKED1)=="string" and UnitName then
  local name=UnitName("player") or "";local ok,text=pcall(string.format,MSG_BLOCKED1,name,name,name)
  if ok and message==text then return true end
 end
 return false
end
function CS:ShouldHideInteropChatEvent(event,message,author,channel,flags,guid,meta)
 if type(message)~="string" then return false end
 local cfg=self:GetEvolution("interop")
 if cfg.trivia and type(_G.TriviaBot_Config)=="table" and not TriviaBot_Config.Show_Whispers then
  local lower=message:lower()
  if event=="CHAT_MSG_WHISPER" and lower:sub(1,3)=="!tb" or event=="CHAT_MSG_WHISPER_INFORM" and lower:sub(1,4)=="[tb]" then return true,"TriviaBot" end
 end
 if cfg.stfu and (event=="CHAT_MSG_SAY" or event=="CHAT_MSG_YELL") and type(_G.STFU)=="table" and STFU.in_sanctuary then
  local language=type(meta)=="table" and (meta.language or meta[3]) or nil
  if type(STFU.filter_lang)=="string" and STFU.filter_lang~="" and language==STFU.filter_lang then return true,"STFU" end
 end
 if cfg.peace then
  if event=="CHAT_MSG_WHISPER" and peaceDecision(author,flags) then return true,"Peace privacy" end
  if event=="CHAT_MSG_WHISPER_INFORM" and peaceOutgoing(message) then return true,"Peace reply" end
 end
 if cfg.wimDisplay=="wim" and loaded("WIM") and (event=="CHAT_MSG_WHISPER" or event=="CHAT_MSG_WHISPER_INFORM") then return true,"WIM display owner" end
 if cfg.broker and (event=="CHAT_MSG_AFK" or event=="CHAT_MSG_DND") then
  local addon=_G.Broker_AFK;local settings=type(addon)=="table" and addon.settings
  if type(settings)=="table" and (event=="CHAT_MSG_AFK" and settings.coalesceafk or event=="CHAT_MSG_DND" and settings.coalescednd) then
   local now=GetTime();local duration=tonumber(settings.coalescetime) or 300;duration=math.min(3600,math.max(0,duration))
   self.interopCoalesce=self.interopCoalesce or {entries={},order={}}
   local cache=self.interopCoalesce;local key=event..":"..tostring(author or "");local old=cache.entries[key]
   if old and old.message==message and now-old.time>=0 and now-old.time<duration then return true,"Broker_AFK" end
   if not old then
    if #cache.order>=128 then cache.entries[table.remove(cache.order,1)]=nil end
    cache.order[#cache.order+1]=key
   end
   cache.entries[key]={message=message:sub(1,4096),time=now}
  end
 end
 return false
end
local route=CS.RouteClientEvent
function CS:RouteClientEvent(event,message,author,channel,flags,guid,meta)
 local hide,owner=self:ShouldHideInteropChatEvent(event,message,author,channel,flags,guid,meta)
 if hide then
  self.interopSuppressionCounts=self.interopSuppressionCounts or {};local n=self.interopSuppressionCounts[owner] or 0;self.interopSuppressionCounts[owner]=math.min(1000000000,n+1)
  return
 end
 return route(self,event,message,author,channel,flags,guid,meta)
end
-- Peace owns its enabled rejection replies. CS makes no second reply while an
-- explicit privacy-follow policy rejects that sender. Held CS-only rules keep
-- their own ownership when Peace does not reject; DBM precedence is retained.
local reply=CS.ReplyToWhisper
function CS:ReplyToWhisper(author,flags,held)
 if self:GetEvolution("interop").peace and peaceDecision(author,flags) then return false end
 return reply(self,author,flags,held)
end
local report=CS.GetChatInteropReport
function CS:GetChatInteropReport()
 local cfg=self:GetEvolution("interop")
 local lines={report(self),
  "Ouro Loot: "..(ouro() and "public display actions available" or "not loaded")..". Openloot/help use BuildMainDisplay. Bcaston/waferthin restore the native window with the exact clickable action; the second, native click preserves private rebroadcast/decline state. No broadcast is sent by CS.",
  "TriviaBot: when enabled here and Show_Whispers is false, !tb incoming and [TB] outgoing raw whispers are suppressed before routing, alerts, replies or storage.",
  "STFU: follows the loaded add-on's exposed sanctuary and opposite-language values for SAY/YELL. No filter replay, zone polling or speech-bubble changes.",
  "Broker_AFK: follows exposed AFK/DND coalescing preferences with a separate CS cache (128 sender/event entries; expiry checked only on events). CS does not call ChatNotifyFilter or alter the add-on's per-frame cache/replies.",
  "Peace privacy follow: "..(cfg.peace and "enabled" or "off")..". The supplied Peace incoming filter returns false after blocked-message side effects, so it is not a reliable native display decision. This explicit CS policy uses its pure public authorization/ignore predicates to hide rejected incoming messages and its own outgoing reply text, without invoking sends, storage or counters. The original Peace implementation remains untouched.",
  "WIM raw whisper display: "..cfg.wimDisplay..". Mirror retains CS's independent capture/Whisper Access policy. WIM owns display hides CS raw whisper copies while WIM is loaded. WIM delays, typing indicators, history and its windows stay with WIM; CS cannot promise its hold policy blocks WIM or another independent event consumer.",
  "Input overlaps: Prat/Misspelled/KPack/Leatrix attach native editbox assistance; WIM owns separate editboxes. UnlimitedChatMessage wraps global SendChatMessage for long-message splitting; CS sends already bounded chunks through that global API. UnderAchiever also wraps the global send API and separately hooks native OnChar. CS does not install a competing global wrapper or run native OnChar on its custom editbox. Select one draft assistant/splitting owner deliberately.",
  "DBM: inherited adapter retains public cancel, confirmed ignore, note/update actions and source RGB/nondefault output-frame capture. Protocol/spam suppression and encounter-responder precedence are unchanged. DBM bars, sounds and warnings remain its own.",
  "CS stop/cancel actions affect CS queues and schedules only. No CHAT_MSG_ADDON/network interception, foreign SavedVariables writes, private handler replay or foreign add-on patching. Actual client/server/WIM typing/raid interaction remains a client acceptance check."
 }
 if self.GetInputPlusOwnershipStatus then lines[#lines+1]=self:GetInputPlusOwnershipStatus() end
 return table.concat(lines,"\n\n")
end
CS:RegisterEvolutionRows(function(self,page)
 if page~="blizzard" then return {} end
 local rows={}
 local labels={ouro={"Ouro Loot clickable actions","Open public loot/help UI; restore native chat for private rebroadcast choices."},trivia={"Follow TriviaBot whisper visibility","Hide raw !tb/[TB] whispers when TriviaBot hides them."},stfu={"Follow STFU sanctuary visibility","Read the loaded add-on's exposed language/sanctuary policy for SAY/YELL."},broker={"Follow Broker_AFK repeated notices","Coalesce identical AFK/DND notices with a separate bounded CS cache."},peace={"Follow Peace authorization in CS","Explicit opt-in: hide whispers rejected by Peace's public pure authorization/ignore checks. No foreign filter replay, replies or history changes."}}
 for _,key in ipairs({"ouro","trivia","stfu","broker","peace"}) do rows[#rows+1]=self:EvolutionRow(labels[key][1],"toggle","evolution.interop."..key,"Add-on interoperability",labels[key][2]) end
 local d=self:EvolutionRow("WIM whisper display owner","select","evolution.interop.wimDisplay","Add-on interoperability","WIM owns its separate input/delayed delivery. This choice controls CS raw display only; WIM's own consumers are independent of CS Whisper Access.")
 d.values={{label="Mirror in CS using CS privacy",value="mirror"},{label="WIM owns display (hide raw CS copies)",value="wim"}};rows[#rows+1]=d
 rows[#rows+1]={kind="action",label="Detailed add-on ownership report",section="Add-on interoperability",run=function() CS:ShowForgeText("Chat interoperability",CS:GetChatInteropReport(),true) end}
 return rows
end)
CS:RegisterEvolutionApply(function(self) self.interopCoalesce=nil end)
CS:RegisterEvolutionCommand("interop",function(self,args)
 local key,value=args:match("^(%S+)%s+(%S+)$");local cfg=self:GetEvolution("interop")
 if not key or args=="report" then self:ShowForgeText("Chat interoperability",self:GetChatInteropReport(),true);return true end
 if key=="wimDisplay" and (value=="mirror" or value=="wim") then cfg[key]=value;return true end
 if type(defaults[key])=="boolean" and (value=="on" or value=="off") then cfg[key]=value=="on";self.interopCoalesce=nil;return true end
 self:ForgeStatus("Use /cs interop ouro|trivia|stfu|broker|peace on|off, wimDisplay mirror|wim, or report.",false);return false
end,"/cs interop report\n/cs interop ouro|trivia|stfu|broker|peace on|off\n/cs interop wimDisplay mirror|wim")
end)
