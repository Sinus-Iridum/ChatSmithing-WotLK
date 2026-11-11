-- User-invoked toolbar actions and data-only slash tools. No macro execution.
local CS,F=ChatSmithing,ChatSmithing.Forge
local ControlTooltip=CS:GetUITooltip()
CS.defaults.profiles.Default.forge.ui.buttonTooltips=true
local function memoryCount(map) local n=0;for _ in pairs(map or {}) do n=n+1 end;return n end

local controlHelp={
 config={"Settings","Configure chat appearance, tabs, writing, filters, automation and profiles.","Open ChatSmithing settings."},
 ["header:friends"]={"Friend List","Open the game's social panel and see your online friends.","Open Friend List."},
 ["header:lock"]={"Lock window","Lock or unlock moving and resizing the chat window.","Toggle the window lock."},
 ["header:clear"]={"Clear chat","Blank the selected chat tab. Scrollback & saving controls whether Clear also erases Transcript history or Blizzard displays.","Clear this tab. Ctrl+Shift+click clears all CS tabs."},
 ["header:history"]={"Latest sent messages","Browse and reuse messages you personally sent.","Open sent-message history."},
 ["header:clipboard"]={"Copy Stack","Keep reusable copied text separately from your sent-message history.","Open Copy Stack."},
 ["header:transcript"]={"Transcript","Read or copy retained chat, with a selector for individual chat tabs.","Open Transcript."},
 ["header:search"]={"Search chat","Find text in the current tab and move between matching messages.","Open chat search."},
 ["rail:up"]={"Scroll up","Read earlier messages in this chat.","Scroll upward."},
 ["rail:down"]={"Scroll down","Read more recent messages in this chat.","Scroll downward."},
 ["rail:top"]={"Oldest messages","Move to the beginning of retained chat.","Jump to the top."},
 ["rail:bottom"]={"Latest messages","Return to the newest messages in this chat.","Jump to the bottom."},
 ["rail:emote"]={"Emote menu","Find and use ChatSmithing's searchable emote shortcuts.","Open or close the emote menu."},
 ["rail:blizzemote"]={"Blizzard chat menu","Open the game's chat and emote menus.","Open the Blizzard menu."},
}
local actionHelp={
 heldwhispers={"Held whispers","Review whispers held by the whisper guard or your reply policy during this session.","Open held messages."},
 blockedsenders={"Keyword-blocked senders","Review people blocked after a configured keyword matched their whisper, and unblock them.","Open the sender list."},
 timedmessages={"Timed messages","Create, edit and start scheduled chat messages.","Open timed-message settings."},
 stoptimed={"Stop timed messages","Stop every running timed-message schedule. Saved schedules remain available to restart.","Stop all schedules now."},
 dnd={"Do not disturb","Use your Auto reply & DND messages, trusted-sender exceptions and reply cooldown. The Hold incoming whispers setting controls whether those whispers are also hidden.","Toggle manual CS do-not-disturb replies. Right-click opens its settings."},
 whisperguard={"Whisper guard","Hold whispers according to your stranger and keyword guards, keeping your trusted-sender exceptions and optional replies.","Pause or restore the guard. Right-click opens its settings."},
 archive={"Chat archive","Browse retained chat logs by character and category. Archive retention is separate from live chat scrollback.","Open the archive viewer."},
 combatview={"Combat view","Open the dedicated view of Blizzard-formatted combat output and its native filters.","Open the combat view."},
 nativechat={"Native chat settings","Configure Blizzard's message categories, joined channels and combat filters.","Open the native chat settings."},
 invitequeue={"Invitation queue","Review invitations waiting for the configured invitation rules or group conditions.","Open the invitation queue."},
 minimizechat={"Minimize chat","Hide the CS workspace while capture and automation continue. Restore it with the small movable button or /cs restore.","Minimize the workspace. Active Blizzard typing finishes first; Escape closes that input."},
 bookmarks={"Bookmarks & notes","Save selected messages with searchable personal notes, independently of ordinary scrollback.","Open saved bookmarks and notes."},
}
function CS:GetUtilityToggleState(id)
 if not self.forge then return end
 if id=="header:tool_guard" then local p=self.forge.workflow.privacy;return p.enabled or p.trigger.enabled end
 if id=="header:tool_dnd" then local r=self.forge.workflow.responder;return r.enabled and r.dnd end
