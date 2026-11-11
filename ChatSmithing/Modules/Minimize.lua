-- Session visibility state; the restore button never replaces the full frame.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolution("minimize",{button=true,placement="custom",x=0,y=0,placed=false,size=30,opacity=1,combat=false,duel=false,auxiliary=true},function(c)
 for _,key in ipairs({"button","placed","combat","duel","auxiliary"}) do if type(c[key])~="boolean" then return nil,"Invalid minimize switch" end end
 if not CS:EvolutionChoice(c.placement,{"custom","top_left","top_right","bottom_left","bottom_right"}) or not CS:EvolutionNumber(c.x,-10000,10000) or not CS:EvolutionNumber(c.y,-10000,10000) or not CS:EvolutionNumber(c.size,24,52) or not CS:EvolutionNumber(c.opacity,.2,1) then return nil,"Invalid restore button placement" end
 return true
end)
local function options(self) return self:GetEvolution("minimize") end
local function state(self) if not self.chatMinimize then self.chatMinimize={active=false,manual=false,override=false} end;return self.chatMinimize end
function CS:IsChatMinimized() return self.chatMinimize and self.chatMinimize.active or false end
function CS:MinimizeInputIsOpen()
 local edit=self.frameDB and self.frameDB.nativeInputMode and self:GetNativeEditBox()
 return edit and edit.IsShown and edit:IsShown() and edit.HasFocus and edit:HasFocus() or false
end
function CS:LayoutChatRestoreButton()
 local s=state(self);local c=options(self);local b=self.chatRestoreButton
 if not s.active or not c.button or s.clean then if b then b:Hide() end;return end
 if not b then
  b=self:CreateButton(UIParent,"CS",30,30);self.chatRestoreButton=b;b:SetFrameStrata("DIALOG");b:SetMovable(true);b:SetClampedToScreen(true);b:RegisterForDrag("LeftButton");b:RegisterForClicks("LeftButtonUp","RightButtonUp")
  b.badge=self:CreateText(b,"*","CENTER");b.badge:SetPoint("TOPRIGHT",b,"TOPRIGHT",1,4);b.badge:SetWidth(10);b.badge:SetHeight(12);b.badge:Hide()
  b:SetScript("OnDragStart",function(owner) owner.dragging=true;owner:StartMoving() end)
  b:SetScript("OnDragStop",function(owner)
   owner:StopMovingOrSizing();owner.dragging=nil;owner.suppressClickUntil=GetTime()+.15;local o=options(CS);local scale=owner:GetEffectiveScale()/math.max(.01,UIParent:GetEffectiveScale());o.x,o.y=owner:GetLeft()*scale,owner:GetBottom()*scale;o.placement="custom";o.placed=true
  end)
  b:SetScript("OnClick",function(owner,button)
   if owner.dragging or GetTime()<(owner.suppressClickUntil or 0) then return end
   if button=="RightButton" then CS:ForgeDropdown(owner,{{label="Restore chat",value="restore"},{label="Hide this button (use /cs restore)",value="clean"},{label="Minimize settings",value="settings"}},nil,function(v) if v=="restore" then CS:RestoreMinimizedChat() elseif v=="clean" then state(CS).clean=true;owner:Hide() else CS:ShowControlCenter();CS:SetControlPage("window") end end)
   else CS:RestoreMinimizedChat() end
  end)
  b._csChatRestore=true;self:SetSimpleTooltip(b,"Restore ChatSmithing","Click to restore the full chat at its original position. Drag this button independently. Right-click for clean-screen mode and settings. /cs restore always brings chat back.")
 end
 b:ClearAllPoints();b:SetWidth(c.size);b:SetHeight(c.size);b:SetAlpha(c.opacity)
 if c.placement=="custom" then
  if not c.placed then local f=self.mainWindow;local scale=f:GetEffectiveScale()/math.max(.01,UIParent:GetEffectiveScale());c.x=F.Clamp((f:GetRight()-c.size)*scale,0,UIParent:GetWidth()-c.size);c.y=F.Clamp((f:GetTop()-c.size)*scale,0,UIParent:GetHeight()-c.size);c.placed=true end
  b:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",F.Clamp(c.x,0,math.max(0,UIParent:GetWidth()-c.size)),F.Clamp(c.y,0,math.max(0,UIParent:GetHeight()-c.size)))
 else local point=({top_left="TOPLEFT",top_right="TOPRIGHT",bottom_left="BOTTOMLEFT",bottom_right="BOTTOMRIGHT"})[c.placement];b:SetPoint(point,UIParent,point,c.placement:find("left",1,true) and 12 or -12,c.placement:find("top",1,true) and -12 or 12) end
 local family=self.forge.appearance.iconFamily;if family=="legacy" then family="line" end;self:ApplyUtilityGlyph(b,"restore",family)
 if s.newMessages then b.badge:Show() else b.badge:Hide() end;b:Show()
