-- Interface Reforge: one typed option renderer and reusable, scrollable inspectors.
local CS, F = ChatSmithing, ChatSmithing.Forge
local ControlTooltip=CS:GetUITooltip()
local pages = {
    {"overview", "Overview"}, {"window", "Window & layout"}, {"tabs", "Tabs & routing"}, {"panes", "Chat panes"},
    {"input", "Input & commands"}, {"writing", "Writing"}, {"dictionaries", "Dictionaries"},
    {"formatting", "Text & colors"}, {"names", "Player names"}, {"filters", "Filters"},
    {"notifications", "Highlights & alerts"}, {"history", "History & logging"}, {"journal", "Chat archive"}, {"clipboard", "Copy Stack"},
    {"header", "Header & shortcuts"}, {"appearance", "Chat appearance"}, {"panels", "Artwork panels"},
    {"profiles", "Profiles"}, {"blizzard", "Blizzard & add-ons"}, {"interface", "Settings interface"}, {"help", "Help & tests"},
}
local titleByPage = {}; for _, p in ipairs(pages) do titleByPage[p[1]] = p[2] end
CS.forgeSelection = {}
CS.forgeForm = {profileName = "", tabName = "", panelName = "", dictionary = "ptBR", alias = "", replacement = "", altName = ""}

local function option(label, kind, path, desc, values, lo, hi)
    return {label = label, kind = kind, path = path, desc = desc or "", values = values, min = lo, max = hi}
