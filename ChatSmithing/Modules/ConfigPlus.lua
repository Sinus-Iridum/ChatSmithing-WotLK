-- Task-specific forms, previews and workflow controls. No executable imports.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS.configGroups[#CS.configGroups+1]={id="workflow",label="Automation"}
local groups={}
for i=#CS.configGroups,1,-1 do
 local group=CS.configGroups[i]
 if group.id=="profiles" or group.id=="system" then groups[group.id]=table.remove(CS.configGroups,i) end
end
CS.configGroups[#CS.configGroups+1]=groups.system
CS.configGroups[#CS.configGroups+1]=groups.profiles
for _,page in ipairs({
 {id="icons",group="appearance",label="Utility icons",desc="Choose a visual style for your buttons, then personalize the Settings icon."},
 {id="categories",group="views",label="Message categories",desc="Receive affects future messages. Set this tab's colors and class names; '-' restores inheritance.",collection="tabs"},
 {id="channels",group="views",label="Joined channels",desc="Receive joined channels and set their color and class-name style for this tab. '-' restores inheritance.",collection="tabs"},
 {id="privacy",group="alerts",label="Whisper access",desc="Optional whisper allow/block rules and a session-only held-message list."},
 {id="spam",group="alerts",label="Junk & repeats",desc="Optional duplicate suppression and a locally trained junk filter."},
 {id="broadcast",group="workflow",label="Timed messages",desc="Create a repeated-message schedule, then explicitly Start it for this session.",collection="broadcast"},
 {id="invites",group="workflow",label="Keyword invitations",desc="Optional keyword invitations, limits, member checks and a waiting queue."},
}) do CS.configPages[#CS.configPages+1]=page end
for _,page in ipairs(CS.configPages) do if page.id=="names" then page.desc="Preview names use level 80, raid group 3 and a star. Inline examples show each option enabled." end end
-- Keep the two native-style selectors beside the tab they configure.
local tabIndex,categoryPage,channelPage
for i=#CS.configPages,1,-1 do
 local p=CS.configPages[i]
 if p.id=="categories" then categoryPage=table.remove(CS.configPages,i)
 elseif p.id=="channels" then channelPage=table.remove(CS.configPages,i) end
end
for i,p in ipairs(CS.configPages) do if p.id=="tabs" then tabIndex=i; break end end
table.insert(CS.configPages,tabIndex+1,categoryPage); table.insert(CS.configPages,tabIndex+2,channelPage)
local function values(list) local out={}; for _,v in ipairs(list) do out[#out+1]=type(v)=="table" and v or {label=v,value=v} end; return out end
local function field(label,kind,target,key,section,desc,choices,lo,hi)
 return {label=label,kind=kind,target=target,key=key,section=section,desc=desc or "",values=choices,min=lo,max=hi,maxLength=key=="name" and 80 or nil,get=function() return target[key] end,set=function(_,v) target[key]=v end}
end
local function option(label,kind,path,section,desc,choices,lo,hi) return {label=label,kind=kind,path=path,section=section,desc=desc or "",values=choices,min=lo,max=hi} end
local function action(label,section,desc,fn) return {label=label,kind="action",section=section,desc=desc,run=fn} end
local function info(label,section,desc) return {label=label,kind="info",section=section,desc=desc} end
local function report(ok,why) CS:ForgeStatus(ok and "Done." or why,not not ok) end
local function privacyList(list,title)
 local lines={}; for _,e in ipairs(list or {}) do lines[#lines+1]="["..(e.time or "").."] "..tostring(e.author)..": "..tostring(e.text).." ("..tostring(e.reason)..")" end
 CS:ShowForgeText(title,#lines>0 and table.concat(lines,"\n") or "No held messages in this session.",true)
end
local extra=CS.ConfigExtraRows
function CS:ConfigExtraRows(page)
 local rows=extra(self,page); local w=self.forge.workflow
 local function add(d) rows[#rows+1]=d; return d end
 if page=="categories" or page=="channels" then
  local id=self.forgeSelection.tabs or self.frameDB.activeTab
  for _,d in ipairs(self:NativeChatGroupRows(id,page=="channels")) do add(d) end
  if self.db.tabs[id] then add(action("Reset category overrides","Reset","Remove only this tab's category/channel overrides, keeping other routing and history.",function() CS:ConfirmConfigAction("Reset category overrides","This tab returns to its inherited category selection, colors and class-name style.",function() local cfg=CS.db.tabs[id]; if not cfg then return end; local r=CS:EnsureTabChatSettings(cfg); for _,key in ipairs({"groupEnabled","groupColors","groupClasses","channelEnabled","channelColors","channelClasses"}) do r[key]={} end; CS:ApplyForgeTabOption(id,"paint"); CS:BuildForgePage() end) end))
  else add(info("No tab selected","Choose a tab","Create a tab on the Tabs page, then choose the messages it should receive here.")) end
 elseif page=="bubbles" then
  add(info("Current bubble controller","Bubble compatibility",self:GetBubbleControllerStatus()))
  add(info("Native bubbles","Bubble compatibility","These options style Blizzard speech bubbles. They do not create chat bubbles when the game has them disabled. CS never changes Prat settings."))
 elseif page=="icons" then
  add({kind="icongallery",label="Icon family",path="appearance.iconFamily",section="Choose a family",fullWidth=true,desc="Click a style card to apply it. Preview buttons do not perform chat actions."})
  add({kind="settingsgallery",label="Settings button icon",path="appearance.settingsGlyph",section="Settings button",fullWidth=true,desc="Choose a separate Settings icon, or let it follow the family. Five new choices: Cog, Wrench, Mixer, Switches and Dial."})
 elseif page=="tabs" then
  local cfg=self.db.tabs[self.forgeSelection.tabs or self.frameDB.activeTab]
  if cfg then
   cfg.visual=cfg.visual or {enabled=false,mode="full",letter="",icon="transcript",family="line",square=false,size=24,count=true,mark=true,customColors=false,text="d7ebff",border="408dcc",idle="0c1926",active="163d59",unread="284e4a"}
   local a=cfg.visual; local s="Tab label and shape"
   add(field("Customize this tab's appearance","toggle",a,"enabled",s,"Off retains the existing label and width behavior."))
   add(field("Label style","select",a,"mode",s,"Full name, short name, one letter, icon, or icon with text.",values({"full","short","letter","icon","icon_text"})))
   add(field("Single letter","text",a,"letter",s,"Empty uses the first character of the full name.")); add(field("Square button","toggle",a,"square",s,"Make this tab a compact square like a utility button."))
   add(field("Square size","number",a,"size",s,"Pixels for letter/icon/square tabs.",nil,20,64))
   add(field("Tab icon","select",a,"icon",s,"Independent icon choice for this tab.",values(self.utilityGlyphs)))
   add(field("Tab icon family","select",a,"family",s,"Independent of the utility-button icon family.",values(self.iconFamilies)))
   add(field("Show unread count","toggle",a,"count",s,"Allow a count on this tab's label/icon.")); add(field("Show match mark","toggle",a,"mark",s,"The global hide-exclamation preference still applies."))
   add(field("Use custom tab colors","toggle",a,"customColors","Tab colors","Off follows the selected theme."))
   for _,pair in ipairs({{"Text","text"},{"Border","border"},{"Idle fill","idle"},{"Selected fill","active"},{"Unread fill","unread"}}) do add(field(pair[1],"color",a,pair[2],"Tab colors")) end
   add(action("Reset this tab's appearance","Tab colors","Return this tab to its original appearance; name, routing and messages remain.",function() cfg.visual=nil; CS:ApplyForgeSettings(); CS:BuildForgePage() end))
  end
 elseif page=="interface" then
  add(option("Pair controls in wide windows","toggle","ui.pairedControls","Form layout","Off uses one readable column. Wide windows can optionally place two controls beside each other."))
  add(option("Item browser","select","ui.collectionMode","Form layout","A compact dropdown gives the editor more room. Side list keeps a searchable item list beside wide forms.",values({{label="Compact dropdown",value="dropdown"},{label="Side list",value="list"}})))
 elseif page=="writing" or page=="dictionaries" then add(info("Editbox support","Where this applies","Suggestions and learned vocabulary can inspect either focused editbox. Automatic correction, capitalization and substitutions run when ChatSmithing sends custom-input text. Blizzard input keeps its native protected-command and Enter handlers."))
 elseif page=="privacy" then
  local o=w.privacy; local section="Whisper access"
  for _,pair in ipairs({{"Enable whisper access controls","enabled"},{"Allow friends","friends"},{"Allow guild members","guild"},{"Allow party and raid members","group"},{"Trust players I whisper first","contact"}}) do add(field(pair[1],"toggle",o,pair[2],section,"Off by default at the master switch. Explicit block-list entries take precedence; GM/DEV messages pass.")) end
  add(action("Edit allowed players",section,"Exact normalized player names. Include a realm for cross-realm names.",function() CS:OpenConfigMap("Allowed whisper senders",o.allow,{mode="boolean",limit=500}) end))
  add(action("Edit blocked players",section,"Explicit blocks override friends/guild/group/contact allowances.",function() CS:OpenConfigMap("Blocked whisper senders",o.deny,{mode="boolean",limit=500}) end))
  add(field("Notify me when held","toggle",o,"notify","Held messages")); add(field("Play held-whisper sound","toggle",o,"sound","Held messages"))
  add(field("Held-message limit","number",o,"limit","Held messages","Session only. Never written to the archive or SavedVariables.",nil,10,500))
  add(info("Counters","Held messages",o.blocked.." held / "..o.accepted.." accepted by access controls."))
  add(action("View held whispers","Held messages","Read messages privately held during this session.",function() privacyList(CS.workflowBlocked,"Held whispers") end))
  add(action("Clear held whispers","Held messages","Remove only the session-held list.",function() CS.workflowBlocked={} end))
  add(field("Reply to blocked senders","toggle",o,"reply","Optional reply","Off by default. One reply per sender within the cooldown; replies do not authorize senders."))
  add(field("Reply text","text",o,"replyText","Optional reply","One message, up to 255 bytes.")); add(field("Reply cooldown","number",o,"replyCooldown","Optional reply","Seconds per sender; 0 allows one reply for each incoming held whisper.",nil,0,3600))
 elseif page=="spam" then
  local o=w.spam; add(field("Suppress repeated messages","toggle",o,"duplicates","Repeated messages","Off by default. The first occurrence passes."))
  add(field("Normalize punctuation and digits","toggle",o,"normalize","Repeated messages","Treat punctuation, whitespace and numeric variations as the same text."))
  add(field("Match across different senders","toggle",o,"crossAuthor","Repeated messages","Off matches repeats from the same author.")); add(field("Repeat window","number",o,"window","Repeated messages","Seconds.",nil,1,600))
  add(field("Events to examine","text",o,"events","Scope","Exact comma-separated CHAT_MSG_ names. Default: public Channel and Yell."))
  add(field("Enable trained junk filter","toggle",o,"enabled","Trained junk filter","Off by default. Learns only from examples you explicitly label here."))
  local threshold=add(field("Junk probability threshold","number",o,"threshold","Trained junk filter","Requires at least three wanted and three junk examples, plus three recognized words.",nil,.5,.999)); threshold.fractional=true; threshold.precision=3
  add(field("Example message","text",self.forgeForm,"spamText","Training","Paste a representative message, then label it. Nothing is sent."))
  add(action("Learn as junk","Training","Add this example to the local classifier.",function() report(CS:TrainSpam(CS.forgeForm.spamText or "",true)) end))
  add(action("Learn as wanted","Training","Teach the classifier legitimate text as well.",function() report(CS:TrainSpam(CS.forgeForm.spamText or "",false)) end))
  add(action("Test example","Training","Compute a score without filtering or sending.",function() local score,why=CS:SpamProbability(CS.forgeForm.spamText or ""); CS:ForgeStatus(score and string.format("Junk probability: %.1f%%",score*100) or why,score~=nil) end))
  add(info("Training counts","Training",o.model.spam.." junk / "..o.model.ham.." wanted examples."))
  add(action("View suppressed messages","Review","Read the most recent 100 suppressed public messages in this session.",function() privacyList(CS.workflowSuppressed,"Suppressed public messages") end))
  add(action("Reset junk training","Review","Remove learned examples; duplicates and other filters stay configured.",function() CS:ConfirmConfigAction("Reset junk training","Remove the local classifier's learned word counts?",function() o.model={spam=0,ham=0,words={}}; CS:BuildForgePage() end) end))
  add(option("Quiet opposing-faction sanctuary chat","toggle","workflow.sanctuary","Sanctuary language","Off by default. Hides opposing main-language Say/Yell in sanctuaries; other zones, speech bubbles and other chat types remain visible."))
 elseif page=="filters" then
  local rule=self.db.filters[self.forgeSelection.filters]
  if rule then for _,spec in ipairs({{"Exact event names","eventsCSV","Comma-separated CHAT_MSG_ event names. Empty uses existing category scope."},{"Exclude text","excludes","Semicolon-separated phrases that prevent a match."},{"Exclude senders","excludeAuthors","Semicolon-separated sender fragments."},{"Exclude channels","excludeChannels","Semicolon-separated channel-name fragments."}}) do add(field(spec[1],"text",rule,spec[2],"Match refinements",spec[3])) end end
 elseif page=="broadcast" then
  local o=w.broadcast; add(field("Enable timed messages","toggle",o,"enabled","Session control","Off by default. Each selected schedule still requires Start after reload/profile changes."))
  add(action("New schedule","Schedules","Create a named schedule. It starts stopped.",function() report(CS:NewBroadcastJob()) end))
  local job; for _,v in ipairs(o.jobs) do if v.id==self.forgeSelection.broadcast then job=v end end
  if job then
   for _,spec in ipairs({{"Name","text","name"},{"Message","text","text"},{"Enabled schedule","toggle","enabled"},{"Channel name or number","text","channel"},{"Send immediately on Start","toggle","immediate"}}) do add(field(spec[1],spec[2],job,spec[3],"Selected schedule",spec[3]=="text" and "One message, 1–255 bytes. Optional {player}, {zone} and {invite} tokens. Editing an active schedule stops it." or "")) end
   add(field("Destination","select",job,"kind","Selected schedule","Channel uses a joined channel name or number.",values({"SAY","YELL","GUILD","OFFICER","PARTY","RAID","CHANNEL"})))
   add(field("Interval in seconds","number",job,"interval","Selected schedule","No catch-up bursts after a stall or loading screen.",nil,5,3600)); add(field("Send limit (0 = until stopped)","number",job,"limit","Selected schedule","Successful sends in this session.",nil,0,10000))
   local state=self.activeBroadcasts and self.activeBroadcasts[job.id]; add(info("Schedule status","Session control",state and ("Running / "..state.sent.." sent"..(state.error and " / paused: "..state.error or "")) or "Stopped"))
   add(action("Start selected schedule","Session control","Start for this session using its chosen delay.",function() report(CS:StartBroadcast(job.id)) end)); add(action("Stop selected schedule","Session control","Stop immediately.",function() CS:StopBroadcast(job.id) end))
   add(action("Delete selected schedule","Schedules","Delete only this schedule.",function() CS:StopBroadcast(job.id); for i,v in ipairs(o.jobs) do if v==job then table.remove(o.jobs,i); break end end; CS.forgeSelection.broadcast=nil end))
  end
  add(action("Stop all schedules","Session control","Stop every running timed message.",function() CS:StopBroadcast() end))
 elseif page=="invites" then
  local o=w.invite
  for _,spec in ipairs({{"Enable keyword invitations","toggle","enabled"},{"Keywords separated by semicolons","text","keywords"},{"Listen to events","text","events"},{"Channel-name restriction","text","channel"},{"Guild members only","toggle","guildOnly"},{"Convert full party to raid","toggle","autoRaid"},{"Queue when group is full","toggle","queue"},{"Automatically process waiting queue","toggle","processQueue"},{"Whisper an invitation reply","toggle","reply"}}) do add(field(spec[1],spec[2],o,spec[3],"Invitation rules","Off at the master switch by default. Keywords match the chosen events; invite/automatic replies use the original client APIs.")) end
  add(field("Keyword matching","select",o,"mode","Invitation rules","Exact, complete word, or contains.",values({"exact","word","contains"})))
  add(field("Maximum group members","number",o,"maxMembers","Limits","Party capacity is five; raid conversion must be enabled to exceed it.",nil,2,40)); add(field("Per-player invite cooldown","number",o,"cooldown","Limits","Seconds.",nil,5,300))
  add(action("Edit invite blacklist","Limits","Exact player names that will not receive invitations.",function() CS:OpenConfigMap("Invitation blacklist",o.blacklist,{mode="boolean",limit=500}) end))
  add(action("Open waiting queue","Waiting queue","Select a queued player to invite or remove.",function() CS:OpenWorkflowInviteQueue() end))
  add(action("Clear waiting queue","Waiting queue","Remove session queue entries; current party/raid members remain.",function() CS.workflowInviteQueue={} end))
  add(action("Queue online friends","Waiting queue","Add online friends. If automatic queue processing is enabled, eligible players receive invitations.",function() CS:ForgeStatus(CS:QueueOnlineInvitations("friends").." entries queued.",true); CS:OpenWorkflowInviteQueue() end))
  add(action("Queue online guild members","Waiting queue","Add online guild members. If automatic queue processing is enabled, eligible players receive invitations.",function() CS:ForgeStatus(CS:QueueOnlineInvitations("guild").." entries queued.",true); CS:OpenWorkflowInviteQueue() end))
 elseif page=="combat" then
  local o=w.combat
  add(info("Native combat feed","Recovery","The native formatter/filter is separate from the legacy feed stall. Recovery resets the client's combat buffer; retained ChatSmithing chat and combat records remain."))
  for _,spec in ipairs({{"Enable combat-feed recovery","enabled"},{"Wait until combat ends","wait"},{"Reset on instance-type transitions","zone"},{"Show recovery status","notify"}}) do add(field(spec[1],"toggle",o,spec[2],"Recovery","Automatic recovery is off by default. It requires player damage activity without combat-log events, and observes a 30-second cooldown.")) end
  add(field("Stall observation seconds","number",o,"delay","Recovery","Wait after damage activity before considering a recovery.",nil,3,30))
  add(action("Repair native combat log now","Recovery","Reset only the native combat buffer. This may interrupt the native log's current scrollback.",function() report(CS:RepairNativeCombatLog("Manual")) end))
  add(info("Feed status","Recovery",self.workflowLastCombat and ("Last received event "..math.floor(GetTime()-self.workflowLastCombat).." seconds ago; "..(self.workflowRepairCount or 0).." recoveries this session.") or "No observed feed event yet; monitoring begins when enabled."))
 elseif page=="blizzard" then
  add(action("Open Blizzard chat settings","Native chat categories","Open the original category, color, joined-channel and class-color controls for the General native chat frame.",function() report(CS:OpenNativeChatSettings(DEFAULT_CHAT_FRAME or ChatFrame1)) end))
 end
 return rows
end
local collection=CS.ConfigCollection
function CS:ConfigCollection(page,...)
 if page.collection=="broadcast" then local items={}; for _,v in ipairs(self.forge.workflow.broadcast.jobs) do items[#items+1]={label=v.name,value=v.id,detail=self.activeBroadcasts and self.activeBroadcasts[v.id] and "Running" or "Stopped"} end; local id=self.forgeSelection.broadcast or (items[1] and items[1].value); self.forgeSelection.broadcast=id; return items,id,function(item) CS.forgeSelection.broadcast=item.value; CS:BuildForgePage() end end
 return collection(self,page,...)
end
local ensure=CS.EnsureConfigSelection
function CS:EnsureConfigSelection(page)
 ensure(self,page)
 if page.collection=="broadcast" then local found=false; for _,job in ipairs(self.forge.workflow.broadcast.jobs) do if job.id==self.forgeSelection.broadcast then found=true end end; if not found then self.forgeSelection.broadcast=self.forge.workflow.broadcast.jobs[1] and self.forge.workflow.broadcast.jobs[1].id end end
end
local descriptors=CS.GetConfigDescriptors
function CS:GetConfigDescriptors(...)
 local list=descriptors(self,...)
 for _,d in ipairs(list) do
  if d.path=="frame.theme" or d.path=="ui.theme" then
   d.values={}; for _,key in ipairs(F.Keys(self.themes)) do d.values[#d.values+1]={label=self.themes[key].name,value=key} end
   local path=d.path
   d.related=path=="frame.theme" and {"appearance.customPalette","appearance.chrome.custom"} or {"ui.accent","ui.chrome.custom"}
   d.changed=function(_,key)
    if path=="frame.theme" then CS.forge.appearance.customPalette=false; CS.forge.appearance.chrome.custom=false
    else local c=CS.themes[key].activeBorder; CS.forge.ui.accent=string.format("%02x%02x%02x",c[1]*255,c[2]*255,c[3]*255); CS.forge.ui.chrome.custom=false end
   end
  end
  if d.label=="Preview formatting" then d.run=function() CS:OpenFormattingPreview() end end
  local labels={['frame.emoteRailMode']={both="Both emote menus",single="ChatSmithing menu only"},['appearance.emoteLayout']={all="Show everything",pages="Category pages"},['appearance.resizeUpdate']={live="Live while dragging",release="Update on release"},['appearance.outline']={['']="None",OUTLINE="Thin outline",THICKOUTLINE="Thick outline"}}
  if labels[d.path] and type(d.values)=="table" then local mapped={}; for _,v in ipairs(d.values) do mapped[#mapped+1]={label=labels[d.path][v.value] or v.label,value=v.value} end; d.values=mapped end
  if d.key=="mode" and d.page=="tabs" then d.values=values({{label="Full name",value="full"},{label="Short name",value="short"},{label="One letter",value="letter"},{label="Icon",value="icon"},{label="Icon and text",value="icon_text"}}) end
 end
 return list
end
for _,spec in ipairs({{"ShowTranscriptViewer","transcriptFrame"},{"ShowStashViewer","stashFrame"},{"ShowForgeJournal","journalFrame"},{"ShowForgeNotification","forgePopup"}}) do
 local method,frameKey=spec[1],spec[2]; local original=CS[method]
 if original then CS[method]=function(self,...) local result=original(self,...); local frame=self[frameKey]; if frame and frame:IsShown() and self.controlFrame and self.controlFrame:IsShown() then self:PresentConfigWindow(frame) end; return result end end
end

function CS:PresentConfigWindow(frame,native)
 if not frame then return end
 if native and not frame._csLayerRestore then
  frame._csLayerRestore={strata=frame:GetFrameStrata(),level=frame:GetFrameLevel()}
  if not frame._csNativeLayerHook then
   frame._csNativeLayerHook=true
   frame:HookScript("OnHide",function(owner) local state=owner._csLayerRestore; if state then owner._csLayerRestore=nil; owner:SetFrameStrata(state.strata); owner:SetFrameLevel(state.level) end end)
  end
 end
 frame:SetFrameStrata("FULLSCREEN_DIALOG"); frame:SetFrameLevel(math.max(50,self.controlFrame and self.controlFrame:GetFrameLevel()+20 or 50)); frame:SetToplevel(true); if frame.Raise then frame:Raise() end
 self:RegisterEscapeMenu(frame)
end
local text=CS.ShowForgeText
function CS:ShowForgeText(...) local result=text(self,...); self:PresentConfigWindow(self.forgeText); return result end
local combat=CS.OpenForgeCombatView
function CS:OpenForgeCombatView(...) local result=combat(self,...); self:PresentConfigWindow(self.forgeCombatView); return result end
local nameExampleOptions={
 ["names.showAlt"]="alt",["names.raidIcons"]="raid",["names.showGroup"]="group",["names.showLevel"]="level",
 ["evolution.identity.mainPosition"]="alt",["evolution.identity.altColor"]="alt",["evolution.identity.altHex"]="alt",
 ["evolution.identity.classText"]="classText",["evolution.identity.raceText"]="raceText",["evolution.identity.classIcon"]="classIcon",
}
function CS:MakeNamePreviewContext(path)
 local function copy(source) local out={};for k,v in pairs(source or {}) do out[k]=v end;return out end
 local identity=self.GetEvolution and self:GetEvolution("identity")
 local preview={name="examplemage",main="Examplemain",names=copy(self.forge.names),identity=copy(identity),info={level=80,group=3,icon=1,class="Mage",classFile="MAGE",race="Human"}}
 local feature=nameExampleOptions[path]
 if feature=="alt" then preview.names.showAlt=true
 elseif feature=="raid" then preview.names.raidIcons=true
 elseif feature=="group" then preview.names.showGroup=true
 elseif feature=="level" then preview.names.showLevel=true
 elseif feature then preview.identity[feature]=true end
 return preview
end
function CS:PlayerNameExample(path)
 if not nameExampleOptions[path] then return end
 if path:match("^evolution%.") and self.IsEvolutionModuleAvailable and not self:IsEvolutionModuleAvailable("Identity") then return end
 return self:FormatPlayerNameExample(self:MakeNamePreviewContext(path))
end
function CS:ConfigSampleText(scenario,nameOption)
 scenario=scenario or self.configPreviewScenario or "guild"
 local specs={guild={"CHAT_MSG_GUILD","The quick brown fox, 123. https://www.twitch.tv/example","Examplemage",""},channel={"CHAT_MSG_CHANNEL","Looking for a group. |cff1eff00|Hitem:6948:0:0:0:0:0:0:0|h[Hearthstone]|h|r","Examplemage","1. General - Dalaran"},whisper={"CHAT_MSG_WHISPER","A whisper sample with player-name formatting.","Examplemage",""},npc={"CHAT_MSG_MONSTER_SAY","The road ahead is dangerous.","Town Guard",""},system={"CHAT_MSG_SYSTEM","A system message in its configured color.","",""}}
 local s=specs[scenario] or specs.guild; local prefix=self:ForgeTimestamp() or ""
 local rgb=ChatTypeInfo and ChatTypeInfo[s[1]:gsub("^CHAT_MSG_","")]; local hex=rgb and string.format("|cff%02x%02x%02x",rgb.r*255,rgb.g*255,rgb.b*255) or "|cffffff00"
 local record={text=prefix..hex..s[2].."|r",rawText=s[2],author=s[3],channelString=s[4],event=s[1],source="event",flags=""}
 local cache=self.classCache; self.classCache=setmetatable({examplemage="MAGE"},{__index=cache or {}}); local built,dirty=self.classCacheBuilt,self.classCacheDirty; self.classCacheBuilt=true; self.classCacheDirty=false
 local previous=self.namePreviewContext;self.namePreviewContext=self:MakeNamePreviewContext(nameOption)
 local ok,result=pcall(self.GetRenderableLine,self,record);self.namePreviewContext=previous; self.classCache=cache; self.classCacheBuilt,self.classCacheDirty=built,dirty
 if not ok then error(result) end; return result
end
function CS:UpdateConfigPreview(path,value)
 if path then self.configPreviewOverrides=self.configPreviewOverrides or {}; self.configPreviewOverrides[path]=value end
 local f=self.controlFrame; if not f or not f.preview or not f.preview:IsShown() then return end
 local a=self.forge.appearance; local o=self.configPreviewOverrides or {}; local sample=f.preview.sample
 local size=F.Clamp(o["appearance.size"] or a.size,4,100); local font=o["appearance.font"] or a.font
 local outline=o["appearance.outline"] or a.outline or ""; local ok,result=pcall(sample.SetFont,sample,font,size,outline)
 if not ok or result==false then sample:SetFont("Fonts\\FRIZQT__.TTF",size,outline) end
 sample:SetJustifyH(o["frame.messageAlign"] or self.frameDB.messageAlign or "LEFT"); sample:SetJustifyV("TOP")
 if sample.SetSpacing then sample:SetSpacing(o["appearance.spacing"] or a.spacing or 0) end
 sample:SetText(self:ConfigSampleText())
 local theme=self:GetTheme(); self:ApplyBackdrop(f.preview,theme.bg,theme.border)
 if not f.preview.modes then
  f.preview.modes={}; local x=12
  for _,id in ipairs({"guild","channel","whisper","npc","system"}) do local which=id; local b=self:ConfigButton(f.preview,F.Capitalize(id),66,22,function() CS.configPreviewScenario=which; CS:UpdateConfigPreview() end); b:SetPoint("TOPLEFT",f.preview,"TOPLEFT",x,-28); f.preview.modes[id]=b; x=x+70 end
 end
 local x,y=12,28; local available=f.preview:GetWidth()-18
 for _,id in ipairs({"guild","channel","whisper","npc","system"}) do local b=f.preview.modes[id]; if x+66>available then x=12;y=y+24 end; b:ClearAllPoints(); b:SetPoint("TOPLEFT",f.preview,"TOPLEFT",x,-y); b._csPersistentSelected=(self.configPreviewScenario or "guild")==id;self:StyleChromeButton(b,false); x=x+70 end
 sample:ClearAllPoints(); sample:SetPoint("TOPLEFT",f.preview,"TOPLEFT",12,-y-28); sample:SetWidth(f.preview:GetWidth()-24)
 local sampleHeight=math.max(36,math.min(180,sample:GetStringHeight()+8)); sample:SetHeight(sampleHeight)
 local height=y+28+sampleHeight+12; local delta=height-f.preview:GetHeight(); f.preview:SetHeight(height)
 if delta~=0 and not self.configBuilding then
  if f.preview._csPinned then
   f.content:ClearAllPoints()
   f.content:SetPoint("TOPLEFT",f.body,"TOPLEFT",f.preview._csPinnedX or 0,(f.preview._csPinnedY or 0)-height-12)
   f.content:SetPoint("BOTTOMRIGHT",f.body,"BOTTOMRIGHT",0,0)
  else
   for _,card in ipairs(f.cards) do if card:IsShown() then local point,parent,relative,x,cy=card:GetPoint(); card:ClearAllPoints(); card:SetPoint(point,parent,relative,x,cy-delta) end end
   f.content.child:SetHeight(math.max(1,f.content.child:GetHeight()+delta))
  end
  f.content:UpdateRange()
 end
 f.preview.title:SetText("Live sample / "..self:ConfigMediaName("font",font).." / "..size.." px")
end
function CS:OpenFormattingPreview()
 if not self.formattingPreview then
  local f=CreateFrame("Frame","ChatSmithing_FormattingPreview",UIParent); self.formattingPreview=f; f:SetWidth(620); f:SetHeight(290); f:SetPoint("CENTER",UIParent,"CENTER",0,0); f:EnableMouse(true); f:SetMovable(true)
  f.title=self:ConfigText(f,"Current chat formatting",14,"title"); f.title:SetPoint("TOPLEFT",f,"TOPLEFT",14,-12); f.title:SetWidth(500); f.title:SetHeight(24)
  f.viewport=self:ForgeScroll(f,590,220); f.viewport:SetPoint("TOPLEFT",f,"TOPLEFT",16,-48); f.viewport:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-12,14)
  f.text=self:ConfigText(f.viewport.child,"",12); f.text:SetPoint("TOPLEFT",f.viewport.child,"TOPLEFT",0,0); f.text:SetWidth(554); f.text:SetJustifyV("TOP")
  local close=self:ConfigButton(f,"X",24,24,function() f:Hide() end); close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-10,-10)
  f:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then f:StartMoving() end end); f:SetScript("OnMouseUp",function() f:StopMovingOrSizing() end)
 end
 local f=self.formattingPreview; local lines={}; for _,id in ipairs({"guild","channel","whisper","npc","system"}) do lines[#lines+1]=self:ConfigSampleText(id) end
 local ok,result=pcall(f.text.SetFont,f.text,self.forge.appearance.font,self.forge.appearance.size,self.forge.appearance.outline)
 if not ok or result==false then f.text:SetFont("Fonts\\FRIZQT__.TTF",self.forge.appearance.size,self.forge.appearance.outline) end
 f.text:SetSpacing(self.forge.appearance.spacing+5); f.text:SetText(table.concat(lines,"\n\n")); f.text:SetHeight(math.max(220,f.text:GetStringHeight()+20)); f.viewport.child:SetHeight(f.text:GetHeight()); f.viewport:UpdateRange(); f.viewport.bar:SetValue(0)
 f:SetScale(math.min(1,(UIParent:GetWidth()-24)/620,(UIParent:GetHeight()-24)/290)); self:ApplyBackdrop(f,self:GetTheme().bg,self:GetTheme().border); f:Show(); self:PresentConfigWindow(f)
end
function CS:OpenWorkflowInviteQueue()
 if not self.workflowQueueUI then
  local f=CreateFrame("Frame","ChatSmithing_InviteQueue",UIParent); self.workflowQueueUI=f; f:SetWidth(440); f:SetHeight(360); f:SetPoint("CENTER",UIParent,"CENTER",0,0); f:EnableMouse(true)
  local title=self:ConfigText(f,"Invitation waiting queue",14,"title"); title:SetPoint("TOPLEFT",f,"TOPLEFT",14,-12); title:SetWidth(350); title:SetHeight(24)
  f.list=self:CreateConfigList(f); f.list:SetPoint("TOPLEFT",f,"TOPLEFT",14,-46); f.list:SetWidth(408); f.list:SetHeight(240)
  f.invite=self:ConfigButton(f,"Invite selected",135,26,function() if f.selected then local ok,err=CS:TryWorkflowInvite(f.selected,true); report(ok,err); if ok then for i,e in ipairs(CS.workflowInviteQueue or {}) do if e.author==f.selected then table.remove(CS.workflowInviteQueue,i); break end end end; CS:OpenWorkflowInviteQueue() end end); f.invite:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",14,14)
  f.remove=self:ConfigButton(f,"Remove selected",135,26,function() for i,e in ipairs(CS.workflowInviteQueue or {}) do if e.author==f.selected then table.remove(CS.workflowInviteQueue,i); break end end; f.selected=nil; CS:OpenWorkflowInviteQueue() end); f.remove:SetPoint("LEFT",f.invite,"RIGHT",8,0)
  local close=self:ConfigButton(f,"X",24,24,function() f:Hide() end); close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-10,-10)
 end
 local f=self.workflowQueueUI; local items={}; for _,e in ipairs(self.workflowInviteQueue or {}) do items[#items+1]={label=e.author,value=e.author} end
 f.list:SetItems(items,f.selected,function(item) f.selected=item.value; CS:OpenWorkflowInviteQueue() end); self:ApplyBackdrop(f,{.025,.035,.05,1},self:GetChromePalette("settings").buttonBorder); f:Show(); self:PresentConfigWindow(f)
end
local create=CS.CreateControlCenter
function CS:CreateControlCenter(...)
 create(self,...); local f=self.controlFrame
 -- Reclaim the old blank header/scope bands without discarding saved geometry.
 f.search:ClearAllPoints(); f.search:SetPoint("TOPLEFT",f,"TOPLEFT",202,-49); f.search:SetPoint("TOPRIGHT",f,"TOPRIGHT",-54,-49)
 f.nav:ClearAllPoints(); f.nav:SetPoint("TOPLEFT",f,"TOPLEFT",12,-51); f.nav:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",12,46); f.nav:SetWidth(178)
 f.pageTitle:ClearAllPoints(); f.pageTitle:SetPoint("TOPLEFT",f,"TOPLEFT",206,-88); f.pageTitle:SetPoint("RIGHT",f,"RIGHT",-24,0)
 f.pageNote:ClearAllPoints(); f.pageNote:SetPoint("TOPLEFT",f,"TOPLEFT",206,-116); f.pageNote:SetPoint("RIGHT",f,"RIGHT",-24,0); f.pageNote:SetHeight(30)
 f.scope:ClearAllPoints(); f.scope:SetPoint("TOPLEFT",f,"TOPLEFT",206,-147); f.scope:SetPoint("RIGHT",f,"RIGHT",-24,0)
 f.body:ClearAllPoints(); f.body:SetPoint("TOPLEFT",f,"TOPLEFT",200,-174); f.body:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-14,46)
end
local applyTheme=CS.ApplyControlTheme
function CS:ApplyControlTheme(...)
 applyTheme(self,...)
 if self.controlFrame and self.controlFrame.preview:IsShown() then local theme=self:GetTheme(); self:ApplyBackdrop(self.controlFrame.preview,theme.bg,theme.border) end
end

local sampleRoles={"config","friends","emote","search","history","copy","up","down"}
local glyphLabels={config="Settings",up="Up",down="Down",top="First line",bottom="Last line",friends="Friend List",emote="Emotes",csemote="CS emotes",search="Search",history="History",copy="Copy",transcript="Transcript",clipboard="Copy Stack",lock="Lock",unlock="Unlock",overflow="More",held="Held whispers",blocked="Blocked",timed="Timed messages",stop="Stop",dnd="Do not disturb",guard="Whisper Guard",archive="Archive",combat="Combat",native="Blizzard chat",invites="Invitations",minimize="Minimize",restore="Restore",bookmarks="Bookmarks",clear="Clear"}
local legacyLabels={config="Cfg",friends="FL",emote=":)",csemote="CS",search="Find",history="H",copy="C",transcript="T",clipboard="CS",lock="L",unlock="U",overflow="...",held="HW",blocked="BW",timed="TM",stop="Stop",dnd="DND",guard="WG",archive="AR",combat="CL",native="B",invites="IN",minimize="Min",restore="R",bookmarks="BM",clear="C"}
function CS:ApplyUtilitySample(button,glyph,family,actualSettings)
 if glyph=="config" then return self:ApplySettingsGlyph(button,actualSettings and self.forge.appearance.settingsGlyph or "family",family) end
 if family~="legacy" then return self:ApplyUtilityGlyph(button,glyph,family) end
 button._csUtilityKey=nil;button._csUtilityGlyph=nil;self:SetButtonIcon(button,nil);self:ClearDrawnIcon(button)
 if glyph=="up" or glyph=="down" or glyph=="top" or glyph=="bottom" then
  local atlas="Interface\\AddOns\\ChatSmithing\\Media\\Icons\\utility2-line.tga";self:SetButtonIcon(button,atlas,3)
  local n=({up=1,down=2,top=3,bottom=4})[glyph];button.icon:SetTexCoord(n/8,(n+1)/8,0,1/8)
 else button.text:SetText(legacyLabels[glyph] or "?") end
end
local function galleryCard(self,parent,width,height)
 local b=self:ConfigButton(parent,"",width,height);b._csChromeSkip=true;b.text:Hide();b.title=self:ConfigText(b,"",12);b.description=self:ConfigText(b,"",11,"muted");b.status=self:ConfigText(b,"",10,"notice")
 b.title:SetPoint("TOPLEFT",b,"TOPLEFT",12,-10);b.title:SetHeight(18)
 b.status:SetPoint("TOPRIGHT",b,"TOPRIGHT",-10,-12);b.status:SetWidth(68);b.status:SetHeight(16);b.status:SetJustifyH("RIGHT")
 b.description:SetPoint("TOPLEFT",b,"TOPLEFT",12,-32);b.description:SetHeight(30);b.buttons={}
 return b
end
local function cardStyle(self,card,selected)
 local palette=self:GetChromePalette("settings");local edge=selected and palette.icon or palette.buttonBorder
 self:ApplyBackdrop(card,selected and {.055,.16,.23,.98} or {.025,.045,.07,.9},{edge[1],edge[2],edge[3],1})
 card.status:SetText(selected and "Selected" or "Select");card.selected=selected
end
local renderRow=CS.RenderForgeRow
function CS:RenderForgeRow(row,d,y,width)
 if row.nameExample then row.nameExample:Hide() end
 if row.iconGallery then row.iconGallery:Hide() end
 if d.kind~="icongallery" and d.kind~="settingsgallery" then
  local height=renderRow(self,row,d,y,width)
  local example=d.path and not row.disabledReason and self:PlayerNameExample(d.path)
  if example then
   if not row.nameExample then row.nameExample=self:ConfigText(row,"",11,"muted") end
   local label=row.nameExample;label:ClearAllPoints();label:SetPoint("TOPLEFT",row,"TOPLEFT",29,-height+4);label:SetWidth(width-34);label:SetHeight(0);label:SetText("Example: "..example)
   local size=math.max(18,label:GetStringHeight());label:SetHeight(size);label:Show();height=height+size+7;row:SetHeight(height-4)
  end
  return height
 end
 for _,part in ipairs({row.label,row.desc,row.button,row.edit,row.slider,row.extra,row.swatch,row.check}) do part:Hide() end
 if row.groupUI then row.groupUI:Hide() end
 row.disabledReason=nil;row.descriptor=d;row:SetWidth(width);row:ClearAllPoints();row:SetPoint("TOPLEFT",row:GetParent(),"TOPLEFT",0,-y)
 local poolKey=d.kind=="icongallery" and "familyGallery" or "settingsGallery"
 if not row[poolKey] then row[poolKey]=CreateFrame("Frame",nil,row);row[poolKey]:SetAllPoints(row);row[poolKey].cards={};row[poolKey].samples={} end
 local gallery=row[poolKey];row.iconGallery=gallery;gallery:Show();local selected=self:ForgeGetOption(d)
 local function apply(value)
  if value==self:ForgeGetOption(d) then return end
  self:ForgeSetOption(d,value)
 end
 if d.kind=="settingsgallery" then
  if gallery.title then gallery.title:Hide();gallery.description:Hide();gallery.expand:Hide() end
  for _,sample in ipairs(gallery.samples) do sample:Hide() end
  local columns=math.max(2,math.floor((width+8)/116));local cardWidth=(width-(columns-1)*8)/columns;local height=78
  for i,choice in ipairs(self.settingsGlyphOptions) do
   local card=gallery.cards[i]
   if not card then card=galleryCard(self,gallery,cardWidth,height);gallery.cards[i]=card end
   card:SetWidth(cardWidth);card:SetHeight(height);card:ClearAllPoints();card:SetPoint("TOPLEFT",gallery,"TOPLEFT",((i-1)%columns)*(cardWidth+8),-math.floor((i-1)/columns)*(height+8));card:Show()
   card.title:SetText(choice.label);card.title:SetWidth(cardWidth-12);card.title:SetHeight(22);card.title:ClearAllPoints();card.title:SetPoint("BOTTOM",card,"BOTTOM",0,5);card.title:SetJustifyH("CENTER");card.description:Hide();card.status:Hide()
   local sample=card.buttons[1]
   if not sample then sample=self:ConfigButton(card,"",28,24);sample:EnableMouse(false);card.buttons[1]=sample end
   sample:ClearAllPoints();sample:SetPoint("TOP",card,"TOP",0,-10);self:ApplySettingsGlyph(sample,choice.value);sample:Show()
   cardStyle(self,card,selected==choice.value);card.status:Hide();card.title:SetText((selected==choice.value and "|cff7edbb4" or "")..choice.label..(selected==choice.value and "|r" or ""))
   local id=choice.value;card:SetScript("OnClick",function() apply(id) end)
   card._csGalleryTitle=choice.label;card._csGalleryDescription=choice.desc or ("Use "..choice.label.." for the Settings button, independently of the utility family.")
   if not card._csGalleryTip then card._csGalleryTip=true;card:HookScript("OnEnter",function(owner) ControlTooltip:SetOwner(owner,"ANCHOR_RIGHT");ControlTooltip:SetText(owner._csGalleryTitle);ControlTooltip:AddLine(owner._csGalleryDescription,.8,.87,.94,true);ControlTooltip:Show() end);card:HookScript("OnLeave",function() ControlTooltip:Hide() end) end
  end
  for i=#self.settingsGlyphOptions+1,#gallery.cards do gallery.cards[i]:Hide() end
  local total=math.ceil(#self.settingsGlyphOptions/columns)*(height+8);row:SetHeight(total);row:Show();return total+4
 end
 local info=self.iconFamilyInfo[selected] or self.iconFamilyInfo.legacy
 if not gallery.title then
  gallery.title=self:ConfigText(gallery,"",13,"title");gallery.description=self:ConfigText(gallery,"",11,"muted")
  gallery.expand=self:ConfigButton(gallery,"",156,24,function() CS.iconPreviewExpanded=not CS.iconPreviewExpanded;CS:BuildForgePage() end)
 end
 gallery.title:Show();gallery.description:Show();gallery.expand:Show()
 gallery.title:ClearAllPoints();gallery.title:SetPoint("TOPLEFT",gallery,"TOPLEFT",2,-2);gallery.title:SetWidth(math.max(100,width-165));gallery.title:SetHeight(20);gallery.title:SetText("Active: "..info.name)
 gallery.description:ClearAllPoints();gallery.description:SetPoint("TOPLEFT",gallery,"TOPLEFT",2,-29);gallery.description:SetWidth(width-4);gallery.description:SetHeight(32);gallery.description:SetText("Click a card to apply its style. Samples preview artwork only.")
 gallery.expand:ClearAllPoints();gallery.expand:SetPoint("TOPRIGHT",gallery,"TOPRIGHT",-2,0);gallery.expand.text:SetText(self.iconPreviewExpanded and "Compact preview" or "Preview all 30 icons")
 local roles=sampleRoles
 if self.iconPreviewExpanded then roles={};for i=1,30 do roles[i]=self.utilityGlyphs[i] end end
 local cells=math.max(1,math.floor(width/64));local sampleHeight=self.iconPreviewExpanded and 58 or 40
 for i,role in ipairs(roles) do
  local b=gallery.samples[i]
  if not b then b=self:ConfigButton(gallery,"",30,28);b.caption=self:ConfigText(b,"",9,"muted");b.caption:SetPoint("TOP",b,"BOTTOM",0,-2);b.caption:SetWidth(62);b.caption:SetHeight(24);b.caption:SetJustifyH("CENTER");gallery.samples[i]=b end
  b:ClearAllPoints();b:SetPoint("TOPLEFT",gallery,"TOPLEFT",(i-1)%cells*64+14,-62-math.floor((i-1)/cells)*sampleHeight);b:Show();self:ApplyUtilitySample(b,role,selected,true)
  if self.iconPreviewExpanded then b.caption:SetText(glyphLabels[role]);b.caption:Show() else b.caption:Hide() end
  self:SetSimpleTooltip(b,"Preview: "..glyphLabels[role],"Artwork sample. This button does not run the chat action.")
 end
 for i=#roles+1,#gallery.samples do gallery.samples[i]:Hide() end
 local top=62+math.ceil(#roles/cells)*sampleHeight+12
 local families={"legacy"};for _,id in ipairs(self.iconFamilies) do families[#families+1]=id end
 local columns=width>=750 and 3 or width>=500 and 2 or 1
 local cardWidth=(width-(columns-1)*10)/columns;local cardHeight=108
 for i,family in ipairs(families) do
  local card=gallery.cards[i];local meta=self.iconFamilyInfo[family]
  if not card then card=galleryCard(self,gallery,cardWidth,cardHeight);gallery.cards[i]=card end
  card:ClearAllPoints();card:SetPoint("TOPLEFT",gallery,"TOPLEFT",(i-1)%columns*(cardWidth+10),-top-math.floor((i-1)/columns)*(cardHeight+10));card:SetWidth(cardWidth);card:SetHeight(cardHeight);card:Show()
  card.title:SetText(meta.name);card.title:SetWidth(cardWidth-92);card.description:SetText(meta.desc);card.description:SetWidth(cardWidth-24);card.description:Show();card.status:Show()
  for n,role in ipairs(sampleRoles) do
   local b=card.buttons[n];if not b then b=self:ConfigButton(card,"",22,22);b:EnableMouse(false);card.buttons[n]=b end
   local step=math.min(25,(cardWidth-24)/8);local size=math.min(22,math.max(14,step-2))
   b:SetWidth(size);b:SetHeight(size);b:ClearAllPoints();b:SetPoint("TOPLEFT",card,"TOPLEFT",12+(n-1)*step,-72);b:Show();self:ApplyUtilitySample(b,role,family,false)
  end
  cardStyle(self,card,selected==family);local id=family;card:SetScript("OnClick",function() apply(id) end)
 end
 for i=#families+1,#gallery.cards do gallery.cards[i]:Hide() end
 local total=top+math.ceil(#families/columns)*(cardHeight+10);row:SetHeight(total);row:Show();return total+4
end