end
function CS:EnforceChatMinimize()
 local s=state(self);if not s.active or s.applying then return end;s.applying=true
 if self.mainWindow then self.mainWindow:Hide() end
 for _,p in pairs(self.forgePanes or {}) do p:Hide() end
 if options(self).auxiliary then
  for _,key in ipairs({"transcriptFrame","journalFrame","forgeCombatView","bookmarksFrame","forgePopup","stashFrame","forgeText","searchFrame","sentHistoryMenu","customEmoteMenu"}) do local f=self[key];if f then f:Hide() end end
  self:DismissTransientMenus();self:HideChatHyperlinkTooltip("minimize")
 end
 s.applying=nil;self:LayoutChatRestoreButton()
end
function CS:MinimizeChat(reason,clean)
 local s=state(self);reason=reason or "manual"
 if self:MinimizeInputIsOpen() then if reason=="manual" then s.pending=true;s.pendingClean=clean;self:ToolStatus("Minimize queued: finish or close the Blizzard input box (Escape). Your draft and chat commands are preserved.",true) end;return false end
 if reason~="manual" and (s.override or not s.active and (not self.mainWindow or not self.mainWindow:IsShown())) then return false end
 if not s.active then s.panes={};for id,p in pairs(self.forgePanes or {}) do s.panes[id]=p:IsShown() end end
 s.active=true;s.pending=nil;s.newMessages=nil
 if reason=="manual" then s.manual=true;s.clean=clean==true else s.auto=true end
 if self.mainWindow and self.mainWindow.input then self.mainWindow.input:ClearFocus() end
 self:EnforceChatMinimize();if clean and self.controlFrame then self.controlFrame:Hide() end;return true
end
function CS:RestoreMinimizedChat(automatic)
 local s=state(self);s.pending=nil
 if automatic and s.manual then return false end
 local was=s.active;s.active=false;s.manual=false;s.auto=false;s.clean=nil;s.newMessages=nil
 if not automatic then s.override=true end
 if self.chatRestoreButton then self.chatRestoreButton:Hide() end
 if self.mainWindow then self.mainWindow:Show();self.frameDB.shown=true end
 if was then
  self:LayoutMainWindow();self:RefreshMessages()
  for id,p in pairs(self.forgePanes or {}) do if s.panes and s.panes[id]==false then p:Hide() end end
 end
 s.panes=nil;return true
end
function CS:ToggleChatMinimize() if self:IsChatMinimized() then return self:RestoreMinimizedChat() else return self:MinimizeChat("manual") end end
function CS:EvaluateAutoMinimize()
 if not self.forge or not self.mainWindow then return end
 local c,s=options(self),state(self);local active=c.combat and InCombatLockdown and InCombatLockdown() or c.duel and s.inDuel
 if not active then s.override=false;if s.active and s.auto and not s.manual then self:RestoreMinimizedChat(true) end
 elseif not s.override and not s.manual and not self:MinimizeInputIsOpen() and not (self.mainWindow.input and self.mainWindow.input.HasFocus and self.mainWindow.input:HasFocus()) then self:MinimizeChat("auto") end
end
local layout=CS.LayoutMainWindow
function CS:LayoutMainWindow(...) local v=layout(self,...);if self.forge then self:EnforceChatMinimize() end;return v end
local panes=CS.LayoutForgePanes
function CS:LayoutForgePanes(...) local v=panes(self,...);if self:IsChatMinimized() then for _,p in pairs(self.forgePanes or {}) do p:Hide() end end;return v end
local input=CS.OpenInput
function CS:OpenInput(...) if self:IsChatMinimized() then self:RestoreMinimizedChat() end;state(self).pending=nil;return input(self,...) end
function CS:InstallMinimizeNativeHooks()
 local e=self:GetNativeEditBox()
 if e and e.HookScript and not e._csMinimizeHook then
  e._csMinimizeHook=true;e:HookScript("OnShow",function() if CS:IsChatMinimized() then CS:RestoreMinimizedChat() end;state(CS).pending=nil end)
  e:HookScript("OnHide",function() local s=state(CS);if s.pending then CS:MinimizeChat("manual",s.pendingClean) else CS:EvaluateAutoMinimize() end end)
 end
end
local hooks=CS.InstallNativeEditBoxHooks
function CS:InstallNativeEditBoxHooks(...) local result=hooks(self,...);self:InstallMinimizeNativeHooks();return result end
local notify=CS.ShowForgeNotification
function CS:ShowForgeNotification(...) if not self:IsChatMinimized() then return notify(self,...) end end
local added=CS.ForgeRecordAdded
function CS:ForgeRecordAdded(id,record)
 added(self,id,record);local s=state(self)
 if s.active and not s.newMessages and not (type(record)=="table" and record.restored) then s.newMessages=true;if self.chatRestoreButton and self.chatRestoreButton.badge then self.chatRestoreButton.badge:Show() end end
end
local shown=CS.IsControlShown
function CS:IsControlShown(id) if id=="header:tool_minimize" and (self.forge.workspace.controls.hidden or {})[id]==nil then return true end;return shown(self,id) end
local order=CS.GetControlOrder
function CS:GetControlOrder(side,...)
 local list=order(self,side,...);local id="header:tool_minimize";local c=self.forge.workspace.controls
 if side=="top_right" and not c.docks[id] then
  local explicit=false;for _,ids in pairs(c.order) do for _,key in ipairs(ids) do if key==id then explicit=true end end end
  if not explicit then local mini;for i=#list,1,-1 do if list[i].id==id then mini=table.remove(list,i);break end end
   if mini then local at=#list+1;for i,entry in ipairs(list) do if entry.id=="header:clear" then at=i;break end end;table.insert(list,at,mini) end
  end
 end
 return list
