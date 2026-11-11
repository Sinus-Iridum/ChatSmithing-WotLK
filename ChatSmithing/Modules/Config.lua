-- Planned settings workspace: navigation, grouped cards, collections and previews.
local CS,F=ChatSmithing,ChatSmithing.Forge
local ControlTooltip=CS:GetUITooltip()
local sources={"overview","window","tabs","panes","input","writing","dictionaries","formatting","names","filters","notifications","history","journal","clipboard","header","appearance","panels","profiles","blizzard","interface","help"}
local collectionSources={tabs="tabs",panes="panes",panels="panels",header="header",filters="filters",journal="journal",catcher="journal",clipboard="clipboard",profiles="profiles"}
local aliases={appearance="fonts",header="toolbar"}
local pageMap={}; for _,p in ipairs(CS.configPages) do pageMap[p.id]=p end
local function opt(label,kind,path,section,desc,lo,hi)
 return {label=label,kind=kind,path=path,section=section,desc=desc or "",min=lo,max=hi}
end
local function action(label,section,desc,run) return {label=label,kind="action",section=section,desc=desc,run=run} end
function CS:ConfigExtraRows(page)
 local out={}
 if page=="about" then
  local version,build,buildDate,interface
  if GetBuildInfo then version,build,buildDate,interface=GetBuildInfo() end
  out[#out+1]={kind="info",label="ChatSmithing",section="Add-on",desc="World of Warcraft 3.3.5a / Wrath of the Lich King."}
  out[#out+1]={kind="info",label="Author",section="Add-on",desc="Sinus_Iridum"}
  out[#out+1]={kind="info",label="Add-on version",section="Add-on",desc=tostring(self.version).." / build "..tostring(self.build or self.version)}
  out[#out+1]={kind="info",label="Interface version",section="Client",desc="Target: 30300"..(interface and (" / running: "..tostring(interface)) or "")}
  out[#out+1]={kind="info",label="Client build",section="Client",desc=version and (tostring(version).." / "..tostring(build).." / "..tostring(buildDate)) or "3.3.5a (build information unavailable)"}
  out[#out+1]={kind="info",label="Saved data",section="Database",desc="ChatSmithingDB / profile "..tostring(ChatSmithingDB and ChatSmithingDB.profile or "Default").." / schema "..tostring(ChatSmithingDB and ChatSmithingDB.forgeSchema or 1)}
 elseif page=="fonts" then
  out[#out+1]=opt("Custom font file","text","appearance.font","Advanced font file","Optional existing game/add-on font file. Choose a named font above for normal use."); out[#out].advanced=true
 elseif page=="sounds" then
  out[#out+1]=opt("Rule and highlight sound","sound","media.watchSound","Rules and highlights","Used by enabled rule/highlight sound actions.")
  out[#out+1]=opt("Channel sound alerts","toggle","media.channelSounds","Channel alerts","Optional incoming/outgoing category sounds. Off by default.")
  out[#out+1]=opt("Channel sound cooldown","number","media.cooldown","Channel alerts","Seconds between sounds for the same category and direction.",0,30)
  for _,spec in ipairs({{"Incoming","incoming"},{"Outgoing","outgoing"}}) do
   for _,kind in ipairs({"WHISPER","BN_WHISPER","GUILD","OFFICER","PARTY","RAID","SAY","YELL","CHANNEL"}) do
    local d=opt(spec[1].." "..kind:lower():gsub("_"," "),"sound",nil,spec[1].." messages","None is silent. All sounds are optional and previewable.")
    local target=self.forge.media[spec[2]]; d.target,d.key=target,kind
    d.get=function() return target[kind] or "" end; d.set=function(_,v) target[kind]=v end
    d.requires="media.channelSounds"; d.uid="media."..spec[2].."."..kind; out[#out+1]=d
   end
  end
  local channels={}
  for _,tab in pairs(self.db.tabs or {}) do for name in pairs(tab.routing and tab.routing.channelColors or {}) do channels[name]=true end end
  if GetChannelList then local list={GetChannelList()}; for i=2,#list,2 do if type(list[i])=="string" then channels[F.Lower(list[i])]=true end end end
  for name in pairs(self.forge.media.incoming) do if name:sub(1,8)=="channel:" then channels[name:sub(9)]=true end end
  for _,name in ipairs(F.Keys(channels)) do
   local map=self.forge.media.incoming; local key="channel:"..name
   local d=opt("Incoming #"..name,"sound",nil,"Named channels","Overrides the generic channel sound. None keeps this channel silent.")
   d.get=function() return map[key] or "" end; d.set=function(_,v) map[key]=v end; d.requires="media.channelSounds"; d.uid="media.incoming."..key; out[#out+1]=d
  end
 elseif page=="history" then out[#out+1]=opt("Automatically follow new messages","toggle","frame.autoScroll","Read position","Turning this off lets you read older messages. Explicit End still returns to the bottom.")
 elseif page=="filters" then out[#out+1]=opt("Stash entry limit","number","frame.stashCount","Test and manage","Maximum text entries retained by Save to stash actions.",20,400)
 elseif page=="formatting" then out[#out+1]=opt("Detach search window","toggle","frame.searchPanelDetached","Search window","Use the separate search window rather than the inline search panel.")
 elseif page=="input" then
  local d=opt("Speaking language","select","input.language","Channels and language","Only languages reported by the client are offered. Empty uses the client default.")
  d.changed=function(_,value)
   if value~="" then CS:SetForgeInputLanguage(value)
   else local edit=CS:GetNativeEditBox(); if edit then edit.language=DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.defaultLanguage or nil end end
  end
  d.values=function() local list={{label="Client default",value=""}}; for _,name in ipairs(CS:GetPlayerLanguages()) do list[#list+1]={label=name,value=name} end; return list end; out[#out+1]=d
 elseif page=="panels" then
  local target; for _,p in ipairs(self.forge.workspace.panels) do if p.id==self.forgeSelection.panels then target=p end end
  if target then local d=opt("Background texture","background",nil,"Panel appearance","Built-in or registered background artwork. The manual path remains available under Advanced."); d.target,d.key=target,"texture"; d.get=function() return target.texture or "" end; d.set=function(_,v) target.texture=v end; out[#out+1]=d end
 elseif page=="autojoin" then return self:GetLoginChannelRows()
 elseif page=="interface" then
  out[#out+1]=opt("Settings background opacity","number","ui.opacity","Settings window","Independent from the chat window. A solid settings surface is easier to read.",.4,1); out[#out].fractional=true
 elseif page=="toolbar" then
  out[#out+1]=action("Edit positions on screen","Placement tools","Highlight chat controls. Ctrl+left-drag a control to move it; Escape finishes.",function() CS:BeginConfigLayoutMode() end)
 elseif page=="help" then
  out[#out+1]=action("Exit layout editing","Recovery","Remove position highlights and stop an active control drag.",function() CS:EndConfigLayoutMode() end)
 end
 return out
end
CS.defaults.profiles.Default.forge.ui.opacity=.98
CS.defaults.profiles.Default.control.width=1040
CS.defaults.profiles.Default.control.height=720
function CS:ConfigDescriptorKey(source,d)
 local label=d.label or ""
 if label:find("ChatSmithing (v",1,true)==1 then label="@intro" end
 if source=="profiles" and label:find("Active:",1,true)==1 then label="@active" end
 if source=="clipboard" and d.kind=="info" and label~="Copy Stack" then label="@entry" end
 return source.."|"..(d.path or label)
end
function CS:GetConfigDescriptors(pageID)
 local out={}; if not pageID or not self.configUnmapped then self.configUnmapped={} end
 local collection=pageID and self:ConfigPage(pageID).collection;local collectionSource=collectionSources[collection]
 -- An ordinary rebuild only needs its own page. Search and the full audit
 -- still request every descriptor. Closures are fresh for the selected item.
 if not self.configSourcePages then
  local pages={};for key,placement in pairs(self.configPlacement) do
   local source=key:match("^([^|]+)|");if source then pages[source]=pages[source] or {};pages[source][placement.page]=true end
  end;self.configSourcePages=pages
 end
 for _,source in ipairs(sources) do
  if not pageID or (self.configSourcePages[source] or {})[pageID] or source==collectionSource then
  for _,original in ipairs(self:ForgePageRows(source)) do
   local d={}; for k,v in pairs(original) do d[k]=v end
   local key=self:ConfigDescriptorKey(source,d); local placement=self.configPlacement[key]
   if placement and (not pageID or placement.page==pageID or collection and original.selection==collection) then
    d.source=source; d.uid=key; d.page=placement.page; d.section=placement.section
    if d.target==self.forgeSelection or d.target==self.forgeForm then d.noApply=true end
    if d.path=="appearance.font" then d.kind="font"; d.label="Font"; d.displayLabel="Font"; d.desc="Choose a named built-in or registered font. Each choice includes a typeface preview." end
    if d.label=="Friends label" then d.displayLabel="Friend List label"; d.values={{label="Compact F: count",value="shortcolon"},{label="Friend List: count",value="friends"}} end
    if d.label=="Show friends" then d.displayLabel="Show Friend List" end
    if d.label=="Texture path" then d.advanced=true end
    if d.label=="Time format" or d.label=="Custom left bracket" or d.label=="Custom right bracket" then d.advanced=false end
    if d.path=="frame.colorDebug" or d.path=="frame.renderedColorProbe" or d.path=="compat.addonTraffic" then d.advanced=true end
    out[#out+1]=d
   elseif not placement and not pageID then self.configUnmapped[#self.configUnmapped+1]={source=source,label=d.label,key=key} end
  end
  end
 end
 for _,p in ipairs(self.configPages) do
  if not pageID or p.id==pageID then
  for i,d in ipairs(self:ConfigExtraRows(p.id)) do d.page=p.id; d.source="new"; d.uid=d.uid or ("new:"..p.id..":"..tostring(d.path or d.label)); out[#out+1]=d end
  end
 end
 return out
end
function CS:ConfigDisabledReason(d)
 if d.module and self.IsEvolutionModuleAvailable and not self:IsEvolutionModuleAvailable(d.module) then return self:EvolutionModuleReason(d.module) or "This feature module is not loaded. Enable it in Feature modules and Reload UI." end
 local path=d.path or ""
 if (path=="frame.nativeInputMode" or path=="frame.inputPriority" or path=="appearance.scale" and self.frameDB.nativeInputMode) and InCombatLockdown and InCombatLockdown() then return "Change this after combat." end
 if d.requires and not F.GetPath(self.forge,d.requires) then return "Enable Channel sound alerts first." end
 if path:find("appearance.chrome.",1,true)==1 and path~="appearance.chrome.custom" and not self.forge.appearance.chrome.custom then return "Enable Use individual colors to override this preset color." end
 if path:find("ui.chrome.",1,true)==1 and path~="ui.chrome.custom" and not self.forge.ui.chrome.custom then return "Enable Use individual colors to override this preset color." end
 if (path=="appearance.timeVisible" or path=="appearance.fadeDuration") and not self.forge.appearance.fading then return "Enable Fade messages first." end
 if path:find("compat.bubble",1,true)==1 and path~="compat.bubbles" and not self.forge.compat.bubbles then return "Enable Style native chat bubbles first." end
 if (path=="history.count" or path=="history.includeWhispers") and not self.forge.history.persist then return "Enable Save chat between sessions first." end
 if (path=="input.splitBytes" or path=="input.queueInterval") and not self.forge.input.split then return "Enable Split long messages first." end
end
function CS:ConfigPage(id)
 id=aliases[id] or id
 for _,page in ipairs(self.configPages) do if page.id==id then return page end end
 return pageMap.overview
end
function CS:EnsureConfigSelection(page)
 if page.collection=="header" then
  local found=false; for _,c in ipairs(self.forge.workspace.headerButtons) do if c.id==self.forgeSelection.header then found=true end end
  if not found then self.forgeSelection.header=self.forge.workspace.headerButtons[1] and self.forge.workspace.headerButtons[1].id or nil end
 end
end
function CS:ConfigCollection(page,descriptors)
 if page.id=="toolbar" then
  local _,list=self:ControlRegistry(true); local items={}
  for _,entry in ipairs(list) do items[#items+1]={label=self:ConfigControlLabel(entry),value=entry.id,detail=self.controlZoneNames[self:GetControlDock(entry.id)]} end
  local current=self.forgeSelection.dock or (items[1] and items[1].value); self.forgeSelection.dock=current
  return items,current,function(item) CS.forgeSelection.dock=item.value; CS:BuildForgePage() end
 end
 if not page.collection then return end
 if page.collection=="language" then
  local items={}; for _,key in ipairs(F.Keys(self.languages)) do local d=self.languages[key]; items[#items+1]={label=d.label or key,value=key,detail=tostring(d.count or 0).." words"} end
  return items,self.forge.writing.language,function(item) CS:ForgeSetOption({label="Active language",kind="select",path="writing.language"},item.value) end
 end
 for _,d in ipairs(descriptors) do
  if d.selection==page.collection then
   local items=type(d.values)=="function" and d.values(self) or d.values or {}
   if page.collection=="header" then local custom={}; for _,item in ipairs(items) do for _,c in ipairs(self.forge.workspace.headerButtons) do if c.id==item.value then custom[#custom+1]=item end end end; items=custom end
   table.sort(items,function(a,b) if type(a.value)=="number" and type(b.value)=="number" then return a.value<b.value end; return tostring(a.label):lower()<tostring(b.label):lower() end)
   for _,item in ipairs(items) do
    local cfg
    if page.collection=="filters" then cfg=self.db.filters[item.value]
    elseif page.collection=="tabs" then cfg=self.db.tabs[item.value]
    elseif page.collection=="catcher" then cfg=self.forge.journal.catchers[item.value]
    else local lists={panes=self.forge.workspace.panes,panels=self.forge.workspace.panels,header=self.forge.workspace.headerButtons}; for _,value in ipairs(lists[page.collection] or {}) do if value.id==item.value then cfg=value end end end
    if cfg then item.detail=cfg.enabled==false and "Disabled" or cfg.shown==false and "Hidden" or "Enabled" end
   end
   return items,self:ForgeGetOption(d),function(item) CS:ForgeSetOption(d,item.value) end
  end
 end
 return {},nil,function() end
end
local baseSet=CS.ForgeSetOption
function CS:ForgeSetOption(d,value)
 if d.byteLimit and type(value)=="string" and (#value>d.byteLimit or value:find("[\r\n]")) then self:ForgeStatus("Use one message of at most "..d.byteLimit.." bytes, without a line break.",false); return false end
 if self:ConfigDisabledReason(d) then self:ForgeStatus(self:ConfigDisabledReason(d),false); return false end
 if d.kind=="font" and (type(value)~="string" or not value:lower():match("%.ttf$") or #value>512) then self:ForgeStatus("Choose an installed .ttf font.",false); return false end
 local before=self:ForgeGetOption(d); local safe=not d.noApply and (d.path~=nil or d.target~=nil) and d.kind~="action"
 local related={}; for _,path in ipairs(d.related or {}) do related[path]=F.Copy(F.GetPath(self.forge,path)) end
 local had=self.configCommitting; self.configCommitting=true
 baseSet(self,d,value); self.configCommitting=had
 local after=self:ForgeGetOption(d)
 local changed=before~=after; for path,value in pairs(related) do if F.GetPath(self.forge,path)~=value then changed=true end end
 if safe and changed and not self.configUndoing then
  self.configUndo=self.configUndo or {}; self.configUndo[#self.configUndo+1]={descriptor=d,value=before,related=related,profile=ChatSmithingDB.profile}
  while #self.configUndo>30 do table.remove(self.configUndo,1) end
 end
 self.configPreviewOverrides=nil
 if self.controlFrame and self.controlFrame:IsShown() then
  if d.noApply or d.label=="Place on" or d.key=="name" or d.key=="label" or d.path=="writing.language" or d.path=="ui.collectionMode" or d.path=="ui.pairedControls" or d.path=="ui.pinPreviews" or d.path and (d.path:match("^names%.") or d.path:match("^evolution%.identity%.")) or d.selection then self:BuildForgePage() else self:RefreshConfigValues() end
 end
 return changed
end
function CS:UndoConfigChange()
 local stack=self.configUndo or {}; local item=stack[#stack]
 if not item then self:ForgeStatus("No settings changes to undo.",true); return end
 if item.profile~=ChatSmithingDB.profile then self.configUndo={}; self:ForgeStatus("Undo history belongs to the previous profile.",false); return end
 if self:ConfigDisabledReason(item.descriptor) then self:ForgeStatus(self:ConfigDisabledReason(item.descriptor),false); return end
 table.remove(stack); local descriptor={}; for key,value in pairs(item.descriptor) do descriptor[key]=value end
 local changed=descriptor.changed; descriptor.changed=function(...) if changed then changed(...) end; for path,value in pairs(item.related or {}) do F.SetPath(CS.forge,path,F.Copy(value)) end end
 self.configUndoing=true; self:ForgeSetOption(descriptor,item.value); self.configUndoing=nil; self:ForgeStatus("Undid "..item.descriptor.label..".",true)
end
function CS:ConfirmConfigAction(title,desc,run)
 if not self.configConfirm then
  local f=CreateFrame("Frame","ChatSmithing_ConfigConfirm",UIParent); self.configConfirm=f; f:SetWidth(420); f:SetHeight(170); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true); f:SetClampedToScreen(true)
  f.title=self:ConfigText(f,"",14,"title"); f.title:SetPoint("TOPLEFT",f,"TOPLEFT",16,-16); f.title:SetWidth(380); f.title:SetHeight(24)
  f.desc=self:ConfigText(f,"",12); f.desc:SetPoint("TOPLEFT",f,"TOPLEFT",16,-48); f.desc:SetWidth(380); f.desc:SetHeight(65)
  f.accept=self:ConfigButton(f,"Confirm",100,28,function() local fn=f.run; f:Hide(); if fn then fn() end end); f.accept:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-16,14)
  f.cancel=self:ConfigButton(f,"Cancel",100,28,function() f:Hide() end); f.cancel:SetPoint("RIGHT",f.accept,"LEFT",-8,0)
  self:RegisterEscapeMenu(f)
 end
 local f=self.configConfirm; f.run=run; f.title:SetText(title); f.desc:SetText(desc or ""); f:ClearAllPoints(); f:SetPoint("CENTER",UIParent,"CENTER",0,0); self:ApplyBackdrop(f,{.025,.035,.05,1},self:GetChromePalette("settings").buttonBorder); f:Show(); self:PresentConfigWindow(f)
end
function CS:RunConfigAction(d)
 local run=function() CS.configUndo={}; d.run(CS); CS:RefreshControlCenter() end
 if d.label:match("^Delete") or d.label:match("^Clear .*archive") or d.label=="Clear Copy Stack" or d.label=="Clear saved chat" then
  self:ConfirmConfigAction(d.label,d.desc,run)
 else run() end
end
function CS:ResetConfigSection()
 local page=self:ConfigPage(self.configPage or self.forge.ui.page); local defaults=CS.defaults.profiles.Default
 local items={}; for _,d in ipairs(self:GetConfigDescriptors()) do
  if d.page==page.id and d.path and d.kind~="action" and not d.noApply and not d.advanced and not self:ConfigDisabledReason(d) then
   local value=d.path:sub(1,6)=="frame." and F.GetPath(defaults.frame,d.path:sub(7)) or F.GetPath(defaults.forge,d.path)
   if value~=nil then items[#items+1]={d=d,value=F.Copy(value)} end
  end
 end
 self:ConfirmConfigAction("Reset "..page.label,"Restore the settings on this page to their defaults. Custom items and stored chat are retained.",function()
  for _,item in ipairs(items) do CS:ForgeSetOption(item.d,item.value) end; CS:BuildForgePage()
 end)
end
function CS:OpenConfigColor(d)
 local picker=ColorPickerFrame
 if not picker or not picker.SetColorRGB then
  self:ShowForgeText(d.label,tostring(self:ForgeGetOption(d) or "ffffff"),false,function(value) if not value:match("^%x%x%x%x%x%x$") then return nil,"Use six hexadecimal digits." end; CS:ForgeSetOption(d,value); return true end); return
 end
 picker:Hide(); local previous=self:ForgeGetOption(d); local cancelled=false; local pending; local undoStart=#(self.configUndo or {})
 local timer=self.configColorTimer or CreateFrame("Frame"); self.configColorTimer=timer; timer:Hide()
 local function commit() if pending then local value=pending; pending=nil; CS:ForgeSetOption(d,value) end end
 timer:SetScript("OnUpdate",function(owner) if GetTime()>=(owner.due or 0) then owner:Hide(); commit() end end)
 picker.hasOpacity=false; picker.previousValues=previous
 picker.func=function() local r,g,b=picker:GetColorRGB(); pending=string.format("%02x%02x%02x",math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5)); timer.due=GetTime()+.12; timer:Show() end
 picker.cancelFunc=function()
  cancelled=true; pending=nil; timer:Hide(); CS.configUndoing=true; CS:ForgeSetOption(d,previous); CS.configUndoing=nil
  while #(CS.configUndo or {})>undoStart do table.remove(CS.configUndo) end
 end
 picker._csConfigColorFinish=function() if not cancelled then commit() end; timer:Hide() end
 if not picker._csConfigColorHook then picker._csConfigColorHook=true; picker:HookScript("OnHide",function(owner) if owner._csConfigColorFinish then local fn=owner._csConfigColorFinish; owner._csConfigColorFinish=nil; fn() end end) end
 picker:SetColorRGB(F.RGB(previous)); picker:Show()
end

function CS:RenderConfigZones(width,y)
 local f=self.controlFrame; f.zoneView=f.zoneView or CreateFrame("Frame",nil,f.content.child); local view=f.zoneView
 view:ClearAllPoints(); view:SetPoint("TOPLEFT",f.content.child,"TOPLEFT",0,-y); view:SetWidth(width); view:SetHeight(230); view:Show(); view.zones=view.zones or {}
 local topW=(width-20)/3; local selected=self.forgeSelection.dock
 for index,zone in ipairs(self.controlZones) do
  local b=view.zones[zone]
  if not b then
   b=self:ConfigButton(view,"",topW,48,function() if selected then CS:PlaceControlInDock(CS.forgeSelection.dock,zone); CS:BuildForgePage() end end); view.zones[zone]=b
   b.label=self:ConfigText(b,self.controlZoneNames[zone],11,"title"); b.label:SetPoint("TOPLEFT",b,"TOPLEFT",8,-7); b.label:SetHeight(16)
   b.list=self:CreateConfigList(b); b.list:ClearAllPoints(); b.list:SetPoint("TOPLEFT",b,"TOPLEFT",6,-28); b.list:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-3,5)
   local side=zone; b.list.choose=function(item) CS:MoveControlToDock(CS.forgeSelection.dock,side,item.value); CS:BuildForgePage() end
   b._configZone=side
  end
  b:ClearAllPoints()
  if index>=3 then b:SetPoint("TOPLEFT",view,"TOPLEFT",(index-3)*(topW+10),0); b:SetWidth(topW); b:SetHeight(104)
  else b:SetPoint("TOPLEFT",view,"TOPLEFT",index==1 and 0 or width/2+5,-114); b:SetWidth(width/2-5); b:SetHeight(108) end
  b.text:SetText(""); b.label:SetWidth(b:GetWidth()-16); b.list:SetWidth(b:GetWidth()-9); b.list:SetHeight(b:GetHeight()-34)
  local map,list=self:ControlRegistry(true); local items={}
  for _,e in ipairs(self:GetControlOrder(zone,map,list)) do items[#items+1]={label=self:ConfigControlLabel(e),value=e.id} end
  local side=zone
  b.list:SetItems(items,selected,function(item) CS.forgeSelection.dock=item.value; CS:BuildForgePage() end)
  for _,itemButton in ipairs(b.list.buttons) do
   itemButton._configZone=side; itemButton:RegisterForDrag("LeftButton")
   itemButton:SetScript("OnDragStart",function(owner)
    CS.configZoneDrag=owner.item.value; owner._configWasDragged=true
    if not CS.configZoneTimer then CS.configZoneTimer=CreateFrame("Frame"); CS.configZoneTimer:SetScript("OnUpdate",function() CS:ConfigZoneTarget(true) end) end; CS.configZoneTimer:Show()
   end)
   itemButton:SetScript("OnDragStop",function() CS:FinishConfigZoneDrag() end)
   if not itemButton._configDragClick then
    itemButton._configDragClick=true; local click=itemButton:GetScript("OnClick")
    itemButton:HookScript("OnMouseDown",function(owner) owner._configWasDragged=nil end)
    itemButton:SetScript("OnClick",function(owner,...) if owner._configWasDragged then owner._configWasDragged=nil; return end; return click(owner,...) end)
   end
  end
 end
 return 240
end
function CS:ConfigControlLabel(entry)
 if entry.id=="rail:blizzemote" then return "Blizzard menu" end
 if entry.id=="rail:emote" then return "Emote menu" end
 return entry.label
end
function CS:ConfigZoneTarget(show)
 local f=self.controlFrame; local view=f and f.zoneView
 if not self.configZoneDrag or not view or not view:IsShown() or not GetCursorPosition then return end
 local sx,sy=GetCursorPosition(); local scale=view:GetEffectiveScale(); local x,y=sx/scale,sy/scale
 for _,zone in ipairs(self.controlZones) do
  local b=view.zones[zone]
  if b and x>=b:GetLeft() and x<=b:GetRight() and y>=b:GetBottom() and y<=b:GetTop() then
   local before,after,rect
   for _,button in ipairs(b.list.buttons) do if button:IsShown() and button.item and button.item.value~=self.configZoneDrag then
    if y>button:GetBottom()+button:GetHeight()/2 then before=button.item.value; rect=button; break else after=button.item.value; rect=button end
   end end
   if show then
    local marker=self.configZoneMarker
    if not marker then marker=CreateFrame("Frame",nil,view); self.configZoneMarker=marker; marker:EnableMouse(false); marker.line=marker:CreateTexture(nil,"OVERLAY"); marker.line:SetAllPoints(marker); marker.line:SetTexture("Interface\\Buttons\\WHITE8X8") end
    marker:ClearAllPoints(); marker:SetWidth(b:GetWidth()-16); marker:SetHeight(2); local lineY=rect and (before and rect:GetTop() or rect:GetBottom()) or b:GetTop()-28
    marker:SetPoint("BOTTOMLEFT",view,"BOTTOMLEFT",b:GetLeft()-view:GetLeft()+8,lineY-view:GetBottom()); local c=self:GetChromePalette("settings").hover; marker.line:SetVertexColor(c[1],c[2],c[3],1); marker:Show()
   end
   return zone,before,after
  end
 end
 if self.configZoneMarker then self.configZoneMarker:Hide() end
end
function CS:FinishConfigZoneDrag()
 local id=self.configZoneDrag; local zone,before,after=self:ConfigZoneTarget()
 self.configZoneDrag=nil; if self.configZoneTimer then self.configZoneTimer:Hide() end; if self.configZoneMarker then self.configZoneMarker:Hide() end
 if id and zone then self:MoveControlToDock(id,zone,before,after); self:BuildForgePage(); return true end
 return false
end
function CS:BeginConfigLayoutMode()
 if not self.mainWindow then return end
 self.configLayoutMode=true
 if not self.configLayoutOverlay then
  local f=CreateFrame("Frame","ChatSmithing_LayoutGuide",UIParent); self.configLayoutOverlay=f; f:SetFrameStrata("DIALOG"); f:SetWidth(520); f:SetHeight(48)
  f.label=self:ConfigText(f,"",12); f.label:SetPoint("TOPLEFT",f,"TOPLEFT",12,-8); f.label:SetWidth(450); f.label:SetHeight(32)
  local close=self:ConfigButton(f,"Done",56,26,function() CS:EndConfigLayoutMode() end); close:SetPoint("RIGHT",f,"RIGHT",-8,0)
  f:SetScript("OnHide",function() CS:EndConfigLayoutMode() end); self:RegisterEscapeMenu(f)
 end
 local f=self.configLayoutOverlay; f:ClearAllPoints(); f:SetPoint("TOP",UIParent,"TOP",0,-30); f.label:SetText("Layout editing: Ctrl+left-drag buttons between the five zones.\nUse each pane's own header to move free panes. Escape or Done finishes."); self:ApplyBackdrop(f,{.025,.035,.05,1},self:GetChromePalette("settings").buttonBorder); f:Show()
 self.configLayoutHighlights=self.configLayoutHighlights or {}
 local _,list=self:ControlRegistry()
 for i,e in ipairs(list) do
  local h=self.configLayoutHighlights[i] or CreateFrame("Frame",nil,e.button); self.configLayoutHighlights[i]=h; h:SetParent(e.button); h:ClearAllPoints(); h:SetPoint("TOPLEFT",e.button,"TOPLEFT",-2,2); h:SetPoint("BOTTOMRIGHT",e.button,"BOTTOMRIGHT",2,-2); h:EnableMouse(false); self:ApplyBackdrop(h,{0,0,0,0},self:GetChromePalette("settings").hover); h:Show()
 end
end
function CS:EndConfigLayoutMode()
 self.configLayoutMode=nil; self.configZoneDrag=nil; self:CancelControlDrag()
 if self.configLayoutOverlay and self.configLayoutOverlay:IsShown() then self.configLayoutOverlay:Hide() end
 for _,f in ipairs(self.configLayoutHighlights or {}) do f:Hide() end
 if self.configZoneTimer then self.configZoneTimer:Hide() end; if self.configZoneMarker then self.configZoneMarker:Hide() end
end

function CS:ConfigSaveScroll()
 local f=self.controlFrame; if not f or not self.configPage then return end
 self.db.control.pageScroll=self.db.control.pageScroll or {}; self.db.control.pageScroll[self.configPage]=f.content.bar:GetValue()
end
function CS:SetControlPage(id)
 local page=self:ConfigPage(id); if not self.controlFrame then self:CreateControlCenter() end
 self:ConfigSaveScroll(); self:DismissTransientMenus(); self.configZoneDrag=nil
 self.configBuilding=true
 for _,row in ipairs(self.controlFrame.rows) do if row.edit:HasFocus() then self:CommitConfigEdit(row); row.edit:ClearFocus() end end
 self.configBuilding=nil
 self.configPage=page.id; self.forge.ui.page=page.id; self.db.control.activePage=page.id; self.configExpanded=page.group; self:EnsureConfigSelection(page)
 self.controlFrame.search._forgeReset=true; self.controlFrame.search:SetText(""); self.controlFrame.search._forgeReset=nil
 self:BuildForgePage(); self.controlFrame.content.bar:SetValue((self.db.control.pageScroll or {})[page.id] or 0)
end
function CS:RenderConfigNavigation()
 local f=self.controlFrame; local y=0; f.navButtons=f.navButtons or {}; local used={}
 local function button(key,label,indent,fn,active)
  local b=f.navButtons[key]
  if not b then b=self:ConfigButton(f.nav.child,"",170,27); f.navButtons[key]=b end
  local reason=self.GetConfigPageModuleReason and self:GetConfigPageModuleReason(key)
  b:ClearAllPoints(); b:SetPoint("TOPLEFT",f.nav.child,"TOPLEFT",indent,-y); b:SetWidth(f.nav:GetWidth()-20-indent); b.text:SetText(label..(reason and " (disabled)" or "")); b.text:SetJustifyH("LEFT"); b.text:SetWidth(b:GetWidth()-12); b:SetScript("OnClick",fn);b._csNavSelected=active and true or false; self:StyleChromeButton(b,false); b.text:SetAlpha(reason and .5 or 1); b.disabledReason=reason
  b._csNavLabel=label
  if not b._csNavTipBound then
   b._csNavTipBound=true
   b:HookScript("OnEnter",function(owner) if owner.disabledReason and ControlTooltip then ControlTooltip:SetOwner(owner,"ANCHOR_RIGHT");ControlTooltip:SetText(owner._csNavLabel);ControlTooltip:AddLine(owner.disabledReason,1,.7,.3,true);ControlTooltip:AddLine("Click to open activation and reload controls.",.75,.82,.9,true);ControlTooltip:Show() end end)
   b:HookScript("OnLeave",function() if ControlTooltip then ControlTooltip:Hide() end end)
  end
  b:Show(); used[key]=true; y=y+29
 end
 for _,group in ipairs(self.configGroups) do
  local open=self.configExpanded==group.id
  button("group:"..group.id,(open and "- " or "+ ")..group.label,0,function() if CS.configExpanded==group.id then CS.configExpanded=nil else CS.configExpanded=group.id end; CS:RenderConfigNavigation() end,false)
  if open then for _,p in ipairs(self.configPages) do if p.group==group.id then local id=p.id; button(id,p.label,12,function() CS:SetControlPage(id) end,self.configPage==id) end end end
 end
 used.appearance=used.fonts; used.header=used.toolbar
 for key,b in pairs(f.navButtons) do if not used[key] then b._csNavSelected=false;if b._csNavMark then b._csNavMark:Hide() end;b:Hide() end end
 f.nav.child:SetHeight(y+8); f.nav:UpdateRange()
 -- Existing integrations can still find their old navigation handles.
 if f.navButtons.fonts then f.navButtons.appearance=f.navButtons.fonts end
 if f.navButtons.toolbar then f.navButtons.header=f.navButtons.toolbar end
end
function CS:ConfigMatch(d,query)
 local page=self:ConfigPage(d.page); local synonyms={fonts="font typeface typography",window="resize scale size",toolbar="buttons icons rail left right top",sounds="audio sound",journal="elephant archive logs",clipboard="clipboard copy history stack",notifications="highlights notification alerts",spam="stfu sanctuary spam junk repeats duplicates classifier",privacy="peace whispers allow block busy",broadcast="autoflood af sender repeat announcement schedule",invites="autoinvite invite guild queue",icons="utility scroll emote friends friend list family",categories="blizzard chat color class categories",combat="combatlogfix clf repair stall native filters"}
 return F.Lower((d.label or "").." "..(d.desc or "").." "..page.label.." "..(d.path or "").." "..(synonyms[page.id] or "")):find(query,1,true)~=nil
end
function CS:BuildForgePage()
 local f=self.controlFrame; if not f or self.configBuilding then return end
 for _,row in ipairs(f.rows) do if row.edit:IsShown() and row.edit:HasFocus() then self.forgeUIRefreshPending=true; return end end
 self.configBuilding=true; self.configBuildCount=(self.configBuildCount or 0)+1
 local page=self:ConfigPage(self.configPage or self.forge.ui.page); self.configPage=page.id
 if not self.configExpanded then self.configExpanded=page.group end
 local query=F.Lower(F.Trim(f.search:GetText())); local all=self:GetConfigDescriptors(query=="" and page.id or nil); local rows={}; local selected={}
 for _,d in ipairs(all) do if d.page==page.id and not (page.id=="toolbar" and d.target==self.forgeSelection and d.key=="dock") then
  local key=(d.path or d.label)..":"..d.kind..":"..tostring(d.advanced); if not selected[key] then selected[key]=true; rows[#rows+1]=d end
 end end
 if f.zoneView then f.zoneView:Hide() end
 for _,card in ipairs(f.cards) do card:Hide() end
 for _,row in ipairs(f.rows) do row:Hide() end
 f.pageTitle:SetText(query~="" and "Search results" or page.label); f.pageNote:SetText(query~="" and "Choose a result to open its page and highlight the setting." or page.desc)
 f.profile.text:SetText("Profile: "..tostring(ChatSmithingDB.profile)); f.scope:SetText(""); f.scope:Show(); f.collection:Hide(); f.preview:Hide(); if f.itemPicker then f.itemPicker:Hide() end
 local outerWidth=math.max(280,f.body:GetWidth()); local width=outerWidth
 local collection,current,choose=self:ConfigCollection(page,all)
 local compact=collection and self.forge.ui.collectionMode~="list"
 f.body:ClearAllPoints(); f.body:SetPoint("TOPLEFT",f,"TOPLEFT",200,collection and not compact and -174 or -148); f.body:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-14,46)
 if query~="" then
  rows={}; for _,d in ipairs(all) do if d.kind~="heading" and self:ConfigMatch(d,query) then rows[#rows+1]=d end end
  local seen={}; local unique={}; for _,d in ipairs(rows) do local key=d.page..":"..(d.path or d.label); if not seen[key] then seen[key]=true; unique[#unique+1]=d end end; rows=unique
  for _,d in ipairs(self.configDefinitions or {}) do
   local key=d.page..":"..(d.path~="" and d.path or d.label)
   if not seen[key] and self:ConfigMatch(d,query) then seen[key]=true; rows[#rows+1]=d end
  end
  self.configSearchResults=rows
  f.content:ClearAllPoints(); f.content:SetPoint("TOPLEFT",f.body,"TOPLEFT",0,0); f.content:SetPoint("BOTTOMRIGHT",f.body,"BOTTOMRIGHT",0,0); f.content:SetWidth(outerWidth)
 else
  if compact then
   f.scope:Hide(); f.collection:SetItems(collection,current,choose)
   if not f.itemPicker then
    f.itemPicker=self:ConfigButton(f.body,"",400,28); f.itemPicker.arrow=f.itemPicker:CreateTexture(nil,"OVERLAY"); f.itemPicker.arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up"); f.itemPicker.arrow:SetWidth(18); f.itemPicker.arrow:SetHeight(18); f.itemPicker.arrow:SetPoint("RIGHT",f.itemPicker,"RIGHT",-3,0)
   end
   local label=current; for _,item in ipairs(collection) do if item.value==current then label=item.label end end
   local c=self:GetChromePalette("settings").icon; f.itemPicker.arrow:SetVertexColor(c[1],c[2],c[3],1)
   f.itemPicker:ClearAllPoints(); f.itemPicker:SetPoint("TOPLEFT",f.body,"TOPLEFT",0,0); f.itemPicker:SetWidth(math.min(360,outerWidth-20)); f.itemPicker.text:SetWidth(f.itemPicker:GetWidth()-34); f.itemPicker.text:SetText(label and ("Selected: "..tostring(label)) or "Choose an item / create one below"); f.itemPicker:Show()
   f.itemPicker:SetScript("OnClick",function(anchor) CS:ForgeDropdown(anchor,collection,current,function(value) for _,item in ipairs(collection) do if item.value==value then choose(item); break end end end) end)
   f.content:ClearAllPoints(); f.content:SetPoint("TOPLEFT",f.body,"TOPLEFT",0,-38); f.content:SetPoint("BOTTOMRIGHT",f.body,"BOTTOMRIGHT",0,0); f.content:SetWidth(outerWidth)
  elseif collection then
   f.collection:Show(); local wide=outerWidth>=640
   f.collection:ClearAllPoints(); f.content:ClearAllPoints()
   if wide then
    f.collection:SetPoint("TOPLEFT",f.body,"TOPLEFT",0,0); f.collection:SetPoint("BOTTOMLEFT",f.body,"BOTTOMLEFT",0,0); f.collection:SetWidth(176); f.collection:SetHeight(f.body:GetHeight()); width=outerWidth-190
    f.content:SetPoint("TOPLEFT",f.body,"TOPLEFT",190,0); f.content:SetPoint("BOTTOMRIGHT",f.body,"BOTTOMRIGHT",0,0)
   else
    f.collection:SetPoint("TOPLEFT",f.body,"TOPLEFT",0,0); f.collection:SetPoint("TOPRIGHT",f.body,"TOPRIGHT",0,0); f.collection:SetWidth(outerWidth); f.collection:SetHeight(94)
    f.content:SetPoint("TOPLEFT",f.body,"TOPLEFT",0,-104); f.content:SetPoint("BOTTOMRIGHT",f.body,"BOTTOMRIGHT",0,0)
   end
   f.collection:SetItems(collection,current,choose)
   local label=current; for _,item in ipairs(collection) do if item.value==current then label=item.label end end
   f.scope:SetText(current and ("Selected: "..tostring(label)) or "Create an item to begin")
  else f.content:ClearAllPoints(); f.content:SetPoint("TOPLEFT",f.body,"TOPLEFT",0,0); f.content:SetPoint("BOTTOMRIGHT",f.body,"BOTTOMRIGHT",0,0) end
  f.content:SetWidth(width)
 end
 if query=="" then self:LayoutConfigPageTools(page,width) elseif f.workflowBar then f.workflowBar:Hide() end
 width=math.max(240,width-24); f.content.child:SetWidth(width)
 local y,index=0,0
 if query=="" and page.preview and page.preview~="zones" then
  local pinned=self.forge.ui.pinPreviews~=false
  local _,_,_,px,py=f.content:GetPoint(); px,py=px or 0,py or 0
  f.preview._csPinned=pinned; f.preview._csPinnedX=px; f.preview._csPinnedY=py; f.preview:SetParent(pinned and f.body or f.content.child)
  f.preview:ClearAllPoints(); f.preview:SetPoint("TOPLEFT",pinned and f.body or f.content.child,"TOPLEFT",pinned and px or 0,pinned and py or 0); f.preview:SetWidth(width); f.preview:SetHeight(120); f.preview.sample:SetWidth(width-24); f.preview.sample:SetHeight(40); f.preview:Show(); self:UpdateConfigPreview()
  if pinned then f.content:ClearAllPoints(); f.content:SetPoint("TOPLEFT",f.body,"TOPLEFT",px,py-f.preview:GetHeight()-12); f.content:SetPoint("BOTTOMRIGHT",f.body,"BOTTOMRIGHT",0,0) else y=f.preview:GetHeight()+12 end
 elseif query=="" and page.preview=="zones" then y=y+self:RenderConfigZones(width,y) end
 if query~="" then
  for _,d in ipairs(rows) do
   index=index+1; local row=f.rows[index] or self:CreateForgeOptionRow(f.content.child); f.rows[index]=row
   -- Page rows live in collapsible cards. Search results must leave those
   -- hidden parents, even when the row already exists in the shared pool.
   row:SetParent(f.content.child)
   local target=d; local rendered={label=d.label,kind="action",button=self:ConfigPage(d.page).label.." / "..d.label,desc=d.desc,run=function()
    local placement=CS.configPlacement[target.uid];local section=target.advanced and "Advanced" or target.section or placement and placement.section or "Settings"
    CS.forge.ui.collapsedSections[target.page..":"..section]=nil;if target.advanced then CS.configAdvanced=true end
    CS:SetControlPage(target.page);CS:HighlightConfigControl(target.uid)
   end}
   y=y+self:RenderForgeRow(row,rendered,y,width)
  end
  if #rows==0 then f.empty:SetText("No matching settings. Try font, resize, button, color or archive."); f.empty:Show() else f.empty:Hide() end
 else
  f.empty:Hide(); local sections,order={},{}
  for _,d in ipairs(rows) do
   local lifted=d.selection and d.selection==page.collection or page.id=="dictionaries" and d.path=="writing.language" or page.id=="toolbar" and d.target==self.forgeSelection and d.key=="dock"
   if not lifted and d.kind~="heading" then
    local section=d.advanced and "Advanced" or d.section or "Settings"
    if not sections[section] then sections[section]={}; order[#order+1]=section end; sections[section][#sections[section]+1]=d
   end
  end
  local cardIndex=0
  for _,name in ipairs(order) do
   cardIndex=cardIndex+1; local card=f.cards[cardIndex]
   if not card then card=CreateFrame("Frame",nil,f.content.child); card.title=self:ConfigText(card,"",13,"title"); card.title:SetPoint("TOPLEFT",card,"TOPLEFT",12,-10); card.title:SetHeight(20); f.cards[cardIndex]=card end
   card:ClearAllPoints(); card:SetPoint("TOPLEFT",f.content.child,"TOPLEFT",0,-y); card:SetWidth(width); card.title:SetWidth(width-24); card.title:SetText(name); self:ApplyBackdrop(card,{.035,.052,.073,.96},{.1,.18,.24,.6}); card:Show()
   local collapseKey=page.id..":"..name; local collapsed=self.forge.ui.collapsedSections[collapseKey]
   if not card.fold then card.fold=self:ConfigButton(card,"",width-16,24); card.fold:SetPoint("TOPLEFT",card,"TOPLEFT",8,-7) end
   card.title:Hide(); card.fold:SetWidth(width-16)
   -- Pooled headings must follow the current width, not their creation width.
   card.fold.text:ClearAllPoints(); card.fold.text:SetPoint("LEFT",card.fold,"LEFT",8,0); card.fold.text:SetWidth(math.max(20,card.fold:GetWidth()-16))
   card.fold.text:SetText((collapsed and "+ " or "- ")..name); card.fold.text:SetJustifyH("LEFT")
   card.fold:SetScript("OnClick",function() CS.forge.ui.collapsedSections[collapseKey]=not CS.forge.ui.collapsedSections[collapseKey]; CS:BuildForgePage() end)
    local cy=40; local column=0; local rowHeight=0; local cell=math.floor((width-36)/2); local columns=(self.forge.ui.pairedControls and width>=680 or page.id=="broadcast" and width>=460) and 2 or 1
   if collapsed then cy=30
   elseif name=="Advanced" and not self.configAdvanced then
    index=index+1; local widget=f.rows[index] or self:CreateForgeOptionRow(card); f.rows[index]=widget; widget:SetParent(card)
    cy=cy+self:RenderForgeRow(widget,{kind="action",label="Show advanced settings",desc="Optional manual paths and diagnostic controls.",run=function() CS.configAdvanced=true; CS:BuildForgePage() end},cy,width-24)
   else
    for _,d in ipairs(sections[name]) do
    local full=d.fullWidth or d.kind=="info" or d.kind=="font" or d.kind=="background" or d.kind=="text" and (d.label=="Message" or d.label=="Emote or command" or d.label=="Contains text" or d.label=="Match text")
     if full and column>0 then cy=cy+rowHeight; column=0; rowHeight=0 end
     index=index+1; local widget=f.rows[index] or self:CreateForgeOptionRow(card); f.rows[index]=widget; widget:SetParent(card)
     local w=full and width-24 or columns==2 and cell or width-24
     if d.maxWidth then w=math.min(w,d.maxWidth) end
     if columns==1 and not full then w=math.min(w,500) end
     local h=self:RenderForgeRow(widget,d,cy,w); widget:ClearAllPoints(); widget:SetPoint("TOPLEFT",card,"TOPLEFT",12+(columns==2 and column*(cell+12) or 0),-cy)
     if full or columns==1 then cy=cy+h else rowHeight=math.max(rowHeight,h); column=column+1; if column==columns then cy=cy+rowHeight; rowHeight=0; column=0 end end
    end
    if column>0 then cy=cy+rowHeight end
   end
   card:SetHeight(cy+10); y=y+cy+22
  end
 end
 for i=index+1,#f.rows do f.rows[i]:Hide() end
 f.content.child:SetHeight(math.max(1,y)); f.content:UpdateRange(); self:RenderConfigNavigation(); self:ApplyControlTheme(); self.configBuilding=nil
end
function CS:HighlightConfigControl(uid)
 for _,row in ipairs(self.controlFrame.rows) do if row:IsShown() and row.descriptor.uid==uid then
  self:ApplyBackdrop(row,{.06,.18,.25,.8},self:GetChromePalette("settings").hover)
  local top=self.controlFrame.content.child:GetTop()-row:GetTop(); self.controlFrame.content.bar:SetValue(math.max(0,top-10)); self.configHighlighted=row; return true
 end end
 if not self.configAdvanced then self.configAdvanced=true; self:BuildForgePage(); return self:HighlightConfigControl(uid) end
 self:ForgeStatus("Select or create an item on this page to edit that setting.",true)
end
function CS:RefreshConfigValues()
 local f=self.controlFrame; if not f or not f:IsShown() then return end
 for _,row in ipairs(f.rows) do
  if row:IsShown() and row.descriptor and not row.edit:HasFocus() then
   local points={row:GetPoint()}; local d=row.descriptor; local w=row:GetWidth(); self:RenderForgeRow(row,d,0,w); row:ClearAllPoints(); row:SetPoint(unpack(points))
  end
 end
 self:ApplyControlTheme(); self:UpdateConfigPreview()
end
function CS:RefreshControlCenter()
 if not self.controlFrame or not self.controlFrame:IsShown() then return end
 if self.configCommitting then return end
 self:BuildForgePage()
end
function CS:ApplyControlTheme()
 local f=self.controlFrame; if not f or not self.forge then return end
 local p=self:GetChromePalette("settings"); local theme=self:GetForgeUITheme()
 self:ApplyBackdrop(f,{theme.bg[1],theme.bg[2],theme.bg[3],F.Clamp(self.forge.ui.opacity or .98,.4,1)},p.buttonBorder)
 self:ApplyBackdrop(f.nav,{.02,.031,.045,1},{.08,.14,.20,1}); self:ApplyBackdrop(f.search,{.015,.025,.04,1},p.buttonBorder)
 if f.preview then self:ApplyBackdrop(f.preview,{.02,.035,.05,1},p.buttonBorder) end
 self:SetChromeText(f.title,"title",f); self:SetChromeText(f.pageTitle,"title",f)
 f:SetScale(self:GetConfigEffectiveScale())
end
function CS:GetConfigEffectiveScale()
 local f=self.controlFrame; local w=f and math.max(660,f:GetWidth()) or 660; local h=f and math.max(440,f:GetHeight()) or 440
 return math.max(.25,math.min(F.Clamp(self.forge.ui.scale,.7,1.3),(UIParent:GetWidth()-24)/w,(UIParent:GetHeight()-24)/h))
end
function CS:CreateControlCenter()
 if self.controlFrame then return end
 local cfg=self.db.control; local f=CreateFrame("Frame","ChatSmithing_ControlCenter",UIParent); self.controlFrame=f; self.controlUI={}; f.rows={}; f.cards={}; f._csChromeScope="settings"
 f:SetMovable(true); f:SetResizable(true); f:SetClampedToScreen(true); f:SetFrameStrata("DIALOG"); f:EnableMouse(true)
 f:SetWidth(F.Clamp(cfg.width or 1040,660,1600)); f:SetHeight(F.Clamp(cfg.height or 720,440,1100)); f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",cfg.x or 100,cfg.y or 80)
 f:SetMinResize(660,440); f:SetMaxResize(1600,1100)
 f.title=self:ConfigText(f,"ChatSmithing Settings",16,"title"); f.title:SetPoint("TOPLEFT",f,"TOPLEFT",18,-16); f.title:SetHeight(24); f.title:SetWidth(250)
 f.header=CreateFrame("Frame",nil,f); f.header:SetPoint("TOPLEFT",f,"TOPLEFT",0,0); f.header:SetPoint("TOPRIGHT",f,"TOPRIGHT",-260,0); f.header:SetHeight(46); f.header:EnableMouse(true)
 f.header:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then f:StartMoving() end end); f.header:SetScript("OnMouseUp",function() f:StopMovingOrSizing(); CS:SaveControlGeometry() end)
 f.close=self:ConfigButton(f,"X",28,26,function() f:Hide() end); f.close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-12,-12)
 f.profile=self:ConfigButton(f,"Profile",190,26,function(b)
  local items={}; for _,name in ipairs(F.Keys(ChatSmithingDB.profiles)) do items[#items+1]={label=name,value=name} end
  CS:ForgeDropdown(b,items,ChatSmithingDB.profile,function(name) local ok,err=CS:ApplyProfile(name); if not ok then CS:ForgeStatus(err,false) end end)
 end); f.profile:SetPoint("RIGHT",f.close,"LEFT",-10,0)
 f.search=self:CreateEditBox(f,350,28); f.search:SetPoint("TOPLEFT",f,"TOPLEFT",18,-52); f.search:SetPoint("TOPRIGHT",f,"TOPRIGHT",-54,-52)
 f.clearSearch=self:ConfigButton(f,"X",28,28,function() f.search:SetText(""); f.search:ClearFocus(); CS:BuildForgePage() end); f.clearSearch:SetPoint("LEFT",f.search,"RIGHT",6,0)
 self:ConfigTip(f.search,"Search settings","Find settings by name, description, category or common words such as typeface and resize.")
 f.searchTimer=CreateFrame("Frame"); f.searchTimer:Hide(); f.searchTimer:SetScript("OnUpdate",function(owner) if GetTime()>=(owner.due or 0) then owner:Hide(); CS:BuildForgePage(); f.content.bar:SetValue(0) end end)
 f.search:SetScript("OnTextChanged",function(edit) if not edit._forgeReset then f.searchTimer.due=GetTime()+.12; f.searchTimer:Show() end end)
 f.search:SetScript("OnEscapePressed",function(edit) if edit:GetText()~="" then edit:SetText(""); CS:BuildForgePage() else edit:ClearFocus() end end)
 f.nav=self:ForgeScroll(f,188,400); f.nav:SetPoint("TOPLEFT",f,"TOPLEFT",12,-94); f.nav:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",12,46)
 f.navButtons={}; for _,page in ipairs(self.configPages) do local b=self:ConfigButton(f.nav.child,page.label,164,27); b:Hide(); f.navButtons[page.id]=b end
 f.pageTitle=self:ConfigText(f,"",16,"title"); f.pageTitle:SetPoint("TOPLEFT",f,"TOPLEFT",218,-98); f.pageTitle:SetPoint("RIGHT",f,"RIGHT",-24,0); f.pageTitle:SetHeight(24)
 f.pageNote=self:ConfigText(f,"",11,"muted"); f.pageNote:SetPoint("TOPLEFT",f,"TOPLEFT",218,-126); f.pageNote:SetPoint("RIGHT",f,"RIGHT",-24,0); f.pageNote:SetHeight(28)
 f.scope=self:ConfigText(f,"",11,"title"); f.scope:SetPoint("TOPLEFT",f,"TOPLEFT",218,-156); f.scope:SetHeight(18); f.scope:SetWidth(500)
 f.scope:SetPoint("RIGHT",f,"RIGHT",-24,0)
 f.body=CreateFrame("Frame",nil,f); f.body:SetPoint("TOPLEFT",f,"TOPLEFT",212,-180); f.body:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-14,52)
 f.content=self:ForgeScroll(f.body,760,400); f.collection=self:CreateConfigList(f.body)
 f.preview=CreateFrame("Frame",nil,f.content.child); f.preview.title=self:ConfigText(f.preview,"Sample preview",11,"muted"); f.preview.title:SetPoint("TOPLEFT",f.preview,"TOPLEFT",12,-8); f.preview.title:SetHeight(18); f.preview.title:SetWidth(250)
 f.preview.sample=self:ConfigText(f.preview,"",12); f.preview.sample:SetPoint("TOPLEFT",f.preview,"TOPLEFT",12,-30)
 f.empty=self:ConfigText(f.content.child,"",12,"muted"); f.empty:SetPoint("TOPLEFT",f.content.child,"TOPLEFT",12,-12); f.empty:SetWidth(450); f.empty:SetHeight(60); f.empty:Hide()
 f.empty:SetPoint("RIGHT",f.content.child,"RIGHT",-8,0)
 f.status=self:ConfigText(f,"Changes apply immediately",11,"muted"); f.status:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",18,17); f.status:SetPoint("RIGHT",f,"RIGHT",-280,0); f.status:SetHeight(20)
 f.undo=self:ConfigButton(f,"Undo",64,26,function() CS:UndoConfigChange() end); f.undo:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-190,12)
 f.reset=self:ConfigButton(f,"Reset this page",138,26,function() CS:ResetConfigSection() end); f.reset:SetPoint("LEFT",f.undo,"RIGHT",8,0)
 f.resize=CreateFrame("Frame",nil,f); f.resize:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-2,2); f.resize:SetWidth(18); f.resize:SetHeight(18); f.resize:EnableMouse(true)
 local tex=f.resize:CreateTexture(nil,"ARTWORK"); tex:SetAllPoints(f.resize); tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
 f.resize:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then f:StartSizing("BOTTOMRIGHT") end end); f.resize:SetScript("OnMouseUp",function() f:StopMovingOrSizing(); CS:SaveControlGeometry(); CS:BuildForgePage() end)
 f.drawer=CreateFrame("Frame",nil,f); f.drawer:SetPoint("BOTTOM",f,"BOTTOM",0,1); f.drawer:SetWidth(80); f.drawer:SetHeight(9); f.drawer:EnableMouse(true)
 f.drawer.line=f.drawer:CreateTexture(nil,"ARTWORK"); f.drawer.line:SetTexture("Interface\\Buttons\\WHITE8X8"); f.drawer.line:SetWidth(56); f.drawer.line:SetHeight(2); f.drawer.line:SetPoint("CENTER",f.drawer,"CENTER",0,0)
 f.drawer:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then f:StartSizing("BOTTOM") end end); f.drawer:SetScript("OnMouseUp",function() f:StopMovingOrSizing(); CS:SaveControlGeometry(); CS:BuildForgePage() end)
 f.layoutTimer=CreateFrame("Frame"); f.layoutTimer:Hide(); f.layoutTimer:SetScript("OnUpdate",function(owner) owner:Hide(); CS:BuildForgePage() end)
 f:SetScript("OnSizeChanged",function() if f.body and not CS.configBuilding then f.layoutTimer:Show() end end)
 f:SetScript("OnHide",function()
  CS:ConfigSaveScroll(); CS:SaveControlGeometry(); CS:DismissTransientMenus(); f.search:ClearFocus(); f.searchTimer:Hide(); f.layoutTimer:Hide()
  for _,row in ipairs(f.rows) do if row.edit:HasFocus() then CS:CommitConfigEdit(row); row.edit:ClearFocus() end end
  CS:EndConfigLayoutMode()
 end)
 self:RegisterEscapeMenu(f); self:ApplyControlTheme(); f:Hide()
end
local show=CS.ShowControlCenter
function CS:ShowControlCenter()
 if not self.controlFrame then self:CreateControlCenter() end
 local f=self.controlFrame; local scale=self:GetConfigEffectiveScale()
 local maxW=math.max(460,UIParent:GetWidth()/scale-24); local maxH=math.max(320,UIParent:GetHeight()/scale-24)
 f:SetMinResize(math.min(660,maxW),math.min(440,maxH)); f:SetWidth(math.min(f:GetWidth(),maxW)); f:SetHeight(math.min(f:GetHeight(),maxH))
 self.configPage=self:ConfigPage(self.forge.ui.page).id; self.configExpanded=self:ConfigPage(self.configPage).group
 f:Show(); if f.Raise then f:Raise() end; self:BuildForgePage()
end