end
function CS:RefreshUtilityToggleState(b,id)
 local active=self:GetUtilityToggleState(id);b._csToolActive=active
 if active then
  if not b.activeMark then
   b.activeMark=b:CreateTexture(nil,"OVERLAY");b.activeMark:SetTexture("Interface\\AddOns\\ChatSmithing\\Media\\Icons\\utility2-line.tga")
   -- Crop the middle dot in the existing overflow glyph: a smooth circle,
   -- independent of the chosen utility family, with no new texture dependency.
   b.activeMark:SetTexCoord(236/256,244/256,44/256,52/256);b.activeMark:SetWidth(8);b.activeMark:SetHeight(8);b.activeMark:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",0,0)
  end
  b.activeMark:SetVertexColor(.25,1,.55,1);b.activeMark:Show()
 elseif b.activeMark then b.activeMark:Hide() end
 if ControlTooltip:GetOwner()==b and ControlTooltip:IsShown() then self:ShowControlTooltip(b) end
end
function CS:GetControlHelp(b)
 if b._csControlTipOnly then return b._csTooltipTitle or "More buttons",b._csTooltipBody or "Use the enabled controls that do not fit in the chat.","Click to choose a button from the menu." end
 if b._csChatRestore then return "Restore ChatSmithing","Restore chat at its saved full-window position and size.","Click to restore. Drag to move this button. Right-click offers restore options.","Capture continues while minimized." end
 local id=b._csControlId;if not id then return end
 local help=controlHelp[id];local spec=b._csToolSpec;local custom=b.cfg
 if spec then help=actionHelp[spec.action] elseif custom then help=actionHelp[custom.action] end
 local title=help and help[1] or b._csTooltipTitle or custom and custom.label or self.headerButtonNames[id:match("^header:(.+)$") or id]
 if not title then return end
 local desc=help and help[2] or b._csTooltipBody or "Use this custom chat shortcut."
 local click=help and help[3] or "Click to run this shortcut."
 if custom and custom.action=="command" then desc="Place the configured command in chat input for you to review and send.";click="Open the command draft." end
 local active=self:GetUtilityToggleState(id);local status
 if spec and spec.action=="bookmarks" and self.IsEvolutionModuleAvailable and not self:IsEvolutionModuleAvailable("Bookmarks") then status="Bookmarks module is not loaded";click="Open Bookmarks & notes to enable its module, then Reload UI." end
 if spec and spec.action=="minimizechat" and self.chatMinimize and self.chatMinimize.pending then status="Waiting for active Blizzard input to close" end
 if active~=nil then
  status=active and "Enabled" or "Off"
  if id=="header:tool_guard" and active then local p=self.forge.workflow.privacy;status=p.enabled and (p.trigger.enabled and "Stranger and keyword guards enabled" or "Stranger guard enabled") or "Keyword guard enabled" end
 elseif id=="header:lock" then status=self.frameDB.locked and "Window locked" or "Window unlocked"
 elseif id=="header:friends" then local online,total=self:GetOnlineFriendCount();status=tostring(online).." online / "..tostring(total).." friends" end
 return title,desc,click,status,active
end
function CS:ShowControlTooltip(b)
 if not b._csControlId and not b._csChatRestore and not b._csControlTipOnly then return false end
 if self.forge and self.forge.ui.buttonTooltips==false then if ControlTooltip then ControlTooltip:Hide() end;return true end
 local title,desc,click,status,active=self:GetControlHelp(b);if not title or not ControlTooltip then return false end
 ControlTooltip:SetOwner(b,"ANCHOR_TOPRIGHT");ControlTooltip:SetText(self:ChromeHex("title",b)..title.."|r",1,1,1,1,true)
 if status then ControlTooltip:AddLine("Status: "..status,active and .35 or .8,active and 1 or .85,.7,true) end
 ControlTooltip:AddLine(desc,.8,.87,.94,true);ControlTooltip:AddLine(" ");ControlTooltip:AddLine(click,1,.88,.5,true)
 if b._csControlId then ControlTooltip:AddLine("Move: Ctrl+left-drag. Arrange under Layout & buttons > Chat buttons.",.65,.75,.85,true) end
 ControlTooltip:Watch(function() if b:IsVisible() then CS:ShowControlTooltip(b) else ControlTooltip:Hide() end end)
 ControlTooltip:Show();return true
end
function CS:BindControlTooltip(b)
 if b._csSimpleTipEnter or b._csControlTipBound then return end;b._csControlTipBound=true
 local enter,leave=b:GetScript("OnEnter"),b:GetScript("OnLeave")
 b:SetScript("OnEnter",function(owner,...) CS:StyleChromeButton(owner,true);if not CS:ShowControlTooltip(owner) and enter then enter(owner,...) end end)
 b:SetScript("OnLeave",function(owner,...) CS:StyleChromeButton(owner,false);if leave then leave(owner,...) end;if ControlTooltip then ControlTooltip:Hide() end end)
