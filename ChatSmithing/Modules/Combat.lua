-- Dedicated combat view backed by the client's existing combat formatter/filter.
local CS,F=ChatSmithing,ChatSmithing.Forge
function CS:GetForgeCombatSource()
    if COMBATLOG and self:IsNativeCombatFrame(COMBATLOG) then return COMBATLOG end
    for i=1,NUM_CHAT_WINDOWS or 10 do local f=_G["ChatFrame"..i]; if f and self:IsNativeCombatFrame(f) then return f end end
end
function CS:EnsureForgeCombatEngine()
    if not Blizzard_CombatLog_Filters and LoadAddOn and not (InCombatLockdown and InCombatLockdown()) then pcall(LoadAddOn,"Blizzard_CombatLog") end
    local source=self:GetForgeCombatSource()
    if not source then return nil,"The client has no active native combat-log frame." end
    return source
end
function CS:RefreshForgeCombatView()
    local f=self.forgeCombatView; if not f or not f:IsShown() then return end
    local offset=f.chat:GetCurrentScroll(); local limit=math.floor(F.Clamp(self.forge.combatView.count,50,2000))
    self:ApplyForgeFont(f.chat)
    if f.chat._csMaxLines~=limit then f.chat:SetMaxLines(limit); f.chat._csMaxLines=limit end
    f.chat:Clear()
    for _,line in ipairs(self.forgeCombatRecords or {}) do f.chat:AddMessage(line.text,line.r,line.g,line.b) end
    if offset>0 then f.chat:SetScrollOffset(offset) else f.chat:ScrollToBottom() end
    local source=self:GetForgeCombatSource(); local filters=Blizzard_CombatLog_Filters
    local filter=filters and filters.filters and filters.filters[filters.currentFilter]
    f.preset.text:SetText(filter and filter.name or "Native filter")
    f.status:SetText(source and "Native combat formatting / filters" or "Native combat source unavailable")
    self:ApplyBackdrop(f,self:GetTheme().bg,self:GetChromePalette("chat").buttonBorder)
