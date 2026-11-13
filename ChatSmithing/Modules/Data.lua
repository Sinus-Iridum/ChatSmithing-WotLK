-- ChatSmithing Interface Reforge. Original implementation; Lua 5.1 / Interface 30300.
local CS = ChatSmithing
local F = {}
CS.Forge = F

function F.Trim(s) return (tostring(s or ""):gsub("^[ \t\r\n\f\v]+", ""):gsub("[ \t\r\n\f\v]+$", "")) end
function F.Clamp(v, lo, hi) return math.max(lo, math.min(hi, tonumber(v) or lo)) end
function F.Copy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}; if seen[v] then return seen[v] end
    local out = {}; seen[v] = out
    for k, x in pairs(v) do out[F.Copy(k, seen)] = F.Copy(x, seen) end
    return out
end
function F.Merge(dst, defaults)
    for k, v in pairs(defaults) do
        if dst[k] == nil then dst[k] = F.Copy(v)
        elseif type(v) == "table" and type(dst[k]) == "table" then F.Merge(dst[k], v) end
    end
    return dst
end
function F.Plain(s)
    return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""))
end
function F.Hex(s, fallback)
    s = tostring(s or ""):gsub("^#", "")
    if not s:match("^%x%x%x%x%x%x$") then return fallback or "ffffff" end
    return s:lower()
end
function F.RGB(hex)
    hex = F.Hex(hex)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end