end
function CS:ToggleWhisperGuard()
 local p=self.forge.workflow.privacy
 if p.enabled or p.trigger.enabled then self.workflowGuardRestore={config=p,broad=p.enabled,keyword=p.trigger.enabled};p.enabled=false;p.trigger.enabled=false
 else local old=self.workflowGuardRestore;if old and old.config==p then p.enabled=old.broad;p.trigger.enabled=old.keyword else p.enabled=true end;self.workflowGuardRestore=nil end
 self.workflowPolicyCache={};self:ConfigureWorkflow();self:RefreshControlCenter()
 self:ToolStatus((p.enabled or p.trigger.enabled) and (p.enabled and "Whisper guard enabled: strangers are held; your exceptions apply." or "Whisper guard enabled: keyword blocking restored.") or "Whisper guard paused: stranger and keyword guards are off.")
 return true
end
function CS:ToggleManualDND()
 local o=self.forge.workflow.responder;o.dnd=not (o.enabled and o.dnd);if o.dnd then o.enabled=true end
 self.workflowPolicyCache={};self:ConfigureWorkflow();self:RefreshControlCenter()
 self:ToolStatus(o.dnd and "Do not disturb enabled: manual CS replies are active; your exceptions and cooldown apply." or "Manual do not disturb is off. Configured contextual replies keep their own settings.")
 return true
end