end
function CS:CaptureForgeCombatLine(text,r,g,b,source)
    if not self.forge or not self.forge.combatView.enabled or not source or not self:IsNativeCombatFrame(source) or not text or text=="" then return end
    self.forgeCombatRecords=self.forgeCombatRecords or {}
    local entry={text=tostring(text),r=r or 1,g=g or 1,b=b or 1}; local list=self.forgeCombatRecords
    list[#list+1]=entry; local limit=math.floor(F.Clamp(self.forge.combatView.count,50,2000))
    while #list>limit do table.remove(list,1) end
    local f=self.forgeCombatView
    if f and f:IsShown() then
        if f.chat._csMaxLines~=limit then self:RefreshForgeCombatView(); return end
        local offset=f.chat:GetCurrentScroll(); f.chat:AddMessage(entry.text,entry.r,entry.g,entry.b)
        if offset>0 then f.chat:SetScrollOffset(offset+1) end
    end
end
local capture=CS.CaptureBlizzardLine
function CS:CaptureBlizzardLine(text,r,g,b,importantOnly,source,...)
    self:CaptureForgeCombatLine(text,r,g,b,source)
    return capture(self,text,r,g,b,importantOnly,source,...)
end
function CS:SelectForgeCombatPreset(id)
    local filters=Blizzard_CombatLog_Filters
    if not filters or not filters.filters or not filters.filters[id] or not Blizzard_CombatLog_QuickButton_OnClick then return nil,"Native combat filters are unavailable." end
    local ok,err=pcall(Blizzard_CombatLog_QuickButton_OnClick,id)
    if not ok then return nil,tostring(err) end
    self.forgeCombatRecords={}; self:RefreshForgeCombatView(); return true
end
function CS:ShowForgeCombatConfig()
    local source,err=self:EnsureForgeCombatEngine(); if not source then self:ForgeStatus(err,false); return end
    if ChatConfigFrame and ShowUIPanel then
        local id=source.GetID and source:GetID() or tonumber((source:GetName() or ""):match("(%d+)$"))
        if id then CURRENT_CHAT_FRAME_ID=id; ShowUIPanel(ChatConfigFrame); return true end
    end
    self:ForgeStatus("The native combat configuration panel is unavailable on this client.",false)
end
function CS:OpenForgeCombatView()
    local source,err=self:EnsureForgeCombatEngine(); if not source then self:ForgeStatus(err,false); return end
    self.forge.combatView.enabled=true
    if not self.forgeCombatView then
        local f=CreateFrame("Frame","ChatSmithing_CombatView",UIParent); self.forgeCombatView=f
        f:SetWidth(620); f:SetHeight(330); f:SetPoint("CENTER",UIParent,"CENTER",80,40); f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true); f:EnableMouse(true); f:SetMovable(true); f:SetResizable(true); f:SetMinResize(380,190)
        f.header=CreateFrame("Frame",nil,f); f.header:SetPoint("TOPLEFT",f,"TOPLEFT",8,-6); f.header:SetPoint("TOPRIGHT",f,"TOPRIGHT",-36,-6); f.header:SetHeight(26); f.header:EnableMouse(true)
        f.title=self:CreateText(f.header,"ChatSmithing / Combat log","LEFT"); f.title:SetAllPoints(f.header)
        f.header:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then f:StartMoving() end end); f.header:SetScript("OnMouseUp",function() f:StopMovingOrSizing() end)
        local close=self:CreateButton(f,"X",22,22); close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-8,-8); close:SetScript("OnClick",function() f:Hide() end)
        f.preset=self:CreateButton(f,"Native filter",150,24); f.preset:SetPoint("TOPLEFT",f,"TOPLEFT",10,-36)
        f.preset:SetScript("OnClick",function(button)
            local options={}; local filters=Blizzard_CombatLog_Filters
            for id,filter in ipairs(filters and filters.filters or {}) do options[#options+1]={label=filter.name or tostring(id),value=id} end
            CS:ForgeDropdown(button,options,filters and filters.currentFilter,function(id) local ok,why=CS:SelectForgeCombatPreset(id); if not ok then CS:ForgeStatus(why,false) end end)
        end)
        local config=self:CreateButton(f,"Configure",84,24); config:SetPoint("LEFT",f.preset,"RIGHT",6,0); config:SetScript("OnClick",function() CS:ShowForgeCombatConfig() end)
        local clear=self:CreateButton(f,"Clear",54,24); clear:SetPoint("LEFT",config,"RIGHT",6,0); clear:SetScript("OnClick",function() CS.forgeCombatRecords={}; CS:RefreshForgeCombatView() end)
        f.chat=CreateFrame("ScrollingMessageFrame",nil,f); f.chat:SetPoint("TOPLEFT",f,"TOPLEFT",12,-68); f.chat:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-12,32); f.chat:SetMaxLines(2000); f.chat:EnableMouse(true); f.chat:EnableMouseWheel(true); f.chat:SetHyperlinksEnabled(true)
        f.chat:SetScript("OnHyperlinkClick",function(owner,link,text,button) CS:HandleChatHyperlink(link,text,button,owner) end)
        f.chat:SetScript("OnHyperlinkEnter",function(owner,link,text) CS:ShowChatHyperlinkTooltip(owner,link,text) end); f.chat:SetScript("OnHyperlinkLeave",function() CS:HideChatHyperlinkTooltip("combat-leave") end)
        f.chat:SetScript("OnMouseWheel",function(owner,delta) CS:HideChatHyperlinkTooltip("combat-scroll"); if delta>0 then owner:ScrollUp() else owner:ScrollDown() end end)
        local bottom=self:CreateButton(f,"End",38,20); bottom:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-24,6); bottom:SetScript("OnClick",function() f.chat:ScrollToBottom() end)
        f.status=self:CreateText(f,"","LEFT"); f.status:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",12,8); f.status:SetHeight(18)
        local resize=CreateFrame("Frame",nil,f); resize:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-2,2); resize:SetWidth(16); resize:SetHeight(16); resize:EnableMouse(true)
        local t=resize:CreateTexture(nil,"ARTWORK"); t:SetAllPoints(resize); t:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up"); local c=self:GetChromePalette("chat").icon; t:SetVertexColor(c[1],c[2],c[3],1)
        resize:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then f:StartSizing("BOTTOMRIGHT") end end); resize:SetScript("OnMouseUp",function() f:StopMovingOrSizing() end)
        self:RegisterEscapeMenu(f)
    end
    self.forgeCombatView:Show(); self:RefreshForgeCombatView()
end
local rows=CS.ForgePageRows
function CS:ForgePageRows(page)
    local out=rows(self,page)
    if page=="panes" or page=="blizzard" then
        out[#out+1]={kind="heading",label="Combat log"}
        out[#out+1]={kind="toggle",label="Capture dedicated combat view",path="combatView.enabled",desc="Off by default. Keep native formatted combat output in a separate ChatSmithing window. Uses Blizzard's combat filters and never moves its frames."}
        out[#out+1]={kind="number",label="Combat view limit",path="combatView.count",min=50,max=2000,desc="Session-only retained combat lines. The optional Chat archive has its own combat retention."}
        out[#out+1]={kind="action",label="Open combat view",desc="Enable and open the dedicated view with native filter selection.",run=function() CS:OpenForgeCombatView() end}
        out[#out+1]={kind="action",label="Configure combat filters",desc="Open the client's full combat filter, event, source, color and formatting controls.",run=function() CS:ShowForgeCombatConfig() end}
    end
    return out
end
local apply=CS.ApplyForgeSettings
function CS:ApplyForgeSettings(...)
    local result=apply(self,...)
    if self.forgeCombatView then if not self.forge.combatView.enabled then self.forgeCombatView:Hide() else self:RefreshForgeCombatView() end end
    return result
end
local panic=CS.PanicRestore
function CS:PanicRestore()
    if self.forgeCombatView then self.forgeCombatView:Hide() end
    panic(self)
end
local shortcut=CS.ForgeHeaderAction
function CS:ForgeHeaderAction(kind,value,button)
    if kind=="combatview" then self:OpenForgeCombatView() else return shortcut(self,kind,value,button) end
end
