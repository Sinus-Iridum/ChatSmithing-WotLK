-- Toolbar docks, transient menus and bounded resize work for original 30300.
local CS,F=ChatSmithing,ChatSmithing.Forge
local zones={"left","right","top_left","top_center","top_right"}
CS.controlZones=zones
CS.controlZoneNames={left="Left",right="Right",top_left="Top Left",top_center="Top Center",top_right="Top Right"}
local function topZone(zone) return zone and zone:match("^top_")~=nil end
local function validZone(zone) return CS.controlZoneNames[zone]~=nil end
local function emptyControls() return {docks={},order={top={},left={},right={},top_left={},top_center={},top_right={}}} end

function CS:RegisterEscapeMenu(frame)
    if not frame then return end
    local name=frame.GetName and frame:GetName()
    if name and UISpecialFrames then
        local found=false; for _,key in ipairs(UISpecialFrames) do if key==name then found=true; break end end
        if not found then UISpecialFrames[#UISpecialFrames+1]=name end
    end
end

local function within(frame,parent)
    for i=1,60 do
        if not frame then return false end
        if frame==parent then return true end
        frame=frame.GetParent and frame:GetParent()
    end
    return false
end

function CS:DismissTransientMenus(except)
    local closed=false
    for _,frame in ipairs({self.forgeDropdown or false,self.sentHistoryMenu or false}) do
        if frame and frame~=except and frame:IsShown() then frame:Hide(); closed=true end
    end
    if self.transientMenu and self.transientMenu~=except then self.transientMenu=nil end
    if not except and self.transientWatcher then self.transientWatcher:Hide() end
    return closed
end

function CS:TrackTransientMenu(frame,anchor)
    self:DismissTransientMenus(frame); self:RegisterEscapeMenu(frame)
    frame.anchor=anchor; self.transientMenu=frame
    if not frame._csTransientHook then
        frame._csTransientHook=true
        frame:HookScript("OnHide",function(owner)
            if CS.transientMenu==owner then CS.transientMenu=nil; if CS.transientWatcher then CS.transientWatcher:Hide() end end
        end)
    end
    local edit=GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if edit and edit.HookScript and not edit._csTransientEscape then
        edit._csTransientEscape=true
        edit:HookScript("OnEscapePressed",function() CS:DismissTransientMenus() end)
    end
    if not self.transientWatcher then
        local watcher=CreateFrame("Frame"); self.transientWatcher=watcher
        watcher:SetScript("OnUpdate",function(owner)
            local menu=CS.transientMenu
            if not menu or not menu:IsShown() then owner:Hide(); return end
            if not IsMouseButtonDown then return end
            local down=IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")
            if down and not owner.wasDown then
                local focus=GetMouseFocus and GetMouseFocus()
                if not within(focus,menu) and not within(focus,menu.anchor) then CS:DismissTransientMenus() end
            end
            owner.wasDown=down
        end)
        if WorldFrame and WorldFrame.HookScript then WorldFrame:HookScript("OnMouseDown",function() CS:DismissTransientMenus() end) end
    end
    self.transientWatcher.wasDown=IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) or false
    self.transientWatcher:Show()
end

function CS:CanResizeMainWindow(direction)
    if not self.frameDB then return false end
    if not self.frameDB.locked then return true end
    return direction=="TOP" and self.forge and self.forge.appearance.resizeTopWhileLocked==true or false
end

function CS:GetResizeUpdateMode()
    return self.forge and self.forge.appearance.resizeUpdate=="release" and "release" or "live"
end

function CS:RequestMainLayout()
    if self._forgeLayout or self._layouting or not self.mainWindow then return end
    self._layoutRequestDirty=true
    if not self.mainLayoutTimer then
        local timer=CreateFrame("Frame"); self.mainLayoutTimer=timer; timer:Hide()
        timer:SetScript("OnUpdate",function(owner)
            if CS._mainResizeActive and not CS:CanResizeMainWindow(CS._mainResizeDirection) then CS:EndMainResize();return end
            if CS._mainResizeActive and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then CS:EndMainResize(); return end
            if CS._layoutRequestDirty then
                CS._layoutRequestDirty=nil; CS._allowResizeLayout=true
                CS:LayoutMainWindow(); CS._allowResizeLayout=nil
            end
            if not CS._mainResizeActive then owner:Hide() end
        end)
    end
    self.mainLayoutTimer:Show()
end

