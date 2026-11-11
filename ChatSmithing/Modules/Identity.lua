-- Identity additions. Loaded data is inspected, never executed or modified.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionLoader("Identity",function()
local function key(name) return F.Lower(tostring(name or "")):gsub("%-.+$","") end
local function clean(s) return type(s)=="string" and #s>0 and #s<=80 and not s:find("[|%c%s:]") end
local function lib(name) if LibStub then local ok,v=pcall(LibStub,name,true); if ok then return v end end end
local function epoch() return time and time() or 0 end
local function escape(s) return (tostring(s):gsub("([^%w])","%%%1")) end
CS:RegisterEvolution("identity",{mainPosition="right",altColor="inherit",altHex="aaaaaa",tooltipMain=false,tooltipAlts=false,noClobber=true,discovery=false,noteSource="public",notePrefix="main:",persist=false,limit=500,expiryHours=168,query=false,queryInterval=20,levelColor="legacy",classText=false,raceText=false,classIcon=false,guildHighlight=false,guildHex="40ff80",realmColor=false,realmLabels={},realmColors={},realID=false,realIDMode="custom",realIDToon=false,realIDColor="82c5ff",realIDIcon=false},function(c)
 if not CS:EvolutionChoice(c.mainPosition,{"left","right","replace"}) or not CS:EvolutionChoice(c.altColor,{"inherit","custom","class","class-alt"}) or not CS:EvolutionChoice(c.realIDMode,{"custom","class","random"}) or not CS:EvolutionChoice(c.noteSource,{"public","officer"}) or not CS:EvolutionChoice(c.levelColor,{"legacy","player","channel","difficulty"}) or not CS:EvolutionNumber(c.limit,10,5000) or c.limit%1~=0 or not CS:EvolutionNumber(c.expiryHours,1,8760) or not CS:EvolutionNumber(c.queryInterval,10,300) then return nil,"Invalid identity policy" end
 for _,v in ipairs({c.altHex,c.guildHex,c.realIDColor}) do if type(v)~="string" or not v:match("^%x%x%x%x%x%x$") then return nil,"Invalid identity color" end end
 if type(c.notePrefix)~="string" or #c.notePrefix>40 then return nil,"Invalid guild discovery prefix" end
 for _,m in ipairs({c.realmLabels,c.realmColors}) do local n=0;for k,v in pairs(m) do n=n+1;if n>200 or not clean(k) or type(v)~="string" or #v>80 or v:find("[|%c]") then return nil,"Invalid realm policy" end end end
 return true
end)
function CS:IdentityAvailability()
 local connected=false;if type(BNConnected)=="function" then local ok,v=pcall(BNConnected);connected=ok and v elseif type(BNGetInfo)=="function" then local ok,v=pcall(BNGetInfo);connected=ok and v~=nil end
 return {realID=type(BNGetFriendInfoByID)=="function" and connected,who=lib("LibWho-2.0")~=nil,alts=lib("LibAlts-1.0")~=nil}
end
function CS:PruneEvolutionPlayers(store)
 local c=self:GetEvolution("identity");local list={};local cutoff=epoch()-c.expiryHours*3600
 for name,info in pairs(store) do if type(info)~="table" or type(info.seen)~="number" or info.seen<cutoff then store[name]=nil else list[#list+1]={name,info.seen} end end
 table.sort(list,function(a,b) return a[2]>b[2] end);for i=c.limit+1,#list do store[list[i][1]]=nil end
 return store
end
function CS:GetEvolutionPlayers()
 self.evolutionPlayers=self.evolutionPlayers or {};local now=epoch();local limit=self:GetEvolution("identity").limit;if not self.evolutionPlayerPruneAt or now-self.evolutionPlayerPruneAt>=60 or self.evolutionPlayerLimit~=limit then self.evolutionPlayerPruneAt=now;self.evolutionPlayerLimit=limit;self:PruneEvolutionPlayers(self.evolutionPlayers) end;return self.evolutionPlayers
end
function CS:ObserveEvolutionPlayer(name,data)
 local c=self:GetEvolution("identity");if not (c.persist or c.classText or c.raceText or c.classIcon or c.query) or not clean(name) then return end
 local p=self:GetEvolutionPlayers();local id=key(name);local added=p[id]==nil;local v=p[id] or {name=name};p[id]=v;v.seen=epoch()
 for _,field in ipairs({"level","class","classFile","race","guild","group","icon"}) do local x=data and data[field];if type(x)=="number" or type(x)=="string" and #x<=100 and not x:find("[|%c]") then v[field]=x end end
 if added then self:PruneEvolutionPlayers(p) end
end
local refresh=CS.RefreshForgePlayerInfo
function CS:RefreshForgePlayerInfo()
 refresh(self);if not self.forge then return end
 local c=self:GetEvolution("identity")
 if c.persist or c.classText or c.classIcon or c.raceText or c.query then
  local units={"player","target","focus"};for i=1,4 do units[#units+1]="party"..i end;for i=1,40 do units[#units+1]="raid"..i end
  for _,u in ipairs(units) do if UnitExists and UnitExists(u) then local n=UnitName(u);local class,file;if UnitClass then class,file=UnitClass(u) end;self:ObserveEvolutionPlayer(n,{level=UnitLevel and UnitLevel(u),class=class,classFile=file,race=UnitRace and UnitRace(u),guild=GetGuildInfo and GetGuildInfo(u)}) end end
  self.forgePlayerInfo=self.forgePlayerInfo or {};for n,info in pairs(self:GetEvolutionPlayers()) do self.forgePlayerInfo[n]=F.Merge(self.forgePlayerInfo[n] or {},info);if c.persist and info.classFile then self:CacheAuthorClass(info.name or n,info.classFile) end end
 end
 if c.discovery then self:DiscoverEvolutionAlts() end
end
function CS:BuildAltImportPreview(source,provided)
 local result={source=source,mappings={},skipped={},changes=0};local c=self:GetEvolution("identity");local current=self.forge.names.altNames
 local function add(alt,main)
  if not clean(alt) or not clean(main) or key(alt)==key(main) then return end
  local id=key(alt);if c.noClobber and current[id] and key(current[id])~=key(main) then result.skipped[#result.skipped+1]=alt..": existing main retained";return end
  if key(current[id])~=key(main) and not result.mappings[id] and result.changes<1000 then result.mappings[id]=main;result.changes=result.changes+1 end
 end
 if source=="LOKWhoIsWho" then local root=provided or _G.LOKWhoIsWho_Config;local realm=type(root)=="table" and rawget(root,GetRealmName and GetRealmName() or "");local players=type(realm)=="table" and rawget(realm,"players");if type(players)=="table" then for a,m in pairs(players) do add(a,m) end end
 elseif source=="GuildGreet" then for realm,players in pairs(provided or _G.GLDG_Data or {}) do if type(realm)=="string" and realm:sub(1,#(GetRealmName and GetRealmName() or ""))==(GetRealmName and GetRealmName() or "") and type(players)=="table" then for a,p in pairs(players) do if type(p)=="table" then add(a,rawget(p,"alt")) end end end end
 elseif source=="LibAlts" then local registry=provided or lib("LibAlts-1.0");if registry and type(registry.GetMain)=="function" then local candidates={};for a in pairs(current) do candidates[a]=true end;for a in pairs(self.forgePlayerInfo or {}) do candidates[a]=true end;if GetNumGuildMembers and GetGuildRosterInfo then for i=1,GetNumGuildMembers(true) do local a=GetGuildRosterInfo(i);if a then candidates[a]=true end end end;for a in pairs(candidates) do local ok,m=pcall(registry.GetMain,registry,a);if ok then add(a,m) end end end
 elseif source=="guild" and GetNumGuildMembers and GetGuildRosterInfo then
  local guild,notes={},{};for i=1,GetNumGuildMembers(true) do local a,_,_,_,_,_,note,officer=GetGuildRosterInfo(i);if a then guild[key(a)]=a;notes[a]=c.noteSource=="officer" and officer or note end end
  for a,note in pairs(notes) do if type(note)=="string" then local pos=F.Lower(note):find(F.Lower(c.notePrefix),1,true);local m=pos and note:sub(pos+#c.notePrefix):match("^%s*([^%s,;]+)");if m and guild[key(m)] then add(a,guild[key(m)]) end end end
 else result.skipped[#result.skipped+1]="Loaded source unavailable" end
 self.evolutionAltPreview=result;return result
end
function CS:ApplyAltImportPreview(plan)
 if plan~=self.evolutionAltPreview or type(plan.mappings)~="table" then return nil,"Preview the loaded source first" end
 if self.PushConfigUndo then self:PushConfigUndo("Import linked characters") end
 self.evolutionAltUndo=F.Copy(self.forge.names.altNames);for a,m in pairs(plan.mappings) do if not self:GetEvolution("identity").noClobber or not self.forge.names.altNames[a] then self.forge.names.altNames[a]=m end end
 self.evolutionAltPreview=nil;self:ApplyForgeSettings();return true
end
function CS:DiscoverEvolutionAlts()
 if not self:GetEvolution("identity").discovery then return end
 local p=self:BuildAltImportPreview("guild");for a,m in pairs(p.mappings) do self.forge.names.altNames[a]=m end;self.evolutionAltPreview=nil
end
function CS:EvolutionRealmColor(realm)
 local c=self:GetEvolution("identity");local hex=c.realmColors[F.Lower(realm)];if hex and hex:match("^%x%x%x%x%x%x$") then return hex end
 local hash=0;for i=1,#realm do hash=(hash*33+realm:byte(i))%16777216 end
 return string.format("%02x%02x%02x",96+hash%160,96+math.floor(hash/160)%160,96+math.floor(hash/25600)%160)
end
local playerDisplay=CS.ForgePlayerDisplay
function CS:ForgePlayerDisplay(name,shown,color,preview)
 if not self.forge then return playerDisplay(self,name,shown,color,preview) end
 local c=preview and preview.identity or self:GetEvolution("identity");local o=preview and preview.names or self.forge.names;local main=preview and preview.main or o.altNames[F.Lower(name)] or o.altNames[key(name)];local info=preview and preview.info or (self.forgePlayerInfo or {})[key(name)] or self:GetEvolutionPlayers()[key(name)]
 -- Preserve the established formatter verbatim unless a requested identity policy changes it.
 local legacyAlt=o.showAlt;local legacyLevel=o.showLevel;o.showAlt=false
 if c.levelColor~="legacy" then o.showLevel=false end
 local ok,result=pcall(playerDisplay,self,name,shown,color,preview);o.showAlt=legacyAlt;o.showLevel=legacyLevel;if not ok then error(result) end;shown=result
 if legacyAlt and main and main~="" then
  local alt=main:gsub("|","");local tint=color or "";if c.altColor=="custom" then tint="|cff"..c.altHex elseif c.altColor=="class" or c.altColor=="class-alt" then local who=c.altColor=="class-alt" and name or main;local i=preview and preview.info or (self.forgePlayerInfo or {})[key(who)] or self:GetEvolutionPlayers()[key(who)];local cls=i and RAID_CLASS_COLORS and RAID_CLASS_COLORS[i.classFile];if not cls and self.classCache and RAID_CLASS_COLORS then cls=RAID_CLASS_COLORS[self.classCache[key(who)]] end;if cls then tint=string.format("|cff%02x%02x%02x",cls.r*255,cls.g*255,cls.b*255) end end
  if c.altColor~="inherit" then alt=tint..alt.."|r"..tostring(color or "") end;if c.mainPosition=="left" then shown="("..alt..") "..shown elseif c.mainPosition=="replace" then shown=alt else shown=shown.." ("..alt..")" end
 end
 if legacyLevel and c.levelColor~="legacy" and info and info.level and info.level>0 then local tint=color or "";if c.levelColor=="difficulty" and GetQuestDifficultyColor then local d=GetQuestDifficultyColor(info.level);if d then tint=string.format("|cff%02x%02x%02x",d.r*255,d.g*255,d.b*255) end elseif c.levelColor=="channel" then tint=self.tabPaintContext and self.tabPaintContext.hex or "" end;shown=tint..info.level.."|r:"..tostring(color or "")..shown end
 if info then if c.classText and info.class then shown=shown.." "..info.class end;if c.raceText and info.race then shown=shown.." "..info.race end;if c.classIcon and info.classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[info.classFile] then local t=CLASS_ICON_TCOORDS[info.classFile];shown=string.format("|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes:12:12:0:0:256:256:%d:%d:%d:%d|t ",t[1]*256,t[2]*256,t[3]*256,t[4]*256)..shown end end
 local realm=tostring(name):match("%-(.+)$");if realm and o.realm~="hide" then local label=c.realmLabels[F.Lower(realm)] or (o.realm=="short" and realm:sub(1,3) or realm);local old=o.realm=="short" and realm:sub(1,3) or realm;shown=shown:gsub("%-"..escape(old),function() return "-"..(c.realmColor and "|cff"..self:EvolutionRealmColor(realm) or "")..label..(c.realmColor and "|r"..tostring(color or "") or "") end,1) end
 return shown
end
local tooltip=CS.ShowChatHyperlinkTooltip
function CS:ShowChatHyperlinkTooltip(owner,payload,text)
 local player=tostring(payload or ""):match("^player:([^:]+)") or tostring(payload or ""):match("^csplayer:([^:]+)");local c=self.forge and self:GetEvolution("identity")
 if player and c and (c.tooltipMain or c.tooltipAlts) and self.frameDB.hyperlinkTooltip~=false and GameTooltip then
  local main=self.forge.names.altNames[key(player)] or player;GameTooltip:SetOwner(owner or UIParent,"ANCHOR_CURSOR");GameTooltip:ClearLines();GameTooltip:AddLine(player)
  if c.tooltipMain then GameTooltip:AddLine("Main: "..main,1,1,1) end
  if c.tooltipAlts then local alts={};for a,m in pairs(self.forge.names.altNames) do if key(m)==key(main) then alts[#alts+1]=a end end;table.sort(alts);if #alts>0 then GameTooltip:AddLine("Alts: "..table.concat(alts,", "),1,1,1,true) end end
  GameTooltip:Show();self._csHyperlinkTooltipOwner=owner;self._csHyperlinkTooltipLink=payload;self._csHyperlinkTooltipText=text;self._csLastHyperlinkOwner=owner;return
 end
 return tooltip(self,owner,payload,text)
end
local render=CS.GetRenderableLine
function CS:GetRenderableLine(record,...)
 local text=render(self,record,...);local c=self.forge and self:GetEvolution("identity");if not c then return text end
 if c.guildHighlight and GetGuildInfo then local guild=GetGuildInfo("player");if guild and guild~="" then text=F.MapPlain(text,function(run) return run:gsub("<"..escape(guild)..">",function(hit) return "|cff"..c.guildHex..hit.."|r" end) end) end end
 if c.realID and type(record)=="table" and tostring(record.event):find("BN_",1,true) and self:IdentityAvailability().realID then
  text=text:gsub("(|HBNplayer:[^|]+|h)(.-)(|h)",function(open,label,close) local id=tonumber(open:match("^|HBNplayer:[^:]*:(%d+):"));local toon,client;if id then local _,_,_,t,_,cl=BNGetFriendInfoByID(id);toon=t;client=cl end;local shown=c.realIDToon and clean(toon) and ("["..toon.."]") or label;local hex=c.realIDColor;if c.realIDMode=="random" then hex=self:EvolutionRealmColor(label) elseif c.realIDMode=="class" and toon then local info=self:GetEvolutionPlayers()[key(toon)];local class=info and info.classFile or self.classCache and self.classCache[key(toon)];local rgb=class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class];if rgb then hex=string.format("%02x%02x%02x",rgb.r*255,rgb.g*255,rgb.b*255) end end;local icon=client=="WoW" and "Interface\\FriendsFrame\\Battlenet-WoWicon" or client=="S2" and "Interface\\FriendsFrame\\Battlenet-Sc2icon";return "|cff"..hex..open..shown..close.."|r"..(c.realIDIcon and icon and "|T"..icon..":12|t" or "") end)
 end
 return text
end
function CS:RememberEvolutionWho(name)
 local c=self:GetEvolution("identity");local seen=self.evolutionWhoSeen or {};self.evolutionWhoSeen=seen
 seen[key(name)]=epoch();local entries={};local cutoff=epoch()-c.expiryHours*3600
 for id,at in pairs(seen) do if type(at)~="number" or at<cutoff then seen[id]=nil else entries[#entries+1]={id,at} end end
 if #entries>c.limit then
  table.sort(entries,function(a,b) if a[2]==b[2] then return a[1]<b[1] end;return a[2]>b[2] end)
  for i=c.limit+1,#entries do seen[entries[i][1]]=nil end
 end
end
function CS:QueueEvolutionWho(name)
 local c=self:GetEvolution("identity");local w=lib("LibWho-2.0");if not c.query or not w or not w.UserInfo or not clean(name) then return nil,"Enable enrichment and load LibWho-2.0; direct /who is reserved for the player" end
 self.evolutionWhoQueue=self.evolutionWhoQueue or {};self.evolutionWhoSeen=self.evolutionWhoSeen or {};local id=key(name);if self.evolutionWhoSeen[id] and epoch()-self.evolutionWhoSeen[id]<c.expiryHours*3600 then return false end
 for _,n in ipairs(self.evolutionWhoQueue) do if key(n)==id then return false end end;if #self.evolutionWhoQueue>=20 then return nil,"Enrichment queue is full" end
 self.evolutionWhoQueue[#self.evolutionWhoQueue+1]=name
 if not self.evolutionWhoFrame then local frame=CreateFrame("Frame");self.evolutionWhoFrame=frame;frame:SetScript("OnUpdate",function(f,elapsed) f.elapsed=(f.elapsed or 0)+elapsed;if f.elapsed<CS:GetEvolution("identity").queryInterval then return end;f.elapsed=0;local n=table.remove(CS.evolutionWhoQueue,1);local library=lib("LibWho-2.0");if n and CS:GetEvolution("identity").query and library and library.UserInfo then CS:RememberEvolutionWho(n);pcall(library.UserInfo,library,n,{callback=function(info) if type(info)=="table" then CS:ObserveEvolutionPlayer(n,{level=info.Level or info.level,class=info.Class or info.class,race=info.Race or info.race,guild=info.Guild or info.guild}) end end}) end;if #CS.evolutionWhoQueue==0 then f:Hide() end end) end
 self.evolutionWhoFrame:Show();return true
end
CS:RegisterEvolutionInitializer(function(self)
 local c=self:GetEvolution("identity");if c.persist then local data=ChatSmithingDB.evolutionPlayerInfo and ChatSmithingDB.evolutionPlayerInfo[self:GetCharacterKey()];if type(data)=="table" then self.evolutionPlayers=F.Copy(data);self:PruneEvolutionPlayers(self.evolutionPlayers) end end;self:RefreshForgePlayerInfo()
end)
local logout=CreateFrame("Frame");logout:RegisterEvent("PLAYER_LOGOUT");logout:SetScript("OnEvent",function() if CS.forge then ChatSmithingDB.evolutionPlayerInfo=ChatSmithingDB.evolutionPlayerInfo or {};ChatSmithingDB.evolutionPlayerInfo[CS:GetCharacterKey()]=CS:GetEvolution("identity").persist and F.Copy(CS:GetEvolutionPlayers()) or nil end end)
CS:RegisterEvolutionCommand("altimport",function(self,args) if args=="apply" then return self:ApplyAltImportPreview(self.evolutionAltPreview) end;local p=self:BuildAltImportPreview(args);local lines={p.changes.." linked characters; apply with /cs altimport apply"};for a,m in pairs(p.mappings) do lines[#lines+1]=a.." -> "..m end;for _,s in ipairs(p.skipped) do lines[#lines+1]=s end;self:ShowForgeText("Linked-character preview",table.concat(lines,"\n"),true) end,"altimport LOKWhoIsWho|GuildGreet|LibAlts|guild|apply")
CS:RegisterEvolutionCommand("playerinfo",function(self,args) if args=="clear" then self.evolutionPlayers={};if ChatSmithingDB.evolutionPlayerInfo then ChatSmithingDB.evolutionPlayerInfo[self:GetCharacterKey()]=nil end;return true end;return self:QueueEvolutionWho(args) end,"playerinfo clear|PlayerName (opt-in paced LibWho)")
local remember=CS.RememberAuthorGUID
function CS:RememberAuthorGUID(name,guid)
 local class,file,race=remember(self,name,guid);if not self.forge then return end
 if not file and self:GetEvolution("identity").persist then
  local info=self:GetEvolutionPlayers()[key(name)];if info then file=self:CacheAuthorClass(name,info.classFile) end
 end
 if not file then return end
 self:ObserveEvolutionPlayer(name,{class=class,classFile=file,race=race})
 if self:GetEvolution("identity").query then local info=self:GetEvolutionPlayers()[key(name)];if not info or not info.level then self:QueueEvolutionWho(name) end end
end
CS:RegisterEvolutionRows(function(self,page)
 if page~="names" then return {} end;local rows={};local c=self:GetEvolution("identity");local function add(label,kind,k,section,values,lo,hi) local d=self:EvolutionRow(label,kind,"evolution.identity."..k,section,"Optional identity policy; retained player information can be cleared below.",lo,hi);d.values=values;rows[#rows+1]=d end
 local function choices(t) local v={};for _,s in ipairs(t) do v[#v+1]={label=s,value=s} end;return v end
 add("Main name placement","select","mainPosition","Linked characters",choices({"left","right","replace"}));add("Main name color","select","altColor","Linked characters",choices({"inherit","custom","class","class-alt"}));add("Main custom color","color","altHex","Linked characters")
 for _,v in ipairs({{"Show main in player tooltip","tooltipMain"},{"Show alts in player tooltip","tooltipAlts"},{"Keep existing main mappings","noClobber"},{"Discover guild-note main names","discovery"}}) do add(v[1],"toggle",v[2],"Linked characters") end
 add("Guild note source","select","noteSource","Guild discovery",choices({"public","officer"}));add("Main marker in guild note","text","notePrefix","Guild discovery")
 for _,s in ipairs({"LOKWhoIsWho","GuildGreet","LibAlts","guild"}) do local source=s;rows[#rows+1]={kind="action",label="Preview "..s.." alts",section="Import linked characters",desc="Reads loaded data into a preview; existing mappings are kept according to policy.",run=function() self:HandleSlash("altimport "..source) end} end
 rows[#rows+1]={kind="action",label="Apply linked-character preview",section="Import linked characters",desc="Applies only the previously previewed mappings.",run=function() self:ApplyAltImportPreview(self.evolutionAltPreview) end}
 rows[#rows+1]={kind="action",label="Undo last linked-character import",section="Import linked characters",desc="Restores the mapping saved immediately before the last import.",run=function() if self.evolutionAltUndo then self.forge.names.altNames=F.Copy(self.evolutionAltUndo);self.evolutionAltUndo=nil;self:ApplyForgeSettings() end end}
 add("Remember player information","toggle","persist","Player information");add("Player information limit","number","limit","Player information",nil,10,5000);add("Player information expiry hours","number","expiryHours","Player information",nil,1,8760);add("Allow paced LibWho enrichment","toggle","query","Player information");add("Enrichment interval seconds","number","queryInterval","Player information",nil,10,300)
 add("Level color policy","select","levelColor","Player labels",choices({"legacy","player","channel","difficulty"}));for _,v in ipairs({{"Show class text","classText"},{"Show race text","raceText"},{"Show class icon","classIcon"},{"Highlight <guild name>","guildHighlight"},{"Color realm suffixes","realmColor"},{"Customize RealID names","realID"},{"Use RealID toon names","realIDToon"},{"Show RealID client icon","realIDIcon"}}) do add(v[1],"toggle",v[2],"Player labels") end
 add("Guild name color","color","guildHex","Player labels");add("RealID color policy","select","realIDMode","Player labels",choices({"custom","class","random"}));add("RealID name color","color","realIDColor","Player labels")
 for _,v in ipairs({{"Realm labels","realmLabels"},{"Realm colors","realmColors"}}) do local field=v[2];rows[#rows+1]={kind="action",label="Edit "..v[1],section="Realm labels",desc="Realm keys are lowercase; colors use six hexadecimal digits.",run=function() self:OpenConfigMap(v[1],c[field],{limit=200}) end} end
 local available=self:IdentityAvailability();rows[#rows+1]={kind="info",label="Identity service availability",section="Player information",desc="RealID: "..(available.realID and "available" or "unavailable on this client/server").."; paced enrichment: "..(available.who and "LibWho loaded" or "load LibWho-2.0; direct Who would replace player results")}
 rows[#rows+1]={kind="action",label="Clear retained player information",section="Player information",desc="Clears local player cache and its saved copy.",run=function() self:HandleSlash("playerinfo clear") end};return rows
end)
end)
