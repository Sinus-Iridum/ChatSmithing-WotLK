local CS, F = ChatSmithing, ChatSmithing.Forge
local ControlTooltip=CS:GetUITooltip()

local function csvMatch(list, value)
    value = F.Lower(value or "")
    for term in tostring(list or ""):gmatch("[^,\r\n]+") do
        term = F.Lower(F.Trim(term))
        if term ~= "" and value:find(term, 1, true) then return true end
    end
    return false
end

function CS:ForgeTabAccepts(id, record, fallback)
    local cfg = self.db.tabs[id]; if not cfg or cfg.kind=="combat" then return false end
    local r = cfg.routing
    if type(r) ~= "table" then return fallback and self:DefaultTabAccepts(id, record) or nil end
    if r.hideServer and (record.event == "CHAT_MSG_SYSTEM" or record.event == "CS_MIRROR" or record.event == "UI_INFO_MESSAGE") then return false end
    local inherited = not r.custom and self:DefaultTabAccepts(id, record)
    if not r.custom and not inherited then return false end
    local category = self:FilterEventCategory(record)
    local categoriesSelected=false
    for _,enabled in pairs(r.categories or {}) do if enabled then categoriesSelected=true; break end end
    if categoriesSelected and not r.categories[category] then return false end
    if r.events and F.Trim(r.events) ~= "" and not csvMatch(r.events, record.event) then return false end
    if r.channels and F.Trim(r.channels) ~= "" and not csvMatch(r.channels, record.channelString) then return false end
    if r.authors and F.Trim(r.authors) ~= "" and not csvMatch(r.authors, record.author) then return false end
    local plain = F.Plain(record.rawText or record.text or "")
    if r.include and F.Trim(r.include) ~= "" and not csvMatch(r.include, plain) then return false end
    if r.exclude and F.Trim(r.exclude) ~= "" and csvMatch(r.exclude, plain) then return false end
    if r.mirrors == false and record.source == "addmessage" then return false end
    return true
end

