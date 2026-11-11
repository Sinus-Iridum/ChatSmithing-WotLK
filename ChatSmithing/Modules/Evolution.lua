-- Shared extension contracts for the workspace update; original Lua 5.1 client.
local CS,F=ChatSmithing,ChatSmithing.Forge
local E={defaults={},validators={},rows={},initializers={},appliers={},commands={},pages={},resolved=setmetatable({},{__mode="k"}),loaders={},order={},loadedModules={},rowModules={},lexicons={}}
CS.Evolution=E
E.modules={"Containers","ViewStyles","InputPlus","Lexicon","InlineWriting","Identity","FormattingPlus","RuleOutputs","NativeMemory","NativeControls","CombatEngine","InteropPlus","NPCDialogue","TabAttention","Bookmarks"}
E.dependencies={ViewStyles={"Containers"},InlineWriting={"Lexicon"},FormattingPlus={"Identity"},RuleOutputs={"FormattingPlus"},CombatEngine={"Containers"}}
E.defaultOff={Lexicon=true,InlineWriting=true,CombatEngine=true,NPCDialogue=true,NativeControls=true}
E.pageModules={npcdialogue="NPCDialogue",bookmarks="Bookmarks"}
E.moduleInfo={
 Bookmarks={label="Message bookmarks and notes",pages={"bookmarks"},desc="Explicit saved message copies, personal notes and searchable bookmark management."},
 TabAttention={label="Tab sounds and frame blinking",pages={"tabs","notifications","filters"},desc="Optional per-tab sounds and CS-frame blinking for selected tabs, senders, mentions and rules."},
 NPCDialogue={label="NPC dialogue",pages={"npcdialogue"},desc="Optional speaker/line mutes, timed NPC snoozes and bounded repeat suppression for CS chat."},
 Containers={label="Split workspace",pages={"panes","tabs"},desc="Nested splits, containers and dragging tabs between panes."},
 ViewStyles={label="Detailed view styles",pages={"fonts","window","tabs","panes","bubbles"},desc="Independent pane/tab fonts, alert styles and advanced view settings."},
 InputPlus={label="Advanced input",pages={"input","commands"},desc="Expanded input layout, tokens, mention completion and draft assistance."},
 Lexicon={label="Full spelling dictionaries",pages={"writing","dictionaries"},desc="Hunspell resources, incremental indexes and advanced dictionary tools. Personal corrections and starter dictionaries remain in core."},
 InlineWriting={label="Inline spelling",pages={"writing"},desc="Colored spelling marks and right-click suggestions in the editbox."},
 Identity={label="Advanced player details",pages={"names"},desc="Alt/main discovery, persistent identity data and advanced name details."},
 FormattingPlus={label="Advanced copy and link formatting",pages={"timestamps","formatting","history","journal"},desc="Additional clock formats, link details and copy formatting."},
 RuleOutputs={label="Advanced rule outputs",pages={"filters","notifications","sounds"},desc="Rule destinations, popup animations and additional notification routing."},
 NativeMemory={label="Detailed CS history",pages={"history","sent","tabs"},desc="CS scrollback expiry, per-tab retention and sent-message history limits."},
 NativeControls={label="Blizzard chat controls and snapshots",pages={"blizzard","history","profiles"},desc="Optional Blizzard button/tab styling, native command history, copy buttons and explicit native-window snapshots. Independent of CS history."},
 CombatEngine={label="Detailed combat view",pages={"combat","tabs"},desc="Combat presets, source/type filters and additional combat panes."},
 InteropPlus={label="Advanced add-on integrations",pages={"blizzard"},desc="Additional broker, compatibility and integration options."},
}
-- Retained-heap differences measured in fresh reference Lua 5.1 sessions,
-- with/without each module, English index ready, after a full collection.
-- Rounded estimates include dependents and overlap; they are not additive or
-- live per-module attribution (which the client API does not provide).
E.moduleCosts={
 Bookmarks={kib=48,impact="RAM grows with the message snapshots and notes you explicitly save. Collections are unlimited by default; an optional capacity stops new saves without deleting old bookmarks. Ordinary traffic is only copied when you save a bookmark."},
 CombatEngine={kib=160,impact="Active combat adds retained events and formatted tab messages up to your combat limits. Busy fights increase processing work; lower retention reduces RAM."},
 Containers={kib=304,impact="Each additional pane creates chat controls and renders another view. More simultaneous panes increase drawing and layout work. This estimate includes Detailed view styles and Detailed combat view."},
 FormattingPlus={kib=80,impact="Extra formatting runs when displaying or copying messages. This estimate includes Advanced rule outputs."},
 Identity={kib=128,impact="Additional player details and saved alt/main lists use RAM as you discover or save identities. This estimate includes Advanced copy/link formatting and Advanced rule outputs."},
 InlineWriting={kib=80,impact="Keeps spelling markers and suggestion state for editboxes. Checking happens after typing pauses; suggestions also use the Full spelling dictionaries module."},
 InputPlus={kib=96,impact="Keeps extra draft and completion controls. Input work depends on your draft length and enabled helpers."},
 InteropPlus={kib=32,impact="Additional integration settings and compatibility hooks. Active work depends on the other addons you use."},
 Lexicon={kib=14832,impact="The packaged full English and Portuguese spelling resources account for most optional startup RAM. One language index and bounded suggestion caches add spelling work while typing. This estimate includes Inline spelling; personal corrections and starter word lists remain in core when disabled."},
 NPCDialogue={kib=64,impact="At most 100 mute rules and 256 repeat keys. Timed snoozes use expiry timestamps, so adding NPCs does not create a timer for each NPC."},
 NativeMemory={kib=16,impact="CS per-tab retention and sent-history policies. Retained messages add RAM up to the limits you choose. Independent of Blizzard chat styling and snapshots."},
 NativeControls={kib=32,impact="Optional native controls, command history and saved native-window snapshots. Does not enable or disable CS history."},
 RuleOutputs={kib=48,impact="Additional rule destinations and notification frames. More active rules add work per message; notification animation runs while a popup is visible."},
 TabAttention={kib=16,impact="Small per-tab policies and notification state. Optional frame animation runs during alerts; sounds and blinking are off until configured."},
 ViewStyles={kib=80,impact="Additional font and view controls. More panes and customized tab styles add layout and drawing work; shared chat records remain shared."},
}
function CS:GetEvolutionModuleCost(name)
 local c=E.moduleCosts[name];if not c then return end
 local amount=c.kib>=1024 and string.format("~%.1f MiB",c.kib/1024) or ("~"..c.kib.." KiB")
 local level=c.kib>=1024 and "High" or c.kib>=256 and "Moderate" or "Low"
 return amount,level,c.impact,c.kib