end
local function action(label, desc, fn) return {label = label, desc = desc, kind = "action", run = fn} end
local function info(label, desc) return {label = label, desc = desc, kind = "info"} end
local function heading(label) return {label = label, kind = "heading"} end
local function pair(label, value) return {label = label, value = value} end
local function choices(...)
    local out = {}; for _, v in ipairs({...}) do out[#out + 1] = type(v) == "table" and v or pair(v, v) end; return out
end
local yesNo = choices(pair("On", true), pair("Off", false))
local function field(label, kind, object, key, desc, values, lo, hi)
    local d = option(label, kind, nil, desc, values, lo, hi)
    d.target, d.key = object, key
    d.get = function() return object[key] end
    d.set = function(_, value) object[key] = value end
    return d
end
local function form(label, key, desc) return field(label, "text", CS.forgeForm, key, desc) end

function CS:GetForgeUITheme()
    local key = self.forge and self.forge.ui.theme or "darkwhite"
    local theme = F.Copy(self.themes[key] or self.themes.darkwhite or self.themes.blizzard)
    local r, g, b = F.RGB(self.forge and self.forge.ui.accent or "73cfff")
    theme.activeBorder = {r,g,b,1}; theme.border = {r * 0.6,g * 0.6,b * 0.6,1}
    theme.bg = theme.bg or {0.035,0.041,0.055,0.98}
    return theme
end

function CS:ForgeStyleButton(b)
    b._csChromeScope="settings"; self:StyleChromeButton(b)
    if b.text then b.text:SetWidth(math.max(20,b:GetWidth()-12)) end
    b:SetScript("OnEnter", function(owner)
        CS:StyleChromeButton(owner,true)
        local d = owner.descriptor
        if d and d.desc ~= "" and ControlTooltip then ControlTooltip:SetOwner(owner,"ANCHOR_RIGHT"); ControlTooltip:SetText(CS:ChromeHex("title",owner)..d.label.."|r"); ControlTooltip:AddLine(d.desc,0.85,0.9,1,true); ControlTooltip:Show() end
    end)
    b:SetScript("OnLeave", function(owner) CS:StyleChromeButton(owner,false); if ControlTooltip then ControlTooltip:Hide() end end)
end

function CS:ForgeStatus(message, success)
    self.forgeStatus = tostring(message or "")
    if self.controlFrame and self.controlFrame.status then
        self.controlFrame.status:SetText((success == false and "|cffff8888" or "|cff9cdbb3") .. self.forgeStatus .. "|r")
    end
end

function CS:ForgeGetOption(d)
    if d.get then return d.get(self) end
    if d.path then
        if d.path:sub(1,6) == "frame." then return F.GetPath(self.frameDB, d.path:sub(7)) end
        return F.GetPath(self.forge, d.path)
    end
end

function CS:ForgeSetOption(d, value)
    if d.kind == "number" then
        value = tonumber(value); if not value then self:ForgeStatus("Enter a number.", false); return end
        value = F.Clamp(value, d.min or -100000, d.max or 100000)
        if not d.fractional then value = math.floor(value + 0.5) end
    elseif d.kind == "color" then
        value = tostring(value):gsub("^#", "")
        if not value:match("^%x%x%x%x%x%x$") then self:ForgeStatus("Use six hexadecimal digits, such as 73cfff.", false); return end
        value = value:lower()
    elseif d.kind == "text" then value = tostring(value):sub(1, d.maxLength or 1000) end
    if d.path == "appearance.scale" and InCombatLockdown and InCombatLockdown() and self.frameDB.nativeInputMode then
        self:ForgeStatus("Change chat scale after combat while using Blizzard input.",false); return
    end
    if d.path == "frame.nativeInputMode" then
        if InCombatLockdown and InCombatLockdown() then self:ForgeStatus("Change native input after combat.",false); return end
        self:SetNativeInputMode(value)
    elseif d.path == "frame.inputPriority" then self:SetInputPriority(value)
    elseif d.set then d.set(self, value)
    elseif d.path then
        if d.path:sub(1,6) == "frame." then F.SetPath(self.frameDB, d.path:sub(7), value)
        else F.SetPath(self.forge, d.path, value) end
    end
    if d.changed then d.changed(self, value) end
    if d.applyTab then self:ApplyForgeTabOption(d.applyTab,d.applyKind)
    elseif not d.noApply then self:ApplyForgeSettings(d.path == "frame.width" or d.path == "frame.height" or d.path == "frame.x" or d.path == "frame.y") end
    self:ForgeStatus(d.label .. " updated.", true)
    self:RefreshControlCenter()
end

-- Reusable scrolling area: fixed viewport, explicit range and clamped slider/wheel.
function CS:ForgeScroll(parent, width, height)
    local outer = CreateFrame("Frame", nil, parent); outer:SetWidth(width); outer:SetHeight(height)
    local scroll = CreateFrame("ScrollFrame", nil, outer); scroll:SetPoint("TOPLEFT",outer,"TOPLEFT",0,0); scroll:SetPoint("BOTTOMRIGHT",outer,"BOTTOMRIGHT",-18,0)
    local child = CreateFrame("Frame", nil, scroll); child:SetWidth(math.max(1,width-18)); child:SetHeight(height); scroll:SetScrollChild(child)
    local bar = CreateFrame("Slider", nil, outer); bar:SetPoint("TOPRIGHT",outer,"TOPRIGHT",-1,-2); bar:SetPoint("BOTTOMRIGHT",outer,"BOTTOMRIGHT",-1,2); bar:SetWidth(12)
    bar:SetOrientation("VERTICAL"); bar:SetMinMaxValues(0,0); bar:SetValueStep(1); bar:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    self:StyleForgeSlider(bar, true)
    local function range()
        -- The scroll frame fills the outer frame vertically. Pixel rounding of
        -- two independently anchored edges must not create a phantom scrollbar.
        local overflow=(child:GetHeight() or 0)-(outer:GetHeight() or height)
        return overflow>1 and overflow or 0
    end
    bar:SetScript("OnValueChanged",function(_, value) scroll:SetVerticalScroll(F.Clamp(value,0,range())) end)
    outer:EnableMouseWheel(true); scroll:EnableMouseWheel(true)
    local wheel = function(_,delta) bar:SetValue(F.Clamp(bar:GetValue()-delta*44,0,range())) end
    outer:SetScript("OnMouseWheel",wheel); scroll:SetScript("OnMouseWheel",wheel)
    outer.scroll, outer.child, outer.bar = scroll, child, bar
    outer._csScrollArea=outer; scroll._csScrollArea=outer; child._csScrollArea=outer
    function outer:BindMouseWheel(owner)
        owner:EnableMouseWheel(true); owner:SetScript("OnMouseWheel",wheel)
    end
    outer:BindMouseWheel(child); outer:BindMouseWheel(bar)
    function outer:UpdateRange()
        local max = range(); bar:SetMinMaxValues(0,max); bar:SetValue(F.Clamp(bar:GetValue(),0,max))
        self.scrollRange=max
        local track=math.max(1,self:GetHeight()-4)
        bar._csScrollThumbHeight=math.min(track,math.max(24,track*math.min(1,self:GetHeight()/math.max(1,child:GetHeight()))))
        if bar._csThumb then bar._csThumb:SetHeight(bar._csScrollThumbHeight) end
        if max > 0 then bar:Show() else bar:Hide() end
        child:SetWidth(math.max(1,scroll:GetWidth()))
    end
    outer:SetScript("OnSizeChanged",function() outer:UpdateRange() end)
    return outer
end

function CS:BindForgeScrollWheel(owner,parent)
    parent=parent or (owner.GetParent and owner:GetParent())
    while parent do
        if parent._csScrollArea then parent._csScrollArea:BindMouseWheel(owner); return end
        parent=parent.GetParent and parent:GetParent()
    end
end

function CS:ForgeDropdown(anchor, values, current, choose)
    if self.forgeDropdown and self.forgeDropdown:IsShown() and self.forgeDropdown.anchor==anchor then self:DismissTransientMenus(); return end
    if self.forgeDropdown then self.forgeDropdown:Hide() end
    local f = self.forgeDropdown
    if not f then
        f = CreateFrame("Frame", "ChatSmithing_ForgeDropdown", UIParent); self.forgeDropdown = f
        f:SetFrameStrata("TOOLTIP"); f:SetClampedToScreen(true); f:EnableMouse(true); f.buttons = {}
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = "ChatSmithing_ForgeDropdown" end
        f.viewport = self:ForgeScroll(f,300,240); f.viewport:SetPoint("TOPLEFT",f,"TOPLEFT",5,-5)
    end
    if type(values) == "function" then values = values(self) end
    values = values or {}
    f.anchor=anchor; f._csChromeScope=self:GetChromeScope(anchor)
    self:TrackTransientMenu(f,anchor)
    f:ClearAllPoints(); f:SetPoint("TOPRIGHT",anchor,"BOTTOMRIGHT",0,-3); f:SetWidth(math.max(260,anchor:GetWidth())); f:SetHeight(math.min(250,#values*26+10))
    f.viewport:SetWidth(f:GetWidth()-10); f.viewport:SetHeight(f:GetHeight()-10)
    self:ApplyBackdrop(f,self:GetForgeUITheme().bg,self:GetForgeUITheme().activeBorder)
    for i, choice in ipairs(values) do
        local b = f.buttons[i]
        if not b then b = self:CreateButton(f.viewport.child,"",240,24); f.buttons[i] = b end
        b:ClearAllPoints(); b:SetPoint("TOPLEFT",f.viewport.child,"TOPLEFT",0,-(i-1)*26); b:SetPoint("RIGHT",f.viewport.child,"RIGHT",-2,0)
        b.text:SetText((choice.value == current and "* " or "") .. tostring(choice.label)); b:Show(); self:ForgeStyleButton(b)
        local selected = choice.value
        b:SetScript("OnClick",function() f:Hide(); choose(selected) end)
    end
    for i = #values+1,#f.buttons do f.buttons[i]:Hide() end
    f.viewport.child:SetHeight(math.max(1,#values*26)); f.viewport.bar:SetValue(0); f.viewport:UpdateRange(); f:Show()
end

function CS:ShowForgeText(title, text, readOnly, apply)
    local f = self.forgeText
    if not f then
        f = CreateFrame("Frame", "ChatSmithing_ForgeText", UIParent); self.forgeText = f; f._csChromeScope="settings"
        f:SetWidth(680); f:SetHeight(460); f:SetPoint("CENTER",UIParent,"CENTER",0,0); f:SetClampedToScreen(true); f:SetFrameStrata("DIALOG"); f:EnableMouse(true); f:SetMovable(true)
        f.title = self:CreateText(f,"","LEFT"); f.title:SetPoint("TOPLEFT",f,"TOPLEFT",16,-16); f.title:SetWidth(590); f.title:SetHeight(20)
        f.drag = CreateFrame("Frame",nil,f); f.drag:SetPoint("TOPLEFT",f,"TOPLEFT",0,0); f.drag:SetPoint("TOPRIGHT",f,"TOPRIGHT",-40,0); f.drag:SetHeight(40); f.drag:EnableMouse(true)
        f.drag:SetScript("OnMouseDown",function() f:StartMoving() end); f.drag:SetScript("OnMouseUp",function() f:StopMovingOrSizing() end)
        f.viewport = self:ForgeScroll(f,648,320); f.viewport:SetPoint("TOPLEFT",f,"TOPLEFT",16,-48)
        f.edit = self:CreateEditBox(f.viewport.child,620,338); f.edit:SetPoint("TOPLEFT",f.viewport.child,"TOPLEFT",0,0); f.edit:SetMultiLine(true); f.edit:SetMaxLetters(1000000); f.edit:SetMaxBytes(1000000); f.edit:SetTextInsets(8,8,8,8)
        f.edit:SetFont("Fonts\\ARIALN.TTF",12,"")
        f.edit:SetScript("OnTextChanged",function(edit)
            local width = math.max(20,edit:GetWidth()-16)
            local text = edit:GetText() or ""; local lines = 1
            for line in (text.."\n"):gmatch("(.-)\n") do lines = lines + math.max(1,math.ceil(#F.Characters(line)/(width/7))) end
            local h = math.min(300000,math.max(320,lines*16+20)); edit:SetHeight(h); f.viewport.child:SetHeight(h); f.viewport:UpdateRange()
        end)
        f.edit:SetScript("OnEnterPressed",function(edit) edit:Insert("\n") end)
        f.edit:SetScript("OnKeyDown",function(edit,key) if key == "C" and IsControlKeyDown and IsControlKeyDown() then CS:AddClipboard(edit:GetText(),f.title:GetText()) end end)
        f.note = self:CreateWrappedLabel(f,"",16,-378,420,64)
        f.apply = self:CreateButton(f,"Apply",90,26); f.apply:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-16,14)
        local close = self:CreateButton(f,"X",26,24); close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-10,-10); close:SetScript("OnClick",function() f:Hide() end)
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1] = "ChatSmithing_ForgeText" end
    end
    self:ApplyBackdrop(f,self:GetForgeUITheme().bg,self:GetForgeUITheme().activeBorder)
    if f.suggestions then f.suggestions:Hide() end
    f.title:SetText(title); f.edit:SetText(text or ""); f.viewport.bar:SetValue(0); f:Show(); f.edit:SetFocus()
    f.note:SetText(readOnly and "Select text and press Ctrl+C. Copy Stack records this ChatSmithing text; the game cannot read the system clipboard." or "Paste or edit data, then Apply. Imports do not execute Lua.")
    if readOnly then
        f.edit:HighlightText(); f.apply.text:SetText("Capture")
        f.apply:SetScript("OnClick",function() CS:AddClipboard(f.edit:GetText(),title); CS:ForgeStatus("Text added to Copy Stack.",true) end)
    else
        f.apply.text:SetText("Apply")
        f.apply:SetScript("OnClick",function()
            local ok, err = apply(f.edit:GetText())
            if ok then f:Hide(); CS:ForgeStatus(type(ok)=="number" and (ok.." entries imported.") or "Applied.",true); CS:RefreshControlCenter()
            else f.note:SetText("|cffff8888"..tostring(err or "Unable to apply").."|r") end
        end)
    end
end

function CS:CreateForgeOptionRow(parent)
    local row = CreateFrame("Frame",nil,parent); row:SetHeight(66)
    row.label = self:CreateText(row,"","LEFT"); row.label:SetPoint("TOPLEFT",row,"TOPLEFT",8,-8); row.label:SetHeight(18)
    row.desc = self:CreateText(row,"","LEFT"); row.desc:SetPoint("TOPLEFT",row,"TOPLEFT",8,-28); row.desc:SetHeight(32); row.desc:SetJustifyV("TOP"); self:SetChromeText(row.desc,"muted",parent)
    row.button = self:CreateButton(row,"",180,28); row.button:SetPoint("TOPRIGHT",row,"TOPRIGHT",-8,-8)
    row.edit = self:CreateEditBox(row,180,28); row.edit:SetPoint("TOPRIGHT",row,"TOPRIGHT",-8,-8); row.edit:SetMaxLetters(1000)
    row.swatch = row.edit:CreateTexture(nil,"OVERLAY"); row.swatch:SetPoint("RIGHT",row.edit,"RIGHT",-5,0); row.swatch:SetWidth(16); row.swatch:SetHeight(16)
    row.colorButton=CreateFrame("Button",nil,row); row.colorButton:SetWidth(24); row.colorButton:SetHeight(28); row.colorButton:SetPoint("TOPRIGHT",row,"TOPRIGHT",-8,-8)
    row.colorButton:SetScript("OnClick",function()
        local d=row.descriptor; if not ColorPickerFrame or not ColorPickerFrame.SetColorRGB then CS:ForgeStatus("Enter a six-digit hex color in the field.",true); return end
        local previous=CS:ForgeGetOption(d); local picker=ColorPickerFrame
        picker:Hide(); picker.hasOpacity=false; picker.previousValues=previous
        picker.func=function()
            local r,g,b=picker:GetColorRGB()
            CS:ForgeSetOption(d,string.format("%02x%02x%02x",math.floor(r*255+0.5),math.floor(g*255+0.5),math.floor(b*255+0.5)))
        end
        picker.cancelFunc=function() CS:ForgeSetOption(d,previous or "ffffff") end
        picker:SetColorRGB(F.RGB(previous)); picker:Show()
    end)
    row.slider = CreateFrame("Slider",nil,row); row.slider:SetPoint("BOTTOMRIGHT",row,"BOTTOMRIGHT",-12,5); row.slider:SetWidth(176); row.slider:SetHeight(18); row.slider:SetOrientation("HORIZONTAL")
    self:StyleForgeSlider(row.slider, false)
    row.edit:SetScript("OnEnterPressed",function(edit) CS:ForgeSetOption(row.descriptor,edit:GetText()); edit:ClearFocus() end)
    row.edit:SetScript("OnEditFocusLost",function(edit)
        if not row.updating and row.descriptor and tostring(CS:ForgeGetOption(row.descriptor) or "") ~= edit:GetText() then CS:ForgeSetOption(row.descriptor,edit:GetText()) end
        if CS.forgeUIRefreshPending then CS.forgeUIRefreshPending=nil; CS:BuildForgePage() end
    end)
    row.slider:SetScript("OnValueChanged",function(_,value)
        if row.updating or not row.descriptor then return end
        local d = row.descriptor; if not d.fractional then value = math.floor(value+0.5) end
        row.edit:SetText(d.fractional and string.format("%.2f",value) or tostring(value)); row.pendingValue = value
    end)
    row.slider:SetScript("OnMouseUp",function() if row.pendingValue ~= nil then CS:ForgeSetOption(row.descriptor,row.pendingValue); row.pendingValue = nil end end)
    return row
end

function CS:RenderForgeRow(row, d, y, width)
    row.updating = true; row.descriptor = d; row:SetPoint("TOPLEFT",row:GetParent(),"TOPLEFT",0,-y); row:SetWidth(width)
    local special = d.kind == "heading" or d.kind == "info"
    local controlWidth = math.floor(math.min(270,math.max(180,width*0.42)))
    row.label:SetWidth(special and width-20 or width-controlWidth-28); row.desc:SetWidth(special and width-20 or width-controlWidth-28)
    row.label:SetText(d.label or ""); row.desc:SetText(d.desc or "")
    local labelHeight = math.max(18,row.label:GetStringHeight())
    local descHeight = math.max(18,row.desc:GetStringHeight())
    row.label:SetHeight(labelHeight); row.desc:SetHeight(descHeight)
    row.desc:ClearAllPoints(); row.desc:SetPoint("TOPLEFT",row.label,"BOTTOMLEFT",0,-5)
    self:SetChromeText(row.label,d.kind=="heading" and "title" or "text",row:GetParent())
    self:SetChromeText(row.desc,"muted",row:GetParent())
    row:SetHeight(d.kind == "heading" and labelHeight+18 or math.max(70,labelHeight+descHeight+26))
    row.button:Hide(); row.edit:Hide(); row.slider:Hide(); row.swatch:Hide(); row.colorButton:Hide()
    if not special then
        local v = self:ForgeGetOption(d)
        if d.kind == "text" or d.kind == "number" or d.kind == "color" then
            row.edit:SetWidth(controlWidth); row.edit:SetText(v == nil and "" or tostring(v)); row.edit:Show()
            if d.kind == "color" then row.swatch:SetTexture(F.RGB(v)); row.swatch:Show(); row.colorButton:Show(); row.edit:SetTextInsets(6,26,0,0) else row.edit:SetTextInsets(6,6,0,0) end
            if d.kind == "number" and d.min and d.max then
                row.slider:SetWidth(controlWidth-8); row.slider:SetMinMaxValues(d.min,d.max); row.slider:SetValueStep(d.fractional and 0.01 or 1); row.slider:SetValue(tonumber(v) or d.min); row.slider:Show()
            end
        else
            row.button:SetWidth(controlWidth); row.button:Show(); row.button.descriptor = d; self:ForgeStyleButton(row.button)
            if d.kind == "action" then row.button.text:SetText(d.button or "Open")
            elseif d.kind == "toggle" then row.button.text:SetText(v and "On" or "Off")
            elseif d.kind == "select" then
                local values = type(d.values)=="function" and d.values(self) or d.values or {}; local label = tostring(v or "Choose...")
                for _, entry in ipairs(values) do if entry.value == v then label = entry.label; break end end
                row.button.text:SetText(label .. "  v")
            end
            row.button:SetScript("OnClick",function(button)
                if d.kind == "action" then d.run(CS)
                elseif d.kind == "toggle" then CS:ForgeSetOption(d,not CS:ForgeGetOption(d))
                elseif d.kind == "select" then CS:ForgeDropdown(button,d.values,CS:ForgeGetOption(d),function(value) CS:ForgeSetOption(d,value) end) end
            end)
        end
        self:ApplyBackdrop(row.edit,self:GetForgeUITheme().input,self:GetForgeUITheme().border)
    end
    row.updating = nil; row:Show()
    return row:GetHeight()+4
end

local function fractional(d) d.fractional = true; return d end
local function selectNames(t, label)
    local out = {}; for _, key in ipairs(F.Keys(t)) do out[#out+1] = pair(label and label(t[key],key) or key,key) end; return out
end
local function selected(kind, values, fallback)
    local id = CS.forgeSelection[kind]
    if id == nil or not values[id] then id = fallback or F.Keys(values)[1]; CS.forgeSelection[kind] = id end
    return id, values[id]
end
local function selector(kind, label, values, getLabel)
    local d = {label=label,kind="select",desc="Choose an entry to inspect. Lists scroll when they contain many entries."}
    d.selection = kind
    d.values = function() return selectNames(values,getLabel) end
    d.get = function() return CS.forgeSelection[kind] end
    d.set = function(_,v) CS.forgeSelection[kind]=v end; d.noApply = true
    return d
end
local function listFields(out, entries) for _, entry in ipairs(entries) do out[#out+1] = entry end end
local function report(ok, err, success) CS:ForgeStatus(ok and (success or "Done.") or err,not not ok); CS:RefreshControlCenter() end

function CS:ForgeManagerRows(page)
    local out = {}
    if page == "profiles" then
        out[#out+1] = info("Active: "..tostring(ChatSmithingDB.profile),"Each character remembers its selected profile. Exports include layout, tabs, filters and writing settings; chat text, drafts, clipboard and stash are excluded.")
        local id, profile = selected("profiles",ChatSmithingDB.profiles,ChatSmithingDB.profile)
        out[#out+1] = selector("profiles","Profile",ChatSmithingDB.profiles)
        out[#out+1] = form("New profile name","profileName","Use a new name for creation or import. Existing profiles are never overwritten by import.")
        out[#out+1] = action("Create from current","Copy all current settings into a new named profile.",function() report(CS:CreateProfile(CS.forgeForm.profileName,true)) end)
        out[#out+1] = action("Create defaults","Create a fresh named profile with the default settings.",function() report(CS:CreateProfile(CS.forgeForm.profileName,false)) end)
        out[#out+1] = action("Apply selected profile","Switch this character to the selected profile. Unavailable during combat.",function() report(CS:ApplyProfile(id)) end)
        out[#out+1] = action("Export selected profile","Open a selectable, data-only profile string.",function() local text,err=CS:ExportProfile(id); if text then CS:ShowForgeText("Export profile: "..id,text,true) else report(nil,err) end end)
        out[#out+1] = action("Import as new profile","Paste a CSF1 profile. It is validated before being added.",function() CS:ShowForgeText("Import profile", "",false,function(text) return CS:ImportProfile(CS.forgeForm.profileName,text) end) end)
        out[#out+1] = action("Delete selected profile","Active and Default profiles are kept. Character references fall back to Default.",function() report(CS:DeleteProfile(id)) end)
        out[#out+1] = action("Recover previous settings","Copy the last applied profile's predecessor into a new profile.",function()
            local name=F.Trim(CS.forgeForm.profileName)
            if not ChatSmithingDB.lastProfileBackup then report(nil,"No profile switch backup yet."); return end
            local created,err=CS:CreateProfile(name,false); if not created then report(nil,err); return end
            ChatSmithingDB.profiles[created]=F.Copy(ChatSmithingDB.lastProfileBackup); report(true,nil,"Recovery profile created.")
        end)
        out[#out+1] = info("Character assignments",table.concat(F.Keys(ChatSmithingDB.characters)," / "))
    elseif page == "tabs" then
        local id,cfg = selected("tabs",self.db.tabs,self.frameDB.activeTab)
        out[#out+1] = selector("tabs","Tab",self.db.tabs,function(t) return t.name..(t.shown==false and " (hidden)" or "") end)
        out[#out+1] = form("New tab name","tabName","Create a custom tab or name a duplicate.")
        out[#out+1] = action("Create tab","New chat tabs initially receive Say, Whisper, Party and Guild only. Existing and duplicated tabs keep their routing.",function() CS:CreateCustomTab(CS.forgeForm.tabName); CS:RefreshControlCenter() end)
        out[#out+1] = action("Duplicate selected tab","Copy its appearance, routing and current history.",function() local new,err=CS:DuplicateForgeTab(id,CS.forgeForm.tabName); if new then CS.forgeSelection.tabs=new end; report(new,err) end)
        out[#out+1] = action("Delete all tabs","Delete every tab and its buffer, leaving an empty workspace. The archive, sent history and settings are retained. Create a new tab here whenever you want.",function() report(CS:DeleteAllForgeTabs()) end)
        out[#out+1] = action("Reset tabs to defaults","Restore the starter tab layout.",function() CS:ConfirmConfigAction("Reset tabs to defaults","Replace the current tab configuration with the starter tabs? Custom tabs and their buffers are removed. The archive and sent history are retained.",function() CS:ResetTabsToDefault() end) end)
        if cfg then
            cfg.routing = cfg.routing or {}
            listFields(out,{
                heading("Appearance & order"),field("Name","text",cfg,"name","Full name shown in the manager and when no short name is set."),
                field("Short name","text",cfg,"shortName","Optional compact name displayed on the tab."),field("Show tab","toggle",cfg,"shown","Hide this tab while keeping its routing and buffer. Any tab can also be deleted."),
                field("Width (0 = automatic)","number",cfg,"width","Individual tab width in pixels.",nil,0,500),field("Text color","color",cfg,"color","Six hexadecimal digits; blank uses the theme."),
                field("Order","number",cfg,"order","Drag tabs or set their order here.",nil,1,200),
                heading("Routing"),field("Use custom routing","toggle",cfg.routing,"custom","Off keeps the built-in tab's event selection, then applies the refinements below."),
                field("Event names","text",cfg.routing,"events","Comma-separated event fragments; empty accepts any allowed event."),
                field("Channel names","text",cfg.routing,"channels","Comma-separated channel-name fragments."),field("Authors","text",cfg.routing,"authors","Comma-separated player-name fragments."),
                field("Include text","text",cfg.routing,"include","Keep messages containing at least one of these comma-separated phrases."),
                field("Exclude text","text",cfg.routing,"exclude","Reject messages containing any of these comma-separated phrases."),
                field("Hide all system/add-on output","toggle",cfg.routing,"hideServer","Hide every system event and direct native add-on print in this tab. For selective server notices use the separate notice filter below."),
            })
            cfg.routing.categories = cfg.routing.categories or {}
            for _, cat in ipairs({"say","yell","guild","officer","party","raid","whisper","channel","system","loot","emote","achievement","error","monster","other"}) do
                out[#out+1] = field("Category: "..cat,"toggle",cfg.routing.categories,cat,"With no categories selected, all categories allowed by this tab are accepted.")
            end
            out[#out+1] = action("Show in another pane","Create an independent chat pane for this tab.",function() report(CS:CreateForgePane(id)) end)
            out[#out+1] = action("Copy tab transcript","Open selectable text and record it in Copy Stack.",function() CS:CopyForgeTab(id) end)
            out[#out+1] = action("Delete tab","Delete this tab and its buffer. Any tab can be deleted, including the last one. The archive is retained.",function() report(CS:DeleteForgeTab(id)) end)
            for _,d in ipairs(out) do
                if d.target == cfg.routing or d.target == cfg.routing.categories then d.applyTab=id; d.applyKind="routing" end
            end
        end
    elseif page == "panes" then
        listFields(out,{
            info("Independent views","Panes share captured messages and hyperlinks. Each pane has its own tab, search and read position. Free windows move independently; tiled panes share the main window. Up to 16 secondary panes."),
            option("Arrangement","select","workspace.layout","Choose free windows, horizontal/vertical splits, or a grid.",choices("free","horizontal","vertical","grid")),
            option("Grid columns","number","workspace.columns","Used by the grid arrangement.",nil,1,8),
            action("Add chat pane","Create another view of the active tab.",function() local id,err=CS:CreateForgePane(); if id then CS.forgeSelection.panes=id end; report(id,err) end),
        })
        local map={}; for _,p in ipairs(self.forge.workspace.panes) do map[p.id]=p end
        local id,cfg=selected("panes",map)
        out[#out+1]=selector("panes","Pane",map,function(p) return p.name end)
        if cfg then
            listFields(out,{
                field("Name","text",cfg,"name","Title of this pane."),field("Source tab","select",cfg,"tab","Select which tab supplies messages.",function() return selectNames(CS.db.tabs,function(t) return t.name end) end),
                field("Visible","toggle",cfg,"shown","Show or hide this pane."),field("Lock movement","toggle",cfg,"locked","Applies to free windows."),
                field("Search","text",cfg,"search","Only this pane is filtered. Its header copy button uses the same search."),
                field("Font size (0 = shared)","number",cfg,"fontSize","Override this pane's font size.",nil,0,28),
                field("Width","number",cfg,"width","Free-window width.",nil,240,1600),field("Height","number",cfg,"height","Free-window height.",nil,140,1200),
                field("Horizontal position","number",cfg,"x","Free-window position from the screen's left edge.",nil,-1000,3000),field("Vertical position","number",cfg,"y","Free-window position from the screen's bottom edge.",nil,-1000,2000),
                action("Delete pane","Remove this view; its source tab and messages remain available.",function() CS:DeleteForgePane(id); CS:RefreshControlCenter() end),
            })
        end
    elseif page == "filters" then
        local rules = self:GetWatchFilters(); local map={}; for i,rule in ipairs(rules) do self:EnsureFilterShape(rule); map[i]=rule end
        local id,rule=selected("filters",map)
        out[#out+1]=option("Enable filters","toggle","frame.watchFiltersEnabled","Apply message rules and their actions.")
        out[#out+1]=info("Block a repeated line","Ctrl+right-click a sender's name, or right-click a tab and choose Block a recent message. The rule uses the exact message text and its original channel.")
        out[#out+1]=selector("filters","Rule",map,function(r,i) return i.." / "..r.name.." ("..tostring(r.hits or 0)..")" end)
        out[#out+1]=action("New rule","Create a rule, then edit its match text and actions.",function() CS:NewWatchFilter("new phrase"); CS.forgeSelection.filters=#CS.db.filters; CS:RefreshControlCenter() end)
        if rule then
            listFields(out,{
                field("Name","text",rule,"name","A descriptive rule name."),field("Enabled","toggle",rule,"enabled","Disabled rules retain their settings and statistics."),
                field("Direction","select",rule,"direction","Outbound rules apply to ChatSmithing's custom input. Native Blizzard/WIM sends retain their own handlers.",choices("inbound","outbound","both")),
                field("Match text","text",rule,"match","Text or Lua pattern to match."),field("Match mode","select",rule,"matchMode","Pattern errors are contained. Complex repetition is limited.",choices("contains","exact","starts","ends","word","pattern")),
                field("Case sensitive","toggle",rule,"caseSensitive","Match uppercase and lowercase exactly."),field("Author contains","text",rule,"author","Optional player-name restriction."),field("Channel contains","text",rule,"channel","Optional channel-name restriction."),
                field("Replacement","text",rule,"replacement","Used when Rewrite is enabled. Plain rules use literal replacement; pattern rules accept Lua captures."),
            })
            if rule.matchBody then
                out[#out+1]=field("Exact channel","text",rule,"exactChannel","Channel name without its number or zone. Leave blank for every channel.")
                out[#out].set=function(_,value) rule.exactChannel=CS:TabChannelKey(F.Trim(value)) end
            end
            for _,a in ipairs({{"mark","Mark line"},{"tabAlert","Unread tab alert"},{"sound","Play sound"},{"block","Block message"},{"copyFiltered","Copy to Filtered tab"},{"saveToStash","Save to stash"},{"rewrite","Rewrite match"},{"popup","Popup message"}}) do
                local d=field(a[2],"toggle",rule.actions,a[1],"Independent action for this rule.")
                if a[1]=="copyFiltered" then d.changed=function(_,enabled) if enabled then CS:EnsureFilteredTab(true) end end end
                out[#out+1]=d
            end
            rule.channels=rule.channels or {}
            for _,cat in ipairs({"say","yell","guild","officer","party","raid","whisper","channel","system","loot","emote","achievement","error","monster"}) do out[#out+1]=field("Scope: "..cat,"toggle",rule.channels,cat,"No scope selected means all categories.") end
            out[#out+1]=info("Statistics",tostring(rule.hits or 0).." hits / Last: "..tostring(rule.lastMatchedText or "none")..(rule.patternError and (" / "..rule.patternError) or ""))
            out[#out+1]=action("Test against active tab","Count matches without sending messages or running rule actions.",function()
                local hits=0; for _,r in ipairs(CS.messages[CS.frameDB.activeTab] or {}) do if CS:FilterMatchesText(rule,CS:GetFilterPlainText(r),r) then hits=hits+1 end end; CS:ForgeStatus(hits.." matching lines.",true)
            end)
            out[#out+1]=action("Duplicate rule","Copy this rule without its hit statistics.",function() local copy=F.Copy(rule); copy.name=copy.name.." copy"; copy.hits=0; copy.id=CS:MakeFilterId("forge"); rules[#rules+1]=copy; CS.forgeSelection.filters=#rules; CS:RefreshControlCenter() end)
            out[#out+1]=action("Delete rule","Remove the selected rule.",function() table.remove(rules,id); CS.forgeSelection.filters=nil; CS:RefreshControlCenter() end)
            out[#out+1]=action("Reset statistics","Reset this rule's hit counter and last-match text.",function() rule.hits=0; rule.lastMatchedText=nil; CS:RefreshControlCenter() end)
        end
        out[#out+1]=action("Open stash","Inspect text explicitly saved by rules.",function() CS:ShowStashViewer() end)
    elseif page == "dictionaries" then
        out[#out+1]=info("Dictionary packs","Full English (US) and PT-BR source dictionaries are bundled with supported affix rules. Check the language status below; automatic suggestions wait until it is ready. Use a new language identifier for imported dictionaries. Personal corrections are exact typo=replacement pairs.")
        out[#out+1]=option("Active language","select","writing.language","Choose a loaded dictionary.",function() return selectNames(CS.languages,function(d) return d.label.." ("..d.count..")" end) end)
        out[#out+1]=form("Language identifier","dictionary","For example enUS, ptBR, esES or your own identifier.")
        out[#out+1]=action("Import dictionary","Paste one UTF-8 word per line. Up to 20000 words / 500000 bytes.",function() CS:ShowForgeText("Import dictionary","",false,function(text) return CS:ImportDictionary(CS.forgeForm.dictionary,text) end) end)
        out[#out+1]=form("Word to learn","replacement","Add one accepted word to the active dictionary.")
        out[#out+1]=action("Learn word","Store this word in your personal dictionary.",function() report(CS:AddDictionaryWord(CS.forgeForm.replacement)) end)
        out[#out+1]=action("Export custom words","Export the imported/learned words for the active language.",function() local list=F.Keys(CS.forge.writing.customWords[CS.forge.writing.language] or {}); CS:ShowForgeText("Custom dictionary",table.concat(list,"\n"),true) end)
        out[#out+1]=action("Edit personal corrections","One typo=replacement per line. Corrections apply only at the selected correction level.",function() CS:EditForgeMap("Personal corrections",CS.forge.writing.replacements) end)
    elseif page == "clipboard" then
        listFields(out,{
            info("Copy Stack","A clipboard collection for text captured through ChatSmithing: URLs, tab transcripts and copy windows. It cannot monitor the operating system clipboard or other add-ons' copy actions."),
            option("Enable Copy Stack","toggle","history.clipboard","Capture ChatSmithing copy actions."),option("Keep between sessions","toggle","history.clipboardPersist","Save captured text in this profile. Off uses a session-only stack."),
            option("Maximum entries","number","history.clipboardCount","Old entries are removed when this limit is reached.",nil,5,100),
        })
        local list=self:GetClipboard(); local map={}; for i,v in ipairs(list) do map[i]=v end
        local id,entry=selected("clipboard",map)
        out[#out+1]=selector("clipboard","Entry",map,function(v,i) return i.." / "..v.source.." / "..v.text:sub(1,45):gsub("\n"," ") end)
        if entry then
            out[#out+1]=info(entry.source.." / "..tostring(entry.at),entry.text:sub(1,260))
            out[#out+1]=action("Open selectable text","Select and copy this stored entry.",function() CS:ShowForgeText("Copy Stack",entry.text,true) end)
            out[#out+1]=action("Reuse in input","Insert this entry into the active chat editbox for review.",function() CS:OpenInput(entry.text) end)
            out[#out+1]=action("Delete entry","Remove this entry from the collection.",function() table.remove(list,id); CS.forgeSelection.clipboard=nil; CS:RefreshControlCenter() end)
        end
        out[#out+1]=action("Capture pasted text","Paste text into a new Copy Stack entry.",function() CS:ShowForgeText("Capture text","",false,function(text) CS:AddClipboard(text,"Pasted text"); return true end) end)
        out[#out+1]=action("Clear Copy Stack","Remove captured text from the active session or saved stack.",function() for i=#list,1,-1 do table.remove(list,i) end; CS:RefreshControlCenter() end)
    elseif page == "header" then
        out[#out+1]=option("Header mode","select","frame.headerMode","Full, compact or hidden.",choices("full","compact","hidden"))
        out[#out+1]=option("Header rows","number","workspace.headerRows","Wrap built-in and custom actions into these rows.",nil,1,4)
        out[#out+1]=option("Show title","toggle","frame.showHeaderTitle","Display the ChatSmithing title when space permits.")
        out[#out+1]=option("Hide title near buttons","toggle","frame.autoHideHeaderTitle","Avoid collisions with header controls.")
        out[#out+1]=option("Minimum title width","number","frame.titleMinWidth","Optional manual width threshold; 0 uses collision detection only.",nil,0,1200)
        out[#out+1]=action("Add shortcut","Create a configurable header action.",function()
            local list=CS.forge.workspace.headerButtons; local id="forge"..tostring(GetTime()):gsub("%.","")..tostring(#list+1)
            list[#list+1]={id=id,label="Copy",action="copy",value="",width=48,shown=true}; CS.forgeSelection.header=id; CS:ApplyForgeSettings()
        end)
        local map={}; for _,c in ipairs(self.forge.workspace.headerButtons) do map[c.id]=c end
        for _,key in ipairs(self.headerButtonDefaults) do map[key]={id=key,label=self.headerButtonNames[key],builtin=true} end
        local id,cfg=selected("header",map)
        out[#out+1]=selector("header","Header control",map,function(c) return c.label end)
        if cfg then
            local dock={get=function() return CS:GetHeaderButtonDock(id) end,set=function(_,v) CS.frameDB.headerButtonDock=CS.frameDB.headerButtonDock or {}; CS.frameDB.headerButtonDock[id]=v end,label="Dock side",kind="select",desc="Place this control beside the settings button or on the right.",values=choices("left","right")}
            out[#out+1]=dock
            out[#out+1]=action("Move earlier","Move this control earlier in the header order.",function() CS:MoveHeaderButton(id,"left") end)
            out[#out+1]=action("Move later","Move this control later in the header order.",function() CS:MoveHeaderButton(id,"right") end)
            if not cfg.builtin then
                listFields(out,{
                    field("Label","text",cfg,"label","Short label shown on the button."),field("Visible","toggle",cfg,"shown","Show this shortcut."),field("Width","number",cfg,"width","Button width in pixels.",nil,22,140),
                    field("Action","select",cfg,"action","Command shortcuts prefill input for review; Blizzard handles protected commands.",choices("copy","clipboard","writing","pane","tablock","emote","command","settings","combatlog","combatview","cancelqueue","heldwhispers","blockedsenders","timedmessages","stoptimed","dnd","whisperguard","archive","nativechat","invitequeue")),
                    field("Emote or command","text",cfg,"value","Emote token (WAVE) or command text (/target Name)."),
                    action("Delete shortcut","Remove this custom action.",function() for i,c in ipairs(CS.forge.workspace.headerButtons) do if c.id==id then table.remove(CS.forge.workspace.headerButtons,i); break end end; CS:ApplyForgeSettings() end),
                })
            end
        end
        out[#out+1]=option("Settings glyph","select","appearance.settingsGlyph","Independent Settings artwork. The full visual picker is under Appearance > Utility icons.",self:GetSettingsGlyphChoices())
        out[#out+1]=option("Friends label","select","frame.friendButtonMode","Compact or descriptive online-friend count.",choices("shortcolon","friends"))
        out[#out+1]=option("Show friends","toggle","frame.showFriendButton","Open the Friends panel from chat.")
        out[#out+1]=action("Reset header order","Restore built-in control ordering and top docking.",function() CS.frameDB.headerButtonOrder=F.Copy(CS.headerButtonDefaults); CS.frameDB.headerButtonDock={}; CS:ResetHeaderControlDocks(); CS:ApplyForgeSettings() end)
    elseif page == "panels" then
        out[#out+1]=info("Artwork panels","Named background artwork with anchors, dimensions, color, texture path and layer. Imports contain declarative settings; panels never execute scripts.")
        out[#out+1]=form("New panel name","panelName","A descriptive name for the artwork.")
        out[#out+1]=action("Add panel","Create a background panel around the chat.",function() local id,err=CS:AddForgePanel(CS.forgeForm.panelName); CS.forgeSelection.panels=id; report(id,err) end)
        local map={}; for _,p in ipairs(self.forge.workspace.panels) do map[p.id]=p end
        local id,cfg=selected("panels",map); out[#out+1]=selector("panels","Panel",map,function(p) return p.name end)
        if cfg then
            listFields(out,{
                field("Name","text",cfg,"name","Name in this manager."),field("Visible","toggle",cfg,"shown","Show this artwork panel."),field("Anchor","select",cfg,"anchor","Attach to the screen, chat or settings frame.",choices("screen","chat","settings")),
                field("Width","number",cfg,"width","Panel width.",nil,16,2000),field("Height","number",cfg,"height","Panel height.",nil,16,1400),
                field("Horizontal offset","number",cfg,"x","Offset from the anchor's bottom-left corner.",nil,-2000,3000),field("Vertical offset","number",cfg,"y","Offset from the anchor's bottom-left corner.",nil,-2000,3000),
                field("Fill color","color",cfg,"color","Six hexadecimal digits."),field("Border color","color",cfg,"border","Six hexadecimal digits."),fractional(field("Opacity","number",cfg,"alpha","Panel transparency.",nil,0,1)),
                field("Texture path","text",cfg,"texture","Optional existing WoW texture path. Custom files must be installed before launching the game."),field("Layer","select",cfg,"strata","Background is recommended.",choices("BACKGROUND","LOW","MEDIUM","HIGH")),
                action("Delete panel","Remove this artwork panel.",function() for i,p in ipairs(CS.forge.workspace.panels) do if p.id==id then table.remove(CS.forge.workspace.panels,i); break end end; CS:ApplyForgeSettings() end),
            })
        end
    else return nil end
    return out
end

function CS:EditForgeMap(title, map)
    local lines={}; for _,key in ipairs(F.Keys(map)) do lines[#lines+1]=key.."="..tostring(map[key]) end
    self:ShowForgeText(title,table.concat(lines,"\n"),false,function(text)
        local parsed,count={},0
        for line in (text.."\n"):gmatch("([^\r\n]+)") do
            if F.Trim(line)~="" then
                local key,value=line:match("^%s*([^=]+)=(.*)$")
                if not key or F.Trim(key)=="" then return nil,"Use one key=value pair per line." end
                key=F.Lower(F.Trim(key)); if #key>80 or #value>1000 or key:find("|",1,true) then return nil,"Entry is too long or contains invalid markup." end
                parsed[key]=F.Trim(value); count=count+1; if count>500 then return nil,"Maximum 500 entries." end
            end
        end
        for k in pairs(map) do map[k]=nil end; for k,v in pairs(parsed) do map[k]=v end
        CS:ApplyForgeSettings(); return true
    end)
end

function CS:ForgePageRows(page)
    local managed = self:ForgeManagerRows(page); if managed then return managed end
    if page == "overview" then return {
        info("ChatSmithing (v"..self.version..")","Your chat workspace: message capture, configurable tabs, independent panes and reusable profiles. Use the search box to find settings across every category."),
        action("Configure tabs & routing","Give each tab its own width, name, colors and message selection.",function() CS:SetControlPage("tabs") end),
        action("Arrange chat panes","Create multiple views and choose splits or floating windows.",function() CS:SetControlPage("panes") end),
        action("Save a profile","Reuse settings with another character or share a data-only export.",function() CS:SetControlPage("profiles") end),
        action("Writing assistant","Inspect the current draft and choose spelling suggestions.",function() CS:ShowWritingAssistant() end),
        action("Copy active chat","Open selectable text and add it to Copy Stack.",function() CS:CopyForgeTab(CS.frameDB.activeTab) end),
        info("Native commands",(self.frameDB.nativeInputMode and "Current editbox: Blizzard. " or "Current editbox: ChatSmithing. ").."Use Blizzard input if you need /target, /focus or /assist: Blizzard keeps control of those commands while its editbox is displayed inside ChatSmithing. ChatSmithing input adds aliases, long-message splitting and sending transformations, but the client restricts protected commands from custom input. Inline spelling also works in Blizzard input: right-click a marked word for suggestions. Optional Blizzard draft correction and capitalization are under Input & channels > Blizzard input; Writing assistant must also be enabled. Those helpers edit only the unsent draft outside combat. The channel indicator is only visual when Blizzard owns the input."),
        action("Choose editbox mode","Open Input & channels and highlight the Blizzard input switch. Change input ownership outside combat.",function() CS:SetControlPage("input"); CS:HighlightConfigControl("input|frame.nativeInputMode") end),
    } end
    if page == "window" then return {
        heading("Geometry"),option("Lock movement","toggle","frame.locked","Lock moving and resizing; the optional top-edge reading exception can remain available."),
        option("Resize from top while locked","toggle","appearance.resizeTopWhileLocked","Off by default. Drag the top edge up to show more chat, or back down afterward, without unlocking. Only height changes; the bottom edge, width and position stay fixed."),option("Allow off-screen","toggle","frame.allowOffscreen","Allow the chat frame beyond screen edges."),
        fractional(option("Chat scale","number","appearance.scale","Scale the whole chat, controls, text and floating panes together. Width and height keep their layout sizes. Separate from settings-window scale.",nil,0.5,2)),
        option("Hidden-controls indicator","toggle","appearance.hiddenControlsIndicator","Off by default. A small + shows controls hidden by a small window or tab layout. Click it to use them."),
        option("Width","number","frame.width","Main window width.",nil,320,1600),option("Height","number","frame.height","Main window height.",nil,175,1200),
        option("Horizontal position","number","frame.x","Position from screen left.",nil,-1600,4000),option("Vertical position","number","frame.y","Position from screen bottom.",nil,-1200,3000),
        option("Resize edges & top strip","toggle","appearance.topResize","Grow the window from its top, left, right, bottom or corners."),option("Resize handle","select","frame.resizeHandleStyle","Bottom-corner resize handle.",choices("blizzard","corner","square","grip","minimal","hidden")),
        heading("Tabs & scroll rail"),option("Visible tab rows","number","frame.tabMaxRows","Rows wrap at this limit. More tabs remain accessible through the row selector.",nil,1,20),
        option("Minimum tab width","number","frame.tabMinWidth","Automatic-width minimum.",nil,30,250),option("Maximum tab width","number","frame.tabMaxWidth","Automatic-width maximum.",nil,40,500),
        option("Tab strip position","select","appearance.tabSide","Top, bottom or a vertical side strip.",choices("top","bottom","left","right")),
        option("Tab packing direction","select","appearance.tabGrowth","Pack horizontal rows downward, upward or from the right edge.",choices(pair("Downward rows","down"),pair("Upward rows","up"),pair("From right edge","left"))),
        option("Lock tab order","toggle","frame.tabDragLocked","Prevent drag reordering."),option("Hide tab strip","toggle","appearance.hideTabs","Use the manager and shortcuts to select tabs."),
        option("Show scroll rail","toggle","frame.showScrollRail","Scroll top/up/down/bottom and emote controls."),option("Rail side","select","appearance.railSide","Place scrolling controls on either side.",choices("left","right")),
        option("Emote rail controls","select","frame.emoteRailMode","Show both ChatSmithing and Blizzard menus, or the compact ChatSmithing entry.",choices("both","single")),option("Emote shortcuts first","toggle","frame.emoteShortcutsTop","Place Languages & shortcuts first in the menu navigation."),option("World click closes emotes","toggle","frame.emoteCloseOnWorldClick","Close the emote menu when clicking the world."),
        option("Wheel scroll lines","number","appearance.scrollLines","Lines moved by each wheel step. Shift jumps to top/bottom.",nil,1,10),
        action("Reset main geometry","Restore the standard main-window position and size.",function() CS:ResetWindow() end),
    } end
    if page == "input" then return {
        heading("Keyboard & native input"),option("Native Blizzard input","toggle","frame.nativeInputMode","Dock Blizzard's own editbox. Required for protected commands."),
        option("Keyboard priority","select","frame.inputPriority","Choose which chat owns Enter and slash shortcuts.",choices("cs","blizzard")),
        option("Capture Enter","toggle","frame.captureEnter","Open chat with Enter when ChatSmithing owns the keyboard."),option("Capture slash","toggle","frame.captureSlash","Open chat with slash when ChatSmithing owns the keyboard."),
        option("Show channel selector","toggle","frame.showChannelSelector","Choose a built-in or detected custom channel."),option("Channel tooltip","toggle","frame.channelTooltip","Explain the channel selector on hover."),
        option("Channel menu direction","select","frame.channelMenuDirection","Preferred menu direction; menus remain clamped.",choices("up","down")),option("Channel border color","toggle","frame.editBoxChannelBorder","Tint the editbox border by chat type."),
        option("Input height","number","appearance.inputHeight","Height of the docked input area.",nil,22,52),
        heading("Custom input enhancements"),info("Scope","These transformations apply to ChatSmithing's custom input. Native Blizzard and WIM retain their own handlers and command behavior."),
        option("Sticky chat mode","toggle","input.sticky","Keep the selected mode after sending."),action("Per-mode sticky settings","One chat type=true or chat type=false per line.",function() CS:ShowForgeText("Sticky modes", "SAY=true\nWHISPER=true\nEMOTE=false",false,function(text)
            local map={}; for line in text:gmatch("[^\r\n]+") do local k,v=line:match("^%s*([%w_]+)%s*=%s*(%a+)%s*$"); if not k or (v~="true" and v~="false") then return nil,"Use TYPE=true or TYPE=false." end; map[k:upper()]=v=="true" end
            CS.forge.input.stickyModes=map; return true
        end) end),
        option("Smart group /gr","toggle","input.smartGroup","Route /gr text to battleground, raid, party or say."),option("Tell target /tt","toggle","input.tellTarget","Send /tt text as a whisper to the selected player."),
        option("Enable aliases","toggle","input.aliasesEnabled","Expand your custom /command aliases."),action("Edit aliases","One alias=command per line. Use $1...$9 and $* for arguments. Protected commands still use native input.",function() CS:EditForgeMap("Command aliases",CS.forge.input.aliases) end),
        option("Token substitutions","toggle","input.substitutions","Expand $player, $target, $focus, $level, $zone, $subzone and personal tokens."),action("Edit substitution tokens","One token=replacement per line.",function() CS:EditForgeMap("Substitution tokens",CS.forge.input.replacements) end),
        option("Split long messages","toggle","input.split","Split custom-input messages at safe UTF-8/link boundaries and send through a bounded queue."),option("Bytes per part","number","input.splitBytes","The client limit is 255 bytes. Smaller parts leave room for other add-ons.",nil,80,255),
        fractional(option("Queue interval","number","input.queueInterval","Seconds between queued message parts.",nil,0.5,5)),action("Cancel queued messages","Discard queued parts that have not yet been sent.",function() CS:CancelSendQueue(); CS:ForgeStatus("Send queue cleared.",true) end),
        option("Keep custom-input draft","toggle","input.saveDraft","Keep your custom editbox draft between sessions."),
    } end
    if page == "writing" then return {
        option("Writing assistant","toggle","writing.enabled","Use ChatSmithing's own dictionary and suggestion tools."),
        option("Active language","select","writing.language","Language used for checking and correction. Dictionary status and test drafts are on Dictionaries.",function() return selectNames(CS.languages,function(d) return d.label end) end),
        option("Correction level","select","writing.correction","Off: manual suggestions only. Personal list: exact saved replacements. Accents only: personal replacements plus a unique accent-only dictionary match. Broader dictionary suggestions always require your choice.",choices(pair("Off","off"),pair("Personal list","personal"),pair("Accents only","suggest"))),
        option("Capitalize sentences","toggle","writing.capitalize","Uppercase sentence starts immediately while typing. Native input requires Correct Blizzard drafts while typing; protected commands and combat drafts are skipped. This never substitutes a different word."),
        option("Use Misspelled dictionary","toggle","writing.misspelled","If installed, query its dictionary as an additional source. Its hooks and files are retained."),
        action("Inspect current draft","Choose suggestions without sending the message.",function() CS:ShowWritingAssistant() end),
        action("Personal correction list","Edit typo=replacement entries.",function() CS:EditForgeMap("Personal corrections",CS.forge.writing.replacements) end),
        action("Manage dictionaries","Import or extend word lists.",function() CS:SetControlPage("dictionaries") end),
    } end
    if page == "formatting" then return {
        heading("Timestamps"),option("Timestamp mode","select","frame.timestampMode","Seconds, minutes or hidden.",choices("seconds","minutes","off")),
        option("Custom timestamp","toggle","formats.customTimestamp","Use the format and color below."),option("Time format","text","formats.timestamp","Examples: %H:%M:%S (24h) or %I:%M %p (12h)."),option("Timestamp color","color","formats.timestampColor","Independent from message colors."),
        option("Timestamp brackets","toggle","formats.timestampBrackets","Place square brackets around a custom timestamp."),option("Space after timestamp","toggle","formats.timestampSpace","Separate the time from message text."),
        heading("Channels & colors"),option("Color mode","select","frame.colorMode","Prat-like body colors, full colors or plain presentation.",choices("prat","full","plain")),option("Channel labels","toggle","frame.channelNameBrackets","Show channel labels in messages."),
        option("Channel name style","select","frame.channelNameMode","Full names, abbreviations such as LD, or number only, such as [3].",{{label="Full name",value="full"},{label="Abbreviated",value="short"},{label="Number only",value="number"}}),option("Label bracket style","select","frame.bracketStyle","Brackets for player and channel labels.",choices("square","angle","paren","curly","none")),
        option("Channel number","toggle","formats.showChannelNumber","Include the channel number alongside full or abbreviated names."),
        action("Channel-name overrides","One name=label per line, for example global=G.",function() CS:EditForgeMap("Channel labels",CS.frameDB.channelLabelOverrides) end),
        action("Per-channel colors","One lowercase channel=RRGGBB per line, for example global=aaaaff. An explicit override changes the displayed body while preserving hyperlink payloads. Original captured colors remain stored.",function() CS:EditForgeMap("Channel colors",CS.forge.formats.channelColors) end),
        action("Message-type colors","One type=RRGGBB per line, for example GUILD=40ff40. Keys are normalized automatically.",function() CS:EditForgeColorTypes() end),
        option("Prat whisper format","toggle","frame.whisperPratFormat","Use from/to whisper presentation."),option("Show message type labels","toggle","formats.showEventNames","Diagnostic labels such as <SAY>, <CHANNEL> or <WHISPER> before messages. These identify chat events, not calendar events."),
        option("Clickable URLs","toggle","frame.clickableURLs","Recognize web links independently of Prat. Clicking opens a selectable URL."),option("Link hover previews","toggle","frame.hyperlinkTooltip","Show item/spell/quest tooltip previews where the client supports them."),
    } end
    if page == "names" then return {
        option("Player name colors","select","frame.nameColorMode","Class colors when the client knows the class; unknown names stay white.",choices("class","white","random","custom")),option("Name brackets","toggle","frame.playerNameBrackets","Place brackets around player names."),
        option("Bracket colors","select","frame.playerBracketColor","Neutral brackets or the player's class color.",choices("neutral","class","custom")),option("Realm suffix","select","names.realm","Show, shorten or hide realm names in ChatSmithing-formatted player labels.",choices("show","short","hide")),
        option("Player bracket style","select","names.brackets","Use the shared channel style or an independent player style.",choices("inherit","square","angle","paren","curly","none","custom")),
        option("Custom left bracket","text","names.leftBracket","Used with custom player bracket style. Short text, no chat markup."),option("Custom right bracket","text","names.rightBracket","Used with custom player bracket style."),
        option("Custom name color","color","names.customColor","Used with custom player-name coloring."),option("Custom bracket color","color","names.bracketColor","Used with custom bracket coloring."),
        option("Common unknown-name color","toggle","names.unknownCommon","Use the color below when class data is unavailable. Off keeps the existing white fallback."),option("Unknown-name color","color","names.unknownColor","Fallback for unknown class names in class-color mode."),
        option("Color names in message text","toggle","names.colorInText","Color known player names inside plain message text. Off by default. Hyperlinks and texture payloads remain intact."),
        option("Color my name in text","toggle","names.selfInText","Highlight your own name in plain text, independently of other players. Off by default."),option("Bracket my name in text","toggle","names.bracketSelf","Add player brackets to your own name in plain message text. Off by default."),
        option("Level color","select","names.levelColor","Neutral or colored by level difference where the client knows the level.",choices("neutral","difficulty")),
        option("Raid target icon","toggle","names.raidIcons","Show known target markers beside player names. Off by default."),
        option("Tab-complete names","toggle","names.completion","Complete names from recent speakers, friends and known roster members in custom input. Shift+Tab cycles backward. Off by default; Blizzard input keeps its own completion."),
        option("Show main/alt names","toggle","names.showAlt","Display mapped main names beside alt names."),action("Edit main/alt mapping","One alt=main per line. Player hyperlinks still use the original name.",function() CS:EditForgeMap("Main and alt names",CS.forge.names.altNames) end),
        option("Show known level","toggle","names.showLevel","Use available guild, party, raid, target and focus information."),option("Show raid group","toggle","names.showGroup","Add subgroup numbers where the client knows them."),
        option("Click to invite modifier","select","names.inviteModifier","Hold this modifier while left-clicking a player name to invite.",choices("off","alt","control")),
        option("WIM whisper bridge","toggle","names.wim","Use WIM's own window APIs for typed and clicked whispers when installed."),
    } end
    if page == "notifications" then return {
        option("Hide tab exclamation marks","toggle","notifications.hideTabExclamation","Off by default: keep ! on notification tabs. Turning this on hides ! while retaining unread counts and tab colors."),
        option("Enable highlights","toggle","notifications.enabled","Mark matching messages and optionally alert you."),option("Match my name","toggle","notifications.ownName","Highlight your character name."),
        option("Phrases","text","notifications.words","Comma-separated words or phrases."),option("Highlight marker color","color","notifications.color","Color of the marker before a matching line."),option("Alert on whispers","toggle","notifications.whispers","Treat incoming whispers as a match."),
        option("Sound","toggle","notifications.sound","Play the selected watch-filter sound."),option("Popup","toggle","notifications.popup","Show a temporary popup. Click it to dismiss."),option("Flash taskbar","toggle","notifications.flash","Request a taskbar flash when the client supports it."),
        option("Alert cooldown","number","notifications.cooldown","Minimum seconds between alerts; matching lines still receive a marker.",nil,0,120),
        action("Preview popup","Display a sample notification.",function() CS:ShowForgeNotification("ChatSmithing notification preview","preview") end),
        option("Watch-filter sounds","toggle","frame.watchFiltersSound","Master switch for rule sounds."),option("Watch-filter marks","toggle","frame.watchFiltersMark","Master switch for rule line markers."),option("Watch-filter tab alerts","toggle","frame.watchFiltersTabAlert","Show rule activity on unread tabs."),
    } end
    if page == "journal" then
        local out={
            option("Enable chat archive","toggle","journal.enabled","Elephant-style, per-character logs across sessions. Off by default. Records independently of visible tabs; existing logs remain readable when off."),
            action("Open archive","Browse colored logs, select a channel/category, search and copy.",function() CS:ShowForgeJournal() end),
            option("Archive whispers","toggle","journal.includeWhispers","Include normal and Battle.net private chat. Off by default."),
            option("Start new logs enabled","toggle","journal.defaultLog","New category/channel logs begin recording; existing logs keep their own switch."),
            option("Session dividers","toggle","journal.sessions","Insert dated headers when recording starts or resumes."),
            option("Entries per log","number","journal.perLog","Oldest entries are pruned.",nil,50,5000),
            option("Total stored entries","number","journal.total","Shared cap across all logs for this character; a message in two logs counts twice.",nil,100,20000),
            option("Maximum logs","number","journal.maxLogs","Limit automatically discovered categories and channels.",nil,5,100),
            option("Excluded channels/categories","text","journal.exclude","Comma-separated name fragments to skip, for example trade,global,addons."),
            option("Archive blocked messages","toggle","journal.blocked","Include messages hidden by ChatSmithing filters. Off by default."),
            option("Archive rendered combat log","toggle","journal.combat","Off by default. Store lines rendered in Blizzard's combat frame, in a separate Combat archive."),
            option("Combat entries","number","journal.combatPerLog","Separate cap for rendered combat text.",nil,50,5000),
        }
        local journal=CS:GetForgeJournal(false); local logs=journal and journal.logs or {}
        local key,log=selected("journal",logs,"all")
        if log then
            out[#out+1]=heading("Selected log")
            out[#out+1]=selector("journal","Log",logs,function(v) return v.name.." ("..#v.entries..")" end)
            out[#out+1]=field("Record this log","toggle",log,"enabled","Pause/resume this category without affecting the others.")
            out[#out+1]=action("View selected log","Read this log in the archive window.",function() CS.forgeJournalKey=key; if CS.journalFrame then CS.journalFrame.cursor=nil; CS.journalFrame.sessionKey=""; CS.journalFrame.follow=true end; CS:ShowForgeJournal() end)
            out[#out+1]=action("Copy BBCode","Export selected log with line colors for forum posts.",function() CS:ShowForgeText("Archive BBCode",CS:ExportForgeJournal(key,"","bbcode"),true) end)
            out[#out+1]=action("Clear selected log","Remove stored entries in this log.",function() CS:ClearForgeJournal(key); report(true) end)
            out[#out+1]=action("Delete selected log","Delete this log. Future matching traffic may recreate it; exclude or pause it to keep it stopped.",function() CS:ClearForgeJournal(key,true); report(true) end)
        end
        out[#out+1]=action("Clear this character's archive","Empty all logs for this character.",function() CS:ClearForgeJournal(); report(true) end)
        out[#out+1]=heading("Additional catchers")
        out[#out+1]=info("Route copies to named logs","Catchers can collect specific event types, channels and text in another log. Blank conditions accept everything; comma-separated alternatives match as plain text.")
        local catches=CS.forge.journal.catchers
        out[#out+1]=action("New catcher","Create a disabled catcher, then choose its conditions.",function()
            if #catches>=30 then report(nil,"Maximum 30 catchers"); return end
            local id="catch"..tostring(GetTime()):gsub("%.","")..tostring(#catches+1)
            catches[#catches+1]={id=id,name="Catcher "..#catches+1,enabled=false,events="",channels="",text=""}; CS.forgeSelection.catcher=#catches; report(true)
        end)
        local index,catch=selected("catcher",catches)
        if catch then
            out[#out+1]=selector("catcher","Catcher",catches,function(v) return v.name end)
            listFields(out,{field("Name","text",catch,"name","Destination log name."),field("Enabled","toggle",catch,"enabled","Start collecting matching events."),
                field("Events","text",catch,"events","Event fragments, for example MONSTER,LOOT."),field("Channels","text",catch,"channels","Channel name fragments."),field("Contains text","text",catch,"text","Plain text alternatives.")})
            out[#out+1]=action("Delete catcher","Remove this routing rule; its stored log is retained.",function() table.remove(catches,index); CS.forgeSelection.catcher=nil; report(true) end)
        end
        return out
    end
    if page == "history" then return {
        option("Chat scrollback","number","frame.maxLines","Maximum retained lines in each tab.",nil,50,5000),option("Save chat between sessions","toggle","history.persist","Store a bounded, per-character history on logout. Off by default."),
        option("Saved chat limit","number","history.count","Maximum distinct saved records per character.",nil,50,2000),option("Save whispers","toggle","history.includeWhispers","Include whispers in persisted history. Off by default."),
        option("Chat log file","toggle","history.logChat","Enable the client's WoWChatLog.txt logging. ChatSmithing restores the previous state when disabled."),option("Combat log file","toggle","history.logCombat","Enable the client's WoWCombatLog.txt logging."),
        option("Sent-message history","toggle","frame.sentHistoryEnabled","Keep recently sent input for reuse."),option("Sent-history limit","number","frame.sentHistoryCount","Number of sent entries.",nil,1,30),option("Show history button","toggle","frame.showSentHistoryButton","Show sent history in the header."),
        option("Transcript viewer","toggle","frame.transcriptEnabled","Copy retained chat one tab at a time, or explicitly choose All tabs."),option("Transcript colors","toggle","frame.transcriptColors","Match chat colors in the preview. Click the text or Select All for clean copying; colors return when focus leaves."),option("Transcript limit","number","frame.transcriptCount","Latest visible messages per tab. The viewer uses retained chat; live messages are never cleared by Clear view.",nil,1,5000),option("Show transcript button","toggle","frame.showTranscriptButton","Open the transcript from the header."),
        action("Open transcript","View and select recent chat.",function() CS:ShowTranscriptViewer() end),action("Copy active tab","Capture the tab's retained history in Copy Stack.",function() CS:CopyForgeTab(CS.frameDB.activeTab) end),
        action("Clear saved chat","Remove this character's saved transcript. Live messages remain visible.",function() if ChatSmithingDB.savedChat then ChatSmithingDB.savedChat[CS:GetCharacterKey()]=nil end; CS:ForgeStatus("Saved chat removed. Disable persistence to keep it cleared after logout.",true) end),
    } end
    if page == "appearance" then return {
        heading("Chat theme"),option("Theme preset","select","frame.theme","Settings have a separate theme under Settings interface.",choices("blizzard","darkglass","darkwhite","hightech","amber")),
        option("Custom palette","toggle","appearance.customPalette","Override the preset's background, border and accent."),option("Background","color","appearance.background","Chat background color."),option("Border","color","appearance.border","Chat border color."),option("Accent","color","appearance.accent","Selected-tab and unread accent."),fractional(option("Opacity","number","appearance.opacity","Chat background opacity when using a custom palette.",nil,0,1)),
        heading("Typography"),option("Font path","text","appearance.font","A client font path, such as Fonts\\FRIZQT__.TTF, Fonts\\ARIALN.TTF or Fonts\\MORPHEUS.TTF."),option("Font size","number","appearance.size","Shared chat font size; panes can override it.",nil,4,100),
        option("Outline","select","appearance.outline","Text outline.",choices(pair("None",""),"OUTLINE","THICKOUTLINE")),option("Line spacing","number","appearance.spacing","Additional pixels between lines.",nil,0,12),option("Message alignment","select","frame.messageAlign","Left, center or right alignment.",choices("LEFT","CENTER","RIGHT")),
        option("Paragraph spacing","toggle","appearance.paragraph","Add a blank line after each displayed message."),option("Fade messages","toggle","appearance.fading","Fade old messages in chat frames."),option("Time visible","number","appearance.timeVisible","Seconds before fading starts.",nil,5,600),fractional(option("Fade duration","number","appearance.fadeDuration","Seconds to fade.",nil,0.2,10)),
        fractional(option("Selected-tab opacity","number","frame.tabActiveAlpha","Opacity of selected tabs.",nil,0.1,1)),fractional(option("Other-tab opacity","number","frame.tabInactiveAlpha","Opacity of inactive tabs.",nil,0.1,1)),
        action("Preview formatting","Show a sample of the current chat style.",function() CS:ShowForgeText("Formatting preview",CS:ForgeTimestamp() or date("%H:%M:%S").." [Guild] [Player]: Example chat line",true) end),
        heading("Link details & chat bubbles"),option("Item link icons","toggle","compat.itemIcons","Show cached item textures beside links."),option("Spell link icons","toggle","compat.spellIcons","Show spell textures beside links."),option("Achievement link icons","toggle","compat.achievementIcons","Show achievement textures beside links."),option("Item details","toggle","compat.itemDetails","Show cached item level/type outside the link; payloads remain unchanged."),
        option("Style native chat bubbles","toggle","compat.bubbles","Style Blizzard chat bubbles. CS yields while Prat Bubbles is active; disable that Prat module to use CS. Turning this off restores only values CS still owns."),option("Use chat font in bubbles","toggle","compat.bubbleFont","Apply the chat font path to recognized native bubbles."),option("Bubble font size","number","compat.bubbleSize","Font size for styled bubbles.",nil,4,100),option("Bubble border follows text","toggle","compat.bubbleBorder","Tint recognized native bubble textures by chat text color."),fractional(option("Bubble opacity","number","compat.bubbleAlpha","Opacity multiplier for bubble fill, border and tail. 1 preserves their original alpha; text stays visible.",nil,0,1)),option("Short bubbles","toggle","compat.bubbleShort","Keep bubbles to one line; mouse-over expands them where supported."),option("Raid icons in bubbles","toggle","compat.bubbleIcons","Render {skull}, {star} and other raid-icon tags in recognized bubbles."),
    } end
    if page == "blizzard" then return {
        info("Capture & compatibility","Regular native chat windows are observed so add-ons that print their own messages remain visible. Their original color segments and hyperlinks are preserved. Native input keeps its original send and Enter handlers."),
        {label="Hide Blizzard chat",desc="Hide native chat visuals after capture is ready. Restore keeps the original window collection.",kind="toggle",get=function() return CS.frameDB.hideBlizzard end,set=function(_,v) if v then CS:HideBlizzardChat() else CS:RestoreBlizzardChat() end end},
        option("Mirror native messages","toggle","frame.mirrorBlizzard","Capture direct AddMessage output from regular native chat windows."),option("Mirror all event categories","toggle","frame.mirrorAllChatFrames","Include event types normally routed through ChatSmithing's event path; duplicate guards still apply."),option("Duplicate protection","toggle","frame.mirrorDedupe","Suppress copies of the same occurrence across native windows."),fractional(option("Duplicate window","number","frame.mirrorDedupeWindow","Seconds used to match native/event copies.",nil,0.1,2)),
        option("Rendered-color fallback","toggle","frame.renderedColorProbe","Use conservative FontString sampling only when reliable per-message colors are absent."),option("Color diagnostics","toggle","frame.colorDebug","Keep bounded source/color diagnostic records."),
        action("Restore native chat","Restore original native window visibility and layout state.",function() CS:RestoreBlizzardChat() end),action("Panic restore","Restore native chat and input as a recovery action.",function() CS:PanicRestore() end),
        action("Open native combat log","Restore native chat and select Blizzard's specialist combat viewer.",function() CS:OpenForgeCombatLog() end),
        option("Apply sticky modes to native chat","toggle","compat.nativeSticky","Optional shared-client setting. Previous ChatTypeInfo values are restored when disabled."),
        option("Titan / LDB launcher","toggle","compat.broker","Register a launcher when LibDataBroker is available. Right-click opens settings; left-click toggles chat. Disable makes it inactive; reload removes its registration."),
        option("Invite keyword links","toggle","compat.inviteLinks","Make invite keywords clickable for group invitations."),option("Invite words","text","compat.inviteWords","Comma-separated words that become invite links on messages with an author."),
        option("Guild notice after login","number","compat.motdDelay","0 disables the reminder. Otherwise repeat the guild MOTD after this many seconds; original native messages remain captured.",nil,0,30),
        option("Keep sent history between sessions","toggle","compat.saveSent","Optional per-character storage of personally sent input, including commands. Off by default."),
        option("Remember native channel colors","toggle","compat.rememberChannels","Remember native color changes by channel name, so ChatSmithing overrides follow the channel when its number changes."),
        option("Show hidden add-on traffic","toggle","compat.addonTraffic","Diagnostic view of CHAT_MSG_ADDON packets, limited to 20 per second. Ordinary add-on chat prints are captured without this option. Off by default."),
        info("Other add-ons","WIM is a coexistence integration. Prat/Chatter/BasicChatMods can also alter native chat; avoid configuring both to compete for the same native editbox. WeakAuras, ElvUI, Skinner and kgPanels informed this interface; their unrelated systems are not bundled."),
    } end
    if page == "interface" then return {
        option("Settings theme","select","ui.theme","Independent of the chat window's theme.",choices("blizzard","darkglass","darkwhite","hightech","amber")),option("Settings accent","color","ui.accent","Accent for navigation, controls and scrollbars."),fractional(option("Settings scale","number","ui.scale","Scale this settings window.",nil,0.7,1.3)),
        info("Resize & drawer","Drag the lower-right corner to resize both dimensions. The bottom drawer changes height while holding the top edge fixed. All categories and inspectors scroll within their viewport."),
        action("Reset settings geometry","Restore the settings window's standard size and position.",function() local f=CS.controlFrame; f:ClearAllPoints(); f:SetPoint("CENTER",UIParent,"CENTER",0,0); f:SetWidth(980); f:SetHeight(640); CS:SaveControlGeometry(); CS:RefreshControlCenter() end),
    } end
    return {
        info("ChatSmithing (v"..self.version..")","Target: World of Warcraft 3.3.5a, Interface 30300. Settings apply immediately. Escape closes settings and menus; text fields release focus first."),
        info("Mouse & commands","Drag tabs to reorder. Right-click a tab for options. Shift-scroll jumps to top/bottom. /cs config opens settings; /cs status reports the build; /cs restoreblizz restores native chat. /cs forge help lists additional tools."),
        info("Game acceptance tests","Reload; compare system/add-on colors with native chat; test URL/item/player links and WIM; use /target through native input; switch profiles; route messages to three panes; scroll older chat during new traffic; resize every inspector and reopen after reload."),
        info("Client limits","Protected commands retain native ownership. Copy Stack cannot inspect the system clipboard. Starter vocabularies need expansion for full language coverage. Retail-only account/community/newcomer APIs are unavailable. Panels and profiles import data, not scripts."),
        action("Export current settings","Open a profile export without captured chat, clipboard, stash or drafts.",function() local text,err=CS:ExportProfile(); if text then CS:ShowForgeText("Current profile",text,true) else report(nil,err) end end),
    }
end

function CS:EditForgeColorTypes()
    local map={}; for k,v in pairs(self.forge.formats.messageColors) do map[k:lower()]=v end
    self:EditForgeMap("Message colors",map)
    local old=self.forgeText.apply:GetScript("OnClick")
    self.forgeText.apply:SetScript("OnClick",function(...)
        old(...); if not CS.forgeText:IsShown() then
            local result={}; for k,v in pairs(map) do result[k:upper()]=F.Hex(v) end
            CS.forge.formats.messageColors=result; CS:ApplyForgeSettings()
        end
    end)
end

function CS:BuildForgePage()
    local f=self.controlFrame; if not f or self._forgeUIRefresh then return end
    for _,row in ipairs(f.rows) do
        if row.edit and row.edit.HasFocus and row.edit:HasFocus() then self.forgeUIRefreshPending=true; return end
    end
    self._forgeUIRefresh=true
    local page=self.forge.ui.page or "overview"; local query=F.Lower(F.Trim(f.search:GetText()))
    local rows={}
    if query ~= "" then
        for _,p in ipairs(pages) do
            -- Search ordinary options and the current selected inspector entries.
            local group=self:ForgePageRows(p[1]); local found=false
            for _,d in ipairs(group) do
                if F.Lower((d.label or "").." "..(d.desc or "").." "..p[2]):find(query,1,true) then
                    if not found then rows[#rows+1]=heading(p[2]); found=true end; rows[#rows+1]=d
                end
            end
        end
    else rows=self:ForgePageRows(page) end
    f.pageTitle:SetText(query ~= "" and ("Search: "..query) or titleByPage[page] or page)
    local y=0; local width=math.max(390,f.content.child:GetWidth()-4)
    for i,d in ipairs(rows) do
        local row=f.rows[i]; if not row then row=self:CreateForgeOptionRow(f.content.child); f.rows[i]=row end
        row:ClearAllPoints(); y=y+self:RenderForgeRow(row,d,y,width)
    end
    for i=#rows+1,#f.rows do f.rows[i]:Hide() end
    f.content.child:SetHeight(math.max(1,y)); f.content:UpdateRange()
    for key,b in pairs(f.navButtons) do
        self:ForgeStyleButton(b)
        if key==page then self:ApplyBackdrop(b,self:GetForgeUITheme().active,self:GetForgeUITheme().activeBorder) end
    end
    self._forgeUIRefresh=nil
end

function CS:CreateControlCenter()
    if self.controlFrame then return end
    local f=CreateFrame("Frame","ChatSmithing_ControlCenter",UIParent); self.controlFrame=f; self.controlUI={}; f.rows={}
    local cfg=self.db.control
    f:SetWidth(F.Clamp(cfg.width or 980,780,1600)); f:SetHeight(F.Clamp(cfg.height or 640,460,1100)); f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",cfg.x or 150,cfg.y or 140)
    f:SetMovable(true); f:SetResizable(true); f:SetMinResize(780,460); f:SetMaxResize(1600,1100); f:SetClampedToScreen(true); f:SetFrameStrata("DIALOG"); f:EnableMouse(true)
    f.title=self:CreateText(f,"ChatSmithing  /  Control Center (v"..self.version..")","LEFT"); f.title:SetPoint("TOPLEFT",f,"TOPLEFT",18,-16); f.title:SetHeight(22)
    f.header=CreateFrame("Frame",nil,f); f.header:SetPoint("TOPLEFT",f,"TOPLEFT",8,-4); f.header:SetPoint("TOPRIGHT",f,"TOPRIGHT",-48,-4); f.header:SetHeight(38); f.header:EnableMouse(true)
    f.header:SetScript("OnMouseDown",function() f:StartMoving() end); f.header:SetScript("OnMouseUp",function() f:StopMovingOrSizing(); CS:SaveControlGeometry() end)
    local close=self:CreateButton(f,"X",28,26); close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-12,-10); close:SetScript("OnClick",function() f:Hide() end)
    f.search=self:CreateEditBox(f,280,28); f.search:SetPoint("TOPLEFT",f,"TOPLEFT",18,-48); f.search:SetPoint("RIGHT",f,"RIGHT",-18,0)
    self:SetSimpleTooltip(f.search,"Search settings","Search option names, descriptions and categories. Clear the text to return to the selected category.")
    f.search:SetScript("OnTextChanged",function(edit) if not edit._forgeReset then CS:BuildForgePage(); f.content.bar:SetValue(0) end end)
    f.search:SetScript("OnEscapePressed",function(edit) edit:SetText(""); edit:ClearFocus() end)
    f.nav=self:ForgeScroll(f,188,400); f.nav:SetPoint("TOPLEFT",f,"TOPLEFT",14,-92); f.nav:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",14,50)
    f.navButtons={}
    for i,p in ipairs(pages) do
        local b=self:CreateButton(f.nav.child,p[2],164,28); b:SetPoint("TOPLEFT",f.nav.child,"TOPLEFT",2,-(i-1)*32); f.navButtons[p[1]]=b
        local key=p[1]; b:SetScript("OnClick",function() CS:SetControlPage(key) end)
    end
    f.nav.child:SetHeight(#pages*32)
    f.pageTitle=self:CreateText(f,"Overview","LEFT"); f.pageTitle:SetPoint("TOPLEFT",f,"TOPLEFT",216,-94); f.pageTitle:SetHeight(24)
    f.content=self:ForgeScroll(f,730,440); f.content:SetPoint("TOPLEFT",f,"TOPLEFT",210,-126); f.content:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-14,50)
    f.status=self:CreateText(f,"Changes apply immediately","LEFT"); f.status:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",18,24); f.status:SetPoint("RIGHT",f,"RIGHT",-32,0); f.status:SetHeight(20)
    f.resize=CreateFrame("Frame",nil,f); f.resize:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-5,5); f.resize:SetWidth(20); f.resize:SetHeight(20); f.resize:EnableMouse(true)
    local texture=f.resize:CreateTexture(nil,"ARTWORK"); texture:SetAllPoints(f.resize); texture:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    f.resize:SetScript("OnMouseDown",function() f:StartSizing("BOTTOMRIGHT") end); f.resize:SetScript("OnMouseUp",function() f:StopMovingOrSizing(); CS:SaveControlGeometry(); CS:RefreshControlCenter() end)
    f.drawer=CreateFrame("Frame",nil,f); f.drawer:SetPoint("BOTTOM",f,"BOTTOM",0,3); f.drawer:SetWidth(90); f.drawer:SetHeight(12); f.drawer:EnableMouse(true)
    local line=f.drawer:CreateTexture(nil,"ARTWORK"); f.drawer.line=line; line:SetTexture("Interface\\Buttons\\WHITE8X8"); line:SetPoint("CENTER",f.drawer,"CENTER",0,0); line:SetWidth(64); line:SetHeight(3)
    f.drawer:SetScript("OnMouseDown",function()
        if not GetCursorPosition then return end
        local x,y=GetCursorPosition(); f.drawer.startY=y; f.drawer.startH=f:GetHeight(); f.drawer.top=f:GetTop(); f.drawer.left=f:GetLeft()
        f.drawer:SetScript("OnUpdate",function()
            local cx,cy=GetCursorPosition(); local scale=f:GetEffectiveScale()
            local height=F.Clamp(f.drawer.startH+(f.drawer.startY-cy)/scale,460,1100)
            f:ClearAllPoints(); f:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",f.drawer.left,f.drawer.top); f:SetHeight(height)
        end)
    end)
    f.drawer:SetScript("OnMouseUp",function() f.drawer:SetScript("OnUpdate",nil); CS:SaveControlGeometry(); CS:RefreshControlCenter() end)
    f:SetScript("OnSizeChanged",function() if f.content then f.content:UpdateRange(); f.nav:UpdateRange(); CS:BuildForgePage() end end)
    f:SetScript("OnHide",function() CS:SaveControlGeometry(); if CS.forgeDropdown then CS.forgeDropdown:Hide() end end)
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]="ChatSmithing_ControlCenter" end
    self:ApplyControlTheme(); f:Hide()
end

function CS:ApplyControlTheme()
    if not self.controlFrame or not self.forge then return end
    local f=self.controlFrame; self:ApplyBackdrop(f,self:GetForgeUITheme().bg,self:GetForgeUITheme().border)
    if f.search then self:ApplyBackdrop(f.search,self:GetForgeUITheme().input,self:GetForgeUITheme().border) end
    f:SetScale(F.Clamp(self.forge.ui.scale,0.7,1.3))
end
function CS:SetControlPage(page)
    if not self.controlFrame then self:CreateControlCenter() end
    for _,row in ipairs(self.controlFrame.rows) do if row.edit and row.edit.HasFocus and row.edit:HasFocus() then row.edit:ClearFocus() end end
    if not titleByPage[page] then page="overview" end
    self.forge.ui.page=page; self.db.control.activePage=page
    self.controlFrame.search._forgeReset=true; self.controlFrame.search:SetText(""); self.controlFrame.search._forgeReset=nil
    self:BuildForgePage(); self.controlFrame.content.bar:SetValue(0)
end
function CS:RefreshControlCenter()
    if not self.controlFrame or not self.controlFrame:IsShown() or not self.forge then return end
    self:ApplyControlTheme(); self:BuildForgePage()
end
function CS:RefreshFilterManagerUI()
    if self.controlFrame and self.controlFrame:IsShown() and self.forge and self.forge.ui.page=="filters" then
        local rule=self.db.filters[self.forgeSelection.filters or 1]
        if rule then
            for _,row in ipairs(self.controlFrame.rows) do
                if row:IsShown() and row.descriptor and row.descriptor.label=="Statistics" then row.desc:SetText(tostring(rule.hits or 0).." hits / Last: "..tostring(rule.lastMatchedText or "none")) end
            end
        end
    end
end
function CS:ShowForgeManager(kind,id)
    if id then self.forgeSelection[kind]=id end
    self:ShowControlCenter(); self:SetControlPage(kind)
end

function CS:ShowForgeWriting(words,text)
    local lines={"Draft: "..text,""}
    if #words==0 then lines[#lines+1]="No unknown words were found. Check dictionary readiness in Dictionaries."
    else for _,word in ipairs(words) do lines[#lines+1]=word.." -> "..table.concat(self:GetWordSuggestions(word,4),", ") end end
    lines[#lines+1]=""; lines[#lines+1]="Edit the draft above, keeping only the message you want to use. Apply returns it to input without sending."
    self:ShowForgeText("Writing assistant",text,false,function(updated)
        local edit=CS.writingEdit
        if not edit or edit:GetText()~=text then return nil,"The draft changed; reopen the assistant before applying." end
        if InCombatLockdown and InCombatLockdown() and edit~=CS.mainWindow.input then return nil,"Apply changes to native input after combat." end
        edit:SetText(updated); return true
    end)
    self.forgeText.note:SetText(#words==0 and "No unknown words. Edit the draft and Apply to return it to input." or table.concat(lines,"\n"):sub(#text+10,1200))
    -- Suggestions are displayed in a separate scrollable data view to keep the draft editable.
    if #words>0 then
        local preview={}; for i=1,math.min(3,#words) do preview[#preview+1]=words[i] end
        self.forgeText.note:SetText("Unknown: "..table.concat(preview,", ")..(#words>3 and "..." or "")..". Choose Suggestions to correct or learn words.")
        if not self.forgeText.suggestions then
            local b=self:CreateButton(self.forgeText,"Suggestions",100,26); b:SetPoint("BOTTOMRIGHT",self.forgeText.apply,"BOTTOMLEFT",-8,0); self.forgeText.suggestions=b
        end
        self.forgeText.suggestions:Show(); self.forgeText.suggestions:SetScript("OnClick",function(button)
            local current=CS.forgeText.edit:GetText(); local unknown=CS:CheckWritingText(current); local choices={}
            for _,word in ipairs(unknown) do choices[#choices+1]={label=word,value=word} end
            CS:ForgeDropdown(button,choices,nil,function(word)
                local suggestions={}
                for _,candidate in ipairs(CS:GetWordSuggestions(word,6)) do suggestions[#suggestions+1]={label=candidate,value=candidate} end
                suggestions[#suggestions+1]={label="Learn: "..word,value=false}
                CS:ForgeDropdown(button,suggestions,nil,function(replacement)
                    if replacement==false then CS:AddDictionaryWord(word); CS.forgeText.note:SetText("Learned: "..word); return end
                    local done=false
                    local updated=F.MapPlain(CS.forgeText.edit:GetText(),function(run)
                        if done then return run end
                        local pos=1
                        while true do
                            local a,b=run:find(word,pos,true); if not a then return run end
                            if (a==1 or not run:sub(a-1,a-1):match("[%a\128-\255']")) and (b==#run or not run:sub(b+1,b+1):match("[%a\128-\255']")) then
                                done=true; return run:sub(1,a-1)..replacement..run:sub(b+1)
                            end
                            pos=b+1
                        end
                    end)
                    CS.forgeText.edit:SetText(updated); CS.forgeText.note:SetText("Suggestion applied to this draft. Apply returns it to input without sending.")
                end)
            end)
        end)
    end
end

local slash=CS.HandleSlash
function CS:HandleSlash(msg)
    local rest=tostring(msg or ""):match("^[Ff][Oo][Rr][Gg][Ee]%s*(.*)$")
    if rest then
        local command,args=rest:match("^(%S*)%s*(.*)$"); command=command:lower()
        if command=="copy" then self:CopyForgeTab(self.frameDB.activeTab)
        elseif command=="pane" then self:CreateForgePane()
        elseif command=="cancel" then self:CancelSendQueue()
        elseif command=="writing" then self:ShowWritingAssistant()
        elseif command=="profile" and args~="" then local ok,err=self:ApplyProfile(args); if not ok then self:Print(err) end
        else self:ShowControlCenter(); self:SetControlPage(titleByPage[command] and command or "help") end
        return
    end
    return slash(self,msg)
end
