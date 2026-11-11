-- Audited DBM chat contracts. No replay of foreign filters/event handlers.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS.defaults.profiles.Default.forge.loginChannels={enabled=true,channels="Global",delay=8}
local JOIN_ATTEMPTS,JOIN_INTERVAL=3,12
function CS:ParseLoginChannels(text)
 if type(text)~="string" or #text>1000 then return nil,"Use a channel list of at most 1000 bytes." end
 local out,seen={},{}
 for part in text:gmatch("[^,;\r\n]+") do
  local name=F.Trim(part)
  if name~="" then
   if #name>80 or name:find("[%s|/%c]") or tonumber(name) then return nil,"Use channel names without /join or channel numbers, separated by semicolons; for example Global; World." end
   local key=F.Lower(name)
   if not seen[key] then seen[key]=true;out[#out+1]=name end
  end
 end
 if #out>10 then return nil,"Keep at most 10 different login channels." end
 return out
end
function CS:IsLoginChannelJoined(name)
 local wanted=F.Lower(name)
 if GetChannelList then
  local list={GetChannelList()}
  for i=1,#list,2 do if type(list[i+1])=="string" and F.Lower(list[i+1])==wanted then return true end end
 end
 if GetChannelName then local id=GetChannelName(name);if type(id)=="number" and id>0 then return true end end
 return false
end
function CS:StopLoginChannelJoin(reason)
 local state=self.loginChannelState
 if state then state.active=false;if reason then state.status=reason end end
 local frame=self.loginChannelFrame
 if frame then frame:SetScript("OnUpdate",nil);frame:SetScript("OnEvent",nil);frame:UnregisterAllEvents();frame:Hide() end
end
function CS:GetLoginChannelStatus()
 local state=self.loginChannelState
 if not state then return "The login check has not run in this UI session." end
 local lines={state.status or "Waiting for channel setup."}
 for _,entry in ipairs(state.entries) do lines[#lines+1]=entry.name..": "..entry.status end
 return table.concat(lines,"\n")
end
function CS:StepLoginChannelJoin()
 local state=self.loginChannelState;if not state or not state.active then return end
 local cfg=self.forge and self.forge.loginChannels
 if not cfg or cfg~=state.config or cfg.channels~=state.channels or not state.manual and not cfg.enabled then self:StopLoginChannelJoin("Login check cancelled after settings changed.");return end
 if not state.world then return end
 local now=GetTime();if now<state.checkAfter then return end
 local pending,failed=0,{}
 for _,entry in ipairs(state.entries) do
  if not entry.done then
   if self:IsLoginChannelJoined(entry.name) then entry.done=true;entry.status=entry.attempts>0 and "Joined" or "Already joined"
   elseif now>=entry.due then
    if entry.attempts>=JOIN_ATTEMPTS then entry.done=true;entry.status="Could not join after 3 attempts"
    elseif now>=state.nextJoin then
     entry.attempts=entry.attempts+1;entry.due=now+JOIN_INTERVAL;state.nextJoin=now+1
     local frame=DEFAULT_CHAT_FRAME;local frameID=frame and frame.GetID and frame:GetID() or 1
     local ok,zone,canonical=pcall(JoinPermanentChannel,entry.name,nil,frameID,1)
     entry.status="Joining ("..entry.attempts.."/"..JOIN_ATTEMPTS..")"
     if ok and zone and frame then
      -- The original /join handler also adds the name to these routing lists.
      local name=type(canonical)=="string" and canonical~="" and canonical or entry.name
      frame.channelList=frame.channelList or {};frame.zoneChannelList=frame.zoneChannelList or {}
      local found=false;for _,v in pairs(frame.channelList) do if F.Lower(v)==F.Lower(name) then found=true;break end end
      if not found then local slot=#frame.channelList+1;frame.channelList[slot]=name;frame.zoneChannelList[slot]=zone end
     end
     if self:IsLoginChannelJoined(entry.name) then entry.done=true;entry.status="Joined" end
    end
   end
  end
  if not entry.done then pending=pending+1 elseif entry.status=="Could not join after 3 attempts" then failed[#failed+1]=entry.name end
 end
 if pending==0 then
  self:StopLoginChannelJoin(#failed>0 and "Login check finished; some channels could not be joined." or "Channel check complete.")
  if #failed>0 then self:Print("Could not join "..table.concat(failed,", ")..". Check Input & writing > Login channels and the server's channel availability.") end
 else state.status="Checking login channels ("..pending.." pending)." end
end
function CS:StartLoginChannelJoin(manual)
 self:StopLoginChannelJoin()
 local cfg=self.forge and self.forge.loginChannels;if not cfg then return end
 local names,err=self:ParseLoginChannels(cfg.channels)
 local state={active=false,entries={},config=cfg,channels=cfg.channels,manual=manual==true,world=not IsLoggedIn or IsLoggedIn(),nextJoin=0}
 self.loginChannelState=state
 if not cfg.enabled and not manual then state.status="Automatic joining is off.";return end
 if not names then state.status=err;self:ForgeStatus(err,false);return end
 if #names==0 then state.status="No login channels configured.";return end
 if type(JoinPermanentChannel)~="function" then state.status="The client channel-join API is unavailable.";return end
 local now=GetTime();local delay=manual and 0 or cfg.delay;state.checkAfter=now+delay
 for _,name in ipairs(names) do
  state.entries[#state.entries+1]={name=name,attempts=0,due=now+delay,done=false,status="Waiting for login setup"}
 end
 state.active=true;state.status="Waiting "..delay.." seconds for channel setup."
 local f=self.loginChannelFrame
 if not f then f=CreateFrame("Frame");self.loginChannelFrame=f end
 f:RegisterEvent("PLAYER_ENTERING_WORLD");f:RegisterEvent("PLAYER_LEAVING_WORLD");f:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
 f:SetScript("OnEvent",function(_,event,...)
  if event=="PLAYER_LEAVING_WORLD" then state.world=false
  elseif event=="PLAYER_ENTERING_WORLD" then
   if not state.world then local now=GetTime();state.checkAfter=math.max(state.checkAfter,now+(manual and 0 or cfg.delay));for _,entry in ipairs(state.entries) do if not entry.done then entry.due=math.max(entry.due,state.checkAfter) end end end
   state.world=true
  else
   local notice=...;local name=select(9,...)
   if notice=="YOU_LEFT" and type(name)=="string" then
    for _,entry in ipairs(state.entries) do if F.Lower(entry.name)==F.Lower(name) then entry.done=true;entry.status="Left manually; skipped for this login" end end
   end
  end
 end)
 local elapsed=0;f:SetScript("OnUpdate",function(_,delta) elapsed=elapsed+delta;if elapsed>=.25 then elapsed=0;self:StepLoginChannelJoin() end end);f:Show()
 self:StepLoginChannelJoin()
end
function CS:GetLoginChannelRows()
 return {
  {kind="info",label="Join your usual channels at login",section="Login channels",desc="Global is the starter entry. Customize this list for your server. Already joined channels are skipped. Each missing channel gets at most three attempts; after the login check finishes there is no background rejoining. Leaving a channel manually during the check skips it for this login."},
  {kind="toggle",label="Automatically join channels at login",path="loginChannels.enabled",section="Login channels",desc="Runs after login or Reload UI. Turning this off cancels pending attempts and keeps current memberships."},
  {kind="text",label="Channels (separate with semicolons)",path="loginChannels.channels",section="Login channels",desc="For example Global; World; MyGuildChannel. Up to 10 unique channel names. Use the name alone, without /join, numbers or passwords. An empty list joins nothing."},
  {kind="number",label="Wait after login (seconds)",path="loginChannels.delay",section="Login channels",min=2,max=60,desc="Allows Blizzard and other addons to restore channels before checking. Default: 8 seconds. Failed attempts wait 12 seconds before retrying."},
  {kind="action",label="Join listed channels now",section="This session",desc="Manually run the same bounded check now, even if automatic login joining is off.",run=function() self:StartLoginChannelJoin(true);self:BuildForgePage() end},
  {kind="action",label="Refresh channel status",section="This session",desc="Refresh the status below without joining any channels.",run=function() self:BuildForgePage() end},
  {kind="info",label="Channel status",section="This session",desc=self:GetLoginChannelStatus()},
 }
end
local joinSet=CS.ForgeSetOption
function CS:ForgeSetOption(d,value)
 if d.path=="loginChannels.channels" then local names,err=self:ParseLoginChannels(value);if not names then self:ForgeStatus(err,false);return false end end
 return joinSet(self,d,value)
end
local joinValidate=CS.ValidateProfile
function CS:ValidateProfile(data)
 local p,err=joinValidate(self,data);if not p then return nil,err end
 local c=p.forge.loginChannels
 if type(c)~="table" or type(c.enabled)~="boolean" or type(c.delay)~="number" or c.delay~=c.delay or c.delay<2 or c.delay>60 or c.delay%1~=0 then return nil,"Invalid login-channel settings" end
 local names,why=self:ParseLoginChannels(c.channels);if not names then return nil,why end
 return p
end
local joinApply=CS.ApplyForgeSettings
function CS:ApplyForgeSettings(...)
 local result=joinApply(self,...);local state=self.loginChannelState
 if state and state.active then self:StepLoginChannelJoin() end
 return result
end
local joinInit=CS.Initialize
function CS:Initialize(...)
 local result=joinInit(self,...)
 if not self.loginChannelsStarted then self.loginChannelsStarted=true;self:StartLoginChannelJoin(false) end
 return result
end
local joinSlash=CS.HandleSlash
function CS:HandleSlash(text)
 local cmd,args=tostring(text or ""):match("^%s*(%S+)%s*(.-)%s*$")
 if cmd and cmd:lower()=="joinchannels" then
  local op,value=args:match("^(%S*)%s*(.-)$");op=op:lower()
  local c=self.forge.loginChannels
  if op=="now" then self:StartLoginChannelJoin(true)
  elseif op=="on" or op=="off" then c.enabled=op=="on";self:ApplyForgeSettings();self:Print("Automatic login joining "..(c.enabled and "enabled for the next login. Use /cs joinchannels now to join now." or "disabled; pending attempts cancelled."))
  elseif op=="set" then local names,err=self:ParseLoginChannels(value);if not names then self:ForgeStatus(err,false);return false end;c.channels=value;self:ApplyForgeSettings();self:Print("Login channel list saved.")
  elseif op=="list" or op=="status" then self:Print("Login channels: "..(c.enabled and "on" or "off").." / "..c.channels);self:Print(self:GetLoginChannelStatus())
  else self:ShowControlCenter();self:SetControlPage("autojoin") end
  return true
 end
 return joinSlash(self,text)
end
CS.defaults.profiles.Default.forge.compat.dbmIntegration=true
-- Prat can know a class from its own realm/session cache before the client's
-- GUID API is ready. Its class-only getter is read-only in the supplied source;
-- GetData is deliberately avoided because it may initiate LibWho queries.
function CS:ReadPratCachedClass(name)
 if type(name)~="string" or name=="" or #name>80 or name:find("[|%c%s:]") then return end
 local addon=type(_G.Prat)=="table" and _G.Prat.Addon
 if type(addon)~="table" or type(addon.GetModule)~="function" then return end
 local ok,module=pcall(addon.GetModule,addon,"PlayerNames",true)
 if not ok or type(module)~="table" or type(module.getClass)~="function" then return end
 if type(module.IsEnabled)=="function" then local valid,enabled=pcall(module.IsEnabled,module);if not valid or not enabled then return end end
 local valid,class=pcall(module.getClass,module,name)
 if valid and type(class)=="string" then
  class=string.upper(class)
  if RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] then return class end
 end
end
local rememberAuthor=CS.RememberAuthorGUID
function CS:RememberAuthorGUID(name,guid)
 local class,file,race,raceFile,sex,resolved,realm=rememberAuthor(self,name,guid)
 local known=type(file)=="string" and RAID_CLASS_COLORS and RAID_CLASS_COLORS[string.upper(file)]
 if not known and type(guid)=="string" and #guid==18 and guid:match("^0x0%x+$") then
  local cached=self:ReadPratCachedClass(name)
  if cached then self:CacheAuthorClass(name,cached);file=cached end
 end
 return class,file,race,raceFile,sex,resolved,realm
end
local function dbm(self)
 if not self.forge or not self.forge.compat or self.forge.compat.dbmIntegration==false then return end
 if type(_G.DBM)=="table" and type(_G.DBM.Options)=="table" then return _G.DBM end
end
function CS:DBMCombatActive()
 local addon=dbm(self); if not addon or type(addon.InCombat)~="function" then return false end
 local ok,active=pcall(addon.InCombat,addon); return ok and active==true
end
function CS:ShouldHideDBMChatEvent(event,message)
 local addon=dbm(self); if not addon or type(message)~="string" then return false end
 local options=addon.Options
 local label=type(_G.DBM_CORE_L)=="table" and DBM_CORE_L.DBM or "DBM"
 local prefix="<"..tostring(label).."> "
 local long="<Deadly Boss Mods> "
 local protocol=message:sub(1,#long)==long or message:sub(1,#prefix)==prefix
 if event=="CHAT_MSG_WHISPER_INFORM" or event=="CHAT_MSG_BN_WHISPER_INFORM" then return protocol end
 if event=="CHAT_MSG_WHISPER" or event=="CHAT_MSG_BN_WHISPER" then
  return self:DBMCombatActive() and (message=="status" or options.SpamBlockBossWhispers and protocol) or false
 end
 if options.SpamBlockRaidWarning and (event=="CHAT_MSG_RAID_WARNING" or event=="CHAT_MSG_PARTY" or event=="CHAT_MSG_PARTY_LEADER") then
  return message:match("^%s*(.*)"):sub(1,3)=="***"
 end
 return false
end
local route=CS.RouteClientEvent
function CS:RouteClientEvent(event,message,...)
 if self:ShouldHideDBMChatEvent(event,message) then self.dbmSuppressedEvents=(self.dbmSuppressedEvents or 0)+1; return end
 return route(self,event,message,...)
end
local reply=CS.ReplyToWhisper
function CS:ReplyToWhisper(author,flags,held)
 local addon=dbm(self)
 -- A held sender still follows the user's explicit Whisper Access policy.
 -- Normal contextual responses defer to an active DBM encounter responder.
 if not held and addon and addon.Options.AutoRespond and self:DBMCombatActive() then return false end
 return reply(self,author,flags,held)
end
local function plain(value,limit)
 return type(value)=="string" and #value<=(limit or 500) and not value:find("[|%c]")
end
function CS:HandleDBMChatLink(payload)
 local addon=dbm(self)
 if not addon or type(payload)~="string" or #payload>2048 then return false end
 local action,tail=payload:match("^garrmission:DBM:([%a]+):?(.*)$")
 if not action then return false end
 local function failed(message) self:ForgeStatus(message,false); return true end
 local function call(fn,owner,...)
  if type(fn)~="function" then return failed("This DBM version does not expose that chat-link action.") end
  local ok=pcall(fn,owner,...); if not ok then return failed("DBM could not handle this chat link.") end
  return true
 end
 if action=="cancel" then
  local bar=tail:match("^(.*):nil$")
  if not plain(bar) or bar=="" then return failed("Invalid DBM timer link.") end
  return call(_G.DBT and DBT.CancelBar,_G.DBT,bar)
 elseif action=="ignore" then
  local bar,sender=tail:match("^(.*):([^:]+)$")
  if not plain(bar) or bar=="" or not plain(sender,100) or sender=="" or sender:find("%s") then return failed("Invalid DBM ignore link.") end
  self:ConfirmConfigAction("Ignore DBM timers from "..sender.."?","Adds this sender to DBM's timer-ignore list and cancels this timer.",function()
   if dbm(CS)~=addon then return end
   if type(addon.AddToPizzaIgnore)~="function" then CS:ForgeStatus("DBM's timer-ignore action is unavailable.",false); return end
   local ok=pcall(addon.AddToPizzaIgnore,addon,sender)
   if ok and _G.DBT and type(DBT.CancelBar)=="function" then pcall(DBT.CancelBar,DBT,bar) end
  end)
  return true
 elseif action=="update" then
  local version,revision=tail:match("^([^:]*):([^:]*)$")
  if not plain(version,100) or not plain(revision,100) then return failed("Invalid DBM update link.") end
  return call(addon.ShowUpdateReminder,addon,version,revision)
 elseif action=="news" then
  return call(addon.ShowUpdateReminder,addon,nil,nil,DBM_CORE_L and DBM_CORE_L.COPY_URL_DIALOG_NEWS,"https://patreon.com/posts/dbm-9-1-9-false-55047651")
 elseif action=="noteshare" then
  local args={}; for value in (tail..":"):gmatch("(.-):") do args[#args+1]=value end
  if #args~=5 or not plain(tail,1500) then return failed("Invalid DBM shared-note link.") end
  if type(addon.GetModByName)~="function" then return failed("DBM note sharing is unavailable.") end
  local ok,mod=pcall(addon.GetModByName,addon,args[1])
  if not ok or not mod then return failed("The DBM encounter module for this note is not loaded.") end
  return call(addon.ShowNoteEditor,addon,mod,args[2],args[3],args[4],args[5])
 end
 return failed("This DBM link action is not supported by the installed CS adapter.")
end
local hyperlink=CS.HandleChatHyperlink
function CS:HandleChatHyperlink(payload,text,button,owner)
 if not (IsModifiedClick and IsModifiedClick("CHATLINK")) and self:HandleDBMChatLink(payload) then return end
 return hyperlink(self,payload,text,button,owner)
end
function CS:GetChatInteropReport()
 return table.concat({
  "ChatSmithing interoperability", "",
  "Direct AddMessage prints on native chat frames are observed, including a chosen DBM chat destination. Actual RGB and inline message segments are preserved. The combat-log frame keeps its special capture policy.",
  "DBM adapter: "..(dbm(self) and "available" or "not loaded / disabled")..". Timer cancellation, confirmed timer-ignore, update/news and shared-note links use DBM's public methods. Normal links still delegate to native SetItemRef.",
  "DBM suppression: outgoing protocol whispers; incoming status/protocol whispers during DBM combat; configured *** party/raid-warning spam. Reads DBM options on each relevant event. DBM network events, bars, sounds and warnings stay owned by DBM.",
  "Contextual CS auto replies defer to DBM's encounter auto responder. An explicit held-whisper blocker reply retains its own policy; multiple independently enabled blockers/responders should be reviewed together.",
  "Private add-on packets are not ordinary chat. CS does not consume or change them. The separate packet diagnostic remains off by default.",
  "WIM delegates/delays whispers and owns its own windows; its external suppression behavior needs client acceptance with CS Whisper Access enabled.",
  "Foreign filters are not called a second time. Peace/AFK/loot/filter plug-ins can have reply, storage or other side effects. Their raw-event/private-list behavior is not automatically identical to CS capture.",
  "Native-editbox helpers (Prat/Editbox, Misspelled, UnlimitedChatMessage, KPack, Leatrix, WIM) can compete for the same native input. CS retains the protected native Enter/send path; helpers attached only to native frames do not automatically decorate CS's custom editbox.",
  self:GetNativeEnhancementOwnershipReport(),
  "Source audit covers supplied archive code and known API contracts. It is not a live raid, server/network test, or proof that every combination of settings/add-ons is compatible. See Docs/COMPATIBILITY_v1.07.000.md for the archive-wide results."
 },"\n\n")
end
local extra=CS.ConfigExtraRows
function CS:ConfigExtraRows(page)
 local out=extra(self,page); if page~="blizzard" then return out end
 out[#out+1]={kind="toggle",label="DBM chat integration",section="Add-on interoperability",path="compat.dbmIntegration",desc="Follow DBM's chat-suppression preferences, handle its clickable controls and avoid duplicate contextual auto replies."}
 out[#out+1]={kind="action",label="Chat interoperability report",section="Add-on interoperability",run=function() CS:ShowForgeText("Chat interoperability",CS:GetChatInteropReport(),true) end}
 return out
end
