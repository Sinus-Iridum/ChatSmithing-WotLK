-- Compact workflow editors, pinned samples and button visibility controls.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS.configPages[#CS.configPages+1]={id="responder",group="workflow",label="Auto reply & DND",desc="Optional contextual replies and do not disturb. Both start disabled."}
local function values(list) local out={}; for _,item in ipairs(list) do out[#out+1]={label=item,value=item} end; return out end
local function field(label,kind,target,key,section,desc,choices,lo,hi)
 return {label=label,kind=kind,target=target,key=key,section=section,desc=desc or "",values=choices,min=lo,max=hi,get=function() return target[key] end,set=function(_,v) target[key]=v end}
end
local function action(label,section,desc,fn) return {label=label,kind="action",section=section,desc=desc,run=fn} end
function CS:CheckReplyList(text)
 if type(text)~="string" or #text>6000 then return nil,"Use at most 20 messages of 255 bytes each." end
 local count=0
 for line in text:gmatch("[^\r\n]+") do
  if F.Trim(line)~="" then count=count+1; if #line>255 or line:find("|H") then return nil,"Each reply must fit in 255 bytes and contain no embedded game link." end end
 end
 if count>20 then return nil,"Use at most 20 messages, one per line." end
 return true
end
function CS:EditReplyList(title,target,key)
 self:ShowForgeText(title,target[key] or "",false,function(text)
  local ok,why=CS:CheckReplyList(text); if not ok then return nil,why end
  target[key]=text; CS.workflowReplySequence={}; CS.workflowPolicyCache={}; CS:RefreshControlCenter(); return true
 end)
 self.forgeText.note:SetText("One reply per line; up to 20 replies, 255 bytes each. Tokens: {player}, {zone}, {instance}, {boss}. Nothing is sent by this editor.")
end
local extra=CS.ConfigExtraRows
function CS:ConfigExtraRows(page)
 local rows=extra(self,page); local o=self.forge.workflow
 local function add(d) rows[#rows+1]=d; return d end
 if page=="interface" then
  add({label="Keep previews at the top",kind="toggle",path="ui.pinPreviews",section="Live previews",desc="On by default. Samples stay visible above the scrolling form on every preview page."})
 elseif page=="input" then
  add({label="Hide Input Channel with Blizzard input",kind="toggle",path="input.hideChannelWhenNative",section="Channels and language",desc="Off by default. Hides the external channel box only while using native input; Blizzard's own channel header remains."})
 elseif page=="toolbar" then
  add({label="Show chat button tooltips",kind="toggle",path="ui.buttonTooltips",section="Button help",desc="On by default. Explain toolbar and restore buttons, their current state and click actions. Link, settings and spelling help keep their own tooltips."})
  local map=self:ControlRegistry(true)
  local id=self.forgeSelection.dock or "config"
  if map[id] then
   local title,desc,click,status=self:GetControlHelp(map[id].button)
   add({label=title or map[id].label,kind="info",section="Selected button",desc=(desc or "").." "..(click or "")..(status and (" Status: "..status..".") or "").." Placement: "..self:GetControlPlacementStatus(id,map[id].button)})
   local d=add({label="Show this button",kind="toggle",section="Visible buttons",noApply=true,get=function() return CS:IsControlShown(id) end,set=function(_,shown) CS:SetControlShown(id,shown) end})
   d.desc="Enable it here or place it in a zone to show it. Extra buttons remain accessible in the zone's overflow menu (...). Feature-specific switches (for example sent history) must also be enabled."
  end
  add(action("Restore default buttons and positions","Visible buttons","Restore built-in buttons and default docks; optional new actions become hidden. Custom shortcut definitions remain.",function() CS.forge.workspace.controls.hidden={}; CS:ResetControlDocks() end))
 elseif page=="privacy" then
  local p=o.privacy; local t=p.trigger
  for _,d in ipairs(rows) do
   if d.key=="enabled" then d.label="Block strangers by default"; d.desc="Optional broad guard. Keyword blocking below works independently when this is off."
   elseif d.key=="replyText" then d.desc="Used by Fixed reply mode, up to 255 bytes."; d.maxLength=255;d.byteLimit=255
   elseif d.key=="reply" then d.desc="Off by default. At most one reply per incoming held whisper; cooldown is per sender."
   elseif d.label=="View held whispers" then d.run=function() CS:OpenHeldWhispers() end end
  end
  add(field("Enable keyword sender blocking","toggle",t,"enabled","Keyword sender blocks","Off by default. A matching whisper holds that sender's current and future whispers, without blocking other strangers."))
  add(field("Trigger phrases","text",t,"words","Keyword sender blocks","Separate phrases with semicolons. Matching is case insensitive; no Lua patterns."))
  add(field("Trigger matching","select",t,"mode","Keyword sender blocks","Complete word/phrase, exact whole message, or contained text.",values({"word","exact","contains"})))
  add(field("Respect trusted-player exceptions","toggle",t,"respectAllow","Keyword sender blocks","Friends, guild, group, manual allows and contacts can remain exempt; GM/DEV and self are always exempt."))
  add(field("Remember triggered senders after reload","toggle",t,"persist","Keyword sender blocks","Off keeps the sender list in this session only. On also stores names, never whisper contents."))
  local names=F.Keys(self:TriggeredWhisperSenders()); add({label="Triggered senders",kind="info",section="Keyword sender blocks",desc=#names.." sender(s) currently blocked by a keyword. Unblocking does not disable triggers; a new matching message can block them again."})
  add(action("Manage keyword-blocked senders","Keyword sender blocks","Select an individual sender to unblock, or clear every triggered name.",function() CS:OpenTriggeredSenders() end))
  add(field("Reply selection","select",p,"replyMode","Optional reply","Fixed uses Reply text. Cycle or Random selects a line from the reply list.",values({"fixed","cycle","random"})))
  add(action("Edit blocker reply list","Optional reply","One message per line; at most 20. Cycle advances in order; Random chooses a line.",function() CS:EditReplyList("Blocked-whisper replies",p,"replyMessages") end))
 elseif page=="responder" then
  local r=o.responder
  add(field("Enable automatic replies","toggle",r,"enabled","Reply control","Off by default. Each matching incoming player whisper can receive at most one reply, shared with blocker cooldowns."))
  add(field("Do not disturb now","toggle",r,"dnd","Reply control","Uses the manual reply list instead of context rules while automatic replies are enabled. Does not alter Blizzard's protected input or its DND flag."))
  add(field("Hold whispers during active reply modes","toggle",r,"hold","Reply control","Optional quiet mode. Holds matching whispers in Held whispers; trusted players and GM/DEV messages pass."))
  add(field("Reply cooldown","number",r,"cooldown","Reply control","Seconds per sender; 0 permits one reply per incoming whisper.",nil,0,3600))
  add(field("Reply selection","select",r,"mode","Reply control","Cycle, random, or always use the first message in the selected list.",values({"cycle","random","fixed"})))
  add(action("Edit manual DND replies","Reply control","Used when Do not disturb now is on. One message per line.",function() CS:EditReplyList("Manual do not disturb replies",r,"messages") end))
  local choices={}; for _,id in ipairs(self.responderContexts) do choices[#choices+1]={label=self.responderContextNames[id],value=id} end
  local id=self.forgeSelection.replyContext or "dungeon"; self.forgeSelection.replyContext=id
  local d=add(field("Context to edit","select",self.forgeSelection,"replyContext","Context rules","First enabled matching context wins: boss, combat, dungeon, raid, arena, battleground, away, native DND, group, world.",choices)); d.selection="replyContext"; d.noApply=true
  local rule=r.contexts[id]
  add(field("Enable this context","toggle",rule,"enabled","Context rules",self.responderContextNames[id]..". The auto reply master must also be on."))
  add(action("Edit this context's replies","Context rules","Tokens: {player}, {zone}, {instance}, {boss}. Boss names require a fighting hostile boss unit in target/focus or their targets.",function() CS:EditReplyList(CS.responderContextNames[id].." replies",rule,"messages") end))
  add({label="Selected replies",kind="info",section="Context rules",desc=(rule.messages=="" and "No replies configured." or rule.messages)})
  for _,pair in ipairs({{"Skip friends","friends"},{"Skip guild members","guild"},{"Skip party and raid members","group"},{"Notify me after replying","notify"}}) do add(field(pair[1],"toggle",r,pair[2],"Exceptions and notices")) end
  add(field("Reply alongside native AFK/DND replies","toggle",r,"nativeFlagReplies","Exceptions and notices","Off by default to avoid two replies when Blizzard already sends one. Enable explicitly to use custom replies with native flags."))
 elseif page=="broadcast" then
  local compact={}; for _,d in ipairs(rows) do if d.section~="Session control" then compact[#compact+1]=d end end; rows=compact
  local schedule,other={},{}
  local rank={name=1,kind=2,text=3,interval=4,limit=5,channel=6,enabled=7,immediate=8}
  for _,d in ipairs(rows) do
   if d.key=="text" then d.fullWidth=true; d.maxLength=255; d.byteLimit=255; d.multiline=true elseif d.key=="channel" then d.desc="For Channel destination only; joined channel name or number." end
   if d.section=="Selected schedule" then schedule[#schedule+1]=d else other[#other+1]=d end
  end
  table.sort(schedule,function(a,b) return (rank[a.key] or 100)<(rank[b.key] or 100) end)
  rows={}; for _,d in ipairs(other) do rows[#rows+1]=d end; for _,d in ipairs(schedule) do rows[#rows+1]=d end
  add({label="Macro fallback",kind="info",section="Commands",desc="Stop everything immediately: /cs timed stop all (or /cs stopmessages). Start one: /cs timed start ID. List IDs: /cs timed list. Open the full reference with /cs tools."})
 elseif page=="help" then add(action("Chat tools command reference","Commands","Raw slash commands for schedules, whisper rules, auto replies, buttons, previews, invitation tools and combat settings.",function() CS:ShowForgeText("Commands for chat tools",CS.toolsHelp,true) end)) end
 return rows
end
function CS:LayoutConfigPageTools(page,width)
 local f=self.controlFrame; if f.workflowBar then f.workflowBar:Hide() end
 if page.id~="broadcast" then return end
 if not f.workflowBar then
  local bar=CreateFrame("Frame",nil,f.body); f.workflowBar=bar; bar:SetHeight(66)
  bar.master=self:ConfigButton(bar,"",130,26,function() local o=CS.forge.workflow.broadcast; o.enabled=not o.enabled; if not o.enabled then CS:StopBroadcast() end; CS:RefreshControlCenter() end)
  bar.start=self:ConfigButton(bar,"Start",68,26,function() local ok,why=CS:StartBroadcast(CS.forgeSelection.broadcast); CS:ForgeStatus(ok and "Schedule started." or why,ok); CS:RefreshControlCenter() end)
  bar.stop=self:ConfigButton(bar,"Stop",68,26,function() CS:StopBroadcast(CS.forgeSelection.broadcast); CS:RefreshControlCenter() end)
  bar.all=self:ConfigButton(bar,"Stop all",78,26,function() CS:StopBroadcast(); CS:RefreshControlCenter() end)
  bar.status=self:ConfigText(bar,"",11,"muted"); bar.status:SetPoint("TOPLEFT",bar,"TOPLEFT",4,-39); bar.status:SetHeight(22)
  bar:SetScript("OnUpdate",function(owner,elapsed)
   owner.elapsed=(owner.elapsed or 0)+elapsed; if owner.elapsed<.25 then return end; owner.elapsed=0; CS:UpdateTimedControlBar()
  end)
 end
 local bar=f.workflowBar; local point,parent,relative,baseX,y=f.content:GetPoint()
 bar:ClearAllPoints(); bar:SetPoint("TOPLEFT",parent,relative,baseX,y); bar:SetWidth(math.max(240,width-24)); bar:Show()
 local o=self.forge.workflow.broadcast
 bar.master.text:SetText(o.enabled and "Timed messages: On" or "Timed messages: Off")
 local x=0; for _,b in ipairs({bar.master,bar.start,bar.stop,bar.all}) do b:ClearAllPoints(); b:SetPoint("TOPLEFT",bar,"TOPLEFT",x,-4); x=x+b:GetWidth()+6 end
 bar.status:SetWidth(bar:GetWidth()-8); self:UpdateTimedControlBar()
 -- Keep emergency Stop reachable even while the schedule form scrolls.
 if width<400 then bar.master:SetWidth(112); bar.start:SetWidth(52); bar.stop:SetWidth(52); bar.all:SetWidth(64) else bar.master:SetWidth(154); bar.start:SetWidth(68); bar.stop:SetWidth(68); bar.all:SetWidth(78) end
 x=0; for _,b in ipairs({bar.master,bar.start,bar.stop,bar.all}) do b:ClearAllPoints(); b:SetPoint("TOPLEFT",bar,"TOPLEFT",x,-4); x=x+b:GetWidth()+6 end
 f.content:ClearAllPoints(); f.content:SetPoint("TOPLEFT",parent,relative,baseX,y-bar:GetHeight()-8); f.content:SetPoint("BOTTOMRIGHT",f.body,"BOTTOMRIGHT",0,0)
end
function CS:UpdateTimedControlBar()
 local f=self.controlFrame; local bar=f and f.workflowBar; if not bar or not bar:IsShown() then return end
 local id=self.forgeSelection.broadcast; local job
 for _,entry in ipairs(self.forge.workflow.broadcast.jobs) do if entry.id==id then job=entry; break end end
 local state=id and self.activeBroadcasts and self.activeBroadcasts[id]
 local label=not job and "Create a schedule below" or (id.." / "..(state and ("Running / "..state.sent.." sent"..(state.error and " / "..state.error or "")) or "Stopped"))
 bar.status:SetText(label.."  |  /cs timed stop all")
 if job and self.forge.workflow.broadcast.enabled then bar.start:Enable() else bar.start:Disable() end
 if state then bar.stop:Enable() else bar.stop:Disable() end
end
