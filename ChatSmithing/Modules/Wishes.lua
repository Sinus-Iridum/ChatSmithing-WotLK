-- Remaining requested presentation controls. Original implementation / Lua 5.1.
local CS,F=ChatSmithing,ChatSmithing.Forge
local function row(label,kind,path,desc,values)
    return {label=label,kind=kind,path=path,desc=desc or "",values=values}
end
local function action(label,desc,fn) local d=row(label,"action",nil,desc); d.run=fn; return d end
local function field(label,kind,object,key,desc,values)
    local d=row(label,kind,nil,desc,values); d.target,d.key=object,key; d.get=function() return object[key] end; d.set=function(_,v) object[key]=v end; return d
end
local function values(...) local t={}; for _,v in ipairs({...}) do t[#t+1]={label=v,value=v} end; return t end
local colorRoles={
    {"text","Text"},{"muted","Descriptions"},{"title","Titles"},{"buttonText","Button text"},
    {"buttonBorder","Button borders"},{"buttonFill","Button fill"},{"icon","Icons"},{"hover","Hovered borders"},
    {"tabText","Inactive tab text"},{"tabActive","Selected tab text"},{"notice","Notification marks"},{"search","Search marks"},
}
function CS:ForgePaletteRows(out,scope)
    local prefix=scope=="settings" and "ui.chrome." or "appearance.chrome."
    out[#out+1]=row("Individual colors","heading")
    out[#out+1]=row("Use individual colors","toggle",prefix.."custom","Override this interface's preset with the colors below. Chat message and player colors keep their own settings.")
    for _,spec in ipairs(colorRoles) do out[#out+1]=row(spec[2],"color",prefix..spec[1],"Choose with the color picker or enter six hexadecimal digits.") end
    out[#out+1]=action("Use preset colors","Return these controls to the selected theme.",function()
        local cfg=scope=="settings" and CS.forge.ui.chrome or CS.forge.appearance.chrome
        cfg.custom=false; CS:ApplyForgeSettings()
    end)
end

function CS:MoveControlWithinDock(id,delta)
    local map,list=self:ControlRegistry(true); local side=self:GetControlDock(id); local entries=self:GetControlOrder(side,map,list)
    local ids={}; local at
    for i,e in ipairs(entries) do ids[i]=e.id; if e.id==id then at=i end end
    if not at then return end
    local to=math.max(1,math.min(#ids,at+delta)); table.remove(ids,at); table.insert(ids,to,id)
    self.forge.workspace.controls.order[side]=ids; self:LayoutMainWindow(); self:RefreshControlCenter()
end

local function noticeCandidate(record)
    if type(record)~="table" then return false end
    return record.event=="CHAT_MSG_SYSTEM" or record.event=="CS_MIRROR" or record.event=="UI_INFO_MESSAGE"
end
local function phraseMatch(text,list)
    text=F.Lower(text)
    for phrase in tostring(list or ""):gmatch("[^\r\n]+") do
        phrase=F.Lower(F.Trim(phrase)); if phrase~="" and text:find(phrase,1,true) then return true end
    end
    return false
end
function CS:IsForgeServerNotice(record)
    local cfg=self.forge and self.forge.serverNotices
    if not cfg or not cfg.enabled or not noticeCandidate(record) then return false end
    local text=F.Plain(record.rawText or record.text)
    if phraseMatch(text,cfg.exclude) then return false end
    if phraseMatch(text,cfg.phrases) or (cfg.system and record.event=="CHAT_MSG_SYSTEM") then return true end
    if cfg.green then
        local hex=record.addMessageHex or record.renderHex or (record.nativeBodyMarkup and self:GetCapturedBodyMarkupHex(record.text))
        local r,g,b
        if hex then r,g,b=F.RGB(hex:gsub("^|c%x%x",""))
        elseif record.rgb then r,g,b=record.rgb.r,record.rgb.g,record.rgb.b end
        if r and g and b and g>.45 and g>r*1.25 and g>b*1.1 then return true end
    end
    return false
end
function CS:IsForgeRecordVisible(tabId,record)
    if self.IsChatRecordAfterClear and not self:IsChatRecordAfterClear(tabId,record) then return false end
    local cfg=self.db and self.db.tabs[tabId or "general"]
    return not (cfg and cfg.routing and cfg.routing.hideNotices and self:IsForgeServerNotice(record))
end
function CS:ObserveForgeNotice(record)
    if not noticeCandidate(record) then return end
    self.forgeSeenNotices=self.forgeSeenNotices or {}
    local text=F.Trim(F.Plain(record.rawText or record.text)):gsub("[\r\n]+"," "):sub(1,500)
    if text=="" then return end
    local list=self.forgeSeenNotices
    for _,entry in ipairs(list) do if entry.text==text then entry.record=record; return end end
    list[#list+1]={text=text,record=record}; while #list>50 do table.remove(list,1) end
end
local createRecord=CS.CreateMessageRecord
function CS:CreateMessageRecord(...)
    local record=createRecord(self,...); self:ObserveForgeNotice(record); return record
end
local sourceColor=CS.ApplySourceColorToRecord
function CS:ApplySourceColorToRecord(record,...)
    local changed=sourceColor(self,record,...)
    if changed then self:ObserveForgeNotice(record) end
    return changed
end
local capture=CS.CaptureBlizzardLine
function CS:CaptureBlizzardLine(...)
    local record=capture(self,...); if record then self:ObserveForgeNotice(record) end; return record
end

local pageRows=CS.ForgePageRows
function CS:ForgePageRows(page)
    local out=pageRows(self,page)
    if page=="window" then
        out[#out+1]=row("Resize adaptation","select","appearance.resizeUpdate","Live is the default: text and controls follow the drag. On release keeps text fixed inside a clipped viewport until you release; the window and controls still adapt.",{{label="Live (default)",value="live"},{label="On release",value="release"}})
    elseif page=="appearance" then
        out[#out+1]=row("Emote menu layout","select","appearance.emoteLayout","Everything together is the default. Pages keeps categories and page navigation as an optional compact layout.",{{label="Everything together (default)",value="all"},{label="Pages and categories",value="pages"}})
        out[#out+1]=row("Emote order","select","appearance.emoteOrder","Alphabetical is the default. Common uses an estimated preset, not measured population statistics. Personal records this character's emote uses while selected, including native slash commands, macros and menus, and sorts by count when the menu opens.",{{label="Alphabetical (default)",value="alphabetical"},{label="Commonly used (estimated)",value="common"},{label="My usage",value="personal"}})
        out[#out+1]=action("Reset my emote usage","Clear only this character's emote counts. No messages or other settings are removed.",function() CS:ConfirmConfigAction("Reset my emote usage","Clear this character's learned emote ordering?",function() CS:ResetEmoteUsage(); CS:RefreshControlCenter() end) end)
        out[#out+1]=row("Show emote close button","toggle","appearance.emoteCloseButton","Off by default. Escape, reclicking the emote control and optional world-click closing remain available.")
        self:ForgePaletteRows(out,"chat")
    elseif page=="interface" then self:ForgePaletteRows(out,"settings")
    elseif page=="header" then
        for i=#out,1,-1 do if out[i].label=="Dock side" or out[i].label=="Move earlier" or out[i].label=="Move later" then table.remove(out,i) end end
        out[#out+1]=row("All toolbar controls","heading")
        local gap=row("Title collision padding","number","frame.titleCollisionPadding","Hide the title when a first-row button comes within this distance."); gap.min=0; gap.max=50; out[#out+1]=gap
        out[#out+1]=row("Move buttons","info",nil,"Ctrl+left-drag into Left, Right, Top Left, Top Center or Top Right. Drop before or after a button using the insertion line. Top Center automatically hides the title while occupied. Escape cancels.")
        local map,list=self:ControlRegistry(true); local selected=self.forgeSelection.dock
        if not map[selected] then selected=list[1] and list[1].id; self.forgeSelection.dock=selected end
        local choices={}; for _,e in ipairs(list) do choices[#choices+1]={label=e.label,value=e.id} end
        out[#out+1]=field("Toolbar control","select",self.forgeSelection,"dock","Includes settings, enabled header shortcuts and scrolling/emote buttons.",choices)
        if selected then
            local choices={}; for _,zone in ipairs(self.controlZones) do choices[#choices+1]={label=self.controlZoneNames[zone],value=zone} end
            local d=row("Place on","select",nil,"Show the selected button at the start of this zone. Drag or use Move earlier/later to adjust its order. Extra buttons remain accessible through (...).",choices)
            d.get=function() return CS:GetControlDock(selected) end
            d.set=function(_,v) CS:PlaceControlInDock(selected,v) end
            out[#out+1]=d
            out[#out+1]=action("Move control earlier","Move within its current dock.",function() CS:MoveControlWithinDock(selected,-1) end)
            out[#out+1]=action("Move control later","Move within its current dock.",function() CS:MoveControlWithinDock(selected,1) end)
        end
        out[#out+1]=action("Reset all button positions","Restore default zones and order, including the title area. Keep your custom shortcuts and their actions.",function() CS:ResetControlDocks() end)
        out[#out+1]=action("Add Copy Stack shortcut","Create a separate Copy Stack button, independent of sent history.",function()
            CS.frameDB.showClipboardButton=true; CS:MoveControlToDock("header:clipboard",CS:GetControlDock("header:history"),nil,"header:history"); CS:ApplyForgeSettings()
        end)
        out[#out+1]=row("Show clipboard history button","toggle","frame.showClipboardButton","The S button opens Copy Stack, independently of H (latest sent messages). Its default position is immediately after H.")
    elseif page=="tabs" then
        out[#out+1]=row("Separate server-notice filter","heading")
        out[#out+1]=row("Enable notice filter","toggle","serverNotices.enabled","Off by default. Hides selected notices only in tabs where Hide selected notices is enabled. Keeps their buffered text available when switched off.")
        out[#out+1]=row("Include green notices","toggle","serverNotices.green","Only system/direct-output events with a green source color. May include green add-on notices; guild, party and player channel messages are excluded.")
        out[#out+1]=row("Include all system events","toggle","serverNotices.system","Also match ordinary yellow system messages. Leave off to select only green notices or explicit phrases.")
        out[#out+1]=action("Notice phrases","One plain-text phrase per line. Match system/direct output without creating a watch rule.",function()
            CS:ShowForgeText("Notice phrases",CS.forge.serverNotices.phrases,false,function(text) CS.forge.serverNotices.phrases=text:sub(1,8000); return true end)
        end)
        out[#out+1]=action("Keep these notices","One exception phrase per line. Exceptions override automatic green and phrase matching.",function()
            CS:ShowForgeText("Keep these notices",CS.forge.serverNotices.exclude,false,function(text) CS.forge.serverNotices.exclude=text:sub(1,8000); return true end)
        end)
        local id=self.forgeSelection.tabs; local cfg=id and self.db.tabs[id]
        if cfg then cfg.routing=cfg.routing or {}; out[#out+1]=field("Hide selected notices in this tab","toggle",cfg.routing,"hideNotices","Applies to this tab, its split panes, search and Copy chat. The separate notice filter must be enabled.") end
        local seen=self.forgeSeenNotices or {}; local choices={}
        for i=#seen,1,-1 do choices[#choices+1]={label=seen[i].text:sub(1,90),value=i} end
        out[#out+1]=field("Recently observed notice","select",self.forgeSelection,"notice","Last 50 distinct system/add-on notices from this session.",choices)
        out[#out+1]=action("Match selected notice","Add its text to the notice phrases. Enable the filter and choose which tabs hide it.",function()
            local entry=(CS.forgeSeenNotices or {})[CS.forgeSelection.notice or 0]
            if entry then local cfg=CS.forge.serverNotices; cfg.phrases=(cfg.phrases~="" and cfg.phrases.."\n" or "")..entry.text; cfg.phrases=cfg.phrases:sub(-8000); CS:ApplyForgeSettings() end
        end)
    elseif page=="clipboard" then
        out[#out+1]=action("Add toolbar shortcut","Add a Copy Stack button and choose its dock under Header & shortcuts.",function() CS:SetControlPage("header") end)
    end
    return out
end

function CS:GetPlayerLanguages()
    local names,seen={},{}
    local function add(name) if type(name)=="string" and name~="" and not seen[name] then names[#names+1]=name; seen[name]=true end end
    if GetNumLanguages and GetLanguageByIndex then
        local ok,n=pcall(GetNumLanguages)
        if ok and tonumber(n) then for i=1,math.min(100,n) do local good,name=pcall(GetLanguageByIndex,i); if good then add(name) end end end
    end
    if #names==0 and GetDefaultLanguage then local ok,name=pcall(GetDefaultLanguage,"player"); if ok then add(name) end end
    return names
end
function CS:SetForgeInputLanguage(name)
    for _,known in ipairs(self:GetPlayerLanguages()) do if name==known then
        self.forge.input.language=name
        local edit=self:GetNativeEditBox(); if edit then edit.language=name end
        self:HideCustomEmoteMenu(); return true
    end end
    return nil,"This language is not in the client's current language list"
end
function CS:GetForgeInputLanguage()
    local name=self.forge and self.forge.input.language
    if not name or name=="" then return nil end
    for _,known in ipairs(self:GetPlayerLanguages()) do if name==known then return name end end
end