end
CS.utilityActions[#CS.utilityActions+1]={id="minimize",label="Minimize chat",short="Min",glyph="minimize",action="minimizechat"}
local action=CS.ForgeHeaderAction
function CS:ForgeHeaderAction(kind,...) if kind=="minimizechat" then return self:ToggleChatMinimize() end;return action(self,kind,...) end
CS:RegisterEvolutionInitializer(function(self)
 local s=state(self);local f=CreateFrame("Frame");self.chatMinimizeEvents=f
 for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","DUEL_REQUESTED","DUEL_INBOUNDS","DUEL_OUTOFBOUNDS","DUEL_FINISHED","PLAYER_ENTERING_WORLD"}) do f:RegisterEvent(event) end
 f:SetScript("OnEvent",function(_,event) if event=="DUEL_REQUESTED" or event=="DUEL_INBOUNDS" or event=="DUEL_OUTOFBOUNDS" then s.inDuel=true elseif event=="DUEL_FINISHED" or event=="PLAYER_ENTERING_WORLD" then s.inDuel=false end;self:EvaluateAutoMinimize() end)
 if self.mainWindow then self.mainWindow:HookScript("OnShow",function() if self:IsChatMinimized() and not s.applying then self:RestoreMinimizedChat() end end) end
 if self.mainWindow and self.mainWindow.input then self.mainWindow.input:HookScript("OnEditFocusLost",function() self:EvaluateAutoMinimize() end) end
 self:InstallMinimizeNativeHooks();self:EvaluateAutoMinimize()
end)
CS:RegisterEvolutionApply(function(self) self:EvaluateAutoMinimize();self:LayoutChatRestoreButton() end)
CS:RegisterEvolutionRows(function(self,page)
 if page~="window" then return {} end
 local rows={};local function add(label,kind,key,desc,lo,hi,values) local d=self:EvolutionRow(label,kind,"evolution.minimize."..key,"Minimize & restore",desc,lo,hi);d.values=values;rows[#rows+1]=d end
 add("Show restore button","toggle","button","Keep a small independent button while minimized. Off gives a clean screen; /cs restore or the keybinding restores chat.")
 add("Restore button placement","select","placement","Drag the small button for custom placement. Moving it never moves the full chat.",nil,nil,{{label="Movable / custom",value="custom"},{label="Top left corner",value="top_left"},{label="Top right corner",value="top_right"},{label="Bottom left corner",value="bottom_left"},{label="Bottom right corner",value="bottom_right"}})
 add("Restore button size","number","size","Independent of the full chat size.",24,52)
 add("Restore button opacity","number","opacity","The restore button shows a small activity mark, without message text.",.2,1);rows[#rows].fractional=true
 add("Auto-minimize in combat","toggle","combat","Off by default. Restores when combat ends if automatic minimizing hid it. Your manual restore wins for the rest of that combat.")
 add("Auto-minimize on duel requests","toggle","duel","Off by default. Hide from the duel request through the countdown/fight; restore when the duel ends or is cancelled. Manual minimizing stays minimized.")
 add("Close auxiliary CS windows when minimized","toggle","auxiliary","Close Transcript, archive, bookmarks and CS popups too. They stay closed on restore. Settings remain available. Other addons and Blizzard chat keep their own visibility.")
 rows[#rows+1]={kind="action",label="Minimize chat now",section="Minimize & restore",run=function() self:MinimizeChat("manual") end}
 rows[#rows+1]={kind="action",label="Clean screen (no restore button)",section="Minimize & restore",desc="Use /cs restore or the keybinding afterward. Opening chat input also restores CS.",run=function() self:MinimizeChat("manual",true) end}
 rows[#rows+1]={kind="action",label="Restore chat now",section="Minimize & restore",run=function() self:RestoreMinimizedChat() end}
 rows[#rows+1]={kind="info",label="Separate positions, continuous capture",section="Minimize & restore",desc="The full chat's position and size never change. Capture, retained history, bookmarks and configured schedules continue. Minimize is session-only; reload restores the workspace. Typing restores chat; existing Blizzard input is allowed to close before minimizing. No native Enter or slash handlers are replaced."}
 return rows
end)
CS:RegisterEvolutionCommand("minimize",function(self,args) return self:MinimizeChat("manual",F.Lower(F.Trim(args))=="clean") end,"/cs minimize [clean]: minimize the CS workspace; clean also hides the restore button")
CS:RegisterEvolutionCommand("restore",function(self) return self:RestoreMinimizedChat() end,"/cs restore: restore the full CS workspace")
CS:RegisterEvolutionCommand("minitoggle",function(self) return self:ToggleChatMinimize() end,"/cs minitoggle: toggle minimize/restore")
_G.BINDING_NAME_CHATSMITHING_MINIMIZE="Minimize / restore chat"