end
function CS:IsEvolutionModuleRequested(name,seen)
 local disabled=type(ChatSmithingDB)=="table" and ChatSmithingDB.disabledEvolutionModules
 if type(disabled)=="table" and disabled[name]==true then return false end
 seen=seen or {};if seen[name] then return false end;seen[name]=true
 for _,dependency in ipairs(E.dependencies[name] or {}) do if not self:IsEvolutionModuleRequested(dependency,seen) then return false end end
 seen[name]=nil;return true
end
function CS:IsEvolutionModuleAvailable(name)
 if E.started then return E.loadedModules[name]==true end
 return self:IsEvolutionModuleRequested(name)
end
function CS:RegisterEvolutionLoader(name,fn)
 assert(E.moduleInfo[name] and not E.loaders[name],"Invalid or duplicate optional module")
 E.loaders[name]=fn; E.order[#E.order+1]=name
end
-- SavedVariables become available after the TOC files run. Queue the compact
-- resource closures now; retain them only if their owner is loaded at startup.
function CS:RegisterLexiconResource(id,meta,loader)
 if E.lexicons then E.lexicons[#E.lexicons+1]={id=id,meta=meta,load=loader} end
end
function CS:InitializeEvolutionModulePolicy()
 if type(ChatSmithingDB)~="table" then ChatSmithingDB={} end
 if ChatSmithingDB.moduleDefaultsVersion==1 then return end
 -- Any existing saved configuration keeps the previous implicit-on policy.
 -- Explicit true/false choices always win, including for a fresh database.
 local existing=next(ChatSmithingDB)~=nil
 local disabled=ChatSmithingDB.disabledEvolutionModules
 if type(disabled)~="table" then disabled={};ChatSmithingDB.disabledEvolutionModules=disabled end
 if existing and disabled.NativeControls==nil then disabled.NativeControls=disabled.NativeMemory==true end
 for _,name in ipairs(E.modules) do
  if disabled[name]==nil then disabled[name]=not existing and E.defaultOff[name]==true or false end
 end
 ChatSmithingDB.moduleDefaultsVersion=1
end
function CS:LoadEvolutionModules()
 if E.started or E.starting then return end
 self:InitializeEvolutionModulePolicy()
 E.starting=true
 for _,name in ipairs(E.order) do
  if self:IsEvolutionModuleRequested(name) then
   E.loading=name; E.loaders[name](); E.loadedModules[name]=true
   if name=="Lexicon" then for _,r in ipairs(E.lexicons) do self:RegisterLexiconResource(r.id,r.meta,r.load) end end
  end
  E.loaders[name]=nil
 end
 E.loading=nil; E.lexicons=nil; E.loaders=nil; E.order=nil
 E.starting=nil; E.started=true
end
function CS:EvolutionModuleReason(name)
 local info=E.moduleInfo[name]; if not info then return nil end
 local disabled=ChatSmithingDB and ChatSmithingDB.disabledEvolutionModules; if type(disabled)~="table" then disabled={} end
 if disabled[name] then
  if E.loadedModules[name] then return "Disable requested; "..info.label.." remains loaded until Reload UI. Change the selection in Integration & settings > Blizzard & add-ons > Feature modules." end
  return info.label.." is disabled. Open Integration & settings > Blizzard & add-ons > Feature modules, enable it and Reload UI."
 end
 for _,dependency in ipairs(E.dependencies[name] or {}) do
  if not self:IsEvolutionModuleRequested(dependency) then return info.label.." requires "..E.moduleInfo[dependency].label..". Enable the required module under Integration & settings > Blizzard & add-ons > Feature modules, then Reload UI." end
 end
 if E.started and not E.loadedModules[name] then return info.label.." is enabled for the next reload. Reload UI to load it." end
end
function CS:SetEvolutionModuleEnabled(name,enabled,dependencies)
 if not E.moduleInfo[name] then return nil,"Unknown feature module" end
 if type(ChatSmithingDB.disabledEvolutionModules)~="table" then ChatSmithingDB.disabledEvolutionModules={} end
 ChatSmithingDB.disabledEvolutionModules[name]=not enabled
 if enabled and dependencies then for _,dependency in ipairs(E.dependencies[name] or {}) do self:SetEvolutionModuleEnabled(dependency,true,true) end end
 self:ForgeStatus("Reload UI to apply feature-module changes. Settings are retained.",true)
 return true
end
function CS:GetConfigPageModuleReason(id)
 local name=E.pageModules[id]
 if name and not self:IsEvolutionModuleAvailable(name) then return self:EvolutionModuleReason(name),name end
end
CS.defaults.profiles.Default.forge.evolution={}
function CS:RegisterEvolution(name,defaults,validator)
 assert(type(name)=="string" and not E.defaults[name],"Duplicate evolution feature")
 E.defaults[name]=F.Copy(defaults);CS.defaults.profiles.Default.forge.evolution[name]=F.Copy(defaults)
 if validator then E.validators[#E.validators+1]=function(p) return validator(p.forge.evolution[name],p) end end
end
function CS:GetEvolution(name)
 if not self.forge then return E.defaults[name] end
 self.forge.evolution=self.forge.evolution or {};local cfg=self.forge.evolution[name]
 if type(cfg)~="table" then cfg=F.Copy(E.defaults[name] or {});self.forge.evolution[name]=cfg end
 if not E.resolved[cfg] then F.Merge(cfg,E.defaults[name] or {});E.resolved[cfg]=true end
 return cfg
end
function CS:RegisterEvolutionRows(fn) E.rows[#E.rows+1]=fn; E.rowModules[fn]=E.loading end
function CS:RegisterEvolutionInitializer(fn) E.initializers[#E.initializers+1]=fn end
-- Install after optional render wrappers have loaded, so diagnostic literals
-- are not treated as player names, URLs, timestamps or per-tab color overrides.
CS:RegisterEvolutionInitializer(function(self)
 local render=self.GetRenderableLine
 self.GetRenderableLine=function(owner,record,...)
  if type(record)=="table" and record.diagnostic then return record.text end
  return render(owner,record,...)
 end
end)
function CS:RegisterEvolutionApply(fn) E.appliers[#E.appliers+1]=fn end
function CS:RegisterEvolutionValidator(fn) E.validators[#E.validators+1]=fn end
function CS:RegisterEvolutionCommand(name,fn,help) E.commands[name]={run=fn,help=help or ""} end
function CS:RegisterEvolutionPage(page)
 assert(not E.pages[page.id]);E.pages[page.id]=page;self.configPages[#self.configPages+1]=page
end
local page=CS.ConfigPage
function CS:ConfigPage(id) return E.pages[id] or page(self,id) end
local initdb=CS.InitDatabase
function CS:InitDatabase(...)
 self:LoadEvolutionModules()
 local result=initdb(self,...);self.forge.evolution=type(self.forge.evolution)=="table" and self.forge.evolution or {}
 F.Merge(self.forge.evolution,E.defaults);return result
end
local extra=CS.ConfigExtraRows
function CS:ConfigExtraRows(id)
 local rows=extra(self,id)
 for _,fn in ipairs(E.rows) do for _,d in ipairs(fn(self,id) or {}) do d.module=d.module or E.rowModules[fn]; rows[#rows+1]=d end end
 for _,name in ipairs(E.modules) do
  if E.started and not E.loadedModules[name] then
   local info=E.moduleInfo[name]
   for _,pageId in ipairs(info.pages) do if id==pageId then
    rows[#rows+1]={kind="info",label=info.label.." (not loaded)",section=info.label,module=name,desc=info.desc.." "..(self:EvolutionModuleReason(name) or "This module is not loaded.")}
    local module=name
    if self:IsEvolutionModuleRequested(module) then
     rows[#rows+1]={kind="action",label="Reload UI to load "..info.label,section=info.label,desc="This module is enabled for the next reload. Existing settings are retained.",run=function() if ReloadUI then ReloadUI() end end}
    else
     rows[#rows+1]={kind="action",label="Enable "..info.label,section=info.label,desc="Enable this module and its required modules. Then use Reload UI on this page to load them. Existing settings are retained.",run=function() self:SetEvolutionModuleEnabled(module,true,true);self:BuildForgePage() end}
    end
   end end
  end
 end
 return rows
end
local function safe(value,depth,seen)
 local kind=type(value)
 if kind=="number" then return value==value and value~=math.huge and value~=-math.huge end
 if kind=="string" then return #value<=1000000 end
 if kind=="boolean" or kind=="nil" then return true end
 if kind~="table" or depth>16 or getmetatable(value) or seen[value] then return false end
 seen[value]=true;local n=0
 for k,v in pairs(value) do n=n+1;if n>10000 or (type(k)~="string" and type(k)~="number") or not safe(k,depth+1,seen) or not safe(v,depth+1,seen) then return false end end
 seen[value]=nil;return true
end
local validate=CS.ValidateProfile
local function shape(value,defaults)
 if type(value)~="table" then return false end
 for key,default in pairs(defaults) do
  if type(default)=="table" then if not shape(value[key],default) then return false end
  elseif type(value[key])~=type(default) then return false end
 end;return true
end
function CS:ValidateProfile(data)
 self:LoadEvolutionModules()
 local p,err=validate(self,data);if not p then return nil,err end
 if not safe(p.forge.evolution or {},0,{}) then return nil,"Invalid advanced workspace data" end
 p.forge.evolution=F.Merge(p.forge.evolution or {},E.defaults)
 if not shape(p.forge.evolution,E.defaults) then return nil,"Invalid advanced setting type" end
 for _,fn in ipairs(E.validators) do local ok,why=fn(p);if not ok then return nil,why or "Invalid advanced workspace setting" end end
 return p
end
local initialize=CS.Initialize
function CS:Initialize(...)
 self:LoadEvolutionModules()
 local result=initialize(self,...)
 if not self.evolutionInitialized then self.evolutionInitialized=true;for _,fn in ipairs(E.initializers) do fn(self) end end
 return result
end
local apply=CS.ApplyForgeSettings
function CS:ApplyForgeSettings(...)
 local result=apply(self,...);for _,fn in ipairs(E.appliers) do fn(self) end;return result
end
local slash=CS.HandleSlash
function CS:HandleSlash(text)
 local command,args=tostring(text or ""):match("^%s*(%S+)%s*(.-)%s*$");local action=command and E.commands[command:lower()]
 if action then return action.run(self,args or "") end
 return slash(self,text)
end
function CS:EvolutionNumber(value,lo,hi) return type(value)=="number" and value==value and value>=lo and value<=hi end
function CS:EvolutionChoice(value,choices) for _,v in ipairs(choices) do if value==v then return true end end;return false end
function CS:EvolutionRow(label,kind,path,section,desc,lo,hi)
 return {label=label,kind=kind,path=path,section=section,desc=desc or "",min=lo,max=hi}
end
CS:RegisterEvolutionRows(function(self,id)
 if id~="blizzard" then return {} end
 local ranked={};for _,name in ipairs(E.modules) do ranked[#ranked+1]=name end;table.sort(ranked,function(a,b) return E.moduleCosts[a].kib>E.moduleCosts[b].kib end)
 local largest={};for i=1,3 do local name=ranked[i];largest[#largest+1]=E.moduleInfo[name].label.." ("..self:GetEvolutionModuleCost(name)..")" end
 local rows={{kind="info",label="Optional feature modules",section="Feature modules",desc="Account-wide. New installations start without full dictionaries/inline spelling, detailed combat, NPC dialogue and Blizzard controls. Existing users keep their choices. Disable unused modules and Reload UI to release their runtime functions, caches and resource data. Pages stay visible with activation help; settings are retained. Core chat, archive, profiles and personal corrections remain available."},
  {kind="info",label="Estimated module memory",section="Feature modules",desc="Largest estimated startup costs: "..table.concat(largest,"; ")..". These are rounded reference Lua estimates after cleanup, with English spelling ready and no personal history. They are not measurements of this game session. Your legacy client, saved data and active features change the result. Estimates include dependent modules, overlap and must not be added together. RAM size is separate from CPU/FPS impact. Core archive/history and other account data are outside these figures."}}
 for _,name in ipairs(E.modules) do local module=name
  local info=E.moduleInfo[module]; local requested=self:IsEvolutionModuleRequested(module);local active=E.loadedModules[module]==true
  local state=active and "Loaded this session." or "Not loaded this session."
  if requested~=active then state=state.." Reload UI to apply the pending change." end
  local amount,level,impact=self:GetEvolutionModuleCost(module)
  rows[#rows+1]={label="Enable "..module,displayLabel=info.label.." / "..amount,kind="toggle",section="Feature modules",noApply=true,
   get=function() local disabled=ChatSmithingDB.disabledEvolutionModules;return type(disabled)~="table" or disabled[module]~=true end,
   set=function(_,enabled) self:SetEvolutionModuleEnabled(module,enabled,enabled) end,
   desc="New-install default: "..(E.defaultOff[module] and "off. " or "on. ").."Estimated startup RAM: "..level.." ("..amount.."). "..impact.." "..state.." "..(self:EvolutionModuleReason(module) or "")}
 end
 rows[#rows+1]={kind="action",label="Show session memory report",section="Feature modules",desc="Read current addon memory, dictionaries and retained chat/archive counts. No automatic cleanup or background polling.",run=function() self:ShowForgeText("Memory report",self:GetSessionMemoryReport(),true) end}
 rows[#rows+1]={kind="action",label="Clean unused Lua memory and measure",section="Feature modules",desc="One manual full Lua garbage collection for the UI, followed by a before/after reading. May briefly pause the game. Does not clear retained chat, archives or settings.",run=function() self:ShowForgeText("Memory after cleanup",self:GetSessionMemoryReport(true),true) end}
 rows[#rows+1]={kind="action",label="Reload UI for module changes",section="Feature modules",desc="Reload the interface to apply account-wide feature-module changes.",run=function() if ReloadUI then ReloadUI() end end}
 return rows
end)

CS:RegisterEvolutionCommand("modules",function(self,args)
 local op,value=tostring(args or ""):match("^(%S*)%s*(.-)$");op=op:lower()
 if op=="" or op=="list" or op=="status" then
  for _,name in ipairs(E.modules) do
   local active=E.loadedModules[name]==true;local requested=self:IsEvolutionModuleRequested(name)
   self:Print(name.." / "..E.moduleInfo[name].label..": "..(active and "loaded" or "not loaded")..(active~=requested and " (change pending; /reload)" or ""))
  end;return true
 end
 if op=="enable" or op=="disable" then
  for _,name in ipairs(E.modules) do if name:lower()==value:lower() then return self:SetEvolutionModuleEnabled(name,op=="enable",true) end end
 end
 self:Print("/cs modules list; /cs modules enable|disable <module name>. Changes need /reload. Module names are listed by /cs modules list.")
end,"/cs modules list|enable|disable <module name>: inspect optional modules; changes need /reload")

-- Native key-binding names are available even when InputPlus is disabled.
BINDING_NAME_CHATSMITHING_SAY='Say'
BINDING_NAME_CHATSMITHING_YELL='Yell'
BINDING_NAME_CHATSMITHING_GUILD='Guild'
BINDING_NAME_CHATSMITHING_OFFICER='Officer'
BINDING_NAME_CHATSMITHING_PARTY='Party'
BINDING_NAME_CHATSMITHING_RAID='Raid'
BINDING_NAME_CHATSMITHING_RAIDWARNING='Raid warning'
BINDING_NAME_CHATSMITHING_BATTLEGROUND='Battleground'
BINDING_NAME_CHATSMITHING_WHISPER='Whisper draft'
BINDING_NAME_CHATSMITHING_SMART='Smart group'
BINDING_NAME_CHATSMITHING_TELLTARGET='Whisper target'
BINDING_NAME_CHATSMITHING_SCROLLTOP='Scroll to first'
BINDING_NAME_CHATSMITHING_SCROLLBOTTOM='Scroll to latest'
BINDING_NAME_CHATSMITHING_CHANNEL1="Chat channel 1"
BINDING_NAME_CHATSMITHING_CHANNEL2="Chat channel 2"
BINDING_NAME_CHATSMITHING_CHANNEL3="Chat channel 3"
BINDING_NAME_CHATSMITHING_CHANNEL4="Chat channel 4"
BINDING_NAME_CHATSMITHING_CHANNEL5="Chat channel 5"
BINDING_NAME_CHATSMITHING_CHANNEL6="Chat channel 6"
BINDING_NAME_CHATSMITHING_CHANNEL7="Chat channel 7"
BINDING_NAME_CHATSMITHING_CHANNEL8="Chat channel 8"
BINDING_NAME_CHATSMITHING_CHANNEL9="Chat channel 9"