-- Release-only mode freezes content inside an actual clipping viewport. Its
-- viewport follows geometry each frame; shrinking never spills into the input.
function CS:FreezeResizeMessages()
    local frames={self.mainWindow}
    for _,pane in pairs(self.forgePanes or {}) do if pane:IsShown() then frames[#frames+1]=pane end end
    self.resizeChatStates=self.resizeChatStates or {}
    for _,frame in ipairs(frames) do
        local chat=frame.chat
        if chat then
            local state=self.resizeChatStates[chat]
            if not state then
                state={parent=chat:GetParent(),width=chat:GetWidth(),height=chat:GetHeight()}
                self.resizeChatStates[chat]=state
            end
            local viewport=frame._csResizeViewport
            if not viewport or viewport:GetObjectType()~="ScrollFrame" then
                viewport=CreateFrame("ScrollFrame",nil,frame); frame._csResizeViewport=viewport
                viewport:EnableMouse(false); viewport.spacer=CreateFrame("Frame",nil,viewport)
                viewport.spacer:SetWidth(1); viewport.spacer:SetHeight(1)
            end
            local points={}
            for i=1,chat:GetNumPoints() do local point={chat:GetPoint(i)}; if point[2]~=viewport then points[#points+1]=point end end
            if #points>0 then
                viewport:ClearAllPoints(); for _,point in ipairs(points) do viewport:SetPoint(unpack(point)) end
            end
            if viewport:GetScrollChild()~=chat then viewport:SetScrollChild(chat) end
            if chat:GetParent()~=viewport then chat:SetParent(viewport) end
            state.viewport=viewport; viewport:Show()
            chat:ClearAllPoints(); chat:SetPoint("TOPLEFT",viewport,"TOPLEFT",0,0)
            chat:SetWidth(state.width); chat:SetHeight(state.height)
        end
    end
end

function CS:RestoreResizeMessages()
    for chat,state in pairs(self.resizeChatStates or {}) do
        local viewport=state.viewport
        if viewport then
            local points={}; for i=1,viewport:GetNumPoints() do points[#points+1]={viewport:GetPoint(i)} end
            viewport:SetScrollChild(viewport.spacer); chat:SetParent(state.parent)
            chat:ClearAllPoints(); for _,point in ipairs(points) do chat:SetPoint(unpack(point)) end
            viewport:Hide()
        end
    end
    self.resizeChatStates=nil
end

function CS:BeginMainResize(direction)
    local f=self.mainWindow
    if not f or not self:CanResizeMainWindow(direction) then return false end
    self:DismissTransientMenus(); self:HideChatHyperlinkTooltip("resize")
    self._mainResizeActive=true;self._mainResizeDirection=direction;self._resizeNeedsRefresh=true
    if self:GetResizeUpdateMode()=="release" then self:FreezeResizeMessages() end
    f:StartSizing(direction); self:RequestMainLayout()
    return true
end

function CS:EndMainResize()
    local f=self.mainWindow; if not f then return end
    local active=self._mainResizeActive
    f:StopMovingOrSizing(); self:SaveGeometry(); self:RestoreResizeMessages()
    self._mainResizeActive=nil;self._mainResizeDirection=nil;self._layoutRequestDirty=nil
    if self.mainLayoutTimer then self.mainLayoutTimer:Hide() end
    self._skipPaneHistoryRefresh=true; self:LayoutMainWindow(); self._skipPaneHistoryRefresh=nil
    if self._refreshPending then f:SetScript("OnUpdate",nil); self._refreshPending=nil end
    if active or self._resizeNeedsRefresh then self._resizeNeedsRefresh=nil; self:RefreshMessages() end
end

local layout=CS.LayoutMainWindow
function CS:LayoutMainWindow()
    if self._mainResizeActive and not self._allowResizeLayout then self:RequestMainLayout(); return end
    if self._mainResizeActive and self:GetResizeUpdateMode()=="live" and self.resizeChatStates then self:RestoreResizeMessages() end
    layout(self)
    if self._mainResizeActive and self:GetResizeUpdateMode()=="release" then self:FreezeResizeMessages() end
end

function CS:ControlRegistry(includeDisabled)
    local f=self.mainWindow; if not f then return {},{} end
    local map,list={},{}
    local function add(id,button,label,kind)
        if not button then return end
        local entry={id=id,button=button,label=label,kind=kind}; map[id]=entry; list[#list+1]=entry
        button._csControlId=id
        if button.text and (button.cfg or not button._csTopText) then button._csTopText=button.cfg and button.cfg.label or button.text:GetText() end
        if kind~="rail" then
            if button.cfg then button._csTopWidth=F.Clamp(button.cfg.width or 48,22,140)
            elseif id=="header:friends" then local _,w=CS:GetFriendButtonLabel(); button._csTopWidth=w
            else button._csTopWidth=button._csTopWidth or button:GetWidth() end
        end
    end
    add("config",f.configButton,"Settings","config")
    for _,key in ipairs(self:NormalizeHeaderButtonOrder()) do
        local b=self:GetHeaderButtonByKey(key)
        if b and (includeDisabled or self:IsHeaderButtonVisible(key,b)) then add("header:"..key,b,self.headerButtonNames[key] or key,"header") end
    end
    if includeDisabled or self.frameDB.showScrollRail~=false then
        for _,b in ipairs(f.rail and f.rail.buttons or {}) do
            if includeDisabled or not (self.frameDB.emoteRailMode=="single" and b._csRailKey=="blizzemote") then add("rail:"..b._csRailKey,b,b._csRailLabel or b._csRailKey,"rail") end
        end
    end
    return map,list
end

function CS:GetControlDock(id)
    local cfg=self.forge.workspace.controls; local stored=cfg.docks[id]
    if validZone(stored) then return stored end
    if stored=="top" and #(cfg.order.top or {})>0 then return "top_left" end
    if stored=="top" or not stored then
        if id=="config" then return "top_left" end
        local key=id:match("^header:(.+)$")
        if key then return self:GetHeaderButtonDock(key)=="left" and "top_left" or "top_right" end
        if stored=="top" then return "top_left" end
    end
    return id:match("^rail:") and self.forge.appearance.railSide or "top_right"
end

function CS:GetControlOrder(side,map,list)
    local out,seen={},{}
    local function take(ids)
        for _,id in ipairs(ids or {}) do if map[id] and self:GetControlDock(id)==side and not seen[id] then out[#out+1]=map[id]; seen[id]=true end end
    end
    take(self.forge.workspace.controls.order[side])
    if topZone(side) then take(self.forge.workspace.controls.order.top) end
    for _,entry in ipairs(list) do if self:GetControlDock(entry.id)==side and not seen[entry.id] then out[#out+1]=entry; seen[entry.id]=true end end
    return out
end

function CS:StoreControlOrder(side,ids)
    local known,list=self:ControlRegistry(true); local visible=self:ControlRegistry()
    local previous=self:GetControlOrder(side,known,list); local out,seen={},{}; local at=1
    local function add(id) if id and not seen[id] then out[#out+1]=id; seen[id]=true end end
    for _,entry in ipairs(previous) do
        if not visible[entry.id] then add(entry.id) else add(ids[at]); at=at+1 end
    end
    for i=at,#ids do add(ids[i]) end
    self.forge.workspace.controls.order[side]=out
end

function CS:MoveControlToDock(id,side,before,after)
    if side=="top" then side="top_left" end -- legacy caller alias; new UI uses five zones
    if not validZone(side) then return nil,"Choose Left, Right, Top Left, Top Center or Top Right" end
    local map,list=self:ControlRegistry(true); if not map[id] then return nil,"Control is not available" end
    local cfg=self.forge.workspace.controls; local orders={}
    for _,dock in ipairs(zones) do
        local ids={}; for _,entry in ipairs(self:GetControlOrder(dock,map,list)) do if entry.id~=id then ids[#ids+1]=entry.id end end
        orders[dock]=ids
    end
    cfg.docks[id]=side
    -- An explicit move enables the control; existing append/drop ordering stays
    -- stable. The settings placement helper can additionally bring it forward.
    cfg.hidden=cfg.hidden or {};cfg.hidden[id]=false
    local order=orders[side]; local at=#order+1
    for i,key in ipairs(order) do
        if before and key==before then at=i; break end
        if after and key==after then at=i+1; break end
    end
    table.insert(order,at,id)
    for _,dock in ipairs(zones) do cfg.order[dock]=orders[dock] end
    self:LayoutMainWindow(); self:RefreshControlCenter(); return true
end

function CS:PlaceControlInDock(id,side,before,after)
    if side=="top" then side="top_left" end
    if not validZone(side) then return nil,"Choose a valid button zone" end
    if not before and not after then
        local map,list=self:ControlRegistry(true)
        for _,entry in ipairs(self:GetControlOrder(side,map,list)) do if entry.id~=id then before=entry.id;break end end
    end
    return self:MoveControlToDock(id,side,before,after)
end

function CS:ResetControlDocks()
    self.forge.workspace.controls=emptyControls()
    self.frameDB.headerButtonOrder=F.Copy(self.headerButtonDefaults); self.frameDB.headerButtonDock={}; self.forge.appearance.railSide="left"
    self:CancelControlDrag(); self:LayoutMainWindow(); self:RefreshControlCenter()
end

function CS:ResetHeaderControlDocks()
    local cfg=self.forge.workspace.controls
    for id in pairs(cfg.docks) do if not id:match("^rail:") then cfg.docks[id]=nil end end
    for _,side in ipairs({"top","left","right","top_left","top_center","top_right"}) do
        local ids={}; for _,id in ipairs(cfg.order[side] or {}) do if id:match("^rail:") then ids[#ids+1]=id end end; cfg.order[side]=ids
    end
end

function CS:ControlDropTarget(x,y)
    local f=self.mainWindow; local w,h=f:GetWidth(),f:GetHeight()
    if x<0 or y<0 or x>w or y>h then return nil end
    if y>=h-math.max(24,self:GetHeaderHeight()+16) then
        -- A wide group can extend beyond a third of the header. Hovering a
        -- button still inserts in its own group, including the trailing gap.
        for _,entry in pairs(self.dockedControls or {}) do
            local r=entry.button._csControlRect
            if r and topZone(r.zone) and entry.button:IsShown() and x>=r.x-2 and x<=r.x+r.w+2 and y<=r.y+2 and y>=r.y-r.h-2 then return r.zone end
        end
        return x<w/3 and "top_left" or x<2*w/3 and "top_center" or "top_right"
    end
    if y<F.Clamp(self.forge.appearance.inputHeight,22,52)+15 then return nil end
    if x<=36 then return "left" end
    if x>=w-36 then return "right" end
end

function CS:ControlCursorPoint()
    if not GetCursorPosition or not self.mainWindow then return end
    local x,y=GetCursorPosition(); local f=self.mainWindow; local scale=f:GetEffectiveScale()
    return x/scale-f:GetLeft(),y/scale-f:GetBottom()
end

function CS:ControlCursorTarget()
    local x,y=self:ControlCursorPoint(); if x then return self:ControlDropTarget(x,y) end
end

function CS:ControlInsertion(side,x,y,id)
    local map,list=self:ControlRegistry(); local entries=self:GetControlOrder(side,map,list)
    local candidates={}; local nearest=math.huge
    for _,entry in ipairs(entries) do
        local r=entry.button._csControlRect
        if entry.id~=id and r and r.zone==side and entry.button:IsShown() then
            local distance=topZone(side) and math.abs(y-(r.y-r.h/2)) or 0
            nearest=math.min(nearest,distance); candidates[#candidates+1]={entry=entry,rect=r,distance=distance}
        end
    end
    local last
    for _,v in ipairs(candidates) do
        if not topZone(side) or v.distance<=nearest+.01 then
            local r=v.rect
            if (topZone(side) and x<r.x+r.w/2) or (not topZone(side) and y>r.y-r.h/2) then return v.entry.id,nil end
            last=v.entry.id
        end
    end
    return nil,last
end

function CS:ShowControlInsertion(side,before,after)
    local entry=self.dockedControls and self.dockedControls[before or after]
    local r=entry and entry.button._csControlRect
    if not r then if self.controlInsertMarker then self.controlInsertMarker:Hide() end; return end
    local marker=self.controlInsertMarker
    if not marker then
        marker=CreateFrame("Frame",nil,self.mainWindow); self.controlInsertMarker=marker; marker:EnableMouse(false); marker:SetFrameLevel(self.mainWindow:GetFrameLevel()+32)
        marker.line=marker:CreateTexture(nil,"OVERLAY"); marker.line:SetAllPoints(marker); marker.line:SetTexture("Interface\\Buttons\\WHITE8X8")
    end
    local x,y,w,h
    if topZone(side) then x=before and r.x-2 or r.x+r.w+2; y=r.y-r.h; w=2; h=r.h
    else x=r.x; y=before and r.y+2 or r.y-r.h-2; w=r.w; h=2 end
    marker:ClearAllPoints(); marker:SetPoint("BOTTOMLEFT",self.mainWindow,"BOTTOMLEFT",x,y); marker:SetWidth(w); marker:SetHeight(h)
    local c=self:GetChromePalette("chat").hover; marker.line:SetVertexColor(c[1],c[2],c[3],1); marker:Show()
end

function CS:CancelControlDrag()
    self.controlDrag=nil
    if self.controlInsertMarker then self.controlInsertMarker:Hide() end
    if self.controlDragFrame and self.controlDragFrame:IsShown() then self.controlDragFrame:Hide() end
    for _,zone in pairs(self.controlDropZones or {}) do zone:Hide() end
end

function CS:BeginControlDrag(id,button)
    local map=self:ControlRegistry(); local entry=map[id]
    if not entry or not (IsControlKeyDown and IsControlKeyDown()) then return false end
    self:DismissTransientMenus(); self:HideChatHyperlinkTooltip("control-drag")
    local edit=GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if edit and edit.HookScript and not edit._csControlDragEscape then edit._csControlDragEscape=true; edit:HookScript("OnEscapePressed",function() CS:CancelControlDrag() end) end
    self.controlDrag={id=id,button=button or entry.button,label=entry.label}
    if not self.controlDragFrame then
        local ghost=CreateFrame("Frame","ChatSmithing_ControlDrag",UIParent); self.controlDragFrame=ghost
        ghost:SetWidth(150); ghost:SetHeight(26); ghost:SetFrameStrata("TOOLTIP"); ghost:EnableMouse(false)
        ghost.text=self:CreateText(ghost,"","CENTER"); ghost.text:SetAllPoints(ghost)
        self:RegisterEscapeMenu(ghost)
        ghost:SetScript("OnHide",function() if CS.controlDrag then CS:CancelControlDrag() end end)
        ghost:SetScript("OnUpdate",function(owner)
            if not CS.controlDrag then owner:Hide(); return end
            if GetCursorPosition then
                local x,y=GetCursorPosition(); local scale=UIParent:GetEffectiveScale()
                owner:ClearAllPoints(); owner:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x/scale+10,y/scale+12)
            end
            local x,y=CS:ControlCursorPoint(); local side=x and CS:ControlDropTarget(x,y)
            CS.controlDrag.target=side
            local before,after; if side then before,after=CS:ControlInsertion(side,x,y,CS.controlDrag.id) end
            CS:ShowControlInsertion(side,before,after)
            owner.text:SetText((CS.controlDrag.label or "Control")..(side and (" / "..CS.controlZoneNames[side]) or ""))
            local palette=CS:GetChromePalette("chat")
            for dock,zone in pairs(CS.controlDropZones or {}) do CS:ApplyBackdrop(zone,{palette.icon[1],palette.icon[2],palette.icon[3],dock==side and 0.28 or 0.08},palette.buttonBorder) end
        end)
    end
    self.controlDragFrame.text:SetText(entry.label)
    self:ApplyBackdrop(self.controlDragFrame,self:GetTheme().header,self:GetTheme().activeBorder)
    self.controlDropZones=self.controlDropZones or {}
    for index,side in ipairs(zones) do
        local zone=self.controlDropZones[side]
        if not zone then
            zone=CreateFrame("Frame",nil,self.mainWindow); self.controlDropZones[side]=zone; zone:EnableMouse(false); zone:SetFrameLevel(self.mainWindow:GetFrameLevel()+30)
            if topZone(side) then zone.label=self:CreateText(zone,self.controlZoneNames[side],"CENTER"); zone.label:SetAllPoints(zone) end
        end
        zone:ClearAllPoints()
        if topZone(side) then
            local i=index-3; local width=(self.mainWindow:GetWidth()-10)/3
            zone:SetPoint("TOPLEFT",self.mainWindow,"TOPLEFT",5+i*width,-5); zone:SetWidth(width); zone:SetHeight(math.max(24,self:GetHeaderHeight()))
        else
            local point=side=="left" and "LEFT" or "RIGHT"
            zone:SetPoint("TOP"..point,self.mainWindow,"TOP"..point,side=="left" and 5 or -5,-self:GetHeaderHeight()-18)
            zone:SetPoint("BOTTOM"..point,self.mainWindow,"BOTTOM"..point,side=="left" and 5 or -5,F.Clamp(self.forge.appearance.inputHeight,22,52)+18); zone:SetWidth(28)
        end
        zone:Show()
    end
    self.controlDragFrame:Show()
    return true
end

function CS:FinishControlDrag(side,before,after)
    local drag=self.controlDrag; if not drag then return false end
    if not side then
        local x,y=self:ControlCursorPoint(); side=x and self:ControlDropTarget(x,y)
        if side then before,after=self:ControlInsertion(side,x,y,drag.id) end
    end
    self:CancelControlDrag()
    if not side then return false end
    return self:MoveControlToDock(drag.id,side,before,after)
end

-- Toolbar placement has one owner; avoid the older second placement pass.
function CS:LayoutForgeHeader()
    local f=self.mainWindow; if not f then return end
    local compact=self.frameDB.headerMode=="compact"; local h=compact and 14 or 18; local top=compact and 1 or 3
    f.header.title:ClearAllPoints(); f.header.title:SetPoint("CENTER",f.header,"TOP",0,-(top+h/2)); f.header.title:SetJustifyV("MIDDLE")
    if not f.headerMore then f.headerMore=self:CreateButton(f.header,"...",24,h); self:SetSimpleTooltip(f.headerMore,"More controls","Use controls hidden by a small header.") end
    f.headerMore:SetHeight(h); f.headerMore:ClearAllPoints(); f.headerMore:SetPoint("TOPRIGHT",f.header,"TOPRIGHT",-2,-top)
end

function CS:BindControlDrag(entry)
    local b=entry.button
    if b._csControlDragBound then return end
    b._csControlDragBound=true; b:RegisterForDrag("LeftButton")
    local click=b:GetScript("OnClick")
    b:SetScript("OnClick",function(owner,...)
        if owner._csSuppressControlClick then owner._csSuppressControlClick=nil; return end
        if click then return click(owner,...) end
    end)
    b:HookScript("OnMouseDown",function(owner,button)
        local clearAll=owner._csControlId=="header:clear" and IsShiftKeyDown and IsShiftKeyDown()
        owner._csSuppressControlClick=button=="LeftButton" and IsControlKeyDown and IsControlKeyDown() and not clearAll or false
    end)
    b:SetScript("OnDragStart",function(owner) if CS:BeginControlDrag(owner._csControlId,owner) then owner._csSuppressControlClick=true end end)
    b:SetScript("OnDragStop",function() CS:FinishControlDrag() end)
end

function CS:LayoutDockedControls()
    local f=self.mainWindow; if not f then return end
    local map,list=self:ControlRegistry(); self.dockedControls=map
    local lists={}; for _,side in ipairs(zones) do lists[side]=self:GetControlOrder(side,map,list) end
    local missing={}; self.controlDockMissing=missing
    for _,b in ipairs(f.rail and f.rail.buttons or {}) do b:Hide() end
    local compact=self.frameDB.headerMode=="compact"; local bh=compact and 14 or 18; local rows=math.floor(F.Clamp(self.forge.workspace.headerRows,1,4))
    local headerShown=self.frameDB.headerMode~="hidden"
    local fullWidth=math.max(80,math.min(f:GetWidth()-14,f.header:GetWidth()))
    local width=fullWidth
    local top=compact and -1 or -3
    local textWidth=f.header.title:GetStringWidth(); local padding=F.Clamp(self.frameDB.titleCollisionPadding or 10,0,50)
    local titleLeft=(fullWidth-textWidth)/2-padding; local titleRight=titleLeft+textWidth+2*padding
    f.header.title:SetWidth(textWidth+2); f.header.title:SetHeight(bh); f.header.title:SetJustifyV("MIDDLE")
    local centerOccupied=#lists.top_center>0
    local titleCollision=false
    local headerX=f.header:GetLeft()-f:GetLeft(); local headerY=f.header:GetTop()-f:GetBottom()
    local indexes={top_left=1,top_center=1,top_right=1}
    for _,side in ipairs({"top_left","top_center","top_right"}) do
        for _,entry in ipairs(lists[side]) do
            local b=entry.button; b:SetParent(f.header); b:ClearAllPoints(); b:SetHeight(bh); b:SetWidth(entry.kind=="rail" and 24 or b._csIconWidth or b._csTopWidth or 24); b:Hide(); b._csControlRect=nil
            if b.text and entry.kind=="header" then
                local text=b.cfg and b.cfg.label or b._csTopText
                if entry.id=="header:friends" then text=self:GetFriendButtonLabel() end
                if entry.id=="header:lock" then text=self.frameDB.locked and "L" or "U" end
                if self.FitControlLabel then self:FitControlLabel(b,text or "") end
            end
            self:BindControlDrag(entry)
        end
    end
    local function firstWidth(side)
        local e=lists[side][indexes[side]]; return e and e.button:GetWidth()+4 or 0
    end
    local function take(side,capacity,force)
        local chosen,total={},0
        while lists[side][indexes[side]] do
            local e=lists[side][indexes[side]]; local bw=e.button:GetWidth()+4
            if total+bw>capacity and not (force and #chosen==0 and bw<=width) then break end
            chosen[#chosen+1]=e; total=total+bw; indexes[side]=indexes[side]+1
        end
        return chosen,total
    end
    local function place(entries,x,row,side)
        local y=top-(row-1)*22
        for _,e in ipairs(entries) do
            local b=e.button; b:SetPoint("TOPLEFT",f.header,"TOPLEFT",x,y); b:Show()
            b._csControlRect={x=headerX+x,y=headerY+y,w=b:GetWidth(),h=bh,row=row,zone=side}
            if row==1 and x<titleRight and x+b:GetWidth()>titleLeft then titleCollision=true end
            x=x+b:GetWidth()+4
        end
    end
    local function arrangeHeader()
        for row=1,rows do
            local reserve=math.max(firstWidth("top_left"),firstWidth("top_right"))
            local center,cw=take("top_center",math.max(0,width-2*reserve),true)
            local cx=(width-cw)/2
            local left,lw=take("top_left",cw>0 and math.max(0,cx-4) or math.max(0,width-firstWidth("top_right")),false)
            local right,rw=take("top_right",cw>0 and math.max(0,width-cx-cw-4) or math.max(0,width-lw-4),false)
            place(left,2,row,"top_left"); place(center,cx,row,"top_center"); place(right,width-rw,row,"top_right")
        end
    end
    if headerShown then
        arrangeHeader()
        local overflow=false
        for _,side in ipairs({"top_left","top_center","top_right"}) do if indexes[side]<=#lists[side] then overflow=true end end
        if overflow then
            -- Reserve the overflow button only when something actually overflows.
            width=fullWidth-30; titleCollision=false
            for _,side in ipairs({"top_left","top_center","top_right"}) do
                indexes[side]=1; for _,entry in ipairs(lists[side]) do entry.button:Hide(); entry.button._csControlRect=nil end
            end
            arrangeHeader()
        end
        for _,side in ipairs({"top_left","top_center","top_right"}) do for i=indexes[side],#lists[side] do missing[#missing+1]=lists[side][i] end end
    end
    local showTitle=headerShown and not centerOccupied and self.frameDB.showHeaderTitle~=false and fullWidth>=(tonumber(self.frameDB.titleMinWidth) or 0)
    if showTitle and (self.frameDB.autoHideHeaderTitle==false or not titleCollision) then f.header.title:Show(); self:SetChromeText(f.header.title,"title",f.header) else f.header.title:Hide() end
    local bodyTop=self:GetHeaderHeight()+16
    local tabHeight=not self.forge.appearance.hideTabs and self.forge.appearance.tabSide=="top" and (f.tabDock:GetHeight()+6) or 0
    bodyTop=bodyTop+tabHeight
    local bottom=F.Clamp(self.forge.appearance.inputHeight,22,52)+20
    if self.forge.appearance.tabSide=="bottom" and not self.forge.appearance.hideTabs then bottom=bottom+f.tabDock:GetHeight()+6 end
    local slots=math.max(0,math.floor((f:GetHeight()-bodyTop-bottom)/24))
    local hasLeft,hasRight=false,false
    if f.rail then f.rail:Hide() end
    for _,side in ipairs({"left","right"}) do
        local entries=lists[side];local compactColumn=f:GetWidth()<380;local eligible=0
        for _,entry in ipairs(entries) do if not compactColumn or self.forge.workspace.controls.docks[entry.id] then eligible=eligible+1 end end
        local overflowing=eligible>slots or eligible<#entries
        local visible=overflowing and math.max(0,slots-1) or slots;local extra={}
        local placed=0
        for i,entry in ipairs(lists[side]) do
            local b=entry.button; b:SetParent(f); b:ClearAllPoints(); b:SetWidth(24); b:SetHeight(22);b._csControlRect=nil
            if b.text and entry.kind=="header" and self.FitControlLabel then self:FitControlLabel(b,b.cfg and b.cfg.label or b._csTopText or "") end
            if placed<visible and (not compactColumn or self.forge.workspace.controls.docks[entry.id]) then
                local point=side=="left" and "TOPLEFT" or "TOPRIGHT"
                b:SetPoint(point,f,point,side=="left" and 8 or -8,-bodyTop-placed*24); b:Show()
                b._csControlRect={x=side=="left" and 8 or f:GetWidth()-32,y=f:GetHeight()-bodyTop-placed*24,w=24,h=22,row=placed+1,zone=side};placed=placed+1
                if side=="left" then hasLeft=true else hasRight=true end
            else b:Hide(); missing[#missing+1]=entry;extra[#extra+1]=entry end
            self:BindControlDrag(entry)
        end
        f.sideMore=f.sideMore or {};local more=f.sideMore[side]
        if overflowing and slots>0 then
            if not more then
                more=self:CreateButton(f,"...",24,22);f.sideMore[side]=more;more._csControlTipOnly=true
                more:SetScript("OnClick",function(owner) CS:ShowMissingControlMenu(owner,owner.entries) end)
            end
            more.entries=extra;more:ClearAllPoints();local point=side=="left" and "TOPLEFT" or "TOPRIGHT"
            more:SetPoint(point,f,point,side=="left" and 8 or -8,-bodyTop-placed*24);more:SetWidth(24);more:SetHeight(22)
            if self.ApplyUtilityGlyph and self.forge.appearance.iconFamily~="legacy" then self:ApplyUtilityGlyph(more,"overflow")
            else self:SetButtonIcon(more,nil);more.text:SetText("...") end
            self:SetSimpleTooltip(more,self.controlZoneNames[side].." buttons: "..#extra.." more","The remaining enabled buttons do not fit in this column. Open this menu to use them, or make the chat taller.")
            more:Show();if side=="left" then hasLeft=true else hasRight=true end
        elseif more then more.entries=nil;more:Hide() end
    end
    local left=hasLeft and 38 or 9; local rightPad=hasRight and 38 or 9
    local a=self.forge.appearance
    if not a.hideTabs and (a.tabSide=="left" or a.tabSide=="right") then
        local tabWidth=F.Clamp(a.sideTabWidth or 112,60,220)
        if a.tabSide=="left" then left=left+tabWidth+5 else rightPad=rightPad+tabWidth+5 end
        local point=a.tabSide=="left" and "TOPLEFT" or "TOPRIGHT"
        local offset=a.tabSide=="left" and (hasLeft and 38 or 8) or -(hasRight and 38 or 8)
        f.tabDock:ClearAllPoints(); f.tabDock:SetPoint(point,f,point,offset,-(self:GetHeaderHeight()+16))
    end
    f.chat:ClearAllPoints(); f.chat:SetPoint("TOPLEFT",f,"TOPLEFT",left,-bodyTop-2); f.chat:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-rightPad,bottom)
    if f.headerMore then
        f.headerMore._csControlTipOnly=true
        local topMissing={}; for _,entry in ipairs(missing) do local zone=self:GetControlDock(entry.id);if topZone(zone) or not (f.sideMore and f.sideMore[zone] and f.sideMore[zone]:IsShown()) then topMissing[#topMissing+1]=entry end end
        if headerShown and #topMissing>0 then
            f.headerMore:Show(); f.headerMore:SetScript("OnClick",function(button) CS:ShowMissingControlMenu(button,topMissing) end)
        else f.headerMore:Hide() end
    end
end

function CS:GetControlPlacementStatus(id,button)
    local zone=self.controlZoneNames[self:GetControlDock(id)] or "chat"
    if not self:IsControlShown(id) then return "Hidden. Placing it in a zone will show it." end
    if self.IsChatMinimized and self:IsChatMinimized() then return "Chat is minimized. Restore chat to see its buttons." end
    if button and button:IsShown() and button._csControlRect then return "Visible in "..zone.."." end
    for _,entry in ipairs(self.controlDockMissing or {}) do if entry.id==id then return "In the "..zone.." overflow menu (...). Make chat taller/wider to show more buttons." end end
    return "Enabled. Its toolbar or feature visibility settings may still hide it."
end

function CS:ShowMissingControlMenu(anchor,entries)
    local choices={}
    for i,entry in ipairs(entries or self.controlDockMissing or {}) do choices[#choices+1]={label=entry.label,value=i} end
    self:ForgeDropdown(anchor,choices,nil,function(i)
        local entry=(entries or CS.controlDockMissing)[i]
        local handler=entry and entry.button:GetScript("OnClick")
        if handler then entry.button._csSuppressControlClick=nil; handler(entry.button,"LeftButton") end
    end)
end

local hidden=CS.LayoutForgeHiddenControls
function CS:LayoutForgeHiddenControls()
    if not self.dockedControls then return hidden(self) end
    local f=self.mainWindow; local missing=self.controlDockMissing or {}
    f._csMissingControls=missing
    if not self.forge.appearance.hiddenControlsIndicator or #missing==0 then if f.hiddenControls then f.hiddenControls:Hide() end; return end
    if not f.hiddenControls then
        local b=self:CreateButton(f,"+",17,14); f.hiddenControls=b; b:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-9,28); b:SetFrameLevel(f:GetFrameLevel()+15)
        b:SetScript("OnClick",function(button) CS:ShowMissingControlMenu(button) end)
    end
    local labels={}; for _,entry in ipairs(missing) do labels[#labels+1]=entry.label end
    f.hiddenControls._csControlTipOnly=true;self:SetSimpleTooltip(f.hiddenControls,#missing.." controls hidden by layout",table.concat(labels,"\n").."\nClick to use a hidden control. Reclick, Escape or click outside to close.")
    f.hiddenControls:Show()
end

local init=CS.Initialize
function CS:Initialize()
    if self.initialized then return end
    init(self)
    self:LayoutMainWindow()
end