function CS:DuplicateForgeTab(id, name)
    local cfg = self.db.tabs[id]; if not cfg then return nil, "Select a tab" end
    name = F.Trim(name); if name == "" then name = cfg.name .. " copy" end
    local before = {}; for key in pairs(self.db.tabs) do before[key] = true end
    self:CreateCustomTab(name)
    local newId; for key in pairs(self.db.tabs) do if not before[key] then newId = key; break end end
    if not newId then return nil, "Unable to create tab" end
    local tab = F.Copy(cfg); tab.id = newId; tab.name = name:sub(1, 48); tab.custom = true; tab.order = (cfg.order or 1) + 0.5
    self.db.tabs[newId] = tab; self.messages[newId] = {}
    for _, record in ipairs(self.messages[id] or {}) do self.messages[newId][#self.messages[newId] + 1] = record end
    self:RebuildTabs(); self:LayoutMainWindow(); self:RefreshTabs()
    return newId
end

function CS:DeleteForgeTab(id,deferRefresh)
    if not id or not self.db.tabs[id] then return nil, "Select an existing tab" end
    self.db.tabsInitialized = true
    if id == "filtered" then self.db.filteredTabDeleted = true end
    self.db.tabs[id] = nil; self.messages[id] = nil; self.unread[id] = nil
    if not next(self.db.tabs) then self.db.filteredTabDeleted = true end
    if self.watchUnread then self.watchUnread[id] = nil end
    self.configUndo = {}
    if self.forgeSelection.tabs == id then self.forgeSelection.tabs = nil end
    if self.frameDB.activeTab == id then self.frameDB.activeTab = nil; self.userScrolledUp = false end
    -- Leave a pane whose source was deleted empty until its owner selects a tab.
    for _, pane in pairs(self.forge.workspace.panes) do if pane.tab == id then pane.tab = nil end end
    if not deferRefresh then self:RebuildTabs(); self:LayoutMainWindow(); self:RefreshMessages(true) end
    return true
end

function CS:DeleteAllForgeTabs()
    local ids=F.Keys(self.db.tabs)
    for _,id in ipairs(ids) do self:DeleteForgeTab(id,true) end
    self.messages={}; self.unread={}; self.watchUnread={}
    self.db.tabsInitialized=true; self.db.filteredTabDeleted=true
    self:RebuildTabs(); self:LayoutMainWindow(); self:RefreshMessages(true)
    return true
end

function CS:CreateForgePane(tabId)
    local w = self.forge.workspace
    if #w.panes >= 16 then return nil, "Maximum 16 secondary panes" end
    local id = "pane" .. tostring(w.nextPane); w.nextPane = w.nextPane + 1
    w.panes[#w.panes + 1] = {id = id, name = "Chat " .. #w.panes + 1, tab = tabId or self.frameDB.activeTab,
        x = self.frameDB.x + 60, y = self.frameDB.y + 60, width = 430, height = 260, shown = true,
        locked = false, search = "", fontSize = 0}
    self:LayoutForgePanes()
    return id
end

function CS:DeleteForgePane(id)
    for i, cfg in ipairs(self.forge.workspace.panes) do if cfg.id == id then table.remove(self.forge.workspace.panes, i); break end end
    if self.forgePanes and self.forgePanes[id] then self.forgePanes[id]:Hide() end
    self:LayoutMainWindow()
end

function CS:ApplyForgeFont(chat, size)
    if not chat or not self.forge then return end
    local a = self.forge.appearance
    local font = tostring(a.font or "Fonts\\FRIZQT__.TTF")
    if not font:lower():match("%.ttf$") then font = "Fonts\\FRIZQT__.TTF" end
    -- Font and buffer setters can invalidate ScrollingMessageFrame's displayed lines.
    -- A layout pass runs for every resize pixel; only touch effective values that changed.
    local state = chat._csFontState or {}; chat._csFontState = state
    local height = F.Clamp(size or a.size, 4, 100)
    local outline = a.outline == "OUTLINE" and "OUTLINE" or a.outline == "THICKOUTLINE" and "THICKOUTLINE" or ""
    if chat.SetFont and (state.font ~= font or state.height ~= height or state.outline ~= outline) then
        local ok,result=pcall(chat.SetFont,chat,font,height,outline)
        local actual=chat.GetFont and chat:GetFont()
        state.missing=not ok or result==false or result==nil and type(actual)=="string" and actual:lower()~=font:lower()
        if state.missing then pcall(chat.SetFont,chat,"Fonts\\FRIZQT__.TTF",height,outline) end
        state.font, state.height, state.outline = font, height, outline
    end
    for _, spec in ipairs({{"spacing", "SetSpacing", F.Clamp(a.spacing,0,30)}, {"fading","SetFading",a.fading},
        {"timeVisible","SetTimeVisible",F.Clamp(a.timeVisible,1,3600)}, {"fadeDuration","SetFadeDuration",F.Clamp(a.fadeDuration,0,60)}}) do
        if state[spec[1]] ~= spec[3] and chat[spec[2]] then chat[spec[2]](chat,spec[3]); state[spec[1]] = spec[3] end
    end
end

function CS:RefreshForgePane(pane, incoming)
    if not incoming and self._csHyperlinkTooltipOwner==pane.chat and self._csHyperlinkTooltipLink then self:ScheduleMessageRefresh(); return end
    local cfg = pane.cfg; local list = self.messages[cfg.tab] or {}
    pane.chat._csTabId = cfg.tab
    local query = F.Lower(F.Trim(cfg.search or ""))
    local function matches(record) return (not CS.IsForgeRecordVisible or CS:IsForgeRecordVisible(cfg.tab,record)) and (query == "" or F.Lower(F.Plain(type(record) == "table" and record.text or record)):find(query, 1, true)) end
    local offset = pane.chat.GetCurrentScroll and pane.chat:GetCurrentScroll() or 0
    self:ApplyForgeFont(pane.chat, cfg.fontSize and cfg.fontSize > 0 and cfg.fontSize or nil)
    local limit=F.Clamp(self.frameDB.maxLines,50,5000)
    if pane.chat._csMaxLines~=limit then pane.chat:SetMaxLines(limit); pane.chat._csMaxLines=limit; incoming=nil end
    pane.title:SetText(cfg.name .. " / " .. tostring(self.tabNames[cfg.tab] or cfg.tab or "No tab"))
    if incoming and matches(incoming) then
        local r, g, b = self:GetLineRenderRGB(incoming)
        self:PaintChatMessage(pane.chat, incoming, self:GetRenderableLine(incoming,cfg.tab), r, g, b)
        if offset > 0 and pane.chat.SetScrollOffset then pane.chat:SetScrollOffset(offset + 1); pane.pending = (pane.pending or 0) + 1 end
    elseif not incoming then
        pane.chat:Clear()
        for _, record in ipairs(list) do
            if matches(record) then local r, g, b = self:GetLineRenderRGB(record); self:PaintChatMessage(pane.chat, record, self:GetRenderableLine(record,cfg.tab), r, g, b) end
        end
        if offset > 0 and pane.chat.SetScrollOffset then pane.chat:SetScrollOffset(offset) else pane.chat:ScrollToBottom() end
    end
    pane.bottom.text:SetText((pane.pending or 0) > 0 and ("End " .. pane.pending) or "End")
end

function CS:BuildForgePane(cfg)
    local p = CreateFrame("Frame", nil, UIParent); p.cfg = cfg
    p:SetFrameStrata("LOW"); p:SetClampedToScreen(not self.frameDB.allowOffscreen)
    p:SetMovable(true); p:SetResizable(true); p:SetMinResize(240, 140); p:SetMaxResize(1600, 1200); p:EnableMouse(true)
    p.header = CreateFrame("Frame", nil, p); p.header:SetPoint("TOPLEFT", p, "TOPLEFT", 6, -6); p.header:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6, -6); p.header:SetHeight(24); p.header:EnableMouse(true)
    p.title = self:CreateText(p.header, cfg.name, "LEFT"); p.title:SetPoint("LEFT", p.header, "LEFT", 5, 0); p.title:SetPoint("RIGHT", p.header, "RIGHT", -98, 0)
    p.header:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and CS.forge.workspace.layout == "free" and not cfg.locked then p:StartMoving() end
        if button == "RightButton" then CS:ShowForgeManager("panes", cfg.id) end
    end)
    p.header:SetScript("OnMouseUp", function()
        p:StopMovingOrSizing()
        local ratio=p:GetEffectiveScale()/math.max(0.01,UIParent:GetEffectiveScale())
        cfg.x=p:GetLeft()*ratio; cfg.y=p:GetBottom()*ratio
    end)
    local choose = self:CreateButton(p.header, "Tab", 34, 20); p.choose=choose; choose:SetPoint("RIGHT", p.header, "RIGHT", -58, 0)
    choose:SetScript("OnClick", function() CS:ShowForgeManager("panes", cfg.id) end)
    local copy = self:CreateButton(p.header, "C", 22, 20); p.copy=copy; copy:SetPoint("RIGHT", p.header, "RIGHT", -32, 0)
    copy:SetScript("OnClick", function() CS:CopyForgeTab(cfg.tab, cfg.search) end)
    local close = self:CreateButton(p.header, "X", 22, 20); close:SetPoint("RIGHT", p.header, "RIGHT", -6, 0)
    close:SetScript("OnClick", function() cfg.shown = false; CS:LayoutMainWindow() end)
    p.chat = CreateFrame("ScrollingMessageFrame", nil, p); p.chat:SetFontObject(ChatFontNormal); p.chat:SetMaxLines(self.frameDB.maxLines)
    p.chat:SetPoint("TOPLEFT", p.header, "BOTTOMLEFT", 3, -4); p.chat:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -8, 28)
    p.chat:SetJustifyH(self.frameDB.messageAlign); p.chat:EnableMouse(true); p.chat:EnableMouseWheel(true); p.chat:SetHyperlinksEnabled(true)
    p.chat:SetScript("OnHyperlinkClick", function(owner, payload, text, button) CS:HandleChatHyperlink(payload, text, button, owner) end)
    p.chat:SetScript("OnHyperlinkEnter", function(owner, payload, text) CS:ShowChatHyperlinkTooltip(owner, payload, text) end)
    p.chat:SetScript("OnHyperlinkLeave", function() CS:HideChatHyperlinkTooltip("pane-leave") end)
    p.chat:SetScript("OnMouseWheel", function(chat, delta)
        CS:HideChatHyperlinkTooltip("pane-scroll")
        if IsShiftKeyDown and IsShiftKeyDown() then if delta > 0 then chat:ScrollToTop() else chat:ScrollToBottom() end
        else for i = 1, F.Clamp(CS.forge.appearance.scrollLines, 1, 10) do if delta > 0 then chat:ScrollUp() else chat:ScrollDown() end end end
        if chat:AtBottom() then p.pending = 0; p.bottom.text:SetText("End") end
    end)
    p.search = self:CreateEditBox(p, 150, 20); p.search:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 8, 5); p.search:SetPoint("RIGHT", p, "RIGHT", -56, 0)
    p.search:SetText(cfg.search or ""); p.search:SetScript("OnEnterPressed", function(edit) cfg.search = edit:GetText(); edit:ClearFocus(); CS:RefreshForgePane(p) end)
    self:SetSimpleTooltip(p.search, "Pane search", "Type text and press Enter to filter this pane. Empty text shows the full tab.")
    p.bottom = self:CreateButton(p, "End", 30, 20); p.bottom:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -22, 5)
    p.bottom:SetScript("OnClick", function() p.chat:ScrollToBottom(); p.pending = 0; p.bottom.text:SetText("End") end)
    p.resize = CreateFrame("Frame", nil, p); p.resize:SetWidth(16); p.resize:SetHeight(16); p.resize:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -2, 2); p.resize:EnableMouse(true)
    local t = p.resize:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(p.resize); t:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    p.resize:SetScript("OnMouseDown", function() if CS.forge.workspace.layout == "free" and not cfg.locked then p:StartSizing("BOTTOMRIGHT") end end)
    p.resize:SetScript("OnMouseUp", function()
        p:StopMovingOrSizing(); cfg.width=p:GetWidth(); cfg.height=p:GetHeight()
        local ratio=p:GetEffectiveScale()/math.max(0.01,UIParent:GetEffectiveScale())
        cfg.x=p:GetLeft()*ratio; cfg.y=p:GetBottom()*ratio; CS:RefreshForgePane(p)
    end)
    return p
end