function F.Keys(t)
    local out = {}; for k in pairs(t or {}) do out[#out + 1] = k end
    table.sort(out, function(a, b) return tostring(a):lower() < tostring(b):lower() end)
    return out
end
function F.SetPath(t, path, value)
    local parts = {}; for p in path:gmatch("[^.]+") do parts[#parts + 1] = p end
    for i = 1, #parts - 1 do t[parts[i]] = t[parts[i]] or {}; t = t[parts[i]] end
    t[parts[#parts]] = value
end
function F.GetPath(t, path)
    for p in path:gmatch("[^.]+") do if type(t) ~= "table" then return nil end; t = t[p] end
    return t
end

local defaults = {
    appearance = { font = "Fonts\\FRIZQT__.TTF", size = 12, outline = "", spacing = 0,
        fading = false, timeVisible = 120, fadeDuration = 3, paragraph = false,
        opacity = 0.90, customPalette = false, background = "101018", border = "b89852", accent = "73cfff",
        inputHeight = 28, tabSide = "top", tabGrowth = "down", tabOverflow = "scroll", railSide = "left",
        hideTabs = false, topResize = true, resizeTopWhileLocked = false, scrollLines = 3, scale = 1, hiddenControlsIndicator = false,
        resizeUpdate = "live", emoteLayout = "all", emoteOrder = "alphabetical", emoteCloseButton = false,
        chrome = {custom=false,text="e8f2ff",muted="a0afbf",title="8cceff",buttonText="cae7ff",buttonBorder="408dcc",buttonFill="081522",icon="73cfff",hover="afe6ff",tabText="aac9e8",tabActive="e2f4ff",notice="55eaff",search="8cceff"} },
    combatView = {enabled=false,count=500},
    serverNotices = {enabled=false, green=true, system=false, phrases="", exclude=""},
    formats = { customTimestamp = false, timestamp = "%H:%M:%S", timestampColor = "888888",
        timestampBrackets = true, timestampSpace = true, showEventNames = false,
        channelColors = {}, messageColors = {}, showChannelNumber = false },
    names = { realm = "show", altNames = {}, showAlt = false, showLevel = false, showGroup = false,
        inviteModifier = "off", wim = true, customColor = "ffffff", bracketColor = "ffffff",
        levelColor = "neutral", raidIcons = false, completion = false, brackets = "inherit", leftBracket = "[", rightBracket = "]",
        unknownCommon = false, unknownColor = "ffffff", colorInText = false, selfInText = false, bracketSelf = false },
    input = { language = "", sticky = true, stickyModes = {}, smartGroup = true, split = false, splitBytes = 240,
        queueInterval = 0.8, substitutions = false, aliasesEnabled = true, aliases = {},
        replacements = {}, tellTarget = true, saveDraft = true, draft = "" },
    notifications = { enabled = false, ownName = true, words = "", color = "ffd166", sound = false,
        popup = false, flash = false, cooldown = 5, whispers = false, hideTabExclamation = false },
    history = { persist = false, count = 300, includeWhispers = false, logChat = false, logCombat = false,
        clipboard = true, clipboardCount = 30, clipboardPersist = false },
    journal = { enabled = false, includeWhispers = false, defaultLog = true, sessions = true,
        perLog = 1000, total = 5000, maxLogs = 50, exclude = "", blocked = false, catchers = {}, combat = false, combatPerLog = 500 },
    writing = { enabled = true, language = "enUS", correction = "off", capitalize = false,
        misspelled = false, customWords = {}, replacements = {teh = "the", recieve = "receive", dont = "don't"} },
    workspace = { layout = "free", columns = 2, panes = {}, nextPane = 1, panels = {}, headerButtons = {},
        headerRows = 1, controls = {docks={}, order={top={},left={},right={},top_left={},top_center={},top_right={}}} },
    ui = { theme = "darkwhite", accent = "73cfff", scale = 1, page = "overview",
        chrome = {custom=false,text="e8f2ff",muted="a0afbf",title="8cceff",buttonText="cae7ff",buttonBorder="408dcc",buttonFill="081522",icon="73cfff",hover="afe6ff",tabText="aac9e8",tabActive="e2f4ff",notice="55eaff",search="8cceff"} },
}
CS.defaults.profiles.Default.forge = F.Copy(defaults)
CS.defaults.profiles.Default.clipboard = {}

function CS:GetCharacterKey()
    return tostring(UnitName and UnitName("player") or "Player") .. " - " .. tostring(GetRealmName and GetRealmName() or "Realm")
end

local init = CS.InitDatabase
function CS:InitDatabase()
    if type(ChatSmithingDB) == "table" and type(ChatSmithingDB.characters) == "table" then
        local chosen = ChatSmithingDB.characters[self:GetCharacterKey()]
        if chosen and ChatSmithingDB.profiles and type(ChatSmithingDB.profiles[chosen]) == "table" then ChatSmithingDB.profile = chosen end
    end
    init(self)
    self.db.forge = type(self.db.forge) == "table" and self.db.forge or {}
    F.Merge(self.db.forge, defaults)
    self.forge = self.db.forge
    ChatSmithingDB.characters = ChatSmithingDB.characters or {}
    ChatSmithingDB.characters[self:GetCharacterKey()] = ChatSmithingDB.profile
    ChatSmithingDB.forgeSchema = 1
    self.clipboardSession = self.clipboardSession or {}
end

-- Length-prefixed data codec. No executable Lua, loadstring, metatables or function values.
-- Limits also apply to trusted exports, so an oversized profile cannot freeze an import.
function CS:EncodeData(value)
    local nodes, seen = 0, {}
    local function encode(v, depth)
        nodes = nodes + 1; if nodes > 60000 or depth > 24 then error("Data is too complex") end
        local kind = type(v)
        if kind == "string" then
            if #v > 750000 or v:find("%z") then error("Invalid text value") end
            return "S" .. #v .. ":" .. v
        elseif kind == "boolean" then return v and "B1" or "B0"
        elseif kind == "number" then
            if v ~= v or v == math.huge or v == -math.huge then error("Invalid number") end
            return "N" .. tostring(v) .. ";"
        elseif kind == "table" then
            if seen[v] then error("Cyclic data") end; seen[v] = true
            local keys = F.Keys(v); local out = {"T", tostring(#keys), ":"}
            for _, k in ipairs(keys) do
                if type(k) ~= "string" and type(k) ~= "number" then error("Invalid key") end
                out[#out + 1] = encode(k, depth + 1); out[#out + 1] = encode(v[k], depth + 1)
            end
            seen[v] = nil; return table.concat(out)
        end
        error("Unsupported data value")
    end
    local ok, encoded = pcall(encode, value, 0)
    if not ok then return nil, encoded end
    encoded = "CSF1:" .. encoded
    if #encoded > 1000000 then return nil, "Data exceeds 1000000 bytes" end
    return encoded
end

function CS:DecodeData(text)
    text = F.Trim(text)
    if #text > 1000000 or text:sub(1, 5) ~= "CSF1:" then return nil, "Expected CSF1 data (maximum 1000000 bytes)" end
    local pos, nodes = 6, 0
    local function readLength()
        local colon = text:find(":", pos, true)
        if not colon or colon - pos > 6 then error("Invalid length") end
        local raw = text:sub(pos, colon - 1)
        if not raw:match("^%d+$") then error("Invalid length") end
        pos = colon + 1; return tonumber(raw)
    end
    local decode
    decode = function(depth)
        nodes = nodes + 1; if nodes > 60000 or depth > 24 then error("Data is too complex") end
        local tag = text:sub(pos, pos); pos = pos + 1
        if tag == "S" then
            local n = readLength(); if n > 750000 or pos + n - 1 > #text then error("Invalid string length") end
            local s = text:sub(pos, pos + n - 1); pos = pos + n
            if s:find("%z") then error("Invalid text") end
            return s
        elseif tag == "B" then
            local b = text:sub(pos, pos); pos = pos + 1
            if b ~= "1" and b ~= "0" then error("Invalid boolean") end
            return b == "1"
        elseif tag == "N" then
            local stop = text:find(";", pos, true)
            if not stop or stop - pos > 32 then error("Invalid number") end
            local s = text:sub(pos, stop - 1); local n = tonumber(s); pos = stop + 1
            if not s:match("^[%d%.%+%-eE]+$") or not n or n ~= n or n == math.huge or n == -math.huge then error("Invalid number") end
            return n
        elseif tag == "T" then
            local n = readLength(); if n > 20000 then error("Too many fields") end
            local out = {}
            for i = 1, n do
                local k = decode(depth + 1)
                if type(k) ~= "string" and (type(k) ~= "number" or k % 1 ~= 0 or k < 1 or k > 10000) then error("Invalid key") end
                if out[k] ~= nil then error("Duplicate key") end
                out[k] = decode(depth + 1)
            end
            return out
        end
        error("Invalid data tag")
    end
    local ok, value = pcall(decode, 0)
    if not ok then return nil, value end
    if pos ~= #text + 1 then return nil, "Trailing data" end
    return value
end

local function profileName(name)
    name = F.Trim(name)
    if #name < 1 or #name > 48 or name:find("[|\r\n%c]") then return nil end
    return name
end

function CS:CreateProfile(name, copyCurrent)
    name = profileName(name)
    if not name then return nil, "Use a profile name of 1 to 48 characters" end
    if ChatSmithingDB.profiles[name] then return nil, "That profile already exists" end
    ChatSmithingDB.profiles[name] = F.Copy(copyCurrent and self.db or CS.defaults.profiles.Default)
    return name
end

function CS:ApplyProfile(name)
    if not ChatSmithingDB.profiles[name] then return nil, "Profile not found" end
    if InCombatLockdown and InCombatLockdown() then return nil, "Apply profiles after combat" end
    if self.CancelSendQueue then self:CancelSendQueue() end
    self:SaveSessionData()
    local previousSettings=F.Copy(self.db)
    if self.frameDB.hideBlizzard then self:RestoreBlizzardChat(); self.frameDB.hideBlizzard=true end
    if self.RestoreNativeEditBox then self:RestoreNativeEditBox() end
    ChatSmithingDB.profile = name; ChatSmithingDB.characters[self:GetCharacterKey()] = name
    -- Keep one recovery copy of the previously active settings, independent of named profiles.
    ChatSmithingDB.lastProfileBackup = previousSettings
    self:InitDatabase(); self:InitTabConfig()
    self.userScrolledUp = false
    if self.ApplyForgeSettings then self:ApplyForgeSettings(true) end
    if self.frameDB.hideBlizzard then self:HideBlizzardChat() end
    self:RefreshMessages(true); self:RefreshTabs(); self:RefreshControlCenter()
    return true
end

function CS:DeleteProfile(name)
    if name == ChatSmithingDB.profile or name == "Default" then return nil, "The active and Default profiles are kept" end
    if not ChatSmithingDB.profiles[name] then return nil, "Profile not found" end
    ChatSmithingDB.profiles[name] = nil
    for character, choice in pairs(ChatSmithingDB.characters) do if choice == name then ChatSmithingDB.characters[character] = "Default" end end
    return true
end

function CS:ExportProfile(name)
    local p = ChatSmithingDB.profiles[name or ChatSmithingDB.profile]
    if not p then return nil, "Profile not found" end
    local settings = F.Copy(p)
    settings.clipboard = {}; settings.stash = {}
    if settings.forge then settings.forge.input.draft = "" end
    return self:EncodeData({kind = "ChatSmithingProfile", version = 1, settings = settings})
end

function CS:ValidateProfile(p)
    if type(p) ~= "table" or type(p.frame) ~= "table" then return nil, "Missing profile frame settings" end
    if p.tabsInitialized ~= nil and type(p.tabsInitialized) ~= "boolean" then return nil, "Invalid tab initialization state" end
    if p.filteredTabDeleted ~= nil and type(p.filteredTabDeleted) ~= "boolean" then return nil, "Invalid filtered tab state" end
    -- Validate existing typed fields before merging. Unknown fields remain inert data.
    local function check(v, template)
        for k, x in pairs(template) do
            if v[k] ~= nil and type(v[k]) ~= type(x) then return false, tostring(k) end
            if type(x) == "table" and type(v[k]) == "table" then
                local ok, key = check(v[k], x); if not ok then return false, tostring(k) .. "." .. key end
            end
        end
        return true
    end
    local ok, key = check(p, CS.defaults.profiles.Default)
    if not ok then return nil, "Invalid setting type: " .. key end
    local function fields(object, types)
        if type(object) ~= "table" then return false end
        for key, kind in pairs(types) do if object[key] ~= nil and type(object[key]) ~= kind then return false end end
        return true
    end
    local function stringMap(map, limit, valueKind)
        if type(map) ~= "table" then return false end
        local n = 0
        for key, value in pairs(map) do
            n = n + 1
            if n > limit or type(key) ~= "string" or #key > 80 or type(value) ~= (valueKind or "string") then return false end
            if type(value) == "string" and #value > 2000 then return false end
        end
        return true
    end
    if p.tabs then
        local n = 0
        for id, tab in pairs(p.tabs) do
            n = n + 1
            if n > 100 or type(id) ~= "string" or #id > 80 or not fields(tab,{name="string",order="number",shown="boolean",custom="boolean",width="number",color="string",shortName="string",routing="table"}) or type(tab.name) ~= "string" or #tab.name > 80 then return nil, "Invalid tabs" end
            if tab.routing and not fields(tab.routing,{custom="boolean",hideServer="boolean",hideNotices="boolean",categories="table",events="string",channels="string",authors="string",include="string",exclude="string",mirrors="boolean"}) then return nil,"Invalid tab routing" end
            if tab.routing and tab.routing.categories and not stringMap(tab.routing.categories,30,"boolean") then return nil,"Invalid tab categories" end
        end
    end
    local filterCount=0
    for index, rule in pairs(p.filters or {}) do
        filterCount=filterCount+1
        if filterCount>500 or type(index)~="number" or index%1~=0 or index<1 or index>500 or not fields(rule,{name="string",match="string",text="string",enabled="boolean",direction="string",matchMode="string",actions="table",channels="table",replacement="string",author="string",channel="string",hits="number",caseSensitive="boolean",matchBody="boolean",exactChannel="string"}) then return nil, "Invalid filter" end
        if rule.actions and not stringMap(rule.actions,30,"boolean") then return nil,"Invalid filter actions" end
        if rule.channels and not stringMap(rule.channels,30,"boolean") then return nil,"Invalid filter categories" end
    end
    F.Merge(p, CS.defaults.profiles.Default)
    local g=p.forge
    for _,spec in ipairs({{g.formats.channelColors,500},{g.formats.messageColors,100},{g.names.altNames,500},{g.input.aliases,500},{g.input.replacements,500},{g.writing.replacements,500},{p.frame.channelLabelOverrides,500}}) do
        if not stringMap(spec[1],spec[2]) then return nil,"Invalid text mapping" end
    end
    if not stringMap(g.input.stickyModes,50,"boolean") then return nil,"Invalid sticky modes" end
    local languages=0
    for id,words in pairs(g.writing.customWords) do
        languages=languages+1
        if languages>20 or type(id)~="string" or not id:match("^[%w_%-]+$") or #id>20 or not stringMap(words,20000,"boolean") then return nil,"Invalid dictionary" end
    end
    local function sequence(list,limit,types)
        local n=0
        for index,entry in pairs(list) do
            n=n+1
            if n>limit or type(index)~="number" or index%1~=0 or index<1 or index>limit or not fields(entry,types) then return false end
        end
        if n~=#list then return false end
        return true
    end
    if not sequence(g.workspace.panes,16,{id="string",name="string",tab="string",x="number",y="number",width="number",height="number",shown="boolean",locked="boolean",search="string",fontSize="number",scale="number"}) then return nil,"Invalid pane settings" end
    if not sequence(g.journal.catchers,30,{id="string",name="string",events="string",channels="string",text="string",enabled="boolean"}) then return nil,"Invalid archive catchers" end
    if not sequence(g.workspace.panels,30,{id="string",name="string",anchor="string",x="number",y="number",width="number",height="number",shown="boolean",color="string",border="string",alpha="number",strata="string",texture="string"}) then return nil,"Invalid artwork settings" end
    if not sequence(g.workspace.headerButtons,40,{id="string",label="string",action="string",value="string",width="number",shown="boolean"}) then return nil,"Invalid header settings" end
    local used={}
    for _,list in ipairs({g.workspace.panes,g.workspace.panels,g.workspace.headerButtons}) do
        for _,entry in ipairs(list) do
            if not entry.id or not entry.id:match("^[%w_%-]+$") or #entry.id>80 or used[entry.id] then return nil,"Missing or duplicate object identifier" end
            used[entry.id]=true
        end
    end
    for _,entry in ipairs(g.workspace.panes) do if not entry.name then return nil,"Incomplete pane" end end
    for _,entry in ipairs(g.workspace.panels) do if not entry.name then return nil,"Incomplete artwork panel" end end
    for _,entry in ipairs(g.workspace.headerButtons) do if not entry.label or not entry.action then return nil,"Incomplete header action" end end
    local orderCount=0
    for index,key in pairs(p.frame.headerButtonOrder) do
        orderCount=orderCount+1
        if orderCount>80 or type(index)~="number" or index%1~=0 or index<1 or index>80 or type(key)~="string" or #key>80 then return nil,"Invalid header order" end
    end
    if #p.frame.headerButtonOrder~=orderCount then return nil,"Invalid header order" end
    if p.frame.headerButtonDock and not stringMap(p.frame.headerButtonDock,80) then return nil,"Invalid header docking" end
    local controls=g.workspace.controls
    local dockCount=0
    for id,side in pairs(controls.docks) do dockCount=dockCount+1; if dockCount>100 or type(id)~="string" or #id>88 or type(side)~="string" then return nil,"Invalid control docks" end end
    for id,side in pairs(controls.docks) do
        if (id~="config" and not id:match("^header:[%w_%-]+$") and not id:match("^rail:[%w_%-]+$")) or (side~="top" and side~="left" and side~="right" and side~="top_left" and side~="top_center" and side~="top_right") then return nil,"Invalid control dock" end
    end
    local ordered={}
    for _,side in ipairs({"top","left","right","top_left","top_center","top_right"}) do
        local list=controls.order[side]; if type(list)~="table" then return nil,"Invalid control order" end
        local count,seen=0,{}
        for i,id in pairs(list) do
            count=count+1
            if count>100 or type(i)~="number" or i%1~=0 or i<1 or i>100 or type(id)~="string" or #id>88 or seen[id] or (side~="top" and ordered[id]) then return nil,"Invalid control order" end
            if id~="config" and not id:match("^header:[%w_%-]+$") and not id:match("^rail:[%w_%-]+$") then return nil,"Invalid control identifier" end
            seen[id]=true
            if side~="top" then ordered[id]=true end
        end
        if count~=#list then return nil,"Invalid control order" end
    end
    if type(g.appearance.resizeTopWhileLocked)~="boolean" then return nil,"Invalid locked top resize switch" end
    if g.appearance.resizeUpdate~="live" and g.appearance.resizeUpdate~="release" then return nil,"Invalid resize update mode" end
    if g.appearance.emoteLayout~="all" and g.appearance.emoteLayout~="pages" then return nil,"Invalid emote menu layout" end
    if g.appearance.emoteOrder~="alphabetical" and g.appearance.emoteOrder~="common" and g.appearance.emoteOrder~="personal" then return nil,"Invalid emote order" end
    for _,palette in ipairs({g.appearance.chrome,g.ui.chrome}) do
        for role,value in pairs(palette) do if role~="custom" and (type(value)~="string" or not value:match("^%x%x%x%x%x%x$")) then return nil,"Invalid chrome color" end end
    end
    if p.frame.nativeInputMode then p.frame.inputPriority="blizzard" end
    p.frame.width = F.Clamp(p.frame.width, 320, 1600); p.frame.height = F.Clamp(p.frame.height, 175, 1200)
    p.frame.maxLines = math.floor(F.Clamp(p.frame.maxLines, 50, 5000))
    p.frame.tabMaxRows = math.floor(F.Clamp(p.frame.tabMaxRows, 1, 20))
    return p
end

function CS:ImportProfile(name, text)
    name = profileName(name)
    if not name then return nil, "Invalid profile name" end
    if ChatSmithingDB.profiles[name] then return nil, "Choose a new name to preserve existing profiles" end
    local data, err = self:DecodeData(text); if data==nil then return nil, err end
    if type(data)~="table" or data.kind ~= "ChatSmithingProfile" or data.version ~= 1 then return nil, "Unsupported profile format" end
    local p; p, err = self:ValidateProfile(data.settings); if not p then return nil, err end
    ChatSmithingDB.profiles[name] = p
    return name
end

function CS:AddClipboard(text, source)
    if not self.forge or not self.forge.history.clipboard then return end
    text = F.Plain(text); if F.Trim(text) == "" then return end
    text = text:sub(1, 30000)
    local list = self.forge.history.clipboardPersist and self.db.clipboard or self.clipboardSession
    for i = #list, 1, -1 do if list[i].text == text then table.remove(list, i) end end
    list[#list + 1] = {text = text, source = tostring(source or "ChatSmithing"), at = date("%H:%M:%S")}
    while #list > F.Clamp(self.forge.history.clipboardCount, 5, 100) do table.remove(list, 1) end
end
function CS:GetClipboard()
    return self.forge.history.clipboardPersist and self.db.clipboard or self.clipboardSession
end

function CS:SaveSessionData()
    if not self.forge then return end
    local h = self.forge.history
    ChatSmithingDB.savedChat = ChatSmithingDB.savedChat or {}
    if not h.persist then ChatSmithingDB.savedChat[self:GetCharacterKey()] = nil; return end
    local records, seen = {}, {}
    for _, tab in ipairs(self.GetForgeRoutingTabs and self:GetForgeRoutingTabs() or self.tabs or {}) do
        for _, record in ipairs(self.messages[tab.id] or {}) do
            if type(record) == "table" and not record.diagnostic and record.source ~= "combat" and not seen[record.messageId or record] and
                (h.includeWhispers or not (self.IsPrivateChatRecord and self:IsPrivateChatRecord(record) or record.event == "CHAT_MSG_WHISPER" or record.event == "CHAT_MSG_WHISPER_INFORM")) then
                seen[record.messageId or record] = true
                records[#records + 1] = record
            end
        end
    end
    table.sort(records, function(a, b) return (a.messageId or 0) < (b.messageId or 0) end)
    local saved = {}; local limit = math.floor(F.Clamp(h.count, 50, 2000))
    for i = math.max(1, #records - limit + 1), #records do
        local r = records[i]
        saved[#saved + 1] = {text = tostring(r.text or ""):sub(1, 8000), event = r.event, rawText = tostring(r.rawText or ""):sub(1, 8000),
            author = r.author, authorClass = r.authorClass, channelString = r.channelString, rgb = F.Copy(r.rgb), renderHex = r.renderHex,
            nativeBodyMarkup = r.nativeBodyMarkup, nativeBaseRGB = F.Copy(r.nativeBaseRGB),
            source = r.source, rewritten = r.rewritten == true, nativeRGBHex = r.nativeRGBHex}
    end
    ChatSmithingDB.savedChat[self:GetCharacterKey()] = saved
end

function CS:RestoreSessionData()
    if not self.forge.history.persist then return end
    local saved = ChatSmithingDB.savedChat and ChatSmithingDB.savedChat[self:GetCharacterKey()]
    if type(saved) ~= "table" then return end
    local limit = math.floor(F.Clamp(self.forge.history.count, 50, 2000))
    for i = math.max(1, #saved - limit + 1), #saved do
        local r = F.Copy(saved[i])
        if type(r) == "table" and type(r.text) == "string" then
            local record = self:CreateMessageRecord(r.text, r); record.restored = true
            record.nativeBodyMarkup = r.nativeBodyMarkup; record.nativeBaseRGB = r.nativeBaseRGB
            record.rewritten = r.rewritten == true; record.nativeRGBHex = r.nativeRGBHex
            for _, tab in ipairs(self.GetForgeRoutingTabs and self:GetForgeRoutingTabs() or self.tabs) do if self:ForgeTabAccepts(tab.id, record, true) then self:AddLine(tab.id, record) end end
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function()
    if CS.forge then
        if CS.mainWindow and CS.mainWindow.input and CS.forge.input.saveDraft then CS.forge.input.draft = CS.mainWindow.input:GetText() end
        CS:SaveSessionData()
    end
end)