function CS:GetNativeEnhancementOwnershipReport()
 local loaded=type(_G.Prat)=="table"
 if not loaded and type(IsAddOnLoaded)=="function" then local ok,value=pcall(IsAddOnLoaded,"Prat-3.0");loaded=ok and not not value end
 local m=self.forge and self.forge.evolution and self.forge.evolution.memory or {};local compat=self.forge and self.forge.compat or {};local active={}
 if self.IsEvolutionModuleAvailable and not self:IsEvolutionModuleAvailable("NativeMemory") then m={} end
 if m.buttons then active[#active+1]="native buttons" end
 if m.tabFade and m.tabFade~="native" then active[#active+1]="native tab visibility/opacity" end
 if (m.nativeHistory or 0)>0 then active[#active+1]="native input history" end
 if m.copyButtons then active[#active+1]="native copy buttons" end
 if compat.nativeSticky then active[#active+1]="native sticky channels" end
 if compat.bubbles then active[#active+1]="chat bubbles" end
 return table.concat({
  "Prat: "..(loaded and "detected" or "not detected")..". CS native enhancement options: "..(#active>0 and table.concat(active,", ") or "none enabled")..".",
  "ChatSmithing's own frames use CS settings. Prat's ordinary native-frame settings do not configure CS's frames. Equivalent reference features primarily belong to CS's frames; existing optional native enhancements remain separate.",
  "There is no universal add-on priority. CS actively enforces native visibility/opacity while its corresponding controls are enabled. Other overlapping values can depend on the last settings application or hook chain. To let Prat own the native frames, leave the corresponding CS native enhancement controls off.",
  "Native input docking, protected commands and whisper/spelling integrations have their own ownership rules; enabling a native appearance option does not transfer ownership of Blizzard's Enter/send handlers."
 },"\n\n")
end

local function addonMemory()
 if type(UpdateAddOnMemoryUsage)=="function" then pcall(UpdateAddOnMemoryUsage) end
 if type(GetAddOnMemoryUsage)=="function" then local ok,kib=pcall(GetAddOnMemoryUsage,"ChatSmithing");if ok and type(kib)=="number" then return kib end end
end
function CS:GetSessionMemoryReport(cleanup)
 local lines={"ChatSmithing "..tostring(self.version).." / session memory",""}
 local before=addonMemory();local collected=false
 if cleanup==true and type(collectgarbage)=="function" then collected=pcall(collectgarbage,"collect") end
 local kib=collected and addonMemory() or before
 lines[#lines+1]=kib and string.format("Client-reported add-on Lua memory: %.2f MiB (%.0f KiB).",kib/1024,kib) or "Client add-on memory reading is unavailable in this environment."
 if collected and before and kib then lines[#lines+1]=string.format("Manual cleanup: %.2f MiB before / %.2f MiB after (%.2f MiB difference). This requested one full UI Lua collection; it did not clear retained chat or saved data.",before/1024,kib/1024,(before-kib)/1024)
 elseif cleanup==true then lines[#lines+1]="Manual Lua cleanup was unavailable; no collection was performed." end
 local references,unique,tabs=0,0,0;local seen={}
 for _,list in pairs(self.messages or {}) do tabs=tabs+1;references=references+#list;for _,record in ipairs(list) do if not seen[record] then seen[record]=true;unique=unique+1 end end end
 lines[#lines+1]="Chat buffers: "..tabs.."; retained entries: "..references.."; distinct records/texts: "..unique..". Shared records are not copied for each receiving tab."
 lines[#lines+1]="Class-name cache: "..memoryCount(self.classCache).." / 2048. Retained messages keep their resolved class separately."
 lines[#lines+1]="Recent color records: "..#(self.recentColorRecords or {}).." / 128; source-color cache: "..memoryCount(self.blizzardColorCache).." / 256; rendered-color cache: "..memoryCount(self.renderColorByLine).." / 1024."
 lines[#lines+1]="Pending incoming events: "..#(self.pendingClientChatEvents or {}).." / 2000; native lines: "..#(self.pendingBlizzardLines or {})..". Incoming work normally drains on the next frame."
 if self.npcDialogueRepeats or self.npcDialogueHidden then lines[#lines+1]="NPC repeat cache: "..memoryCount(self.npcDialogueRepeats and self.npcDialogueRepeats.map).." / 256; hidden this session: "..tostring(self.npcDialogueHidden or 0)..". NPC mutes affect CS only." end
 lines[#lines+1]="Full dictionary resources: "..memoryCount(self.lexiconResources).."; built/building indexes: "..memoryCount(self.lexiconIndexes)..". Full spelling dictionaries can be disabled under Integration & settings > Blizzard & add-ons > Feature modules, then Reload UI."
 for id,d in pairs(self.lexiconIndexes or {}) do lines[#lines+1]="Dictionary "..tostring(id)..": "..tostring(d.state or (d.ready and "ready" or "loading")).."; roots: "..tostring(d.count or 0).."; affix rules: "..tostring(d.ruleCount or 0).."; cached suggestions: "..memoryCount(d.cache).." / 256." end
 local journal=self.GetForgeJournal and self:GetForgeJournal(false)
 lines[#lines+1]="Archive: "..(self.forge and self.forge.journal.enabled and "enabled" or "off").."; retained log entries: "..tostring(journal and journal.count or 0)..". Archive and per-tab history limits are separate."
 local characters,logs,entries=0,0,0
 for _,j in pairs(type(ChatSmithingDB.journal)=="table" and ChatSmithingDB.journal or {}) do if type(j)=="table" and type(j.logs)=="table" then characters=characters+1;for _,log in pairs(j.logs) do if type(log)=="table" and type(log.entries)=="table" then logs=logs+1;entries=entries+#log.entries end end end end
 lines[#lines+1]="Account archive: "..characters.." characters; "..logs.." logs; "..entries.." log entries/references. All saved characters are loaded; a message may appear in more than one log. This is not a count of unique message strings."
 lines[#lines+1]=""
 lines[#lines+1]=collected and "This snapshot includes one explicitly requested cleanup. There is no background memory polling or automatic forced collection. Compare repeated after-cleanup readings once retained buffers are full; continuing growth then deserves investigation. This is not total game-process RAM or an FPS measurement." or "This is a manual snapshot, with no background memory polling or forced garbage collection. Temporary allocations can rise before normal collection; compare readings after buffers fill and traffic settles. Use /cs memory collect for an explicit before/after cleanup measurement. The reading is not total game-process RAM or an FPS measurement."
 return table.concat(lines,"\n")
end
CS.utilityActions={
 {id="held",label="Held whispers",short="Held",glyph="held",action="heldwhispers"},
 {id="blocked",label="Keyword-blocked senders",short="Block",glyph="blocked",action="blockedsenders"},
 {id="timed",label="Timed messages",short="Timer",glyph="timed",action="timedmessages"},
 {id="stop",label="Stop timed messages",short="Stop",glyph="stop",action="stoptimed"},
 {id="dnd",label="Do not disturb",short="DND",glyph="dnd",action="dnd"},
 {id="guard",label="Whisper guard",short="Guard",glyph="guard",action="whisperguard"},
 {id="archive",label="Chat archive",short="Log",glyph="archive",action="archive"},
 {id="combat",label="Combat view",short="Combat",glyph="combat",action="combatview"},
 {id="native",label="Native chat settings",short="Native",glyph="native",action="nativechat"},
 {id="invites",label="Invitation queue",short="Queue",glyph="invites",action="invitequeue"},
}
function CS:ClearAllChatTabs()
 return self:ClearChatBuffers(true)
end
function CS:IsControlShown(id)
 local hidden=self.forge.workspace.controls.hidden or {}
 if hidden[id]~=nil then return not hidden[id] end
 return not id:match("^header:tool_")
end
function CS:SetControlShown(id,shown)
 local map=self:ControlRegistry(true)
 if not map[id] then return nil,"Unknown button. Use /cs buttons list." end
 self.forge.workspace.controls.hidden=self.forge.workspace.controls.hidden or {}
 self.forge.workspace.controls.hidden[id]=not shown
 if not shown then map[id].button:Hide() end
 self:LayoutMainWindow()
 if shown and not map[id].button:IsShown() then return self:PlaceControlInDock(id,self:GetControlDock(id)) end
 self:RefreshControlCenter(); return true
end
local registry=CS.ControlRegistry
function CS:ControlRegistry(includeDisabled)
 local map,list=registry(self,includeDisabled)
 local frame=self.mainWindow; if not frame then return map,list end
 frame.utilityButtons=frame.utilityButtons or {}
 for _,spec in ipairs(self.utilityActions) do
  local id="header:tool_"..spec.id; local b=frame.utilityButtons[id]
  if not b then
   b=self:CreateButton(frame.header,spec.short,44,18); frame.utilityButtons[id]=b; b._csTopWidth=44; b._csTopText=spec.short; b._csActionGlyph=spec.glyph
   b:RegisterForClicks("LeftButtonUp","RightButtonUp")
   b:SetScript("OnClick",function(owner,button)
    local kind=owner._csToolSpec.action
    if button=="RightButton" and (kind=="dnd" or kind=="whisperguard") then CS:ShowControlCenter();CS:SetControlPage(kind=="dnd" and "responder" or "privacy");return end
    if button~="RightButton" then return CS:ForgeHeaderAction(kind) end
   end)
   self:SetSimpleTooltip(b,spec.label,"")
  end
  b._csToolSpec=spec;self:RefreshUtilityToggleState(b,id)
  if includeDisabled or self:IsControlShown(id) then local entry={id=id,label=spec.label,button=b,kind="header"}; b._csControlId=id; map[id]=entry; list[#list+1]=entry else b:Hide() end
 end
 for _,entry in ipairs(list) do self:BindControlTooltip(entry.button) end
 if not includeDisabled then
  local visible={}; for _,entry in ipairs(list) do if self:IsControlShown(entry.id) then visible[#visible+1]=entry else entry.button:Hide(); map[entry.id]=nil end end; list=visible
 end
 return map,list
end
local action=CS.ForgeHeaderAction
function CS:ForgeHeaderAction(kind,value,button)
 if kind=="heldwhispers" then self:OpenHeldWhispers()
 elseif kind=="blockedsenders" then self:OpenTriggeredSenders()
 elseif kind=="timedmessages" then self:ShowControlCenter(); self:SetControlPage("broadcast")
 elseif kind=="stoptimed" then self:StopBroadcast(); self:ForgeStatus("All timed messages stopped.",true)
 elseif kind=="dnd" then return self:ToggleManualDND()
 elseif kind=="whisperguard" then return self:ToggleWhisperGuard()
 elseif kind=="nativechat" then self:OpenNativeChatSettings()
 elseif kind=="invitequeue" then self:OpenWorkflowInviteQueue()
 elseif kind=="archive" then self:ShowForgeJournal()
 else return action(self,kind,value,button) end
end
local refresh=CS.RefreshControlCenter
function CS:RefreshControlCenter(...)
 local result=refresh(self,...)
 for id,b in pairs(self.mainWindow and self.mainWindow.utilityButtons or {}) do self:RefreshUtilityToggleState(b,id) end
 return result
end
local function split(text)
 text=F.Trim(text); local token,rest=text:match('^"([^"]*)"%s*(.*)$')
 if not token then token,rest=text:match("^(%S+)%s*(.*)$") end
 return token or "",rest or ""
end
local function switch(value,previous)
 value=F.Lower(F.Trim(value))
 if value=="on" or value=="true" or value=="1" then return true end
 if value=="off" or value=="false" or value=="0" then return false end
 if value=="toggle" then return not previous end
end
function CS:FindTimedJob(query)
 query=F.Lower(F.Trim(query)); local found
 for _,job in ipairs(self.forge.workflow.broadcast.jobs) do
  if F.Lower(job.id)==query then return job end
  if F.Lower(job.name)==query then if found then return nil,"More than one schedule has that name. Use its ID." end; found=job end
 end
 return found,found and nil or "Schedule not found. Use /cs timed list."
end
function CS:ToolStatus(text,ok)
 self:Print(tostring(text or "Done.")); if self.controlFrame and self.controlFrame:IsShown() then self:ForgeStatus(text or "Done.",ok~=false) end
end
function CS:SetToolOption(path,value)
 if not path:match("^[%a][%w_%.]+$") or #path>100 or not (path:match("^workflow%.") or path:match("^ui%.") or path=="input.hideChannelWhenNative" or path=="appearance.iconFamily") then return nil,"Unsupported path; see /cs tools." end
 local original=F.GetPath(CS.defaults.profiles.Default.forge,path)
 if type(original)=="boolean" then value=switch(value,F.GetPath(self.forge,path)); if value==nil then return nil,"Use on, off or toggle." end
 elseif type(original)=="number" then value=tonumber(value); if not value then return nil,"Use a number." end
 elseif type(original)~="string" then return nil,"This setting requires its own editor or command." end
 local candidate=F.Copy(self.db); F.SetPath(candidate.forge,path,value)
 local valid,err=self:ValidateProfile(candidate); if not valid then return nil,err end
 F.SetPath(self.forge,path,value); self:ApplyForgeSettings(); self:RefreshControlCenter(); return true
end
CS.toolsHelp=[[/cs timed list | status | ui
/cs timed on | off | start ID | stop ID | stop all
/cs timed add "Name" | delete ID
/cs timed text ID Your message here
/cs timed interval ID 60 | destination ID GUILD
/cs timed channel ID Global | limit ID 0 | immediate ID on
/cs stopmessages                         Stop every schedule immediately
/cs guard on | off | mode all | mode keyword
/cs guard keywords word;another phrase | match word|contains|exact
/cs guard notify on|off | reply on|off | cooldown 0
/cs guard replies fixed|cycle|random | text Busy; try again later.
/cs guard allow Name | unallow Name | block Name | unblock Name
/cs blocked                             Open held whispers
/cs blocked senders | unblock Name | unblock all | clear
/cs autoreply on|off | dnd on|off | hold on|off | cooldown 120
/cs autoreply mode fixed|cycle|random | text I am busy in {zone}.
/cs autoreply context dungeon on|off
/cs autoreply context dungeon text In {instance}; reply later.
/cs buttons list | show ID | hide ID | move ID ZONE | reset
/cs preview pin on|off | /cs channelbox nativehide on|off
/cs clear all | /cs clear active
/cs invites on|off | queue | clear | process on|off
/cs combat view | settings | repair | recovery on|off
/cs set PATH VALUE                      Typed workflow/UI settings
/cs get PATH                            Read a workflow/UI setting
/cs page PAGE_ID                        Open a settings page
/cs tools                               This command reference

IDs are shown by the list commands; names with spaces can be quoted. Zones:
left, right, top_left, top_center, top_right. Start requires Timed messages on.
All active timed schedules stop on reload/profile switch. Stop sends nothing.
Keyword mode only holds senders who trigger a configured phrase; other players pass.
Cooldown 0 permits one automatic reply per incoming whisper, without extra repeats.
One message per line in reply-list editors; at most 20 messages, 255 bytes each.
Context priority: boss, combat, dungeon, raid, arena, battleground, away, native DND,
group, outside instances. Manual DND takes priority. Boss names require a hostile,
fighting boss in target/focus (or their targets); no reliable encounter-name API here.
These tools never execute Lua, user macros, or Blizzard protected commands.]]
function CS:TimedCommand(args)
 local cmd,rest=split(args); cmd=F.Lower(cmd); local o=self.forge.workflow.broadcast
 if cmd=="ui" or cmd=="" then self:ShowControlCenter(); self:SetControlPage("broadcast"); return end
 if cmd=="list" or cmd=="status" then
  self:ToolStatus("Timed messages "..(o.enabled and "enabled" or "disabled")..". Schedules: "..#o.jobs)
  for _,job in ipairs(o.jobs) do local running=self.activeBroadcasts and self.activeBroadcasts[job.id]; self:ToolStatus(job.id.." / "..job.name.." / "..(running and "Running" or "Stopped").." / "..job.kind.." every "..job.interval.."s") end; return
 end
 if cmd=="stop" and (rest=="" or F.Lower(rest)=="all") then self:StopBroadcast(); self:ToolStatus("All timed messages stopped."); self:RefreshControlCenter(); return end
 local state=switch(cmd,o.enabled)
 if state~=nil then o.enabled=state; if not state then self:StopBroadcast() end; self:ToolStatus("Timed messages "..(state and "enabled; schedules remain stopped until Start." or "disabled and stopped.")); self:RefreshControlCenter(); return end
 if cmd=="add" then local name=split(rest); local id,err=self:NewBroadcastJob(); if id then local j=self:FindTimedJob(id); if name~="" then j.name=name:sub(1,80) end end; self:ToolStatus(id and ("Created "..id.." (stopped).") or err,id~=nil); self:RefreshControlCenter(); return end
 local id,value=split(rest); local job,err=self:FindTimedJob(id)
 if not job then self:ToolStatus(err,false); return end
 if cmd=="start" then local ok,why=self:StartBroadcast(job.id); self:ToolStatus(ok and ("Started "..job.id..".") or why,ok)
 elseif cmd=="stop" then self:StopBroadcast(job.id); self:ToolStatus("Stopped "..job.id..".")
 elseif cmd=="delete" then self:StopBroadcast(job.id); for i,j in ipairs(o.jobs) do if j==job then table.remove(o.jobs,i); break end end; self.forgeSelection.broadcast=nil
 else
  local fields={text="text",interval="interval",destination="kind",channel="channel",limit="limit",immediate="immediate",name="name"}; local field=fields[cmd]
  if not field then self:ToolStatus("Unknown timed command. Use /cs tools.",false); return end
  local candidate=F.Copy(self.db); local copy; for _,j in ipairs(candidate.forge.workflow.broadcast.jobs) do if j.id==job.id then copy=j end end
  if cmd=="interval" or cmd=="limit" then value=tonumber(value) elseif cmd=="immediate" then value=switch(value,job.immediate) elseif cmd=="destination" then value=string.upper(value) end
  if value==nil then self:ToolStatus("Invalid value.",false); return end
  copy[field]=value; local valid,why=self:ValidateProfile(candidate)
  if not valid then self:ToolStatus(why,false); return end
  self:StopBroadcast(job.id); job[field]=value; self:ToolStatus("Updated "..job.id.."; schedule stopped.")
 end
 self:RefreshControlCenter()
end
function CS:GuardCommand(args)
 local cmd,rest=split(args); cmd=F.Lower(cmd); local o=self.forge.workflow.privacy
 local state=switch(cmd,o.enabled)
 if state~=nil then o.enabled=state; if not state then o.trigger.enabled=false end
 elseif cmd=="mode" and (rest=="all" or rest=="keyword") then o.enabled=rest=="all"; o.trigger.enabled=rest=="keyword"
 elseif cmd=="keywords" then if #rest>1000 then self:ToolStatus("Keywords must fit in 1000 bytes.",false); return end; o.trigger.words=rest
 elseif cmd=="match" and (rest=="word" or rest=="exact" or rest=="contains") then o.trigger.mode=rest
 elseif cmd=="replies" and (rest=="fixed" or rest=="cycle" or rest=="random") then o.replyMode=rest
 elseif cmd=="text" and #rest<=255 then o.replyText=rest
 elseif cmd=="notify" or cmd=="reply" then local v=switch(rest,o[cmd]); if v==nil then self:ToolStatus("Use on, off or toggle.",false); return end; o[cmd]=v
 elseif cmd=="cooldown" and tonumber(rest) and tonumber(rest)>=0 and tonumber(rest)<=3600 then o.replyCooldown=tonumber(rest)
 elseif cmd=="allow" or cmd=="unallow" or cmd=="block" or cmd=="unblock" then
  local who=self:WorkflowIdentity(rest); if who=="" or #who>100 or who:find("%s") then self:ToolStatus("Use an exact player name.",false); return end
  local map=(cmd=="allow" or cmd=="unallow") and o.allow or o.deny; local n=0; for _ in pairs(map) do n=n+1 end
  if n>=500 and not map[who] and (cmd=="allow" or cmd=="block") then self:ToolStatus("Player-list limit reached.",false); return end
  map[who]=(cmd=="allow" or cmd=="block") and true or nil
 else self:ShowControlCenter(); self:SetControlPage("privacy"); return end
 self.workflowPolicyCache={}; self:ToolStatus("Whisper settings updated."); self:RefreshControlCenter()
end
function CS:ResponderCommand(args)
 local cmd,rest=split(args); cmd=F.Lower(cmd); local o=self.forge.workflow.responder; local state=switch(cmd,o.enabled)
 if state~=nil then o.enabled=state
 elseif cmd=="dnd" or cmd=="hold" then local v=switch(rest,o[cmd]); if v==nil then self:ToolStatus("Use on, off or toggle.",false); return end; o[cmd]=v; if cmd=="dnd" and v then o.enabled=true end
 elseif cmd=="cooldown" and tonumber(rest) and tonumber(rest)>=0 and tonumber(rest)<=3600 then o.cooldown=tonumber(rest)
 elseif cmd=="mode" and (rest=="fixed" or rest=="cycle" or rest=="random") then o.mode=rest
 elseif cmd=="text" and #rest<=255 then o.messages=rest
 elseif cmd=="context" then
  local id,value=split(rest); local rule=o.contexts[id]; if not rule then self:ToolStatus("Unknown context. Use /cs tools.",false); return end
  local v=switch(value,rule.enabled)
  if v~=nil then rule.enabled=v else local field,text=split(value); if field~="text" or #text>255 then self:ToolStatus("Use context ID on|off or context ID text MESSAGE.",false); return end; rule.messages=text end
 else self:ShowControlCenter(); self:SetControlPage("responder"); return end
 self.workflowPolicyCache={}; self:ToolStatus("Automatic reply settings updated."); self:RefreshControlCenter()
end
local slash=CS.HandleSlash
function CS:HandleSlash(message)
 local cmd,args=split(message or ""); cmd=F.Lower(cmd)
 if cmd=="tools" then self:ShowForgeText("Commands for chat tools",self.toolsHelp.."\n/cs memory [collect] - show Lua memory and retained buffers; collect requests one manual cleanup",true)
 elseif cmd=="memory" or cmd=="mem" then
  if args~="" and F.Lower(args)~="collect" then self:ToolStatus("Use /cs memory or /cs memory collect.",false);return end
  self:ShowForgeText("Memory report",self:GetSessionMemoryReport(F.Lower(args)=="collect"),true)
 elseif cmd=="timed" or cmd=="messages" then self:TimedCommand(args)
 elseif cmd=="stopmessages" then self:StopBroadcast(); self:ToolStatus("All timed messages stopped."); self:RefreshControlCenter()
 elseif cmd=="guard" or cmd=="privacy" then self:GuardCommand(args)
 elseif cmd=="autoreply" or cmd=="busy" then self:ResponderCommand(args)
 elseif cmd=="blocked" then
  local verb,name=split(args)
  if verb=="senders" then self:OpenTriggeredSenders() elseif verb=="unblock" and name~="" then self:UnblockTriggeredSender(name)
  elseif verb=="clear" then self.workflowBlocked={} else self:OpenHeldWhispers() end
 elseif cmd=="buttons" then
  local verb,rest=split(args); local id,value=split(rest)
  if verb=="reset" then self.forge.workspace.controls.hidden={}; self:ResetControlDocks()
  elseif verb=="show" or verb=="hide" then local ok,why=self:SetControlShown(id,verb=="show"); if not ok then self:ToolStatus(why,false) end
  elseif verb=="move" then local ok,why=self:MoveControlToDock(id,value); if not ok then self:ToolStatus(why,false) end
  else local _,list=self:ControlRegistry(true); for _,e in ipairs(list) do self:ToolStatus(e.id.." / "..e.label.." / "..(self:IsControlShown(e.id) and "Enabled" or "Hidden")) end end
 elseif cmd=="preview" and args:match("^pin ") then local ok,why=self:SetToolOption("ui.pinPreviews",args:sub(5)); self:ToolStatus(ok and "Pinned previews updated." or why,ok)
 elseif cmd=="channelbox" and args:match("^nativehide ") then local ok,why=self:SetToolOption("input.hideChannelWhenNative",args:sub(12)); self:ToolStatus(ok and "Input channel visibility updated." or why,ok)
 elseif cmd=="clear" and (args=="all" or args=="active") then if args=="all" then self:ClearAllChatTabs() else self:ClearActiveTab() end
 elseif cmd=="set" then local path,value=split(args); local ok,why=self:SetToolOption(path,value); self:ToolStatus(ok and ("Updated "..path..".") or why,ok)
 elseif cmd=="get" then
  local value=F.GetPath(self.forge,args); if args:match("^workflow%.") or args:match("^ui%.") or args=="input.hideChannelWhenNative" or args=="appearance.iconFamily" then self:ToolStatus(args.." = "..tostring(value)) else self:ToolStatus("Unsupported path.",false) end
 elseif cmd=="page" then self:ShowControlCenter(); self:SetControlPage(args)
 elseif cmd=="invites" then
  local verb,rest=split(args); local o=self.forge.workflow.invite; local v=switch(verb,o.enabled)
  if v~=nil then o.enabled=v elseif verb=="queue" then self:OpenWorkflowInviteQueue() elseif verb=="clear" then self.workflowInviteQueue={}
  elseif verb=="process" and switch(rest,o.processQueue)~=nil then o.processQueue=switch(rest,o.processQueue); if o.processQueue then self:WakeWorkflow() end
  else self:ShowControlCenter(); self:SetControlPage("invites") end
 elseif cmd=="combat" then
  local verb,rest=split(args)
  if verb=="repair" then local ok,why=self:RepairNativeCombatLog("Manual command"); self:ToolStatus(ok and "Native combat buffer repaired." or why,ok)
  elseif verb=="settings" then self:ShowForgeCombatConfig()
  elseif verb=="recovery" and switch(rest,self.forge.workflow.combat.enabled)~=nil then self.forge.workflow.combat.enabled=switch(rest,self.forge.workflow.combat.enabled); self:ConfigureWorkflow()
  else self:OpenForgeCombatView() end
 else return slash(self,message) end
end