function CS:LayoutForgePanes()
    if not self.forge or not self.mainWindow or not self.mainWindow.chat then return end
    self.forgePanes = self.forgePanes or {}
    local visible, alive = {}, {}
    for _, cfg in ipairs(self.forge.workspace.panes) do
        alive[cfg.id] = true
        local p = self.forgePanes[cfg.id]
        if not p then p = self:BuildForgePane(cfg); self.forgePanes[cfg.id] = p end
        p.cfg = cfg
        if cfg.shown ~= false then visible[#visible + 1] = p else p:Hide() end
    end
    for id, pane in pairs(self.forgePanes) do if not alive[id] then pane:Hide() end end
    local w, tiled = self.forge.workspace, self.forge.workspace.layout ~= "free"
    local theme = self:GetTheme()
    if tiled and #visible > 0 then
        local main, chat = self.mainWindow, self.mainWindow.chat
        if not main.gridArea then main.gridArea = CreateFrame("Frame", nil, main) end
        local area = main.gridArea; area:ClearAllPoints()
        for i = 1, chat:GetNumPoints() do area:SetPoint(chat:GetPoint(i)) end
        local count = #visible + 1
        local columns = w.layout == "horizontal" and count or w.layout == "vertical" and 1 or math.floor(F.Clamp(w.columns, 1, count))
        local rows = math.ceil(count / columns)
        local width = math.max(100, (area:GetWidth() - (columns - 1) * 5) / columns)
        local height = math.max(60, (area:GetHeight() - (rows - 1) * 5) / rows)
        chat:ClearAllPoints(); chat:SetPoint("TOPLEFT", area, "TOPLEFT", 0, 0); chat:SetWidth(width); chat:SetHeight(height)
        for i, p in ipairs(visible) do
            p:SetParent(main); p:SetScale(1); p:SetFrameStrata(main:GetFrameStrata()); p:SetFrameLevel(main:GetFrameLevel()+5); p:ClearAllPoints(); p:SetPoint("TOPLEFT", area, "TOPLEFT", (i % columns) * (width + 5), -math.floor(i / columns) * (height + 5))
            p:SetWidth(width); p:SetHeight(height); p.resize:Hide()
        end
    else
        for _, p in ipairs(visible) do
            local c = p.cfg; p:SetParent(UIParent); p:SetScale(F.Clamp(self.forge.appearance.scale,0.5,2)); p:SetFrameStrata(self.mainWindow:GetFrameStrata()); p:SetFrameLevel(self.mainWindow:GetFrameLevel()+2); p:ClearAllPoints()
            local ratio=p:GetEffectiveScale()/math.max(0.01,UIParent:GetEffectiveScale())
            p:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",(c.x or 100)/ratio,(c.y or 100)/ratio)
            p:SetWidth(F.Clamp(c.width, 240, 1600)); p:SetHeight(F.Clamp(c.height, 140, 1200))
            if c.locked then p.resize:Hide() else p.resize:Show() end
        end
    end
    for _, p in ipairs(visible) do
        if p:GetWidth()<300 then
            p.choose:Hide(); p.copy:Hide(); p.title:ClearAllPoints(); p.title:SetPoint("LEFT",p.header,"LEFT",5,0); p.title:SetPoint("RIGHT",p.header,"RIGHT",-32,0)
        else
            p.choose:Show(); p.copy:Show(); p.title:ClearAllPoints(); p.title:SetPoint("LEFT",p.header,"LEFT",5,0); p.title:SetPoint("RIGHT",p.header,"RIGHT",-98,0)
        end
        p.chat:ClearAllPoints(); p.chat:SetPoint("TOPLEFT",p.header,"BOTTOMLEFT",3,-4)
        if p:GetHeight()<150 then p.search:Hide(); p.bottom:Hide(); p.chat:SetPoint("BOTTOMRIGHT",p,"BOTTOMRIGHT",-8,8)
        else p.search:Show(); p.bottom:Show(); p.chat:SetPoint("BOTTOMRIGHT",p,"BOTTOMRIGHT",-8,28) end
        self:ApplyBackdrop(p, theme.bg, theme.border); self:ApplyBackdrop(p.header, theme.header, theme.border); p:Show(); if not self._mainResizeActive and not self._skipPaneHistoryRefresh then self:RefreshForgePane(p) end
    end
end

function CS:ForgeRecordAdded(id, record)
    if not self.forge then return end
    for _, pane in pairs(self.forgePanes or {}) do
        if pane:IsShown() and pane.cfg.tab == id then self:RefreshForgePane(pane, record) end
    end
end

function CS:CopyForgeTab(id, query)
    local lines = {}; query = F.Lower(F.Trim(query))
    for _, record in ipairs(self.messages[id or self.frameDB.activeTab] or {}) do
        local text = self:GetPlainDisplayText(self:GetRenderableLine(record,id or self.frameDB.activeTab))
        if (not self.IsForgeRecordVisible or self:IsForgeRecordVisible(id or self.frameDB.activeTab,record)) and (query == "" or F.Lower(text):find(query, 1, true)) then lines[#lines + 1] = text end
    end
    local text = table.concat(lines, "\n")
    self:AddClipboard(text, "Tab " .. tostring(self.tabNames[id or self.frameDB.activeTab]))
    if self.ShowForgeText then self:ShowForgeText("Copy chat", text, true) end
    return text
end

local getTheme = CS.GetTheme
function CS:GetTheme()
    local base = getTheme(self)
    if not self.forge or not self.forge.appearance.customPalette then return base end
    local a, theme = self.forge.appearance, F.Copy(base)
    local r, g, b = F.RGB(a.background); theme.bg = {r, g, b, F.Clamp(a.opacity, 0, 1)}
    theme.header = {r, g, b, 1}; theme.input = {r * 0.6, g * 0.6, b * 0.6, 1}
    r, g, b = F.RGB(a.border); theme.border = {r, g, b, 1}
    r, g, b = F.RGB(a.accent); theme.activeBorder = {r, g, b, 1}; theme.unreadBorder = {r, g, b, 1}; theme.notifyText = "|cff" .. F.Hex(a.accent)
    return theme
end

function CS:LayoutForgePanels()
    self.forgePanels = self.forgePanels or {}; local alive = {}
    for _, cfg in ipairs(self.forge.workspace.panels) do
        alive[cfg.id] = true
        local p = self.forgePanels[cfg.id]
        if not p then p = CreateFrame("Frame", nil, UIParent); p.art = p:CreateTexture(nil, "BACKGROUND"); p.art:SetAllPoints(p); self.forgePanels[cfg.id] = p end
        if cfg.shown == false then p:Hide()
        else
            local anchor = cfg.anchor == "chat" and self.mainWindow or cfg.anchor == "settings" and self.controlFrame or UIParent
            if not anchor then anchor = UIParent end
            p:SetParent(anchor); p:ClearAllPoints(); p:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", tonumber(cfg.x) or 0, tonumber(cfg.y) or 0)
            p:SetWidth(F.Clamp(cfg.width, 16, 2000)); p:SetHeight(F.Clamp(cfg.height, 16, 1400))
            local strata = ({BACKGROUND=true, LOW=true, MEDIUM=true, HIGH=true})[cfg.strata] and cfg.strata or "BACKGROUND"
            p:SetFrameStrata(strata); p:EnableMouse(false)
            local r, g, b = F.RGB(cfg.color or "202030"); self:ApplyBackdrop(p, {r,g,b,F.Clamp(cfg.alpha or 0.7,0,1)}, {F.RGB(cfg.border or "888888")})
            if cfg.texture and cfg.texture ~= "" and #cfg.texture < 240 then p.art:SetTexture(cfg.texture); p.art:SetVertexColor(r,g,b,F.Clamp(cfg.alpha or 0.7,0,1)); p.art:Show() else p.art:Hide() end
            p:Show()
        end
    end
    for id, panel in pairs(self.forgePanels) do if not alive[id] then panel:Hide() end end
end

function CS:AddForgePanel(name)
    local list = self.forge.workspace.panels; if #list >= 30 then return nil, "Maximum 30 artwork panels" end
    local id = "panel" .. tostring(GetTime()):gsub("%.", "") .. tostring(#list + 1)
    list[#list + 1] = {id = id, name = F.Trim(name) ~= "" and name or "Panel " .. #list + 1, shown = true, anchor = "chat",
        x = -6, y = -6, width = self.frameDB.width + 12, height = self.frameDB.height + 12, color = "101018", border = "888888", alpha = 0.8, strata = "BACKGROUND", texture = ""}
    self:LayoutForgePanels(); return id
end

local headerHeight = CS.GetHeaderHeight
function CS:GetHeaderHeight()
    local h = headerHeight(self)
    if h > 0 and self.forge then return h + (math.floor(F.Clamp(self.forge.workspace.headerRows, 1, 4)) - 1) * 22 end
    return h
end

function CS:ForgeHeaderAction(action, value, button)
    if action == "clipboard" then self:ShowForgeManager("clipboard")
    elseif action == "writing" then self:ShowWritingAssistant()
    elseif action == "copy" then self:CopyForgeTab(self.frameDB.activeTab)
    elseif action == "pane" then self:CreateForgePane()
    elseif action == "tablock" then self:SetTabDragLocked(not self.frameDB.tabDragLocked)
    elseif action == "emote" then if DoEmote and tostring(value):match("^[%a_]+$") then DoEmote(value) end
    elseif action == "command" then self:OpenInput(tostring(value or ""))
    elseif action == "settings" then self:ShowControlCenter()
    elseif action == "combatlog" then self:OpenForgeCombatLog()
    elseif action == "cancelqueue" then self:CancelSendQueue()
    end
end

function CS:SyncForgeHeader()
    local frame = self.mainWindow; if not frame then return end
    frame.forgeButtons = frame.forgeButtons or {}
    local alive = {}
    for _, cfg in ipairs(self.forge.workspace.headerButtons) do
        alive[cfg.id] = true
        local b = frame.forgeButtons[cfg.id]
        if not b then
            b = self:CreateButton(frame.header, cfg.label or "Action", 50, 18); frame.forgeButtons[cfg.id] = b
            b:RegisterForClicks("AnyUp")
            b:SetScript("OnClick", function(button)
                if CS:HandleHeaderButtonMoveClick(button.cfg.id) then return end
                CS:ForgeHeaderAction(button.cfg.action, button.cfg.value, button)
            end)
        end
        b.cfg = cfg; b.text:SetText(tostring(cfg.label or "Action"):sub(1, 18)); b:SetWidth(F.Clamp(cfg.width or 48, 22, 140))
        self:SetSimpleTooltip(b,tostring(cfg.label or "Shortcut"),"Action: "..tostring(cfg.action)..". Ctrl+left-drag to move between the left, right and top docks.")
        self.headerButtonNames[cfg.id] = cfg.label or "Action"
        if not cfg._registered then
            local seen = false; for _, key in ipairs(self.frameDB.headerButtonOrder) do if key == cfg.id then seen = true end end
            if not seen then self.frameDB.headerButtonOrder[#self.frameDB.headerButtonOrder + 1] = cfg.id end
        end
    end
    for id, b in pairs(frame.forgeButtons) do if not alive[id] then b:Hide(); self.headerButtonNames[id] = nil end end
end

local headerButton = CS.GetHeaderButtonByKey
function CS:GetHeaderButtonByKey(key) return headerButton(self, key) or (self.mainWindow and self.mainWindow.forgeButtons and self.mainWindow.forgeButtons[key]) end
local headerVisible = CS.IsHeaderButtonVisible
function CS:IsHeaderButtonVisible(key, button)
    if button and button.cfg then return button.cfg.shown ~= false end
    return headerVisible(self, key, button)
end

function CS:LayoutForgeHeader()
    local f = self.mainWindow; if not f or self.frameDB.headerMode == "hidden" then return end
    local rows = math.floor(F.Clamp(self.forge.workspace.headerRows, 1, 4))
    local top=self.frameDB.headerMode=="compact" and 1 or 3
    local buttonHeight=self.frameDB.headerMode=="compact" and 14 or 18
    local width = math.max(100, f.header:GetWidth()); local maxX = width - 32
    local left, right, row = 36, maxX, 0
    local titleWidth = f.header.title:GetStringWidth() or 100
    local overflow={}
    for _, key in ipairs(self:NormalizeHeaderButtonOrder()) do
        local b = self:GetHeaderButtonByKey(key)
        if b and self:IsHeaderButtonVisible(key, b) then
            b:SetHeight(buttonHeight)
            local bw = b:GetWidth() + 4
            if left + bw > right then row = row + 1; left = 4; right = maxX end
            if row < rows then
                b:Show(); b:ClearAllPoints()
                if self:GetHeaderButtonDock(key) == "left" then b:SetPoint("TOPLEFT", f.header, "TOPLEFT", left, -top - row * 22); left = left + bw
                else right = right - bw; b:SetPoint("TOPLEFT", f.header, "TOPLEFT", right, -top - row * 22) end
            else b:Hide(); overflow[#overflow+1]={label=self.headerButtonNames[key] or key,value=key} end
        elseif b then b:Hide() end
    end
    f.configButton:SetHeight(buttonHeight); f.configButton:ClearAllPoints(); f.configButton:SetPoint("TOPLEFT", f.header, "TOPLEFT", 2, -top)
    if not f.headerMore then
        f.headerMore=self:CreateButton(f.header,"...",24,18); f.headerMore:SetPoint("TOPRIGHT",f.header,"TOPRIGHT",-2,-3)
    end
    if #overflow>0 then
        f.headerMore:Show(); f.headerMore:SetScript("OnClick",function(button)
            CS:ForgeDropdown(button,overflow,nil,function(key)
                local b=CS:GetHeaderButtonByKey(key); local handler=b and b:GetScript("OnClick"); if handler then handler(b,"LeftButton") end
            end)
        end)
    else f.headerMore:Hide() end
    f.headerMore:SetHeight(buttonHeight); f.headerMore:ClearAllPoints(); f.headerMore:SetPoint("TOPRIGHT",f.header,"TOPRIGHT",-2,-top)
    if self.frameDB.showHeaderTitle ~= false and width>=(tonumber(self.frameDB.titleMinWidth) or 0) and (not self.frameDB.autoHideHeaderTitle or (row == 0 and right - left > titleWidth + 20)) then
        f.header.title:ClearAllPoints(); f.header.title:SetPoint("CENTER", f.header, "TOP", 0, -(top + buttonHeight / 2)); f.header.title:SetJustifyV("MIDDLE"); f.header.title:Show()
    else f.header.title:Hide() end
end

function CS:OpenForgeCombatLog()
    if self.frameDB.hideBlizzard then self:RestoreBlizzardChat(); self.frameDB.hideBlizzard = false end
    if ChatFrame2 then
        if FCF_SelectDockFrame then FCF_SelectDockFrame(ChatFrame2) end
        ChatFrame2:Show()
    end
end

function CS:LayoutForgeTabs()
    local f = self.mainWindow; if not f or not f.tabDock then return end
    local dock, a = f.tabDock, self.forge.appearance
    if a.hideTabs then dock:Hide(); dock.rows = 0; return else dock:Show() end
    local available = math.max(100, dock:GetWidth() - 30)
    local rows, x, y, row = {}, 0, 0, 1
    local maxRows = math.floor(F.Clamp(self.frameDB.tabMaxRows, 1, 20))
    local startRow = self.forgeTabStartRow or 1
    local rowHeight=22
    for _,tab in ipairs(self.tabs) do local a=self.db.tabs[tab.id] and self.db.tabs[tab.id].visual; if a and a.enabled and (a.square or a.mode=="icon" or a.mode=="letter") then rowHeight=math.max(rowHeight,F.Clamp(a.size or 24,20,64)) end end
    dock._csRowHeight=rowHeight
    for i, tab in ipairs(self.tabs) do
        local b, cfg = dock.buttons[i], self.db.tabs[tab.id]
        if b then
            local width = cfg.width and cfg.width > 0 and F.Clamp(cfg.width, 30, available) or self:GetTabWidth(F.Plain(b.text:GetText()))
            if self.StyledTabWidth then width=self:StyledTabWidth(tab,cfg,width) end
            if x > 0 and x + width > available then row = row + 1; x = 0 end
            if row >= startRow and row < startRow + maxRows then
                b:Show(); b:ClearAllPoints(); b:SetWidth(width)
                b:SetHeight(cfg.visual and cfg.visual.enabled and (cfg.visual.square or cfg.visual.mode=="icon" or cfg.visual.mode=="letter") and F.Clamp(cfg.visual.size or 24,20,64) or 22)
                b:SetPoint("TOPLEFT", dock, "TOPLEFT", x, -(row - startRow) * rowHeight)
                if cfg.color and cfg.color ~= "" then b.text:SetTextColor(F.RGB(cfg.color)) end
                if cfg.shortName and cfg.shortName ~= "" then
                    local label = cfg.shortName; if self:ShouldShowTabUnread(tab.id) and (self.unread[tab.id] or 0) > 0 then label = label .. " (" .. self:GetTabUnreadLabel(tab.id) .. ")" end
                    if (self.watchUnread and (self.watchUnread[tab.id] or 0)>0) and not self.forge.notifications.hideTabExclamation then label=self:ChromeHex("notice",f).."!|r "..label end
                    b.text:SetText(label)
                end
            else b:Hide() end
            if self.StyleTabButton then self:StyleTabButton(tab,cfg,b) end
            x = x + width + 3
        end
    end
    self.forgeTabTotalRows = row
    dock.rows = math.min(maxRows, math.max(1, row - startRow + 1))
    if not dock.more then
        dock.more = self:CreateButton(dock, "More", 25, 20); dock.more:SetPoint("TOPRIGHT", dock, "TOPRIGHT", 0, 0)
        dock.more:SetScript("OnClick", function()
            CS.forgeTabStartRow = (CS.forgeTabStartRow or 1) + math.max(1, dock.rows)
            if CS.forgeTabStartRow > CS.forgeTabTotalRows then CS.forgeTabStartRow = 1 end
            CS:LayoutMainWindow()
        end)
        self:SetSimpleTooltip(dock.more, "More tabs", "Show the next group of tab rows. Mouse wheel over the tabs also changes rows.")
        dock:EnableMouseWheel(true); dock:SetScript("OnMouseWheel", function(_, delta)
            CS.forgeTabStartRow = math.floor(F.Clamp((CS.forgeTabStartRow or 1) - delta, 1, math.max(1, CS.forgeTabTotalRows - maxRows + 1)))
            CS:LayoutMainWindow()
        end)
    end
    if row > maxRows then dock.more:Show() else dock.more:Hide(); self.forgeTabStartRow = 1 end
end

local tabs = CS.RefreshTabs
function CS:RefreshTabs()
    local before=self.mainWindow and self.mainWindow.tabDock and self.mainWindow.tabDock.rows
    tabs(self)
    if self.forge then
        self:LayoutForgeTabs()
        local after=self.mainWindow and self.mainWindow.tabDock and self.mainWindow.tabDock.rows
        if before and (after~=before or self.forge.appearance.tabSide=="left" or self.forge.appearance.tabSide=="right") and not self._forgeLayout then
            if not self.forgeLayoutTimer then self.forgeLayoutTimer=CreateFrame("Frame") end
            self.forgeLayoutTimer:SetScript("OnUpdate",function(owner) owner:SetScript("OnUpdate",nil); CS:LayoutMainWindow() end)
        end
    end
end

function CS:ShowTabMenu(tabId,anchor)
    if not tabId then return end
    local choices={
        {label="Select tab",value="select"},{label="Tab settings & routing",value="settings"},{label="Duplicate tab",value="duplicate"},
        {label="Open in another pane",value="pane"},{label="Copy transcript",value="copy"},
        {label="Block a recent message...",value="block-message"},
        {label="Move earlier",value="earlier"},{label="Move later",value="later"},{label="Hide tab",value="hide"},
        {label="Clear tab",value="clear"},
    }
    if self.db.tabs[tabId] then choices[#choices+1]={label="Delete tab",value="delete"} end
    self:ForgeDropdown(anchor or self.mainWindow.tabDock,choices,nil,function(action)
        if action=="select" then CS:SetActiveTab(tabId)
        elseif action=="settings" then CS:ShowForgeManager("tabs",tabId)
        elseif action=="duplicate" then CS:DuplicateForgeTab(tabId,"")
        elseif action=="pane" then CS:CreateForgePane(tabId)
        elseif action=="copy" then CS:CopyForgeTab(tabId)
        elseif action=="block-message" then CS:ShowRecentBlockMessages(tabId,anchor or self.mainWindow.tabDock)
        elseif action=="earlier" then CS:MoveTab(tabId,-1)
        elseif action=="later" then CS:MoveTab(tabId,1)
        elseif action=="hide" then CS:ToggleTabShown(tabId)
        elseif action=="clear" then CS:ClearChatTab(tabId)
        elseif action=="delete" then CS:ConfirmConfigAction("Delete tab","Delete this tab and its buffered messages? Other tabs and the archive remain. You can delete every tab; Settings > Tabs lets you create new ones.",function() local ok,why=CS:DeleteForgeTab(tabId); CS:ForgeStatus(ok and "Tab deleted." or why,not not ok); CS:RefreshControlCenter() end) end
    end)
end
local layout = CS.LayoutMainWindow
function CS:LayoutMainWindow()
    if self._forgeLayout then return end
    self._forgeLayout = true
    if self.forge then self:SyncForgeHeader() end
    layout(self)
    local f = self.mainWindow
    if f and self.forge then
        local a = self.forge.appearance
        local limits=self.GetEvolution and self:GetEvolution("presentation")
        local resizeKey=limits and table.concat({limits.minWidth or 320,limits.minHeight or 175,limits.maxWidth or 1600,limits.maxHeight or 1200},":") or "320:175:1600:1200"
        if f._csResizeLimits~=resizeKey then
            f:SetMinResize(limits and limits.minWidth or 320,limits and limits.minHeight or 175)
            f:SetMaxResize(limits and limits.maxWidth or 1600,limits and limits.maxHeight or 1200);f._csResizeLimits=resizeKey
        end
        self:ApplyForgeFont(f.chat); self:ApplyForgeFont(f.input)
        if not self.LayoutInputPlus or self.frameDB.nativeInputMode then f.input:SetHeight(F.Clamp(a.inputHeight, 22, 52)) end
        if f.channelButton then f.channelButton:SetHeight(F.Clamp(a.inputHeight, 22, 52)) end
        local limit = F.Clamp(self.frameDB.maxLines, 50, 5000)
        if f.chat._csMaxLines ~= limit then f.chat:SetMaxLines(limit); f.chat._csMaxLines = limit end
        self:LayoutForgeHeader()
        if a.hideTabs then
            f.tabDock:SetHeight(1); f.chat:ClearAllPoints(); f.chat:SetPoint("TOPLEFT", f.tabDock, "BOTTOMLEFT", self.frameDB.showScrollRail and 32 or 2, -6); f.chat:SetPoint("BOTTOMRIGHT", f.input, "TOPRIGHT", -2, 6)
        end
        if a.railSide == "right" and f.rail and f.rail:IsShown() then
            f.rail:ClearAllPoints(); f.rail:SetPoint("TOPRIGHT", f.tabDock, "BOTTOMRIGHT", 0, -6)
            f.chat:ClearAllPoints(); f.chat:SetPoint("TOPLEFT", f.tabDock, "BOTTOMLEFT", 2, -6); f.chat:SetPoint("BOTTOMRIGHT", f.input, "TOPRIGHT", -30, 6)
        end
        self:LayoutForgeTabPlacement()
        if not f.topResize then
            f.topResize = CreateFrame("Frame", nil, f); f.topResize:SetHeight(5); f.topResize:SetPoint("TOPLEFT", f, "TOPLEFT", 8, 0); f.topResize:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, 0); f.topResize:EnableMouse(true)
            f.topResize:SetScript("OnMouseDown", function(_,button) if button=="LeftButton" then CS:BeginMainResize("TOP") end end)
            f.topResize:SetScript("OnMouseUp", function() CS:EndMainResize() end)
            self:SetSimpleTooltip(f.topResize,"Resize chat height","Drag this top edge up to show more chat, or back down afterward. The bottom edge stays fixed. Enable Resize from top while locked under Window & resizing to use this while locked.")
        end
        if (a.topResize or self.frameDB.locked) and self:CanResizeMainWindow("TOP") then f.topResize:Show() else f.topResize:Hide() end
        if not f.edgeGrips then
            f.edgeGrips={}
            for _,side in ipairs({"LEFT","RIGHT","BOTTOM","TOPLEFT","TOPRIGHT","BOTTOMLEFT"}) do
                local grip=CreateFrame("Frame",nil,f); grip:EnableMouse(true)
                if side=="LEFT" or side=="RIGHT" then
                    grip:SetWidth(5); grip:SetPoint("TOP"..side,f,"TOP"..side,0,-8); grip:SetPoint("BOTTOM"..side,f,"BOTTOM"..side,0,8)
                elseif side=="BOTTOM" then
                    grip:SetHeight(5); grip:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",16,0); grip:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-20,0)
                else grip:SetWidth(8); grip:SetHeight(8); grip:SetPoint(side,f,side,0,0) end
                local direction=side
                grip:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then CS:BeginMainResize(direction) end end)
                grip:SetScript("OnMouseUp",function() CS:EndMainResize() end)
                f.edgeGrips[#f.edgeGrips+1]=grip
            end
        end
        for _,grip in ipairs(f.edgeGrips) do if a.topResize and not self.frameDB.locked then grip:Show() else grip:Hide() end end
        if f.writingStatus then
            if self.forge.writing.enabled and not self.frameDB.nativeInputMode then f.writingStatus:Show()
            else f.writingStatus:Hide() end
            if not self.LayoutInputPlus or self.frameDB.nativeInputMode then f.input:SetTextInsets(6,self.forge.writing.enabled and 34 or 6,0,0) end
        end
        if self.LayoutDockedControls then self:LayoutDockedControls() end
        self:LayoutForgePanes(); self:LayoutForgePanels()
        self:LayoutForgeHiddenControls()
        if self.RefreshChrome then self:RefreshChrome() end
        local size = tostring(f:GetWidth()) .. ":" .. tostring(f:GetHeight())
        if f._csLayoutSize ~= size then
            f._csLayoutSize = size
            -- Reflow after geometry settles, keeping the selected tab and read position.
            if self._mainResizeActive then self._resizeNeedsRefresh=true else self:ScheduleMessageRefresh() end
        end
    end
    self._forgeLayout = nil
end

function CS:LayoutForgeTabPlacement()
    local f,a=self.mainWindow,self.forge.appearance
    if not f or a.hideTabs then return end
    local dock=f.tabDock; local side=a.tabSide
    if side=="bottom" then
        dock:ClearAllPoints(); dock:SetPoint("BOTTOMLEFT",f.input,"TOPLEFT",0,6); dock:SetPoint("BOTTOMRIGHT",f.input,"TOPRIGHT",0,6)
        f.chat:ClearAllPoints(); f.chat:SetPoint("TOPLEFT",f,"TOPLEFT",self.frameDB.showScrollRail and 38 or 9,-(self:GetHeaderHeight()+16)); f.chat:SetPoint("BOTTOMRIGHT",dock,"TOPRIGHT",-2,6)
    elseif side=="left" or side=="right" then
        local tabWidth=F.Clamp(a.sideTabWidth or 112,60,220)
        local availableHeight=math.max(44,f:GetHeight()-self:GetHeaderHeight()-F.Clamp(a.inputHeight,22,52)-32)
        local rowHeight=dock._csRowHeight or 22
        local visible=math.max(1,math.floor(availableHeight/rowHeight)); local start=self.forgeSideTabStart or 1
        dock:ClearAllPoints(); dock:SetWidth(tabWidth); dock:SetHeight(availableHeight)
        dock:SetPoint(side=="left" and "TOPLEFT" or "TOPRIGHT",f,side=="left" and "TOPLEFT" or "TOPRIGHT",side=="left" and 8 or -8,-(self:GetHeaderHeight()+16))
        for i,tab in ipairs(self.tabs) do
            local b=dock.buttons[i]
            if i>=start and i<start+visible then
                b:Show(); b:ClearAllPoints(); local cfg=self.db.tabs[tab.id]; local visual=cfg and cfg.visual
                local compact=visual and visual.enabled and (visual.square or visual.mode=="letter" or visual.mode=="icon")
                b:SetWidth(compact and F.Clamp(visual.size,20,64) or tabWidth-5); b:SetHeight(compact and F.Clamp(visual.size,20,64) or 22); b:SetPoint("TOPLEFT",dock,"TOPLEFT",0,-(i-start)*rowHeight); b.text:SetWidth(b:GetWidth()-10)
                if self.StyleTabButton then self:StyleTabButton(tab,cfg,b) end
            else b:Hide() end
        end
        f.chat:ClearAllPoints()
        f.chat:SetPoint("TOPLEFT",f,"TOPLEFT",side=="left" and tabWidth+16 or 9,-(self:GetHeaderHeight()+16))
        f.chat:SetPoint("BOTTOMRIGHT",f.input,"TOPRIGHT",side=="right" and -(tabWidth+8) or -2,6)
        if f.rail then f.rail:Hide() end
        if #self.tabs>visible then
            dock.more:Show(); dock.more:ClearAllPoints(); dock.more:SetPoint("BOTTOMRIGHT",dock,"BOTTOMRIGHT",0,0)
            dock.more:SetScript("OnClick",function() CS.forgeSideTabStart=start+visible; if CS.forgeSideTabStart>#CS.tabs then CS.forgeSideTabStart=1 end; CS:LayoutMainWindow() end)
        end
    end
    if side=="top" or side=="bottom" then
        local growth=a.tabGrowth
        for i,b in ipairs(dock.buttons) do
            if b:IsShown() and b~=dock.more and (growth=="up" or growth=="left") then
                local point,relative,relativePoint,x,y=b:GetPoint(1)
                if growth=="up" then b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT",dock,"BOTTOMLEFT",x,-y)
                else b:ClearAllPoints(); b:SetPoint("TOPRIGHT",dock,"TOPRIGHT",-x,y) end
            end
        end
    end
end

function CS:GetForgeRoutingTabs()
    return self.forgeRoutingTabs or self.tabs
end

local panic=CS.PanicRestore
function CS:PanicRestore()
    panic(self)
    self:CancelSendQueue()
    for _,pane in pairs(self.forgePanes or {}) do pane:Hide() end
end

local rebuild=CS.RebuildTabs
function CS:RebuildTabs()
    rebuild(self)
    self.forgeRoutingTabs={}
    for id,cfg in pairs(self.db.tabs) do
        self.forgeRoutingTabs[#self.forgeRoutingTabs+1]={id=id}
        self.tabNames[id]=cfg.name or id
    end
    table.sort(self.forgeRoutingTabs,function(a,b) return a.id<b.id end)
end

local refresh = CS.RefreshMessages
function CS:ApplyForgeTabOption(id,kind)
    -- Receive/routing switches apply to future capture. They do not alter any
    -- existing buffers, geometry, global formatting or protected input ownership.
    if kind ~= "paint" or not self.db.tabs[id] then return end
    if self.frameDB.activeTab == id then refresh(self) end
    for _,pane in pairs(self.forgePanes or {}) do
        if pane:IsShown() and pane.cfg.tab == id then self:RefreshForgePane(pane) end
    end
end
function CS:RefreshMessages(force)
    refresh(self, force)
    if self.forge then
        if self.mainWindow then self:ApplyForgeFont(self.mainWindow.chat) end
        for _, pane in pairs(self.forgePanes or {}) do if pane:IsShown() then self:RefreshForgePane(pane) end end
    end
end

function CS:ApplyForgeSettings(geometry)
    if not self.forge then return end
    self.frameDB.tabMinWidth=F.Clamp(self.frameDB.tabMinWidth,30,500)
    self.frameDB.tabMaxWidth=F.Clamp(self.frameDB.tabMaxWidth,self.frameDB.tabMinWidth,500)
    self.formatRevision = (self.formatRevision or 0) + 1
    self:RebuildTabs(); self:LoadCustomLanguages(); self:ApplyForgeLogging()
    if self.ApplyForgeScale then self:ApplyForgeScale() end
    if self.ApplyForgeJournal then self:ApplyForgeJournal() end
    if self.forge.names.showLevel or self.forge.names.showGroup or self.forge.names.raidIcons or self.forge.names.completion then self:RefreshForgePlayerInfo() end
    if self.frameDB.nativeInputMode then self.frameDB.inputPriority="blizzard" end
    if self.mainWindow and geometry then
        local f = self.mainWindow; self:AnchorForgeMainWindow()
        f:SetWidth(self.frameDB.width); f:SetHeight(self.frameDB.height)
        if self.frameDB.shown==false then f:Hide() else f:Show() end
    end
    self:LayoutMainWindow(); self:RefreshMessages(); self:ApplyKeyCapture()
    self:RefreshControlCenter()
end

local initialize = CS.Initialize
function CS:Initialize()
    if self.initialized then return end
    initialize(self)
    self:LoadCustomLanguages(); self:RefreshForgePlayerInfo(); self:RestoreSessionData(); self:ApplyForgeSettings()
    local f = self.mainWindow
    if f and f.input then
        f.input:SetMaxBytes(10000)
        if self.forge.input.saveDraft then f.input:SetText(self.forge.input.draft or "") end
        f.input:SetScript("OnEnterPressed", function(edit)
            local text = edit:GetText(); local ok = CS:SendInput(text)
            if ok then edit:SetText(""); edit:ClearFocus() end
        end)
        f.chat:SetScript("OnMouseWheel", function(_, delta)
            for i = 1, F.Clamp(CS.forge.appearance.scrollLines, 1, 10) do CS:ScrollChat(delta > 0 and "up" or "down", IsShiftKeyDown and IsShiftKeyDown(), "mousewheel") end
        end)
        f.writingStatus=self:CreateButton(f.input,"Aa",24,18); f.writingStatus:SetPoint("RIGHT",f.input,"RIGHT",-4,0)
        f.writingStatus:SetScript("OnClick",function() CS:ShowWritingAssistant() end)
        f.writingStatus:SetScript("OnEnter",function(button)
            if ControlTooltip then
                ControlTooltip:SetOwner(button,"ANCHOR_TOPRIGHT"); ControlTooltip:SetText("Writing assistant")
                ControlTooltip:AddLine(button.words and #button.words>0 and ("Unknown: "..table.concat(button.words,", ")) or "No unknown words in the active dictionary.",0.85,0.9,1,true)
                ControlTooltip:AddLine("Click for suggestions. Starter dictionaries have limited coverage.",0.7,0.8,0.9,true); ControlTooltip:Show()
            end
        end)
        f.writingStatus:SetScript("OnLeave",function() if ControlTooltip then ControlTooltip:Hide() end end)
        local timer=CreateFrame("Frame"); timer:Hide(); self.writingTimer=timer
        timer:SetScript("OnUpdate",function(owner)
            if GetTime()<(owner.due or 0) then return end; owner:Hide()
            if not CS.forge.writing.enabled then return end
            local words=CS:CheckWritingText((f.input:GetText() or ""):sub(1,2000)); f.writingStatus.words=words
            f.writingStatus.text:SetText("Aa")
            if #words>0 then f.writingStatus.text:SetTextColor(1,0.65,0.35) else f.writingStatus.text:SetTextColor(0.65,0.9,0.75) end
        end)
        f.input:HookScript("OnTextChanged",function() timer.due=GetTime()+0.35; timer:Show() end)
        self:LayoutMainWindow()
    end
end

function CS:StyleForgeSlider(slider, vertical)
    self.chromeSliders=self.chromeSliders or setmetatable({},{__mode="k"}); self.chromeSliders[slider]=vertical and true or false
    local theme = self:GetChromePalette("settings")
    self:ApplyBackdrop(slider,theme.buttonFill,theme.buttonBorder)
    local track = slider._csTrack or slider:CreateTexture(nil,"ARTWORK"); slider._csTrack = track
    track:SetTexture("Interface\\Buttons\\WHITE8X8"); track:SetVertexColor(unpack(theme.buttonBorder)); track:ClearAllPoints()
    if vertical then track:SetWidth(3); track:SetPoint("TOP",slider,"TOP",0,-4); track:SetPoint("BOTTOM",slider,"BOTTOM",0,4)
    else track:SetHeight(3); track:SetPoint("LEFT",slider,"LEFT",5,0); track:SetPoint("RIGHT",slider,"RIGHT",-5,0) end
    local thumb = slider._csThumb or slider:CreateTexture(nil,"OVERLAY"); slider._csThumb = thumb
    thumb:SetTexture("Interface\\Buttons\\WHITE8X8"); thumb:SetWidth(10); thumb:SetHeight(vertical and (slider._csScrollThumbHeight or 28) or 16)
    local c = theme.icon; thumb:SetVertexColor(c[1],c[2],c[3],1); slider:SetThumbTexture(thumb)
end

function CS:AnchorForgeMainWindow()
    local f = self.mainWindow; if not f then return end
    local parentScale = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local scale = f.GetEffectiveScale and f:GetEffectiveScale() or 1
    local ratio = scale / math.max(0.01,parentScale)
    f:ClearAllPoints(); f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",self.frameDB.x/ratio,self.frameDB.y/ratio)
end

function CS:ApplyForgeScale()
    local f = self.mainWindow; if not f or not self.forge then return end
    local scale = F.Clamp(self.forge.appearance.scale,0.5,2)
    if f._csScale ~= scale then
        f:SetScale(scale); f._csScale = scale
        self:AnchorForgeMainWindow()
        if self.frameDB.nativeInputMode and self._nativeEditState and not (InCombatLockdown and InCombatLockdown()) then self:ReanchorNativeEditBox() end
    end
    for _,pane in pairs(self.forgePanes or {}) do
        local wanted = self.forge.workspace.layout == "free" and scale or 1
        if pane:GetScale() ~= wanted then pane:SetScale(wanted) end
    end
end

local saveGeometry = CS.SaveGeometry
function CS:SaveGeometry()
    saveGeometry(self)
    local f = self.mainWindow; if not f then return end
    local ratio = (f.GetEffectiveScale and f:GetEffectiveScale() or 1) / math.max(0.01,UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1)
    local x,y = f:GetLeft(),f:GetBottom()
    if x and y then self.frameDB.x=math.floor(x*ratio+0.5); self.frameDB.y=math.floor(y*ratio+0.5) end
end

local resetWindow = CS.ResetWindow
function CS:ResetWindow()
    resetWindow(self); self:AnchorForgeMainWindow()
end

function CS:LayoutForgeHiddenControls()
    local f = self.mainWindow; if not f then return end
    local missing = {}
    if self.frameDB.showScrollRail ~= false and f.rail then
        for _,b in ipairs(f.rail.buttons or {}) do
            if not (self.frameDB.emoteRailMode=="single" and b._csRailKey=="blizzemote") and (not f.rail:IsShown() or not b:IsShown()) then
                missing[#missing+1]={label="Rail: "..tostring(b._csRailKey or "button"),button=b}
            end
        end
    end
    if self.frameDB.headerMode~="hidden" then
        for _,key in ipairs(self:NormalizeHeaderButtonOrder()) do
            local b=self:GetHeaderButtonByKey(key)
            if b and self:IsHeaderButtonVisible(key,b) and not b:IsShown() then missing[#missing+1]={label=self.headerButtonNames[key] or key,button=b} end
        end
    end
    f._csMissingControls=missing
    if not self.forge.appearance.hiddenControlsIndicator or #missing==0 then if f.hiddenControls then f.hiddenControls:Hide() end; return end
    if not f.hiddenControls then
        local b=self:CreateButton(f,"+",17,14); f.hiddenControls=b
        b:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-9,28); b:SetFrameLevel(f:GetFrameLevel()+15)
        b:SetScript("OnClick",function(button)
            local entries={}; for i,entry in ipairs(f._csMissingControls or {}) do entries[#entries+1]={label=entry.label,value=i} end
            CS:ForgeDropdown(button,entries,nil,function(i)
                local entry=f._csMissingControls[i]; local handler=entry and entry.button:GetScript("OnClick")
                if handler then handler(entry.button,"LeftButton") end
            end)
        end)
    end
    local labels={}; for _,entry in ipairs(missing) do labels[#labels+1]=entry.label end
    self:SetSimpleTooltip(f.hiddenControls,tostring(#missing).." controls hidden by layout",table.concat(labels,"\n").."\nClick to use a hidden control. Enlarge the window or move the tab strip to reveal it.")
    f.hiddenControls:Show()
end


-- Clear the display independently of retained transcript/history, with no copies.
CS.defaults.profiles.Default.frame.clearTranscript=true
CS.defaults.profiles.Default.frame.clearBlizzard=false
function CS:ShouldShowTabUnread(id)
 local cfg=self.db and self.db.tabs and self.db.tabs[id]
 return not cfg or cfg.showUnread~=false
end
function CS:GetTabUnreadLabel(id,plain)
 local cfg=self.db and self.db.tabs and self.db.tabs[id] or {}
 local count=math.max(0,math.floor(self.unread[id] or 0));local limit=tonumber(cfg.unreadLimit) or 0
 local capped=limit>0 and count>=limit;local label=tostring(capped and limit or count)
 if capped and not plain and cfg.unreadLimitHighlight~=false then label="|cff"..F.Hex(cfg.unreadLimitColor or "ff4444")..label.."|r" end
 return label,capped
end
function CS:IsChatRecordAfterClear(id,record)
 if self._buildingTranscript then return true end
 local floor=self.chatClearFloors and self.chatClearFloors[id]
 if not floor then return true end
 return type(record)=="table" and type(record.messageId)=="number" and record.messageId>floor
end
function CS:ClearBlizzardChatDisplays()
 local count=0
 for i=1,NUM_CHAT_WINDOWS or 10 do
  local frame=_G["ChatFrame"..i]
  if frame and type(frame.Clear)=="function" then local ok=pcall(frame.Clear,frame);if ok then count=count+1 end end
 end
 return count
end
function CS:ClearChatBuffers(all,id)
 local ids={}
 if all then for tab in pairs(self.messages or {}) do ids[tab]=true end
 elseif id and self.db.tabs[id] then ids[id]=true else return false end
 local retain=self.frameDB.clearTranscript==false
 for i=#(self.combatDiagnosticLines or {}),1,-1 do if ids[self.combatDiagnosticLines[i].tab] then table.remove(self.combatDiagnosticLines,i) end end
 self.chatClearFloors=self.chatClearFloors or {}
 for tab in pairs(ids) do
  if retain then self.chatClearFloors[tab]=self.messageSerial or 0
  else self.messages[tab]={};self.chatClearFloors[tab]=nil end
  self.unread[tab]=0;if self.watchUnread then self.watchUnread[tab]=0 end
  if self.evolutionTabAlerts then self.evolutionTabAlerts[tab]=nil end
 end
 if not retain then
  for i=#(self.transcriptStack or {}),1,-1 do if ids[self.transcriptStack[i].tab] then table.remove(self.transcriptStack,i) end end
  local f=self.transcriptFrame
  if f and f:IsShown() and (all or f.tabId==false or ids[f.tabId]) then self:RefreshTranscriptView() end
 end
 if self.frameDB.clearBlizzard then self:ClearBlizzardChatDisplays() end
 self:RefreshMessages();self:RefreshTabs()
 for _,pane in pairs(self.forgePanes or {}) do if pane:IsShown() then self:RefreshForgePane(pane) end end
 return true
end
function CS:ClearChatTab(id) return self:ClearChatBuffers(false,id) end
function CS:ClearActiveTab() return self:ClearChatTab(self.frameDB.activeTab) end
function CS:ShowRetainedChatHistory(id)
 if id then if self.chatClearFloors then self.chatClearFloors[id]=nil end else self.chatClearFloors={} end
 self:RefreshMessages();for _,pane in pairs(self.forgePanes or {}) do if pane:IsShown() then self:RefreshForgePane(pane) end end
end
local transcript=CS.BuildTranscriptText
function CS:BuildTranscriptText(...)
 local old=self._buildingTranscript;self._buildingTranscript=true
 local ok,text,stats=pcall(transcript,self,...);self._buildingTranscript=old
 if not ok then error(text) end
 return text,stats
end
