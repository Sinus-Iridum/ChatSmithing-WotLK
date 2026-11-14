-- ChatSmithing - WotLK 3.3.5a capture/input core; extensions load after this file
-- Release metadata is defined by CS.version below.

ChatSmithing = ChatSmithing or {}
local CS = ChatSmithing

CS.name = "ChatSmithing"
CS.version = "1.18.012"
CS.build = "WotLK 3.3.5a v" .. CS.version
CS.initialized = false
CS.loaded = false
CS.messages = CS.messages or {}
CS.unread = CS.unread or {}
CS.tabButtons = CS.tabButtons or {}
CS.lastWhisperTarget = nil
CS.recentRawMessages = CS.recentRawMessages or {}
CS.recentMirrorLines = CS.recentMirrorLines or {}
CS.earlyMirrorLines = CS.earlyMirrorLines or {}
CS.sentHistory = CS.sentHistory or {}
CS.transcriptStack = CS.transcriptStack or {}
CS.blizzardMirrorHooked = CS.blizzardMirrorHooked or false
CS._printingToDefault = false

BINDING_HEADER_CHATSMITHING = "ChatSmithing"
BINDING_NAME_CHATSMITHING_OPENCHAT = "Open ChatSmithing input"
BINDING_NAME_CHATSMITHING_OPENSLASH = "Open ChatSmithing input with /"

local function CS_Print(msg, r, g, b)
    if DEFAULT_CHAT_FRAME then
        CS._printingToDefault = true
        DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffChatSmithing:|r " .. tostring(msg), r or 0.75, g or 0.90, b or 1.00)
        CS._printingToDefault = false
    end
    -- Own notices should appear in ChatSmithing too; otherwise our warnings/status
    -- look worse than external addon prints. Guard init so slash startup stays safe.
    if CS.initialized and CS.RouteMessage and not CS._printingToCS then
        CS._printingToCS = true
        CS:RouteMessage("CS_MIRROR", "|cff66ccffChatSmithing:|r " .. tostring(msg), "", "")
        CS._printingToCS = false
    end
end

function CS:Print(msg, r, g, b)
    CS_Print(msg, r, g, b)
end

function CS:DiagnosticPrint(msg, r, g, b)
    if self._printingDiagnostic then return end
    self._printingDiagnostic = true
    -- Codes in a report are data: show them literally instead of swallowing hex
    -- fields or turning a stored hyperlink into another live chat link.
    local text = "|cff66ccffChatSmithing debug:|r " .. string.gsub(tostring(msg), "|", "||")
    r, g, b = r or 0.75, g or 0.90, b or 1.00
    local ok, err = pcall(function()
        if self.initialized and self.AppendDiagnosticLine then self:AppendDiagnosticLine(text, r, g, b) end
        if DEFAULT_CHAT_FRAME then
            local previous = self._printingToDefault
            self._printingToDefault = true
            local sent, failure = pcall(DEFAULT_CHAT_FRAME.AddMessage, DEFAULT_CHAT_FRAME, text, r, g, b)
            self._printingToDefault = previous
            if not sent then error(failure) end
        end
    end)
    self._printingDiagnostic = nil
    if not ok then error(err) end
end

local function CS_CopyTable(src)
    if type(src) ~= "table" then return src end
    local dst = {}
    for k, v in pairs(src) do
        dst[CS_CopyTable(k)] = CS_CopyTable(v)
    end
    return dst
end

local function CS_Trim(text)
    text = tostring(text or "")
    text = string.gsub(text, "^[ \t\r\n\f\v]+", "")
    text = string.gsub(text, "[ \t\r\n\f\v]+$", "")
    return text
end

local function CS_StripChatCodes(text)
    text = tostring(text or "")
    text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|r", "")
    text = string.gsub(text, "|H.-|h(.-)|h", "%1")
    text = string.gsub(text, "|T.-|t", "")
    return text
end

local function CS_NormalizeText(text)
    text = CS_StripChatCodes(text)
    text = string.lower(text)
    text = string.gsub(text, "^%s*%[%d%d:%d%d:?%d*%]%s*", "")
    text = string.gsub(text, "^%s*%d%d:%d%d:?%d*%s*", "")
    text = string.gsub(text, "%s+", " ")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    return text
end

local function CS_SoftenLongRuns(text)
    text = tostring(text or "")
    if string.find(text, "|H", 1, true) or string.find(text, "|T", 1, true) then return text end
    return string.gsub(text, "(%S+)", function(word)
        if string.find(word, "|", 1, true) then return word end
        local parts, start, count = {}, 1, 0
        for i = 1, string.len(word) do
            local byte = string.byte(word, i)
            if byte < 128 or byte >= 192 then
                if count == 24 then table.insert(parts, string.sub(word, start, i - 1)); start = i; count = 0 end
                count = count + 1
            end
        end
        table.insert(parts, string.sub(word, start))
        return table.concat(parts, " ")
    end)
end

local function CS_LineStartsWithTimestamp(text)
    local clean = CS_StripChatCodes(text or "")
    clean = string.gsub(clean, "^%s+", "")
    if string.find(clean, "^%[%d%d:%d%d") then return true end
    if string.find(clean, "^%d%d:%d%d") then return true end
    return false
end

local function CS_LineLooksLikeNormalChat(text)
    local clean = CS_StripChatCodes(text or "")
    clean = string.gsub(clean, "^%s+", "")
    -- Prat/Blizzard-style lines often reach AddMessage already formatted.
    -- Those are normal chat lines, not direct system prints, so mirroring them duplicates chat.
    if string.find(clean, "^%[%d%d:%d%d:?%d*%]%s*%[.-%]") then return true end
    if string.find(clean, "^%[%d%d:%d%d:?%d*%]%s*<.-%>") then return true end
    if string.find(clean, "^%[.-%]%s*<.-%>") then return true end
    return false
end

local function CS_IsImportantDirectMirror(text)
    local clean = string.lower(CS_StripChatCodes(text or ""))
    clean = string.gsub(clean, "^%s*%[%d%d:%d%d:?%d*%]%s*", "")
    clean = string.gsub(clean, "^%s*%d%d:%d%d:?%d*%s+", "")
    if clean == "" then return false end
    if string.find(clean, "%s", 1, true) and string.find(clean, "earned the achievement", 1, true) then return false end
    -- Addon/system diagnostics often look like timestamped normal chat because they use <AddonName>.
    -- They are not CHAT_MSG player chat and must not disappear when Blizzard chat is hidden.
    if string.find(clean, "error registering plugin", 1, true) then return true end
    if string.find(clean, "plugin already loaded", 1, true) then return true end
    if string.find(clean, "blocked from an action", 1, true) then return true end
    if string.find(clean, "only available to the blizzard ui", 1, true) then return true end
    if string.find(clean, "interface\\addons", 1, true) or string.find(clean, "interface/addons", 1, true) then return true end
    if string.find(clean, "lua error", 1, true) or string.find(clean, "stack overflow", 1, true) then return true end
    if string.find(clean, "taint", 1, true) and (string.find(clean, "blocked", 1, true) or string.find(clean, "action", 1, true)) then return true end
    if string.find(clean, "has earned the achievement", 1, true) then return true end
    if string.find(clean, "earned the achievement", 1, true) then return true end
    if string.find(clean, "^<[^>]+>%s*error") then return true end
    if string.find(clean, "^%[[^%]]+%]%s*error") then return true end
    return false
end

local function CS_AddCandidate(list, value)
    value = tostring(value or "")
    if value == "" then return end
    if value == "nil" then return end
    for _, existing in ipairs(list) do if existing == value then return end end
    table.insert(list, value)
end

local function CS_FixAchievementFormat(message, author, language, channelString, target, flags, zoneChannelID, channelIndex, channelBaseName, unused, lineID, guid)
    local msg = tostring(message or "")
    if msg == "" or not string.find(msg, "%s", 1, true) then return msg end
    -- WotLK/private-server achievement events may pass a localized format string that still contains %s.
    -- Blizzard's ChatFrame fills it with later event args, while ChatSmithing used to print the raw %s.
    local candidates = {}
    CS_AddCandidate(candidates, author)
    CS_AddCandidate(candidates, channelString)
    CS_AddCandidate(candidates, target)
    CS_AddCandidate(candidates, flags)
    CS_AddCandidate(candidates, zoneChannelID)
    CS_AddCandidate(candidates, channelIndex)
    CS_AddCandidate(candidates, channelBaseName)
    CS_AddCandidate(candidates, unused)
    CS_AddCandidate(candidates, lineID)
    CS_AddCandidate(candidates, guid)
    -- Language is usually "Common"/"Orcish" and should not become the player name, so keep it last.
    CS_AddCandidate(candidates, language)
    while table.getn(candidates) < 8 do table.insert(candidates, "") end
    local ok, formatted = pcall(string.format, msg, candidates[1], candidates[2], candidates[3], candidates[4], candidates[5], candidates[6], candidates[7], candidates[8])
    if ok and formatted and not string.find(formatted, "%s", 1, true) then return formatted end
    -- Fallback: replace placeholders one at a time with the best candidates instead of showing raw %s.
    local idx = 1
    local fallback = string.gsub(msg, "%%s", function()
        local value = candidates[idx] or ""
        idx = idx + 1
        return value
    end)
    return fallback
end

local function CS_IsAchievementEvent(event)
    return event == "CHAT_MSG_ACHIEVEMENT" or event == "CHAT_MSG_GUILD_ACHIEVEMENT"
end

local function CS_IsRawAchievementFormatLine(text)
    local clean = string.lower(CS_StripChatCodes(text or ""))
    return string.find(clean, "%s", 1, true) and string.find(clean, "earned the achievement", 1, true)
end

local function CS_AchievementDedupeKey(text)
    local clean = CS_StripChatCodes(text or "")
    clean = string.gsub(clean, "^%s*%[%d%d:%d%d:?%d*%]%s*", "")
    clean = string.gsub(clean, "^%s*%d%d:%d%d:?%d*%s+", "")
    clean = string.gsub(clean, "^%s+", "")
    clean = string.gsub(clean, "%s+$", "")
    local lower = string.lower(clean)
    if not string.find(lower, "earned the achievement", 1, true) then return nil end

    -- Raw format strings are suppressed before this, but never let a bare placeholder form a useful key.
    if string.find(lower, "%%s", 1, true) then return "achievement:raw-format" end

    -- The first bracket in a rendered line is often the player name, not the achievement.
    -- Use the last bracket, or a bracket after the achievement phrase, as the achievement title/link key.
    local ach = nil
    local after = string.match(clean, "earned the achievement%s*(.+)$") or ""
    for bracket in string.gmatch(after, "(%b[])") do ach = bracket end
    if not ach then
        for bracket in string.gmatch(clean, "(%b[])") do ach = bracket end
    end
    if not ach or ach == "" then
        ach = string.gsub(after ~= "" and after or lower, "[%s%!%.]+$", "")
    end

    -- Include the actor so two different players earning the same achievement are not hidden.
    local actor = string.match(clean, "^(.-)%s+has earned the achievement") or ""
    actor = string.gsub(actor, "^%s*%[", "")
    actor = string.gsub(actor, "%]%s*$", "")
    actor = string.gsub(actor, "^%s+", "")
    actor = string.gsub(actor, "%s+$", "")
    if actor == "" then actor = "unknown" end
    return "achievement:" .. string.lower(actor) .. ":" .. string.lower(tostring(ach or ""))
end

local function CS_Clamp(value, low, high)
    value = tonumber(value) or low
    if value < low then return low end
    if value > high then return high end
    return value
end

local function CS_Round(value)
    return math.floor((tonumber(value) or 0) + 0.5)
end

CS.defaults = {
    profile = "Default",
    profiles = {
        Default = {
            frame = {
                shown = true,
                x = 32,
                y = 180,
                width = 560,
                height = 310,
                locked = false,
                headerMode = "full",
                activeTab = "general",
                inputChannel = "SAY",
                maxLines = 700,
                tabMaxRows = 3,
                tabMinWidth = 58,
                tabMaxWidth = 128,
                hideBlizzard = false,
                messageAlign = "CENTER",
                allowOffscreen = false,
                theme = "blizzard",
                mirrorBlizzard = true,
                showFriendButton = true,
                friendButtonMode = "shortcolon",
                captureEnter = true,
                captureSlash = true,
                inputPriority = "cs",
                nativeInputMode = false,
                headerButtonOrder = {"friends", "history", "transcript", "search", "lock", "clear"},
                timestampMode = "seconds",
                colorMode = "prat",
                showChannelSelector = true,
                showScrollRail = true,
                configButtonStyle = "sliders",
                resizeHandleStyle = "blizzard",
                mirrorDedupe = true,
                colorDebug = false,
                renderedColorProbe = true,
                tabActiveAlpha = 1.00,
                tabInactiveAlpha = 0.82,
                titleMinWidth = 0,
                titleCollisionPadding = 10,
                showHeaderTitle = true,
                autoHideHeaderTitle = true,
                emoteShortcutsTop = false,
                emoteCloseOnWorldClick = false,
                autoScroll = true,
                channelTooltip = true,
                hyperlinkTooltip = true,
                clickableURLs = true,
                watchFiltersEnabled = true,
                watchFiltersMark = true,
                watchFiltersSound = false,
                watchFiltersTabAlert = true,
                channelMenuDirection = "up",
                mirrorAllChatFrames = false,
                tabDragLocked = false,
                nameColorMode = "class",
                configPageStyle = "organized",
                futureTopResize = false,
                controlScrollbars = true,
                specialServerFilter = false,
                titleResizePlanned = true,
                sentHistoryEnabled = true,
                sentHistoryCount = 10,
                showSentHistoryButton = true,
                showClipboardButton = true,
                showTranscriptButton = true,
                emoteRailMode = "both",
                editBoxChannelBorder = true,
                transcriptEnabled = true,
                transcriptCount = 30,
                transcriptColors = true,
                mirrorDedupeWindow = 0.75,
                playerNameBrackets = true,
                playerBracketColor = "neutral",
                bracketStyle = "square",
                channelNameBrackets = true,
                channelNameMode = "full",
                channelLabelOverrides = {},
                whisperPratFormat = false,
                searchPanelDetached = false,
                stashCount = 100,
            },
            tabs = nil,
            filters = {},
            stash = {},
            control = {
                x = 260,
                y = 210,
                width = 820,
                height = 500,
                activePage = "window",
                selectedFilterIndex = 1,
            },
        },
    },
}

local function CS_MergeDefaults(dst, src)
    if type(dst) ~= "table" then dst = {} end
    for k, v in pairs(src) do
        if type(v) == "table" then
            dst[k] = CS_MergeDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

function CS:InitDatabase()
    ChatSmithingDB = ChatSmithingDB or CS_CopyTable(self.defaults)
    ChatSmithingDB.profile = ChatSmithingDB.profile or "Default"
    ChatSmithingDB.profiles = ChatSmithingDB.profiles or {}
    ChatSmithingDB.profiles.Default = CS_MergeDefaults(ChatSmithingDB.profiles.Default, self.defaults.profiles.Default)
    local profileName = ChatSmithingDB.profile or "Default"
    ChatSmithingDB.profiles[profileName] = CS_MergeDefaults(ChatSmithingDB.profiles[profileName], self.defaults.profiles.Default)
    self.db = ChatSmithingDB.profiles[profileName]
    self.frameDB = self.db.frame
    self.db.filters = self.db.filters or {}
    self.db.stash = self.db.stash or {}
end

CS.defaultTabs = {
    { id = "general", name = "General", order = 1 },
    { id = "guild", name = "Guild", order = 2 },
    { id = "whispers", name = "Whispers", order = 3 },
    { id = "party", name = "Party", order = 4 },
    { id = "raid", name = "Raid", order = 5 },
    { id = "loot", name = "Loot", order = 6 },
    { id = "system", name = "System", order = 7 },
    { id = "trade", name = "Trade", order = 8 },
}

CS.tabs = CS.tabs or {}
CS.tabNames = {}

function CS:InitTabConfig()
    self.db.tabs = self.db.tabs or {}
    for _, tab in ipairs(self.defaultTabs) do
        local cfg = self.db.tabs[tab.id]
        -- Starter tabs are templates, installed once per profile. Missing tabs
        -- after that are intentional, including a completely empty workspace.
        if cfg or not self.db.tabsInitialized then
            cfg = cfg or {}; cfg.id = tab.id
            if cfg.name == nil or cfg.name == "" then cfg.name = tab.name end
            if cfg.order == nil then cfg.order = tab.order end
            if cfg.shown == nil then cfg.shown = true end
            self.db.tabs[tab.id] = cfg
        end
    end
    self.db.tabsInitialized = true
    self:RebuildTabs()
end

function CS:RebuildTabs()
    local list = {}
    self.tabNames = {}
    if self.db and self.db.tabs then
        for id, cfg in pairs(self.db.tabs) do
            if cfg then
                self.tabNames[id] = cfg.name or id
                if cfg.shown ~= false then
                    table.insert(list, { id = id, name = cfg.name or id, order = cfg.order or 999, custom = cfg.custom == true })
                end
            end
        end
    else
        for _, tab in ipairs(self.defaultTabs) do table.insert(list, { id = tab.id, name = tab.name, order = tab.order }) end
    end
    table.sort(list, function(a, b) if a.order == b.order then return a.id < b.id end; return (a.order or 999) < (b.order or 999) end)
    self.tabs = list
    local activeOk = false
    for _, tab in ipairs(self.tabs) do if self.frameDB and self.frameDB.activeTab == tab.id then activeOk = true end end
    if self.frameDB and not activeOk then self.frameDB.activeTab = self.tabs[1] and self.tabs[1].id or nil end
end

function CS:ResetTabsToDefault()
    if not self.db then return end
    local builtIn = {}
    for _, tab in ipairs(self.defaultTabs) do builtIn[tab.id] = true end
    for id in pairs(self.messages or {}) do
        if not builtIn[id] then self.messages[id] = nil end
    end
    self.unread = {}; self.watchUnread = {}
    self.recentColorRecords = {}
    self.db.tabs = {}
    self.db.tabsInitialized = false
    self.db.filteredTabDeleted = nil
    self.frameDB.tabMaxRows = 3
    self.frameDB.tabMinWidth = 58
    self.frameDB.tabMaxWidth = 128
    self:InitTabConfig()
    self:RefreshTabs()
    self:RefreshMessages()
    self:RefreshControlCenter()
    self:Print("tabs reset to default.")
end

CS.themes = {
    blizzard = {
        name = "Blizzard Familiar",
        bg = {0.025, 0.025, 0.035, 0.84},
        header = {0.035, 0.035, 0.05, 0.92},
        input = {0.02, 0.02, 0.028, 0.92},
        border = {0.72, 0.58, 0.32, 0.88},
        inactive = {0.045, 0.045, 0.06, 0.86},
        active = {0.28, 0.20, 0.075, 1.00},
        unread = {0.15, 0.24, 0.32, 0.96},
        activeBorder = {1.00, 0.92, 0.35, 1},
        unreadBorder = {0.4, 0.7, 1, 0.95},
        notifyText = "|cff80c8ff",
    },
    darkglass = {
        name = "Dark Glass",
        bg = {0.01, 0.012, 0.018, 0.78},
        header = {0.018, 0.020, 0.028, 0.88},
        input = {0.006, 0.008, 0.014, 0.90},
        border = {0.42, 0.50, 0.60, 0.86},
        inactive = {0.025, 0.030, 0.040, 0.82},
        active = {0.050, 0.080, 0.115, 0.94},
        unread = {0.12, 0.18, 0.25, 0.96},
        activeBorder = {0.55, 0.76, 1, 1},
        unreadBorder = {0.35, 0.70, 1, 1},
        notifyText = "|cff88ccff",
    },
    darkwhite = {
        name = "Dark + White",
        bg = {0.014, 0.014, 0.018, 0.82},
        header = {0.020, 0.020, 0.025, 0.92},
        input = {0.010, 0.010, 0.014, 0.94},
        border = {0.82, 0.82, 0.88, 0.92},
        inactive = {0.030, 0.030, 0.038, 0.88},
        active = {0.115, 0.115, 0.130, 0.96},
        unread = {0.15, 0.18, 0.22, 0.98},
        activeBorder = {1.00, 1.00, 1.00, 1},
        unreadBorder = {0.55, 0.85, 1.00, 1},
        notifyText = "|cff9bdcff",
    },
    hightech = {
        name = "High-Tech Blue",
        bg = {0.015, 0.020, 0.035, 0.86},
        header = {0.020, 0.035, 0.060, 0.92},
        input = {0.010, 0.018, 0.032, 0.94},
        border = {0.25, 0.58, 1.00, 0.90},
        inactive = {0.020, 0.035, 0.060, 0.88},
        active = {0.055, 0.115, 0.200, 0.96},
        unread = {0.10, 0.18, 0.28, 0.98},
        activeBorder = {0.42, 0.78, 1, 1},
        unreadBorder = {0.25, 0.95, 1, 1},
        notifyText = "|cff55eaff",
    },
    amber = {
        name = "Terminal Amber",
        bg = {0.030, 0.020, 0.008, 0.86},
        header = {0.055, 0.035, 0.012, 0.92},
        input = {0.026, 0.018, 0.006, 0.94},
        border = {0.95, 0.58, 0.12, 0.90},
        inactive = {0.060, 0.038, 0.012, 0.88},
        active = {0.140, 0.075, 0.012, 0.96},
        unread = {0.180, 0.100, 0.020, 0.98},
        activeBorder = {1.00, 0.76, 0.20, 1},
        unreadBorder = {1.00, 0.44, 0.16, 1},
        notifyText = "|cffffb040",
    },
}

function CS:GetTheme()
    local key = self.frameDB and self.frameDB.theme or "blizzard"
    return self.themes[key] or self.themes.blizzard
end

CS.chatEvents = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE",
    "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_BATTLEGROUND", "CHAT_MSG_BATTLEGROUND_LEADER",
    "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_CHANNEL", "CHAT_MSG_SYSTEM", "UI_INFO_MESSAGE",
    "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "CHAT_MSG_SKILL",
    "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_COMBAT_FACTION_CHANGE",
    "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE", "CHAT_MSG_MONSTER_WHISPER",
    "CHAT_MSG_RAID_BOSS_EMOTE", "CHAT_MSG_RAID_BOSS_WHISPER", "CHAT_MSG_BOSS_EMOTE", "CHAT_MSG_BOSS_WHISPER",
    "CHAT_MSG_BG_SYSTEM_HORDE", "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_NEUTRAL",
    "CHAT_MSG_ACHIEVEMENT", "CHAT_MSG_GUILD_ACHIEVEMENT", "CHAT_MSG_GUILD_ITEM_LOOTED",
    "CHAT_MSG_TARGETICONS", "CHAT_MSG_PET_INFO", "CHAT_MSG_TRADESKILLS", "CHAT_MSG_OPENING", "CHAT_MSG_CURRENCY",
    "UI_ERROR_MESSAGE",
}

local function CS_IsCombatOrUtilityEvent(event)
    return event == "UI_ERROR_MESSAGE"
        or event == "CHAT_MSG_SKILL"
        or event == "CHAT_MSG_COMBAT_XP_GAIN"
        or event == "CHAT_MSG_COMBAT_HONOR_GAIN"
        or event == "CHAT_MSG_COMBAT_FACTION_CHANGE"
end

local function CS_TabAcceptsEvent(tabId, event, channelString)
    if tabId == "general" then
        -- General should feel like Blizzard General, not a mini combat log.
        -- Combat/error/skill/feed events are still available in Loot/System.
        if CS_IsCombatOrUtilityEvent(event) then return false end
        return true
    end
    if tabId == "guild" then return event == "CHAT_MSG_GUILD" or event == "CHAT_MSG_OFFICER" end
    if tabId == "whispers" then return event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" end
    if tabId == "party" then return event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_PARTY_LEADER" end
    if tabId == "raid" then return event == "CHAT_MSG_RAID" or event == "CHAT_MSG_RAID_LEADER" or event == "CHAT_MSG_RAID_WARNING" or event == "CHAT_MSG_BATTLEGROUND" or event == "CHAT_MSG_BATTLEGROUND_LEADER" end
    if tabId == "loot" then
        return event == "CHAT_MSG_LOOT" or event == "CHAT_MSG_MONEY" or event == "CHAT_MSG_SKILL" or event == "CHAT_MSG_COMBAT_XP_GAIN" or event == "CHAT_MSG_COMBAT_HONOR_GAIN" or event == "CHAT_MSG_COMBAT_FACTION_CHANGE"
    end
    if tabId == "system" then return event == "CHAT_MSG_SYSTEM" or event == "UI_INFO_MESSAGE" or event == "UI_ERROR_MESSAGE" or event == "CS_MIRROR" end
    if tabId == "trade" then
        if event ~= "CHAT_MSG_CHANNEL" then return false end
        local text = string.lower(tostring(channelString or ""))
        return string.find(text, "trade") or string.find(text, "lookingforgroup") or string.find(text, "looking for group") or string.find(text, "lfg") or string.find(text, "general") or string.find(text, "localdefense") or string.find(text, "worlddefense")
    end
    if CS and CS.db and CS.db.tabs and CS.db.tabs[tabId] and CS.db.tabs[tabId].custom then
        local filter = string.lower(tostring(CS.db.tabs[tabId].filter or "general"))
        if filter == "all" then return true end
        if filter == "system" then return event == "CHAT_MSG_SYSTEM" or event == "UI_INFO_MESSAGE" or event == "UI_ERROR_MESSAGE" or event == "CS_MIRROR" end
        if filter == "channels" then return event == "CHAT_MSG_CHANNEL" end
        if filter == "whispers" then return event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" end
        if filter == "general" then return not CS_IsCombatOrUtilityEvent(event) end
    end
    return false
end

function CS:DefaultTabAccepts(tabId, record)
    return CS_TabAcceptsEvent(tabId, record.event, record.channelString)
end

local function CS_TimestampPrefix()
    if CS.ForgeTimestamp then local value = CS:ForgeTimestamp(); if value ~= nil then return value end end
    local mode = CS.frameDB and CS.frameDB.timestampMode or "seconds"
    mode = string.lower(tostring(mode or "seconds"))
    if mode == "off" or mode == "none" or mode == "hidden" then return "" end
    if mode == "minutes" or mode == "minute" or mode == "min" then return "|cff888888[" .. date("%H:%M") .. "]|r " end
    return "|cff888888[" .. date("%H:%M:%S") .. "]|r "
end

local function CS_GetColorMode()
    local mode = CS.frameDB and CS.frameDB.colorMode or "prat"
    mode = string.lower(tostring(mode or "prat"))
    if mode == "event" or mode == "prefix" then mode = "prat" end
    if mode ~= "prat" and mode ~= "full" and mode ~= "plain" then mode = "prat" end
    return mode
end

local function CS_UseEventColors()
    return CS_GetColorMode() ~= "plain"
end

local function CS_ColorText(color, text)
    if CS_UseEventColors() then return tostring(color or "|cffffffff") .. tostring(text or "") .. "|r" end
    return tostring(text or "")
end

local function CS_HexFromRGB(r, g, b)
    r = math.floor(CS_Clamp((tonumber(r) or 1) * 255, 0, 255) + 0.5)
    g = math.floor(CS_Clamp((tonumber(g) or 1) * 255, 0, 255) + 0.5)
    b = math.floor(CS_Clamp((tonumber(b) or 1) * 255, 0, 255) + 0.5)
    return string.format("|cff%02x%02x%02x", r, g, b)
end

local function CS_HexToRGB(hex)
    hex = tostring(hex or "")
    local rr, gg, bb = string.match(hex, "|cff(%x%x)(%x%x)(%x%x)")
    if not rr then rr, gg, bb = string.match(hex, "^%s*(%x%x)(%x%x)(%x%x)%s*$") end
    if not rr then return nil, nil, nil end
    return tonumber(rr, 16) / 255, tonumber(gg, 16) / 255, tonumber(bb, 16) / 255
end

local function CS_RGBFromHexRecord(hex)
    local r, g, b = CS_HexToRGB(hex)
    if not r then return nil end
    return { r = r, g = g, b = b }
end

local function CS_IsNeutralGrayRGB(r, g, b)
    r, g, b = tonumber(r), tonumber(g), tonumber(b)
    if not r or not g or not b then return false end
    local maxv = math.max(r, g, b)
    local minv = math.min(r, g, b)
    -- Neutral gray is a common timestamp/scrollback/default FontString color. It is not safe as a body color.
    return (maxv - minv) <= 0.04 and maxv < 0.985
end

local function CS_IsNeutralGrayHex(hex)
    local r, g, b = CS_HexToRGB(hex)
    if not r then return false end
    return CS_IsNeutralGrayRGB(r, g, b)
end

local function CS_IsPlainWhiteRGB(r, g, b)
    r, g, b = tonumber(r), tonumber(g), tonumber(b)
    if not r or not g or not b then return false end
    return r >= 0.985 and g >= 0.985 and b >= 0.985
end

local function CS_ColorUnsafeReasonRGB(r, g, b)
    if not tonumber(r) or not tonumber(g) or not tonumber(b) then return "no-rgb" end
    if CS_IsPlainWhiteRGB(r, g, b) then return "unsafe-white-ignored" end
    if CS_IsNeutralGrayRGB(r, g, b) then return "unsafe-gray-ignored" end
    return nil
end

local function CS_ColorUnsafeReasonHex(hex)
    local r, g, b = CS_HexToRGB(hex)
    if not r then return "no-hex" end
    return CS_ColorUnsafeReasonRGB(r, g, b)
end

local function CS_IsSafeSourceHex(hex)
    local r, g, b = CS_HexToRGB(hex)
    if not r then return false end
    return CS_ColorUnsafeReasonRGB(r, g, b) == nil
end

local function CS_IsUsableAddMessageRGB(r, g, b)
    -- Blizzard/Prat often use white/gray as default/timestamp/scrollback colors.
    -- Those are not semantic body colors and must not override system/addon colors.
    return CS_ColorUnsafeReasonRGB(r, g, b) == nil
end

local function CS_HasChatHyperlink(text)
    text = tostring(text or "")
    return string.find(text, "|H", 1, true) ~= nil and string.find(text, "|h", 1, true) ~= nil
end

local function CS_DebugColorSourceLabel(source, note)
    local s = string.lower(tostring(source or ""))
    local n = string.lower(tostring(note or ""))
    if string.find(n, "unsafe%-white", 1, false) or string.find(n, "white", 1, true) then return "unsafe-white-ignored" end
    if string.find(n, "unsafe%-gray", 1, false) or string.find(n, "grey", 1, true) or string.find(n, "gray", 1, true) then return "unsafe-gray-ignored" end
    if string.find(n, "semantic", 1, true) or string.find(n, "system", 1, true) or string.find(n, "fallback", 1, true) then return "semantic-system" end
    if string.find(s, "fontstring", 1, true) or string.find(s, "render", 1, true) then return "fontstring-render" end
    if string.find(s, "inline", 1, true) or string.find(s, "body", 1, true) then return "inline-body" end
    if string.find(s, "addmessage", 1, true) or string.find(s, "rgb", 1, true) then return "addmessage-rgb" end
    if string.find(s, "event", 1, true) then return "event-default" end
    if s ~= "" then return s end
    return nil
end

local function CS_MessageText(item)
    if type(item) == "table" then return tostring(item.text or "") end
    return tostring(item or "")
end

local function CS_ShortDebugText(text)
    local clean = CS_StripChatCodes(tostring(text or ""))
    clean = string.gsub(clean, "\n", " ")
    clean = string.gsub(clean, "%s+", " ")
    if string.len(clean) > 96 then clean = string.sub(clean, 1, 93) .. "..." end
    return clean
end


local function CS_LinkKind(link)
    link = string.lower(tostring(link or ""))
    if string.find(link, "^cschan:") then return "channel" end
    if string.find(link, "^csplayer:") or string.find(link, "^player:") then return "player" end
    local kind = string.match(link, "^([^:]+):")
    if kind and kind ~= "" then return kind end
    return "standard"
end

local function CS_RGBDebugString(rgb, r, g, b)
    if type(rgb) == "table" and rgb.r and rgb.g and rgb.b then
        return string.format("%.2f/%.2f/%.2f", tonumber(rgb.r) or 0, tonumber(rgb.g) or 0, tonumber(rgb.b) or 0)
    end
    if tonumber(r) and tonumber(g) and tonumber(b) then
        return string.format("%.2f/%.2f/%.2f", tonumber(r) or 0, tonumber(g) or 0, tonumber(b) or 0)
    end
    return "nil"
end

local function CS_ExtractFirstHex(text)
    return string.match(tostring(text or ""), "|cff%x%x%x%x%x%x")
end

local function CS_IsSingleColorEvent(event)
    if CS.IsClientSingleColorEvent and CS:IsClientSingleColorEvent(event) then return true end
    return event == "CHAT_MSG_SYSTEM" or event == "UI_INFO_MESSAGE" or event == "UI_ERROR_MESSAGE"
        or event == "CHAT_MSG_TEXT_EMOTE" or event == "CHAT_MSG_EMOTE" or event == "CHAT_MSG_MONSTER_EMOTE" or event == "CHAT_MSG_RAID_BOSS_EMOTE" or event == "CHAT_MSG_BOSS_EMOTE"
        or event == "CHAT_MSG_LOOT" or event == "CHAT_MSG_MONEY" or event == "CHAT_MSG_SKILL" or event == "CHAT_MSG_CURRENCY" or event == "CHAT_MSG_OPENING" or event == "CHAT_MSG_TRADESKILLS"
        or event == "CHAT_MSG_PET_INFO" or event == "CHAT_MSG_TARGETICONS" or event == "CHAT_MSG_COMBAT_XP_GAIN" or event == "CHAT_MSG_COMBAT_HONOR_GAIN" or event == "CHAT_MSG_COMBAT_FACTION_CHANGE"
        or event == "CHAT_MSG_BG_SYSTEM_HORDE" or event == "CHAT_MSG_BG_SYSTEM_ALLIANCE" or event == "CHAT_MSG_BG_SYSTEM_NEUTRAL" or event == "CHAT_MSG_ACHIEVEMENT" or event == "CHAT_MSG_GUILD_ACHIEVEMENT" or event == "CHAT_MSG_GUILD_ITEM_LOOTED"
end

local CS_InferCapturedLineHex
local CS_SemanticColorizeLine
local CS_ExtractBodyHex
local CS_ColorizeTimestampBodyIfPlain

local function CS_ColorizeCapturedLine(text, r, g, b)
    text = tostring(text or "")
    -- Explicit body markup wins first. CS_ExtractBodyHex ignores timestamp color, so a gray timestamp cannot own the line.
    local bodyHex = CS_ExtractBodyHex and CS_ExtractBodyHex(text)
    -- Inline body markup is only authoritative when it is an actual source color.
    -- Plain white and neutral gray inline wrappers can be Blizzard/Prat defaults rather than semantic body color.
    if bodyHex and not CS_IsSafeSourceHex(bodyHex) then bodyHex = nil end
    if bodyHex then
        local timestampBody = CS_ColorizeTimestampBodyIfPlain and CS_ColorizeTimestampBodyIfPlain(text, bodyHex)
        if timestampBody then return timestampBody end
        if string.find(text, "|c", 1, true) then return text end
        local colored = CS_SemanticColorizeLine(text, bodyHex)
        if colored then return colored end
    end
    -- Real Blizzard/Prat/AddMessage RGB wins over guesses only when it is not neutral white/gray.
    -- Neutral gray was proven unsafe: it can be a timestamp/scrollback/default FontString color.
    if CS_IsUsableAddMessageRGB(r, g, b) then
        local hex = CS_HexFromRGB(r, g, b)
        local colored = CS_SemanticColorizeLine(text, hex)
        if colored then return colored end
        return hex .. text .. "|r"
    end
    -- Existing inline color should normally win. If the only body color is unsafe white/neutral,
    -- allow conservative system semantics (for example /played totals) to repaint plain non-link text.
    if string.find(text, "|c", 1, true) then
        local unsafeBodyHex = CS_ExtractBodyHex and CS_ExtractBodyHex(text)
        local inferredInline = CS_InferCapturedLineHex(text)
        if inferredInline and unsafeBodyHex and not CS_IsSafeSourceHex(unsafeBodyHex) and not string.find(text, "|H", 1, true) then
            local recolored = CS_SemanticColorizeLine(text, inferredInline)
            if recolored then return recolored end
        end
        return text
    end
    -- Only guess when Blizzard gave us no useful color at all.
    local inferred = CS_InferCapturedLineHex(text)
    if inferred then
        local colored = CS_SemanticColorizeLine(text, inferred)
        if colored then return colored end
    end
    return text
end

local function CS_StripCapturedTimestamp(text)
    text = CS_NormalizeText(text or "")
    text = string.gsub(text, "^%[%d%d?:%d%d:?%d*%]%s*", "")
    text = string.gsub(text, "^%d%d?:%d%d:?%d*%s+", "")
    return CS_Trim(text)
end

CS_InferCapturedLineHex = function(text)
    local clean = CS_StripCapturedTimestamp(text)
    if clean == "" then return nil end
    local lower = string.lower(clean)
    -- Achievement titles and player names are not emote actions. In particular,
    -- "Treats" used to match the substring "eat" and paint achievements orange.
    if CS_AchievementDedupeKey(text) then return nil end

    -- Emote identity comes from the event, never from words in a message.
    -- Ordinary Say/add-on text may contain "help", "laugh" or "zzzz".
    -- Guessing orange here also poisoned the cache for repeated normal chat.

    -- Do not infer green server/broadcast colors from message text.
    -- Those lines must come from real AddMessage RGB metadata; guessing here caused repeated color regressions.

    -- Conservative yellow fallback only. Do NOT guess yellow for broadcasts/scrollback/loot/etc.;
    -- their real AddMessage RGB is more reliable and may be green, orange, white, or another addon color.
    if string.find(lower, "^welcome to", 1, false)
        or string.find(lower, "^total time played", 1, false)
        or string.find(lower, "^time played this level", 1, false)
        or string.find(lower, "^you are not in a guild", 1, false)
        or string.find(lower, "^you are not in a party", 1, false)
        or string.find(lower, "^you are not in a raid", 1, false)
        or string.find(lower, "^you are now away", 1, false)
        or string.find(lower, "^you are no longer away", 1, false)
        or string.find(lower, "^you have been inactive", 1, false)
        or string.find(lower, "^you will be logged out", 1, false)
    then return "|cffffff00" end

    if string.find(lower, "error registering plugin", 1, true) then return "|cffff4040" end
    if string.find(lower, "blocked from an action", 1, true) or string.find(lower, "only available to the blizzard ui", 1, true) then return "|cffff4040" end
    if string.find(lower, "interface\\addons", 1, true) or string.find(lower, "interface/addons", 1, true) or string.find(lower, "stack overflow", 1, true) then return "|cffff4040" end
    if string.find(lower, "issue: plugin already loaded", 1, true) then return "|cff00ff00" end
    return nil
end

local function CS_SplitLeadingTimestampVisual(text)
    text = tostring(text or "")
    local prefix, body = string.match(text, "^(|c%x%x%x%x%x%x%x%x%[%d%d?:%d%d:?%d*%]|r%s*)(.*)$")
    if prefix then return prefix, body end
    prefix, body = string.match(text, "^(%[%d%d?:%d%d:?%d*%]%s*)(.*)$")
    if prefix then return "|cff888888" .. prefix .. "|r", body end
    prefix, body = string.match(text, "^(%d%d?:%d%d:?%d*%s+)(.*)$")
    if prefix then return "|cff888888" .. prefix .. "|r", body end
    return "", text
end

CS_ExtractBodyHex = function(text)
    text = tostring(text or "")
    local _, body = CS_SplitLeadingTimestampVisual(text)
    body = tostring(body or "")
    local hex = string.match(body, "|cff%x%x%x%x%x%x")
    if hex then return hex end
    -- Fallback for AddMessage lines with a plain timestamp that the timestamp splitter did not recognize.
    body = string.gsub(text, "^%s*%[%d%d?:%d%d:?%d*%]%s*", "")
    body = string.gsub(body, "^%s*%d%d?:%d%d:?%d*%s+", "")
    return string.match(body, "|cff%x%x%x%x%x%x")
end

CS_ColorizeTimestampBodyIfPlain = function(text, hex)
    if not hex then return nil end
    local prefix, body = CS_SplitLeadingTimestampVisual(text)
    if prefix == "" or body == "" then return nil end
    -- Only colorize the body when it has no existing color segments. This preserves item/achievement/class hyperlinks.
    if string.find(body, "|c", 1, true) then return nil end
    return prefix .. hex .. body .. "|r"
end

CS_SemanticColorizeLine = function(text, preferredHex)
    text = tostring(text or "")
    local hex = preferredHex or CS_InferCapturedLineHex(text)
    if not hex then return text, nil end
    local prefix, body = CS_SplitLeadingTimestampVisual(text)
    body = tostring(body or "")
    -- v1.02.063 hard guard: never rebuild a hyperlink line by stripping chat codes.
    -- Item, achievement, player, spell and quest links carry |H...|h...|h payloads that must survive intact.
    if CS_HasChatHyperlink(body) or CS_HasChatHyperlink(text) then return text, nil end
    body = CS_StripChatCodes(body)
    if body == "" then return text, nil end
    return prefix .. hex .. body .. "|r", hex
end

local function CS_RecolorStoredLineBody(text, hex)
    text = tostring(text or "")
    if not hex or hex == "" then return text end
    -- Do not rewrite hyperlink-heavy lines here. Links carry their own colors and should remain segment-owned.
    -- v1.02.063 keeps the full |H...|h...|h payload untouched for item/achievement/player/spell/quest links.
    if CS_HasChatHyperlink(text) or string.find(text, "|H", 1, true) then return text end
    local prefix, body = CS_SplitLeadingTimestampVisual(text)
    if prefix ~= "" and body and body ~= "" then
        body = CS_StripChatCodes(body)
        if body == "" then return text end
        return prefix .. hex .. body .. "|r"
    end
    -- Plain non-hyperlinked one-color lines can safely be wrapped as a whole.
    if not string.find(text, "|c", 1, true) then return hex .. text .. "|r" end
    local clean = CS_StripChatCodes(text)
    if clean == "" then return text end
    return hex .. clean .. "|r"
end

-- Color inside a player/item hyperlink belongs to that link. Only visible,
-- explicitly colored text outside links can establish native body markup.
function CS:GetCapturedBodyMarkupHex(text)
    local _, body = CS_SplitLeadingTimestampVisual(text)
    body = string.gsub(body, "|H.-|h.-|h", "")
    body = string.gsub(body, "|T.-|t", "")
    for digits, segment in string.gmatch(body, "|c(%x%x%x%x%x%x%x%x)([^|]*)") do
        local hex = "|cff" .. string.lower(string.sub(digits, 3))
        if tonumber(string.sub(digits, 1, 2), 16) > 0 and CS_Trim(segment) ~= "" and CS_IsSafeSourceHex(hex) then return hex end
    end
    return nil
end

function CS:ApplyCapturedBodyMarkup(record, captured, r, g, b, bodyHex)
    if type(record) ~= "table" or not bodyHex then return false end
    local prefix = CS_SplitLeadingTimestampVisual(record.text)
    local _, body = CS_SplitLeadingTimestampVisual(captured)
    -- Keep the source's segments and reset codes intact. The native AddMessage
    -- RGB remains the base color used after |r, independently of inline colors.
    record.text = prefix .. body
    record.nativeBodyMarkup = true
    record.nativeBaseRGB = { r = tonumber(r) or 1, g = tonumber(g) or 1, b = tonumber(b) or 1 }
    record.addMessageHex = bodyHex
    record.renderHex = bodyHex
    record.rgb = record.nativeBaseRGB
    record.rgbSource = "native-base-with-inline-body"
    record.colorDecision = "inline-body-segments"
    if CS_HasChatHyperlink(record.text) then record.linkGuard = true end
    if record._filteredCopy then
        local copy = record._filteredCopy
        copy.text = record.text; copy.nativeBodyMarkup = true
        copy.nativeBaseRGB = record.nativeBaseRGB; copy.addMessageHex = bodyHex
        copy.renderHex = bodyHex; copy.rgb = record.rgb
        copy.rgbSource = record.rgbSource; copy.colorDecision = record.colorDecision
    end
    return true
end

local CS_ColorCacheRings = setmetatable({}, { __mode = "k" })
local function CS_RememberColorCache(cache, key, value, limit)
    local ring = CS_ColorCacheRings[cache]
    if not ring then ring = { next = 1, entries = {} }; CS_ColorCacheRings[cache] = ring end
    local old = ring.entries[ring.next]
    if old and cache[old.key] == old.value then cache[old.key] = nil end
    cache[key] = value
    ring.entries[ring.next] = { key = key, value = value }
    ring.next = (ring.next % limit) + 1
end

local function CS_RememberBlizzardAddMessageColor(text, r, g, b)
    if not CS or not text or tostring(text) == "" then return end
    local clean = CS_NormalizeText(text)
    if clean == "" then return end
    local hex = nil
    local colored = tostring(text or "")
    -- Body color wins before RGB only when it is a real source color.
    -- White inline body wrappers are common defaults and must not suppress semantic yellow system lines.
    hex = CS:GetCapturedBodyMarkupHex(text)
    if hex and not CS_IsSafeSourceHex(hex) then hex = nil end
    if not hex and CS_IsUsableAddMessageRGB(r, g, b) then
        hex = CS_HexFromRGB(r, g, b)
    end
    if not hex then
        local inferred = CS_InferCapturedLineHex(text)
        if inferred then
            hex = inferred
        elseif string.find(colored, "|c", 1, true) and not CS_LineStartsWithTimestamp(colored) then
            local firstHex = string.match(colored, "|cff%x%x%x%x%x%x")
            if firstHex and CS_IsSafeSourceHex(firstHex) then hex = firstHex end
        end
    end
    if not hex then if CS.blizzardColorCache then CS.blizzardColorCache[clean] = nil end; return end
    -- Do not cache neutral gray as a semantic line color. That was the v1.02.058/059 regression path.
    if CS_IsNeutralGrayHex(hex) then return end
    CS.blizzardColorCache = CS.blizzardColorCache or {}
    CS_RememberColorCache(CS.blizzardColorCache, clean, { color = hex, time = GetTime and GetTime() or 0 }, 256)
end

local function CS_GetBlizzardAddMessageColor(text)
    if not CS or not CS.blizzardColorCache then return nil end
    local clean = CS_NormalizeText(text)
    if clean == "" then return nil end
    local item = CS.blizzardColorCache[clean]
    if not item then return nil end
    local now = GetTime and GetTime() or 0
    if now > 0 and item.time and now - item.time > 2 then
        CS.blizzardColorCache[clean] = nil
        return nil
    end
    return item.color
end

local function CS_GetChatTypeKey(event)
    local keys = {
        CHAT_MSG_SAY = "SAY", CHAT_MSG_YELL = "YELL", CHAT_MSG_EMOTE = "EMOTE", CHAT_MSG_TEXT_EMOTE = "TEXT_EMOTE",
        CHAT_MSG_GUILD = "GUILD", CHAT_MSG_OFFICER = "OFFICER", CHAT_MSG_PARTY = "PARTY", CHAT_MSG_PARTY_LEADER = "PARTY_LEADER",
        CHAT_MSG_RAID = "RAID", CHAT_MSG_RAID_LEADER = "RAID_LEADER", CHAT_MSG_RAID_WARNING = "RAID_WARNING", CHAT_MSG_BATTLEGROUND = "BATTLEGROUND", CHAT_MSG_BATTLEGROUND_LEADER = "BATTLEGROUND_LEADER",
        CHAT_MSG_WHISPER = "WHISPER", CHAT_MSG_WHISPER_INFORM = "WHISPER_INFORM", CHAT_MSG_CHANNEL = "CHANNEL",
        CHAT_MSG_SYSTEM = "SYSTEM", UI_INFO_MESSAGE = "SYSTEM", UI_ERROR_MESSAGE = "ERRORTEXT", CS_MIRROR = "CS_MIRROR",
        CHAT_MSG_LOOT = "LOOT", CHAT_MSG_MONEY = "MONEY", CHAT_MSG_SKILL = "SKILL", CHAT_MSG_CURRENCY = "CURRENCY",
        CHAT_MSG_OPENING = "OPENING", CHAT_MSG_TRADESKILLS = "TRADESKILLS", CHAT_MSG_PET_INFO = "PET_INFO", CHAT_MSG_TARGETICONS = "TARGETICONS",
        CHAT_MSG_COMBAT_XP_GAIN = "COMBAT_XP_GAIN", CHAT_MSG_COMBAT_HONOR_GAIN = "COMBAT_HONOR_GAIN", CHAT_MSG_COMBAT_FACTION_CHANGE = "COMBAT_FACTION_CHANGE",
        CHAT_MSG_MONSTER_SAY = "MONSTER_SAY", CHAT_MSG_MONSTER_YELL = "MONSTER_YELL", CHAT_MSG_MONSTER_EMOTE = "MONSTER_EMOTE", CHAT_MSG_MONSTER_WHISPER = "MONSTER_WHISPER",
        CHAT_MSG_RAID_BOSS_EMOTE = "RAID_BOSS_EMOTE", CHAT_MSG_RAID_BOSS_WHISPER = "RAID_BOSS_WHISPER", CHAT_MSG_BOSS_EMOTE = "RAID_BOSS_EMOTE", CHAT_MSG_BOSS_WHISPER = "RAID_BOSS_WHISPER",
        CHAT_MSG_BG_SYSTEM_HORDE = "BG_SYSTEM_HORDE", CHAT_MSG_BG_SYSTEM_ALLIANCE = "BG_SYSTEM_ALLIANCE", CHAT_MSG_BG_SYSTEM_NEUTRAL = "BG_SYSTEM_NEUTRAL",
        CHAT_MSG_ACHIEVEMENT = "ACHIEVEMENT", CHAT_MSG_GUILD_ACHIEVEMENT = "GUILD_ACHIEVEMENT", CHAT_MSG_GUILD_ITEM_LOOTED = "GUILD_ITEM_LOOTED",
    }
    return keys[event] or tostring(event or ""):gsub("^CHAT_MSG_", "")
end

local function CS_GetChatColor(event, fallback)
    if CS.ForgeChatColor then local color = CS:ForgeChatColor(event); if color then return color end end
    local key = CS_GetChatTypeKey(event)
    -- Some WotLK/private-server ChatTypeInfo entries can be absent or generic white.
    -- These are hard Blizzard-style semantic colors and must win over bad defaults.
    local forced = {
        SYSTEM = "|cffffff00", INFO = "|cffffff00", ERRORTEXT = "|cffff4040",
        TEXT_EMOTE = "|cffff8040", EMOTE = "|cffff8040",
        LOOT = "|cff00ff00", MONEY = "|cffffff00", SKILL = "|cff8080ff", CURRENCY = "|cff00ff00",
        OPENING = "|cff8080ff", TRADESKILLS = "|cff8080ff", PET_INFO = "|cff8080ff", TARGETICONS = "|cffffff00",
        COMBAT_XP_GAIN = "|cff8080ff", COMBAT_HONOR_GAIN = "|cffffff00", COMBAT_FACTION_CHANGE = "|cff8080ff",
        MONSTER_EMOTE = "|cffff8040", RAID_BOSS_EMOTE = "|cffff8040", BG_SYSTEM_NEUTRAL = "|cffffff00",
        BG_SYSTEM_HORDE = "|cffff2020", BG_SYSTEM_ALLIANCE = "|cff8080ff",
        ACHIEVEMENT = "|cffffff00", GUILD_ACHIEVEMENT = "|cffffff00", GUILD_ITEM_LOOTED = "|cff00ff00",
    }
    if forced[key] then return forced[key] end
    local info = ChatTypeInfo and ChatTypeInfo[key]
    if info and info.r and info.g and info.b then return CS_HexFromRGB(info.r, info.g, info.b) end
    local manual = {
        SAY = "|cffffffff", YELL = "|cffff4040", EMOTE = "|cffff8040", TEXT_EMOTE = "|cffff8040",
        GUILD = "|cff40ff40", OFFICER = "|cff40c060", PARTY = "|cffaaaaff", PARTY_LEADER = "|cffaaaaff",
        RAID = "|cffff7f00", RAID_LEADER = "|cffff7f00", RAID_WARNING = "|cffff2020", BATTLEGROUND = "|cffff7f00", BATTLEGROUND_LEADER = "|cffff7f00",
        WHISPER = "|cffff80ff", WHISPER_INFORM = "|cffff80ff", CHANNEL = "|cffb8b8ff",
        SYSTEM = "|cffffff00", CS_MIRROR = "|cffffffff", ERRORTEXT = "|cffff4040", LOOT = "|cff00ff00", MONEY = "|cffffff00", SKILL = "|cff8080ff", CURRENCY = "|cff00ff00",
        OPENING = "|cff8080ff", TRADESKILLS = "|cff8080ff", PET_INFO = "|cff8080ff", TARGETICONS = "|cffffff00",
        COMBAT_XP_GAIN = "|cff8080ff", COMBAT_HONOR_GAIN = "|cffffff00", COMBAT_FACTION_CHANGE = "|cff8080ff",
        MONSTER_SAY = "|cffffd000", MONSTER_YELL = "|cffff2020", MONSTER_EMOTE = "|cffff8040", MONSTER_WHISPER = "|cffff80ff",
        RAID_BOSS_EMOTE = "|cffff8040", RAID_BOSS_WHISPER = "|cffff80ff", BG_SYSTEM_HORDE = "|cffff2020", BG_SYSTEM_ALLIANCE = "|cff8080ff", BG_SYSTEM_NEUTRAL = "|cffffff00",
        ACHIEVEMENT = "|cffffff00", GUILD_ACHIEVEMENT = "|cffffff00", GUILD_ITEM_LOOTED = "|cff00ff00",
    }
    return manual[key] or fallback or "|cffffffff"
end

local function CS_BracketPair()
    local style = CS.frameDB and string.lower(tostring(CS.frameDB.bracketStyle or "square")) or "square"
    if style == "angle" or style == "angled" then return "<", ">" end
    if style == "paren" or style == "round" or style == "parentheses" then return "(", ")" end
    if style == "curly" or style == "brace" or style == "braces" then return "{", "}" end
    if style == "none" or style == "off" or style == "plain" then return "", "" end
    return "[", "]"
end

local function CS_LabelKey(display)
    display = string.lower(tostring(display or ""))
    display = string.gsub(display, "[%s_%-]+", "")
    local aliases = {
        raidwarning = "raidwarning", rw = "raidwarning",
        battleground = "battleground", bg = "battleground",
        wfrom = "wfrom", whisperfrom = "wfrom", from = "wfrom",
        wto = "wto", whisperto = "wto", to = "wto",
        say = "say", yell = "yell", emote = "emote", guild = "guild", officer = "officer",
        party = "party", raid = "raid", whisper = "whisper", system = "system", error = "error",
        loot = "loot", money = "money", skill = "skill", xp = "xp", honor = "honor", rep = "rep", channel = "channel",
    }
    return aliases[display] or display
end

local function CS_LabelText(display, channelName, channelNumber)
    display = tostring(display or "")
    local overrides = CS.frameDB and CS.frameDB.channelLabelOverrides
    if type(overrides) == "table" then
        local v = overrides[CS_LabelKey(display)]
        if v == nil and channelName then
            v = overrides[CS_LabelKey(channelName)] or overrides[CS_LabelKey(channelName:gsub("%s%-%s.*$", ""))]
        end
        if v ~= nil then return tostring(v) end
    end
    local mode = CS.frameDB and CS.frameDB.channelNameMode
    if mode == "number" and channelNumber then return channelNumber end
    if mode ~= "short" then return display end
    if CS.GetShortChannelLabel then return CS:GetShortChannelLabel(display) end
    local map = {
        ["Say"] = "S", ["Yell"] = "Y", ["Emote"] = "E", ["Guild"] = "G", ["Officer"] = "O",
        ["Party"] = "P", ["Raid"] = "R", ["Raid Warning"] = "RW", ["Battleground"] = "BG",
        ["Whisper"] = "W", ["W From"] = "W From", ["W To"] = "W To", ["To"] = "To",
        ["System"] = "Sys", ["Error"] = "Err", ["Loot"] = "Loot", ["Money"] = "Money", ["Skill"] = "Skill",
        ["XP"] = "XP", ["Honor"] = "Honor", ["Rep"] = "Rep", ["Channel"] = "Chan",
    }
    return map[display] or display
end

local function CS_TagText(display, channelName, channelNumber)
    display = CS_LabelText(display, channelName, channelNumber)
    if display == "" then return "" end
    if CS.frameDB and CS.frameDB.channelNameBrackets == false then return display end
    local left, right = CS_BracketPair()
    return left .. display .. right
end

local function CS_LinkDisplay(linkType, target, display, color, channelName, channelNumber)
    display = CS_TagText(display, channelName, channelNumber)
    if display == "" then return "" end
    if tostring(linkType or "") == "cschan" then
        local shown = display
        if CS_UseEventColors() then shown = tostring(color or "|cffffffff") .. display .. "|r" end
        return "|Hcschan:" .. tostring(target or "") .. "|h" .. shown .. "|h"
    end
    if not CS_UseEventColors() then return display end
    return tostring(color or "|cffffffff") .. "|H" .. tostring(linkType or "cs") .. ":" .. tostring(target or "") .. "|h" .. display .. "|h|r"
end

local function CS_ClassColorForClass(classToken)
    if not classToken or not RAID_CLASS_COLORS then return nil end
    local c = RAID_CLASS_COLORS[classToken]
    if c and c.r and c.g and c.b then return CS_HexFromRGB(c.r, c.g, c.b) end
    return nil
end

local function CS_CleanPlayerName(name)
    name = tostring(name or "")
    name = string.gsub(name, "%s+|cff999999<.->|r", "")
    name = string.gsub(name, "^%s+", "")
    name = string.gsub(name, "%s+$", "")
    return name
end

function CS:CacheAuthorClass(author, classToken)
    if type(classToken) ~= "string" then return end
    classToken = string.upper(classToken)
    if not RAID_CLASS_COLORS or not RAID_CLASS_COLORS[classToken] then return end
    local name = string.gsub(CS_CleanPlayerName(author), "%-.+", "")
    if name == "" or #name > 80 or string.find(name, "[|%c%s:]") then return end
    local key = string.lower(name)
    self.classCache = self.classCache or {}
    if self.classCache[key] then self.classCache[key] = classToken
    else CS_RememberColorCache(self.classCache, key, classToken, 2048) end
    return classToken
end

function CS:RememberAuthorGUID(author, guid)
    if type(guid) ~= "string" or guid == "" or type(GetPlayerInfoByGUID) ~= "function" then return end
    -- System/NPC messages may have no usable player GUID. A rejected lookup
    -- must not interrupt chat; extensions reuse this one successful result.
    local ok, localizedClass, englishClass, localizedRace, englishRace, sex, name, realm = pcall(GetPlayerInfoByGUID, guid)
    if not ok then return end
    self:CacheAuthorClass(author and author ~= "" and author or name, englishClass)
    return localizedClass, englishClass, localizedRace, englishRace, sex, name, realm
end

local function CS_PlayerLinkOpen(name)
    return "|Hplayer:" .. name .. ":0:CHATSMITHING:" .. name .. "|h"
end

local function CS_PlayerLink(name, displayName, color, context)
    local clean = CS_CleanPlayerName(name)
    if clean == "" then return tostring(displayName or "") end
    local shown = tostring(displayName or clean)
    local preview=context or CS.namePreviewContext
    if preview and CS.Forge.Lower(clean)~=preview.name then preview=nil end
    if CS.ForgePlayerDisplay then shown = CS:ForgePlayerDisplay(clean, shown, color, preview) end
    local bracketed = CS.frameDB and CS.frameDB.playerNameBrackets ~= false
    local left, right = CS_BracketPair()
    if CS.ForgePlayerBrackets then local l,r=CS:ForgePlayerBrackets(); if l then left,right=l,r end end
    if not bracketed then left, right = "", "" end
    local link = CS_PlayerLinkOpen(clean)
    if not CS_UseEventColors() then return link .. left .. CS_StripChatCodes(shown) .. right .. "|h" end
    local c = tostring(color or "|cffffffff")
    local visual
    if bracketed and (left ~= "" or right ~= "") then
        -- Prat-like default: brackets stay neutral, player name keeps class color.
        local bracketColor = "|cffffffff"
        if CS.frameDB and CS.frameDB.playerBracketColor == "class" then bracketColor = c
        elseif CS.frameDB and CS.frameDB.playerBracketColor == "custom" and CS.forge then bracketColor = "|cff" .. CS.Forge.Hex(CS.forge.names.bracketColor) end
        visual = bracketColor .. left .. "|r" .. c .. shown .. "|r" .. bracketColor .. right .. "|r"
    else
        visual = c .. shown .. "|r"
    end
    -- Keep the working WotLK-native player hyperlink shape.
    return link .. visual .. "|h"
end

function CS:FormatPlayerNameExample(context)
    local text=CS_PlayerLink("Examplemage","Examplemage","|cff69ccf0",context)
    return text:match("|Hplayer:[^|]+|h(.-)|h") or text
end

local function CS_BuildClassCache()
    CS.classCache = CS.classCache or {}
    CS.classCacheDirty = false
    CS.classCacheBuilt = true
    local function addUnit(unit)
        if UnitExists and UnitExists(unit) then
            local name = UnitName(unit)
            local _, classToken = UnitClass(unit)
            if name and classToken then CS:CacheAuthorClass(name, classToken) end
        end
    end
    addUnit("player"); addUnit("target"); addUnit("focus")
    for i = 1, 4 do addUnit("party" .. i) end
    for i = 1, 40 do addUnit("raid" .. i) end
    if GetNumGuildMembers and GetGuildRosterInfo then
        local total = GetNumGuildMembers() or 0
        for i = 1, total do
            local name, _, _, _, _, _, _, _, _, _, classToken = GetGuildRosterInfo(i)
            if name and classToken then
                name = string.gsub(name, "%-.+", "")
                CS:CacheAuthorClass(name, classToken)
            end
        end
    end
end

local function CS_GetNameColor(author, fallback)
    if CS.GetTabNameColor then local color=CS:GetTabNameColor(author); if color then return color end end
    if not CS.frameDB or CS.frameDB.nameColorMode == "white" then return "|cffffffff" end
    if CS.ForgeNameColor then local color = CS:ForgeNameColor(author); if color then return color end end
    author = tostring(author or "")
    if author == "" then return "|cffffffff" end
    local clean = CS_CleanPlayerName(author)
    clean = string.gsub(clean, "%-.+", "")
    if not CS.classCacheBuilt or CS.classCacheDirty then CS_BuildClassCache() end
    local classToken = CS.classCache and CS.classCache[string.lower(clean)]
    local unknown = CS.forge and CS.forge.names.unknownCommon and ("|cff"..CS.Forge.Hex(CS.forge.names.unknownColor))
    return CS_ClassColorForClass(classToken) or unknown or fallback or "|cffffffff"
end

function CS:FormatClientPlayerLink(name)
    return CS_PlayerLink(name,name,CS_GetNameColor(name))
end

-- Achievement event text already contains its actor. Apply the same player-name
-- presentation used by chat headers without touching achievement-link payloads
-- or matching an actor's name inside an achievement title.
local function CS_FormatAchievementActor(message, author, linked, baseColor)
    if author == "" then return message end
    local out, pos, replaced = {}, 1, false
    local activeColor = baseColor or ""
    local function plainRun(segment)
        if replaced then return segment end
        local first, last = string.find(segment, "[" .. author .. "]", 1, true)
        if not first then
            local start = 1
            while true do
                first, last = string.find(segment, author, start, true)
                if not first then break end
                local before, after = string.sub(segment, first - 1, first - 1), string.sub(segment, last + 1, last + 1)
                if (first == 1 or not string.find(before, "[%w_\128-\255]")) and not string.find(after, "[%w_\128-\255]") then break end
                start = last + 1
            end
        end
        if not first then return segment end
        local before = string.sub(segment, 1, first - 1)
        replaced = true
        return before .. linked .. activeColor .. string.sub(segment, last + 1)
    end
    local function plain(segment)
        -- Colors may immediately precede the actor. Parse their tokens instead
        -- of treating their hex digits as part of the player's visible name.
        local result, start = {}, 1
        while true do
            local first, last = string.find(segment, "|c%x%x%x%x%x%x%x%x", start)
            local resetFirst, resetLast = string.find(segment, "|r", start, true)
            if resetFirst and (not first or resetFirst < first) then first, last = resetFirst, resetLast end
            if not first then result[#result + 1] = plainRun(string.sub(segment, start)); break end
            result[#result + 1] = plainRun(string.sub(segment, start, first - 1))
            local token = string.sub(segment, first, last)
            result[#result + 1] = token
            activeColor = token == "|r" and (baseColor or "") or token
            start = last + 1
        end
        return table.concat(result)
    end
    while true do
        local first, last, payload = string.find(message, "|H([^|]+)|h.-|h", pos)
        if not first then out[#out + 1] = plain(string.sub(message, pos)); break end
        out[#out + 1] = plain(string.sub(message, pos, first - 1))
        if not replaced and string.lower(string.match(payload, "^player:([^:]+)") or "") == string.lower(author) then
            out[#out + 1] = linked .. activeColor; replaced = true
        else out[#out + 1] = string.sub(message, first, last) end
        pos = last + 1
    end
    return table.concat(out)
end

local function CS_FormatEvent(event, message, author, channelString, flags, guid, meta)
    local labels = {
        CHAT_MSG_SAY = "Say", CHAT_MSG_YELL = "Yell", CHAT_MSG_EMOTE = "Emote", CHAT_MSG_TEXT_EMOTE = "Emote",
        CHAT_MSG_GUILD = "Guild", CHAT_MSG_OFFICER = "Officer", CHAT_MSG_PARTY = "Party", CHAT_MSG_PARTY_LEADER = "Party",
        CHAT_MSG_RAID = "Raid", CHAT_MSG_RAID_LEADER = "Raid", CHAT_MSG_RAID_WARNING = "Raid Warning", CHAT_MSG_BATTLEGROUND = "Battleground", CHAT_MSG_BATTLEGROUND_LEADER = "Battleground",
        CHAT_MSG_WHISPER = "Whisper", CHAT_MSG_WHISPER_INFORM = "To", CHAT_MSG_CHANNEL = "Channel",
        CHAT_MSG_SYSTEM = "System", UI_INFO_MESSAGE = "System", UI_ERROR_MESSAGE = "Error", CS_MIRROR = "", CHAT_MSG_LOOT = "Loot", CHAT_MSG_MONEY = "Money", CHAT_MSG_SKILL = "Skill", CHAT_MSG_CURRENCY = "Currency",
        CHAT_MSG_OPENING = "Opening", CHAT_MSG_TRADESKILLS = "Tradeskill", CHAT_MSG_PET_INFO = "Pet", CHAT_MSG_TARGETICONS = "Icon",
        CHAT_MSG_COMBAT_XP_GAIN = "XP", CHAT_MSG_COMBAT_HONOR_GAIN = "Honor", CHAT_MSG_COMBAT_FACTION_CHANGE = "Rep",
        CHAT_MSG_MONSTER_SAY = "NPC", CHAT_MSG_MONSTER_YELL = "NPC", CHAT_MSG_MONSTER_EMOTE = "Emote", CHAT_MSG_MONSTER_WHISPER = "NPC",
        CHAT_MSG_RAID_BOSS_EMOTE = "Boss", CHAT_MSG_RAID_BOSS_WHISPER = "Boss", CHAT_MSG_BOSS_EMOTE = "Boss", CHAT_MSG_BOSS_WHISPER = "Boss",
        CHAT_MSG_BG_SYSTEM_HORDE = "BG", CHAT_MSG_BG_SYSTEM_ALLIANCE = "BG", CHAT_MSG_BG_SYSTEM_NEUTRAL = "BG",
        CHAT_MSG_ACHIEVEMENT = "Achievement", CHAT_MSG_GUILD_ACHIEVEMENT = "Achievement", CHAT_MSG_GUILD_ITEM_LOOTED = "Loot",
    }
    local label = labels[event] or event
    local prefix = meta and meta.timestampPrefix or CS_TimestampPrefix()
    local msg = tostring(message or "")
    local who = tostring(author or "")
    local mode = CS_GetColorMode()
    local full = mode == "full"
    local plain = mode == "plain"
    local metaHex = meta and (meta.addMessageHex or meta.renderHex) or nil
    -- Native metadata is reconciled to this occurrence after capture. A cache
    -- keyed only by text can belong to a different speaker/event/earlier repeat.
    local color = metaHex or (event == "CS_MIRROR" and CS_GetBlizzardAddMessageColor(msg)) or CS_GetChatColor(event)
    if CS.ForgeChatColor then color = CS:ForgeChatColor(event, channelString) or color end
    local bodyColor = (mode == "plain") and "|cffffffff" or color
    if event ~= "CS_MIRROR" and not plain and CS_HasChatHyperlink(msg) then
        -- A link reset resumes the message's base color, never the link's tint.
        msg = string.gsub(msg, "(|H.-|h.-|h)|r", function(link) return link .. "|r" .. bodyColor end)
    end
    if not (meta and CS:CacheAuthorClass(who, meta.authorClass)) and CS.RememberAuthorGUID then CS:RememberAuthorGUID(who, guid) end
    -- Class-color names where WotLK exposes class data; unknown names stay white.
    local nameColor = CS_GetNameColor(who)
    local flagText = ""
    flags = tostring(flags or "")
    if flags == "AFK" then flagText = " |cff999999<AFK>|r" end
    if flags == "DND" then flagText = " |cff999999<DND>|r" end
    local linkedWho = CS_PlayerLink(who, who, nameColor) .. flagText
    local plainWho = who .. flagText
    if plain and who ~= "" then
        local clean = CS_CleanPlayerName(who)
        if clean ~= "" then plainWho = CS_PlayerLinkOpen(clean) .. who .. "|h" .. flagText end
    end
    if CS_IsAchievementEvent(event) then
        -- Keep the known event's yellow body even if a title contains an emote
        -- word. Explicit/native colors still enter through the normal metadata.
        local actor = CS_PlayerLink(who, who, CS_GetNameColor(who, color))
        local body = CS_FormatAchievementActor(msg, who, actor, plain and "" or color)
        if plain then return prefix .. body end
        return prefix .. color .. body .. "|r"
    end
    if CS.FormatClientSpecialEvent then
        local special = CS:FormatClientSpecialEvent(event,msg,who,meta,plain and "" or color)
        if special ~= nil then return prefix .. special end
    end

    if event == "CS_MIRROR" then
        local cachedMirrorColor = (meta and (meta.addMessageHex or meta.renderHex)) or CS_GetBlizzardAddMessageColor(msg)
        local mirrorColor = cachedMirrorColor or CS_InferCapturedLineHex(msg) or color
        if CS_LineStartsWithTimestamp(msg) then
            if plain then return msg end
            local timestampBody = CS_ColorizeTimestampBodyIfPlain(msg, mirrorColor)
            if timestampBody then return timestampBody end
            if string.find(msg, "|c", 1, true) then
                local unsafeBodyHex = CS_ExtractBodyHex(msg)
                local semanticStamped = CS_InferCapturedLineHex(msg)
                if semanticStamped and unsafeBodyHex and not CS_IsSafeSourceHex(unsafeBodyHex) and not string.find(msg, "|H", 1, true) then
                    local recolored = CS_SemanticColorizeLine(msg, semanticStamped)
                    if recolored then return recolored end
                end
                return msg
            end
            local colored = CS_SemanticColorizeLine(msg, mirrorColor)
            return colored or (mirrorColor .. msg .. "|r")
        end
        local semantic = CS_InferCapturedLineHex(msg)
        if string.find(msg, "|c", 1, true) then
            local unsafeBodyHex = CS_ExtractBodyHex(msg)
            if semantic and unsafeBodyHex and not CS_IsSafeSourceHex(unsafeBodyHex) and not string.find(msg, "|H", 1, true) then
                local recolored = CS_SemanticColorizeLine(msg, semantic)
                if recolored then return prefix .. recolored end
            end
            return prefix .. msg
        end
        if semantic then
            local colored = CS_SemanticColorizeLine(msg, semantic)
            if colored then return prefix .. colored end
        end
        return prefix .. (plain and msg or mirrorColor .. msg .. "|r")
    end
    if event == "CHAT_MSG_TEXT_EMOTE" or event == "CHAT_MSG_MONSTER_EMOTE" or event == "CHAT_MSG_RAID_BOSS_EMOTE" or event == "CHAT_MSG_BOSS_EMOTE" then
        if plain then return prefix .. msg end
        return prefix .. color .. msg .. "|r"
    end
    if event == "CHAT_MSG_EMOTE" then
        local emsg = msg
        if who ~= "" then emsg = linkedWho .. " " .. color .. msg end
        if plain then return prefix .. (who ~= "" and (plainWho .. " " .. msg) or msg) end
        return prefix .. color .. emsg .. "|r"
    end
    if event == "CHAT_MSG_SYSTEM" or event == "UI_INFO_MESSAGE" or event == "UI_ERROR_MESSAGE" then
        if plain then return prefix .. msg end
        return prefix .. color .. msg .. "|r"
    end
    if event == "CHAT_MSG_LOOT" or event == "CHAT_MSG_MONEY" or event == "CHAT_MSG_SKILL" or event == "CHAT_MSG_CURRENCY" or event == "CHAT_MSG_OPENING" or event == "CHAT_MSG_TRADESKILLS" or event == "CHAT_MSG_PET_INFO" or event == "CHAT_MSG_TARGETICONS" or event == "CHAT_MSG_GUILD_ITEM_LOOTED" or event == "CHAT_MSG_COMBAT_XP_GAIN" or event == "CHAT_MSG_COMBAT_HONOR_GAIN" or event == "CHAT_MSG_COMBAT_FACTION_CHANGE" or event == "CHAT_MSG_BG_SYSTEM_HORDE" or event == "CHAT_MSG_BG_SYSTEM_ALLIANCE" or event == "CHAT_MSG_BG_SYSTEM_NEUTRAL" or event == "CHAT_MSG_ACHIEVEMENT" or event == "CHAT_MSG_GUILD_ACHIEVEMENT" then
        if plain then return prefix .. msg end
        return prefix .. color .. msg .. "|r"
    end
    local channelGap = CS.ForgeChannelGap and CS:ForgeChannelGap() or " "
    local playerColon = CS.ForgePlayerColon and CS:ForgePlayerColon() or ":"
    if event == "CHAT_MSG_CHANNEL" then
        local rawChannel = tostring(channelString or "Channel")
        local channelId, name = string.match(rawChannel, "^(%d+)%.%s*(.+)$")
        name = name or rawChannel
        local id = tonumber(meta and meta.clientArgs and meta.clientArgs[8])
        if not channelId and id and id > 0 then channelId = tostring(id) end
        local channel = name
        if CS.forge and CS.forge.formats.showChannelNumber and channelId then channel = channelId .. ". " .. name end
        local target = channelId and ("CHANNEL:" .. tostring(channelId)) or "CHANNEL"
        local tag = CS_LinkDisplay("cschan", target, channel, color, name, channelId)
        if who == "" then
            local header = tag == "" and "" or tag .. " "
            local paint = metaHex or string.match(msg, "^|cff%x%x%x%x%x%x") or bodyColor
            return prefix .. header .. (plain and msg or paint .. msg .. "|r")
        end
        if plain then return prefix .. tag .. channelGap .. plainWho .. playerColon .. " " .. msg end
        if full then return prefix .. tag .. channelGap .. linkedWho .. playerColon .. " " .. bodyColor .. msg .. "|r" end
        return prefix .. tag .. channelGap .. linkedWho .. playerColon .. "|r " .. bodyColor .. msg .. "|r"
    end
    if event == "CHAT_MSG_WHISPER" then
        if CS.frameDB and CS.frameDB.whisperPratFormat then
            local tag = plain and CS_TagText("W From") or color .. CS_TagText("W From") .. "|r"
            return prefix .. tag .. channelGap .. linkedWho .. playerColon .. " " .. bodyColor .. msg .. "|r"
        end
        if plain then return prefix .. "From " .. plainWho .. playerColon .. " " .. msg end
        return prefix .. color .. "From " .. linkedWho .. playerColon .. " " .. msg .. "|r"
    end
    if event == "CHAT_MSG_WHISPER_INFORM" then
        if CS.frameDB and CS.frameDB.whisperPratFormat then
            local tag = plain and CS_TagText("W To") or color .. CS_TagText("W To") .. "|r"
            return prefix .. tag .. channelGap .. linkedWho .. playerColon .. " " .. bodyColor .. msg .. "|r"
        end
        if plain then return prefix .. "To " .. plainWho .. playerColon .. " " .. msg end
        return prefix .. color .. "To " .. linkedWho .. playerColon .. " " .. msg .. "|r"
    end

    local target = nil
    if event == "CHAT_MSG_SAY" then target = "SAY" end
    if event == "CHAT_MSG_YELL" then target = "YELL" end
    if event == "CHAT_MSG_GUILD" then target = "GUILD" end
    if event == "CHAT_MSG_OFFICER" then target = "OFFICER" end
    if event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_PARTY_LEADER" then target = "PARTY" end
    if event == "CHAT_MSG_RAID" or event == "CHAT_MSG_RAID_LEADER" then target = "RAID" end
    if event == "CHAT_MSG_RAID_WARNING" then target = "RAID_WARNING" end
    if event == "CHAT_MSG_BATTLEGROUND" or event == "CHAT_MSG_BATTLEGROUND_LEADER" then target = "BATTLEGROUND" end
    local tag = plain and CS_TagText(label) or color .. CS_TagText(label) .. "|r"

    if who ~= "" then
        if plain then return prefix .. CS_TagText(label) .. channelGap .. plainWho .. playerColon .. " " .. msg end
        if full then return prefix .. color .. CS_TagText(label) .. "|r" .. channelGap .. linkedWho .. playerColon .. " " .. bodyColor .. msg .. "|r" end
        return prefix .. tag .. channelGap .. linkedWho .. playerColon .. "|r " .. bodyColor .. msg .. "|r"
    end
    if plain then return prefix .. CS_TagText(label) .. " " .. msg end
    if full then return prefix .. color .. CS_TagText(label) .. " " .. msg .. "|r" end
    return prefix .. tag .. " " .. bodyColor .. msg .. "|r"
end

function CS:RememberLineRenderColor(line, hex)
    if not line or not hex or not CS_UseEventColors() then return end
    local r, g, b = CS_HexToRGB(hex)
    if not r then return end
    self.renderColorByLine = self.renderColorByLine or {}
    local key = CS_NormalizeText(line)
    if key ~= "" then CS_RememberColorCache(self.renderColorByLine, key, { r = r, g = g, b = b, time = GetTime and GetTime() or 0 }, 1024) end
end

function CS:RememberColorDebug(kind, text, meta)
    if not self.frameDB or self.frameDB.colorDebug ~= true then return end
    local debugClean = CS_StripChatCodes(tostring(text or ""))
    -- Never let diagnostics diagnose themselves. That made /cs colordebug last flood both chat frames.
    if string.find(debugClean, "ChatSmithing debug:", 1, true)
        or string.find(debugClean, "ChatSmithing: color debug", 1, true)
        or string.find(debugClean, "ChatSmithing: [", 1, true)
        or (string.find(debugClean, " event=", 1, true) and string.find(debugClean, " source=", 1, true) and string.find(debugClean, "rgb=", 1, true))
    then return end
    meta = meta or {}
    self.colorDebugLog = self.colorDebugLog or {}
    local entry = {
        time = GetTime and GetTime() or 0,
        kind = tostring(kind or "unknown"),
        event = meta.event,
        source = meta.source,
        hex = meta.hex or meta.addMessageHex or meta.renderHex,
        rgb = CS_RGBDebugString(meta.rgb, meta.r, meta.g, meta.b),
        decision = meta.decision or meta.colorDecision or CS_DebugColorSourceLabel(meta.source, meta.note),
        note = meta.note,
        text = CS_ShortDebugText(text),
    }
    table.insert(self.colorDebugLog, entry)
    local max = tonumber(self.frameDB.colorDebugCount or 40) or 40
    if max < 10 then max = 10 elseif max > 200 then max = 200 end
    while table.getn(self.colorDebugLog) > max do table.remove(self.colorDebugLog, 1) end
end

function CS:ColorDebugLine(entry)
    if not entry then return "" end
    local t = entry.time and string.format("%.1f", tonumber(entry.time) or 0) or "0"
    local msg = "[" .. t .. "] " .. tostring(entry.kind or "?")
    if entry.event then msg = msg .. " event=" .. tostring(entry.event) end
    if entry.source then msg = msg .. " source=" .. tostring(entry.source) end
    if entry.hex then msg = msg .. " hex=" .. tostring(entry.hex) end
    if entry.rgb then msg = msg .. " rgb=" .. tostring(entry.rgb) end
    if entry.decision then msg = msg .. " decision=" .. tostring(entry.decision) end
    if entry.note then msg = msg .. " note=" .. tostring(entry.note) end
    if entry.text and entry.text ~= "" then msg = msg .. " :: " .. tostring(entry.text) end
    return msg
end

function CS:PrintColorDebug(count)
    count = tonumber(count) or 10
    if count < 1 then count = 1 elseif count > 30 then count = 30 end
    self.colorDebugLog = self.colorDebugLog or {}
    local total = table.getn(self.colorDebugLog)
    self:DiagnosticPrint("color debug: " .. tostring(self.frameDB and self.frameDB.colorDebug == true) .. " entries=" .. tostring(total))
    local start = total - count + 1
    if start < 1 then start = 1 end
    for i = start, total do
        self:DiagnosticPrint(self:ColorDebugLine(self.colorDebugLog[i]))
    end
end

function CS:PrintLastMessageRecord(selector)
    local tab = self.frameDB and self.frameDB.activeTab
    local list = self.messages and self.messages[tab]
    local emoteOnly = string.lower(CS_Trim(selector or "")) == "emote"
    if not list or table.getn(list) == 0 then self:DiagnosticPrint(emoteOnly and "last record: no retained player emote in this tab" or "last record: none"); return end
    local item
    for i = table.getn(list), 1, -1 do
        local candidate = list[i]
        if (type(candidate) ~= "table" or not candidate.diagnostic) and
            (not emoteOnly or type(candidate) == "table" and (candidate.event == "CHAT_MSG_TEXT_EMOTE" or candidate.event == "CHAT_MSG_EMOTE")) then item = candidate; break end
    end
    if not item then self:DiagnosticPrint(emoteOnly and "last record: no retained player emote in this tab" or "last record: none"); return end
    if type(item) ~= "table" then
        self:DiagnosticPrint("last record: legacy string :: " .. CS_ShortDebugText(item))
        return
    end
    local msg = "last record: source=" .. tostring(item.source) .. " event=" .. tostring(item.event) .. " rgbSource=" .. tostring(item.rgbSource) .. " addHex=" .. tostring(item.addMessageHex) .. " renderHex=" .. tostring(item.renderHex)
    if item.rgb then msg = msg .. " rgb=" .. CS_RGBDebugString(item.rgb) end
    if item.colorDecision then msg = msg .. " decision=" .. tostring(item.colorDecision) end
    if item.linkGuard then msg = msg .. " linkGuard=true" end
    local r, g, b = self:GetLineRenderRGB(item)
    msg = msg .. " displayRGB=" .. CS_RGBDebugString(nil, r, g, b) .. " nativeMarkup=" .. tostring(item.nativeBodyMarkup == true)
    if item.nativeBaseRGB then msg = msg .. " nativeBase=" .. CS_RGBDebugString(item.nativeBaseRGB) end
    self:DiagnosticPrint(msg)
    self:DiagnosticPrint("last text: " .. string.sub(string.gsub(tostring(item.text), "[\r\n]", " "), 1, 800))
end

function CS:CreateMessageRecord(text, meta)
    meta = meta or {}
    local record = {
        text = tostring(text or ""),
        event = meta.event,
        source = meta.source or "event",
        rawText = meta.rawText,
        author = meta.author,
        channelString = meta.channelString,
        flags = meta.flags,
        guid = meta.guid,
        authorClass = type(meta.authorClass)=="string" and RAID_CLASS_COLORS and RAID_CLASS_COLORS[meta.authorClass] and meta.authorClass or nil,
        addMessageHex = meta.addMessageHex,
        renderHex = meta.renderHex,
        colorDecision = meta.colorDecision or meta.decision,
        createdAt = GetTime and GetTime() or 0,
    }
    if CS_HasChatHyperlink(record.text) then record.linkGuard = true end
    if meta.rgb then
        record.rgb = meta.rgb
        record.rgbSource = meta.rgbSource or "addmessage"
        record.colorDecision = record.colorDecision or CS_DebugColorSourceLabel(record.rgbSource, meta.note)
    elseif meta.r and meta.g and meta.b and CS_IsUsableAddMessageRGB(meta.r, meta.g, meta.b) then
        record.rgb = { r = tonumber(meta.r), g = tonumber(meta.g), b = tonumber(meta.b) }
        record.rgbSource = meta.rgbSource or "addmessage"
        record.colorDecision = record.colorDecision or CS_DebugColorSourceLabel(record.rgbSource, meta.note)
    elseif record.addMessageHex then
        record.rgb = CS_RGBFromHexRecord(record.addMessageHex)
        record.rgbSource = meta.rgbSource or "addmessageHex"
        record.colorDecision = record.colorDecision or CS_DebugColorSourceLabel(record.rgbSource, meta.note)
    elseif record.renderHex then
        record.rgb = CS_RGBFromHexRecord(record.renderHex)
        record.rgbSource = meta.rgbSource or "eventHex"
        record.colorDecision = record.colorDecision or CS_DebugColorSourceLabel(record.rgbSource, meta.note)
    end
    self.messageSerial = (self.messageSerial or 0) + 1
    record.messageId = self.messageSerial
    self.recentColorRecords = self.recentColorRecords or {}
    table.insert(self.recentColorRecords, record)
    while table.getn(self.recentColorRecords) > 128 do
        local expired=table.remove(self.recentColorRecords, 1)
        expired._mirrorRawSource=nil; expired._mirrorRawKey=nil; expired._mirrorTextSource=nil; expired._mirrorTextKey=nil
    end
    self:RememberColorDebug("record", record.text, { event = record.event, source = record.source, addMessageHex = record.addMessageHex, renderHex = record.renderHex, rgb = record.rgb, note = record.rgbSource, decision = record.colorDecision })
    return record
end

-- URL presentation belongs to ChatSmithing; native/Prat markup is optional input.
-- Apply at render time so the independent setting also affects retained history.
function CS:FormatURLLinks(text)
    text = tostring(text or "")
    local enabled = not self.frameDB or self.frameDB.clickableURLs ~= false
    local out, pos, color = {}, 1, ""
    local function trackColors(segment)
        local p = 1
        while true do
            local a, b, code = string.find(segment, "|([cr])", p)
            if not a then break end
            if code == "r" then color = ""
            elseif string.find(string.sub(segment, b + 1, b + 8), "^%x%x%x%x%x%x%x%x$") then color = string.sub(segment, a, b + 8) end
            p = b + 1
        end
    end
    local function plain(segment)
        if not enabled then return segment end
        local result, start = {}, 1
        while true do
            local a, b = string.find(segment, "[hH][tT][tT][pP][sS]?://[^%s<>|]+", start)
            local wa, wb = string.find(segment, "[wW][wW][wW]%.[^%s<>|]+", start)
            if wa and (not a or wa < a) then a, b = wa, wb end
            if not a then
                local tail = string.sub(segment, start); trackColors(tail); table.insert(result, tail); break
            end
            local prefix = string.sub(segment, start, a - 1)
            trackColors(prefix); table.insert(result, prefix)
            local url, suffix = string.sub(segment, a, b), ""
            while string.find(url, "[.,;:!?%\"']$") do suffix = string.sub(url, -1) .. suffix; url = string.sub(url, 1, -2) end
            for _, pair in ipairs({ {"[", "]"}, {"(", ")"}, {"{", "}"} }) do
                local function count(needle)
                    local n, p = 0, 1
                    while true do local at = string.find(url, needle, p, true); if not at then return n end; n = n + 1; p = at + 1 end
                end
                while string.sub(url, -1) == pair[2] and count(pair[2]) > count(pair[1]) do
                    suffix = pair[2] .. suffix; url = string.sub(url, 1, -2)
                end
            end
            local visiblePrefix = string.gsub(prefix, "|c%x%x%x%x%x%x%x%x", "")
            visiblePrefix = string.gsub(visiblePrefix, "|r", "")
            local before = string.sub(visiblePrefix, -1)
            if url == "" or string.find(before, "[%w_/@]") then
                table.insert(result, string.sub(segment, a, b))
            else
                local label = url
                if not (before == "[" and string.sub(suffix, 1, 1) == "]") then label = "[" .. url .. "]" end
                table.insert(result, "|cff8080ff|Hcsurl:" .. url .. "|h" .. label .. "|h|r" .. color .. suffix)
            end
            start = b + 1
        end
        return table.concat(result)
    end
    while true do
        -- Treat hyperlinks and textures as opaque; URL-looking text in them is not another URL.
        local a, b, payload, label = string.find(text, "|H([^|]+)|h(.-)|h", pos)
        local ta, tb = string.find(text, "|T.-|t", pos)
        if ta and (not a or ta < a) then a, b, payload = ta, tb, nil end
        if not a then table.insert(out, plain(string.sub(text, pos))); break end
        table.insert(out, plain(string.sub(text, pos, a - 1)))
        if payload and (string.find(payload, "^url:") or string.find(payload, "^csurl:")) then
            local url = string.gsub(payload, "^c?s?url:", "")
            if enabled then table.insert(out, "|Hcsurl:" .. url .. "|h" .. label .. "|h")
            else table.insert(out, label) end
        else table.insert(out, string.sub(text, a, b)) end
        pos = b + 1
    end
    return table.concat(out)
end

function CS:FormatRecordForDisplay(record)
    if type(record) ~= "table" or not self.forge or record.source == "addmessage" or record.rewritten then return CS_MessageText(record) end
    if CS_IsAchievementEvent(record.event) and record.nativeBodyMarkup then return CS_MessageText(record) end
    if not self.tabPaintContext and (not self.IsForgeReformatEvent or not self:IsForgeReformatEvent(record.event)) then return CS_MessageText(record) end
    if record._displayRevision == self.formatRevision and record._displaySource == record.text then return record._displayText end
    local raw=record.rawText
    if tostring(record.event):match("MONSTER") or tostring(record.event):match("BOSS") then raw=self:NormalizeClientMessage(record.event,raw,record.author,{}) end
    local text=CS_FormatEvent(record.event,raw,record.author,record.channelString,record.flags,record.guid,
        {renderHex=record.renderHex,addMessageHex=record.addMessageHex,clientArgs=record.clientArgs,language=record.language,authorClass=record.authorClass})
    local prefix=CS_SplitLeadingTimestampVisual(record.text)
    local _,body=CS_SplitLeadingTimestampVisual(text)
    text=prefix..body
    local copy={text=text,event=record.event,rawText=record.rawText}
    self:MergeCapturedURLLinks(copy,record.text); text=copy.text
    record._displayRevision=self.formatRevision; record._displaySource=record.text; record._displayText=text
    return text
end

function CS:SetClickableURLs(enabled)
    if not self.frameDB then return end
    self.frameDB.clickableURLs = enabled and true or false
    if not enabled and self.urlCopyFrame then self.urlCopyFrame:Hide() end
    self:RefreshMessages()
    self:RefreshControlCenter()
    self:Print(enabled and "clickable web links enabled." or "clickable web links disabled.")
end

function CS:ShowURLCopy(url)
    url = tostring(url or "")
    if url == "" or string.find(url, "[|\r\n]") then return end
    if not self.urlCopyFrame then
        local f = CreateFrame("Frame", "ChatSmithing_URLCopy", UIParent)
        self.urlCopyFrame = f; f._csChromeScope="settings"
        self:RegisterEscapeMenu(f)
        f:SetWidth(520); f:SetHeight(132); f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        f:SetFrameStrata("DIALOG"); f:EnableMouse(true); f:SetClampedToScreen(true)
        self:ApplyBackdrop(f, {0.025, 0.025, 0.035, 0.98}, {0.72, 0.58, 0.32, 1})
        f.title = self:CreateLabel(f, "Copy web link", 16, -14, 450, "LEFT")
        f.help = self:CreateLabel(f, "Press Ctrl+C to copy. Press Escape or Enter to close.", 16, -40, 490, "LEFT")
        local edit = self:CreateEditBox(f, 488, 26); f.edit = edit
        edit:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -68)
        edit:SetMaxLetters(0)
        edit:SetScript("OnEscapePressed", function() f:Hide() end)
        edit:SetScript("OnEnterPressed", function() f:Hide() end)
        f:SetScript("OnHide", function() edit:ClearFocus() end)
        local close = self:CreateButton(f, "X", 24, 22); f.close = close
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
        close:SetScript("OnClick", function() f:Hide() end)
    end
    local f = self.urlCopyFrame
    local theme = self.GetForgeUITheme and self:GetForgeUITheme() or self:GetTheme()
    self:ApplyBackdrop(f,theme.bg,theme.activeBorder or theme.border)
    self:ApplyBackdrop(f.edit,theme.input,theme.border)
    local accent = theme.activeBorder or {0.45,0.8,1}
    self:SetChromeText(f.title,"title",f); self:SetChromeText(f.help,"muted",f)
    if self.ForgeStyleButton then self:ForgeStyleButton(f.close) end
    f.edit:SetText(url); f:Show(); f.edit:SetFocus(); f.edit:HighlightText()
end

function CS:GetRenderableLine(line)
    if type(line) == "table" and line.diagnostic then return line.text end
    local text = self:FormatURLLinks(self.FormatRecordForDisplay and self:FormatRecordForDisplay(line) or CS_MessageText(line))
    if not CS_UseEventColors() then return text end
    -- Final render should not repaint arbitrary stored lines yellow.
    -- Only apply conservative fallback when there is no inline color and the line looks like a plain text emote.
    if type(line) ~= "table" and not string.find(text, "|c", 1, true) then
        local inferred = CS_InferCapturedLineHex(text)
        if inferred == "|cffff8040" then
            local colored = CS_SemanticColorizeLine(text, inferred)
            if colored then return colored end
        end
    end
    return text
end

function CS:PrepareChatPlayerLinks(text, record)
    if not text:find("|Hplayer:", 1, true) then return text end
    local sender = type(record) == "table" and record.messageId and CS_CleanPlayerName(record.author)
    return (text:gsub("()(|Hplayer:[^|]+|h)(.-)|h", function(start, open, label)
        local preceding = start - 1
        while preceding > 0 and text:sub(preceding, preceding) == "|" do preceding = preceding - 1 end
        if (start - 1 - preceding) % 2 == 1 then return open .. label .. "|h" end
        if sender and open:match("^|Hplayer:([^:|]+)") == sender then
            open = open:sub(1, -3) .. ":csmsg:" .. record.messageId .. "|h"
            sender = nil
        end
        if not label:find("|", 1, true) then return open .. label .. "|h" end
        local out, pos = {}, 1
        local function addText(last)
            local run = label:sub(pos, last)
            if run:match("%S") then run = open .. run .. "|h" end
            out[#out + 1] = run
        end
        while pos <= #label do
            local a = label:find("|", pos, true)
            if not a then break end
            local token = label:sub(a, a + 1)
            local last
            if token == "|T" then
                local close = label:find("|t", a + 2, true)
                if close then last = close + 1 end
            elseif token == "|r" then last = a + 1
            elseif label:sub(a, a + 9):match("^|c%x%x%x%x%x%x%x%x$") then last = a + 9 end
            if not last then return open .. label .. "|h" end
            addText(a - 1)
            -- Give the icon and each colored text run separate click regions.
            local markup = label:sub(a, last)
            out[#out + 1] = token == "|T" and open .. markup .. "|h" or markup
            pos = last + 1
        end
        addText(#label)
        return table.concat(out)
    end))
end

function CS:PaintChatMessage(chat, record, line, r, g, b)
    if type(record) ~= "table" or not record.diagnostic then line = self:PrepareChatPlayerLinks(line, record) end
    chat:AddMessage(line, r or 1, g or 1, b or 1)
end

function CS:GetLineRenderRGB(line)
    if not CS_UseEventColors() then return 1, 1, 1 end
    if type(line) == "table" and line.diagnostic and line.rgb then return line.rgb.r, line.rgb.g, line.rgb.b end
    if type(line) == "table" and line.nativeBodyMarkup and line.nativeBaseRGB then
        local base = line.nativeBaseRGB
        return base.r, base.g, base.b
    end
    -- A colored actor can finish with |r inside an otherwise ordinary emote.
    -- Restore the message's base at that reset, not the frame's default white.
    -- Captured native segments above retain their explicitly supplied base.
    if type(line) == "table" and (line.event == "CHAT_MSG_TEXT_EMOTE" or line.event == "CHAT_MSG_EMOTE") then
        local explicit = self.ForgeChatColor and self:ForgeChatColor(line.event, line.channelString)
        local hex = explicit or line.nativeRGBHex or CS_GetChatColor(line.event)
        local r, g, b = CS_HexToRGB(hex)
        if r then return r, g, b end
    end
    local text = CS_MessageText(line)
    -- Inline markup owns its own colors. Never use the first inline color as the whole-line RGB.
    if string.find(text, "|c", 1, true) then return 1, 1, 1 end
    if type(line) == "table" then
        if line.rgb then return line.rgb.r or 1, line.rgb.g or 1, line.rgb.b or 1 end
        if line.renderHex then
            local r, g, b = CS_HexToRGB(line.renderHex)
            if r then return r, g, b end
        end
    end
    if type(line) == "table" then return 1, 1, 1 end
    self.renderColorByLine = self.renderColorByLine or {}
    local key = CS_NormalizeText(text)
    local item = key ~= "" and self.renderColorByLine[key] or nil
    if item and (GetTime and GetTime() or 0) - (item.time or 0) <= 30 then return item.r or 1, item.g or 1, item.b or 1 end
    local hex = CS_InferCapturedLineHex(text)
    if hex == "|cffff8040" then
        local r, g, b = CS_HexToRGB(hex)
        if r then return r, g, b end
    end
    return 1, 1, 1
end

function CS:AppendDiagnosticLine(text, r, g, b)
    local chat = self.mainWindow and self.mainWindow.chat
    if not chat then return end
    self.messageSerial = (self.messageSerial or 0) + 1
    local record = {text=text, event="CS_DIAGNOSTIC", source="diagnostic", diagnostic=true,
        messageId=self.messageSerial, createdAt=GetTime and GetTime() or 0,
        rgb={r=r,g=g,b=b}, rgbSource="diagnostic"}
    local tab = self.frameDB and self.frameDB.activeTab
    if self.IsEvolutionCombatPane and self:IsEvolutionCombatPane("main") then
        self.combatDiagnosticLines = self.combatDiagnosticLines or {}
        self.combatDiagnosticLines[#self.combatDiagnosticLines + 1] = {tab=tab,record=record}
        while #self.combatDiagnosticLines > 40 do table.remove(self.combatDiagnosticLines, 1) end
    elseif tab and self.db and self.db.tabs[tab] then
        -- Keep it through ordinary refresh/tab switching, bypassing routing,
        -- rules, archive callbacks, notifications and unread activity.
        self:AddLine(tab, record, true, true)
    end
    local offset = self.GetChatScrollOffset and self:GetChatScrollOffset() or 0
    if self.RebuildSearchMatches then self:RebuildSearchMatches(true) end
    chat:AddMessage(text, r, g, b)
    if offset and offset > 0 and self.SetChatScrollOffset then
        self:SetChatScrollOffset(offset + 1)
        if self.ScheduleScrollOffsetRestore then self:ScheduleScrollOffsetRestore(offset + 1, "diagnostic") end
    end
    return record
end

function CS:RenderCombatDiagnosticLines(chat, tab)
    for _,entry in ipairs(self.combatDiagnosticLines or {}) do
        if entry.tab == tab and (not self.IsChatRecordAfterClear or self:IsChatRecordAfterClear(tab,entry.record)) then
            local c=entry.record.rgb;chat:AddMessage(entry.record.text,c.r,c.g,c.b)
        end
    end
end

function CS:GetEventRenderHex(event, message, formatted)
    if not CS_UseEventColors() then return nil end
    -- Explicit body markup wins. The extractor ignores timestamp-only color.
    local bodyHex = self:GetCapturedBodyMarkupHex(message) or self:GetCapturedBodyMarkupHex(formatted)
    if bodyHex and not CS_IsSafeSourceHex(bodyHex) then bodyHex = nil end
    if bodyHex then return bodyHex end
    -- A known event already supplies the message category. Same-text cached
    -- observations must not become the color of a later message occurrence.
    if event ~= "CS_MIRROR" then
        return CS_IsSingleColorEvent(event) and CS_GetChatColor(event) or nil
    end
    local cached = CS_GetBlizzardAddMessageColor(message) or CS_GetBlizzardAddMessageColor(formatted)
    if cached and CS_IsSafeSourceHex(cached) then return cached end
    if not CS_IsAchievementEvent(event) and (event == "CS_MIRROR" or CS_IsSingleColorEvent(event)) then
        local inferred = CS_InferCapturedLineHex(message) or CS_InferCapturedLineHex(formatted)
        if inferred then return inferred end
    end
    if CS_IsSingleColorEvent(event) then return CS_GetChatColor(event) end
    if event == "CS_MIRROR" then return nil end
    return nil
end

function CS:AddLine(tabId, line, skipTranscript, quietActivity)
    self.messages[tabId] = self.messages[tabId] or {}
    -- Lines may now be strings or metadata records. Records preserve source RGB through dedupe/format/render.
    table.insert(self.messages[tabId], line)
    if not skipTranscript and self.frameDB and self.frameDB.transcriptEnabled ~= false then
        self.transcriptStack = self.transcriptStack or {}
        table.insert(self.transcriptStack, { tab = tabId, text = CS_MessageText(line), time = GetTime and GetTime() or 0 })
        local maxTranscript = CS_Clamp(self.frameDB.transcriptCount or 30, 1, 200)
        while table.getn(self.transcriptStack) > maxTranscript do table.remove(self.transcriptStack, 1) end
    end
    local maxLines = math.floor(CS_Clamp(self.frameDB and self.frameDB.maxLines or 700, 1, 5000))
    while table.getn(self.messages[tabId]) > maxLines do
        table.remove(self.messages[tabId], 1)
    end
    if self.ForgeRecordAdded and not quietActivity then self:ForgeRecordAdded(tabId, line) end
    if not quietActivity and self.frameDB and self.frameDB.activeTab ~= tabId then
        self.tabActivityDirty = true
        self.unread[tabId] = (self.unread[tabId] or 0) + 1
        if type(line) == "table" and line.filterTabAlert and self.frameDB.watchFiltersTabAlert ~= false then
            self.watchUnread = self.watchUnread or {}
            self.watchUnread[tabId] = (self.watchUnread[tabId] or 0) + 1
        end
    end
end

function CS:RememberRawMessage(text)
    local clean = CS_NormalizeText(text)
    if clean == "" then return end
    table.insert(self.recentRawMessages, { text = clean, time = GetTime and GetTime() or 0 })
    while table.getn(self.recentRawMessages) > 24 do table.remove(self.recentRawMessages, 1) end
end

function CS:IsProbablyDuplicateRawLine(text)
    local clean = CS_NormalizeText(text)
    if clean == "" then return true end
    local now = GetTime and GetTime() or 0
    for i = table.getn(self.recentRawMessages), 1, -1 do
        local item = self.recentRawMessages[i]
        if item and now - (item.time or 0) <= ((CS.frameDB and CS.frameDB.mirrorDedupeWindow) or 0.75) then
            if string.find(clean, item.text, 1, true) or string.find(item.text, clean, 1, true) then
                return true
            end
        end
    end
    return false
end

function CS:ShouldSuppressAchievementDuplicate(event, message)
    -- Never display raw localized achievement format strings from any path.
    -- Some clients/private servers emit the completed AddMessage line and the raw "%s has earned..." line separately.
    if CS_IsRawAchievementFormatLine(message) then return true end
    local isAch = CS_IsAchievementEvent(event) or (event == "CS_MIRROR" and CS_AchievementDedupeKey(message) ~= nil)
    if not isAch then return false end
    local key = CS_AchievementDedupeKey(message)
    if not key then return false end
    local now = GetTime and GetTime() or 0
    self.recentAchievementLines = self.recentAchievementLines or {}
    for i = table.getn(self.recentAchievementLines), 1, -1 do
        local item = self.recentAchievementLines[i]
        if item and now - (item.time or 0) <= 8.0 then
            if item.key == key then return true end
        elseif item and now - (item.time or 0) > 12 then
            table.remove(self.recentAchievementLines, i)
        end
    end
    table.insert(self.recentAchievementLines, { key = key, time = now })
    while table.getn(self.recentAchievementLines) > 24 do table.remove(self.recentAchievementLines, 1) end
    return false
end

function CS:RenderedColorMatchesTarget(regionText, target)
    local key = CS_NormalizeText(regionText)
    if key == "" or target == "" then return false end
    if key == target then return true end
    if string.len(target) >= 24 and string.find(key, target, 1, true) then return true end
    if string.len(key) >= 24 and string.find(target, key, 1, true) then return true end
    return false
end

function CS:ProbeRenderedChatLineColor(frame, text, snapshots)
    if not frame or not frame.GetRegions then return nil end
    local target = CS_NormalizeText(text)
    if target == "" then return nil end
    local rows = snapshots and snapshots[frame]
    if not rows then
        rows = {}
        local regions = { frame:GetRegions() }
        for i = 1, #regions do
            local region = regions[i]
            if region and region.GetObjectType and region:GetObjectType() == "FontString" and region.GetText then
                local value = region:GetText()
                if value then rows[#rows + 1] = { region = region, text = value, key = CS_NormalizeText(value) } end
            end
        end
        if snapshots then snapshots[frame] = rows end
    end
    for i = #rows, 1, -1 do
        local row = rows[i]
        local key = row.key
        local matches = key ~= "" and (key == target
            or #target >= 24 and string.find(key, target, 1, true)
            or #key >= 24 and string.find(target, key, 1, true))
        if matches then
            local inlineHex = self:GetCapturedBodyMarkupHex(row.text)
            if inlineHex and CS_IsSafeSourceHex(inlineHex) then
                local rr, gg, bb = CS_HexToRGB(inlineHex)
                return inlineHex, { r = rr or 1, g = gg or 1, b = bb or 1 }, "fontstring-inline"
            end
            local region = row.region
            if region.GetTextColor then
                local r, g, b = region:GetTextColor()
                if CS_IsUsableAddMessageRGB(r, g, b) then
                    return CS_HexFromRGB(r, g, b), { r = tonumber(r), g = tonumber(g), b = tonumber(b) }, "fontstring-rgb"
                end
            end
        end
    end
    return nil
end

function CS:QueueRenderedColorProbe(frame, text, currentHex, occurrence)
    if self.frameDB and self.frameDB.renderedColorProbe == false then return end
    if not frame or not frame.GetRegions or not text or tostring(text) == "" then return end
    local clean = CS_StripChatCodes(tostring(text or ""))
    if string.find(clean, "ChatSmithing debug:", 1, true) or string.find(clean, "ChatSmithing: color debug", 1, true) then return end
    self.renderedColorProbeQueue = self.renderedColorProbeQueue or {}
    local now = GetTime and GetTime() or 0
    local key = CS_NormalizeText(text)
    -- Multiple native frames observing the same visual line need one pending
    -- fallback. The newest occurrence remains authoritative, as before.
    for i = #self.renderedColorProbeQueue, 1, -1 do
        local prior = self.renderedColorProbeQueue[i]
        if (prior.key or CS_NormalizeText(prior.text)) == key then table.remove(self.renderedColorProbeQueue, i) end
    end
    local due = now + 0.04
    table.insert(self.renderedColorProbeQueue, { frame = frame, text = text, key = key, currentHex = currentHex, occurrence = occurrence, due = due, tries = 5 })
    while #self.renderedColorProbeQueue > 40 do table.remove(self.renderedColorProbeQueue, 1) end
    self._renderProbeNextDue = math.min(self._renderProbeNextDue or due, due)
    if not self.renderedColorProbeFrame then
        self.renderedColorProbeFrame = CreateFrame("Frame")
        self.renderedColorProbeFrame:SetScript("OnUpdate", function() CS:RunRenderedColorProbes() end)
    end
    self.renderedColorProbeFrame:Show()
end

function CS:RunRenderedColorProbes()
    local q = self.renderedColorProbeQueue or {}
    if self.frameDB and self.frameDB.renderedColorProbe == false then self.renderedColorProbeQueue = {}; q = self.renderedColorProbeQueue end
    if #q == 0 then
        self._renderProbeNextDue = nil
        if self.renderedColorProbeFrame then self.renderedColorProbeFrame:Hide() end
        return
    end
    local now = GetTime and GetTime() or 0
    if self._renderProbeNextDue and now < self._renderProbeNextDue then return end
    local due, newest = false, {}
    for _, probe in ipairs(q) do
        probe.key = probe.key or CS_NormalizeText(probe.text)
        newest[probe.key] = probe
        if now >= (probe.due or 0) then due = true end
    end
    if not due then
        local earliest
        for _, probe in ipairs(q) do earliest = math.min(earliest or probe.due, probe.due) end
        self._renderProbeNextDue = earliest
        return
    end
    for _, record in ipairs(self.recentColorRecords or {}) do
        local source = record.rawText or record.text
        if record._probeKeySource ~= source then record._probeKeySource = source; record._probeKey = CS_NormalizeText(source) end
        local probe = newest[record._probeKey]
        if probe and record.messageId > (probe.occurrence or 0) then probe.superseded = true end
    end
    local snapshots, work, earliest = {}, 0, nil
    for i = #q, 1, -1 do
        local item = q[i]
        if item.superseded or newest[item.key] ~= item then table.remove(q, i)
        elseif now >= (item.due or 0) and work < 4 then
            work = work + 1
            local hex, rgb, note = self:ProbeRenderedChatLineColor(item.frame, item.text, snapshots)
            if hex and CS_IsSafeSourceHex(hex) then
                local same = item.currentHex and string.lower(tostring(item.currentHex)) == string.lower(tostring(hex))
                self:RememberColorDebug("visual", item.text, { source = "fontstring", hex = hex, rgb = rgb, decision = "fontstring-render", note = same and (tostring(note) .. ":same") or note })
                if not same and item.occurrence then self:ReconcileAddMessageColor(item.text, hex, rgb, "fontstring-reconcile", true, item.occurrence) end
                table.remove(q, i)
            else
                item.tries = (item.tries or 1) - 1
                if item.tries <= 0 then
                    self:RememberColorDebug("visual-miss", item.text, { source = "fontstring", hex = item.currentHex, decision = "fontstring-render", note = "no-safe-visible-match" })
                    table.remove(q, i)
                else item.due = now + 0.10 end
            end
        end
    end
    for _, probe in ipairs(q) do earliest = math.min(earliest or math.max(now + 0.01, probe.due or 0), math.max(now + 0.01, probe.due or 0)) end
    self._renderProbeNextDue = earliest
    if #q == 0 and self.renderedColorProbeFrame then self.renderedColorProbeFrame:Hide() end
end

function CS:ApplySourceColorToRecord(record, hex, rgb, source)
    if type(record) ~= "table" or not hex or hex == "" then return false end
    if not CS_IsSafeSourceHex(hex) then return false end
    -- Native segments and actual per-message RGB outrank a sampled FontString.
    if record.nativeBodyMarkup then return false end
    if record.nativeRGBHex and string.find(tostring(source or ""), "fontstring", 1, true) then return false end
    local changed = false
    local decision = CS_DebugColorSourceLabel(source or "addmessage-reconcile", nil) or source or "addmessage-reconcile"
    if record.addMessageHex ~= hex then record.addMessageHex = hex; changed = true end
    if record.renderHex ~= hex then record.renderHex = hex; changed = true end
    if record.colorDecision ~= decision then record.colorDecision = decision; changed = true end
    if CS_HasChatHyperlink(record.text) then record.linkGuard = true end
    if rgb then
        record.rgb = { r = rgb.r, g = rgb.g, b = rgb.b }
        record.rgbSource = source or "addmessage-reconcile"
        changed = true
    elseif not record.rgb then
        record.rgb = CS_RGBFromHexRecord(hex)
        record.rgbSource = source or "addmessage-reconcile"
        changed = true
    end
    local recolored = CS_RecolorStoredLineBody(record.text, hex)
    if recolored and recolored ~= record.text then
        record.text = recolored
        changed = true
    end
    return changed
end

function CS:ReconcileAddMessageColor(text, hex, rgb, source, force, occurrence)
    if not self.initialized or not text or not hex then return false end
    local unsafeReason = CS_ColorUnsafeReasonHex(hex)
    if unsafeReason then
        self:RememberColorDebug("rejected", text, { source = source, hex = hex, rgb = rgb, note = unsafeReason, decision = unsafeReason })
        return false
    end
    local target = CS_NormalizeText(text)
    if target == "" then return false end
    local now = GetTime and GetTime() or 0
    local chosen
    for i = table.getn(self.recentColorRecords or {}), 1, -1 do
        local item = self.recentColorRecords[i]
        if occurrence then
            if item.messageId == occurrence then chosen = item; break end
        elseif now - (item.createdAt or 0) <= 0.75 and item.source ~= "addmessage"
            and not item._sourceColorReconciled and
            (CS_NormalizeText(item.rawText or "") == target or CS_NormalizeText(item.text) == target) then
            chosen = item; break
        end
    end
    if not chosen then return false end
    chosen._sourceColorReconciled = true
    local changed = self:ApplySourceColorToRecord(chosen, hex, rgb, source)
    -- Filtered copies belong to the same occurrence, but older identical messages do not.
    if chosen._filteredCopy then self:ApplySourceColorToRecord(chosen._filteredCopy, hex, rgb, source) end
    if changed then
        self:RememberColorDebug("reconcile", text, { source = source, hex = hex, rgb = rgb, note = "occurrence:" .. tostring(chosen.messageId) })
        self:ScheduleMessageRefresh()
    end
    return changed, chosen
end

function CS:RouteMessage(event, message, author, channelString, flags, guid, meta)
    meta = meta or {}
    if self.NormalizeClientMessage then message = self:NormalizeClientMessage(event,message,author,meta) end
    if CS_IsRawAchievementFormatLine(message) then return end
    if self:ShouldSuppressAchievementDuplicate(event, message) then return end
    if event ~= "CS_MIRROR" then self:RememberRawMessage(message) end
    local formatted = CS_FormatEvent(event, message, author, channelString, flags, guid, meta)
    local renderHex = meta.renderHex or self:GetEventRenderHex(event, message, formatted)
    if renderHex then self:RememberLineRenderColor(formatted, renderHex) end
    local record = self:CreateMessageRecord(formatted, {
        source = meta.source or (event == "CS_MIRROR" and "addmessage" or "event"),
        event = event,
        rawText = message,
        author = author,
        channelString = channelString,
        flags = flags,
        guid = guid,
        r = meta.r,
        g = meta.g,
        b = meta.b,
        rgb = meta.rgb,
        rgbSource = meta.rgbSource,
        addMessageHex = meta.addMessageHex,
        renderHex = renderHex,
    })
    record.nativeRGBHex = meta.nativeRGBHex
    -- Retained lines keep their own resolved class after the session cache evicts a name.
    record.authorClass = self.classCache and self.classCache[string.lower(string.gsub(CS_CleanPlayerName(author), "%-.+", ""))]
    record.clientArgs = meta.clientArgs; record.language = meta.language; record.originalRawText = meta.originalRawText
    if event == "CHAT_MSG_CHANNEL" and (author or "") == "" then self.lastChannelAnnouncementAt = record.createdAt end
    -- Keep a bounded occurrence for native mirror matching, but muted NPC lines
    -- never reach chat history, archives, rule sounds or unread notifications.
    if self.EvaluateNPCDialogue and self:EvaluateNPCDialogue(record) then
        record._csDialogueMuted = true
        self:RememberRawMessage(formatted)
        return
    end
    if self.JournalRecord then self:JournalRecord(record) end
    if meta.nativeText and meta.nativeMarkupHex then
        self:ApplyCapturedBodyMarkup(record, meta.nativeText, meta.r, meta.g, meta.b, meta.nativeMarkupHex)
    end
    self:ApplyInboundFiltersToRecord(record)
    if self.JournalFinalizeRecord then self:JournalFinalizeRecord(record) end
    if self.ForgeNotifyRecord then self:ForgeNotifyRecord(record) end
    if record.filterBlocked == true then
        if record.filterCopyToFiltered == true then self:AddRecordToFilteredTab(record) end
        if record.filterSaveToStash == true then self:AddRecordToStash(record) end
        self:RememberColorDebug("route-blocked", formatted, { event = event, source = record.source, addMessageHex = record.addMessageHex, renderHex = record.renderHex, rgb = record.rgb, note = table.concat(record.filterMatches or {}, ", ") })
        self:RememberRawMessage(formatted)
        self:RefreshFilterManagerUI()
        self:RefreshChatActivityTabs()
        return
    end
    self:RememberColorDebug("route", formatted, { event = event, source = record.source, addMessageHex = record.addMessageHex, renderHex = record.renderHex, rgb = record.rgb, note = record.rgbSource })
    -- Also remember the final visual text so direct Blizzard AddMessage mirrors
    -- do not duplicate system lines that arrive by event and AddMessage.
    self:RememberRawMessage(formatted)
    local activeHadLine = false
    local activeTab = self.frameDB and self.frameDB.activeTab
    for _, tab in ipairs(self.GetForgeRoutingTabs and self:GetForgeRoutingTabs() or self.tabs) do
        if (self.ForgeTabAccepts and self:ForgeTabAccepts(tab.id, record, true)) or (not self.ForgeTabAccepts and CS_TabAcceptsEvent(tab.id, event, channelString)) then
            self:AddLine(tab.id, record)
            if tab.id == activeTab then activeHadLine = true end
        end
    end
    if record.filterCopyToFiltered == true then self:AddRecordToFilteredTab(record) end
    if record.filterSaveToStash == true then self:AddRecordToStash(record) end
    self:RefreshChatActivityTabs()
    if activeHadLine and self.userScrolledUp and self.mainWindow and self.mainWindow.chat then
        self:AppendActiveLinePreserveScroll(record)
        self.scrollPending = true
        self:UpdateScrollNotice(true)
    elseif activeHadLine then
        local search = self:GetSearchState()
        if CS_Trim(search.query or "") == "" then
            self:AppendActiveLinePreserveScroll(record)
            if self.mainWindow and self.mainWindow.chat then self.mainWindow.chat:ScrollToBottom() end
        else self:ScheduleMessageRefresh() end
    else
        self:UpdateScrollNotice(self.scrollPending == true)
    end
    return record
end

function CS:IsDuplicateMirrorLine(text, sourceFrame)
    if not self.frameDB or self.frameDB.mirrorDedupe == false then return false end
    local clean = CS_NormalizeText(text)
    if clean == "" then return true end
    local now = GetTime and GetTime() or 0
    self.recentMirrorLines = self.recentMirrorLines or {}
    for i = table.getn(self.recentMirrorLines), 1, -1 do
        local item = self.recentMirrorLines[i]
        if item and now - (item.time or 0) <= ((self.frameDB and self.frameDB.mirrorDedupeWindow) or 0.75) then
            if item.text == clean and item.frame ~= sourceFrame then return true end
        elseif item and now - (item.time or 0) > 6 then
            table.remove(self.recentMirrorLines, i)
        end
    end
    table.insert(self.recentMirrorLines, { text = clean, time = now, frame = sourceFrame })
    while table.getn(self.recentMirrorLines) > 80 do table.remove(self.recentMirrorLines, 1) end
    return false
end

-- Canonical comparison removes URL display brackets only for url hyperlinks.
-- It leaves message text/author identity intact and never rewrites stored payloads.
local function CS_MirrorCompareKey(text)
    text = string.gsub(tostring(text or ""), "|Hurl:([^|]+)|h.-|h", function(url) return url end)
    return CS_NormalizeText(text)
end

local function CS_RecordMirrorKeys(record)
    if record._mirrorRawSource~=record.rawText or record._mirrorRawKey==nil then
        record._mirrorRawSource=record.rawText; record._mirrorRawKey=CS_MirrorCompareKey(record.rawText)
    end
    if record._mirrorTextSource~=record.text or record._mirrorTextKey==nil then
        record._mirrorTextSource=record.text; record._mirrorTextKey=CS_MirrorCompareKey(record.text)
    end
    return record._mirrorRawKey,record._mirrorTextKey
end

local function CS_MirroredChannelBody(text)
    local _, body = CS_SplitLeadingTimestampVisual(text)
    -- Native chat and Prat may print the same channel notice with different labels.
    body = body:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local number, message = body:match("^%s*|Hchannel:channel:(%d+)|h.-|h%s*:?[ \t]*(.*)$")
    if number then return number, CS_MirrorCompareKey(message) end
end

function CS:FindMirroredChannelAnnouncement(text)
    local last = self.lastChannelAnnouncementAt
    if not last then return end
    local now = GetTime and GetTime() or 0
    local window = tonumber(self.frameDB and self.frameDB.mirrorDedupeWindow) or 0.75
    if now - last > window then return end
    if not text:find("|Hchannel:channel:", 1, true) then return end
    local number, body = CS_MirroredChannelBody(text)
    if not number or body == "" then return end
    local prior
    for _, record in ipairs(self.recentColorRecords or {}) do
        if record.event == "CHAT_MSG_CHANNEL" and (record.author or "") == ""
            and now - (record.createdAt or 0) <= window then
            local channel = tostring(record.channelString or ""):match("^(%d+)%.")
            if not channel and record.clientArgs and tonumber(record.clientArgs[8]) then channel = tostring(record.clientArgs[8]) end
            local raw = CS_RecordMirrorKeys(record)
            if channel == number and raw == body then
                if not record._capturedVisual then return record end
                prior = record
            end
        end
    end
    return prior
end

local function CS_ReplacePlainLiteral(text, needle, replacement)
    local out, pos = {}, 1
    while true do
        local a, b = string.find(text, needle, pos, true)
        if not a then table.insert(out, string.sub(text, pos)); break end
        table.insert(out, string.sub(text, pos, a - 1)); table.insert(out, replacement)
        pos = b + 1
    end
    return table.concat(out)
end

local function CS_MapOutsideLinks(text, transform, afterLink)
    local out, pos = {}, 1
    while true do
        local a, b = string.find(text, "|H.-|h.-|h", pos)
        if not a then table.insert(out, (transform(string.sub(text, pos)))); break end
        table.insert(out, (transform(string.sub(text, pos, a - 1))))
        table.insert(out, string.sub(text, a, b))
        table.insert(out, afterLink or "")
        pos = b + 1
    end
    return table.concat(out)
end

local function CS_RecolorLinkedBody(text, hex)
    local prefix, body = CS_SplitLeadingTimestampVisual(text)
    -- Hyperlinks are opaque: do not strip, reconstruct, recolor their contents,
    -- or replace URL-looking text inside their payloads/display labels.
    local out, pos = { prefix, hex }, 1
    while true do
        local a, b = string.find(body, "|H.-|h.-|h", pos)
        local plain = string.sub(body, pos, a and a - 1 or -1)
        plain = string.gsub(plain, "|c%x%x%x%x%x%x%x%x", "")
        plain = string.gsub(plain, "|r", "")
        table.insert(out, plain)
        if not a then break end
        table.insert(out, string.sub(body, a, b)); table.insert(out, hex)
        pos = b + 1
    end
    table.insert(out, "|r")
    return table.concat(out)
end

function CS:RecolorDisplayBody(text, hex)
    return CS_RecolorStoredLineBody(text, hex)
end

function CS:FindCapturedEventRecord(text)
    local key = CS_MirrorCompareKey(text)
    local now = GetTime and GetTime() or 0
    local prior
    for i = 1, table.getn(self.recentColorRecords or {}) do
        local item = self.recentColorRecords[i]
        if item.source ~= "addmessage" and now - (item.createdAt or 0) <= 0.75 then
            local raw,visual = CS_RecordMirrorKeys(item)
            local matches = key == raw or key == visual
            if not matches and raw ~= "" and item.author and item.author ~= "" and string.len(key) > string.len(raw)
                and string.sub(key, -string.len(raw)) == raw then
                local prefix = string.sub(key, 1, string.len(key) - string.len(raw))
                local author = string.lower(CS_CleanPlayerName(item.author))
                local a, b = string.find(prefix, author, 1, true)
                if a then
                    local before = a > 1 and string.sub(prefix, a - 1, a - 1) or ""
                    local after = string.sub(prefix, b + 1, b + 1)
                    matches = not string.find(before, "[%w_]") and not string.find(after, "[%w_]")
                end
            end
            if matches then
                if not item._capturedVisual then return item end
                prior = item
            end
        end
    end
    return prior
end

function CS:MergeCapturedURLLinks(record, captured)
    local changed, pos = false, 1
    while true do
        local a, b, url, label = string.find(captured, "|Hurl:([^|]+)|h(.-)|h", pos)
        if not a then break end
        local lead = string.sub(captured, math.max(1, a - 10), a - 1)
        if not string.find(lead, "^|c%x%x%x%x%x%x%x%x$") then lead = "" end
        local link = lead .. string.sub(captured, a, b)
        if string.sub(captured, b + 1, b + 2) == "|r" then link = link .. "|r" end
        local fallback = record.event and CS_GetChatColor(record.event) or "|cffffffff"
        -- Restore the existing body color after the copied URL's reset code.
        local existingBodyColor = CS_ExtractBodyHex(record.rawText or "")
        if not existingBodyColor then
            local beforeURL = string.match(record.text, "^(.-)" .. string.gsub(url, "(%W)", "%%%1"))
            if beforeURL then
                for color in string.gmatch(beforeURL, "|c%x%x%x%x%x%x%x%x") do existingBodyColor = color end
            end
        end
        link = link .. (existingBodyColor or fallback)
        local updated = CS_MapOutsideLinks(record.text, function(plain) return CS_ReplacePlainLiteral(plain, url, link) end)
        if updated ~= record.text then record.text = updated; changed = true end
        pos = b + 1
    end
    if changed and record._filteredCopy then record._filteredCopy.text = record.text end
    return changed
end

function CS:FlushClientChatEvents()
    local pending = self.pendingClientChatEvents or {}
    self.pendingClientChatEvents = {}
    local batching=self._batchingClientChat; self._batchingClientChat=true
    for _,item in ipairs(pending) do
        if self.RouteClientEvent then self:RouteClientEvent(item.event,item.message,item.author,item.channel,item.flags,item.guid,item.meta)
        else self:RouteMessage(item.event,item.message,item.author,item.channel,item.flags,item.guid,item.meta) end
    end
    self._batchingClientChat=batching
    self:RefreshChatActivityTabs()
end

function CS:EnsureChatCaptureFrame()
    if self.blizzardCaptureFrame then return self.blizzardCaptureFrame end
    local f = CreateFrame("Frame")
    self.blizzardCaptureFrame = f
    f:SetScript("OnUpdate", function(frame)
        frame:Hide()
        -- Let the native handlers finish the same incoming event before the first
        -- CS paint. A new speaker must not need to send a second message.
        CS:FlushClientChatEvents()
        local pending = CS.pendingBlizzardLines or {}; CS.pendingBlizzardLines = {}
        for _,item in ipairs(pending) do CS:CaptureBlizzardLine(item.text,item.r,item.g,item.b,item.importantOnly,item.frame) end
    end)
    f:Hide()
    return f
end

function CS:QueueClientChatEvent(event, message, author, channel, flags, guid, meta)
    self.pendingClientChatEvents = self.pendingClientChatEvents or {}
    -- Normally this lasts one rendered frame. Bound even an extreme same-frame burst.
    if #self.pendingClientChatEvents >= 2000 then self:FlushClientChatEvents() end
    meta = meta or {}; meta.timestampPrefix = CS_TimestampPrefix()
    self.pendingClientChatEvents[#self.pendingClientChatEvents+1] = {event=event,message=message,author=author,channel=channel,flags=flags,guid=guid,meta=meta}
    self:EnsureChatCaptureFrame():Show()
end

function CS:QueueBlizzardLine(text, r, g, b, importantOnly, sourceFrame, hookToken)
    if self._printingToDefault or not text or tostring(text) == "" then return end
    self.pendingBlizzardLines = self.pendingBlizzardLines or {}
    local prior = self.pendingBlizzardLines[table.getn(self.pendingBlizzardLines)]
    if hookToken and prior and prior.frame == sourceFrame and prior.hooks and not prior.hooks[hookToken]
        and CS_MirrorCompareKey(prior.text) == CS_MirrorCompareKey(text) then
        prior.hooks[hookToken] = true
        -- The inner/native observation normally contains the final add-on formatting.
        return
    end
    table.insert(self.pendingBlizzardLines, { text = text, r = r, g = g, b = b, importantOnly = importantOnly, frame = sourceFrame, hooks = hookToken and { [hookToken] = true } or nil })
    while table.getn(self.pendingBlizzardLines) > math.max(200, math.min(2000, tonumber(self.frameDB and self.frameDB.maxLines) or 700)) do table.remove(self.pendingBlizzardLines, 1) end
    self:EnsureChatCaptureFrame():Show()
end

function CS:CaptureBlizzardLine(text, r, g, b, importantOnly, sourceFrame)
    if self._printingToDefault or not text or tostring(text) == "" then return end
    if CS_IsRawAchievementFormatLine(text) then return end
    local clean = CS_StripChatCodes(text)
    if string.find(clean, "ChatSmithing debug:", 1, true) then return end
    if importantOnly and not CS_IsImportantDirectMirror(text) then return end
    CS_RememberBlizzardAddMessageColor(text, r, g, b)
    local hex, rgb
    local nativeMarkupHex = self:GetCapturedBodyMarkupHex(text)
    -- Explicit visible body markup owns its segments; API RGB is only their reset/base color.
    if nativeMarkupHex then
        hex = nativeMarkupHex; rgb = CS_RGBFromHexRecord(hex)
    elseif CS_IsUsableAddMessageRGB(r, g, b) then
        hex = CS_HexFromRGB(r, g, b); rgb = { r = r, g = g, b = b }
    else
        hex = CS_ExtractBodyHex(text)
        if not CS_IsSafeSourceHex(hex) then hex = nil end
        if hex then rgb = CS_RGBFromHexRecord(hex) end
    end
    local announcement = self:FindMirroredChannelAnnouncement(text)
    if announcement then
        local first = not announcement._capturedVisual
        announcement._capturedVisual = true
        if first and hex and not announcement.filterBlocked and not announcement.rewritten and CS_UseEventColors() then
            self:ApplySourceColorToRecord(announcement, hex, rgb, "addmessage-reconcile")
            local prefix = CS_SplitLeadingTimestampVisual(announcement.text)
            announcement.text = CS_FormatEvent(announcement.event, announcement.rawText, announcement.author,
                announcement.channelString, announcement.flags, announcement.guid,
                {renderHex = hex, clientArgs = announcement.clientArgs, timestampPrefix = prefix})
            announcement.nativeRGBHex = CS_IsUsableAddMessageRGB(r, g, b) and CS_HexFromRGB(r, g, b) or nil
            if announcement._filteredCopy then
                local copy = announcement._filteredCopy
                copy.text, copy.addMessageHex, copy.renderHex, copy.rgb = announcement.text, hex, hex, rgb
            end
            self:ScheduleMessageRefresh()
        end
        return announcement
    end
    local matched = self:FindCapturedEventRecord(text)
    if matched then
        if matched._csDialogueMuted then matched._capturedVisual = true; return matched end
        local changed = self:MergeCapturedURLLinks(matched, text)
        if nativeMarkupHex and CS_IsSingleColorEvent(matched.event) then
            if self:ApplyCapturedBodyMarkup(matched, text, r, g, b, nativeMarkupHex) then changed = true end
        elseif hex and CS_IsSingleColorEvent(matched.event) then
            if self:ApplySourceColorToRecord(matched, hex, rgb, "addmessage-reconcile") then changed = true end
            if CS_HasChatHyperlink(matched.text) then matched.text = CS_RecolorLinkedBody(matched.text, hex); changed = true end
            if matched._filteredCopy then matched._filteredCopy.text = matched.text end
        end
        if CS_IsUsableAddMessageRGB(r, g, b) then
            matched.nativeRGBHex = CS_HexFromRGB(r, g, b)
            if matched._filteredCopy then matched._filteredCopy.nativeRGBHex = matched.nativeRGBHex end
        end
        matched._capturedVisual = true
        if sourceFrame and not matched.nativeBodyMarkup and not matched.nativeRGBHex then self:QueueRenderedColorProbe(sourceFrame, text, hex, matched.messageId) end
        if changed then self:ScheduleMessageRefresh() end
        return matched
    end
    if self:IsDuplicateMirrorLine(text, sourceFrame) then return end
    local line = CS_ColorizeCapturedLine(text, r, g, b)
    if hex and CS_HasChatHyperlink(text) and CS_IsUsableAddMessageRGB(r, g, b) then
        -- Preserve each hyperlink and inline segment; restore the RGB base after link resets.
        local base = hex
        line = base .. CS_MapOutsideLinks(text, function(plain) return string.gsub(plain, "|r", "|r" .. base) end, base)
    end
    local meta = { source = "addmessage", r = r, g = g, b = b, rgb = rgb, addMessageHex = hex, rgbSource = rgb and "addmessage" or nil, nativeText = text, nativeMarkupHex = nativeMarkupHex, nativeRGBHex = CS_IsUsableAddMessageRGB(r, g, b) and CS_HexFromRGB(r, g, b) or nil }
    if not self.initialized then
        table.insert(self.earlyMirrorLines, { text = line, meta = meta })
        while table.getn(self.earlyMirrorLines) > 700 do table.remove(self.earlyMirrorLines, 1) end
        return
    end
    if self.frameDB and self.frameDB.mirrorBlizzard == false then return end
    local record = self:RouteMessage("CS_MIRROR", line, "", "", nil, nil, meta)
    if record and sourceFrame and not record.nativeBodyMarkup and not record.nativeRGBHex then self:QueueRenderedColorProbe(sourceFrame, text, hex, record.messageId) end
    return record
end

function CS:FlushEarlyMirrorLines()
    if not self.frameDB or self.frameDB.mirrorBlizzard == false then return end
    local lines = self.earlyMirrorLines or {}
    for i = 1, table.getn(lines) do
        local item = lines[i]
        if type(item) == "table" and item.text then
            self:RouteMessage("CS_MIRROR", item.text, "", "", nil, nil, item.meta or { source = "addmessage" })
        else
            self:RouteMessage("CS_MIRROR", item, "", "")
        end
    end
    self.earlyMirrorLines = {}
end

function CS:IsNativeCombatFrame(frame)
    if type(IsCombatLog)=="function" then
        local ok,value=pcall(IsCombatLog,frame)
        if ok then return not not value end
    end
    -- Index 2 is only a fallback for clients without a usable classifier.
    return frame~=nil and frame==_G.ChatFrame2
end

function CS:RegisterChatFrameMirrors(extraFrame)
    self.mirrorHookStates = self.mirrorHookStates or setmetatable({}, { __mode = "k" })
    local function hookOne(frame)
        if not frame or not frame.AddMessage then return end
        local state = self.mirrorHookStates[frame]
        if not state then
            state = { methods = setmetatable({}, { __mode = "k" }) }
            self.mirrorHookStates[frame] = state
        end
        local combatLog = CS:IsNativeCombatFrame(frame)
        state.importantOnly = combatLog and not (self.frameDB and self.frameDB.mirrorAllChatFrames) or false
        frame._ChatSmithingMirrorImportantOnly = state.importantOnly
        if state.methods[frame.AddMessage] then return end
        local original, token = frame.AddMessage, {}
        local function observe(owner, text, r, g, b)
            CS:QueueBlizzardLine(text, r, g, b, state.importantOnly, owner, token)
        end
        if hooksecurefunc then hooksecurefunc(frame, "AddMessage", observe)
        else
            frame.AddMessage = function(owner, text, r, g, b, ...)
                original(owner, text, r, g, b, ...); observe(owner, text, r, g, b)
            end
        end
        state.methods[original] = true
        state.methods[frame.AddMessage] = true
        frame._ChatSmithingMirrored = true
        self.blizzardMirrorHooked = true
    end
    hookOne(DEFAULT_CHAT_FRAME or ChatFrame1)
    for i = 1, (NUM_CHAT_WINDOWS or 7) do hookOne(_G["ChatFrame" .. i]) end
    for _, name in ipairs(CHAT_FRAMES or {}) do hookOne(type(name) == "string" and _G[name] or name) end
    hookOne(extraFrame)
    self:StartChatMirrorWatcher()
end

function CS:StartChatMirrorWatcher()
    if not self.chatMirrorWatcher then
        local f = CreateFrame("Frame")
        self.chatMirrorWatcher = f
        f.elapsed = 0
        f:RegisterEvent("ADDON_LOADED"); f:RegisterEvent("PLAYER_ENTERING_WORLD")
        f:SetScript("OnEvent", function() CS:RegisterChatFrameMirrors() end)
        f:SetScript("OnUpdate", function(owner, elapsed)
            owner.elapsed = owner.elapsed + (elapsed or 0)
            if owner.elapsed < 1 then return end
            owner.elapsed = 0
            CS:RegisterChatFrameMirrors()
            CS:InstallChatLinkBridge()
        end)
    end
    -- Temporary chat frames can be created outside NUM_CHAT_WINDOWS.
    if hooksecurefunc and FCF_SetTemporaryWindowType and not self._mirrorTemporaryHook then
        self._mirrorTemporaryHook = true
        hooksecurefunc("FCF_SetTemporaryWindowType", function(frame) CS:RegisterChatFrameMirrors(frame) end)
    end
end

function CS:ApplyBackdrop(frame, color, borderColor)
    if not frame or not frame.SetBackdrop then return end
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    local c = color or {0.025, 0.025, 0.035, 0.84}
    local b = borderColor or {0.72, 0.58, 0.32, 0.88}
    frame:SetBackdropColor(c[1], c[2], c[3], c[4])
    frame:SetBackdropBorderColor(b[1], b[2], b[3], b[4])
end

function CS:CreateText(parent, text, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetText(text or "")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("MIDDLE")
    if self.SetChromeText then self:SetChromeText(fs,"text",parent) end
    return fs
end

function CS:CreateButton(parent, text, width, height)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetWidth(width or 80)
    btn:SetHeight(height or 22)
    local chrome=self:GetChromePalette(self:GetChromeScope(parent))
    self:ApplyBackdrop(btn,chrome.buttonFill,chrome.buttonBorder)
    btn.text = self:CreateText(btn, text or "Button", "CENTER")
    btn.text:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn:SetScript("OnEnter",function(owner) CS:StyleChromeButton(owner,true) end)
    btn:SetScript("OnLeave",function(owner) CS:StyleChromeButton(owner,false) end)
    self:StyleChromeButton(btn)
    return btn
end

function CS:CreateLabel(parent, text, x, y, width, justify)
    local label = self:CreateText(parent, text or "", justify or "LEFT")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y or 0)
    if width then label:SetWidth(width) end
    label:SetHeight(16)
    return label
end

function CS:CreateWrappedLabel(parent, text, x, y, width, height, justify)
    local label = self:CreateText(parent, text or "", justify or "LEFT")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y or 0)
    if width then label:SetWidth(width) end
    label:SetHeight(height or 32)
    label:SetJustifyV("TOP")
    if label.SetNonSpaceWrap then pcall(label.SetNonSpaceWrap, label, false) end
    return label
end

function CS:CreateEditBox(parent, width, height)
    local edit = CreateFrame("EditBox", nil, parent)
    edit:SetWidth(width or 80)
    edit:SetHeight(height or 22)
    edit:SetFontObject(ChatFontNormal)
    edit:SetAutoFocus(false)
    edit:SetTextInsets(5, 5, 0, 0)
    local chrome=self:GetChromePalette(self:GetChromeScope(parent))
    self:ApplyBackdrop(edit,chrome.buttonFill,chrome.buttonBorder)
    edit:SetScript("OnEscapePressed",function(owner) if CS.DismissTransientMenus and CS:DismissTransientMenus() then return end; owner:ClearFocus() end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return edit
end

function CS:CreateSection(parent, title, x, y, width, height)
    local sec = CreateFrame("Frame", nil, parent)
    sec:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y or 0)
    sec:SetWidth(width or 400)
    sec:SetHeight(height or 100)
    local chrome=self:GetChromePalette(self:GetChromeScope(parent))
    self:ApplyBackdrop(sec,chrome.buttonFill,chrome.buttonBorder)
    sec.title = self:CreateLabel(sec, title or "Section", 10, -8, (width or 400) - 20, "LEFT")
    return sec
end

function CS:UpdateButtonText(btn, text)
    if btn and btn.text then btn.text:SetText(text or "") end
end

-- UI help is text, not a game item/unit tooltip. A plain private Frame keeps
-- global GameTooltip object/name scanners out of settings and control help.
function CS:GetUITooltip()
    if self.uiTooltip then return self.uiTooltip end
    local tip=CreateFrame("Frame","ChatSmithing_ControlTooltip",UIParent)
    self.uiTooltip=tip; tip:SetFrameStrata("TOOLTIP"); tip:SetFrameLevel(200)
    tip:SetClampedToScreen(true); tip:EnableMouse(false); tip.textLines={}; tip.lineCount=0
    self:ApplyBackdrop(tip,{.025,.04,.065,.98},{.25,.48,.65,1})
    local nativeShow,nativeHide=tip.Show,tip.Hide
    function tip:ClearLines()
        self.lineCount=0
        for _,line in ipairs(self.textLines) do line:Hide() end
    end
    function tip:SetOwner(owner,anchor)
        if self.owner~=owner then self:Watch(nil);nativeHide(self) end
        self.owner=owner; self:ClearLines(); self:ClearAllPoints()
        if CS.GetChromePalette then local palette=CS:GetChromePalette(CS:GetChromeScope(owner));self.titleColor=palette.title;CS:ApplyBackdrop(self,palette.buttonFill,palette.buttonBorder) end
        anchor=anchor or "ANCHOR_RIGHT"
        if anchor=="ANCHOR_CURSOR" then
            local x,y=GetCursorPosition(); local scale=UIParent:GetEffectiveScale()
            self:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x/scale+14,y/scale+14)
        elseif anchor=="ANCHOR_TOP" then self:SetPoint("BOTTOM",owner,"TOP",0,8)
        elseif anchor=="ANCHOR_TOPRIGHT" then self:SetPoint("BOTTOMRIGHT",owner,"TOPRIGHT",0,8)
        elseif anchor~="ANCHOR_NONE" then self:SetPoint("TOPLEFT",owner,"TOPRIGHT",8,0) end
        if owner and not owner._csPrivateTipHide then
            owner._csPrivateTipHide=true
            owner:HookScript("OnHide",function(hidden) if tip.owner==hidden then tip:Hide() end end)
        end
    end
    function tip:GetOwner() return self.owner end
    function tip:NumLines() return self.lineCount end
    function tip:AddLine(text,r,g,b,wrap)
        self.lineCount=self.lineCount+1
        local line=self.textLines[self.lineCount]
        if not line then
            line=self:CreateFontString(nil,"OVERLAY"); line:SetFont("Fonts\\FRIZQT__.TTF",12,"")
            line:SetJustifyH("LEFT"); line:SetJustifyV("TOP");line:SetNonSpaceWrap(true);if line.SetWordWrap then line:SetWordWrap(true) end; self.textLines[self.lineCount]=line
        end
        line.value=tostring(text or ""); line.wrap=wrap~=false
        line:SetText(line.value); line:SetTextColor(r or 1,g or 1,b or 1); line:Show()
    end
    function tip:SetText(text,r,g,b,alpha,wrap) local c=self.titleColor or {1,1,1};self:ClearLines(); self:AddLine(text,r or c[1],g or c[2],b or c[3],wrap) end
    function tip:Show()
        local width=120
        for i=1,self.lineCount do
            local line=self.textLines[i]; line:SetHeight(0);line:SetWidth(0)
            width=math.max(width,math.min(320,line:GetStringWidth() or 120))
        end
        local y=10
        for i=1,self.lineCount do
            local line=self.textLines[i]; line:ClearAllPoints(); line:SetPoint("TOPLEFT",self,"TOPLEFT",10,-y)
            line:SetWidth(width);line:SetHeight(0); local height=math.max(14,line:GetStringHeight() or 14)
            line:SetHeight(height); line:Show(); y=y+height+3
        end
        self:SetWidth(width+20); self:SetHeight(y+7); nativeShow(self)
    end
    function tip:Watch(callback)
        self.liveRefresh=callback;self.elapsed=0
        if not callback then self:SetScript("OnUpdate",nil);return end
        self:SetScript("OnUpdate",function(owner,elapsed)
            owner.elapsed=(owner.elapsed or 0)+(elapsed or 0)
            if owner.elapsed<.2 or owner.refreshing then return end
            owner.elapsed=0;owner.refreshing=true
            local ok=pcall(owner.liveRefresh)
            owner.refreshing=nil;if not ok then owner:Hide() end
        end)
    end
    function tip:Hide() self:Watch(nil);nativeHide(self); self.owner=nil end
    tip:Hide(); return tip
end

function CS:SetSimpleTooltip(frame, title, body)
    if not frame then return end
    local ControlTooltip=self:GetUITooltip()
    frame._csTooltipTitle,frame._csTooltipBody=title,body
    if not frame._csSimpleTipEnter then frame._csSimpleTipEnter=function(self)
        if self.GetObjectType and self:GetObjectType()=="Button" then CS:StyleChromeButton(self,true) end
        if CS.ShowControlTooltip and CS:ShowControlTooltip(self) then return end
        if ControlTooltip then
            ControlTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
            ControlTooltip:SetText(CS:ChromeHex("title",self)..tostring(self._csTooltipTitle or "").."|r",1,1,1,1,true)
            if self._csTooltipBody and self._csTooltipBody ~= "" then ControlTooltip:AddLine(tostring(self._csTooltipBody), 0.75, 0.90, 1, true) end
            ControlTooltip:Watch(function() if self:IsVisible() then self._csSimpleTipEnter(self) else ControlTooltip:Hide() end end)
            ControlTooltip:Show()
        end
    end end
    if not frame._csSimpleTipLeave then frame._csSimpleTipLeave=function(self) if self.GetObjectType and self:GetObjectType()=="Button" then CS:StyleChromeButton(self,false) end; if ControlTooltip then ControlTooltip:Hide() end end end
    frame:SetScript("OnEnter",frame._csSimpleTipEnter);frame:SetScript("OnLeave",frame._csSimpleTipLeave)
end

function CS:SoftRefreshMain()
    if self.LayoutMainWindow then self:LayoutMainWindow() end
    if self.RefreshTabs then self:RefreshTabs() end
    if self.RefreshMessages then self:RefreshMessages() end
    if self.RefreshControlCenter then self:RefreshControlCenter() end
end

function CS:SetButtonIcon(btn, texture, pad)
    if not btn then return end
    if not btn.icon then
        btn.icon = btn:CreateTexture(nil, "ARTWORK")
        btn.icon:SetVertexColor(1, 1, 1, 0.95)
    end
    if texture and texture ~= "" then
        btn.icon:SetTexture(texture)
        btn.icon:ClearAllPoints()
        local p = pad or 3
        btn.icon:SetPoint("TOPLEFT", btn, "TOPLEFT", p, -p)
        btn.icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -p, p)
        btn.icon:Show()
        if btn.text then btn.text:SetText("") end
    else
        btn.icon:Hide()
    end
end

function CS:ClearDrawnIcon(btn)
    if not btn or not btn.drawnIcon then return end
    for _, tex in ipairs(btn.drawnIcon) do tex:Hide() end
end

function CS:IconTexture(btn, index)
    btn.drawnIcon = btn.drawnIcon or {}
    local tex = btn.drawnIcon[index]
    if not tex then
        tex = btn:CreateTexture(nil, "OVERLAY")
        tex:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
        btn.drawnIcon[index] = tex
    end
    tex:Show()
    return tex
end

function CS:ApplyDrawnIcon(btn, kind)
    if not btn then return end
    self:SetButtonIcon(btn, nil)
    self:ClearDrawnIcon(btn)
    if btn.text then btn.text:SetText("") end
    kind = string.lower(tostring(kind or "sliders"))
    local c=self:GetChromePalette(self:GetChromeScope(btn)).icon; local r,g,b,a=c[1],c[2],c[3],0.95
    local function line(i, x, y, w, h)
        local t = CS:IconTexture(btn, i)
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", btn, "TOPLEFT", x, y); t:SetWidth(w); t:SetHeight(h); t:SetVertexColor(r, g, b, a); t:Show()
    end
    -- Five compact control glyphs, each inside 24x16.
    if kind == "nodes" then
        line(1, 6, -6, 14, 2); line(2, 6, -13, 14, 2); line(3, 8, -4, 4, 6); line(4, 15, -11, 4, 6)
    elseif kind == "bracket" then
        line(1, 10, -5, 8, 2); line(2, 8, -7, 2, 8); line(3, 18, -7, 2, 8); line(4, 10, -15, 8, 2); line(5, 12, -9, 4, 4)
    elseif kind == "bars" then
        line(1, 7, -5, 13, 2); line(2, 7, -9, 13, 2); line(3, 7, -13, 13, 2); line(4, 7, -17, 13, 1)
    elseif kind == "cross" then
        line(1, 7, -6, 12, 2); line(2, 11, -10, 12, 2); line(3, 7, -14, 12, 2); line(4, 19, -8, 2, 6)
    elseif kind == "dots" then
        line(1, 7, -7, 3, 3); line(2, 12, -7, 3, 3); line(3, 17, -7, 3, 3); line(4, 7, -13, 3, 3); line(5, 12, -13, 3, 3); line(6, 17, -13, 3, 3)
    elseif kind == "prat" then
        line(1, 7, -5, 13, 2); line(2, 7, -9, 8, 2); line(3, 7, -13, 13, 2); line(4, 18, -9, 2, 8)
    elseif kind == "quill" then
        -- scribe/quill glyph: diagonal mark built from small strokes, not a gear/square/rune
        line(1, 8, -16, 4, 2); line(2, 10, -14, 5, 2); line(3, 12, -12, 6, 2); line(4, 14, -10, 6, 2)
        line(5, 16, -8, 5, 2); line(6, 18, -6, 3, 2); line(7, 7, -6, 2, 10); line(8, 8, -5, 6, 2)
    elseif kind == "glass" then
        line(1, 8, -5, 12, 2); line(2, 7, -7, 2, 10); line(3, 19, -7, 2, 10); line(4, 8, -16, 12, 2)
    elseif kind == "orbit" then
        line(1, 8, -5, 2, 13); line(2, 10, -5, 10, 2); line(3, 10, -10, 8, 2); line(4, 10, -15, 6, 2); line(5, 20, -5, 2, 6)
    elseif kind == "leatrix" then
        line(1, 7, -5, 14, 2); line(2, 9, -9, 10, 2); line(3, 11, -13, 6, 2); line(4, 13, -16, 2, 2)
    else
        line(1, 7, -6, 14, 2); line(2, 7, -11, 14, 2); line(3, 7, -16, 14, 2)
        line(4, 10, -4, 3, 6); line(5, 16, -9, 3, 6); line(6, 13, -14, 3, 6)
    end
end

function CS:ApplyRailIcon(btn, kind)
    if not btn then return end
    self:SetButtonIcon(btn, nil)
    self:ClearDrawnIcon(btn)
    if btn.text then btn.text:SetText("") end
    kind = tostring(kind or "up")
    local c=self:GetChromePalette(self:GetChromeScope(btn)).icon; local r,g,b,a=c[1],c[2],c[3],0.95
    local function line(i, x, y, w, h)
        local t = CS:IconTexture(btn, i)
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", btn, "TOPLEFT", x, y); t:SetWidth(w); t:SetHeight(h); t:SetVertexColor(r, g, b, a); t:Show()
    end
    -- Compact drawn rail glyphs. They do not depend on missing texture paths.
    if kind == "top" then
        line(1, 6, -5, 12, 2); line(2, 9, -9, 6, 2); line(3, 8, -12, 8, 2); line(4, 7, -15, 10, 2)
    elseif kind == "bottom" then
        line(1, 7, -6, 10, 2); line(2, 8, -9, 8, 2); line(3, 9, -12, 6, 2); line(4, 6, -16, 12, 2)
    elseif kind == "down" then
        line(1, 7, -7, 10, 2); line(2, 8, -10, 8, 2); line(3, 9, -13, 6, 2)
    elseif kind == "emote" then
        line(1, 7, -6, 10, 2); line(2, 6, -8, 2, 8); line(3, 17, -8, 2, 8); line(4, 9, -15, 6, 2); line(5, 9, -10, 2, 2); line(6, 14, -10, 2, 2)
    elseif kind == "csemote" then
        line(1, 5, -5, 14, 2); line(2, 5, -7, 2, 8); line(3, 17, -7, 2, 8); line(4, 5, -14, 14, 2); line(5, 7, -16, 2, 3); line(6, 9, -16, 3, 2); line(7, 9, -9, 2, 2); line(8, 14, -9, 2, 2); line(9, 10, -12, 5, 1)
    else
        line(1, 9, -7, 6, 2); line(2, 8, -10, 8, 2); line(3, 7, -13, 10, 2)
    end
end
function CS:GetConfigButtonVisual(requested)
    local override=self.forge and self.forge.appearance.settingsGlyph
    local style = string.lower(tostring(requested or (override and override~="family" and override) or self.frameDB and self.frameDB.configButtonStyle or "sliders"))
    if style == "options" or style == "config" or style == "controls" then style = "sliders" end
    if style == "grid" then style = "dots" end
    if style == "menu" then style = "bars" end
    if style == "diamond" then style = "bracket" end
    if style == "spark" then style = "cross" end
    if style == "titan" then style = "orbit" end
    if style == "chatter" or style == "gear" or style == "sigil" or style == "rune" or style == "flare" or style == "star" then style = "quill" end
    if style == "text" or style == "short" or style == "cfg" then return "Cfg", 34, nil, nil end
    local ok = { sliders=true, nodes=true, bracket=true, bars=true, cross=true, dots=true, prat=true, quill=true, glass=true, orbit=true, leatrix=true, cog=true, spanner=true, faders=true, switches=true, dial=true }
    if not ok[style] then style = "sliders" end
    return "", 28, nil, style
end

function CS:UpdateConfigButtonStyle()
    if not self.mainWindow or not self.mainWindow.configButton then return end
    local label, width, icon, drawn = self:GetConfigButtonVisual()
    self.mainWindow.configButton:SetWidth(width or 30)
    self:UpdateButtonText(self.mainWindow.configButton, label or "")
    self:ClearDrawnIcon(self.mainWindow.configButton)
    if drawn then if self.ApplySettingsGlyph then self:ApplySettingsGlyph(self.mainWindow.configButton,drawn) else self:ApplyDrawnIcon(self.mainWindow.configButton, drawn) end
    else self:SetButtonIcon(self.mainWindow.configButton, icon, 4) end
end

function CS:SetConfigButtonStyle(style)
    if not self.frameDB then return end
    style = string.lower(tostring(style or "sliders"))
    if style=="family" and self.forge then self.forge.appearance.settingsGlyph="family";self:UpdateConfigButtonStyle();self:LayoutMainWindow();return end
    if style == "config" or style == "opt" or style == "options" or style == "wrench" or style == "tools" or style == "controls" then style = "sliders" end
    if style == "menu" then style = "bars" end
    if style == "grid" then style = "dots" end
    if style == "diamond" then style = "bracket" end
    if style == "spark" then style = "cross" end
    if style == "titan" then style = "orbit" end
    if style == "chatter" or style == "gear" or style == "sigil" or style == "rune" or style == "flare" or style == "star" then style = "quill" end
    if style == "cmd" or style == "short" or style == "cfg" then style = "text" end
    local ok = { sliders=true, nodes=true, bracket=true, bars=true, cross=true, dots=true, prat=true, quill=true, glass=true, orbit=true, leatrix=true, text=true, cog=true, spanner=true, faders=true, switches=true, dial=true }
    if not ok[style] then style = "sliders" end
    self.frameDB.configButtonStyle = style
    if self.forge then self.forge.appearance.settingsGlyph=style end
    self:UpdateConfigButtonStyle()
    self:LayoutMainWindow()
    self:RefreshMessages(); self:ScheduleMessageRefresh()
    self:RefreshControlCenter()
    self:Print("config icon style: " .. style)
end

function CS:SetScrollRailShown(enabled)
    if not self.frameDB then return end
    self.frameDB.showScrollRail = enabled and true or false
    self:LayoutMainWindow()
    self:RefreshMessages(); self:ScheduleMessageRefresh()
    self:RefreshControlCenter()
    self:Print(self.frameDB.showScrollRail and "scroll rail shown." or "scroll rail hidden.")
end

function CS:SetResizeHandleStyle(style)
    if not self.frameDB then return end
    style = string.lower(tostring(style or "tech"))
    if style == "default" or style == "tech" then style = "blizzard" end
    if style == "mini" then style = "minimal" end
    if style ~= "blizzard" and style ~= "corner" and style ~= "square" and style ~= "grip" and style ~= "minimal" and style ~= "hidden" then style = "blizzard" end
    self.frameDB.resizeHandleStyle = style
    self:LayoutMainWindow()
    self:RefreshMessages(); self:ScheduleMessageRefresh()
    self:RefreshControlCenter()
    self:Print("resize handle style: " .. style)
end

function CS:GetOnlineFriendCount()
    local online, total = 0, 0
    if GetNumFriends then
        total = GetNumFriends() or 0
        for i = 1, total do
            local name, level, class, area, connected = GetFriendInfo(i)
            if connected then online = online + 1 end
        end
    end
    return online, total
end

function CS:GetFriendButtonLabel()
    local online = self:GetOnlineFriendCount()
    local mode = self.frameDB and self.frameDB.friendButtonMode or "shortcolon"
    if mode == "friends" then return "Friend List: " .. tostring(online or 0), 118 end
    if mode == "count" then return tostring(online or 0), 30 end
    if mode == "legacy" then return "F" .. tostring(online or 0), 34 end
    return "F: " .. tostring(online or 0), 42
end

function CS:UpdateFriendButton()
    local frame = self.mainWindow
    if not frame or not frame.friendButton then return end
    local label, width = self:GetFriendButtonLabel()
    local side=self.forge and self.GetControlDock and self:GetControlDock("header:friends") or "top"
    local icon = self.forge and self.forge.appearance.iconFamily and self.forge.appearance.iconFamily ~= "legacy"
    local desired = icon and 28 or (width or 42)
    frame.friendButton._csTopWidth = desired
    frame.friendButton:SetWidth((side=="top" or side:match("^top_")) and desired or 24)
    self:UpdateButtonText(frame.friendButton, label)
    if self.FitControlLabel then self:FitControlLabel(frame.friendButton,label) end
end

function CS:SetFriendButtonMode(mode)
    mode = string.lower(tostring(mode or "shortcolon"))
    if mode == "short" or mode == "colon" or mode == "f" then mode = "shortcolon" end
    if mode ~= "shortcolon" and mode ~= "friends" and mode ~= "count" and mode ~= "legacy" then mode = "shortcolon" end
    self.frameDB.friendButtonMode = mode
    self.frameDB.showFriendButton = true
    self:LayoutMainWindow()
    self:RefreshControlCenter()
    self:Print("friends button mode: " .. mode)
end

function CS:SetFriendButtonShown(enabled)
    self.frameDB.showFriendButton = enabled and true or false
    self:LayoutMainWindow()
    self:RefreshControlCenter()
    self:Print(self.frameDB.showFriendButton and "friends button shown." or "friends button hidden.")
end

function CS:ResetSystemButtons()
    self.frameDB.showFriendButton = true
    self.frameDB.friendButtonMode = "shortcolon"
    self:LayoutMainWindow()
    self:RefreshControlCenter()
    self:Print("system buttons reset to default.")
end

CS.headerButtonDefaults = {"friends", "history", "clipboard", "transcript", "search", "lock", "clear"}
CS.headerButtonNames = { friends="Friend List", history="Latest sent messages", clipboard="Clipboard history", transcript="Transcript", search="Search", lock="Lock", clear="Clear" }

function CS:NormalizeHeaderButtonOrder()
    if not self.frameDB then return CS.headerButtonDefaults end
    local src = self.frameDB.headerButtonOrder
    local seen, out = {}, {}
    if type(src) == "table" then
        for _, key in ipairs(src) do
            key = string.lower(tostring(key or ""))
            if self.headerButtonNames[key] and not seen[key] then seen[key] = true; table.insert(out, key) end
        end
    end
    for _, key in ipairs(self.headerButtonDefaults) do if not seen[key] then
        local at=#out+1
        if key=="clipboard" then for i,id in ipairs(out) do if id=="history" then at=i+1; break end end end
        table.insert(out,at,key)
    end end
    self.frameDB.headerButtonOrder = out
    return out
end

function CS:GetHeaderButtonByKey(key)
    local f = self.mainWindow
    if not f then return nil end
    if key == "friends" then return f.friendButton end
    if key == "history" then return f.historyButton end
    if key == "clipboard" then return f.clipboardButton end
    if key == "transcript" then return f.transcriptButton end
    if key == "search" then return f.searchButton end
    if key == "lock" then return f.lockButton end
    if key == "clear" then return f.clearButton end
end

function CS:IsHeaderButtonVisible(key, btn)
    local db = self.frameDB or {}
    if not btn then return false end
    if key == "friends" and db.showFriendButton == false then return false end
    if key == "history" and (db.showSentHistoryButton == false or db.sentHistoryEnabled == false) then return false end
    if key == "clipboard" and db.showClipboardButton == false then return false end
    if key == "transcript" and (db.showTranscriptButton == false or db.transcriptEnabled == false) then return false end
    return true
end

function CS:GetHeaderButtonDock(key)
    if not self.frameDB then return "right" end
    self.frameDB.headerButtonDock = self.frameDB.headerButtonDock or {}
    local dock = string.lower(tostring(self.frameDB.headerButtonDock[key] or "right"))
    if dock ~= "left" then dock = "right" end
    return dock
end

function CS:SetHeaderButtonDock(key, dock)
    if not self.frameDB then return end
    key = string.lower(tostring(key or ""))
    if key == "friend" then key = "friends" end
    if not self.headerButtonNames[key] then return end
    dock = string.lower(tostring(dock or "right"))
    if dock == "leftdock" or dock == "leftside" or dock == "start" then dock = "left" end
    if dock ~= "left" then dock = "right" end
    self.frameDB.headerButtonDock = self.frameDB.headerButtonDock or {}
    self.frameDB.headerButtonDock[key] = dock
    self:LayoutMainWindow()
    self:RefreshControlCenter()
end

function CS:MoveHeaderButton(key, dir)
    if not self.frameDB then return end
    key = string.lower(tostring(key or ""))
    if key == "friend" then key = "friends" end
    if not self.headerButtonNames[key] then return end
    dir = string.lower(tostring(dir or "left"))
    if dir == "dockleft" or dir == "leftdock" or dir == "leftside" or dir == "start" then self:SetHeaderButtonDock(key, "left"); return end
    if dir == "dockright" or dir == "rightdock" or dir == "rightside" or dir == "end" then self:SetHeaderButtonDock(key, "right"); return end
    local order = self:NormalizeHeaderButtonOrder()
    local idx
    for i, v in ipairs(order) do if v == key then idx = i; break end end
    if not idx then return end
    local target = idx
    if dir == "left" or dir == "up" or dir == "prev" then target = idx - 1 end
    if dir == "right" or dir == "down" or dir == "next" then target = idx + 1 end
    if target < 1 then
        self:SetHeaderButtonDock(key, "left")
        return
    end
    if target > table.getn(order) then
        self:SetHeaderButtonDock(key, "right")
        return
    end
    if target ~= idx then
        local v = table.remove(order, idx)
        table.insert(order, target, v)
        self.frameDB.headerButtonOrder = order
        self:LayoutMainWindow()
        self:RefreshControlCenter()
    end
end

function CS:ResetHeaderButtonOrder()
    if not self.frameDB then return end
    self.frameDB.headerButtonOrder = {"friends", "history", "transcript", "search", "lock", "clear"}
    self.frameDB.headerButtonDock = {}
    self:LayoutMainWindow()
    self:RefreshControlCenter()
end

function CS:HandleHeaderButtonMoveClick(key)
    -- Button movement is Ctrl+left-drag, handled by the unified control docks.
    return false
end

function CS:OpenFriendsFrame()
    if ToggleFriendsFrame then
        ToggleFriendsFrame(1)
        return
    end
    if FriendsFrame then
        if ShowUIPanel then ShowUIPanel(FriendsFrame) else FriendsFrame:Show() end
        if FriendsFrame_ShowSubFrame then FriendsFrame_ShowSubFrame("FriendsFrameFriendsScrollFrame") end
        return
    end
    self:Print("Friends frame is not available yet.", 1, 0.75, 0.25)
end

CS.channelLabels = {
    SAY = "Say",
    YELL = "Yell",
    GUILD = "Guild",
    OFFICER = "Officer",
    PARTY = "Party",
    RAID = "Raid",
    RAID_WARNING = "RaidWarn",
    BATTLEGROUND = "BG",
}

CS.channelCycle = { "SAY", "YELL", "GUILD", "PARTY", "RAID", "BATTLEGROUND" }

function CS:GetCustomChannels()
    local list = {}
    if GetChannelList then
        local raw = { GetChannelList() }
        local i = 1
        while i <= table.getn(raw) do
            local id = tonumber(raw[i])
            local name = raw[i + 1]
            if id and name and tostring(name) ~= "" then
                table.insert(list, { id = id, name = tostring(name) })
                i = i + 2
            else
                i = i + 1
            end
        end
    end
    table.sort(list, function(a, b) return (a.id or 0) < (b.id or 0) end)
    return list
end

function CS:NormalizeInputChannel(channel)
    channel = tostring(channel or "SAY")
    local raw = channel
    local whisperTarget = string.match(raw, "^[Ww][Hh][Ii][Ss][Pp][Ee][Rr]:(.+)$")
    if whisperTarget and whisperTarget ~= "" then return "WHISPER:" .. whisperTarget end
    channel = string.upper(channel)
    local channelId = string.match(channel, "^CHANNEL[:%s]+(%d+)$") or string.match(channel, "^/(%d+)$") or string.match(channel, "^(%d+)$")
    if channelId then return "CHANNEL:" .. tostring(tonumber(channelId) or 1) end
    if channel == "S" or channel == "SAY" then return "SAY" end
    if channel == "E" or channel == "EM" or channel == "ME" or channel == "EMOTE" then return "EMOTE" end
    if channel == "Y" or channel == "YELL" then return "YELL" end
    if channel == "G" or channel == "GUILD" then return "GUILD" end
    if channel == "O" or channel == "OFFICER" then return "OFFICER" end
    if channel == "P" or channel == "PARTY" then return "PARTY" end
    if channel == "R" or channel == "RAID" then return "RAID" end
    if channel == "RW" or channel == "RAIDWARNING" or channel == "RAID_WARNING" then return "RAID_WARNING" end
    if channel == "BG" or channel == "BATTLEGROUND" then return "BATTLEGROUND" end
    return "SAY"
end

function CS:GetEffectiveInputChannel()
    if self.frameDB and self.frameDB.nativeInputMode and self.nativeVisualChannel then
        return self:NormalizeInputChannel(self.nativeVisualChannel)
    end
    return self:NormalizeInputChannel(self.frameDB and self.frameDB.inputChannel or "SAY")
end

function CS:GetInputChannelLabelFor(channel)
    channel = self:NormalizeInputChannel(channel or "SAY")
    local whisperTarget = string.match(channel, "^WHISPER:(.+)$")
    if whisperTarget then
        local label = "W: " .. tostring(whisperTarget)
        if string.len(label) > 16 then label = string.sub(label, 1, 15) .. "..." end
        return label
    end
    local id = string.match(channel, "^CHANNEL:(%d+)$")
    if id then
        local label = tostring(id)
        for _, ch in ipairs(self:GetCustomChannels()) do
            if tostring(ch.id) == tostring(id) then label = tostring(ch.id) .. ". " .. tostring(ch.name); break end
        end
        if string.len(label) > 14 then label = string.sub(label, 1, 13) .. "..." end
        return label
    end
    return self.channelLabels[channel] or channel
end

function CS:GetInputChannelLabel()
    return self:GetInputChannelLabelFor(self:GetEffectiveInputChannel())
end

function CS:GetInputChannelEventKeyFor(channel)
    channel = self:NormalizeInputChannel(channel or "SAY")
    if string.find(channel, "^WHISPER:") then return "CHAT_MSG_WHISPER" end
    if string.find(channel, "^CHANNEL:") then return "CHAT_MSG_CHANNEL" end
    if channel == "GUILD" then return "CHAT_MSG_GUILD" end
    if channel == "OFFICER" then return "CHAT_MSG_OFFICER" end
    if channel == "PARTY" then return "CHAT_MSG_PARTY" end
    if channel == "RAID" then return "CHAT_MSG_RAID" end
    if channel == "RAID_WARNING" then return "CHAT_MSG_RAID_WARNING" end
    if channel == "YELL" then return "CHAT_MSG_YELL" end
    if channel == "EMOTE" then return "CHAT_MSG_EMOTE" end
    return "CHAT_MSG_SAY"
end

function CS:GetInputChannelEventKey()
    return self:GetInputChannelEventKeyFor(self:GetEffectiveInputChannel())
end

function CS:GetInputBorderColor()
    local theme = self:GetTheme()
    if not self.frameDB or self.frameDB.editBoxChannelBorder == false then return theme.border end
    local color = CS_GetChatColor(self:GetInputChannelEventKey())
    local rr, gg, bb = 0.72, 0.58, 0.32
    local rhex, ghex, bhex = string.match(color or "", "|cff(%x%x)(%x%x)(%x%x)")
    if rhex then
        rr = (tonumber(rhex, 16) or 184) / 255
        gg = (tonumber(ghex, 16) or 148) / 255
        bb = (tonumber(bhex, 16) or 82) / 255
    end
    return {rr, gg, bb, 0.95}
end

function CS:UpdateChannelButton()
    if not self.mainWindow or not self.mainWindow.channelButton then return end
    local btn = self.mainWindow.channelButton
    self:UpdateButtonText(btn, self:GetInputChannelLabel())
    local color = CS_GetChatColor(self:GetInputChannelEventKey())
    local rr, gg, bb = 1, 0.82, 0.20
    local rhex, ghex, bhex = string.match(color or "", "|cff(%x%x)(%x%x)(%x%x)")
    if rhex then
        rr = (tonumber(rhex, 16) or 255) / 255
        gg = (tonumber(ghex, 16) or 210) / 255
        bb = (tonumber(bhex, 16) or 50) / 255
    end
    if btn.text and btn.text.SetTextColor then btn.text:SetTextColor(rr, gg, bb, 1) end
    if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(rr, gg, bb, 0.88) end
    if self.mainWindow and self.mainWindow.input then
        self:ApplyBackdrop(self.mainWindow.input, self:GetTheme().input, self:GetInputBorderColor())
    end
end

function CS:SetInputChannel(channel, quiet, skipNativeParse)
    if not self.frameDB then return end
    self.frameDB.inputChannel = self:NormalizeInputChannel(channel)
    self:UpdateChannelButton()
    self:ApplyNativeInputChannel(skipNativeParse)
    self:RefreshControlCenter()
    -- No chat-line notification here. Channel changes are already visible in the input selector.
end

function CS:CycleInputChannel()
    if not self.frameDB then return end
    local current = self:NormalizeInputChannel(self.frameDB.inputChannel or "SAY")
    local nextIndex = 1
    for i, ch in ipairs(self.channelCycle) do
        if ch == current then nextIndex = i + 1 end
    end
    if nextIndex > table.getn(self.channelCycle) then nextIndex = 1 end
    self:SetInputChannel(self.channelCycle[nextIndex])
end

function CS:SetChannelTooltip(enabled)
    if not self.frameDB then return end
    self.frameDB.channelTooltip = enabled and true or false
    self:RefreshControlCenter()
    self:Print(self.frameDB.channelTooltip and "channel selector tooltip enabled." or "channel selector tooltip disabled.")
end

function CS:SetHyperlinkTooltip(enabled)
    if not self.frameDB then return end
    self.frameDB.hyperlinkTooltip = enabled and true or false
    if self.frameDB.hyperlinkTooltip == false then self:HideChatHyperlinkTooltip("disabled") end
    self:RefreshControlCenter()
    self:Print(self.frameDB.hyperlinkTooltip ~= false and "chat link hover tooltips enabled." or "chat link hover tooltips disabled.")
end

function CS:SetEmoteCloseOnWorldClick(enabled)
    if not self.frameDB then return end
    self.frameDB.emoteCloseOnWorldClick = enabled and true or false
    self:InstallWorldClickEmoteCloseHook()
    self:RefreshControlCenter()
    self:Print(self.frameDB.emoteCloseOnWorldClick and "emote menu world-click close enabled." or "emote menu world-click close disabled.")
end

function CS:SetChannelMenuDirection(direction)
    if not self.frameDB then return end
    direction = string.lower(tostring(direction or "up"))
    if direction ~= "up" and direction ~= "down" then direction = "up" end
    self.frameDB.channelMenuDirection = direction
    self:RefreshControlCenter()
    self:Print("channel menu opens " .. direction .. ".")
end

function CS:HideChannelMenu()
    if self.channelMenu then self.channelMenu:Hide() end
    if self.channelMenuCatcher then
        if ClearOverrideBindings then pcall(ClearOverrideBindings, self.channelMenuCatcher) end
        self.channelMenuCatcher:Hide()
    end
end

function CS:RebuildChannelMenuButtons()
    local m = self.channelMenu
    if not m then return end
    for _, b in ipairs(m.buttons or {}) do b:Hide() end
    m.buttons = m.buttons or {}
    local opts = {
        {"__HEADER__", "Standard chat channels"},
        {"SAY", "Say"}, {"YELL", "Yell"}, {"GUILD", "Guild"}, {"OFFICER", "Officer"},
        {"PARTY", "Party"}, {"RAID", "Raid"}, {"RAID_WARNING", "Raid Warn"}, {"BATTLEGROUND", "Battleground"},
    }
    local custom = self:GetCustomChannels()
    if table.getn(custom) > 0 then table.insert(opts, {"__HEADER__", "Custom numbered channels"}) end
    for _, ch in ipairs(custom) do table.insert(opts, {"CHANNEL:" .. tostring(ch.id), tostring(ch.id) .. ". " .. tostring(ch.name)}) end

    local y = -8
    local width = 190
    local count = 0
    for i, opt in ipairs(opts) do
        count = count + 1
        local b = m.buttons[count]
        if not b then
            b = self:CreateButton(m, opt[2], width - 16, 18)
            m.buttons[count] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", m, "TOPLEFT", 8, y)
        b:SetWidth(width - 16)
        b.channel = opt[1]
        local theme = self:GetTheme()
        if opt[1] == "__HEADER__" then
            b:EnableMouse(false)
            b:SetHeight(18)
            b._csChromeSkip=true; if b.SetBackdrop then b:SetBackdrop(nil); b._csBackdropState=nil end
            self:UpdateButtonText(b, tostring(opt[2] or ""))
            if b.text then
                b.text:ClearAllPoints(); b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
                local c = theme.activeBorder or {0.95, 0.78, 0.30, 1}
                if b.text.SetTextColor then self:SetChromeText(b.text,"title",b) end
            end
        else
            b:SetHeight(18)
            b._csChromeSkip=nil; self:StyleChromeButton(b,false)
            b:EnableMouse(true)
            self:UpdateButtonText(b, opt[2])
            b:SetScript("OnEnter", function(self)
                CS:StyleChromeButton(self,true)
            end)
            b:SetScript("OnLeave", function(self)
                CS:StyleChromeButton(self,false)
            end)
            b:SetScript("OnClick", function(self) CS:SetInputChannel(self.channel, true); CS:HideChannelMenu() end)
        end
        b:Show()
        if opt[1] == "__HEADER__" then y = y - 22 else y = y - 20 end
    end
    m:SetWidth(width)
    m:SetHeight(math.max(44, math.abs(y) + 8))
end

function CS:ShowChannelMenu(anchor)
    if not self.mainWindow then return end
    if self.channelMenu and self.channelMenu:IsShown() then self:HideChannelMenu(); return end
    if not self.channelMenuCloseButton then
        local cb = CreateFrame("Button", "ChatSmithingMenuCloseButton", UIParent)
        cb:SetWidth(1); cb:SetHeight(1); cb:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -120, 120)
        cb:SetScript("OnClick", function() CS:HideChannelMenu() end)
        self.channelMenuCloseButton = cb
    end
    if not self.channelMenuCatcher then
        local c = CreateFrame("Button", nil, UIParent)
        self.channelMenuCatcher = c
        c:SetFrameStrata("DIALOG")
        c:SetFrameLevel(50)
        c:SetAllPoints(UIParent)
        c:EnableMouse(true)
        if c.EnableKeyboard then c:EnableKeyboard(true) end
        c:SetScript("OnClick", function() CS:HideChannelMenu() end)
        c:SetScript("OnKeyDown", function(self, key) if key == "ESCAPE" then CS:HideChannelMenu() end end)
        c:Hide()
    end
    if not self.channelMenu then
        local m = CreateFrame("Frame", nil, UIParent)
        self.channelMenu = m
        m:SetFrameStrata("DIALOG")
        m:SetFrameLevel(100)
        local t = self:GetTheme()
        local bg = t.bg or {0.02,0.02,0.025,0.96}
        self:ApplyBackdrop(m, {math.max(0, (bg[1] or 0.02) * 0.25), math.max(0, (bg[2] or 0.02) * 0.25), math.max(0, (bg[3] or 0.025) * 0.25), 0.995}, t.border)
        m.buttons = {}
        m:EnableMouse(true)
        if m.EnableKeyboard then m:EnableKeyboard(true) end
        m:SetScript("OnKeyDown", function(self, key) if key == "ESCAPE" then CS:HideChannelMenu() end end)
    end
    self:RebuildChannelMenuButtons()
    local m = self.channelMenu
    m:ClearAllPoints()
    local dir = string.lower(tostring(self.frameDB and self.frameDB.channelMenuDirection or "up"))
    local a = anchor or self.mainWindow.channelButton
    if dir == "down" then
        m:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -3)
    else
        m:SetPoint("BOTTOMLEFT", a, "TOPLEFT", 0, 3)
    end
    self.channelMenuCatcher:Show()
    if SetOverrideBindingClick then pcall(SetOverrideBindingClick, self.channelMenuCatcher, true, "ESCAPE", "ChatSmithingMenuCloseButton") end
    m:Show()
end

function CS:HideTabMenu()
    if self.tabMenu then self.tabMenu:Hide() end
    if self.tabMenuCatcher then
        if ClearOverrideBindings then pcall(ClearOverrideBindings, self.tabMenuCatcher) end
        self.tabMenuCatcher:Hide()
    end
end

function CS:ShowTabMenu(tabId, anchor)
    if not tabId then return end
    if not self.tabMenuCloseButton then
        local cb = CreateFrame("Button", "ChatSmithingTabMenuCloseButton", UIParent)
        cb:SetWidth(1); cb:SetHeight(1); cb:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -124, 124)
        cb:SetScript("OnClick", function() CS:HideTabMenu() end)
        self.tabMenuCloseButton = cb
    end
    if not self.tabMenuCatcher then
        local c = CreateFrame("Button", nil, UIParent)
        self.tabMenuCatcher = c
        c:SetFrameStrata("DIALOG"); c:SetFrameLevel(55); c:SetAllPoints(UIParent); c:EnableMouse(true)
        c:SetScript("OnClick", function() CS:HideTabMenu() end)
        c:Hide()
    end
    if not self.tabMenu then
        local m = CreateFrame("Frame", nil, UIParent)
        self.tabMenu = m
        m:SetFrameStrata("DIALOG"); m:SetFrameLevel(105)
        self:ApplyBackdrop(m, self:GetTheme().bg, self:GetTheme().border)
        m.buttons = {}
        m:EnableMouse(true)
    end
    local m = self.tabMenu
    for _, b in ipairs(m.buttons or {}) do b:Hide() end
    local opts = {
        {"Select", function() CS:SetActiveTab(tabId) end},
        {"Clear Tab", function() CS:SetActiveTab(tabId); CS:ClearActiveTab() end},
        {"Move Left", function() CS:MoveTab(tabId, -1) end},
        {"Move Right", function() CS:MoveTab(tabId, 1) end},
        {"Hide Tab", function() CS:ToggleTabShown(tabId) end},
        {"Open Tabs Page", function() CS:ShowControlCenter(); CS:SetControlPage("tabs") end},
    }
    local y = -8
    for i, opt in ipairs(opts) do
        local b = m.buttons[i]
        if not b then b = self:CreateButton(m, opt[1], 130, 20); m.buttons[i] = b end
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", m, "TOPLEFT", 8, y); b:SetWidth(130); b:SetHeight(20)
        self:UpdateButtonText(b, opt[1])
        b:SetScript("OnClick", function() opt[2](); CS:HideTabMenu() end)
        b:Show(); y = y - 22
    end
    m:SetWidth(146); m:SetHeight(18 + table.getn(opts) * 22)
    m:ClearAllPoints(); m:SetPoint("TOPLEFT", anchor or UIParent, "BOTTOMLEFT", 0, -3)
    self.tabMenuCatcher:Show()
    if SetOverrideBindingClick then pcall(SetOverrideBindingClick, self.tabMenuCatcher, true, "ESCAPE", "ChatSmithingTabMenuCloseButton") end
    m:Show()
end

function CS:CreateMainWindow()
    local ControlTooltip=self:GetUITooltip()
    if self.mainWindow then return end
    local db = self.frameDB
    local frame = CreateFrame("Frame", "ChatSmithing_MainWindow", UIParent)
    self.mainWindow = frame
    frame:SetWidth(db.width)
    frame:SetHeight(db.height)
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", db.x, db.y)
    if frame.SetMovable then frame:SetMovable(true) end
    if frame.SetResizable then frame:SetResizable(true) end
    if frame.SetMinResize then frame:SetMinResize(320, 175) end
    if frame.SetMaxResize then frame:SetMaxResize(1300, 900) end
    if frame.SetClampedToScreen then frame:SetClampedToScreen(not db.allowOffscreen) end
    frame:EnableMouse(true)
    local theme = self:GetTheme()
    self:ApplyBackdrop(frame, theme.bg, theme.border)

    frame.header = CreateFrame("Frame", nil, frame)
    self:ApplyBackdrop(frame.header, theme.header, theme.border)
    frame.header.title = self:CreateText(frame.header, "ChatSmithing", "CENTER")
    frame.header.title:SetPoint("CENTER", frame.header, "CENTER", 0, 0)
    frame.header:EnableMouse(true)
    frame.header:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" and not CS.frameDB.locked and frame.StartMoving then frame:StartMoving() end
    end)
    frame.header:SetScript("OnMouseUp", function()
        if frame.StopMovingOrSizing then frame:StopMovingOrSizing() end
        CS:SaveGeometry()
    end)

    frame.lockButton = self:CreateButton(frame.header, "L", 24, 18)
    frame.lockButton:SetScript("OnClick", function() if CS:HandleHeaderButtonMoveClick("lock") then return end; CS:ToggleLock() end)
    self:SetSimpleTooltip(frame.lockButton, "Lock window", "Toggle moving and resizing for the ChatSmithing frame. Ctrl+left-drag to move this button between the left, right and top docks.")
    frame.clearButton = self:CreateButton(frame.header, "C", 24, 18)
    frame.clearButton:SetScript("OnClick", function() if IsControlKeyDown() and IsShiftKeyDown() then CS:ClearAllChatTabs(); return end; if CS:HandleHeaderButtonMoveClick("clear") then return end; CS:ClearActiveTab() end)
    self:SetSimpleTooltip(frame.clearButton, "Clear tab", "Clear the selected tab. Ctrl+Shift+click clears every ChatSmithing tab. Ctrl+left-drag to move this button between the left, right and top docks.")
    frame.historyButton = self:CreateButton(frame.header, "H", 24, 18)
    frame.historyButton:SetScript("OnClick", function(self) if CS:HandleHeaderButtonMoveClick("history") then return end; CS:ShowSentHistoryMenu(self) end)
    frame.clipboardButton = self:CreateButton(frame.header, "S", 24, 18)
    frame.clipboardButton:SetScript("OnClick",function() CS:ShowForgeManager("clipboard") end)
    self:SetSimpleTooltip(frame.clipboardButton,"Clipboard history","Open Copy Stack, independent of personally sent messages. Ctrl+left-drag to move between the left, right and top docks.")
    self:SetSimpleTooltip(frame.historyButton, "Latest sent messages", "Reuse messages you personally typed and sent. Ctrl+left-drag to move this button between the left, right and top docks.")
    frame.transcriptButton = self:CreateButton(frame.header, "T", 24, 18)
    frame.transcriptButton:SetScript("OnClick", function() if CS:HandleHeaderButtonMoveClick("transcript") then return end; CS:ShowTranscriptViewer() end)
    self:SetSimpleTooltip(frame.transcriptButton, "Transcript", "Open a selectable transcript of recent ChatSmithing output. Ctrl+left-drag to move this button between the left, right and top docks.")
    frame.searchButton = self:CreateButton(frame.header, "Find", 34, 18)
    frame.searchButton:SetScript("OnClick", function(self) if CS:HandleHeaderButtonMoveClick("search") then return end; CS:ToggleSearchPanel(self) end)
    self:SetSimpleTooltip(frame.searchButton, "Search chat", "Search the current ChatSmithing tab, jump between matches, and mark matching lines. Ctrl+left-drag to move this button between the left, right and top docks.")
    frame.friendButton = self:CreateButton(frame.header, "F: 0", 42, 18)
    frame.friendButton:SetScript("OnClick", function() if CS:HandleHeaderButtonMoveClick("friends") then return end; CS:OpenFriendsFrame() end)
    frame.friendButton:SetScript("OnEnter", function(self)
        local online, total = CS:GetOnlineFriendCount()
        if ControlTooltip then
            ControlTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
            ControlTooltip:AddLine("Friend List")
            ControlTooltip:AddLine("Online: " .. tostring(online or 0) .. " / " .. tostring(total or 0), 0.8, 0.8, 0.8)
            ControlTooltip:AddLine("Click to open the Friends panel.", 0.6, 0.8, 1.0)
            ControlTooltip:AddLine("Ctrl+left-drag to move this button between the left, right and top docks.", 0.6, 0.8, 1.0)
            ControlTooltip:Show()
        end
        if self.SetBackdropBorderColor then CS:StyleChromeButton(self,true) end
    end)
    frame.friendButton:SetScript("OnLeave", function(self)
        if ControlTooltip then ControlTooltip:Hide() end
        if self.SetBackdropBorderColor then CS:StyleChromeButton(self,false) end
    end)
    frame.configButton = self:CreateButton(frame.header, "", 30, 18)
    frame.configButton:SetScript("OnClick", function() CS:ToggleControlCenter() end)
    self:SetSimpleTooltip(frame.configButton, "Control Center", "Open ChatSmithing settings. Ctrl+left-drag to move this button between the left, right and top docks.")

    frame.tabDock = CreateFrame("Frame", nil, frame)
    frame.tabDock.buttons = {}

    frame.chat = CreateFrame("ScrollingMessageFrame", nil, frame)
    frame.chat:SetFontObject(ChatFontNormal)
    if frame.chat.SetMaxLines then frame.chat:SetMaxLines(db.maxLines or 700) end
    if frame.chat.SetFading then frame.chat:SetFading(false) end
    if frame.chat.SetJustifyH then frame.chat:SetJustifyH(db.messageAlign or "LEFT") end
    if frame.chat.SetIndentedWordWrap then frame.chat:SetIndentedWordWrap(false) end
    if frame.chat.EnableMouse then frame.chat:EnableMouse(true) end
    if frame.chat.SetHyperlinksEnabled then frame.chat:SetHyperlinksEnabled(true) end
    if frame.chat.RegisterForClicks then frame.chat:RegisterForClicks("AnyUp") end
    frame.chat:SetScript("OnHyperlinkClick", function(self, link, text, button) CS:HandleChatHyperlink(link, text, button, self) end)
    frame.chat:SetScript("OnHyperlinkEnter", function(self, link, text) CS:ShowChatHyperlinkTooltip(self, link, text) end)
    frame.chat:SetScript("OnHyperlinkLeave", function() CS:HideChatHyperlinkTooltip("leave") end)
    if frame.chat.EnableMouseWheel then frame.chat:EnableMouseWheel(true) end
    frame.chat:SetScript("OnMouseWheel", function(self, delta)
        if delta and delta > 0 then
            CS:ScrollChat("up", IsShiftKeyDown and IsShiftKeyDown(), "mousewheel")
        else
            CS:ScrollChat("down", IsShiftKeyDown and IsShiftKeyDown(), "mousewheel")
        end
    end)

    frame.channelButton = self:CreateButton(frame, self:GetInputChannelLabel(), 72, 22); frame.channelButton._csChromeSkip=true
    if frame.channelButton.RegisterForClicks then frame.channelButton:RegisterForClicks("AnyUp") end
    frame.channelButton:SetScript("OnClick", function(self, button) if button == "RightButton" then CS:CycleInputChannel() else CS:ShowChannelMenu(self) end end)
    frame.channelButton:SetScript("OnEnter", function(self)
        if ControlTooltip then
            if CS.frameDB and CS.frameDB.channelTooltip == false then return end
            ControlTooltip:SetOwner(self, "ANCHOR_NONE")
            ControlTooltip:ClearAllPoints()
            ControlTooltip:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -6)
            ControlTooltip:SetText(CS:ChromeHex("title",self).."Input channel|r",1,1,1,1,true)
            ControlTooltip:AddLine("Left-click to open/close the channel menu.", 1, 1, 1, true)
            ControlTooltip:AddLine("Right-click to cycle channels quickly.", 0.75, 0.90, 1, true)
            ControlTooltip:AddLine("You can also use /cs channel guild, /cs channel party, etc.", 0.75, 0.90, 1, true)
            ControlTooltip:Show()
        end
        if self.SetBackdropBorderColor then CS:StyleChromeButton(self,true) end
    end)
    frame.channelButton:SetScript("OnLeave", function(self)
        if ControlTooltip then ControlTooltip:Hide() end
        if self.SetBackdropBorderColor then CS:StyleChromeButton(self,false) end
    end)

    frame.input = CreateFrame("EditBox", nil, frame)
    frame.input:SetFontObject(ChatFontNormal)
    frame.input:SetAutoFocus(false)
    frame.input:SetMultiLine(false)
    frame.input:SetTextInsets(6, 6, 0, 0)
    self:ApplyBackdrop(frame.input, theme.input, self:GetInputBorderColor())
    frame.input:SetScript("OnEnterPressed", function(self)
        local text = self:GetText()
        self:SetText("")
        self:ClearFocus()
        CS:SendInput(text)
    end)
    if frame.input.EnableKeyboard then frame.input:EnableKeyboard(true) end
    frame.input:SetScript("OnEscapePressed", function(input)
        CS:HideChatHyperlinkTooltip("escape")
        if CS.DismissTransientMenus and CS:DismissTransientMenus() then return end
        CS:HideChannelMenu()
        if IsShiftKeyDown and IsShiftKeyDown() then input:SetText("") else input:ClearFocus() end
    end)
    frame.input:SetScript("OnKeyDown", function(self, key) if key == "ESCAPE" and IsShiftKeyDown and IsShiftKeyDown() then self:SetText(""); self:HighlightText(0, 0); CS:HideChannelMenu(); self:ClearFocus() end end)
    frame.input:SetScript("OnKeyUp", function(self, key) if key == "ESCAPE" and IsShiftKeyDown and IsShiftKeyDown() then self:SetText(""); self:HighlightText(0, 0); CS:HideChannelMenu(); self:ClearFocus() end end)
    frame.input:SetScript("OnTextChanged", function(self) CS:TryPromoteChannelCommand(self:GetText(), self) end)
    frame.input:SetScript("OnMouseDown", function(self) if CS.frameDB and CS.frameDB.nativeInputMode then CS:OpenNativeInput("") end end)

    frame.rail = CreateFrame("Frame", nil, frame)
    frame.rail.buttons = {}
    local railDefs = {
        { key = "top", kind = "top", tip = "Scroll to top", fn = function() CS:ScrollChat("top", false, "rail") end },
        { key = "up", kind = "up", tip = "Scroll up", fn = function() CS:ScrollChat("up", false, "rail") end },
        { key = "down", kind = "down", tip = "Scroll down", fn = function() CS:ScrollChat("down", false, "rail") end },
        { key = "bottom", kind = "bottom", tip = "Scroll to bottom", fn = function() CS:ScrollChat("bottom", false, "rail") end },
        { key = "blizzemote", kind = "emote", tip = "Open Blizzard chat/emote menu fallback", fn = function(self) CS:OpenDefaultBlizzardChatMenu(self) end },
        { key = "emote", kind = "csemote", tip = "Open ChatSmithing emote, voice, language, and macro menu. Shift-click for Blizzard fallback.", fn = function(self) CS:OpenBlizzardChatMenu(self) end },
    }
    for i, def in ipairs(railDefs) do
        local b = self:CreateButton(frame.rail, "", 24, 22)
        b._csRailKey = def.key; b._csRailLabel = def.tip
        if def.key == "bottom" then
            b._csNotice = b:CreateTexture(nil, "OVERLAY")
            b._csNotice:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
            b._csNotice:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
            b._csNotice:SetWidth(7); b._csNotice:SetHeight(7)
            b._csNotice:SetVertexColor(0.25, 0.80, 1.00, 0)
            b._csNotice:Hide()
        end
        self:ApplyRailIcon(b, def.kind)
        b:SetScript("OnClick", def.fn)
        b:SetScript("OnEnter", function(self)
            if ControlTooltip then
                ControlTooltip:SetOwner(self, "ANCHOR_RIGHT")
                ControlTooltip:SetText(CS:ChromeHex("title",self)..def.tip.."|r",1,1,1,1,true)
                ControlTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function() if ControlTooltip then ControlTooltip:Hide() end end)
        frame.rail.buttons[i] = b
    end

    frame.resize = CreateFrame("Frame", nil, frame)
    frame.resize:SetWidth(16)
    frame.resize:SetHeight(16)
    frame.resize:EnableMouse(true)
    frame.resize.tex = frame.resize:CreateTexture(nil, "ARTWORK")
    frame.resize.tex:SetAllPoints(frame.resize)
    frame.resize.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    frame.resize.lines = {}
    for i = 1, 3 do
        local line = frame.resize:CreateTexture(nil, "ARTWORK")
        line:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
        line:SetVertexColor(0.95, 0.78, 0.30, 0.75)
        frame.resize.lines[i] = line
    end
    frame.resize:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" and not CS.frameDB.locked and frame.StartSizing then CS:BeginMainResize("BOTTOMRIGHT") end
    end)
    frame.resize:SetScript("OnMouseUp", function() CS:EndMainResize() end)

    frame:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" and not CS.frameDB.locked and IsAltKeyDown() and self.StartMoving then self:StartMoving() end
    end)
    frame:SetScript("OnMouseUp", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        CS:SaveGeometry()
    end)
    frame:SetScript("OnSizeChanged", function() CS:RequestMainLayout() end)

    self:LayoutMainWindow()
    self:RefreshTabs()
    self:RefreshMessages()
    if db.shown then frame:Show() else frame:Hide() end
end

function CS:GetHeaderHeight()
    if not self.frameDB or self.frameDB.headerMode == "hidden" then return 0 end
    if self.frameDB.headerMode == "compact" then return 16 end
    return 24
end

function CS:LayoutMainWindow()
    if self._layouting then return end
    self._layouting = true
    local frame = self.mainWindow
    if not frame then self._layouting = nil; return end
    local db = self.frameDB
    local pad = 7
    local headerH = self:GetHeaderHeight()
    local inputH = 28

    if frame.SetClampedToScreen then frame:SetClampedToScreen(not db.allowOffscreen) end
    if frame.chat and frame.chat.SetJustifyH then frame.chat:SetJustifyH(db.messageAlign or "LEFT") end
    local theme = self:GetTheme()
    self:ApplyBackdrop(frame, theme.bg, theme.border)
    if frame.header then self:ApplyBackdrop(frame.header, theme.header, theme.border) end
    if frame.input then self:ApplyBackdrop(frame.input, theme.input, self:GetInputBorderColor()) end

    if headerH > 0 then
        frame.header:Show()
        frame.header:ClearAllPoints()
        frame.header:SetPoint("TOPLEFT", frame, "TOPLEFT", pad, -pad)
        frame.header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -pad, -pad)
        frame.header:SetHeight(headerH)
        self:UpdateConfigButtonStyle()
        local hw = frame.header:GetWidth() or 260
        local showTitle = db.showHeaderTitle ~= false
        frame.header.title:SetText(db.headerMode == "compact" and "CS" or "ChatSmithing")
        local titleTextW = (frame.header.title.GetStringWidth and frame.header.title:GetStringWidth()) or 96
        local titleLeft = (hw - titleTextW) / 2
        local titleRight = titleLeft + titleTextW
        if db.autoHideHeaderTitle ~= false then
            -- Primary behavior: collision detection against actual header controls.
            local leftClusterRight = 2 + (frame.configButton and frame.configButton:GetWidth() or 30) + 12
            local rightClusterLeft = hw - 2
            local buttons = { frame.clearButton, frame.lockButton, frame.searchButton, frame.transcriptButton, frame.historyButton, frame.friendButton }
            for _, b in ipairs(buttons) do
                if b and b.IsShown and b:IsShown() then
                    rightClusterLeft = rightClusterLeft - ((b.GetWidth and b:GetWidth()) or 24) - 4
                end
            end
            if titleLeft < leftClusterRight or titleRight > rightClusterLeft then showTitle = false end
            -- Optional manual threshold. Default is 0, so it does not arbitrary-hide by width.
            local minTitleWidth = tonumber(db.titleMinWidth) or 0
            if minTitleWidth > 0 and hw < minTitleWidth then showTitle = false end
        end
        frame.header.title:SetWidth(math.max(40, hw - 260))
        frame.header.title:ClearAllPoints()
        frame.header.title:SetPoint("CENTER", frame.header, "CENTER", 0, 0)
        if showTitle then frame.header.title:Show() else frame.header.title:Hide() end
        frame.configButton:ClearAllPoints(); frame.configButton:SetPoint("LEFT", frame.header, "LEFT", 2, 0)
        if frame.friendButton then self:UpdateFriendButton() end
        local order = self:NormalizeHeaderButtonOrder()
        local leftAnchor = frame.configButton
        local leftUsed = 36
        for i = 1, table.getn(order) do
            local key = order[i]
            local b = self:GetHeaderButtonByKey(key)
            if b and self:GetHeaderButtonDock(key) == "left" then
                b:ClearAllPoints()
                if self:IsHeaderButtonVisible(key, b) then
                    b:Show(); b:SetPoint("LEFT", leftAnchor, "RIGHT", 4, 0); leftAnchor = b; leftUsed = leftUsed + (b:GetWidth() or 24) + 4
                else b:Hide() end
            end
        end
        local rightAnchor = frame.header
        local first = true
        local rightUsed = 2
        for i = table.getn(order), 1, -1 do
            local key = order[i]
            local b = self:GetHeaderButtonByKey(key)
            if b and self:GetHeaderButtonDock(key) ~= "left" then
                b:ClearAllPoints()
                if self:IsHeaderButtonVisible(key, b) then
                    b:Show()
                    if first then b:SetPoint("RIGHT", frame.header, "RIGHT", -2, 0); first = false
                    else b:SetPoint("RIGHT", rightAnchor, "LEFT", -4, 0) end
                    rightAnchor = b; rightUsed = rightUsed + (b:GetWidth() or 24) + 4
                else b:Hide() end
            end
        end
        if frame.header.title then
            local safeWidth = (hw or 260) - leftUsed - rightUsed - 36
            frame.header.title:SetWidth(math.max(40, safeWidth))
            if safeWidth < 150 and db.autoHideHeaderTitle ~= false then frame.header.title:Hide() elseif showTitle then frame.header.title:Show() end
        end
    else
        frame.header:Hide()
    end

    frame.tabDock:ClearAllPoints()
    frame.tabDock:SetPoint("TOPLEFT", frame, "TOPLEFT", pad, -(pad + headerH + 4))
    frame.tabDock:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -pad, -(pad + headerH + 4))
    frame.tabDock:SetHeight(24)
    self:RefreshTabs()
    local tabH = math.max(22, (frame.tabDock.rows or 1) * (frame.tabDock._csRowHeight or 22))
    frame.tabDock:SetHeight(tabH)

    local railW = 0
    if frame.rail then
        frame.rail:ClearAllPoints()
        frame.rail:SetPoint("TOPLEFT", frame.tabDock, "BOTTOMLEFT", 0, -6)
        frame.rail:SetWidth(26)
        frame.rail:SetHeight(128)
        if db.showScrollRail == false then
            frame.rail:Hide()
            self:UpdateScrollNotice(false)
        else
            local availableRailH = math.max(0, (frame:GetHeight() or db.height or 300) - headerH - tabH - inputH - 34)
            if availableRailH < 42 or (frame:GetWidth() or db.width or 560) < 380 then
                frame.rail:Hide()
                self:UpdateScrollNotice(false)
            else
                frame.rail:Show()
                railW = 30
                local yy = 0
                local maxButtons = math.floor(availableRailH / 24)
                local shownRail = 0
                for i, b in ipairs(frame.rail.buttons or {}) do
                    b:ClearAllPoints()
                    local blocked = (db.emoteRailMode == "single" and b._csRailKey == "blizzemote")
                    if (not blocked) and shownRail < maxButtons then
                        b:SetPoint("TOPLEFT", frame.rail, "TOPLEFT", 0, yy)
                        b:Show(); yy = yy - 24; shownRail = shownRail + 1
                    else
                        b:Hide()
                    end
                end
                self:UpdateScrollNotice(self.scrollPending == true)
            end
        end
    end

    if frame.channelButton then
        frame.channelButton:ClearAllPoints()
        if not self:ShouldShowInputChannel() then
            frame.channelButton:Hide()
        else
            frame.channelButton:Show()
            frame.channelButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", pad, pad)
            frame.channelButton:SetWidth(82)
            frame.channelButton:SetHeight(inputH)
            self:UpdateChannelButton()
        end
    end
    if not self.LayoutInputPlus or db.nativeInputMode then
    frame.input:ClearAllPoints()
    if frame.channelButton and self:ShouldShowInputChannel() then
        frame.input:SetPoint("BOTTOMLEFT", frame.channelButton, "BOTTOMRIGHT", 5, 0)
    else
        frame.input:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", pad, pad)
    end
    frame.input:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(pad + 32), pad)
    frame.input:SetHeight(inputH)
    end

    frame.chat:ClearAllPoints()
    frame.chat:SetPoint("TOPLEFT", frame.tabDock, "BOTTOMLEFT", 2 + railW, -6)
    frame.chat:SetPoint("BOTTOMRIGHT", frame.input, "TOPRIGHT", -2, 6)

    frame.resize:ClearAllPoints()
    frame.resize:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -5, 5)
    local rstyle = string.lower(tostring(db.resizeHandleStyle or "grip"))
    if rstyle == "hidden" or db.locked then
        frame.resize:Hide()
    else
        frame.resize:Show()
        if rstyle == "minimal" then frame.resize:SetWidth(10); frame.resize:SetHeight(10)
        elseif rstyle == "square" then frame.resize:SetWidth(14); frame.resize:SetHeight(14)
        elseif rstyle == "corner" then frame.resize:SetWidth(16); frame.resize:SetHeight(16)
        elseif rstyle == "blizzard" or rstyle == "tech" then frame.resize:SetWidth(18); frame.resize:SetHeight(18)
        else frame.resize:SetWidth(18); frame.resize:SetHeight(14) end
        local lines = frame.resize.lines or {}
        for i = 1, 3 do if lines[i] then lines[i]:Hide() end end
        if frame.resize.tex then frame.resize.tex:Hide() end
        if rstyle == "blizzard" then
            if frame.resize.SetBackdrop then frame.resize:SetBackdrop(nil) end
            if frame.resize.tex then frame.resize.tex:Show(); frame.resize.tex:SetVertexColor(unpack(self:GetChromePalette("chat").icon)) end
        else
            if frame.resize.tex then frame.resize.tex:Hide() end
            if frame.resize.SetBackdrop then frame.resize:SetBackdrop(nil) end
            local cr = (theme.activeBorder and theme.activeBorder[1]) or 0.95
            local cg = (theme.activeBorder and theme.activeBorder[2]) or 0.78
            local cb = (theme.activeBorder and theme.activeBorder[3]) or 0.30
            for i = 1, 3 do
                local line = lines[i]
                if line then
                    line:ClearAllPoints(); line:SetVertexColor(cr, cg, cb, 0.90); line:Show()
                    if rstyle == "minimal" then
                        if i == 1 then line:SetWidth(12); line:SetHeight(2); line:SetPoint("BOTTOMRIGHT", frame.resize, "BOTTOMRIGHT", -2, 2) else line:Hide() end
                    elseif rstyle == "square" then
                        line:SetWidth(10); line:SetHeight(i == 1 and 2 or 10)
                        if i == 1 then line:SetPoint("BOTTOMRIGHT", frame.resize, "BOTTOMRIGHT", -2, 2)
                        elseif i == 2 then line:SetPoint("BOTTOMRIGHT", frame.resize, "BOTTOMRIGHT", -2, 2)
                        else line:SetWidth(2); line:SetHeight(10); line:SetPoint("BOTTOMRIGHT", frame.resize, "BOTTOMRIGHT", -10, 2) end
                    elseif rstyle == "corner" then
                        if i == 1 then line:SetWidth(13); line:SetHeight(2); line:SetPoint("BOTTOMRIGHT", frame.resize, "BOTTOMRIGHT", -2, 2)
                        elseif i == 2 then line:SetWidth(2); line:SetHeight(13); line:SetPoint("BOTTOMRIGHT", frame.resize, "BOTTOMRIGHT", -2, 2)
                        else line:Hide() end
                    else
                        line:SetWidth(5 + (i * 4)); line:SetHeight(2); line:SetPoint("BOTTOMRIGHT", frame.resize, "BOTTOMRIGHT", -2, 2 + ((i - 1) * 4))
                    end
                end
            end
        end
    end
    self:UpdateNativeInputMode()
    self._layouting = nil
    if self.transcriptFrame and self.transcriptFrame:IsShown() then self:RenderTranscriptTabs() end
end

function CS:GetTabWidth(label)
    local db = self.frameDB
    local w = (string.len(label or "") * 7) + 24
    return CS_Clamp(w, db.tabMinWidth or 58, db.tabMaxWidth or 128)
end

function CS:RefreshChatActivityTabs()
    if not self.tabActivityDirty or self._batchingClientChat then return end
    self.tabActivityDirty=nil
    self:RefreshTabs()
end

function CS:RefreshTabs()
    self.tabActivityDirty=nil
    local frame = self.mainWindow
    if not frame or not frame.tabDock then return end
    local dock = frame.tabDock
    local available = math.max(100, dock:GetWidth() or self.frameDB.width)
    local x, y = 0, 0
    local row = 1
    local rowHeight = 22
    local maxRows = self.frameDB.tabMaxRows or 3

    for i, tab in ipairs(self.tabs) do
        local btn = dock.buttons[i]
        if not btn then
            btn = self:CreateButton(dock, tab.name, 60, rowHeight); btn._csChromeSkip=true
            if btn.RegisterForClicks then btn:RegisterForClicks("AnyUp") end
            btn:SetMovable(false)
            btn:SetScript("OnMouseDown", function(self, button)
                if button == "LeftButton" and not (CS.frameDB and CS.frameDB.tabDragLocked) then
                    CS._tabDragStart = self.tabId
                    CS._tabDragStartedAt = GetTime and GetTime() or 0
                end
            end)
            btn:SetScript("OnMouseUp", function(self, button)
                if button == "RightButton" then CS:ShowTabMenu(self.tabId, self); return end
                if button ~= "LeftButton" then return end
                local start = CS._tabDragStart
                CS._tabDragStart = nil
                local focus = GetMouseFocus and GetMouseFocus() or nil
                if start and focus and focus.tabId and focus.tabId ~= start and not (CS.frameDB and CS.frameDB.tabDragLocked) then
                    CS:MoveTabTo(start, focus.tabId)
                else
                    CS:SetActiveTab(self.tabId)
                end
            end)
            btn:SetScript("OnClick", nil)
            dock.buttons[i] = btn
        end
        btn.tabId = tab.id
        local label = tab.name
        local isUnread = self.unread[tab.id] and self.unread[tab.id] > 0
        local hasWatch = self.watchUnread and self.watchUnread[tab.id] and self.watchUnread[tab.id] > 0
        if isUnread and self:ShouldShowTabUnread(tab.id) then
            local ncolor = (self:GetTheme() and self:GetTheme().notifyText) or "|cff80c8ff"
            local number=self:GetTabUnreadLabel(tab.id)
            label = ncolor .. label .. " (" .. number .. (number:find("|c",1,true) and ncolor or "") .. ")|r"
        end
        if hasWatch and not (self.forge and self.forge.notifications.hideTabExclamation) then
            label = self:ChromeHex("notice",frame).."!|r " .. label
        end
        btn.text:SetText(label)
        local widthLabel = tab.name
        if isUnread and self:ShouldShowTabUnread(tab.id) then widthLabel = widthLabel .. " (" .. self:GetTabUnreadLabel(tab.id,true) .. ")" end
        if hasWatch and not (self.forge and self.forge.notifications.hideTabExclamation) then widthLabel = "! " .. widthLabel end
        local w = self:GetTabWidth(widthLabel)
        if x + w > available and x > 0 and row < maxRows then
            row = row + 1
            x = 0
            y = y - rowHeight
        elseif x + w > available and x > 0 and row >= maxRows then
            -- Max visible rows means overflow tabs are hidden instead of spilling over or stacking badly.
            btn:Hide()
            btn._csOverflowHidden = true
            -- continue to next tab without advancing x
        end
        if btn._csOverflowHidden then
            btn._csOverflowHidden = nil
        else
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", dock, "TOPLEFT", x, y)
        btn:SetWidth(w)
        local theme = self:GetTheme()
        if tab.id == self.frameDB.activeTab then
            local ac = CS_CopyTable(theme.active); ac[4] = self.frameDB.tabActiveAlpha or ac[4] or 1
            self:ApplyBackdrop(btn, ac, theme.activeBorder)
            if btn.text and btn.text.SetTextColor then self:SetChromeText(btn.text,"tabActive",btn) end
        elseif self.unread[tab.id] and self.unread[tab.id] > 0 then
            self:ApplyBackdrop(btn, theme.unread, theme.unreadBorder)
            if btn.text and btn.text.SetTextColor then self:SetChromeText(btn.text,"notice",btn) end
        else
            local ic = CS_CopyTable(theme.inactive); ic[4] = self.frameDB.tabInactiveAlpha or ic[4] or 0.82
            self:ApplyBackdrop(btn, ic, theme.border)
            if btn.text and btn.text.SetTextColor then self:SetChromeText(btn.text,"tabText",btn) end
        end
        btn:Show()
        x = x + w + 3
        end
    end
    for i = table.getn(self.tabs) + 1, table.getn(dock.buttons) do
        if dock.buttons[i] then dock.buttons[i]:Hide() end
    end
    dock.rows = row
end

function CS:SetActiveTab(tabId)
    if not tabId or not self.db.tabs[tabId] or self.db.tabs[tabId].shown == false then return false end
    self:HideChatHyperlinkTooltip("tab-change")
    self._scrollRestoreTarget = nil
    self.frameDB.activeTab = tabId
    self.unread[tabId] = 0
    self.watchUnread = self.watchUnread or {}
    self.watchUnread[tabId] = 0
    self:RefreshTabs()
    self.userScrolledUp = false
    self:RefreshMessages(true)
    return true
end

function CS:GetChatScrollOffset()
    local chat = self.mainWindow and self.mainWindow.chat
    if not chat then return nil end
    if chat.GetCurrentScroll then
        local ok, value = pcall(chat.GetCurrentScroll, chat)
        if ok then return tonumber(value) end
    end
    return nil
end

function CS:SetChatScrollOffset(value)
    local chat = self.mainWindow and self.mainWindow.chat
    if not chat or not value then return end
    if chat.SetScrollOffset then pcall(chat.SetScrollOffset, chat, value) end
end

function CS:IsChatAtBottom()
    local chat = self.mainWindow and self.mainWindow.chat
    if not chat then return true end
    if chat.AtBottom then
        local ok, result = pcall(chat.AtBottom, chat)
        if ok and result then return true end
    end
    local offset = self:GetChatScrollOffset()
    if offset ~= nil then return offset <= 0 end
    return false
end

function CS:MaybeClearScrollNotice(force)
    if force or self:IsChatAtBottom() then
        self.userScrolledUp = false
        self.scrollPending = false
        self:UpdateScrollNotice(false)
    end
end

function CS:ScheduleScrollOffsetRestore(targetOffset, reason)
    targetOffset = tonumber(targetOffset or 0)
    if not targetOffset or targetOffset <= 0 then return end
    if not self._scrollRestoreFrame then
        self._scrollRestoreFrame = CreateFrame("Frame")
    end
    self._scrollRestoreTarget = targetOffset
    self._scrollRestoreTicks = 2
    self._scrollRestoreReason = reason
    self._scrollRestoreFrame:SetScript("OnUpdate", function(frame)
        if not CS._scrollRestoreTarget or not CS.mainWindow or not CS.mainWindow.chat then
            frame:SetScript("OnUpdate", nil)
            return
        end
        CS:SetChatScrollOffset(CS._scrollRestoreTarget)
        CS._scrollRestoreTicks = (CS._scrollRestoreTicks or 1) - 1
        if CS._scrollRestoreTicks <= 0 then
            frame:SetScript("OnUpdate", nil)
            CS._scrollRestoreTarget = nil
            CS._scrollRestoreReason = nil
            CS:UpdateScrollNotice(CS.scrollPending == true)
        end
    end)
end

function CS:ScrollChat(action, modified, reason)
    local chat = self.mainWindow and self.mainWindow.chat
    if not chat then return end
    self:HideChatHyperlinkTooltip(reason or "chat-scroll")
    action = tostring(action or "")

    if action == "top" or (action == "up" and modified) then
        if chat.ScrollToTop then chat:ScrollToTop() end
        self.userScrolledUp = true
    elseif action == "bottom" or (action == "down" and modified) then
        self._scrollRestoreTarget = nil
        if chat.ScrollToBottom then chat:ScrollToBottom() end
        if chat.ScrollDown then chat:ScrollDown() end
        self.userScrolledUp = false
        self.scrollPending = false
        self:UpdateScrollNotice(false)
        return
    elseif action == "up" then
        if chat.ScrollUp then chat:ScrollUp() end
        self.userScrolledUp = true
    elseif action == "down" then
        if chat.ScrollDown then chat:ScrollDown() end
    end

    if self:IsChatAtBottom() then
        self.userScrolledUp = false
        self.scrollPending = false
        self:UpdateScrollNotice(false)
    else
        self.userScrolledUp = true
        self:UpdateScrollNotice(self.scrollPending == true)
    end
end

function CS:AppendActiveLinePreserveScroll(item)
    local chat = self.mainWindow and self.mainWindow.chat
    if not chat then return end
    if self.IsForgeRecordVisible and not self:IsForgeRecordVisible(self.frameDB.activeTab,item) then return end
    local oldOffset = self:GetChatScrollOffset()
    local list = self.messages[self.frameDB.activeTab] or {}
    self:RebuildSearchMatches(true)
    local renderLine = self:GetRenderableLine(item)
    renderLine = self:ApplyFilterLineMarker(renderLine, item)
    renderLine = self:ApplySearchLineMarker(renderLine, table.getn(list))
    local r, g, b = self:GetLineRenderRGB(item)
    self:PaintChatMessage(chat, item, CS_SoftenLongRuns(renderLine), r, g, b)
    if oldOffset and oldOffset > 0 then
        local targetOffset = oldOffset + 1
        self:SetChatScrollOffset(targetOffset)
        self:ScheduleScrollOffsetRestore(targetOffset, "append")
    end
end

function CS:UpdateScrollNotice(active)
    local frame = self.mainWindow
    if not frame or not frame.rail then return end
    local theme = self:GetTheme()
    active = active and self.scrollPending and self.userScrolledUp
    for _, b in ipairs(frame.rail.buttons or {}) do
        if b and b._csRailKey == "bottom" then
            -- Keep the normal rail styling stable; use a separate small blinking dot as the reminder.
            self:StyleChromeButton(b,false)
            self:ApplyRailIcon(b, "bottom")
            if b._csNotice then
                if active then
                    b._csNotice:Show()
                    b._csPulse = 0
                    b:SetScript("OnUpdate", function(self, elapsed)
                        self._csPulse = (self._csPulse or 0) + (elapsed or 0)
                        local phase = math.abs(math.sin((self._csPulse or 0) * 4.0))
                        self._csNotice:SetVertexColor(0.25, 0.80, 1.00, 0.18 + phase * 0.52)
                    end)
                else
                    b._csNotice:SetVertexColor(0.25, 0.80, 1.00, 0)
                    b._csNotice:Hide()
                    b:SetScript("OnUpdate", nil)
                end
            end
        end
    end
end

function CS:RefreshMessages(forceBottom)
    self:HideChatHyperlinkTooltip("refresh")
    local frame = self.mainWindow
    if not frame or not frame.chat then return end
    local tabId = self.frameDB.activeTab
    local shouldBottom = forceBottom or not self.userScrolledUp
    local oldOffset = nil
    if not shouldBottom then oldOffset = self:GetChatScrollOffset() end
    if frame.chat.Hide and frame.chat.Show then frame.chat:Hide(); frame.chat:Show() end
    frame.chat:Clear()
    local list = self.messages[tabId] or {}
    self:RebuildSearchMatches(false)
    if self.ApplyForgeFont and self.forge then self:ApplyForgeFont(frame.chat)
    elseif frame.chat.SetFontObject then frame.chat:SetFontObject(ChatFontNormal) end
    frame.chat:Show()
    for i = 1, table.getn(list) do
        local item = list[i]
        if not self.IsForgeRecordVisible or self:IsForgeRecordVisible(tabId,item) then
        local line = self:GetRenderableLine(item)
        line = self:ApplyFilterLineMarker(line, item)
        line = self:ApplySearchLineMarker(line, i)
        local r, g, b = self:GetLineRenderRGB(item)
        self:PaintChatMessage(frame.chat, item, CS_SoftenLongRuns(line), r, g, b)
        end
    end
    if shouldBottom then
        frame.chat:ScrollToBottom()
        if frame.chat.ScrollDown then frame.chat:ScrollDown() end
        self.userScrolledUp = false
        self.scrollPending = false
        self:UpdateScrollNotice(false)
    elseif oldOffset and oldOffset > 0 then
        self:SetChatScrollOffset(oldOffset)
        self:ScheduleScrollOffsetRestore(oldOffset, "refresh")
        self.userScrolledUp = true
        self:UpdateScrollNotice(self.scrollPending == true)
    else
        self:MaybeClearScrollNotice()
    end
end

function CS:ScheduleMessageRefresh()
    if not self.mainWindow or self._refreshPending then return end
    self._refreshPending = true
    local f = self.mainWindow
    f:SetScript("OnUpdate", function(frame)
        if CS._mainResizeActive then CS._resizeNeedsRefresh=true; return end
        local tooltip, owner = CS._csHyperlinkTooltipFrame, CS._csHyperlinkTooltipOwner
        if tooltip then
            if owner and owner:IsVisible() and tooltip:IsShown() and tooltip.GetOwner and tooltip:GetOwner() == owner then return end
            CS:HideChatHyperlinkTooltip("refresh")
        end
        frame:SetScript("OnUpdate", nil)
        CS._refreshPending = nil
        CS:RefreshMessages()
    end)
end

function CS:TryOpenWIMWhisper(target)
    target = tostring(target or "")
    if target == "" then return false end
    local wim = _G.WIM or _G.WIM3
    if wim and wim.db and wim.db.enabled == false then return false end
    local function focusWin(win)
        if type(win) ~= "table" and type(win) ~= "userdata" then return false end
        if win.Pop then pcall(win.Pop, win, true) end
        if win.Show then pcall(win.Show, win) end
        if win.IsVisible and not win:IsVisible() then return false end
        local box = win.widgets and win.widgets.msg_box or (win.GetName and _G[win:GetName() .. "MsgBox"])
        if box and box.SetFocus then
            if box.setText ~= nil then box.setText = 1 end
            return pcall(box.SetFocus, box)
        end
        return win.IsShown and win:IsShown() or false
    end
    -- WIM 3.3.7 places these APIs on the WIM namespace because its files use setfenv(1, WIM).
    if wim and type(wim.GetWhisperWindowByUser) == "function" then
        local ok, win = pcall(wim.GetWhisperWindowByUser, target)
        if ok and focusWin(win) then return true end
    end
    if wim and type(wim.CreateWhisperWindow) == "function" then
        local ok, win = pcall(wim.CreateWhisperWindow, target)
        if ok and focusWin(win) then return true end
    end
    if type(_G.GetWhisperWindowByUser) == "function" then
        local ok, win = pcall(_G.GetWhisperWindowByUser, target)
        if ok and focusWin(win) then return true end
    end
    local calls = { "ShowWhisper", "ShowConversation", "CreateWhisper", "OpenWhisper", "StartConversation" }
    if wim then
        for _, name in ipairs(calls) do
            if type(wim[name]) == "function" then
                local previousFocus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
                local ok, win = pcall(wim[name], wim, target)
                if ok then
                    if focusWin(win) then return true end
                    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
                    if focus and focus ~= previousFocus then return true end
                end
            end
        end
    end
    return false
end

function CS:TryPromoteChannelCommand(text, edit)
    if not text or not edit or edit._csPromotingChannel then return false end
    local wcmd, wtarget = string.match(text, "^/(%S+)%s+([^%s]+)%s$")
    if wcmd then
        local lw = string.lower(wcmd)
        if lw == "w" or lw == "whisper" or lw == "t" or lw == "tell" then
            edit._csPromotingChannel = true
            self:SetInputChannel("WHISPER:" .. tostring(wtarget), true)
            self:TryOpenWIMWhisper(wtarget)
            edit:SetText("")
            edit._csPromotingChannel = nil
            return true
        end
    end
    local cmd = string.match(text, "^/(%S+)%s$")
    if not cmd then return false end
    local target
    local lcmd = string.lower(cmd)
    if lcmd == "s" or lcmd == "say" then target = "SAY" end
    if lcmd == "y" or lcmd == "yell" then target = "YELL" end
    if lcmd == "g" or lcmd == "guild" then target = "GUILD" end
    if lcmd == "o" or lcmd == "officer" then target = "OFFICER" end
    if lcmd == "p" or lcmd == "party" then target = "PARTY" end
    if lcmd == "r" or lcmd == "raid" then target = "RAID" end
    if lcmd == "rw" or lcmd == "raidwarning" then target = "RAID_WARNING" end
    if lcmd == "bg" or lcmd == "battleground" then target = "BATTLEGROUND" end
    if tonumber(lcmd) then target = "CHANNEL:" .. tostring(tonumber(lcmd)) end
    if not target then return false end
    edit._csPromotingChannel = true
    self:SetInputChannel(target, true)
    edit:SetText("")
    edit._csPromotingChannel = nil
    return true
end

function CS:InsertTextIntoEditBox(edit, text)
    text = tostring(text or "")
    if not edit or text == "" then return false end
    if edit.Insert then
        local ok = pcall(edit.Insert, edit, text)
        if ok then return true end
    end
    if edit.GetText and edit.SetText then
        local oldText = edit:GetText() or ""
        local pos = 0
        if edit.GetCursorPosition then pos = edit:GetCursorPosition() or string.len(oldText) end
        if pos < 0 then pos = 0 end
        if pos > string.len(oldText) then pos = string.len(oldText) end
        local before = string.sub(oldText, 1, pos)
        local after = string.sub(oldText, pos + 1)
        edit:SetText(before .. text .. after)
        if edit.SetCursorPosition then edit:SetCursorPosition(pos + string.len(text)) end
        return true
    end
    return false
end

function CS:GetFocusedChatEditBox()
    local custom = self.mainWindow and self.mainWindow.input
    if custom and custom.HasFocus and custom:HasFocus() then return custom, "custom" end

    local native = self.GetNativeEditBox and self:GetNativeEditBox() or nil
    if native and native.HasFocus and native:HasFocus() then return native, "native" end

    if ChatEdit_GetActiveWindow then
        local ok, edit = pcall(ChatEdit_GetActiveWindow)
        if ok and edit then return edit, "blizzard" end
    end

    local candidates = { _G.ChatFrameEditBox, _G.ChatFrame1EditBox, _G.DEFAULT_CHAT_FRAME and _G.DEFAULT_CHAT_FRAME.editBox }
    for _, edit in ipairs(candidates) do
        if edit and edit.HasFocus and edit:HasFocus() then return edit, "blizzard" end
    end
    return nil, nil
end

-- Bags, equipment, tradeskills and native chat links call the client's global
-- inserter. Only claim it while the visible CS draft actually owns focus.
function CS:InstallChatLinkBridge()
    local previous=_G.ChatEdit_InsertLink
    if type(previous)~="function" or previous==self._chatLinkBridge then return end
    local bridge=function(text,...)
        local edit=CS.mainWindow and CS.mainWindow.input
        if type(text)=="string" and text~="" and CS.frameDB and not CS.frameDB.nativeInputMode and edit and edit:IsVisible() and edit:HasFocus() then
            if CS:InsertTextIntoEditBox(edit," "..text) then return true end
        end
        return previous(text,...)
    end
    self._chatLinkBridge=bridge;_G.ChatEdit_InsertLink=bridge
end

function CS:InsertChatLinkText(text)
    text = tostring(text or "")
    if text == "" then return false, "empty" end

    -- v1.02.065: prefer the editbox that actually has focus. Calling ChatEdit_InsertLink
    -- first can insert into Blizzard while the ChatSmithing editbox is active, which feels like
    -- the link vanished or went to the wrong place.
    local edit, owner = self:GetFocusedChatEditBox()
    if edit and self:InsertTextIntoEditBox(edit, text) then return true, owner or "focused" end

    if ChatEdit_InsertLink then
        local ok, inserted = pcall(ChatEdit_InsertLink, text)
        if ok and inserted then return true, "chatlink" end
    end
    return false, "no-active-editbox"
end

function CS:HideChatHyperlinkTooltip(reason)
    local link = self._csHyperlinkTooltipLink
    local text = self._csHyperlinkTooltipText
    local tooltip, owner = self._csHyperlinkTooltipFrame, self._csHyperlinkTooltipOwner
    self._csHyperlinkTooltipLink = nil
    self._csHyperlinkTooltipText = nil
    self._csHyperlinkTooltipOwner = nil
    self._csHyperlinkTooltipFrame = nil
    local achievement = self.achievementHoverTooltip
    if achievement and achievement:IsShown() then achievement:Hide() end
    -- The shared tooltip may have been reassigned to another frame.
    if tooltip and tooltip ~= achievement and tooltip:IsShown() and owner and tooltip.GetOwner and tooltip:GetOwner() == owner then
        tooltip:Hide()
    end
    if reason and link then self:RememberLinkDebug("tooltip-hide", link, text, reason) end
end

function CS:PrepareChatHyperlinkTooltip(owner)
    self:HideChatHyperlinkTooltip("replace")
    if GameMenuFrame and GameMenuFrame:IsShown() then return end
    return owner or UIParent
end

local function CS_HideTooltipForOwner(owner)
    if CS._csHyperlinkTooltipOwner == owner then CS:HideChatHyperlinkTooltip("owner-left") end
end

function CS:TrackChatHyperlinkTooltip(tooltip, owner, link, text)
    self._csHyperlinkTooltipFrame, self._csHyperlinkTooltipOwner = tooltip, owner
    self._csHyperlinkTooltipLink, self._csHyperlinkTooltipText = link, text
    if owner ~= UIParent and owner.HookScript and not owner._csHyperlinkTooltipHooks then
        owner:HookScript("OnLeave", CS_HideTooltipForOwner)
        owner:HookScript("OnHide", CS_HideTooltipForOwner)
        owner._csHyperlinkTooltipHooks = true
    end
end

function CS:InstallChatHyperlinkEscapeHooks()
    local function dismiss() CS:HideChatHyperlinkTooltip("escape") end
    if hooksecurefunc then
        if ToggleGameMenu then hooksecurefunc("ToggleGameMenu", dismiss) end
        if ChatEdit_OnEscapePressed then hooksecurefunc("ChatEdit_OnEscapePressed", dismiss) end
    end
    if GameMenuFrame and GameMenuFrame.HookScript then GameMenuFrame:HookScript("OnShow", dismiss) end
end

function CS:RememberLinkDebug(action, link, text, note)
    if not self.frameDB or self.frameDB.colorDebug ~= true then return end
    local kind = CS_LinkKind(link)
    self:RememberColorDebug("link", text or link, { source = "hyperlink", decision = tostring(action or "link"), note = tostring(kind or "") .. (note and (":" .. tostring(note)) or "") })
end

function CS:HandleChatHyperlink(link, text, button, owner)
    if not link then return end
    link = tostring(link or "")
    text = text or link
    button = button or "LeftButton"
    owner = owner or (self.mainWindow and self.mainWindow.chat) or DEFAULT_CHAT_FRAME or UIParent

    if self.HandleEvolutionCombatHyperlink and self:HandleEvolutionCombatHyperlink(owner, link, text, button) then return end

    if string.match(link, "^csnpc:") then
        if self.HandleNPCDialogueLink then self:HandleNPCDialogueLink(link, owner)
        else self:ForgeStatus("Enable NPC dialogue under Integration & settings > Feature modules, then reload.", false) end
        return
    end
    local url = string.match(link, "^csurl:(.+)$")
    if url then
        if self.frameDB and self.frameDB.clickableURLs == false then return end
        if IsModifiedClick and IsModifiedClick("CHATLINK") then self:InsertChatLinkText(url)
        else self:ShowURLCopy(url) end
        return
    end

    local chan = string.match(link, "^cschan:(.+)$")
    if chan then
        local existing = ""
        if self.mainWindow and self.mainWindow.input and self.mainWindow.input.GetText then existing = self.mainWindow.input:GetText() or "" end
        self:SetInputChannel(chan, true)
        self:OpenInput(existing)
        self:RememberLinkDebug("channel-select", link, text, chan)
        return
    end

    local player = string.match(link, "^csplayer:(.+)$") or string.match(link, "^player:([^:]+)")
    if player then
        player = string.gsub(tostring(player), "^%s+", "")
        player = string.gsub(player, "%s+$", "")
        local messageID = button == "RightButton" and IsControlKeyDown and IsControlKeyDown()
            and tonumber(link:match(":csmsg:(%d+)$"))
        if messageID and self:ShowChatMessageActions(owner, messageID, player) then return end
        -- All pieces of a decorated name insert the same player name.
        if IsModifiedClick and IsModifiedClick("CHATLINK") then
            local ok, dest = self:InsertChatLinkText(player)
            if ok then
                self:RememberLinkDebug("shift-insert", link, player, dest)
                return
            end
        end

        if button == "RightButton" then
            self:HideChatHyperlinkTooltip("player-menu")
            local chatFrame = DEFAULT_CHAT_FRAME or _G.ChatFrame1
            local ok = SetItemRef and pcall(SetItemRef, "player:" .. player, text, button, chatFrame)
            if not ok and FriendsFrame_ShowDropdown then
                ok = pcall(FriendsFrame_ShowDropdown, player, 1, nil, nil, chatFrame)
            end
            if ok then
                self:RememberLinkDebug("player-menu", link, text, player)
            end
            return
        end
        self.lastWhisperTarget = player
        if self:TryOpenWIMWhisper(player) then return end
        -- Set the native recipient without parsing a synthetic /w or replacing a draft.
        self:SetInputChannel("WHISPER:" .. player, true, true)
        self:OpenInput()
        self:RememberLinkDebug("player-whisper", link, text, player)
        return
    end

    -- Shift-click should insert normal Blizzard links into the editbox that actually has focus.
    if IsModifiedClick and IsModifiedClick("CHATLINK") then
        local ok, dest = self:InsertChatLinkText(text)
        if ok then
            self:RememberLinkDebug("shift-insert", link, text, dest)
            return
        end
    end

    -- Non-ChatSmithing links must be handed back to Blizzard. Without this, item, spell,
    -- quest, achievement, enchant, trade, and other normal chat links look clickable but do nothing.
    if SetItemRef then
        local ok = pcall(SetItemRef, link, text, button, owner)
        if ok then
            self:RememberLinkDebug("setitemref", link, text, button)
            return
        end
    end
    if string.match(link, "^achievement:") then
        self:ShowChatHyperlinkTooltip(owner, link, text)
        return
    end
    if GameTooltip and GameTooltip.SetOwner and GameTooltip.SetHyperlink then
        local ok = pcall(function()
            GameTooltip:SetOwner(owner or UIParent, "ANCHOR_CURSOR")
            GameTooltip:SetHyperlink(link)
            GameTooltip:Show()
        end)
        if ok then
            self:RememberLinkDebug("tooltip-fallback", link, text, nil)
            return
        end
    end
    self:RememberLinkDebug("unhandled", link, text, button)
end

-- Original GameTooltip achievement previews can lack completion line 3.
-- TipTacItemRef 10.02.27 assumes that line is non-nil in its SetHyperlink hook.
-- Use one CS-owned, data-only hover preview; full clicks still use SetItemRef.
function CS:ShowAchievementHyperlinkTooltip(owner, link, text)
    owner = self:PrepareChatHyperlinkTooltip(owner)
    if not owner then return end
    local id = tonumber(string.match(link or "", "^achievement:(%d+):"))
    if not id or id < 1 or id > 10000000 then return end
    local tip = self.achievementHoverTooltip
    if not tip then
        tip = CreateFrame("GameTooltip", "ChatSmithing_AchievementHover", UIParent, "GameTooltipTemplate")
        self.achievementHoverTooltip = tip
        tip:SetFrameStrata("TOOLTIP")
    end
    tip:SetOwner(owner, "ANCHOR_CURSOR")
    tip:ClearLines()
    local ok, _, title, points, completed, month, day, year, description
    if type(GetAchievementInfo) == "function" then
        ok, _, title, points, completed, month, day, year, description = pcall(GetAchievementInfo, id)
    end
    if not ok or type(title) ~= "string" or title == "" then
        title = CS_StripChatCodes(text or "Achievement")
        if title == "" or title == link then title = "Achievement " .. tostring(id) end
    end
    tip:AddLine(title, 1, 0.82, 0)
    if type(points) == "number" then tip:AddLine(tostring(points) .. " achievement points", 0.8, 0.85, 0.95) end
    if ok and type(description) == "string" and description ~= "" then tip:AddLine(description, 1, 1, 1, true) end
    -- Do not label another player's linked achievement using our own completion API.
    tip:AddLine("Click to view the full achievement.", 0.55, 0.8, 1, true)
    tip:Show()
    self:TrackChatHyperlinkTooltip(tip, owner, link, text)
    self:RememberLinkDebug("achievement-preview", link, text, nil)
    return true
end

function CS:ShowChatHyperlinkTooltip(owner, link, text)
    if not link then return end
    link = tostring(link or "")
    -- v1.02.065: optional hover previews for normal Blizzard links. Click behavior stays active
    -- even when hover previews are disabled.
    if self.frameDB and self.frameDB.hyperlinkTooltip == false then
        self:HideChatHyperlinkTooltip("disabled")
        return
    end
    if string.match(link, "^achievement:") then return self:ShowAchievementHyperlinkTooltip(owner, link, text) end
    owner = self:PrepareChatHyperlinkTooltip(owner)
    if not owner or not GameTooltip or not GameTooltip.SetHyperlink then return end
    -- ChatSmithing's virtual channel/player links use click behavior and do not need noisy hover text.
    if string.match(link, "^cschan:") or string.match(link, "^csplayer:") or string.match(link, "^player:") or string.match(link, "^csurl:") or string.match(link, "^csnpc:") or string.match(link, "^cscombatunit:") then return end
    local ok = pcall(function()
        GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
        GameTooltip:SetHyperlink(link)
        GameTooltip:Show()
    end)
    if ok then
        self:TrackChatHyperlinkTooltip(GameTooltip, owner, link, text)
        self:RememberLinkDebug("tooltip", link, text, nil)
    else
        if GameTooltip.GetOwner and GameTooltip:GetOwner() == owner then GameTooltip:Hide() end
        self:RememberLinkDebug("tooltip-failed", link, text, nil)
    end
end

function CS:ReanchorBlizzardDropDown(anchor)
    anchor = anchor or (self.mainWindow and self.mainWindow.railButtons and self.mainWindow.railButtons.blizzemote) or (self.mainWindow and self.mainWindow.channelButton) or UIParent
    local lists = { _G.DropDownList1, _G.DropDownList2, _G.DropDownList3, _G.ChatMenu }
    for _, list in ipairs(lists) do
        if list and list.IsShown and list:IsShown() and list.ClearAllPoints then
            pcall(list.ClearAllPoints, list)
            pcall(list.SetPoint, list, "TOPLEFT", anchor, "TOPRIGHT", 5, 0)
            if list.SetClampedToScreen then pcall(list.SetClampedToScreen, list, true) end
        end
    end
end

function CS:StartBlizzardDropdownDock(anchor)
    if not self.blizzDockFrame then
        self.blizzDockFrame = CreateFrame("Frame", nil, UIParent)
    end
    local f = self.blizzDockFrame
    f.anchor = anchor
    f.elapsed = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = (self.elapsed or 0) + (elapsed or 0)
        CS:ReanchorBlizzardDropDown(self.anchor)
        if self.elapsed > 0.75 then self:SetScript("OnUpdate", nil) end
    end)
end

function CS:OpenDefaultBlizzardChatMenu(anchor)
    anchor = anchor or (self.mainWindow and self.mainWindow.railButtons and self.mainWindow.railButtons.blizzemote) or UIParent
    local opened = false
    -- Last explicit dropdown attempts before falling back to Blizzard's button script.
    if ToggleDropDownMenu then
        local candidates = { _G.ChatFrameMenuButtonDropDown, _G.ChatFrameMenuDropDown, _G.ChatMenu, _G.ChatFrameMenu }
        for _, dd in ipairs(candidates) do
            if dd then
                local ok = pcall(ToggleDropDownMenu, 1, nil, dd, anchor, 0, 0)
                if ok then opened = true; break end
            end
        end
    end
    if (not opened) and ChatFrameMenuButton then
        local click = ChatFrameMenuButton:GetScript("OnClick")
        if click then
            local ok = pcall(click, ChatFrameMenuButton, "LeftButton")
            if ok then opened = true end
        end
        if (not opened) and ChatFrameMenuButton.Click then
            local ok = pcall(ChatFrameMenuButton.Click, ChatFrameMenuButton)
            if ok then opened = true end
        end
    end
    if opened then
        self:ReanchorBlizzardDropDown(anchor)
        self:StartBlizzardDropdownDock(anchor)
        return
    end
    self:OpenInput("/em ")
end

function CS:OpenBlizzardChatMenu(anchor)
    -- ChatSmithing gets priority. Hold Shift, or use /cs blizzemote, for Blizzard's default menu.
    if IsShiftKeyDown and IsShiftKeyDown() then self:OpenDefaultBlizzardChatMenu(anchor); return end
    self:OpenCustomEmoteMenu(anchor or (self.mainWindow and self.mainWindow.railButtons and self.mainWindow.railButtons.emote) or UIParent)
end

function CS:HideCustomEmoteMenu()
    if self.customEmoteMenu and ClearOverrideBindings then pcall(ClearOverrideBindings, self.customEmoteMenu) end
    if self.customEmoteMenu then self.customEmoteMenu:Hide() end
    if self.customEmoteCatcher then self.customEmoteCatcher:Hide() end
end

function CS:DoEmoteToken(token)
    token = tostring(token or "")
    self:HideCustomEmoteMenu()
    if token == "" then return end
    if DoEmote then
        local ok = pcall(DoEmote, token)
        if ok then return end
    end
    self:SendInput("/" .. string.lower(token))
end

function CS:SendMacroText(text)
    self:HideCustomEmoteMenu()
    text = tostring(text or "")
    if text == "" then return end
    self:OpenInput(text)
end

function CS:CreateEmoteMenuButton(parent, label, x, y, width, fn)
    local b = self:CreateButton(parent, label, width or 76, 18)
    parent._csButtons = parent._csButtons or {}
    table.insert(parent._csButtons, b)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetScript("OnClick", fn)
    b:SetScript("OnEnter", function(self) self._csHover = true; CS:ApplyCustomEmoteMenuTheme() end)
    b:SetScript("OnLeave", function(self) self._csHover = false; CS:ApplyCustomEmoteMenuTheme() end)
    return b
end

function CS:CreateEmoteMenuHeader(parent, label, x, y, width)
    local f = CreateFrame("Frame", nil, parent)
    parent._csHeaders = parent._csHeaders or {}
    table.insert(parent._csHeaders, f)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    f:SetWidth(width or 240); f:SetHeight(20)
    local l1 = f:CreateTexture(nil, "ARTWORK"); l1:SetTexture("Interface\\ChatFrame\\ChatFrameBackground"); l1:SetHeight(1); l1:SetPoint("LEFT", f, "LEFT", 0, 0); l1:SetPoint("RIGHT", f, "CENTER", -70, 0)
    local l2 = f:CreateTexture(nil, "ARTWORK"); l2:SetTexture("Interface\\ChatFrame\\ChatFrameBackground"); l2:SetHeight(1); l2:SetPoint("LEFT", f, "CENTER", 70, 0); l2:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    local t = self:CreateText(f, label, "CENTER"); t:SetPoint("CENTER", f, "CENTER", 0, 0); f.text = t; f.l1 = l1; f.l2 = l2
    return f
end

function CS:ClampPopupToScreen(popup, anchor)
    if not popup then return end
    local sw = UIParent and UIParent:GetWidth() or 1024
    local sh = UIParent and UIParent:GetHeight() or 768
    local pw = popup:GetWidth() or 300
    local ph = popup:GetHeight() or 300
    if ph > sh - 16 then ph = sh - 16; popup:SetHeight(ph) end
    if pw > sw - 16 then pw = sw - 16; popup:SetWidth(pw) end
    local ar = anchor and anchor.GetRight and anchor:GetRight() or 40
    local al = anchor and anchor.GetLeft and anchor:GetLeft() or ar
    local at = anchor and anchor.GetTop and anchor:GetTop() or (sh - 40)
    local ab = anchor and anchor.GetBottom and anchor:GetBottom() or at
    local x = (ar or 40) + 5
    if x + pw > sw - 8 then x = (al or 40) - pw - 5 end
    if x + pw > sw - 8 then x = sw - pw - 8 end
    if x < 8 then x = 8 end
    local y = at or (sh - 40)
    if y - ph < 8 then y = (ab or y) + ph end
    if y > sh - 8 then y = sh - 8 end
    if y - ph < 8 then y = ph + 8 end
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end


function CS:ClampFrameToScreen(frame, padding)
    if not frame or not frame.GetLeft then return end
    padding = tonumber(padding or 8) or 8
    local ui = UIParent
    local sw = ui and ui:GetWidth() or 1024
    local sh = ui and ui:GetHeight() or 768
    local fw = frame:GetWidth() or 100
    local fh = frame:GetHeight() or 50
    local left = frame:GetLeft() or ((sw - fw) / 2)
    local top = frame:GetTop() or ((sh + fh) / 2)
    local x = left
    local y = top
    if x + fw > sw - padding then x = sw - fw - padding end
    if x < padding then x = padding end
    if y > sh - padding then y = sh - padding end
    if y - fh < padding then y = fh + padding end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end

function CS:PlacePopupNearFrame(popup, anchor)
    if not popup then return end
    if popup.SetClampedToScreen then popup:SetClampedToScreen(true) end
    popup:Show()
    self:ClampPopupToScreen(popup, anchor)
    -- Do not steal the popup's own OnUpdate; the emote menu uses it for hover cleanup.
    if not self.popupClampFrame then self.popupClampFrame = CreateFrame("Frame", nil, UIParent) end
    local f = self.popupClampFrame
    f.popup = popup; f.anchor = anchor; f.elapsed = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = (self.elapsed or 0) + (elapsed or 0)
        if self.popup and self.popup:IsShown() then CS:ClampPopupToScreen(self.popup, self.anchor) end
        if self.elapsed > 0.20 then self:SetScript("OnUpdate", nil) end
    end)
end

function CS:InstallWorldClickEmoteCloseHook()
    if self._worldClickEmoteCloseHooked then return end
    if not WorldFrame or not WorldFrame.HookScript then return end
    self._worldClickEmoteCloseHooked = true
    WorldFrame:HookScript("OnMouseDown", function()
        if CS.frameDB and CS.frameDB.emoteCloseOnWorldClick and CS.customEmoteMenu and CS.customEmoteMenu:IsShown() then
            CS:HideCustomEmoteMenu()
        end
    end)
end

function CS:RememberSentInput(text, source)
    if self.CleanNativeSpellingOutput then text = self:CleanNativeSpellingOutput(text) end
    if not self.frameDB or self.frameDB.sentHistoryEnabled == false then return end
    text = CS_Trim(text or "")
    if text == "" then return end
    self.sentHistory = self.sentHistory or {}
    local now = GetTime and GetTime() or 0
    local last = self.sentHistory[table.getn(self.sentHistory or {})]
    -- Custom input can relay slash commands through Blizzard ChatEdit_SendText; avoid immediate duplicate history entries.
    if last and last.text == text and (now - (last.time or 0)) < 0.75 then return end
    table.insert(self.sentHistory, { text = text, time = now, source = source or "cs" })
    local max = CS_Clamp(self.frameDB.sentHistoryCount or 10, 1, 30)
    while table.getn(self.sentHistory) > max do table.remove(self.sentHistory, 1) end
end

function CS:HookSentHistoryEditBox(edit)
    if not edit or not edit.AddHistoryLine or not hooksecurefunc then return end
    self._historyEditBoxes = self._historyEditBoxes or setmetatable({}, { __mode = "k" })
    if self._historyEditBoxes[edit] then return end
    self._historyEditBoxes[edit] = true
    hooksecurefunc(edit, "AddHistoryLine", function(box, text)
        local raw = box.GetText and box:GetText() or ""
        CS:RememberSentInput(raw ~= "" and raw or text, "native")
    end)
end

function CS:InstallSentHistoryHooks()
    if not hooksecurefunc then return end
    self:HookSentHistoryEditBox(ChatFrameEditBox)
    self:HookSentHistoryEditBox(DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox)
    for i = 1, NUM_CHAT_WINDOWS or 7 do self:HookSentHistoryEditBox(_G["ChatFrame" .. i .. "EditBox"]) end
    if self._sentHistoryHookInstalled then return end
    self._sentHistoryHookInstalled = true
    if type(ChatEdit_OnLoad) == "function" then
        hooksecurefunc("ChatEdit_OnLoad", function(edit) CS:HookSentHistoryEditBox(edit) end)
    end
    if type(ChatEdit_SendText) == "function" then
        hooksecurefunc("ChatEdit_SendText", function(edit)
            if edit and edit.GetText then CS:RememberSentInput(edit:GetText() or "", "native") end
        end)
    end
end

function CS:HideSentHistoryMenu()
    if self.sentHistoryMenu then self.sentHistoryMenu:Hide() end
end

function CS:ShowSentHistoryMenu(anchor)
    if self.sentHistoryMenu and self.sentHistoryMenu:IsShown() then self:HideSentHistoryMenu(); return end
    if not self.sentHistoryMenu then
        local m = CreateFrame("Frame", "ChatSmithing_SentHistoryMenu", UIParent)
        self.sentHistoryMenu = m
        self:RegisterEscapeMenu(m)
        m:SetFrameStrata("DIALOG"); m:SetFrameLevel(106); m.buttons = {}; m:EnableMouse(true)
    end
    local m = self.sentHistoryMenu
    self:TrackTransientMenu(m,anchor)
    self:ApplyBackdrop(m, self:GetTheme().bg, self:GetTheme().border)
    for _, b in ipairs(m.buttons or {}) do b:Hide() end
    local count = CS_Clamp(self.frameDB.sentHistoryCount or 10, 1, 30)
    local hist = self.sentHistory or {}
    local y, used = -8, 0
    if m.emptyText then m.emptyText:Hide() end
    for i = table.getn(hist), 1, -1 do
        if used >= count then break end
        used = used + 1
        local entry = hist[i].text or ""
        local label = CS_StripChatCodes(entry)
        if string.len(label) > 38 then label = string.sub(label, 1, 35) .. "..." end
        local b = m.buttons[used]
        if not b then b = self:CreateButton(m, label, 230, 20); m.buttons[used] = b end
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", m, "TOPLEFT", 8, y); b:SetWidth(230); b:SetHeight(20)
        self:UpdateButtonText(b, label)
        b:SetScript("OnClick", function() CS:OpenInput(entry); CS:HideSentHistoryMenu() end)
        b:Show(); y = y - 22
    end
    if used == 0 then
        if not m.emptyText then m.emptyText = self:CreateText(m, "No sent messages yet.", "LEFT") end
        m.emptyText:ClearAllPoints(); m.emptyText:SetPoint("TOPLEFT", m, "TOPLEFT", 10, -14); m.emptyText:SetWidth(220); m.emptyText:SetHeight(22); m.emptyText:Show()
        y = -38
    end
    -- Transcript lives on its own header button; sent history is only for your own sent inputs.
    for i = used + 1, table.getn(m.buttons or {}) do if m.buttons[i] then m.buttons[i]:Hide() end end
    m:SetWidth(246); m:SetHeight(math.max(60, math.abs(y) + 8))
    m:ClearAllPoints(); m:SetPoint("TOPRIGHT", anchor or UIParent, "BOTTOMRIGHT", 0, -3)
    self:ClampFrameToScreen(m, 8)
    m:Show()
end

function CS:GetTranscriptSearchState()
    self.transcriptSearchState = self.transcriptSearchState or { query = "", matches = {}, activeIndex = 0 }
    return self.transcriptSearchState
end

function CS:GetTranscriptTabs()
    local sorted,byId={},{}
    for id,cfg in pairs(self.db and self.db.tabs or {}) do
        local tab={id=id,label=cfg.name or id,order=cfg.order or 999,hidden=cfg.shown==false}
        sorted[#sorted+1]=tab;byId[id]=tab
    end
    table.sort(sorted,function(a,b) if a.order==b.order then return a.id<b.id end;return a.order<b.order end)
    local tabs,seen={},{}
    local function append(id,visibleOnly)
        local tab=byId[id]
        if tab and not seen[id] and (not visibleOnly or not tab.hidden) then tabs[#tabs+1]=tab;seen[id]=true end
    end
    local workspace=self.GetWorkspaceContainer and self.forge and self.forge.evolution and self.forge.evolution.workspace
    local main=workspace and workspace.enabled and workspace.containers and workspace.containers.main
    if main then for _,id in ipairs(main.tabs or {}) do append(id,true) end
    else for _,tab in ipairs(self.tabs or sorted) do append(tab.id,true) end end
    -- Hidden tabs and sources assigned only to another pane remain accessible,
    -- after the tabs shown in the main chat frame. Never change saved ordering.
    for _,tab in ipairs(sorted) do append(tab.id,false) end
    table.insert(tabs,1,{id=false,label="All tabs",order=-1})
    return tabs
end

-- Keep color tokens for the viewer, but omit hyperlink payloads and textures.
-- The optional cursor mapping uses raw EditBox byte offsets, including UTF-8.
local function CS_TranscriptMarkup(text, colored, cursor, base)
    text = tostring(text or "")
    local out, pos, length, mapped = {}, 1, 0, nil
    base = colored and base or ""
    local function add(last, value, visible)
        if cursor and mapped == nil and cursor < last then
            mapped = length + (visible and math.min(#value, math.max(0,cursor-pos+1)) or 0)
        end
        out[#out+1] = value; length = length+#value; pos = last+1
    end
    while pos <= #text do
        local pipe = string.find(text,"|",pos,true)
        if not pipe then add(#text,string.sub(text,pos),true)
        elseif pipe > pos then add(pipe-1,string.sub(text,pos,pipe-1),true)
        else
            local token = string.sub(text,pos,pos+1)
            local color = string.match(string.sub(text,pos,pos+9),"^|c%x%x%x%x%x%x%x%x$")
            if token == "||" then add(pos+1,colored and "||" or "|",true)
            elseif color then add(pos+9,colored and color or "",false)
            elseif token == "|r" then add(pos+1,colored and ("|r"..base) or "",false)
            elseif token == "|H" then
                local close = string.find(text,"|h",pos+2,true)
                if close then add(close+1,"",false) else add(pos,"|",true) end
            elseif token == "|h" then add(pos+1,"",false)
            elseif token == "|T" then
                local close = string.find(text,"|t",pos+2,true)
                if close then add(close+1,"",false) else add(pos,"|",true) end
            else add(pos,"|",true) end
        end
    end
    local result = table.concat(out)
    if colored and (base ~= "" or string.find(result,"|c",1,true)) then result=base..result.."|r" end
    return result, mapped or length
end

function CS:GetPlainDisplayText(text)
    return (CS_TranscriptMarkup(text, false))
end

function CS:BuildTranscriptText(tabId, colored)
    -- Preserve the snapshot helper for callers that deliberately request it.
    if tabId==nil then
        local lines = {}
        for _,entry in ipairs(self.transcriptStack or {}) do lines[#lines+1]=(CS_TranscriptMarkup(entry.text,colored and CS_UseEventColors())) end
        return table.concat(lines,"\n")
    end
    local lines, stats = {}, {copied=0, retained=0, bytes=0, limited=false}
    local perTab=math.floor(CS_Clamp(self.frameDB.transcriptCount or 30,1,5000))
    local tabs=tabId==false and self:GetTranscriptTabs() or {{id=tabId,label=self.tabNames[tabId] or tabId}}
    for _,tab in ipairs(tabs) do if tab.id~=false and self.db.tabs[tab.id] then stats.retained=stats.retained+#(self.messages[tab.id] or {}) end end
    for _,tab in ipairs(tabs) do
        if tab.id~=false and self.db.tabs[tab.id] then
            local source=self.messages[tab.id] or {}; local header
            if tabId==false then header=(#lines>0 and "\n" or "").."--- "..CS_StripChatCodes(tab.label):gsub("[\r\n]"," ").." ---" end
            local selected={}; local bytes=header and #header+1 or 0
            for i=#source,1,-1 do
                local record=source[i]
                if not self.IsForgeRecordVisible or self:IsForgeRecordVisible(tab.id,record) then
                    local base = ""
                    if colored and CS_UseEventColors() then
                        local r,g,b = self:GetLineRenderRGB(record)
                        if r and g and b and (r~=1 or g~=1 or b~=1) then base=CS_HexFromRGB(r,g,b) end
                    end
                    local text=(CS_TranscriptMarkup(self:GetRenderableLine(record,tab.id) or CS_MessageText(record),colored and CS_UseEventColors(),nil,base))
                    if stats.copied+#selected>=5000 or stats.bytes+bytes+#text+1>500000 then stats.limited=true; break end
                    selected[#selected+1]=text; bytes=bytes+#text+1
                    if #selected>=perTab then break end
                end
            end
            if #selected>0 then
                if header then lines[#lines+1]=header end
                for i=#selected,1,-1 do lines[#lines+1]=selected[i] end
                stats.bytes=stats.bytes+bytes; stats.copied=stats.copied+#selected
            end
            if stats.limited then break end
        end
    end
    return table.concat(lines,"\n"),stats
end

function CS:RenderTranscriptTabs()
    local f=self.transcriptFrame; if not f then return end
    local tabs=self:GetTranscriptTabs(); local selected=1
    for i,tab in ipairs(tabs) do if tab.id==f.tabId then selected=i end end
    local capacity=math.max(2,math.min(6,math.floor((f:GetWidth()-116)/90)))
    local start=math.max(2,math.min(selected-capacity+2,#tabs-capacity+2))
    local width=math.floor((f:GetWidth()-116)/capacity)-4
    f.tabButtons=f.tabButtons or {}
    for slot=1,capacity do
        local index=slot==1 and 1 or start+slot-2; local tab=tabs[index]; local b=f.tabButtons[slot]
        if tab then
            if not b then b=self:CreateButton(f,"",width,22); f.tabButtons[slot]=b end
            b:ClearAllPoints(); b:SetPoint("TOPLEFT",f,"TOPLEFT",12+(slot-1)*(width+4),-36); b:SetWidth(width)
            self:UpdateButtonText(b,tab.label); b.tabId=tab.id
            b._csPersistentSelected=tab.id==f.tabId;self:StyleChromeButton(b,false)
            self:SetSimpleTooltip(b,tab.label,tab.hidden and "This chat tab is hidden in the main window. Its retained messages are still available here." or "Show only this tab's retained messages in this copy view.")
            b:SetScript("OnClick",function(owner) CS:SelectTranscriptTab(owner.tabId) end); b:Show()
        elseif b then b:Hide() end
    end
    for i=capacity+1,#f.tabButtons do f.tabButtons[i]:Hide() end
    f.tabPicker:ClearAllPoints(); f.tabPicker:SetPoint("TOPRIGHT",f,"TOPRIGHT",-12,-36)
    f.tabPicker:SetScript("OnClick",function(anchor)
        local values={}; for _,tab in ipairs(CS:GetTranscriptTabs()) do values[#values+1]={label=tab.label..(tab.hidden and " (hidden)" or ""),value=tab.id} end
        CS:ForgeDropdown(anchor,values,f.tabId,function(value) CS:SelectTranscriptTab(value) end)
    end)
end

function CS:SelectTranscriptTab(tabId)
    local f=self.transcriptFrame; if not f then return end
    if tabId~=false and not (self.db.tabs and self.db.tabs[tabId]) then tabId=false end
    f.tabId=tabId; self:RefreshTranscriptView()
end

-- The scroll child owns padding/extent; the legacy multiline EditBox owns its
-- text height. Refresh the native scroll rectangle after changing either one.
function CS:UpdateTranscriptHitRect(offset)
    local f=self.transcriptFrame;if not f or not f.edit or not f.edit.SetHitRectInsets then return end
    local localOffset=(tonumber(offset) or f.scroll:GetVerticalScroll() or 0)-8
    f.edit:SetHitRectInsets(0,0,math.max(0,localOffset),math.max(0,f.edit:GetHeight()-localOffset-f.scroll:GetHeight()))
end

function CS:UpdateTranscriptScrollLayout(reset)
    local f=self.transcriptFrame
    if not f or not f.textContent or not f.scrollbar or f._transcriptLayouting then return end
    f._transcriptLayouting=true
    local sf,edit=f.scroll,f.edit
    local width=math.max(1,sf:GetWidth() or 1);local visible=math.max(1,sf:GetHeight() or 1)
    if math.abs(edit:GetWidth()-width)>.01 then edit:SetWidth(width) end
    f.textContent:SetWidth(width)
    if not f.measure then f.measure=f:CreateFontString(nil,"ARTWORK","ChatFontNormal");f.measure:SetFontObject(ChatFontNormal);f.measure:Hide() end
    f.measure:SetHeight(0);f.measure:SetWidth(math.max(1,width-16));f.measure:SetText(f.plainText or "")
    local _,size=edit:GetFont();local height=math.max(size or 16,f.measure:GetStringHeight() or 16)
    if f._transcriptTextHeight~=height then edit:SetHeight(height);f._transcriptTextHeight=height end
    local actual=edit:GetHeight();local contentHeight=math.max(visible,height+20,(actual or height)+20)
    if math.abs(f.textContent:GetHeight()-contentHeight)>.01 then f.textContent:SetHeight(contentHeight) end
    if sf.UpdateScrollChildRect then sf:UpdateScrollChildRect() end
    local range=sf.GetVerticalScrollRange and sf:GetVerticalScrollRange()
    range=math.max(0,tonumber(range) or contentHeight-visible)
    f.scrollbar:SetMinMaxValues(0,range)
    local offset=math.max(0,math.min(range,reset and 0 or f.scrollbar:GetValue() or 0))
    f.scrollbar:SetValue(offset);sf:SetVerticalScroll(offset);self:UpdateTranscriptHitRect(offset)
    f._transcriptLayouting=nil
end

function CS:QueueTranscriptLayout(reset)
    local f=self.transcriptFrame;if not f then return end
    if reset then f._resetTranscriptScroll=true end
    if not f.layoutWorker then
        local worker=CreateFrame("Frame",nil,f);f.layoutWorker=worker;worker:Hide()
        worker:SetScript("OnUpdate",function(owner)
            owner:Hide();local top=f._resetTranscriptScroll;f._resetTranscriptScroll=nil
            if f:IsShown() then CS:UpdateTranscriptScrollLayout(top) end
        end)
    end
    f.layoutWorker:Show()
end

function CS:RefreshTranscriptView()
    local f=self.transcriptFrame; if not f then return end
    if f.tabId~=false and not self.db.tabs[f.tabId] then f.tabId=false end
    local text,stats=self:BuildTranscriptText(f.tabId,true)
    f.stats=stats or {copied=0,retained=0}; f.coloredText=text; f.plainText=(CS_TranscriptMarkup(text,false))
    f._refreshingSnapshot=true;f._settingText=true
    -- Reopen this surface after an explicit snapshot replacement so the old
    -- tab's cached image cannot survive a text/extent change.
    f.scroll:Hide();f.edit:ClearFocus();f.edit:HighlightText(0,0)
    f._settingText=nil
    local width=f.scroll:GetWidth();if width and width>40 then f.edit:SetWidth(width) end
    self:SetTranscriptCopyMode(false)
    f._settingText=true;if f.edit.SetCursorPosition then f.edit:SetCursorPosition(0) end;f._settingText=nil
    self:UpdateTranscriptScrollLayout(true);f.scroll:Show();f._refreshingSnapshot=nil
    self:QueueTranscriptLayout(true)
    local label=f.tabId==false and "All tabs (grouped)" or self.tabNames[f.tabId] or f.tabId
    f.status:SetText(tostring(label).." / "..f.stats.copied.." lines, "..f.stats.retained.." retained"..(f.stats.limited and " / Text limit reached" or ""))
    self:UpdateButtonText(f.limit,"Lines: "..math.floor(CS_Clamp(self.frameDB.transcriptCount or 30,1,5000)))
    f.empty:SetText(text=="" and (f.stats.limited and "The newest message exceeds this copy view's text limit. Choose another tab or use chat search to copy a smaller selection." or "No retained messages in this view. Choose another tab or Refresh after new chat arrives.") or "")
    if text=="" then f.selectAll:Disable() else f.selectAll:Enable() end
    self:GetTranscriptSearchState().activeIndex=0
    self:RenderTranscriptTabs(); self:RebuildTranscriptSearchMatches(true)
end

function CS:SetTranscriptCopyMode(enabled)
    local f=self.transcriptFrame; if not f or not f.edit or f._settingText then return end
    local cursor=f.edit.GetCursorPosition and f.edit:GetCursorPosition() or 0
    if enabled and not f.copyMode then local _,mapped=CS_TranscriptMarkup(f.edit:GetText(),false,cursor); cursor=mapped end
    f.copyMode=not not enabled
    local text=(not enabled and self.frameDB.transcriptColors~=false and f.coloredText) or f.plainText or ""
    f._settingText=true
    if f.edit:GetText()~=text then f.edit:SetText(text); if enabled and f.edit.SetCursorPosition then f.edit:SetCursorPosition(math.min(cursor,#text)) end end
    f._settingText=nil
    if f.colors then
        self:UpdateButtonText(f.colors,self.frameDB.transcriptColors~=false and "Colors: On" or "Colors: Off")
        self:StyleChromeButton(f.colors,self.frameDB.transcriptColors~=false)
    end
    if not f._refreshingSnapshot then self:UpdateTranscriptScrollLayout(false);self:QueueTranscriptLayout(false) end
end

function CS:ClearTranscriptView()
    local f=self.transcriptFrame; if not f then return end
    f.plainText=""; f.coloredText=""; self:SetTranscriptCopyMode(false)
    f.edit:ClearFocus(); f.selectAll:Disable(); f.status:SetText("Copy view cleared. Refresh reloads the selected tab.")
    f.empty:SetText("Copy view cleared. Refresh reloads this tab; live chat is unchanged.")
    self:ClearTranscriptSearch();self:UpdateTranscriptScrollLayout(true);self:QueueTranscriptLayout(true)
end

function CS:CloseTranscriptViewer()
    local f=self.transcriptFrame; if not f then return end
    if self.DismissTransientMenus then self:DismissTransientMenus() end
    f.searchEdit:ClearFocus();f.edit:ClearFocus()
    if f.layoutWorker then f.layoutWorker:Hide() end;f._resetTranscriptScroll=nil;f:Hide()
end

function CS:RefreshTranscriptSearchStatus()
    local f = self.transcriptFrame
    if not f then return end
    local state = self:GetTranscriptSearchState()
    local query = CS_Trim(state.query or "")
    local count = table.getn(state.matches or {})
    for _,button in ipairs({f.prev,f.next}) do if count>0 then button:Enable() else button:Disable() end end
    if f.searchStatus then
        if query == "" then
            f.searchStatus:SetText("Find in transcript")
        elseif count == 0 then
            f.searchStatus:SetText("0 matches")
        else
            f.searchStatus:SetText(tostring(state.activeIndex or 1) .. " / " .. tostring(count) .. " matches")
        end
    end
    if f.searchEdit and not f._csSearchUpdating and f.searchEdit:GetText() ~= query then
        f._csSearchUpdating = true
        f.searchEdit:SetText(query)
        f._csSearchUpdating = nil
    end
end

function CS:RebuildTranscriptSearchMatches(updateStatus)
    local f = self.transcriptFrame
    local state = self:GetTranscriptSearchState()
    state.matches = {}
    local query = CS_Trim(state.query or "")
    if f and f.edit and query ~= "" then
        local text = f.plainText or f.edit:GetText() or ""
        local hay = string.lower(text)
        local needle = string.lower(query)
        local pos = 1
        while needle ~= "" do
            local a, b = string.find(hay, needle, pos, true)
            if not a then break end
            table.insert(state.matches, { a = a, b = b })
            pos = a + 1
            if pos > string.len(hay) then break end
        end
    end
    local count = table.getn(state.matches or {})
    if count == 0 then
        state.activeIndex = 0
    elseif state.activeIndex < 1 then
        state.activeIndex = 1
    elseif state.activeIndex > count then
        state.activeIndex = count
    end
    if updateStatus ~= false then self:RefreshTranscriptSearchStatus() end
    return state.matches
end

function CS:JumpToTranscriptSearchMatch()
    local f = self.transcriptFrame
    local state = self:GetTranscriptSearchState()
    if not f or not f.edit then return end
    local count = table.getn(state.matches or {})
    if count == 0 or not state.activeIndex or state.activeIndex < 1 then return end
    local hit = state.matches[state.activeIndex]
    if not hit then return end
    self:SetTranscriptCopyMode(true)
    local text = f.edit:GetText() or ""
    f.edit:SetFocus()
    if f.edit.SetCursorPosition then f.edit:SetCursorPosition(math.max(0, hit.a - 1)) end
    if f.edit.HighlightText then f.edit:HighlightText(math.max(0, hit.a - 1), hit.b) end
    self:RefreshTranscriptSearchStatus()
end

function CS:SetTranscriptSearchQuery(query)
    local state = self:GetTranscriptSearchState()
    state.query = CS_Trim(query or "")
    state.activeIndex = 0
    self:RebuildTranscriptSearchMatches(true)
    if table.getn(state.matches or {}) > 0 then
        state.activeIndex = 1
        self:JumpToTranscriptSearchMatch()
    else
        self:RefreshTranscriptSearchStatus()
    end
end

function CS:TranscriptSearchNext(direction)
    local state = self:GetTranscriptSearchState()
    if CS_Trim(state.query or "") == "" then
        if self.transcriptFrame and self.transcriptFrame.searchEdit then self.transcriptFrame.searchEdit:SetFocus() end
        return
    end
    self:RebuildTranscriptSearchMatches(true)
    local count = table.getn(state.matches or {})
    if count == 0 then return end
    direction = tonumber(direction or 1) or 1
    local idx = state.activeIndex or 1
    if direction < 0 then idx = idx - 1 else idx = idx + 1 end
    if idx < 1 then idx = count end
    if idx > count then idx = 1 end
    state.activeIndex = idx
    self:JumpToTranscriptSearchMatch()
end

function CS:ClearTranscriptSearch()
    local state = self:GetTranscriptSearchState()
    state.query = ""
    state.matches = {}
    state.activeIndex = 0
    if self.transcriptFrame and self.transcriptFrame.edit and self.transcriptFrame.edit.HighlightText then self.transcriptFrame.edit:HighlightText(0, 0) end
    self:RefreshTranscriptSearchStatus()
end

function CS:ShowTranscriptViewer(tabId)
    if self.frameDB and self.frameDB.transcriptEnabled == false then self:Print("transcript is disabled."); return end
    if not self.transcriptFrame then
        local f = CreateFrame("Frame", "ChatSmithing_TextGrab", UIParent)
        self.transcriptFrame = f
        f:SetFrameStrata("DIALOG"); f:SetFrameLevel(120); f:SetWidth(680); f:SetHeight(490); f:SetPoint("CENTER", UIParent, "CENTER", 0, 0); f:EnableMouse(true); f:SetMovable(true)
        if f.SetClampedToScreen then f:SetClampedToScreen(true) end
        if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        self:ApplyBackdrop(f, self:GetTheme().bg, self:GetTheme().border)
        f.title = self:CreateText(f, "ChatSmithing Transcript", "LEFT"); f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10); f.title:SetWidth(210); f.title:SetHeight(20)
        local close = self:CreateButton(f, "X", 24, 20); close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8); close:SetScript("OnClick", function() CS:CloseTranscriptViewer() end)
        local selectAll = self:CreateButton(f, "Select All", 84, 20); f.selectAll=selectAll; selectAll:SetPoint("TOPRIGHT", close, "TOPLEFT", -6, 0); selectAll:SetScript("OnClick", function() if f.edit then CS:SetTranscriptCopyMode(true); f.edit:SetFocus(); f.edit:HighlightText() end end)
        self:SetSimpleTooltip(selectAll,"Copy transcript","Selects clean text for Ctrl+C. The colored preview returns when text focus leaves. Clicking directly in the text also enters clean copy mode.")
        local clear = self:CreateButton(f, "Clear view", 78, 20); f.clear=clear; clear:SetPoint("TOPRIGHT", selectAll, "TOPLEFT", -6, 0); clear:SetScript("OnClick", function() CS:ClearTranscriptView() end)
        self:SetSimpleTooltip(clear,"Clear copy view","Clears only the text in this window. Chat tabs and the archive are retained. Refresh reloads the selected tab.")
        f.refresh=self:CreateButton(f,"Refresh",66,20); f.refresh:SetPoint("TOPRIGHT",clear,"TOPLEFT",-6,0); f.refresh:SetScript("OnClick",function() CS:RefreshTranscriptView() end)
        self:SetSimpleTooltip(f.refresh,"Refresh transcript","Reload the selected tab's latest retained messages. New chat does not interrupt your selection while copying.")
        f.limit=self:CreateButton(f,"",96,20); f.limit:SetPoint("TOPRIGHT",f.refresh,"TOPLEFT",-6,0)
        f.limit:SetScript("OnClick",function(anchor)
            local values={}; for _,n in ipairs({30,100,250,500,1000,5000}) do values[#values+1]={label=n.." lines per tab",value=n} end
            CS:ForgeDropdown(anchor,values,CS.frameDB.transcriptCount,function(value) CS.frameDB.transcriptCount=value; CS:RefreshTranscriptView() end)
        end)
        self:SetSimpleTooltip(f.limit,"Lines per tab","Choose how many recent retained messages to include. The chat's scrollback limit still applies. All tabs groups their text by tab, with a maximum of 5000 messages / 500000 text bytes per copy view.")
        f.tabPicker=self:CreateButton(f,"More tabs...",96,22)
        f.status=self:CreateText(f,"","LEFT"); f.status:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",12,14); f.status:SetWidth(530); f.status:SetHeight(20)
        f.colors=self:CreateButton(f,"Colors: On",108,20); f.colors:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-12,14)
        f.colors:SetScript("OnClick",function() CS.frameDB.transcriptColors=CS.frameDB.transcriptColors==false; f.edit:ClearFocus(); CS:SetTranscriptCopyMode(false) end)
        self:SetSimpleTooltip(f.colors,"Transcript colors","Match the chat's colors in the preview. Clicking the text or Select All temporarily uses plain text for clean copying. Switching colors keeps the current snapshot; Refresh loads new messages.")
        f.empty=self:CreateText(f,"","LEFT"); f.empty:SetPoint("TOPLEFT",f,"TOPLEFT",30,-126); f.empty:SetWidth(590); f.empty:SetHeight(50)
        f:SetScript("OnHide",function()
            f.searchEdit:ClearFocus();f.edit:ClearFocus()
            if f.layoutWorker then f.layoutWorker:Hide() end;f._resetTranscriptScroll=nil
            if CS.DismissTransientMenus then CS:DismissTransientMenus() end
        end)
        f:SetScript("OnShow",function() CS:QueueTranscriptLayout(false) end)
        if self.RegisterEscapeMenu then self:RegisterEscapeMenu(f) end

        f.searchLabel = self:CreateText(f, "Find", "LEFT"); f.searchLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -70); f.searchLabel:SetWidth(32); f.searchLabel:SetHeight(20)
        f.searchEdit = self:CreateEditBox(f, 210, 20); f.searchEdit:SetPoint("LEFT", f.searchLabel, "RIGHT", 6, 0)
        f.searchEdit:SetScript("OnEscapePressed", function() CS:CloseTranscriptViewer() end)
        f.searchEdit:SetScript("OnEnterPressed", function(self) CS:SetTranscriptSearchQuery(self:GetText() or ""); self:SetFocus() end)
        f.searchEdit:SetScript("OnTextChanged", function(self)
            if f._csSearchUpdating then return end
            CS:GetTranscriptSearchState().query = CS_Trim(self:GetText() or "")
            CS:GetTranscriptSearchState().activeIndex = 0
            CS:RebuildTranscriptSearchMatches(true)
        end)
        f.prev = self:CreateButton(f, "Prev", 44, 20); f.prev:SetPoint("LEFT", f.searchEdit, "RIGHT", 6, 0); f.prev:SetScript("OnClick", function() CS:TranscriptSearchNext(-1) end)
        f.next = self:CreateButton(f, "Next", 44, 20); f.next:SetPoint("LEFT", f.prev, "RIGHT", 4, 0); f.next:SetScript("OnClick", function() CS:TranscriptSearchNext(1) end)
        f.searchClear = self:CreateButton(f, "Clear", 48, 20); f.searchClear:SetPoint("LEFT", f.next, "RIGHT", 4, 0); f.searchClear:SetScript("OnClick", function() CS:ClearTranscriptSearch() end)
        f.searchStatus = self:CreateText(f, "Find in transcript", "LEFT"); f.searchStatus:SetPoint("LEFT", f.searchClear, "RIGHT", 10, 0); f.searchStatus:SetWidth(210); f.searchStatus:SetHeight(20)

        local border = CreateFrame("Frame",nil,f); f.textBorder = border
        border:SetPoint("TOPLEFT",f,"TOPLEFT",12,-102); border:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-36,46)
        self:ApplyBackdrop(border,self:GetTheme().input or {0,0,0,0.9},self:GetTheme().border)
        local sf = CreateFrame("ScrollFrame", nil, border)
        f.scroll = sf
        sf:SetPoint("TOPLEFT", border, "TOPLEFT", 5, -5)
        sf:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -5, 5)

        if sf.SetClipsChildren then sf:SetClipsChildren(true) end

        local content=CreateFrame("Frame",nil,sf);f.textContent=content
        content:SetWidth(598);content:SetHeight(1);sf:SetScrollChild(content);content:SetPoint("TOPLEFT",sf,"TOPLEFT",0,0)
        local eb = CreateFrame("EditBox", nil, content)
        f.edit = eb
        eb:SetMultiLine(true);eb:SetAutoFocus(false);eb:SetFontObject(ChatFontNormal);eb:SetTextInsets(8,8,0,0)
        eb:SetMaxLetters(0);eb:EnableMouse(true);eb:SetWidth(598);eb:SetHeight(16)
        eb:SetPoint("TOPLEFT",content,"TOPLEFT",0,-8)
        sf:SetScript("OnSizeChanged",function() CS:QueueTranscriptLayout(false) end)
        sf:SetScript("OnShow",function() CS:QueueTranscriptLayout(false) end)
        eb:SetScript("OnEscapePressed", function() CS:CloseTranscriptViewer() end)
        eb:SetScript("OnEditFocusGained",function() CS:SetTranscriptCopyMode(true) end)
        eb:SetScript("OnEditFocusLost",function() CS:SetTranscriptCopyMode(false) end)
        eb:SetScript("OnTextChanged",function(self,user)
            if f._settingText or not user then return end
            f.plainText=self:GetText() or ""; f.coloredText=nil
            CS:RebuildTranscriptSearchMatches(true);CS:QueueTranscriptLayout(false)
        end)
        eb:SetScript("OnCursorChanged", function(self, x, y, width, height)
            local previous=f._transcriptCursor;f._transcriptCursor={x,y,width,height}
            if f._settingText or f._refreshingSnapshot or f._transcriptLayouting or not f.scrollbar or not self:HasFocus() then return end
            -- Layout can report the same caret again after wheel/slider motion.
            -- Only a changed, focused caret should move the reader's viewport.
            if previous and previous[1]==x and previous[2]==y and previous[3]==width and previous[4]==height then return end
            local top = 8+math.abs(tonumber(y) or 0)
            local offset = sf:GetVerticalScroll() or 0
            local visible = sf:GetHeight() or 1
            if top < offset then offset = top
            elseif top + (height or 16) > offset + visible then offset = top + (height or 16) - visible end
            local minv, maxv = f.scrollbar:GetMinMaxValues()
            f.scrollbar:SetValue(math.max(minv, math.min(maxv, offset)))
        end)

        local slider = CreateFrame("Slider", nil, f)
        f.scrollbar = slider
        slider:SetOrientation("VERTICAL"); slider:SetWidth(14)
        slider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -106)
        slider:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 50)
        slider:SetMinMaxValues(0, 1); slider:SetValueStep(36); slider:SetValue(0)
        self:ApplyBackdrop(slider, {0.012,0.012,0.016,0.78}, self:GetTheme().border)
        local thumb = slider:CreateTexture(nil, "OVERLAY")
        thumb:SetTexture("Interface\\Buttons\\WHITE8X8"); thumb:SetWidth(12); thumb:SetHeight(52)
        local ab = self:GetTheme().activeBorder or {0.95,0.78,0.30,1}
        thumb:SetVertexColor(ab[1] or 0.95, ab[2] or 0.78, ab[3] or 0.30, 0.96)
        slider:SetThumbTexture(thumb)
        slider:EnableMouse(true)
        slider:SetScript("OnValueChanged",function(_,value)
            if f._syncingTranscriptScroll then return end
            f._syncingTranscriptScroll=true;sf:SetVerticalScroll(value or 0);f._syncingTranscriptScroll=nil
        end)
        sf:SetScript("OnVerticalScroll",function(_,value)
            CS:UpdateTranscriptHitRect(value)
            if f._syncingTranscriptScroll then return end
            f._syncingTranscriptScroll=true;slider:SetValue(value or 0);f._syncingTranscriptScroll=nil
        end)
        sf:SetScript("OnScrollRangeChanged",function(_,_,range)
            if f._transcriptLayouting then return end
            local value=slider:GetValue() or 0;range=math.max(0,tonumber(range) or sf:GetVerticalScrollRange() or 0)
            slider:SetMinMaxValues(0,range);slider:SetValue(math.min(range,value))
        end)
        f.scrollWheel=function(_,delta)
            f._resetTranscriptScroll=nil
            local lo,hi=slider:GetMinMaxValues();slider:SetValue(math.max(lo,math.min(hi,(slider:GetValue() or 0)-(delta or 0)*48)))
        end
        eb:EnableMouseWheel(true); eb:SetScript("OnMouseWheel",f.scrollWheel); slider:EnableMouseWheel(true); slider:SetScript("OnMouseWheel",f.scrollWheel)
        sf:EnableMouse(true);sf:EnableMouseWheel(true);sf:SetScript("OnMouseWheel",f.scrollWheel)
        border:EnableMouseWheel(true);border:SetScript("OnMouseWheel",f.scrollWheel)
    end
    local f=self.transcriptFrame
    self:ApplyBackdrop(f,self:GetTheme().bg,self:GetTheme().border)
    if tabId==nil then tabId=self.frameDB.activeTab or false end
    self:SelectTranscriptTab(tabId)
    f:Show(); self:ClampFrameToScreen(f,8)
end

function CS:GuessNativeChannelFromText(text)
    text = string.lower(tostring(text or ""))
    local cmd, rest = string.match(text, "^%s*/([^%s]+)%s*(.*)$")
    if not cmd then return nil end
    if cmd == "s" or cmd == "say" then return "SAY" end
    if cmd == "y" or cmd == "yell" or cmd == "shout" then return "YELL" end
    if cmd == "g" or cmd == "guild" then return "GUILD" end
    if cmd == "o" or cmd == "officer" then return "OFFICER" end
    if cmd == "p" or cmd == "party" or cmd == "gr" or cmd == "group" then return "PARTY" end
    if cmd == "ra" or cmd == "raid" then return "RAID" end
    if cmd == "rw" or cmd == "raidwarning" or cmd == "raid_warning" then return "RAID_WARNING" end
    if cmd == "bg" or cmd == "battleground" or cmd == "instance" then return "BATTLEGROUND" end
    if cmd == "e" or cmd == "em" or cmd == "me" or cmd == "emote" then return "EMOTE" end
    if cmd == "w" or cmd == "whisper" or cmd == "t" or cmd == "tell" then
        local target = string.match(rest or "", "^(%S+)")
        if target and target ~= "" then return "WHISPER:" .. target end
        return "WHISPER"
    end
    local id = tonumber(cmd)
    if id then return "CHANNEL:" .. tostring(id) end
    return nil
end

function CS:ReadNativeEditBoxChannel(edit)
    edit = edit or self:GetNativeEditBox()
    if not edit then return nil end
    local fromText = edit.GetText and self:GuessNativeChannelFromText(edit:GetText() or "") or nil
    if fromText then return fromText end
    local ct = tostring((edit.GetAttribute and edit:GetAttribute("chatType")) or edit.chatType or "")
    if ct == "" then return nil end
    ct = string.upper(ct)
    if ct == "WHISPER" then
        local target = (edit.GetAttribute and edit:GetAttribute("tellTarget")) or edit.tellTarget
        if target and tostring(target) ~= "" then return "WHISPER:" .. tostring(target) end
        return "WHISPER"
    end
    if ct == "CHANNEL" then
        local target = (edit.GetAttribute and edit:GetAttribute("channelTarget")) or edit.channelTarget
        if target then return "CHANNEL:" .. tostring(target) end
        return "CHANNEL:1"
    end
    if ct == "RAID_WARNING" or ct == "SAY" or ct == "YELL" or ct == "GUILD" or ct == "OFFICER" or ct == "PARTY" or ct == "RAID" or ct == "BATTLEGROUND" or ct == "EMOTE" then
        return ct
    end
    return nil
end

function CS:UpdateNativeVisualChannel(force)
    if not self.frameDB or not self.frameDB.nativeInputMode then return end
    local detected = self:ReadNativeEditBoxChannel()
    if not detected or detected == "WHISPER" then detected = self.nativeVisualChannel or self.frameDB.inputChannel or "SAY" end
    detected = self:NormalizeInputChannel(detected)
    if force or detected ~= self.nativeVisualChannel then
        self.nativeVisualChannel = detected
        self:UpdateChannelButton()
        self:RefreshControlCenter()
    end
end

function CS:GetNativeEditBox()
    return _G.ChatFrame1EditBox or _G.ChatFrameEditBox or (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox)
end

function CS:SaveNativeEditBoxState(edit)
    if self._nativeEditState or not edit then return end
    local st = { parent = edit:GetParent(), shown = edit:IsShown(), points = {}, scale = edit.GetScale and edit:GetScale() }
    if edit.GetFont then st.font={edit:GetFont()} end
    if edit.GetFontObject then st.fontObject=edit:GetFontObject() end
    if edit.GetSpacing then st.spacing=edit:GetSpacing() end
    if edit.GetHeight then st.height=edit:GetHeight() end
    if edit.GetFrameStrata then st.strata=edit:GetFrameStrata() end
    if edit.GetFrameLevel then st.level=edit:GetFrameLevel() end
    if edit.GetTextInsets then st.insets = { edit:GetTextInsets() } end
    if edit.GetNumPoints and edit.GetPoint then
        for i = 1, edit:GetNumPoints() do
            local point, rel, relPoint, x, y = edit:GetPoint(i)
            st.points[i] = { point, rel, relPoint, x, y }
        end
    end
    self._nativeEditState = st
end

function CS:PrepareNativeEditBoxParent(edit)
    if not self.frameDB or not self.frameDB.nativeInputMode then return false end
    edit = edit or self:GetNativeEditBox()
    if not edit or not UIParent then return false end
    self:SaveNativeEditBoxState(edit)
    self._nativeRestorePending = nil
    -- 30300 has no SetIgnoreParentAlpha. A native chat-frame parent would make
    -- its borrowed editor inherit the hidden output's zero alpha as well.
    -- Detach once, outside Show/Hide hooks, to the existing Blizzard UI root.
    -- chatFrame and every native parse/send/Enter handler remain unchanged.
    if edit:GetParent() ~= UIParent then
        if InCombatLockdown and InCombatLockdown() then
            self._nativeParentPending = true
            return false
        end
        edit:SetParent(UIParent)
    end
    self._nativeParentPending = nil
    self:ReleaseBlizzardChatObject(edit)
    return true
end

function CS:RestoreNativeEditBox()
    local edit = self:GetNativeEditBox()
    local st = self._nativeEditState
    if not edit or not st then self._nativeRestorePending = nil; return end
    if InCombatLockdown and InCombatLockdown() then
        self._nativeRestorePending = true
        return
    end
    self._nativeRestorePending = nil
    self._nativeParentPending = nil
    if edit.ClearAllPoints then edit:ClearAllPoints() end
    if edit.SetParent and st.parent and edit:GetParent() ~= st.parent then edit:SetParent(st.parent) end
    if table.getn(st.points or {}) > 0 then
        for _, p in ipairs(st.points) do edit:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
    end
    if st.insets and edit.SetTextInsets then edit:SetTextInsets(unpack(st.insets)) end
    if st.scale and edit.SetScale then edit:SetScale(st.scale) end
    if st.fontObject and edit.SetFontObject then edit:SetFontObject(st.fontObject) end
    if st.font and st.font[1] and edit.SetFont then edit:SetFont(unpack(st.font)) end
    if st.spacing and edit.SetSpacing then edit:SetSpacing(st.spacing) end
    if st.height and edit.SetHeight then edit:SetHeight(st.height) end
    if st.strata and edit.SetFrameStrata then edit:SetFrameStrata(st.strata) end
    if st.level and edit.SetFrameLevel then edit:SetFrameLevel(st.level) end
    edit._csFontState=nil
    if st.shown then edit:Show() else edit:Hide() end
    self._nativeEditState = nil
end

function CS:GetNativePrefixInset(edit)
    edit = edit or self:GetNativeEditBox()
    local name = edit and edit.GetName and edit:GetName()
    local header = edit and edit.header or (name and _G[name .. "Header"])
    if header then
        if (header.IsShown and not header:IsShown()) or (header.GetAlpha and header:GetAlpha() == 0) then return 6 end
        local width = header.GetStringWidth and header:GetStringWidth()
        if width and width > 0 then
            local editScale = math.max(0.01, edit.GetEffectiveScale and edit:GetEffectiveScale() or 1)
            local headerScale = header.GetEffectiveScale and header:GetEffectiveScale() or editScale
            local headerLeft = header.GetLeft and header:GetLeft()
            local editLeft = edit.GetLeft and edit:GetLeft()
            if headerLeft and editLeft and header.GetJustifyH then
                local boxWidth = header.GetWidth and header:GetWidth() or width
                local justify = header:GetJustifyH()
                local offset = math.max(0, boxWidth - width)
                if justify == "CENTER" then offset = offset / 2
                elseif justify ~= "RIGHT" then offset = 0 end
                local right = (headerLeft + offset + width) * headerScale / editScale - editLeft
                if right > 0 then return math.ceil(right + 4) end
            end
            return math.ceil(15 + width * headerScale / editScale)
        end
        if header.GetText and CS_Trim(header:GetText()) == "" then return 6 end
    end
    -- Until the header exists, retain Blizzard/Prat's computed inset if available.
    local left = edit and edit.GetTextInsets and edit:GetTextInsets()
    return math.max(6, tonumber(left) or 6)
end

function CS:UpdateNativeTextInsets(edit)
    if not self.frameDB or not self.frameDB.nativeInputMode then return end
    edit = edit or self:GetNativeEditBox()
    if not edit or not edit.SetTextInsets then return end
    local left = self:GetNativePrefixInset(edit)
    local current, right, top, bottom
    if edit.GetTextInsets then current, right, top, bottom = edit:GetTextInsets() end
    if current ~= left or right ~= 6 or top ~= 0 or bottom ~= 0 then edit:SetTextInsets(left, 6, 0, 0) end
end

function CS:StyleNativeEditBox(edit)
    if not edit then return end
    if edit.SetHeight then edit:SetHeight(24) end
    if self.ApplyForgeFont and self.forge then self:ApplyForgeFont(edit)
    elseif edit.SetFontObject then edit:SetFontObject(ChatFontNormal) end
    self:UpdateNativeTextInsets(edit)
    if edit.SetFrameLevel and self.mainWindow and self.mainWindow.input and self.mainWindow.input.GetFrameLevel then edit:SetFrameLevel((self.mainWindow.input:GetFrameLevel() or 1) + 3) end
    self:ApplyBackdrop(edit, self:GetTheme().input, self:GetInputBorderColor())
end

function CS:ReanchorNativeEditBox(edit)
    if not self.mainWindow or not self.frameDB or not self.frameDB.nativeInputMode then return false end
    edit = edit or self:GetNativeEditBox()
    if not edit then return false end
    if self._nativeReanchorInProgress then return true end
    self._nativeReanchorInProgress = true
    self:SaveNativeEditBoxState(edit)
    if not (InCombatLockdown and InCombatLockdown()) and edit.SetScale and self.mainWindow.GetEffectiveScale then
        local parent=edit:GetParent()
        local parentScale=parent and parent.GetEffectiveScale and parent:GetEffectiveScale() or 1
        local wanted=self.mainWindow:GetEffectiveScale()/math.max(0.01,parentScale)
        if not edit.GetScale or edit:GetScale()~=wanted then edit:SetScale(wanted) end
    end
    if self.mainWindow.input then
        self.mainWindow.input:Show()
        self.mainWindow.input:ClearFocus()
        if self.mainWindow.input.EnableKeyboard then self.mainWindow.input:EnableKeyboard(false) end
        self:ApplyBackdrop(self.mainWindow.input, self:GetTheme().input, self:GetInputBorderColor())
    end
    -- Parent preparation belongs to mode changes/the deferred worker, never
    -- this Show/Hide/WIM docking chain. Here only repoint the native editor.
    if edit.ClearAllPoints then edit:ClearAllPoints() end
    if self.mainWindow.input then
        edit:SetPoint("TOPLEFT", self.mainWindow.input, "TOPLEFT", 0, 0)
        edit:SetPoint("BOTTOMRIGHT", self.mainWindow.input, "BOTTOMRIGHT", 0, 0)
    else
        edit:SetPoint("BOTTOMLEFT", self.mainWindow, "BOTTOMLEFT", 110, 7)
        edit:SetPoint("BOTTOMRIGHT", self.mainWindow, "BOTTOMRIGHT", -7, 7)
    end
    if edit.SetFrameStrata then edit:SetFrameStrata("DIALOG") end
    self:StyleNativeEditBox(edit)
    self._nativeReanchorInProgress = nil
    return true
end

function CS:ScheduleNativeEditBoxDock(edit)
    if not self.frameDB or not self.frameDB.nativeInputMode then return end
    edit = edit or self:GetNativeEditBox()
    if not edit then return end
    if self._nativeDockPending then return end
    self._nativeDockPending = true
    local f = self.nativeDockDelayFrame
    if not f then
        f = CreateFrame("Frame")
        self.nativeDockDelayFrame = f
    end
    f.elapsed = 0
    f.edit = edit
    f:SetScript("OnUpdate", function(frame, elapsed)
        frame.elapsed = (frame.elapsed or 0) + (elapsed or 0)
        if frame.elapsed < 0.02 then return end
        frame:SetScript("OnUpdate", nil)
        CS._nativeDockPending = nil
        if CS.frameDB and CS.frameDB.nativeInputMode then
            local e = frame.edit or CS:GetNativeEditBox()
            CS:PrepareNativeEditBoxParent(e)
            if e and e.IsShown and e:IsShown() then CS:ReanchorNativeEditBox(e) end
            if CS.frameDB.hideBlizzard then CS:ApplyBlizzardChatHiddenState() end
            CS:UpdateNativeVisualChannel(true)
        end
    end)
    f:Show()
end

function CS:InstallNativeEditBoxHooks()
    local edit = self:GetNativeEditBox()
    if not edit or self._nativeEditBoxHooksInstalled then return end
    self._nativeEditBoxHooksInstalled = true
    local function updateOnly()
        if CS.frameDB and CS.frameDB.nativeInputMode then
            -- Scheduled point-only docking: no SetParent, no focus, no forced Show.
            CS:ScheduleNativeEditBoxDock(edit)
            CS:UpdateNativeVisualChannel(true)
        end
    end
    if edit.HookScript then
        edit:HookScript("OnShow", updateOnly)
        edit:HookScript("OnEditFocusGained", updateOnly)
        -- Passive observers only: never replace Enter, text parsing or send handlers.
        edit:HookScript("OnAttributeChanged", function(_,name)
            if name=="chatType" or name=="tellTarget" or name=="channelTarget" then CS:UpdateNativeVisualChannel(false) end
        end)
        edit:HookScript("OnTextChanged", function() CS:UpdateNativeVisualChannel(false) end)
    end
    if hooksecurefunc and type(ChatEdit_UpdateHeader) == "function" then
        hooksecurefunc("ChatEdit_UpdateHeader", function(owner)
            if owner == edit and CS._nativeEditState then CS:UpdateNativeTextInsets(edit) end
        end)
    end
end

function CS:GetNativeSlashForChannel(channel)
    channel = self:NormalizeInputChannel(channel or (self.frameDB and self.frameDB.inputChannel) or "SAY")
    local whisperTarget = string.match(channel, "^WHISPER:(.+)$")
    local channelId = string.match(channel, "^CHANNEL:(%d+)$")
    if whisperTarget then return "/w " .. whisperTarget .. " " end
    if channelId then return "/" .. channelId .. " " end
    if channel == "SAY" then return "/s " end
    if channel == "YELL" then return "/y " end
    if channel == "GUILD" then return "/g " end
    if channel == "OFFICER" then return "/o " end
    if channel == "PARTY" then return "/p " end
    if channel == "RAID" then return "/raid " end
    if channel == "RAID_WARNING" then return "/rw " end
    if channel == "BATTLEGROUND" then return "/bg " end
    if channel == "EMOTE" then return "/e " end
    return nil
end

function CS:TryPromoteNativeEditBox(edit)
    if not edit or not self.frameDB or not self.frameDB.nativeInputMode then return false end
    local slash = self:GetNativeSlashForChannel(self.frameDB.inputChannel)
    if not slash or not edit.SetText then return false end
    local oldText = edit.GetText and (edit:GetText() or "") or ""
    local hadFocus = edit.HasFocus and edit:HasFocus()
    local ok = false
    if ChatEdit_ParseText then
        edit:SetText(slash)
        ok = pcall(ChatEdit_ParseText, edit, 0)
    elseif ChatFrame_OpenChat then
        ok = pcall(ChatFrame_OpenChat, slash, DEFAULT_CHAT_FRAME)
    end
    if edit.SetText then edit:SetText(oldText) end
    if edit.SetCursorPosition then edit:SetCursorPosition(string.len(oldText)) end
    if hadFocus and edit.SetFocus then edit:SetFocus() end
    return ok
end

function CS:ApplyNativeInputChannel(skipNativeParse)
    if not self.frameDB or not self.frameDB.nativeInputMode then return end
    local edit = self:GetNativeEditBox()
    if not edit then return end
    local channel = self:NormalizeInputChannel(self.frameDB.inputChannel or "SAY")
    local whisperTarget = string.match(channel, "^WHISPER:(.+)$")
    local channelId = string.match(channel, "^CHANNEL:(%d+)$")
    if whisperTarget then
        edit.chatType = "WHISPER"; edit.tellTarget = whisperTarget
        if edit.SetAttribute then pcall(edit.SetAttribute, edit, "tellTarget", whisperTarget); pcall(edit.SetAttribute, edit, "chatType", "WHISPER") end
    elseif channelId then
        edit.chatType = "CHANNEL"; edit.channelTarget = tonumber(channelId)
        if edit.SetAttribute then pcall(edit.SetAttribute, edit, "chatType", "CHANNEL"); pcall(edit.SetAttribute, edit, "channelTarget", tonumber(channelId)) end
    elseif channel == "RAID_WARNING" then
        edit.chatType = "RAID_WARNING"
        if edit.SetAttribute then pcall(edit.SetAttribute, edit, "chatType", "RAID_WARNING") end
    else
        edit.chatType = channel
        if edit.SetAttribute then pcall(edit.SetAttribute, edit, "chatType", channel) end
    end
    if not skipNativeParse then self:TryPromoteNativeEditBox(edit) end
    self.nativeVisualChannel = channel
    if ChatEdit_UpdateHeader then pcall(ChatEdit_UpdateHeader, edit) end
    self:StyleNativeEditBox(edit)
    self:UpdateChannelButton()
end

function CS:EmbedNativeEditBox(seed, keepFocusState)
    if not self.mainWindow or not self.frameDB or not self.frameDB.nativeInputMode then return false end
    local edit = self:GetNativeEditBox()
    if not edit then return false end
    self:InstallNativeEditBoxHooks()
    self:ReanchorNativeEditBox(edit)
    if not keepFocusState then
        if edit.Show then edit:Show() end
        if seed ~= nil and edit.SetText then edit:SetText(seed or "") end
        if edit.SetCursorPosition and edit.GetText then edit:SetCursorPosition(string.len(edit:GetText() or "")) end
        if edit.SetFocus then edit:SetFocus() end
    end
    self:UpdateNativeVisualChannel(true)
    return true
end

function CS:StartNativeInputWatcher()
    -- Detection-only watcher. It does not show, focus, reopen, or send anything through Blizzard's editbox.
    if not self.nativeInputWatcher then
        local f = CreateFrame("Frame")
        f.elapsed = 0
        f:SetScript("OnUpdate", function(frame, elapsed)
            frame.elapsed = (frame.elapsed or 0) + (elapsed or 0)
            if frame.elapsed < 0.10 then return end
            frame.elapsed = 0
            if CS.frameDB and CS.frameDB.nativeInputMode then
                CS:UpdateNativeVisualChannel(false)
                local edit = CS:GetNativeEditBox()
                if edit and edit.IsShown and edit:IsShown() then CS:UpdateNativeTextInsets(edit) end
            end
        end)
        self.nativeInputWatcher = f
    end
    self.nativeInputWatcher.elapsed = 0
    self.nativeInputWatcher:Show()
end

function CS:StopNativeInputWatcher()
    if self.nativeInputWatcher then self.nativeInputWatcher:Hide() end
end

function CS:UpdateNativeInputMode()
    if not self.mainWindow then return end
    self:StopNativeInputWatcher()
    if self.frameDB and self.frameDB.nativeInputMode then
        self:ScheduleNativeEditBoxDock()
        -- Manual-only native mode: visible ChatSmithing shell, real Blizzard editbox only when opened.
        if self.mainWindow.input then
            self.mainWindow.input:Show(); self.mainWindow.input:ClearFocus(); self.mainWindow.input:SetText("")
            if self.mainWindow.input.EnableKeyboard then self.mainWindow.input:EnableKeyboard(false) end
            self:ApplyBackdrop(self.mainWindow.input, self:GetTheme().input, self:GetInputBorderColor())
        end
        self.nativeVisualChannel = self:ReadNativeEditBoxChannel() or self.frameDB.inputChannel or "SAY"
        self:InstallNativeEditBoxHooks()
        -- Automatic docking uses scheduled point-only anchoring. It never reparents the native editbox.
        self:UpdateChannelButton()
        self:StartNativeInputWatcher()
    else
        self.nativeVisualChannel = nil
        self:RestoreNativeEditBox()
        if self.mainWindow.input then
            if self.mainWindow.input.EnableKeyboard then self.mainWindow.input:EnableKeyboard(true) end
            self.mainWindow.input:Show()
        end
        self:UpdateChannelButton()
    end
    if self.frameDB and self.frameDB.hideBlizzard then self:ApplyBlizzardChatHiddenState() end
end

function CS:SetNativeInputMode(enabled)
    if not self.frameDB then return end
    self.frameDB.nativeInputMode = enabled and true or false
    if self.frameDB.nativeInputMode then
        self.frameDB.inputPriority = "blizzard"
    else
        self.frameDB.inputPriority = "cs"
    end
    self:UpdateNativeInputMode()
    self:LayoutMainWindow()
    self:ScheduleMessageRefresh()
    self:ApplyKeyCapture()
    self:RefreshControlCenter()
    if self.frameDB.nativeInputMode then
        self:Print("native Blizzard editbox mode enabled. Keyboard ownership is locked to Blizzard; Blizzard editbox will be point-docked into ChatSmithing when it opens. Use /cs nativeopen if needed.")
    else
        self:Print("native Blizzard editbox mode disabled. Keyboard ownership returned to ChatSmithing.")
    end
end

function CS:OpenNativeInput(seed)
    if not self.frameDB then return end
    if not self.frameDB.nativeInputMode then self:SetNativeInputMode(true) end
    self.frameDB.inputPriority = "blizzard"
    self:ApplyKeyCapture()
    self:LayoutMainWindow()
    self:EmbedNativeEditBox(seed, false)
    self:UpdateNativeVisualChannel(true)
end

function CS:OpenInput(seed)
    if not self.mainWindow then return end
    if not self.mainWindow:IsShown() then self.mainWindow:Show(); if self.frameDB then self.frameDB.shown = true end end
    if self.frameDB and self.frameDB.nativeInputMode then
        if self:EmbedNativeEditBox(seed, false) then return end
    end
    if self.mainWindow.input then
        self.mainWindow.input:SetFocus()
        if seed then
            self.mainWindow.input:SetText(seed)
            if self.mainWindow.input.SetCursorPosition then self.mainWindow.input:SetCursorPosition(string.len(seed)) end
        end
    end
end

function ChatSmithing_OpenChat()
    if ChatSmithing and ChatSmithing.OpenInput then ChatSmithing:OpenInput("") end
end

function ChatSmithing_OpenSlash()
    if ChatSmithing and ChatSmithing.OpenInput then ChatSmithing:OpenInput("/") end
end

function CS:CreateKeyCaptureButtons()
    if self.openChatButton then return end
    local b = CreateFrame("Button", "ChatSmithingOpenChatButton", UIParent)
    b:SetWidth(1); b:SetHeight(1); b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -100, 100)
    if b.RegisterForClicks then b:RegisterForClicks("AnyUp") end
    b:SetScript("OnClick", function() if not CS:HasKeyboardFocus() then CS:OpenInput("") end end)
    self.openChatButton = b
    local s = CreateFrame("Button", "ChatSmithingOpenSlashButton", UIParent)
    s:SetWidth(1); s:SetHeight(1); s:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -102, 100)
    if s.RegisterForClicks then s:RegisterForClicks("AnyUp") end
    s:SetScript("OnClick", function() if not CS:HasKeyboardFocus() then CS:OpenInput("/") end end)
    self.openSlashButton = s
end

function CS:ShouldCaptureInputKeys()
    if not self.frameDB then return true end
    local p = string.lower(tostring(self.frameDB.inputPriority or "cs"))
    if p == "blizzard" or p == "blizz" then return false end
    if p == "auto" then return self.frameDB.hideBlizzard and true or false end
    return true
end

function CS:HasKeyboardFocus()
    return GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() ~= nil
end

function CS:ApplyKeyCapture()
    if InCombatLockdown and InCombatLockdown() then self._keyCapturePending = true; return end
    self._keyCapturePending = nil
    self:CreateKeyCaptureButtons()
    if not SetOverrideBindingClick or not ClearOverrideBindings then return end
    if self.openChatButton then pcall(ClearOverrideBindings, self.openChatButton) end
    if self.openSlashButton then pcall(ClearOverrideBindings, self.openSlashButton) end
    if not self.frameDB then return end
    local capture = self:ShouldCaptureInputKeys() and not self:HasKeyboardFocus()
    self._captureHasFocus = self:HasKeyboardFocus()
    if not self.keyCaptureWatcher then
        self.keyCaptureWatcher = CreateFrame("Frame")
        self.keyCaptureWatcher:SetScript("OnUpdate", function(frame, elapsed)
            frame.elapsed = (frame.elapsed or 0) + (elapsed or 0)
            if frame.elapsed < 0.1 then return end
            frame.elapsed = 0
            if CS._captureHasFocus ~= CS:HasKeyboardFocus() or CS._keyCapturePending then CS:ApplyKeyCapture() end
        end)
    end
    if self:ShouldCaptureInputKeys() then self.keyCaptureWatcher:Show() else self.keyCaptureWatcher:Hide() end
    if capture and self.frameDB.captureEnter ~= false and self.openChatButton then
        pcall(SetOverrideBindingClick, self.openChatButton, true, "ENTER", "ChatSmithingOpenChatButton")
        pcall(SetOverrideBindingClick, self.openChatButton, true, "NUMPADENTER", "ChatSmithingOpenChatButton")
    end
    if capture and self.frameDB.captureSlash ~= false and self.openSlashButton then
        pcall(SetOverrideBindingClick, self.openSlashButton, true, "/", "ChatSmithingOpenSlashButton")
    end
end

function CS:SetEnterCapture(enabled)
    if not self.frameDB then return end
    self.frameDB.captureEnter = enabled and true or false
    self:ApplyKeyCapture()
    self:Print("Enter capture " .. (self.frameDB.captureEnter and "enabled." or "disabled."))
end

function CS:SetSlashCapture(enabled)
    if not self.frameDB then return end
    self.frameDB.captureSlash = enabled and true or false
    self:ApplyKeyCapture()
    self:Print("Slash-key capture " .. (self.frameDB.captureSlash and "enabled." or "disabled."))
end

function CS:SetInputPriority(mode)
    if not self.frameDB then return end
    mode = string.lower(tostring(mode or "cs"))
    if mode == "blizz" then mode = "blizzard" end
    if mode ~= "cs" and mode ~= "blizzard" and mode ~= "auto" then mode = "cs" end
    if self.frameDB.nativeInputMode and mode ~= "blizzard" then
        mode = "blizzard"
        self:Print("native input uses Blizzard keyboard ownership. Use /cs nativeinput off before switching ownership to ChatSmithing.", 1, 0.72, 0.25)
    end
    self.frameDB.inputPriority = mode
    self:ApplyKeyCapture()
    self:UpdateNativeInputMode()
    self:RefreshControlCenter()
    self:Print("input priority: " .. mode)
end

function CS:SetWhisperPratFormat(enabled)
    if not self.frameDB then return end
    self.frameDB.whisperPratFormat = enabled and true or false
    self:RefreshMessages()
    self:RefreshControlCenter()
end

function CS:SetTimestampMode(mode)
    if not self.frameDB then return end
    mode = string.lower(tostring(mode or "seconds"))
    if mode == "sec" or mode == "second" then mode = "seconds" end
    if mode == "min" or mode == "minute" then mode = "minutes" end
    if mode ~= "seconds" and mode ~= "minutes" and mode ~= "off" then mode = "seconds" end
    self.frameDB.timestampMode = mode
    self:RefreshControlCenter()
    self:Print("timestamp mode: " .. mode .. " (new messages only).")
end

function CS:SetColorMode(mode)
    if not self.frameDB then return end
    mode = string.lower(tostring(mode or "prat"))
    if mode == "event" or mode == "prefix" then mode = "prat" end
    if mode ~= "prat" and mode ~= "full" and mode ~= "plain" then mode = "prat" end
    self.frameDB.colorMode = mode
    self:RefreshControlCenter()
    self:Print("chat color mode: " .. mode .. " (new messages only).")
end

function CS:SetChannelSelectorShown(enabled)
    if not self.frameDB then return end
    self.frameDB.showChannelSelector = enabled and true or false
    self:LayoutMainWindow()
    self:RefreshControlCenter()
    self:Print(self.frameDB.showChannelSelector and "channel selector shown." or "channel selector hidden.")
end




function CS:GetWatchFilters()
    if not self.db then return {} end
    self.db.filters = self.db.filters or {}
    return self.db.filters
end

function CS:NormalizeFilterName(text)
    local value = CS_Trim(text or "")
    value = string.gsub(value, "^%s+", "")
    value = string.gsub(value, "%s+$", "")
    return value
end

function CS:FindWatchFilterIndex(text)
    local needle = string.lower(self:NormalizeFilterName(text))
    if needle == "" then return nil end
    local filters = self:GetWatchFilters()
    for i = 1, table.getn(filters) do
        local f = filters[i]
        if f and string.lower(tostring(f.match or f.text or f.name or "")) == needle then return i end
    end
    return nil
end

function CS:MakeFilterId(prefix)
    local base = tostring(prefix or "filter") .. "_"
    local stamp = GetTime and math.floor((GetTime() or 0) * 1000) or 0
    return base .. tostring(stamp) .. "_" .. tostring(math.random and math.random(1000, 9999) or table.getn(self:GetWatchFilters()) + 1)
end

function CS:EnsureFilterShape(filter)
    if type(filter) ~= "table" then return nil end
    filter.type = filter.type or "watch"
    filter.direction = filter.direction or "inbound"
    filter.mode = filter.mode or "plain"
    filter.matchMode = string.lower(tostring(filter.matchMode or "contains"))
    if filter.matchMode ~= "contains" and filter.matchMode ~= "exact" and filter.matchMode ~= "starts" and filter.matchMode ~= "ends" then filter.matchMode = "contains" end
    if filter.caseSensitive == nil then filter.caseSensitive = false end
    filter.actions = filter.actions or {}
    if filter.actions.mark == nil then filter.actions.mark = true end
    if filter.actions.tabAlert == nil then filter.actions.tabAlert = true end
    if filter.actions.block == nil then filter.actions.block = false end
    if filter.actions.copyFiltered == nil then filter.actions.copyFiltered = false end
    if filter.actions.saveToStash == nil then filter.actions.saveToStash = false end
    if filter.hits == nil then filter.hits = 0 end
    if filter.name == nil or filter.name == "" then
        local match = CS_Trim(filter.match or filter.text or "")
        filter.name = match ~= "" and ("Watch: " .. match) or "New Watch"
    end
    return filter
end

function CS:RememberFilterHit(filter, record, plainText)
    if not filter then return end
    filter.hits = (tonumber(filter.hits or 0) or 0) + 1
    filter.lastMatchedAt = GetTime and GetTime() or 0
    filter.lastMatchedEvent = record and record.event or nil
    filter.lastMatchedChannel = record and record.channelString or nil
    local preview = tostring(plainText or (record and (record.rawText or record.text)) or "")
    preview = CS_StripChatCodes(preview)
    if string.len(preview) > 160 then preview = string.sub(preview, 1, 157) .. "..." end
    filter.lastMatchedText = preview
    self.filterHitLog = self.filterHitLog or {}
    table.insert(self.filterHitLog, { time = filter.lastMatchedAt, name = filter.name, match = filter.match or filter.text, event = filter.lastMatchedEvent, text = preview })
    local max = CS_Clamp((self.frameDB and self.frameDB.maxFilterHitLog) or 80, 10, 300)
    while table.getn(self.filterHitLog) > max do table.remove(self.filterHitLog, 1) end
end

function CS:ResetSelectedFilterStats()
    local filter = self:GetSelectedFilter(); if not filter then return end
    filter.hits = 0
    filter.lastMatchedAt = nil
    filter.lastMatchedEvent = nil
    filter.lastMatchedChannel = nil
    filter.lastMatchedText = nil
    filter.testMatches = nil
    filter.testPreview = nil
    filter.testedAt = nil
    self:RefreshControlCenter()
end

function CS:ListFilterHits()
    local filters = self:GetWatchFilters()
    if table.getn(filters) == 0 then self:Print("filter hits: no filters"); return end
    for i = 1, table.getn(filters) do
        local f = self:EnsureFilterShape(filters[i])
        self:Print(tostring(i) .. ". " .. tostring(f.name or "Filter") .. " hits=" .. tostring(f.hits or 0) .. " last=" .. tostring(f.lastMatchedText or "none"))
    end
end

function CS:TestSelectedFilterAgainstActiveTab()
    local filter = self:GetSelectedFilter()
    if not filter then self:Print("filter test: no rule selected"); return end
    self:SaveSelectedFilterFromFields()
    filter = self:GetSelectedFilter() or filter
    local tabId = (self.frameDB and self.frameDB.activeTab)
    local lines = (self.messages and self.messages[tabId]) or {}
    local count, preview = 0, nil
    for i = 1, table.getn(lines) do
        local item = lines[i]
        local plain = self:GetFilterPlainText(item)
        if self:FilterMatchesText(filter, plain, item) then
            count = count + 1
            if not preview then preview = plain end
        end
    end
    filter.testMatches = count
    filter.testedAt = GetTime and GetTime() or 0
    filter.testPreview = preview and (string.len(preview) > 140 and (string.sub(preview, 1, 137) .. "...") or preview) or nil
    local actions = filter.actions or {}
    local fired = {}
    if actions.mark ~= false then table.insert(fired, "mark") end
    if actions.sound == true or (actions.sound ~= false and filter.sound ~= false and self.frameDB and self.frameDB.watchFiltersSound == true) then table.insert(fired, "sound") end
    if actions.tabAlert ~= false then table.insert(fired, "tab") end
    if actions.block == true then table.insert(fired, "hide") end
    self:Print("filter test: " .. tostring(filter.name or filter.match or "Filter") .. " matched " .. tostring(count) .. " line(s) in " .. tostring(tabId) .. ". scope=" .. tostring(self:GetFilterScopeText(filter)) .. " mode=" .. tostring(filter.matchMode or "contains") .. " actions=" .. tostring(table.concat(fired, ",")))
    self:RefreshControlCenter()
end

function CS:PlaySelectedFilterSoundTest()
    self:PlayWatchFilterSound()
    self:Print("filter sound test played.")
end


function CS:GetSelectedFilterIndex()
    local filters = self:GetWatchFilters()
    local count = table.getn(filters)
    if count == 0 then
        if self.db and self.db.control then self.db.control.selectedFilterIndex = 0 end
        return 0
    end
    local idx = 1
    if self.db and self.db.control then idx = tonumber(self.db.control.selectedFilterIndex or 1) or 1 end
    if idx < 1 then idx = 1 end
    if idx > count then idx = count end
    if self.db and self.db.control then self.db.control.selectedFilterIndex = idx end
    return idx
end

function CS:GetSelectedFilter()
    local idx = self:GetSelectedFilterIndex()
    if idx <= 0 then return nil, 0 end
    local filters = self:GetWatchFilters()
    local filter = filters[idx]
    self:EnsureFilterShape(filter)
    return filter, idx
end

function CS:SelectWatchFilter(index)
    index = tonumber(index or 0) or 0
    local filters = self:GetWatchFilters()
    local count = table.getn(filters)
    if count == 0 then index = 0 elseif index < 1 then index = 1 elseif index > count then index = count end
    self.db.control = self.db.control or {}
    self.db.control.selectedFilterIndex = index
    self:RefreshControlCenter()
end

function CS:NewWatchFilter(match, options)
    match = self:NormalizeFilterName(match or "")
    local filters = self:GetWatchFilters()
    local name = options and options.name or (match ~= "" and ("Watch: " .. match) or "New Watch")
    local base = name
    local n = 2
    local function nameExists(value)
        for i = 1, table.getn(filters) do if filters[i] and filters[i].name == value then return true end end
        return false
    end
    while nameExists(name) do name = base .. " " .. tostring(n); n = n + 1 end
    local filter = {
        id = self:MakeFilterId("watch"),
        type = "watch",
        name = name,
        enabled = true,
        direction = "inbound",
        mode = "plain",
        matchMode = "contains",
        caseSensitive = false,
        match = match,
        sound = nil,
        channels = nil,
        actions = { mark = true, sound = nil, tabAlert = true, block = false, copyFiltered = false, saveToStash = false },
    }
    if options then for key, value in pairs(options) do if key ~= "name" then filter[key] = value end end end
    table.insert(filters, filter)
    self.db.control = self.db.control or {}
    self.db.control.selectedFilterIndex = table.getn(filters)
    self:RefreshControlCenter(); self:RefreshTabs(); self:ScheduleMessageRefresh()
    return filter
end

function CS:GetFilterMessageBody(record)
    return CS_Trim((self:GetPlainDisplayText(record.rawText or ""):gsub("%s+", " ")))
end

function CS:CanBlockChatMessage(record)
    return type(record) == "table" and type(record.event) == "string" and record.event:match("^CHAT_MSG_")
        and type(record.rawText) == "string" and #record.rawText > 0 and #record.rawText <= 4000
        and not record.filterBlocked and not record.diagnostic and not record.combatEvent
        and (record.event ~= "CHAT_MSG_CHANNEL" or self:TabChannelKey(record.channelString) ~= "")
end

function CS:BlockChatMessage(record)
    if not self:CanBlockChatMessage(record) then return end
    local body = self:GetFilterMessageBody(record)
    if body == "" then return end
    local channel = record.event == "CHAT_MSG_CHANNEL" and self:TabChannelKey(record.channelString) or nil
    local category = self:FilterEventCategory(record)
    local filters = self:GetWatchFilters()
    for index, rule in ipairs(filters) do
        if rule.matchBody and rule.matchMode == "exact" and rule.eventsCSV == record.event and rule.exactChannel == channel
            and rule.direction == "inbound" and rule.actions and rule.actions.block
            and self:FilterMatchesText(rule, self:GetFilterPlainText(record), record) then
            self.forgeSelection.filters = index
            self:Print("A rule already blocks this exact message.")
            return rule
        end
    end
    if #filters >= 500 then self:Print("The message rule list is full. Remove a rule before adding another."); return end
    local name = body:gsub("|", "")
    if #name > 70 then name = name:sub(1, 70):gsub("[\194-\244][\128-\191]*$", "") .. "..." end
    local rule = self:NewWatchFilter(body, {
        name = "Block: " .. name, matchMode = "exact", matchBody = true, caseSensitive = true, eventsCSV = record.event,
        exactChannel = channel, channels = {[category] = true},
        actions = {block = true, mark = false, tabAlert = false, sound = false},
    })
    self.forgeSelection.filters = #filters
    self:RefreshControlCenter()
    if self.frameDB.watchFiltersEnabled == false then
        self:Print("Rule saved. Enable filters under Filters & alerts > Message rules to apply it.")
    else
        self:Print("Future copies of this exact message will be hidden in ChatSmithing. Manage it under Filters & alerts > Message rules.")
    end
    return rule
end

function CS:FindRetainedChatMessage(tab, messageID)
    local list = self.messages[tab] or {}
    for i = #list, 1, -1 do
        local record = list[i]
        if type(record) == "table" and record.messageId == messageID then return record end
    end
end

function CS:ShowChatMessageActions(owner, messageID, player)
    local main = self.mainWindow and self.mainWindow.chat
    local tab = owner ~= main and owner._csTabId or self.frameDB.activeTab
    local record = self:FindRetainedChatMessage(tab, messageID)
    if not self:CanBlockChatMessage(record) or CS_CleanPlayerName(record.author) ~= player then return end
    self:HideChatHyperlinkTooltip("message-actions")
    local profile = self.db
    self:ForgeDropdown(owner, {{label = "Block this exact message", value = "block"}, {label = "Cancel", value = "cancel"}},
        nil, function(action) if action == "block" and self.db == profile then self:BlockChatMessage(record) end end)
    return true
end

function CS:ShowRecentBlockMessages(tab, anchor)
    local list = self.messages[tab] or {}
    local choices = {}
    for i = #list, 1, -1 do
        local record = list[i]
        if self:CanBlockChatMessage(record) and record.messageId and self:IsForgeRecordVisible(tab, record) then
            local text = self:GetFilterMessageBody(record):gsub("|", "||")
            if text ~= "" then
                local label = record.author and record.author ~= "" and record.author .. ": " .. text or text
                choices[#choices + 1] = {label = label, value = record.messageId}
                if #choices >= 60 then break end
            end
        end
    end
    if #choices == 0 then self:Print("There are no recent messages to block in this tab."); return end
    local profile = self.db
    self:ForgeDropdown(anchor, choices, nil, function(messageID)
        if self.db ~= profile then return end
        local record = self:FindRetainedChatMessage(tab, messageID)
        if not record then self:Print("That message is no longer in the tab."); return end
        self:ConfirmConfigAction("Block this exact message?", self:GetFilterMessageBody(record):sub(1, 180):gsub("|", "||"),
            function() if self.db == profile then self:BlockChatMessage(record) end end)
    end)
end

function CS:DuplicateSelectedFilter()
    local filter, idx = self:GetSelectedFilter()
    if not filter then self:NewWatchFilter(""); return end
    local copy = CS_CopyTable(filter)
    copy.id = self:MakeFilterId(copy.type or "filter")
    copy.name = tostring(copy.name or "Filter") .. " Copy"
    local filters = self:GetWatchFilters()
    table.insert(filters, copy)
    self.db.control = self.db.control or {}
    self.db.control.selectedFilterIndex = table.getn(filters)
    self:RefreshControlCenter(); self:RefreshTabs(); self:ScheduleMessageRefresh()
end

function CS:DeleteSelectedFilter()
    local idx = self:GetSelectedFilterIndex()
    if idx <= 0 then return end
    local filters = self:GetWatchFilters()
    table.remove(filters, idx)
    self.watchUnread = {}
    local count = table.getn(filters)
    if idx > count then idx = count end
    if self.db and self.db.control then self.db.control.selectedFilterIndex = idx end
    self:RefreshControlCenter(); self:RefreshTabs(); self:ScheduleMessageRefresh()
end

function CS:SaveSelectedFilterFromFields()
    local filter = self:GetSelectedFilter()
    if not filter then filter = self:NewWatchFilter("") end
    local ui = self.controlUI or {}
    local name = ui.filterNameBox and CS_Trim(ui.filterNameBox:GetText() or "") or ""
    local match = ui.filterMatchBox and CS_Trim(ui.filterMatchBox:GetText() or "") or ""
    if name == "" then name = match ~= "" and ("Watch: " .. match) or "New Watch" end
    filter.name = name
    filter.match = match
    filter.text = match
    filter.type = filter.type or "watch"
    filter.direction = "inbound"
    filter.mode = "plain"
    filter.matchMode = filter.matchMode or "contains"
    self:EnsureFilterShape(filter)
    self:RefreshControlCenter(); self:RefreshTabs(); self:ScheduleMessageRefresh()
end

function CS:ToggleSelectedFilterEnabled()
    local filter = self:GetSelectedFilter(); if not filter then return end
    filter.enabled = not (filter.enabled ~= false)
    self.watchUnread = {}
    self:RefreshControlCenter(); self:RefreshTabs(); self:ScheduleMessageRefresh()
end

function CS:ToggleSelectedFilterCase()
    local filter = self:GetSelectedFilter(); if not filter then return end
    filter.caseSensitive = not (filter.caseSensitive == true)
    self:RefreshControlCenter(); self:ScheduleMessageRefresh()
end

function CS:ToggleSelectedFilterMatchMode()
    local filter = self:GetSelectedFilter(); if not filter then return end
    local order = {"contains", "exact", "starts", "ends"}
    local current = string.lower(tostring(filter.matchMode or "contains"))
    local nextIndex = 1
    for i = 1, table.getn(order) do
        if order[i] == current then nextIndex = i + 1; break end
    end
    if nextIndex > table.getn(order) then nextIndex = 1 end
    filter.matchMode = order[nextIndex]
    self:RefreshControlCenter(); self:ScheduleMessageRefresh()
end

function CS:ToggleSelectedFilterAction(action)
    local filter = self:GetSelectedFilter(); if not filter then return end
    filter.actions = filter.actions or {}
    if action == "sound" then
        filter.actions.sound = not (filter.actions.sound == true)
        filter.sound = filter.actions.sound
    elseif action == "tabAlert" or action == "tabs" then
        filter.actions.tabAlert = not (filter.actions.tabAlert ~= false)
        if filter.actions.tabAlert == false then self.watchUnread = {} end
    elseif action == "mark" then
        filter.actions.mark = not (filter.actions.mark ~= false)
    elseif action == "block" then
        filter.actions.block = not (filter.actions.block == true)
    elseif action == "copyFiltered" or action == "copy" then
        filter.actions.copyFiltered = not (filter.actions.copyFiltered == true)
        if filter.actions.copyFiltered then self:EnsureFilteredTab(true) end
    elseif action == "saveToStash" or action == "stash" then
        filter.actions.saveToStash = not (filter.actions.saveToStash == true)
    end
    self:RefreshControlCenter(); self:RefreshTabs(); self:ScheduleMessageRefresh()
end

function CS:FilterEventCategory(record)
    local event = type(record) == "table" and tostring(record.event or "") or ""
    if event == "CHAT_MSG_SAY" then return "say" end
    if event == "CHAT_MSG_YELL" then return "yell" end
    if event == "CHAT_MSG_GUILD" then return "guild" end
    if event == "CHAT_MSG_OFFICER" then return "officer" end
    if event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_PARTY_LEADER" then return "party" end
    if event == "CHAT_MSG_RAID" or event == "CHAT_MSG_RAID_LEADER" or event == "CHAT_MSG_RAID_WARNING" then return "raid" end
    if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then return "whisper" end
    if event == "CHAT_MSG_CHANNEL" then return "channel" end
    if event == "CHAT_MSG_EMOTE" or event == "CHAT_MSG_TEXT_EMOTE" then return "emote" end
    if event == "CHAT_MSG_ACHIEVEMENT" or event == "CHAT_MSG_GUILD_ACHIEVEMENT" then return "achievement" end
    if string.find(event, "^CHAT_MSG_MONSTER_") or string.find(event, "^CHAT_MSG_RAID_BOSS_") then return "monster" end
    if event == "UI_ERROR_MESSAGE" then return "error" end
    if event == "CHAT_MSG_LOOT" or event == "CHAT_MSG_MONEY" or event == "CHAT_MSG_SKILL" or event == "CHAT_MSG_CURRENCY" or event == "CHAT_MSG_TRADESKILLS" or event == "CHAT_MSG_OPENING" or event == "CHAT_MSG_COMBAT_XP_GAIN" or event == "CHAT_MSG_COMBAT_HONOR_GAIN" or event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then return "loot" end
    if event == "CHAT_MSG_SYSTEM" or event == "UI_INFO_MESSAGE" or event == "CS_MIRROR" then return "system" end
    return "other"
end

function CS:FilterAllowsRecord(filter, record)
    if not filter then return false end
    if filter.exactChannel and filter.exactChannel ~= "" then
        if not record or record.event ~= "CHAT_MSG_CHANNEL" or self:TabChannelKey(record.channelString) ~= filter.exactChannel then return false end
    end
    local channels = filter.channels
    if type(channels) ~= "table" then return true end
    if channels.all == true then return true end
    local any = false
    for k, v in pairs(channels) do if k ~= "all" and v == true then any = true end end
    if not any then return true end
    local cat = self:FilterEventCategory(record)
    return channels[cat] == true
end

function CS:ToggleSelectedFilterScope(category)
    local filter = self:GetSelectedFilter(); if not filter then return end
    category = string.lower(tostring(category or "all"))
    if category == "all" then
        filter.channels = nil
    else
        filter.channels = filter.channels or {}
        filter.channels.all = nil
        filter.channels[category] = not (filter.channels[category] == true)
        local any = false
        for k, v in pairs(filter.channels) do if k ~= "all" and v == true then any = true end end
        if not any then filter.channels = nil end
    end
    self:RefreshControlCenter(); self:ScheduleMessageRefresh()
end

function CS:GetFilterScopeText(filter)
    if not filter or type(filter.channels) ~= "table" or filter.channels.all == true then return "All chat categories" end
    local order = {"say", "yell", "guild", "officer", "party", "raid", "whisper", "channel", "system", "loot", "emote", "achievement", "error", "monster"}
    local names = { say="Say", yell="Yell", guild="Guild", officer="Officer", party="Party", raid="Raid", whisper="Whisper", channel="Channel", system="System", loot="Loot", emote="Emote", achievement="Achievement", error="Error", monster="Monster" }
    local out = {}
    for i = 1, table.getn(order) do local k = order[i]; if filter.channels[k] == true then table.insert(out, names[k] or k) end end
    if table.getn(out) == 0 then return "All chat categories" end
    return table.concat(out, ", ")
end

function CS:GetFilterPlainText(item)
    local text = CS_MessageText(item)
    text = CS_StripChatCodes(text or "")
    text = string.gsub(text, "%s+", " ")
    return text
end

function CS:FilterMatchesText(filter, plainText, record)
    if not filter or filter.enabled == false then return false end
    if filter.direction and filter.direction ~= "inbound" then return false end
    if not self:FilterAllowsRecord(filter, record) then return false end
    local needle = tostring(filter.match or filter.text or "")
    needle = CS_Trim(needle)
    if needle == "" then return false end
    local hay = tostring(plainText or "")
    if filter.caseSensitive ~= true then
        needle = string.lower(needle)
        hay = string.lower(hay)
    end
    local mode = string.lower(tostring(filter.matchMode or "contains"))
    if mode == "exact" then return hay == needle end
    if mode == "starts" then return string.sub(hay, 1, string.len(needle)) == needle end
    if mode == "ends" then return string.len(hay) >= string.len(needle) and string.sub(hay, -string.len(needle)) == needle end
    return string.find(hay, needle, 1, true) ~= nil
end

function CS:GetStashEntries()
    if not self.db then return {} end
    self.db.stash = self.db.stash or {}
    return self.db.stash
end

function CS:ClearStashEntries()
    if self.db then self.db.stash = {} end
    if self.stashFrame and self.stashFrame.edit then self.stashFrame.edit:SetText("") end
end

function CS:BuildStashText()
    local entries = self:GetStashEntries()
    if table.getn(entries) == 0 then return "No stashed messages yet." end
    local lines = {}
    for i = table.getn(entries), 1, -1 do
        local e = entries[i]
        local prefix = ""
        if e and e.filter and e.filter ~= "" then prefix = "[" .. tostring(e.filter) .. "] " end
        local text = tostring((e and e.text) or "")
        table.insert(lines, prefix .. text)
    end
    return table.concat(lines, "\n")
end

function CS:RefreshStashViewer()
    if not self.stashFrame then return end
    if self.stashFrame.edit then self.stashFrame.edit:SetText(self:BuildStashText()) end
end

function CS:ShowStashViewer()
    if not self.stashFrame then
        local f = CreateFrame("Frame", "ChatSmithing_StashViewer", UIParent)
        self.stashFrame = f
        f:SetFrameStrata("DIALOG"); f:SetFrameLevel(120); f:SetWidth(680); f:SetHeight(420); f:SetPoint("CENTER", UIParent, "CENTER", 30, -20); f:EnableMouse(true); f:SetMovable(true)
        if f.SetClampedToScreen then f:SetClampedToScreen(true) end
        if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        self:ApplyBackdrop(f, self:GetTheme().bg, self:GetTheme().border)
        f.title = self:CreateText(f, "ChatSmithing Stash", "LEFT"); f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10); f.title:SetWidth(220); f.title:SetHeight(20)
        local close = self:CreateButton(f, "X", 24, 20); close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8); close:SetScript("OnClick", function() f:Hide() end)
        local selectAll = self:CreateButton(f, "Select All", 84, 20); selectAll:SetPoint("TOPRIGHT", close, "TOPLEFT", -6, 0); selectAll:SetScript("OnClick", function() if f.edit then f.edit:SetFocus(); f.edit:HighlightText() end end)
        local clear = self:CreateButton(f, "Clear", 54, 20); clear:SetPoint("TOPRIGHT", selectAll, "TOPLEFT", -6, 0); clear:SetScript("OnClick", function() CS:ClearStashEntries(); CS:RefreshStashViewer() end)
        local sf = CreateFrame("ScrollFrame", nil, f)
        f.scroll = sf
        sf:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -40)
        sf:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -36, 46)
        self:ApplyBackdrop(sf, self:GetTheme().input or {0,0,0,0.9}, self:GetTheme().border)
        local eb = CreateFrame("EditBox", nil, sf)
        f.edit = eb
        eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetFontObject(ChatFontNormal); eb:SetTextInsets(8, 8, 8, 12)
        eb:SetWidth(598); eb:SetHeight(1200)
        sf:SetScrollChild(eb)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        local slider = CreateFrame("Slider", nil, f)
        f.scrollbar = slider
        slider:SetOrientation("VERTICAL"); slider:SetWidth(14)
        slider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -44)
        slider:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 50)
        slider:SetMinMaxValues(0, 1); slider:SetValueStep(36); slider:SetValue(0)
        self:ApplyBackdrop(slider, {0.012,0.012,0.016,0.78}, self:GetTheme().border)
        local thumb = slider:CreateTexture(nil, "OVERLAY")
        thumb:SetTexture("Interface\\Buttons\\WHITE8X8"); thumb:SetWidth(12); thumb:SetHeight(52)
        local ab = self:GetTheme().activeBorder or {0.95,0.78,0.30,1}
        thumb:SetVertexColor(ab[1] or 0.95, ab[2] or 0.78, ab[3] or 0.30, 0.96)
        slider:SetThumbTexture(thumb)
        slider:SetScript("OnValueChanged", function(self, value) sf:SetVerticalScroll(value or 0) end)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(self, delta) local minv,maxv=slider:GetMinMaxValues(); local v=slider:GetValue() or 0; if delta and delta>0 then v=v-48 else v=v+48 end; if v<minv then v=minv end; if v>maxv then v=maxv end; slider:SetValue(v) end)
    end
    self:ApplyBackdrop(self.stashFrame, self:GetTheme().bg, self:GetTheme().border)
    local text = self:BuildStashText()
    self.stashFrame.edit:SetText(text)
    local lineCount = 1
    for _ in string.gmatch(text, "\n") do lineCount = lineCount + 1 end
    local visible = math.max(220, (self.stashFrame:GetHeight() or 420) - 72)
    if self.stashFrame.scroll and self.stashFrame.scroll.GetHeight and (self.stashFrame.scroll:GetHeight() or 0) > 0 then visible = self.stashFrame.scroll:GetHeight() end
    local h = math.max(visible + 12, math.min(9000, lineCount * 17 + 48))
    self.stashFrame.edit:SetHeight(h)
    local maxScroll = math.max(0, h - visible + 6)
    self.stashFrame.scrollbar:SetMinMaxValues(0, maxScroll)
    self.stashFrame.scrollbar:SetValue(0)
    self.stashFrame:Show()
    self:ClampFrameToScreen(self.stashFrame, 8)
end

function CS:EnsureFilteredTab(explicit)
    if not self.db then return "filtered" end
    if self.db.filteredTabDeleted and not explicit then return nil end
    if explicit then self.db.filteredTabDeleted = nil end
    self.db.tabs = self.db.tabs or {}
    local cfg = self.db.tabs.filtered
    if not cfg then
        local maxOrder = 0
        for id, tab in pairs(self.db.tabs) do if type(tab) == "table" then maxOrder = math.max(maxOrder, tonumber(tab.order or 0) or 0) end end
        cfg = { id = "filtered", name = "Filtered", order = maxOrder + 1, shown = true, custom = true, filter = "filtered" }
        self.db.tabs.filtered = cfg
        self:RebuildTabs()
        if self.mainWindow then self:LayoutMainWindow() end
        self:RefreshTabs()
    elseif cfg.shown == false and explicit then
        cfg.shown = true
        self:RebuildTabs()
        if self.mainWindow then self:LayoutMainWindow() end
        self:RefreshTabs()
    end
    return "filtered"
end

function CS:AddRecordToFilteredTab(record)
    if type(record) ~= "table" then return end
    local tabId = self:EnsureFilteredTab()
    if not tabId then return end
    if record._filteredCopy then return end
    local copy = CS_CopyTable(record)
    record._filteredCopy = copy
    copy.filteredCopy = true
    copy.filterTabAlert = true
    copy.filterMarker = record.filterMarker
    self:AddLine(tabId, copy, true)
    if self.frameDB and self.frameDB.activeTab == tabId then self:RefreshMessages() else self:RefreshTabs() end
end

function CS:AddRecordToStash(record)
    if type(record) ~= "table" then return end
    local entries = self:GetStashEntries()
    table.insert(entries, {
        time = GetTime and GetTime() or 0,
        event = record.event,
        tab = record._originalTab or nil,
        filter = record.filterMatches and record.filterMatches[1] or nil,
        text = CS_StripChatCodes(tostring(record.rawText or record.text or "")),
    })
    local max = CS_Clamp((self.frameDB and self.frameDB.stashCount) or 100, 20, 400)
    while table.getn(entries) > max do table.remove(entries, 1) end
    if self.stashFrame and self.stashFrame:IsShown() then self:RefreshStashViewer() end
end

function CS:PlayWatchFilterSound()
    if self._lastWatchSoundAt and GetTime and (GetTime() - self._lastWatchSoundAt) < 0.35 then return end
    self._lastWatchSoundAt = GetTime and GetTime() or 0
    if PlaySound then
        local ok = pcall(PlaySound, "TellMessage")
        if ok then return end
        pcall(PlaySound, "RaidWarning")
    elseif PlaySoundFile then
        pcall(PlaySoundFile, "Sound\\Interface\\TellMessage.wav")
    end
end

function CS:ApplyInboundFiltersToRecord(record)
    if not self.frameDB or self.frameDB.watchFiltersEnabled == false then return false end
    if type(record) ~= "table" then return false end
    local filters = self:GetWatchFilters()
    if table.getn(filters) == 0 then return false end
    local plain = self:GetFilterPlainText(record)
    if plain == "" then return false end
    local matched, labels, playSound, markLine, tabAlert, blockLine, copyFiltered, saveToStash = false, {}, false, false, false, false, false, false
    local matchedIds = {}
    for i = 1, table.getn(filters) do
        local filter = self:EnsureFilterShape(filters[i])
        if self:FilterMatchesText(filter, plain, record) then
            matched = true
            self:RememberFilterHit(filter, record, plain)
            local label = tostring(filter.name or filter.match or filter.text or ("Filter " .. tostring(i)))
            table.insert(labels, label)
            matchedIds[#matchedIds+1] = filter.id
            local actions = filter.actions or {}
            if self.frameDB.watchFiltersMark ~= false and actions.mark ~= false then markLine = true end
            if self.frameDB.watchFiltersTabAlert ~= false and actions.tabAlert ~= false then tabAlert = true end
            if actions.sound == true or filter.sound == true or (actions.sound ~= false and filter.sound ~= false and self.frameDB.watchFiltersSound == true) then playSound = true end
            if actions.block == true then blockLine = true end
            if actions.copyFiltered == true then copyFiltered = true end
            if actions.saveToStash == true then saveToStash = true end
        end
    end
    if matched then
        record.filterMatches = labels
        record.filterRuleIds = matchedIds
        record.filterAlert = true
        record.filterMarker = markLine
        record.filterTabAlert = tabAlert
        record.filterBlocked = blockLine
        record.filterCopyToFiltered = copyFiltered
        record.filterSaveToStash = saveToStash
        record.filterMatchedAt = GetTime and GetTime() or 0
        if playSound then self:PlayWatchFilterSound() end
        self:RememberColorDebug(blockLine and "filter-block" or "filter", record.text, { source = "watch-filter", event = record.event, note = table.concat(labels, ", ") })
    end
    return matched
end

function CS:RecordMatchesActiveWatchFilter(item)
    if type(item) ~= "table" or not item.filterAlert then return false end
    if not self.frameDB or self.frameDB.watchFiltersEnabled == false then return false end
    local filters = self:GetWatchFilters()
    if table.getn(filters) == 0 then return false end
    local plain = self:GetFilterPlainText(item)
    for i = 1, table.getn(filters) do
        if self:FilterMatchesText(filters[i], plain, item) then return true end
    end
    return false
end

function CS:ApplyFilterLineMarker(line, item)
    if not self.frameDB or self.frameDB.watchFiltersMark == false then return line end
    if type(item) == "table" and item.filterMarker == true then return self:ChromeHex("notice",self.mainWindow).."!|r " .. tostring(line or "") end
    return line
end

function CS:AddWatchFilter(text, quiet)
    local match = self:NormalizeFilterName(text)
    if match == "" then if not quiet then self:Print("watch usage: /cs watch add <word or phrase>") end; return false end
    if self:FindWatchFilterIndex(match) then
        if not quiet then self:Print("watch already exists: " .. match) end
        return false
    end
    local filter = self:NewWatchFilter(match)
    if not quiet then self:Print("watch added: " .. match) end
    self:RefreshControlCenter()
    return filter ~= nil
end

function CS:RemoveWatchFilter(text)
    local idx = self:FindWatchFilterIndex(text)
    if not idx then self:Print("watch not found: " .. tostring(text or "")); return false end
    local filters = self:GetWatchFilters()
    local item = filters[idx]
    table.remove(filters, idx)
    self.watchUnread = {}
    if self.db and self.db.control then self.db.control.selectedFilterIndex = math.min(idx, table.getn(filters)) end
    self:Print("watch removed: " .. tostring(item and (item.match or item.name) or text))
    self:RefreshControlCenter()
    self:RefreshTabs()
    self:ScheduleMessageRefresh()
    return true
end

function CS:ClearWatchFilters()
    if self.db then self.db.filters = {} end
    if self.db and self.db.control then self.db.control.selectedFilterIndex = 0 end
    self.watchUnread = {}
    self:Print("watch filters cleared.")
    self:RefreshControlCenter()
    self:RefreshTabs()
    self:ScheduleMessageRefresh()
end

function CS:WatchFilterListText(maxItems)
    local filters = self:GetWatchFilters()
    local count = table.getn(filters)
    if count == 0 then return "No watch filters yet." end
    local out = {}
    maxItems = tonumber(maxItems or 6) or 6
    for i = 1, math.min(count, maxItems) do
        local f = self:EnsureFilterShape(filters[i])
        local en = f.enabled ~= false and "on" or "off"
        table.insert(out, tostring(i) .. ". " .. tostring(f.name or f.match or "Filter") .. " [" .. en .. "]")
    end
    if count > maxItems then table.insert(out, "+" .. tostring(count - maxItems) .. " more") end
    return table.concat(out, "  |  ")
end

function CS:ListWatchFilters()
    local filters = self:GetWatchFilters()
    if table.getn(filters) == 0 then self:Print("watch filters: none"); return end
    for i = 1, table.getn(filters) do
        local f = self:EnsureFilterShape(filters[i])
        self:Print(tostring(i) .. ". " .. tostring(f.name or "Filter") .. "  match=" .. tostring(f.match or "") .. "  enabled=" .. tostring(f.enabled ~= false) .. "  scope=" .. self:GetFilterScopeText(f))
    end
end

function CS:SetWatchFilterOption(option, enabled)
    if not self.frameDB then return end
    if option == "sound" then self.frameDB.watchFiltersSound = enabled and true or false; self:Print(self.frameDB.watchFiltersSound and "watch sound enabled." or "watch sound disabled.") end
    if option == "mark" then self.frameDB.watchFiltersMark = enabled and true or false; self:Print(self.frameDB.watchFiltersMark and "watch markers enabled." or "watch markers disabled.") end
    if option == "tabs" or option == "tab" then self.frameDB.watchFiltersTabAlert = enabled and true or false; if not self.frameDB.watchFiltersTabAlert then self.watchUnread = {} end; self:Print(self.frameDB.watchFiltersTabAlert and "watch tab alerts enabled." or "watch tab alerts disabled.") end
    if option == "enabled" then self.frameDB.watchFiltersEnabled = enabled and true or false; if not self.frameDB.watchFiltersEnabled then self.watchUnread = {} end; self:Print(self.frameDB.watchFiltersEnabled and "watch filters enabled." or "watch filters disabled.") end
    self:RefreshControlCenter(); self:RefreshTabs(); self:ScheduleMessageRefresh()
end

function CS:HandleWatchCommand(rest)
    local sub, arg = string.match(rest or "", "^(%S+)%s*(.*)$")
    sub = string.lower(CS_Trim(sub or ""))
    arg = CS_Trim(arg or "")
    if sub == "" or sub == "show" or sub == "config" then
        self:ShowControlCenter(); self:SetControlPage("filters"); self:Print("watch filters: " .. self:WatchFilterListText(8)); return
    end
    if sub == "add" or sub == "new" then self:AddWatchFilter(arg); self:ShowControlCenter(); self:SetControlPage("filters"); return end
    if sub == "remove" or sub == "rm" or sub == "delete" or sub == "del" then self:RemoveWatchFilter(arg); return end
    if sub == "list" then self:ListWatchFilters(); return end
    if sub == "hits" or sub == "stats" then self:ListFilterHits(); return end
    if sub == "test" then self:ShowControlCenter(); self:SetControlPage("filters"); self:TestSelectedFilterAgainstActiveTab(); return end
    if sub == "resethits" or sub == "clearhits" then self:ResetSelectedFilterStats(); self:Print("selected filter hit stats reset."); return end
    if sub == "clear" or sub == "reset" then self:ClearWatchFilters(); return end
    if sub == "sound" then local a = string.lower(arg); self:SetWatchFilterOption("sound", a == "on" or a == "true" or a == "1" or a == "yes" or a == "enable"); return end
    if sub == "mark" or sub == "markers" then local a = string.lower(arg); self:SetWatchFilterOption("mark", not (a == "off" or a == "false" or a == "0" or a == "no" or a == "disable")); return end
    if sub == "tabs" or sub == "tab" then local a = string.lower(arg); self:SetWatchFilterOption("tabs", not (a == "off" or a == "false" or a == "0" or a == "no" or a == "disable")); return end
    if sub == "on" or sub == "enable" then self:SetWatchFilterOption("enabled", true); return end
    if sub == "off" or sub == "disable" then self:SetWatchFilterOption("enabled", false); return end
    self:AddWatchFilter(rest)
    self:ShowControlCenter(); self:SetControlPage("filters")
end

function CS:GetSearchState()
    self.searchState = self.searchState or { query = "", tabId = "", matches = {}, activeIndex = 0 }
    return self.searchState
end

function CS:GetSearchPlainText(item)
    local line = self:GetRenderableLine(item)
    line = CS_StripChatCodes(line or "")
    line = string.lower(line)
    return line
end

function CS:RebuildSearchMatches(updatePanel)
    local state = self:GetSearchState()
    local tabId = self.frameDB and self.frameDB.activeTab
    local query = CS_Trim(state.query or "")
    if state.tabId ~= tabId then
        state.tabId = tabId
        state.activeIndex = 0
        state.activeRecord = nil
    end
    local selectedRecord = state.activeRecord
    state.matches = {}
    if query ~= "" then
        local needle = string.lower(CS_StripChatCodes(query))
        local list = self.messages[tabId] or {}
        for i = 1, table.getn(list) do
            local hay = self:GetSearchPlainText(list[i])
            if needle ~= "" and string.find(hay, needle, 1, true) and (not self.IsForgeRecordVisible or self:IsForgeRecordVisible(tabId,list[i])) then
                table.insert(state.matches, i)
                if type(selectedRecord) == "table" and list[i] == selectedRecord then state.activeIndex = table.getn(state.matches) end
            end
        end
        if table.getn(state.matches) == 0 then
            state.activeIndex = 0
        elseif state.activeIndex < 1 then
            state.activeIndex = 1
        elseif state.activeIndex > table.getn(state.matches) then
            state.activeIndex = table.getn(state.matches)
        end
    else
        state.activeIndex = 0
    end
    local list = self.messages[tabId] or {}
    state.activeRecord = list[state.matches[state.activeIndex or 0] or 0]
    if updatePanel ~= false then self:RefreshSearchPanelStatus() end
    return state.matches
end

function CS:ApplySearchLineMarker(line, lineIndex)
    local state = self.searchState
    if not state or CS_Trim(state.query or "") == "" or not state.matches then return line end
    local activeLine = state.activeIndex and state.matches[state.activeIndex]
    for pos, idx in ipairs(state.matches) do
        if idx == lineIndex then
            if activeLine == lineIndex then
                return self:ChromeHex("search",self.mainWindow)..">|r " .. tostring(line or "")
            end
            return "|cffffff00*|r " .. tostring(line or "")
        end
    end
    return line
end

function CS:RefreshSearchPanelStatus()
    local panel = self.searchPanel
    if not panel then return end
    local state = self:GetSearchState()
    local count = table.getn(state.matches or {})
    local query = CS_Trim(state.query or "")
    if panel.status then
        if query == "" then
            panel.status:SetText("Enter text to search the active tab.")
        elseif count == 0 then
            panel.status:SetText("0 matches")
        else
            panel.status:SetText(tostring(state.activeIndex or 1) .. " / " .. tostring(count) .. " matches")
        end
    end
    if panel.edit and panel.edit.GetText and panel.edit:GetText() ~= query and not panel._csUpdating then
        panel._csUpdating = true
        panel.edit:SetText(query)
        panel._csUpdating = nil
    end
end

function CS:SetSearchQuery(query, quiet)
    local state = self:GetSearchState()
    state.query = CS_Trim(query or "")
    state.activeRecord = nil
    state.tabId = self.frameDB and self.frameDB.activeTab
    state.activeIndex = 0
    self:RebuildSearchMatches(true)
    self:RefreshMessages()
    local count = table.getn(state.matches or {})
    if count > 0 then
        state.activeIndex = 1
        self:JumpToSearchMatch()
    elseif not quiet and state.query ~= "" then
        self:Print("search: no matches for \"" .. state.query .. "\".")
    end
    self:RefreshSearchPanelStatus()
end

function CS:ClearSearch(quiet)
    local state = self:GetSearchState()
    state.query = ""
    state.matches = {}
    state.activeIndex = 0
    self:RefreshSearchPanelStatus()
    self:RefreshMessages()
    if not quiet then self:Print("search cleared.") end
end

function CS:JumpToSearchMatch()
    local state = self:GetSearchState()
    local list = self.messages[self.frameDB and self.frameDB.activeTab] or {}
    local count = table.getn(state.matches or {})
    if count == 0 or not state.activeIndex or state.activeIndex < 1 then return end
    local lineIndex = state.matches[state.activeIndex]
    if not lineIndex then return end
    local after=0
    for i=lineIndex+1,#list do if not self.IsForgeRecordVisible or self:IsForgeRecordVisible(self.frameDB.activeTab,list[i]) then after=after+1 end end
    local offset = math.max(0, after - 2)
    self:RefreshMessages(true)
    if offset > 0 then
        self.userScrolledUp = true
        self.scrollPending = false
        self:SetChatScrollOffset(offset)
        self:ScheduleScrollOffsetRestore(offset, "search")
        self:UpdateScrollNotice(false)
    else
        self.userScrolledUp = false
        self.scrollPending = false
        self:UpdateScrollNotice(false)
    end
    self:RefreshSearchPanelStatus()
end

function CS:SearchNext(direction)
    local state = self:GetSearchState()
    if CS_Trim(state.query or "") == "" then
        self:ShowSearchPanel(self.mainWindow and self.mainWindow.searchButton or UIParent)
        return
    end
    self:RebuildSearchMatches(true)
    local count = table.getn(state.matches or {})
    if count == 0 then
        self:Print("search: no matches for \"" .. tostring(state.query or "") .. "\".")
        return
    end
    direction = tonumber(direction or 1) or 1
    local idx = state.activeIndex or 1
    if direction < 0 then idx = idx - 1 else idx = idx + 1 end
    if idx < 1 then idx = count end
    if idx > count then idx = 1 end
    state.activeIndex = idx
    state.activeRecord = (self.messages[state.tabId] or {})[state.matches[idx]]
    self:JumpToSearchMatch()
end

function CS:HideSearchPanel()
    if self.searchPanel then self.searchPanel:Hide() end
end

function CS:ToggleSearchPanel(anchor)
    if self.searchPanel and self.searchPanel:IsShown() then self:HideSearchPanel() else self:ShowSearchPanel(anchor) end
end

function CS:ShowSearchPanel(anchor)
    local frame = self.mainWindow or UIParent
    if not self.searchPanel then
        local p = CreateFrame("Frame", "ChatSmithing_SearchPanel", UIParent)
        p:Hide()
        self.searchPanel = p
        local function refreshCombatFind()
            if CS.IsCombatTab and CS:IsCombatTab(CS.frameDB.activeTab) and CS_Trim(CS:GetSearchState().query or "") ~= "" then
                CS:RefreshMessages()
            end
        end
        p:SetScript("OnShow", refreshCombatFind)
        p:SetScript("OnHide", refreshCombatFind)
        p:SetFrameStrata("DIALOG")
        p:SetFrameLevel(120)
        p:SetWidth(420); p:SetHeight(94)
        self:ApplyBackdrop(p, {0.018, 0.018, 0.026, 0.98}, self:GetTheme().border)
        p:EnableMouse(true)
        if p.EnableKeyboard then p:EnableKeyboard(true) end
        p:SetScript("OnKeyDown", function(self, key) if key == "ESCAPE" then CS:HideSearchPanel() end end)
        p.title = self:CreateText(p, "Search current tab", "LEFT")
        p.title:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -8)
        p.edit = self:CreateEditBox(p, 210, 22)
        p.edit:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -30)
        p.edit:SetScript("OnEscapePressed", function(self) CS:HideSearchPanel(); self:ClearFocus() end)
        p.edit:SetScript("OnEnterPressed", function(self) CS:SetSearchQuery(self:GetText() or ""); self:SetFocus() end)
        p.edit:SetScript("OnTextChanged", function(self)
            if p._csUpdating then return end
            CS:GetSearchState().query = CS_Trim(self:GetText() or "")
            CS:GetSearchState().activeIndex = 0
            CS:RebuildSearchMatches(true)
            CS:RefreshMessages()
        end)
        p.prev = self:CreateButton(p, "Prev", 44, 22)
        p.prev:SetPoint("LEFT", p.edit, "RIGHT", 6, 0)
        p.prev:SetScript("OnClick", function() CS:SearchNext(-1) end)
        p.next = self:CreateButton(p, "Next", 44, 22)
        p.next:SetPoint("LEFT", p.prev, "RIGHT", 4, 0)
        p.next:SetScript("OnClick", function() CS:SearchNext(1) end)
        p.clear = self:CreateButton(p, "Clear", 48, 22)
        p.clear:SetPoint("LEFT", p.next, "RIGHT", 4, 0)
        p.clear:SetScript("OnClick", function() CS:ClearSearch() end)
        p.close = self:CreateButton(p, "X", 20, 18)
        p.close:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6, -6)
        p.close:SetScript("OnClick", function() CS:HideSearchPanel() end)
        p.status = self:CreateText(p, "Enter text to search the active tab.", "LEFT")
        p.status:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -58)
        p.status:SetWidth(396); p.status:SetHeight(28)
    end
    local p = self.searchPanel
    p:ClearAllPoints()
    local a = anchor or (self.mainWindow and self.mainWindow.searchButton) or frame
    if self.frameDB and self.frameDB.searchPanelDetached == true and self.mainWindow then
        p:SetPoint("TOPLEFT", self.mainWindow, "TOPRIGHT", 8, 0)
    elseif self.mainWindow then
        p:SetPoint("TOPRIGHT", self.mainWindow, "TOPRIGHT", -12, -30)
    elseif a and a.GetObjectType then
        p:SetPoint("TOPRIGHT", a, "BOTTOMRIGHT", 0, -6)
    else
        p:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    p:Show()
    self:ClampFrameToScreen(p, 8)
    if p.edit then
        p._csUpdating = true
        p.edit:SetText(self:GetSearchState().query or "")
        p._csUpdating = nil
        p.edit:SetFocus()
        if p.edit.HighlightText then p.edit:HighlightText() end
    end
    self:RebuildSearchMatches(true)
end

function CS:ClearActiveTab()
    local tabId = self.frameDB.activeTab
    if not tabId or not self.db.tabs[tabId] then return end
    self.messages[tabId] = {}
    self.unread[tabId] = 0
    if self.watchUnread then self.watchUnread[tabId] = 0 end
    self:RefreshMessages()
end

function CS:SaveGeometry()
    local frame = self.mainWindow
    local db = self.frameDB
    if not frame or not db then return end
    local left, bottom, width, height = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
    if left and bottom then db.x = CS_Round(left); db.y = CS_Round(bottom) end
    if width and height then db.width = CS_Round(width); db.height = CS_Round(height) end
end

function CS:ResetWindow()
    if not self.mainWindow or not self.frameDB then return end
    self.frameDB.x = 32; self.frameDB.y = 180; self.frameDB.width = 560; self.frameDB.height = 310
    self.mainWindow:ClearAllPoints()
    self.mainWindow:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", self.frameDB.x, self.frameDB.y)
    self.mainWindow:SetWidth(self.frameDB.width)
    self.mainWindow:SetHeight(self.frameDB.height)
    self:LayoutMainWindow()
end

function CS:ToggleLock()
    self.frameDB.locked = not self.frameDB.locked
    self:LayoutMainWindow()
    self:Print(self.frameDB.locked and "window locked." or "window unlocked.")
end

function CS:SetHeaderTitleShown(enabled)
    if not self.frameDB then return end
    self.frameDB.showHeaderTitle = enabled and true or false
    self:LayoutMainWindow()
    self:RefreshControlCenter()
end

function CS:SetHeaderTitleAutoHide(enabled)
    if not self.frameDB then return end
    self.frameDB.autoHideHeaderTitle = enabled and true or false
    self:LayoutMainWindow()
    self:RefreshControlCenter()
end

function CS:SetHeaderMode(mode)
    mode = string.lower(tostring(mode or "full"))
    if mode ~= "full" and mode ~= "compact" and mode ~= "hidden" then mode = "full" end
    self.frameDB.headerMode = mode
    self:LayoutMainWindow()
    self:Print("header mode: " .. mode)
end

function CS:SetMessageAlign(mode)
    mode = string.upper(tostring(mode or "LEFT"))
    if mode ~= "LEFT" and mode ~= "CENTER" and mode ~= "RIGHT" then mode = "LEFT" end
    self.frameDB.messageAlign = mode
    if self.mainWindow and self.mainWindow.chat and self.mainWindow.chat.SetJustifyH then
        self.mainWindow.chat:SetJustifyH(mode)
    end
    self:RefreshMessages()
    self:Print("message alignment: " .. string.lower(mode))
end

function CS:SetOffscreenAllowed(enabled)
    self.frameDB.allowOffscreen = enabled and true or false
    if self.mainWindow and self.mainWindow.SetClampedToScreen then
        self.mainWindow:SetClampedToScreen(not self.frameDB.allowOffscreen)
    end
    self:Print(self.frameDB.allowOffscreen and "offscreen movement allowed." or "offscreen movement clamped to screen.")
end

function CS:ApplyControlTheme()
    if not self.controlFrame then return end
    local theme = self:GetTheme()
    self:ApplyBackdrop(self.controlFrame, theme.bg, theme.border)
    if self.controlFrame.header then self:ApplyBackdrop(self.controlFrame.header, theme.header, theme.border) end
    if self.controlFrame.sidebar then self:ApplyBackdrop(self.controlFrame.sidebar, theme.bg, theme.border) end
    if self.controlFrame.content then self:ApplyBackdrop(self.controlFrame.content, theme.bg, theme.border) end
    if self.channelMenu then local bg=theme.bg or {0.02,0.02,0.025,0.96}; self:ApplyBackdrop(self.channelMenu, {math.max(0,(bg[1] or 0.02)*0.25), math.max(0,(bg[2] or 0.02)*0.25), math.max(0,(bg[3] or 0.025)*0.25), 0.995}, theme.border); self:RebuildChannelMenuButtons() end
    self:UpdateControlScrollbars()
end

function CS:SetTheme(key)
    key = string.lower(tostring(key or "blizzard"))
    if key == "dark" then key = "darkglass" end
    if key == "white" or key == "darkwhite" or key == "mono" then key = "darkwhite" end
    if key == "blue" then key = "hightech" end
    if key == "terminal" then key = "amber" end
    if not self.themes[key] then key = "blizzard" end
    self.frameDB.theme = key
    self:LayoutMainWindow()
    self:ApplyControlTheme()
    self:RefreshTabs()
    self:RefreshMessages(); self:ScheduleMessageRefresh()
    self:RefreshControlCenter()
    self:Print("theme: " .. self.themes[key].name)
end

function CS:CreateCustomTab(name, quiet)
    if not self.db or not self.db.tabs then return end
    name = CS_Trim(name or "")
    if name == "" then name = "Custom" end
    local idx = 1
    local id
    repeat
        id = "custom" .. tostring(idx)
        idx = idx + 1
    until not self.db.tabs[id]
    local maxOrder = 0
    for _, cfg in pairs(self.db.tabs) do
        if cfg and (cfg.order or 0) > maxOrder then maxOrder = cfg.order or 0 end
    end
    self.db.tabs[id] = { id = id, name = name, order = maxOrder + 1, shown = true, custom = true, filter = "general", routing = {custom=true,categories={say=true,whisper=true,party=true,guild=true}} }
    self.messages[id] = {}; self.unread[id] = 0
    if self.watchUnread then self.watchUnread[id] = 0 end
    self:RebuildTabs()
    self:LayoutMainWindow()
    self:RefreshMessages()
    self:RefreshControlCenter()
    if not quiet then self:Print("custom tab created: " .. name) end
    return id
end

function CS:MoveTabTo(tabId, targetId)
    if not self.db or not self.db.tabs or not tabId or not targetId or tabId == targetId then return end
    local moving = self.db.tabs[tabId]
    local target = self.db.tabs[targetId]
    if not moving or not target then return end
    local a, b = moving.order or 1, target.order or 1
    moving.order = b
    target.order = a
    self:RebuildTabs()
    self:LayoutMainWindow()
    self:RefreshControlCenter()
end

function CS:ApplyTabSettingsFromFields()
    if not self.db or not self.db.tabs then return end
    local ui = self.controlUI or {}
    if ui.tabNameBoxes then
        for id, box in pairs(ui.tabNameBoxes) do
            local cfg = self.db.tabs[id]
            if cfg and box then
                local name = CS_Trim(box:GetText() or "")
                cfg.name = name ~= "" and name or (cfg.name or id)
            end
        end
    end
    if ui.tabMaxRowsBox then self.frameDB.tabMaxRows = CS_Clamp(ui.tabMaxRowsBox:GetText(), 1, 8) end
    if ui.tabMinWidthBox then self.frameDB.tabMinWidth = CS_Clamp(ui.tabMinWidthBox:GetText(), 32, 200) end
    if ui.tabMaxWidthBox then self.frameDB.tabMaxWidth = CS_Clamp(ui.tabMaxWidthBox:GetText(), 44, 280) end
    if self.frameDB.tabMaxWidth < self.frameDB.tabMinWidth then self.frameDB.tabMaxWidth = self.frameDB.tabMinWidth end
    self:RebuildTabs()
    self:LayoutMainWindow()
    self:RefreshControlCenter()
    self:Print("tab settings applied.")
end

function CS:ToggleTabShown(tabId)
    if not self.db or not self.db.tabs or not self.db.tabs[tabId] then return end
    self.db.tabs[tabId].shown = not (self.db.tabs[tabId].shown ~= false)
    self:RebuildTabs()
    self:LayoutMainWindow()
    self:RefreshMessages()
    self:RefreshControlCenter()
end

function CS:MoveTab(tabId, delta)
    if not self.db or not self.db.tabs then return end
    local cfg = self.db.tabs[tabId]
    if not cfg then return end
    local sorted = {}
    for id, tcfg in pairs(self.db.tabs) do
        if tcfg and tcfg.shown ~= false then table.insert(sorted, { id = id, order = tcfg.order or 999 }) end
    end
    table.sort(sorted, function(a, b) return (a.order or 999) < (b.order or 999) end)
    local pos = nil
    for i, item in ipairs(sorted) do if item.id == tabId then pos = i end end
    if not pos then return end
    local targetPos = CS_Clamp(pos + (delta or 0), 1, table.getn(sorted))
    local targetId = sorted[targetPos] and sorted[targetPos].id
    if targetId and targetId ~= tabId then self:MoveTabTo(tabId, targetId) end
end

function CS:SetBlizzardMirror(enabled)
    self.frameDB.mirrorBlizzard = enabled and true or false
    self:RefreshControlCenter()
    self:Print(self.frameDB.mirrorBlizzard and "Blizzard direct-message mirror enabled." or "Blizzard direct-message mirror disabled.")
end

function CS:SetMirrorDedupe(enabled)
    self.frameDB.mirrorDedupe = enabled and true or false
    self:RefreshControlCenter()
    self:Print(self.frameDB.mirrorDedupe and "mirror duplicate filter enabled." or "mirror duplicate filter disabled.")
end

function CS:SetTabDragLocked(locked)
    if not self.frameDB then return end
    self.frameDB.tabDragLocked = locked and true or false
    self:RefreshTabs()
    self:RefreshControlCenter()
    self:Print(self.frameDB.tabDragLocked and "tab drag locked." or "tab drag unlocked.")
end

function CS:SetTabAlpha(which, value)
    which = string.lower(tostring(which or ""))
    value = CS_Clamp(value, 0.15, 1.0)
    if which == "active" then self.frameDB.tabActiveAlpha = value
    elseif which == "inactive" then self.frameDB.tabInactiveAlpha = value
    else self:Print("usage: /cs tabalpha active 1 or /cs tabalpha inactive 0.75"); return end
    self:RefreshTabs(); self:RefreshControlCenter(); self:Print("tab " .. which .. " alpha: " .. tostring(value))
end

function CS:SetGeometryFromFields()
    if not self.controlFrame or not self.frameDB then return end
    local ui = self.controlUI or {}
    local x = tonumber(ui.xBox and ui.xBox:GetText() or self.frameDB.x) or self.frameDB.x
    local y = tonumber(ui.yBox and ui.yBox:GetText() or self.frameDB.y) or self.frameDB.y
    local w = tonumber(ui.wBox and ui.wBox:GetText() or self.frameDB.width) or self.frameDB.width
    local h = tonumber(ui.hBox and ui.hBox:GetText() or self.frameDB.height) or self.frameDB.height
    local limits=self.GetEvolution and self:GetEvolution("presentation") or {}
    w = CS_Clamp(w, limits.minWidth or 320, limits.maxWidth or 1600)
    h = CS_Clamp(h, limits.minHeight or 175, limits.maxHeight or 1200)
    self.frameDB.x = CS_Round(x)
    self.frameDB.y = CS_Round(y)
    self.frameDB.width = CS_Round(w)
    self.frameDB.height = CS_Round(h)
    if self.mainWindow then
        self.mainWindow:ClearAllPoints()
        self.mainWindow:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", self.frameDB.x, self.frameDB.y)
        self.mainWindow:SetWidth(self.frameDB.width)
        self.mainWindow:SetHeight(self.frameDB.height)
        self:LayoutMainWindow()
    end
    self:RefreshControlCenter()
    self:Print("geometry applied.")
end

function CS:CaptureGeometryToFields()
    self:SaveGeometry()
    self:RefreshControlCenter()
    self:Print("current geometry captured.")
end

function CS:GetControlMinHeight()
    return 500
end

function CS:GetControlMaxHeight()
    local screenH = UIParent and UIParent:GetHeight() or 900
    return math.max(self:GetControlMinHeight(), math.min(1000, CS_Round(screenH - 40)))
end

function CS:SetControlHeightKeepingTop(newHeight, startLeft, startTop)
    local f = self.controlFrame
    if not f then return end
    newHeight = CS_Clamp(newHeight, self:GetControlMinHeight(), self:GetControlMaxHeight())
    local left = startLeft or f:GetLeft() or 260
    local top = startTop or f:GetTop() or ((f:GetBottom() or 210) + (f:GetHeight() or 500))
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", CS_Round(left), CS_Round(top))
    f:SetHeight(newHeight)
    if self.db and self.db.control then
        self.db.control.x = CS_Round(left)
        self.db.control.y = CS_Round(top - newHeight)
        self.db.control.height = CS_Round(newHeight)
    end
end

function CS:BuildControlDrawerVisual(handle, hovering)
    if not handle then return end
    local p=self:GetChromePalette("settings"); local c=hovering and p.hover or p.icon
    self:ApplyBackdrop(handle,p.buttonFill,hovering and p.hover or p.buttonBorder)
    for _,line in ipairs({handle.line1 or false,handle.line2 or false,handle.line or false}) do if line then line:SetVertexColor(c[1],c[2],c[3],hovering and 1 or .65) end end
    if handle.text then self:SetChromeText(handle.text,"buttonText",handle) end
end

function CS:CreateControlDrawer(parent)
    local f = parent
    if not f then return end
    local drawer = CreateFrame("Frame", nil, f)
    f.drawer = drawer
    drawer:SetWidth(104)
    drawer:SetHeight(16)
    drawer:SetPoint("BOTTOM", f, "BOTTOM", 0, 6)
    drawer:EnableMouse(true)
    self:ApplyBackdrop(drawer, {0.035, 0.032, 0.022, 0.86}, {0.62, 0.50, 0.28, 0.92})

    drawer.line1 = drawer:CreateTexture(nil, "OVERLAY")
    drawer.line1:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
    drawer.line1:SetPoint("CENTER", drawer, "CENTER", 0, 3)
    drawer.line1:SetSize(58, 2)

    drawer.line2 = drawer:CreateTexture(nil, "OVERLAY")
    drawer.line2:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
    drawer.line2:SetPoint("CENTER", drawer, "CENTER", 0, -3)
    drawer.line2:SetSize(44, 2)

    drawer.text = drawer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    drawer.text:SetPoint("CENTER", drawer, "CENTER", 0, 0)
    drawer.text:SetText("")

    drawer:SetScript("OnEnter", function(self)
        CS:BuildControlDrawerVisual(self, true)
        CS:GetUITooltip():SetOwner(self, "ANCHOR_TOP")
        CS:GetUITooltip():SetText("Control Center drawer", 1, 0.82, 0.20, 1, true)
        CS:GetUITooltip():AddLine("Drag up or down to resize this GUI vertically.", 1, 1, 1, true)
        CS:GetUITooltip():AddLine("The top edge stays anchored so the panel does not jump.", 0.75, 0.90, 1, true)
        CS:GetUITooltip():Show()
    end)
    drawer:SetScript("OnLeave", function(self)
        CS:BuildControlDrawerVisual(self, false)
        CS:GetUITooltip():Hide()
    end)
    drawer:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local scale = UIParent and UIParent:GetEffectiveScale() or 1
        local _, y = GetCursorPosition()
        self._dragStartY = (y or 0) / scale
        self._dragStartHeight = f:GetHeight()
        self._dragStartLeft = f:GetLeft()
        self._dragStartTop = f:GetTop()
        self._dragLastHeight = self._dragStartHeight
        self._dragging = false
        self:SetScript("OnUpdate", function(handle)
            if not handle._dragStartY then return end
            local _, cy = GetCursorPosition()
            local currentY = (cy or 0) / scale
            local dy = currentY - handle._dragStartY
            if (not handle._dragging) and math.abs(dy) < 3 then return end
            handle._dragging = true
            local newHeight = (handle._dragStartHeight or f:GetHeight()) - dy
            newHeight = CS_Clamp(newHeight, CS:GetControlMinHeight(), CS:GetControlMaxHeight())
            if math.abs(newHeight - (handle._dragLastHeight or 0)) >= 1 then
                CS:SetControlHeightKeepingTop(newHeight, handle._dragStartLeft, handle._dragStartTop)
                handle._dragLastHeight = newHeight
            end
        end)
    end)
    drawer:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        if self._dragging then
            CS:SaveControlGeometry()
            CS:RefreshControlCenter()
            CS:Print("control center height: " .. tostring(CS_Round(f:GetHeight())))
        end
        self._dragStartY = nil
        self._dragStartHeight = nil
        self._dragStartLeft = nil
        self._dragStartTop = nil
        self._dragLastHeight = nil
        self._dragging = false
    end)
    CS:BuildControlDrawerVisual(drawer, false)
    return drawer
end

function CS:CreateControlCenter()
    if self.controlFrame then return end
    local cfg = self.db and self.db.control or {}
    local f = CreateFrame("Frame", "ChatSmithing_ControlCenter", UIParent)
    self.controlFrame = f
    if UISpecialFrames then
        local exists = false
        for i = 1, table.getn(UISpecialFrames) do if UISpecialFrames[i] == "ChatSmithing_ControlCenter" then exists = true end end
        if not exists then table.insert(UISpecialFrames, "ChatSmithing_ControlCenter") end
    end
    self.controlUI = {}
    f:SetWidth(CS_Clamp(cfg.width or 940, 940, 1500))
    f:SetHeight(CS_Clamp(cfg.height or 500, self:GetControlMinHeight(), self:GetControlMaxHeight()))
    f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cfg.x or 260, cfg.y or 210)
    if f.SetMovable then f:SetMovable(true) end
    if f.SetClampedToScreen then f:SetClampedToScreen(false) end
    f:EnableMouse(true)
    local ctheme = self:GetTheme()
    self:ApplyBackdrop(f, ctheme.bg, ctheme.border)

    f.header = CreateFrame("Frame", nil, f)
    f.header:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -8)
    f.header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    f.header:SetHeight(28)
    self:ApplyBackdrop(f.header, ctheme.header, ctheme.border)
    f.header.title = self:CreateText(f.header, "ChatSmithing Control Center (v" .. tostring(CS.version) .. ")", "LEFT")
    f.header.title:SetPoint("LEFT", f.header, "LEFT", 10, 0)
    f.header:EnableMouse(true)
    f.header:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" and f.StartMoving then f:StartMoving() end end)
    f.header:SetScript("OnMouseUp", function() if f.StopMovingOrSizing then f:StopMovingOrSizing() end; CS:SaveControlGeometry() end)
    local close = self:CreateButton(f.header, "X", 26, 20)
    close:SetPoint("RIGHT", f.header, "RIGHT", -4, 0)
    close:SetScript("OnClick", function() f:Hide(); CS:SaveControlGeometry() end)
    f:SetScript("OnHide", function() CS:SaveControlGeometry() end)

    f.sidebar = CreateFrame("Frame", nil, f)
    f.sidebar:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -46)
    f.sidebar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 30)
    f.sidebar:SetWidth(138)
    self:ApplyBackdrop(f.sidebar, ctheme.bg, ctheme.border)

    f.content = CreateFrame("Frame", nil, f)
    f.content:SetPoint("TOPLEFT", f.sidebar, "TOPRIGHT", 10, 0)
    f.content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 30)
    self:ApplyBackdrop(f.content, ctheme.bg, ctheme.border)
    self:CreateControlDrawer(f)

    f.pages = {}
    f.navButtons = {}

    local function makeNav(label, page, y)
        local b = CS:CreateButton(f.sidebar, label, 118, 24)
        b:SetPoint("TOPLEFT", f.sidebar, "TOPLEFT", 10, y)
        b:SetScript("OnClick", function() CS:SetControlPage(page) end)
        f.navButtons[page] = b
    end
    makeNav("Window", "window", -12)
    makeNav("Input", "input", -42)
    makeNav("Format", "formatting", -72)
    makeNav("Filters", "filters", -102)
    makeNav("Tabs", "tabs", -132)
    makeNav("Appearance", "appearance", -162)
    makeNav("Blizzard", "blizzard", -192)
    makeNav("Help", "help", -222)

    self:BuildControlWindowPage()
    self:BuildControlInputPage()
    self:BuildControlFormattingPage()
    self:BuildControlFiltersPage()
    self:BuildControlTabsPage()
    self:BuildControlAppearancePage()
    self:BuildControlBlizzardPage()
    self:BuildControlHelpPage()
    self:SetControlPage((self.db.control and self.db.control.activePage) or "window")
    self:RefreshControlCenter()
    f:Hide()
end

function CS:SaveControlGeometry()
    if not self.controlFrame or not self.db or not self.db.control then return end
    local left, bottom = self.controlFrame:GetLeft(), self.controlFrame:GetBottom()
    if left and bottom then self.db.control.x = CS_Round(left); self.db.control.y = CS_Round(bottom) end
    if self.controlFrame:GetWidth() then self.db.control.width = CS_Round(self.controlFrame:GetWidth()) end
    if self.controlFrame:GetHeight() then self.db.control.height = CS_Round(self.controlFrame:GetHeight()) end
end

function CS:UpdateControlScrollbars()
    if not self.controlFrame or not self.controlFrame.pages then return end
    for _, holder in pairs(self.controlFrame.pages) do
        local sf, child, slider = holder.scrollFrame, holder.scrollChild, holder.scrollbar
        if sf and child and slider then
            local visible = sf:GetHeight() or 400
            local max = math.max(0, (child:GetHeight() or 760) - visible)
            slider:SetMinMaxValues(0, max)
            if slider:GetValue() > max then slider:SetValue(max) end
            local theme = self:GetTheme()
            self:ApplyBackdrop(slider, theme.bg, theme.border)
            if slider.thumbTexture then
                local c = theme.activeBorder or {0.95, 0.78, 0.30, 1}
                slider.thumbTexture:SetVertexColor(c[1] or 0.95, c[2] or 0.78, c[3] or 0.30, 0.96)
            end
            if slider.thumbLine then slider.thumbLine:SetVertexColor(0.05, 0.05, 0.06, 0.95) end
            if max <= 2 then slider:Hide() else slider:Show() end
        end
    end
end

function CS:MakeControlPage(name)
    local f = self.controlFrame.content
    local holder = CreateFrame("Frame", nil, f)
    holder:SetAllPoints(f)
    self.controlFrame.pages[name] = holder

    local sf = CreateFrame("ScrollFrame", nil, holder)
    holder.scrollFrame = sf
    sf:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -22, 8)
    sf:EnableMouseWheel(true)

    local child = CreateFrame("Frame", nil, sf)
    holder.scrollChild = child
    child:SetWidth(740)
    child:SetHeight(name == "help" and 1240 or (name == "appearance" and 1040 or (name == "formatting" and 1250 or (name == "filters" and 1060 or 920))))
    sf:SetScrollChild(child)

    local slider = CreateFrame("Slider", nil, holder)
    holder.scrollbar = slider
    slider:SetOrientation("VERTICAL")
    slider:SetWidth(14)
    slider:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -5, -10)
    slider:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -5, 14)
    slider:SetMinMaxValues(0, 1)
    slider:SetValueStep(24)
    slider:SetValue(0)
    self:ApplyBackdrop(slider, {0.012,0.012,0.016,0.70}, {0.38,0.32,0.20,0.65})
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumb:SetWidth(12); thumb:SetHeight(54)
    thumb:SetVertexColor(0.95, 0.78, 0.30, 0.96)
    slider.thumbTexture = thumb
    slider:SetThumbTexture(thumb)
    local thumbLine = slider:CreateTexture(nil, "OVERLAY")
    thumbLine:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumbLine:SetWidth(7); thumbLine:SetHeight(2)
    thumbLine:SetVertexColor(0.12, 0.09, 0.03, 0.95)
    thumbLine:SetPoint("CENTER", thumb, "CENTER", 0, 0)
    slider.thumbLine = thumbLine
    slider:SetScript("OnValueChanged", function(self, value) sf:SetVerticalScroll(value or 0) end)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local minv, maxv = slider:GetMinMaxValues()
        local step = IsShiftKeyDown and IsShiftKeyDown() and 90 or 35
        local v = slider:GetValue() or 0
        if delta and delta > 0 then v = v - step else v = v + step end
        if v < minv then v = minv end
        if v > maxv then v = maxv end
        slider:SetValue(v)
    end)
    holder:SetScript("OnShow", function() CS:UpdateControlScrollbars() end)
    return child
end

function CS:CreateSettingRow(parent, title, desc, y)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y or -40)
    row:SetWidth(680)
    row:SetHeight(50)
    self:ApplyBackdrop(row, {0.018, 0.018, 0.025, 0.58}, {0.26, 0.23, 0.17, 0.45})
    row.title = self:CreateLabel(row, title or "Setting", 10, -6, 210, "LEFT")
    if row.title and row.title.SetTextColor then row.title:SetTextColor(1, 0.82, 0.20, 1) end
    row.desc = self:CreateWrappedLabel(row, desc or "", 10, -24, 260, 24, "LEFT")
    if row.desc and row.desc.SetTextColor then row.desc:SetTextColor(0.72, 0.70, 0.60, 1) end
    return row
end

function CS:CreateRowButton(row, text, x, fn, width)
    local b = self:CreateButton(row, text, width or 76, 24)
    b:SetPoint("TOPLEFT", row, "TOPLEFT", x or 300, -12)
    b:SetScript("OnClick", fn)
    return b
end

function CS:SetPlayerBrackets(enabled)
    self.frameDB.playerNameBrackets = enabled and true or false
    self:RefreshMessages(); self:ScheduleMessageRefresh(); self:RefreshControlCenter()
end

function CS:SetChannelLabels(enabled)
    self.frameDB.channelNameBrackets = enabled and true or false
    self:RefreshMessages(); self:ScheduleMessageRefresh(); self:RefreshControlCenter()
end

function CS:SetPlayerBracketColor(mode)
    mode = string.lower(CS_Trim(mode or "neutral"))
    if mode ~= "class" then mode = "neutral" end
    self.frameDB.playerBracketColor = mode
    self:RefreshMessages(); self:ScheduleMessageRefresh(); self:RefreshControlCenter()
end

function CS:SetBracketStyle(style)
    style = string.lower(CS_Trim(style or "square"))
    if style == "angled" then style = "angle" end
    if style == "round" or style == "parentheses" then style = "paren" end
    if style == "brace" or style == "braces" then style = "curly" end
    if style ~= "square" and style ~= "angle" and style ~= "paren" and style ~= "curly" and style ~= "none" then style = "square" end
    self.frameDB.bracketStyle = style
    self:RefreshMessages(); self:ScheduleMessageRefresh(); self:RefreshControlCenter()
end

function CS:SetChannelNameMode(mode)
    mode = string.lower(CS_Trim(mode or "full"))
    if mode ~= "short" and mode ~= "number" then mode = "full" end
    self.frameDB.channelNameMode = mode
    self:RefreshMessages(); self:ScheduleMessageRefresh(); self:RefreshControlCenter()
end

function CS:SetChannelLabelOverride(label, value)
    if not self.frameDB then return end
    label = CS_LabelKey(label)
    value = CS_Trim(value or "")
    if label == "" then return end
    self.frameDB.channelLabelOverrides = self.frameDB.channelLabelOverrides or {}
    if value == "" or string.lower(value) == "reset" or string.lower(value) == "default" then
        self.frameDB.channelLabelOverrides[label] = nil
    else
        self.frameDB.channelLabelOverrides[label] = value
    end
    self:RefreshMessages(); self:ScheduleMessageRefresh(); self:RefreshControlCenter()
end

function CS:ResetChannelLabelOverrides()
    if not self.frameDB then return end
    self.frameDB.channelLabelOverrides = {}
    self:RefreshMessages(); self:ScheduleMessageRefresh(); self:RefreshControlCenter()
end

function CS:ApplyChannelLabelPreset(preset)
    if not self.frameDB then return end
    preset = string.lower(CS_Trim(preset or "compact"))
    self.frameDB.channelLabelOverrides = self.frameDB.channelLabelOverrides or {}
    local t = self.frameDB.channelLabelOverrides
    if preset == "clear" or preset == "default" or preset == "reset" then
        self:ResetChannelLabelOverrides()
        return
    end
    if preset == "minimal" then
        t["say"] = ""; t["yell"] = ""; t["emote"] = ""
        t["guild"] = "G"; t["officer"] = "O"; t["party"] = "P"; t["raid"] = "R"; t["raidwarning"] = "RW"; t["battleground"] = "BG"
        t["wfrom"] = "W"; t["wto"] = "W"; t["system"] = "Sys"
    else
        t["say"] = "S"; t["yell"] = "Y"; t["emote"] = "E"
        t["guild"] = "G"; t["officer"] = "O"; t["party"] = "P"; t["raid"] = "R"; t["raidwarning"] = "RW"; t["battleground"] = "BG"
        t["wfrom"] = "From"; t["wto"] = "To"; t["system"] = "Sys"; t["error"] = "Err"; t["channel"] = "Chan"
    end
    self:RefreshMessages(); self:ScheduleMessageRefresh(); self:RefreshControlCenter()
end

function CS:BuildControlWindowPage()
    local page = self:MakeControlPage("window")
    self:CreateLabel(page, "Window & Layout", 16, -14, 460, "LEFT")
    self:CreateLabel(page, "Main frame controls. Rows show the setting, what it does, and the action buttons.", 16, -36, 500, "LEFT")

    local sec = self:CreateSection(page, "Frame state", 14, -58, 700, 148)
    local r1 = self:CreateSettingRow(sec, "Visibility", "Show or hide ChatSmithing", -30)
    self:CreateRowButton(r1, "Show", 200, function() if CS.mainWindow then CS.mainWindow:Show(); CS.frameDB.shown = true end; CS:RefreshControlCenter() end, 70)
    self:CreateRowButton(r1, "Hide", 280, function() if CS.mainWindow then CS.mainWindow:Hide(); CS.frameDB.shown = false end; CS:RefreshControlCenter() end, 70)
    local r2 = self:CreateSettingRow(sec, "Movement", "Lock dragging and resizing", -82)
    self:CreateRowButton(r2, "Toggle lock", 200, function() CS:ToggleLock(); CS:RefreshControlCenter() end, 100)
    self:CreateRowButton(r2, "Offscreen", 310, function() CS:SetOffscreenAllowed(not CS.frameDB.allowOffscreen); CS:RefreshControlCenter() end, 96)
    self.controlUI.windowStatus = self:CreateLabel(sec, "", 16, -126, 620, "LEFT")

    local sec2 = self:CreateSection(page, "Header and alignment", 14, -220, 700, 206)
    local r3 = self:CreateSettingRow(sec2, "Header mode", "Full, compact, or hidden", -30)
    self:CreateRowButton(r3, "Cycle", 200, function() local m=CS.frameDB.headerMode or "full"; if m=="full" then CS:SetHeaderMode("compact") elseif m=="compact" then CS:SetHeaderMode("hidden") else CS:SetHeaderMode("full") end; CS:RefreshControlCenter() end, 80)
    self:CreateRowButton(r3, "Full", 290, function() CS:SetHeaderMode("full"); CS:RefreshControlCenter() end, 58)
    self:CreateRowButton(r3, "Hidden", 356, function() CS:SetHeaderMode("hidden"); CS:RefreshControlCenter() end, 72)
    local r4 = self:CreateSettingRow(sec2, "Message alignment", "Left, center, or right", -82)
    self:CreateRowButton(r4, "Left", 200, function() CS:SetMessageAlign("left"); CS:RefreshControlCenter() end, 58)
    self:CreateRowButton(r4, "Center", 264, function() CS:SetMessageAlign("center"); CS:RefreshControlCenter() end, 70)
    self:CreateRowButton(r4, "Right", 340, function() CS:SetMessageAlign("right"); CS:RefreshControlCenter() end, 62)
    local r5 = self:CreateSettingRow(sec2, "Header title", "Show title text; auto-hide when narrow", -134)
    self:CreateRowButton(r5, "Show", 200, function() CS:SetHeaderTitleShown(true) end, 58)
    self:CreateRowButton(r5, "Hide", 264, function() CS:SetHeaderTitleShown(false) end, 58)
    self:CreateRowButton(r5, "Auto", 328, function() CS:SetHeaderTitleAutoHide(not CS.frameDB.autoHideHeaderTitle) end, 66); self.controlUI.titleAutoButton = r5
    self.controlUI.layoutStatus = self:CreateLabel(sec2, "", 16, -184, 620, "LEFT")

    local secSearch = self:CreateSection(page, "Search panel", 14, -446, 700, 96)
    local rs = self:CreateSettingRow(secSearch, "Search box placement", "Open the Find panel inside ChatSmithing or detached outside the frame", -30)
    self:CreateRowButton(rs, "Inside", 300, function() CS.frameDB.searchPanelDetached = false; CS:RefreshControlCenter() end, 78)
    self:CreateRowButton(rs, "Outside", 386, function() CS.frameDB.searchPanelDetached = true; CS:RefreshControlCenter() end, 82)
    self.controlUI.searchPanelStatus = self:CreateLabel(secSearch, "", 16, -74, 640, "LEFT")

    local sec3 = self:CreateSection(page, "Exact geometry", 14, -556, 700, 96)
    self:CreateLabel(sec3, "X", 14, -36, 32, "LEFT"); self.controlUI.xBox = self:CreateEditBox(sec3, 70, 22); self.controlUI.xBox:SetPoint("TOPLEFT", sec3, "TOPLEFT", 34, -32)
    self:CreateLabel(sec3, "Y", 114, -36, 32, "LEFT"); self.controlUI.yBox = self:CreateEditBox(sec3, 70, 22); self.controlUI.yBox:SetPoint("TOPLEFT", sec3, "TOPLEFT", 134, -32)
    self:CreateLabel(sec3, "W", 214, -36, 32, "LEFT"); self.controlUI.wBox = self:CreateEditBox(sec3, 70, 22); self.controlUI.wBox:SetPoint("TOPLEFT", sec3, "TOPLEFT", 236, -32)
    self:CreateLabel(sec3, "H", 316, -36, 32, "LEFT"); self.controlUI.hBox = self:CreateEditBox(sec3, 70, 22); self.controlUI.hBox:SetPoint("TOPLEFT", sec3, "TOPLEFT", 338, -32)
    local apply = self:CreateButton(sec3, "Apply", 74, 24); apply:SetPoint("TOPLEFT", sec3, "TOPLEFT", 12, -66); apply:SetScript("OnClick", function() CS:SetGeometryFromFields() end)
    local cap = self:CreateButton(sec3, "Capture", 82, 24); cap:SetPoint("TOPLEFT", sec3, "TOPLEFT", 94, -66); cap:SetScript("OnClick", function() CS:CaptureGeometryToFields() end)
    local reset = self:CreateButton(sec3, "Reset", 74, 24); reset:SetPoint("TOPLEFT", sec3, "TOPLEFT", 184, -66); reset:SetScript("OnClick", function() CS:ResetWindow(); CS:RefreshControlCenter() end)
end

function CS:BuildControlInputPage()
    local page = self:MakeControlPage("input")
    self:CreateLabel(page, "Input", 16, -14, 520, "LEFT")
    self:CreateLabel(page, "Keyboard ownership and input channel selection. Message formatting now has its own page.", 16, -36, 680, "LEFT")

    local pri = self:CreateSection(page, "Input priority", 14, -66, 700, 206)
    local r1 = self:CreateSettingRow(pri, "Keyboard ownership", "Which chat receives Enter and slash input", -32)
    self:CreateRowButton(r1, "ChatSmithing", 300, function() CS:SetInputPriority("cs") end, 112)
    self:CreateRowButton(r1, "Blizzard", 420, function() CS:SetInputPriority("blizzard") end, 90)
    self:CreateRowButton(r1, "Auto", 518, function() CS:SetInputPriority("auto") end, 70)
    local r2 = self:CreateSettingRow(pri, "Enter capture", "Toggle ChatSmithing opening from Enter", -88)
    self:CreateRowButton(r2, "Enable", 300, function() CS:SetEnterCapture(true); CS:RefreshControlCenter() end, 82)
    self:CreateRowButton(r2, "Disable", 390, function() CS:SetEnterCapture(false); CS:RefreshControlCenter() end, 82)
    local rNative = self:CreateSettingRow(pri, "Native Blizzard editbox", "Experimental protected-command mode", -132)
    self:CreateRowButton(rNative, "Native On", 300, function() CS:SetNativeInputMode(true) end, 90)
    self:CreateRowButton(rNative, "Native Off", 398, function() CS:SetNativeInputMode(false) end, 90)
    self.controlUI.inputStatus = self:CreateLabel(pri, "", 16, -184, 640, "LEFT")

    local chan = self:CreateSection(page, "Input channel selector", 14, -286, 700, 184)
    local r3 = self:CreateSettingRow(chan, "Standard chat channels", "Quickly set the active input channel", -32)
    self:CreateRowButton(r3, "Say", 300, function() CS:SetInputChannel("say") end, 54)
    self:CreateRowButton(r3, "Guild", 362, function() CS:SetInputChannel("guild") end, 62)
    self:CreateRowButton(r3, "Party", 432, function() CS:SetInputChannel("party") end, 62)
    self:CreateRowButton(r3, "Raid", 502, function() CS:SetInputChannel("raid") end, 58)
    self:CreateRowButton(r3, "Yell", 568, function() CS:SetInputChannel("yell") end, 54)
    local r4 = self:CreateSettingRow(chan, "Selector behavior", "Popup visibility, tooltip, and opening direction", -88)
    self:CreateRowButton(r4, "Selector", 300, function() CS:SetChannelSelectorShown(not CS.frameDB.showChannelSelector) end, 82)
    self:CreateRowButton(r4, "Tooltip", 390, function() CS:SetChannelTooltip(not CS.frameDB.channelTooltip) end, 78)
    self:CreateRowButton(r4, "Direction", 476, function() local d = CS.frameDB.channelMenuDirection == "down" and "up" or "down"; CS:SetChannelMenuDirection(d) end, 90)
    self.controlUI.channelStatus = self:CreateLabel(chan, "", 16, -158, 640, "LEFT")

    self:CreateLabel(page, "Use the Formatting page for timestamps, color modes, brackets, and whisper style. Native editbox is experimental and off by default. Native mode locks keyboard ownership to Blizzard and point-docks Blizzard editbox into ChatSmithing when it opens.", 18, -486, 680, "LEFT")

end

function CS:BuildControlFormattingPage()
    local page = self:MakeControlPage("formatting")
    self:CreateLabel(page, "Formatting", 16, -14, 520, "LEFT")
    self:CreateWrappedLabel(page, "Prat-style message presentation. These options wrap the existing player links and must not replace them.", 16, -36, 700, 24, "LEFT")

    local lines = self:CreateSection(page, "Line structure", 14, -72, 700, 270)
    local r1 = self:CreateSettingRow(lines, "Timestamps", "Seconds, minutes, or hidden", -32)
    self:CreateRowButton(r1, "Seconds", 300, function() CS:SetTimestampMode("seconds") end, 82)
    self:CreateRowButton(r1, "Minutes", 390, function() CS:SetTimestampMode("minutes") end, 82)
    self:CreateRowButton(r1, "Off", 480, function() CS:SetTimestampMode("off") end, 54)
    local r2 = self:CreateSettingRow(lines, "Channel labels", "Show labels with or without brackets", -88)
    self:CreateRowButton(r2, "Labels []", 300, function() CS:SetChannelLabels(true) end, 92)
    self:CreateRowButton(r2, "Labels only", 400, function() CS:SetChannelLabels(false) end, 98)
    local r3 = self:CreateSettingRow(lines, "Label form", "Full labels or compact labels", -144)
    self:CreateRowButton(r3, "Full", 300, function() CS:SetChannelNameMode("full") end, 58)
    self:CreateRowButton(r3, "Short", 366, function() CS:SetChannelNameMode("short") end, 68)
    local r4 = self:CreateSettingRow(lines, "Color mode", "Prat-like, full-line, or plain", -200)
    self:CreateRowButton(r4, "Prat-like", 300, function() CS:SetColorMode("prat") end, 90)
    self:CreateRowButton(r4, "Full", 398, function() CS:SetColorMode("full") end, 58)
    self:CreateRowButton(r4, "Plain", 464, function() CS:SetColorMode("plain") end, 62)

    local players = self:CreateSection(page, "Player names, links, and popups", 14, -360, 700, 500)
    local r4 = self:CreateSettingRow(players, "Name brackets", "Bracket the player name while preserving clicks", -32)
    self:CreateRowButton(r4, "Name []", 300, function() CS:SetPlayerBrackets(true) end, 84)
    self:CreateRowButton(r4, "Name only", 392, function() CS:SetPlayerBrackets(false) end, 88)
    local rs = self:CreateSettingRow(players, "Bracket style", "Square, angle, parentheses, curly, or none", -88)
    self:CreateRowButton(rs, "[]", 300, function() CS:SetBracketStyle("square") end, 44)
    self:CreateRowButton(rs, "<>", 350, function() CS:SetBracketStyle("angle") end, 44)
    self:CreateRowButton(rs, "()", 400, function() CS:SetBracketStyle("paren") end, 44)
    self:CreateRowButton(rs, "{}", 450, function() CS:SetBracketStyle("curly") end, 44)
    self:CreateRowButton(rs, "None", 500, function() CS:SetBracketStyle("none") end, 62)
    local r5 = self:CreateSettingRow(players, "Bracket color", "Neutral brackets by default, class brackets optional", -144)
    self:CreateRowButton(r5, "Neutral", 300, function() CS:SetPlayerBracketColor("neutral") end, 82)
    self:CreateRowButton(r5, "Class", 390, function() CS:SetPlayerBracketColor("class") end, 70)
    local r6 = self:CreateSettingRow(players, "Name color", "Class color when known, white fallback", -200)
    self:CreateRowButton(r6, "Class", 300, function() CS.frameDB.nameColorMode = "class"; CS:RefreshMessages(); CS:RefreshControlCenter() end, 70)
    self:CreateRowButton(r6, "White", 378, function() CS.frameDB.nameColorMode = "white"; CS:RefreshMessages(); CS:RefreshControlCenter() end, 70)
    local rLink = self:CreateSettingRow(players, "Link hover tooltips", "Show item/spell/quest previews when hovering chat links", -254)
    self:CreateRowButton(rLink, "Enable", 300, function() CS:SetHyperlinkTooltip(true) end, 78)
    self:CreateRowButton(rLink, "Disable", 386, function() CS:SetHyperlinkTooltip(false) end, 82)
    local rEmote = self:CreateSettingRow(players, "Emote world-click close", "Close the custom emote menu when clicking the world; off by default", -310)
    self:CreateRowButton(rEmote, "Enable", 300, function() CS:SetEmoteCloseOnWorldClick(true) end, 78)
    self:CreateRowButton(rEmote, "Disable", 386, function() CS:SetEmoteCloseOnWorldClick(false) end, 82)
    local rURL = self:CreateSettingRow(players, "Clickable web links", "Color and bracket web links; click to copy without another add-on", -366)
    self.controlUI.urlToggleButton = self:CreateRowButton(rURL, "Links: On", 300, function() CS:SetClickableURLs(CS.frameDB.clickableURLs == false) end, 120)
    self.controlUI.formatStatus = self:CreateWrappedLabel(players, "", 16, -426, 648, 38, "LEFT")

    local filtersLink = self:CreateSection(page, "Filters", 14, -880, 700, 84)
    self:CreateWrappedLabel(filtersLink, "Watch words and Prat-style custom filter rules now have their own page.", 16, -30, 520, 26, "LEFT")
    local openFilters = self:CreateButton(filtersLink, "Open Filters", 108, 24); openFilters:SetPoint("TOPLEFT", filtersLink, "TOPLEFT", 550, -28); openFilters:SetScript("OnClick", function() CS:SetControlPage("filters") end)

    local override = self:CreateSection(page, "Label overrides", 14, -982, 700, 154)
    local r7 = self:CreateSettingRow(override, "Preset labels", "Apply common replacement sets", -32)
    self:CreateRowButton(r7, "Compact", 300, function() CS:ApplyChannelLabelPreset("compact") end, 82)
    self:CreateRowButton(r7, "Minimal", 390, function() CS:ApplyChannelLabelPreset("minimal") end, 82)
    self:CreateRowButton(r7, "Reset", 480, function() CS:ResetChannelLabelOverrides() end, 64)
    local r8 = self:CreateSettingRow(override, "Whisper format", "Prat-style whisper tags", -88)
    self:CreateRowButton(r8, "Prat style", 300, function() CS:SetWhisperPratFormat(true) end, 92)
    self:CreateRowButton(r8, "Default", 400, function() CS:SetWhisperPratFormat(false) end, 78)

    local preview = self:CreateSection(page, "Preview", 14, -1154, 700, 80)
    self.controlUI.formatPreview = self:CreateLabel(preview, "", 16, -34, 650, "LEFT")
end


function CS:BuildControlFiltersPage()
    local page = self:MakeControlPage("filters")
    self:CreateLabel(page, "Filters", 16, -14, 520, "LEFT")
    self:CreateWrappedLabel(page, "Watch words now use a rule manager with per-rule actions, category scopes, match modes, hit stats, filtered routing, and stash tools.", 16, -36, 700, 24, "LEFT")

    local quick = self:CreateSection(page, "Quick Watch", 14, -72, 700, 82)
    self:CreateLabel(quick, "Add a simple inbound watch word or phrase", 16, -32, 260, "LEFT")
    self.controlUI.filterQuickBox = self:CreateEditBox(quick, 300, 22); self.controlUI.filterQuickBox:SetPoint("TOPLEFT", quick, "TOPLEFT", 288, -28)
    self.controlUI.filterQuickBox:SetScript("OnEnterPressed", function(box) local text=box:GetText() or ""; if CS:AddWatchFilter(text, true) then box:SetText("") end end)
    local quickAdd = self:CreateButton(quick, "Add Watch", 88, 24); quickAdd:SetPoint("TOPLEFT", quick, "TOPLEFT", 598, -27); quickAdd:SetScript("OnClick", function() local box=CS.controlUI and CS.controlUI.filterQuickBox; if box and CS:AddWatchFilter(box:GetText() or "", true) then box:SetText("") end end)

    local list = self:CreateSection(page, "Filter Rules", 14, -172, 250, 492)
    self.controlUI.filterRows = {}
    for i = 1, 10 do
        local rowIndex = i
        local b = self:CreateButton(list, "", 220, 24)
        b:SetPoint("TOPLEFT", list, "TOPLEFT", 14, -32 - ((i - 1) * 30))
        b:SetScript("OnClick", function() CS:SelectWatchFilter(rowIndex) end)
        self.controlUI.filterRows[i] = b
    end
    local newWatch = self:CreateButton(list, "New Watch", 78, 24); newWatch:SetPoint("TOPLEFT", list, "TOPLEFT", 14, -342); newWatch:SetScript("OnClick", function() CS:NewWatchFilter("") end)
    local dupe = self:CreateButton(list, "Duplicate", 78, 24); dupe:SetPoint("LEFT", newWatch, "RIGHT", 6, 0); dupe:SetScript("OnClick", function() CS:DuplicateSelectedFilter() end)
    local del = self:CreateButton(list, "Delete", 62, 24); del:SetPoint("LEFT", dupe, "RIGHT", 6, 0); del:SetScript("OnClick", function() CS:DeleteSelectedFilter() end)
    self.controlUI.filterListStatus = self:CreateWrappedLabel(list, "", 14, -384, 220, 30, "LEFT")
    self.controlUI.filterHitSummary = self:CreateWrappedLabel(list, "", 14, -420, 220, 40, "LEFT")

    local edit = self:CreateSection(page, "Rule Editor", 278, -172, 436, 548)
    self:CreateLabel(edit, "Name", 16, -34, 90, "LEFT")
    self.controlUI.filterNameBox = self:CreateEditBox(edit, 280, 22); self.controlUI.filterNameBox:SetPoint("TOPLEFT", edit, "TOPLEFT", 118, -30)
    self:CreateLabel(edit, "Match text", 16, -66, 90, "LEFT")
    self.controlUI.filterMatchBox = self:CreateEditBox(edit, 280, 22); self.controlUI.filterMatchBox:SetPoint("TOPLEFT", edit, "TOPLEFT", 118, -62)
    self.controlUI.filterMatchBox:SetScript("OnEnterPressed", function() CS:SaveSelectedFilterFromFields() end)
    self.controlUI.filterNameBox:SetScript("OnEnterPressed", function() CS:SaveSelectedFilterFromFields() end)
    local save = self:CreateButton(edit, "Save", 52, 24); save:SetPoint("TOPLEFT", edit, "TOPLEFT", 16, -94); save:SetScript("OnClick", function() CS:SaveSelectedFilterFromFields() end)
    self.controlUI.filterEnableButton = self:CreateButton(edit, "Enable", 70, 24); self.controlUI.filterEnableButton:SetPoint("LEFT", save, "RIGHT", 6, 0); self.controlUI.filterEnableButton:SetScript("OnClick", function() CS:ToggleSelectedFilterEnabled() end)
    self.controlUI.filterCaseButton = self:CreateButton(edit, "Case", 64, 24); self.controlUI.filterCaseButton:SetPoint("LEFT", self.controlUI.filterEnableButton, "RIGHT", 6, 0); self.controlUI.filterCaseButton:SetScript("OnClick", function() CS:ToggleSelectedFilterCase() end)
    self.controlUI.filterModeButton = self:CreateButton(edit, "Mode", 74, 24); self.controlUI.filterModeButton:SetPoint("LEFT", self.controlUI.filterCaseButton, "RIGHT", 6, 0); self.controlUI.filterModeButton:SetScript("OnClick", function() CS:ToggleSelectedFilterMatchMode() end)
    local test = self:CreateButton(edit, "Test", 50, 24); test:SetPoint("LEFT", self.controlUI.filterModeButton, "RIGHT", 6, 0); test:SetScript("OnClick", function() CS:TestSelectedFilterAgainstActiveTab() end)
    local soundTest = self:CreateButton(edit, "Play", 50, 24); soundTest:SetPoint("LEFT", test, "RIGHT", 6, 0); soundTest:SetScript("OnClick", function() CS:PlaySelectedFilterSoundTest() end)
    self.controlUI.filterTypeLabel = self:CreateWrappedLabel(edit, "", 16, -126, 400, 28, "LEFT")
    self.controlUI.filterStatsLabel = self:CreateWrappedLabel(edit, "", 16, -154, 400, 40, "LEFT")

    local actions = self:CreateSection(edit, "Actions", 14, -206, 408, 146)
    self.controlUI.filterMarkButton = self:CreateButton(actions, "Mark line", 92, 24); self.controlUI.filterMarkButton:SetPoint("TOPLEFT", actions, "TOPLEFT", 16, -34); self.controlUI.filterMarkButton:SetScript("OnClick", function() CS:ToggleSelectedFilterAction("mark") end)
    self.controlUI.filterSoundButton = self:CreateButton(actions, "Play sound", 92, 24); self.controlUI.filterSoundButton:SetPoint("LEFT", self.controlUI.filterMarkButton, "RIGHT", 8, 0); self.controlUI.filterSoundButton:SetScript("OnClick", function() CS:ToggleSelectedFilterAction("sound") end)
    self.controlUI.filterTabButton = self:CreateButton(actions, "Alert tab", 92, 24); self.controlUI.filterTabButton:SetPoint("LEFT", self.controlUI.filterSoundButton, "RIGHT", 8, 0); self.controlUI.filterTabButton:SetScript("OnClick", function() CS:ToggleSelectedFilterAction("tabAlert") end)
    self.controlUI.filterBlockButton = self:CreateButton(actions, "Hide line", 92, 24); self.controlUI.filterBlockButton:SetPoint("TOPLEFT", actions, "TOPLEFT", 16, -64); self.controlUI.filterBlockButton:SetScript("OnClick", function() CS:ToggleSelectedFilterAction("block") end)
    self.controlUI.filterCopyButton = self:CreateButton(actions, "Copy tab", 92, 24); self.controlUI.filterCopyButton:SetPoint("LEFT", self.controlUI.filterBlockButton, "RIGHT", 8, 0); self.controlUI.filterCopyButton:SetScript("OnClick", function() CS:ToggleSelectedFilterAction("copyFiltered") end)
    self.controlUI.filterStashButton = self:CreateButton(actions, "Save stash", 92, 24); self.controlUI.filterStashButton:SetPoint("LEFT", self.controlUI.filterCopyButton, "RIGHT", 8, 0); self.controlUI.filterStashButton:SetScript("OnClick", function() CS:ToggleSelectedFilterAction("saveToStash") end)
    local resetHits = self:CreateButton(actions, "Reset hits", 92, 24); resetHits:SetPoint("TOPLEFT", actions, "TOPLEFT", 16, -94); resetHits:SetScript("OnClick", function() CS:ResetSelectedFilterStats() end)
    local openStash = self:CreateButton(actions, "Open stash", 92, 24); openStash:SetPoint("LEFT", resetHits, "RIGHT", 8, 0); openStash:SetScript("OnClick", function() CS:ShowStashViewer() end)
    self.controlUI.filterActionLabel = self:CreateWrappedLabel(actions, "", 16, -122, 370, 24, "LEFT")

    local scope = self:CreateSection(edit, "Search categories", 14, -366, 408, 182)
    self.controlUI.filterScopeButtons = {}
    local scopes = {
        {"all", "All"}, {"say", "Say"}, {"yell", "Yell"}, {"guild", "Guild"}, {"officer", "Officer"}, {"party", "Party"}, {"raid", "Raid"},
        {"whisper", "Whisper"}, {"channel", "Channel"}, {"system", "System"}, {"loot", "Loot"}, {"emote", "Emote"}, {"achievement", "Ach"}, {"error", "Error"}, {"monster", "Monster"},
    }
    local x, y = 16, -34
    for i = 1, table.getn(scopes) do
        local key, label = scopes[i][1], scopes[i][2]
        local scopeKey = key
        local width = 62
        if key == "whisper" then width = 74 elseif key == "achievement" or key == "officer" or key == "channel" or key == "monster" then width = 68 end
        local b = self:CreateButton(scope, label, width, 22)
        b:SetPoint("TOPLEFT", scope, "TOPLEFT", x, y)
        b:SetScript("OnClick", function() CS:ToggleSelectedFilterScope(scopeKey) end)
        self.controlUI.filterScopeButtons[key] = b
        x = x + width + 8
        if x > 320 then x = 16; y = y - 28 end
    end
    self.controlUI.filterScopeLabel = self:CreateWrappedLabel(scope, "", 16, -144, 370, 28, "LEFT")

    local globals = self:CreateSection(page, "Global behavior", 14, -738, 700, 138)
    local r = self:CreateSettingRow(globals, "Filter engine", "Global enable, default markers, default sounds, and inactive-tab alert", -32)
    self.controlUI.filterGlobalEnable = self:CreateRowButton(r, "Enable", 300, function() CS:SetWatchFilterOption("enabled", not (CS.frameDB.watchFiltersEnabled ~= false)) end, 80)
    self.controlUI.filterGlobalMark = self:CreateRowButton(r, "Markers", 388, function() CS:SetWatchFilterOption("mark", not (CS.frameDB.watchFiltersMark ~= false)) end, 82)
    self.controlUI.filterGlobalSound = self:CreateRowButton(r, "Sound", 478, function() CS:SetWatchFilterOption("sound", not (CS.frameDB.watchFiltersSound == true)) end, 72)
    self.controlUI.filterGlobalTabs = self:CreateRowButton(r, "Tabs", 558, function() CS:SetWatchFilterOption("tabs", not (CS.frameDB.watchFiltersTabAlert ~= false)) end, 62)
    self.controlUI.filterGlobalStatus = self:CreateWrappedLabel(globals, "", 16, -86, 520, 24, "LEFT")
    self.controlUI.filterOpenStash = self:CreateButton(globals, "Open Stash", 92, 24); self.controlUI.filterOpenStash:SetPoint("TOPLEFT", globals, "TOPLEFT", 566, -80); self.controlUI.filterOpenStash:SetScript("OnClick", function() CS:ShowStashViewer() end)
    self.controlUI.filterStashStatus = self:CreateWrappedLabel(globals, "", 16, -112, 650, 20, "LEFT")

    local advanced = self:CreateSection(page, "Advanced notes", 14, -900, 700, 130)
    self:CreateWrappedLabel(advanced, "Hide Line only hides matching messages inside ChatSmithing; it does not block Blizzard chat or send anything. Leave it off until a rule is tested.", 16, -30, 662, 42, "LEFT")
    self:CreateWrappedLabel(advanced, "Test checks the selected rule against the active tab so you can verify scope, mode, and case settings before enabling disruptive actions.", 16, -74, 662, 42, "LEFT")
end


function CS:BuildControlTabsPage()
    local page = self:MakeControlPage("tabs")
    self:CreateLabel(page, "Tabs", 16, -14, 460, "LEFT")
    self:CreateLabel(page, "Foundation tab controls. Full per-tab filters, colors, width overrides, and split-pane routing come next.", 16, -34, 480, "LEFT")

    local layout = self:CreateSection(page, "Tab layout", 14, -56, 490, 72)
    self:CreateLabel(layout, "Max rows", 12, -32, 62, "LEFT")
    self.controlUI.tabMaxRowsBox = self:CreateEditBox(layout, 44, 22); self.controlUI.tabMaxRowsBox:SetPoint("TOPLEFT", layout, "TOPLEFT", 76, -28)
    self:CreateLabel(layout, "Min W", 130, -32, 50, "LEFT")
    self.controlUI.tabMinWidthBox = self:CreateEditBox(layout, 48, 22); self.controlUI.tabMinWidthBox:SetPoint("TOPLEFT", layout, "TOPLEFT", 178, -28)
    self:CreateLabel(layout, "Max W", 218, -32, 50, "LEFT")
    self.controlUI.tabMaxWidthBox = self:CreateEditBox(layout, 52, 22); self.controlUI.tabMaxWidthBox:SetPoint("TOPLEFT", layout, "TOPLEFT", 268, -28)
    local apply = self:CreateButton(layout, "Apply Layout", 112, 24); apply:SetPoint("TOPLEFT", layout, "TOPLEFT", 342, -27); apply:SetScript("OnClick", function() CS:ApplyTabSettingsFromFields() end)
    local drag = self:CreateButton(layout, "Drag Lock", 86, 22); drag:SetPoint("TOPLEFT", layout, "TOPLEFT", 342, -52); drag:SetScript("OnClick", function() CS:SetTabDragLocked(not CS.frameDB.tabDragLocked) end); self.controlUI.tabDragButton = drag

    local sec = self:CreateSection(page, "Names, visibility, and order", 14, -146, 490, 300)
    self.controlUI.tabNameBoxes = self.controlUI.tabNameBoxes or {}
    self.controlUI.tabShownLabels = self.controlUI.tabShownLabels or {}
    local y = -34
    for _, tab in ipairs(self.tabs or self.defaultTabs) do
        local id = tab.id
        self:CreateLabel(sec, tab.name or id, 12, y - 1, 70, "LEFT")
        local box = self:CreateEditBox(sec, 130, 22); box:SetPoint("TOPLEFT", sec, "TOPLEFT", 86, y); self.controlUI.tabNameBoxes[id] = box
        local toggle = self:CreateButton(sec, "Show", 54, 22); toggle:SetPoint("TOPLEFT", sec, "TOPLEFT", 224, y); toggle:SetScript("OnClick", function() CS:ToggleTabShown(id) end); self.controlUI.tabShownLabels[id] = toggle
        local up = self:CreateButton(sec, "Up", 38, 22); up:SetPoint("TOPLEFT", sec, "TOPLEFT", 286, y); up:SetScript("OnClick", function() CS:MoveTab(id, -1) end)
        local down = self:CreateButton(sec, "Down", 50, 22); down:SetPoint("TOPLEFT", sec, "TOPLEFT", 330, y); down:SetScript("OnClick", function() CS:MoveTab(id, 1) end)
        y = y - 27
    end
    local applyNames = self:CreateButton(sec, "Apply", 72, 24); applyNames:SetPoint("TOPLEFT", sec, "TOPLEFT", 392, -34); applyNames:SetScript("OnClick", function() CS:ApplyTabSettingsFromFields() end)
    local reset = self:CreateButton(sec, "Reset", 72, 24); reset:SetPoint("TOPLEFT", sec, "TOPLEFT", 392, -64); reset:SetScript("OnClick", function() CS:ResetTabsToDefault() end)
    local newtab = self:CreateButton(sec, "New", 72, 24); newtab:SetPoint("TOPLEFT", sec, "TOPLEFT", 392, -94); newtab:SetScript("OnClick", function() CS:CreateCustomTab("Custom") end)
    self.controlUI.tabsStatus = self:CreateLabel(sec, "", 392, -126, 84, "LEFT")
end

function CS:BuildControlAppearancePage()
    local page = self:MakeControlPage("appearance")
    self:CreateLabel(page, "Appearance", 16, -14, 460, "LEFT")
    self:CreateLabel(page, "Visual presets and compact control styling. Full custom theme editing is mapped for later.", 16, -36, 500, "LEFT")

    local sec = self:CreateSection(page, "Theme preset", 14, -62, 700, 168)
    local r1 = self:CreateSettingRow(sec, "Frame theme", "Affects the chat frame and Control Center", -32)
    self:CreateRowButton(r1, "Blizzard", 222, function() CS:SetTheme("blizzard") end, 76)
    self:CreateRowButton(r1, "Dark", 306, function() CS:SetTheme("darkglass") end, 58)
    self:CreateRowButton(r1, "White", 372, function() CS:SetTheme("darkwhite") end, 66)
    local r2 = self:CreateSettingRow(sec, "Accent themes", "Alternate color presets", -96)
    self:CreateRowButton(r2, "Blue", 222, function() CS:SetTheme("hightech") end, 58)
    self:CreateRowButton(r2, "Amber", 288, function() CS:SetTheme("amber") end, 68)
    self.controlUI.themeStatus = self:CreateLabel(sec, "", 16, -148, 500, "LEFT")

    local hdr = self:CreateSection(page, "Header module", 14, -246, 700, 184)
    local fr = self:CreateSettingRow(hdr, "Friend button", "Format or hide the online count", -32)
    self:CreateRowButton(fr, "F: 0", 222, function() CS:SetFriendButtonMode("shortcolon") end, 58)
    self:CreateRowButton(fr, "Friends", 288, function() CS:SetFriendButtonMode("friends") end, 70)
    self:CreateRowButton(fr, "Hide", 366, function() CS:SetFriendButtonShown(false) end, 58)
    local cr = self:CreateSettingRow(hdr, "Config glyph", "Compact styles inspired by old chat/tool addons", -96)
    local glyphs = { {"1","sliders"},{"2","nodes"},{"3","bars"},{"4","bracket"},{"5","cross"},{"6","dots"},{"7","prat"},{"8","quill"},{"9","glass"},{"10","orbit"} }
    for i, g in ipairs(glyphs) do
        self:CreateRowButton(cr, g[1], 222 + ((i - 1) * 42), function() CS:SetConfigButtonStyle(g[2]) end, 34)
    end
    self.controlUI.friendStatus = self:CreateLabel(hdr, "", 16, -158, 620, "LEFT")

    local handles = self:CreateSection(page, "Rails and handles", 14, -446, 700, 176)
    local rr = self:CreateSettingRow(handles, "Left rail", "Scroll utility column", -32)
    self:CreateRowButton(rr, "Toggle", 222, function() CS:SetScrollRailShown(not CS.frameDB.showScrollRail) end, 76)
    local hr = self:CreateSettingRow(handles, "Resize handle", "Corner grip style", -96)
    self:CreateRowButton(hr, "Blizz", 218, function() CS:SetResizeHandleStyle("blizzard") end, 54)
    self:CreateRowButton(hr, "Corner", 278, function() CS:SetResizeHandleStyle("corner") end, 62)
    self:CreateRowButton(hr, "Grip", 346, function() CS:SetResizeHandleStyle("grip") end, 52)
    self:CreateRowButton(hr, "Hide", 404, function() CS:SetResizeHandleStyle("hidden") end, 50)
end

function CS:BuildControlBlizzardPage()
    local page = self:MakeControlPage("blizzard")
    self:CreateLabel(page, "Blizzard Fallback", 16, -14, 460, "LEFT")
    self:CreateLabel(page, "Safe fallback controls for the default chat and direct-message mirror.", 16, -36, 500, "LEFT")
    local sec = self:CreateSection(page, "Fallback and mirror", 14, -76, 700, 178)
    local r1 = self:CreateSettingRow(sec, "Default chat", "Hide or restore Blizzard chat", -30)
    local h = self:CreateRowButton(r1, "Toggle", 300, function() if CS.frameDB.hideBlizzard then CS:RestoreBlizzardChat() else CS:HideBlizzardChat() end; CS:RefreshControlCenter() end, 150); self.controlUI.blizzToggleButton = h
    self:CreateRowButton(r1, "Panic", 460, function() CS:PanicRestore(); CS:RefreshControlCenter() end, 86)
    local r2 = self:CreateSettingRow(sec, "Add-on messages", "Capture notices from all regular Blizzard chat windows", -82)
    local m = self:CreateRowButton(r2, "Mirror", 300, function() CS:SetBlizzardMirror(not CS.frameDB.mirrorBlizzard) end, 100); self.controlUI.mirrorToggleButton = m
    local d = self:CreateRowButton(r2, "Dedupe", 410, function() CS:SetMirrorDedupe(not CS.frameDB.mirrorDedupe) end, 100); self.controlUI.dedupeToggleButton = d
    self.controlUI.blizzStatus = self:CreateLabel(sec, "", 16, -146, 620, "LEFT")
end


function CS:BuildControlHelpPage()
    local page = self:MakeControlPage("help")
    self:CreateLabel(page, "Help", 16, -14, 460, "LEFT")
    local sec = self:CreateSection(page, "Useful commands", 14, -54, 700, 650)
    local text = [[/cs config - open this panel
/cs show or /cs hide - show/hide ChatSmithing
/cs lock or /cs unlock - lock movement/resizing
/cs header full|compact|hidden, /cs title on|off, /cs titleauto on|off, /cs titlesense low|normal|high
/cs align left|center|right
/cs offscreen on|off
/cs hideblizz / restoreblizz / panicrestore / blizzrepair
/cs theme blizzard|darkglass|darkwhite|hightech|amber
/cs mirror on|off - mirror direct Blizzard chat prints
/cs priority cs|blizzard|auto
/cs channel say|guild|party|raid|yell|1..n
/cs timestamp seconds|minutes|off
/cs colors prat|full|plain
/cs watch add word, /cs filter - open filter manager
/cs tabs reset - reset tab names/order
/cs tabcreate <name> - create a basic custom tab
/cs tabdrag lock|unlock - lock or unlock drag-reordering
/cs sent, /cs sentcount 1-30, /cs senthistory on|off
/cs transcript or /cs transcript on|off
/cs emotebuttons both|single
/cs inputborder on|off
Click player names to start a whisper
Drag bottom drawer to resize this GUI vertically
/cs friends short|friends|count|hide|show|reset
/cs configbutton family|cog|spanner|faders|switches|dial|sliders|nodes|bars|bracket|cross|dots|prat|quill|glass|orbit|text
/cs scrollrail on|off
/cs resizehandle blizzard|corner|square|grip|minimal|hidden, /cs chantooltip on|off, /cs channelmenu up|down]]
    local lines = {}
    for line in string.gmatch(text, "[^\n]+") do table.insert(lines, line) end
    local y = -34
    for i = 1, table.getn(lines) do
        self:CreateLabel(sec, lines[i], 16, y, 560, "LEFT")
        y = y - 24
    end
end

function CS:SetControlPage(page)
    if not self.controlFrame then return end
    if not self.controlFrame.pages[page] then page = "window" end
    if self.db and self.db.control then self.db.control.activePage = page end
    for key, p in pairs(self.controlFrame.pages) do
        if key == page then p:Show() else p:Hide() end
    end
    self:UpdateControlScrollbars()
    for key, b in pairs(self.controlFrame.navButtons) do
        if key == page then
            self:ApplyBackdrop(b, {0.16, 0.12, 0.055, 0.96}, {0.95, 0.78, 0.35, 1})
        else
            self:ApplyBackdrop(b, {0.045, 0.045, 0.060, 0.86}, {0.38, 0.32, 0.22, 0.86})
        end
    end
    self:RefreshControlCenter()
end


function CS:RefreshFilterManagerUI()
    local ui = self.controlUI or {}
    if not ui.filterRows then return end
    local filters = self:GetWatchFilters()
    local count = table.getn(filters)
    local selected = self:GetSelectedFilterIndex()
    for i = 1, 10 do
        local b = ui.filterRows[i]
        if b then
            local f = filters[i]
            if f then
                self:EnsureFilterShape(f)
                local flag = f.enabled ~= false and "[x]" or "[ ]"
                local name = tostring(f.name or f.match or "Filter")
                if string.len(name) > 14 then name = string.sub(name, 1, 12) .. ".." end
                local actions = f.actions or {}
                local scope = self:GetFilterScopeText(f)
                if string.len(scope) > 10 then scope = string.sub(scope, 1, 9) .. "." end
                local af = {}
                if actions.mark ~= false then table.insert(af, "M") end
                if actions.sound == true or f.sound == true then table.insert(af, "S") end
                if actions.tabAlert ~= false then table.insert(af, "T") end
                if actions.block == true then table.insert(af, "H") end
                if actions.copyFiltered == true then table.insert(af, "F") end
                if actions.saveToStash == true then table.insert(af, "K") end
                local display = flag .. " " .. tostring(i) .. ". " .. name .. " h" .. tostring(f.hits or 0)
                if scope and scope ~= "" then display = display .. " " .. scope end
                if table.getn(af) > 0 then display = display .. " [" .. table.concat(af, "") .. "]" end
                self:UpdateButtonText(b, display)
                self:SetSimpleTooltip(b, tostring(f.name or "Filter"), "Match: " .. tostring(f.match or "") .. "\nScope: " .. tostring(self:GetFilterScopeText(f)) .. "\nMode: " .. tostring(f.matchMode or "contains") .. "\nHits: " .. tostring(f.hits or 0))
                if i == selected then
                    self:ApplyBackdrop(b, {0.16, 0.12, 0.055, 0.96}, {0.95, 0.78, 0.35, 1})
                else
                    self:ApplyBackdrop(b, {0.045, 0.045, 0.060, 0.86}, {0.38, 0.32, 0.22, 0.86})
                end
                b:Show()
            else
                self:UpdateButtonText(b, "")
                self:ApplyBackdrop(b, {0.025, 0.025, 0.032, 0.45}, {0.22, 0.20, 0.16, 0.32})
            end
        end
    end
    local filter = nil
    if selected > 0 then filter = self:EnsureFilterShape(filters[selected]) end
    if ui.filterListStatus then ui.filterListStatus:SetText("Rules: " .. tostring(count) .. "  |  Selected: " .. tostring(selected > 0 and selected or "none")) end
    if ui.filterHitSummary then
        local hits = 0
        for i = 1, count do local f = filters[i]; if type(f) == "table" then hits = hits + (tonumber(f.hits or 0) or 0) end end
        ui.filterHitSummary:SetText("Total hits this session/profile: " .. tostring(hits))
    end
    if ui.filterNameBox and not ui.filterNameBox:HasFocus() then ui.filterNameBox:SetText(filter and tostring(filter.name or "") or "") end
    if ui.filterMatchBox and not ui.filterMatchBox:HasFocus() then ui.filterMatchBox:SetText(filter and tostring(filter.match or filter.text or "") or "") end
    if ui.filterEnableButton then self:UpdateButtonText(ui.filterEnableButton, filter and (filter.enabled ~= false and "Disable" or "Enable") or "Enable") end
    if ui.filterCaseButton then self:UpdateButtonText(ui.filterCaseButton, filter and (filter.caseSensitive == true and "Case: On" or "Case: Off") or "Case") end
    if ui.filterModeButton then
        local map = { contains="Mode: Has", exact="Mode: Exact", starts="Mode: Start", ends="Mode: End" }
        self:UpdateButtonText(ui.filterModeButton, filter and (map[filter.matchMode or "contains"] or "Mode") or "Mode")
    end
    if ui.filterTypeLabel then
        if filter then ui.filterTypeLabel:SetText("Type: " .. tostring(filter.type or "watch") .. "  |  Direction: inbound  |  Match mode: " .. tostring(filter.matchMode or "contains") .. "  |  Case: " .. tostring(filter.caseSensitive == true)) else ui.filterTypeLabel:SetText("No rule selected. Create a Watch rule or add a Quick Watch word.") end
    end
    if ui.filterStatsLabel then
        if filter then
            local tested = filter.testMatches ~= nil and ("Test: " .. tostring(filter.testMatches) .. " match(es)") or "Test: not run"
            local last = tostring(filter.lastMatchedText or "none")
            if string.len(last) > 88 then last = string.sub(last, 1, 85) .. "..." end
            ui.filterStatsLabel:SetText("Hits: " .. tostring(filter.hits or 0) .. "  |  " .. tested .. "\nLast: " .. last)
        else
            ui.filterStatsLabel:SetText("")
        end
    end
    local actions = filter and (filter.actions or {}) or {}
    if ui.filterMarkButton then self:UpdateButtonText(ui.filterMarkButton, actions.mark ~= false and "Mark: On" or "Mark: Off") end
    if ui.filterSoundButton then self:UpdateButtonText(ui.filterSoundButton, actions.sound == true and "Sound: On" or "Sound: Off") end
    if ui.filterTabButton then self:UpdateButtonText(ui.filterTabButton, actions.tabAlert ~= false and "Tab: On" or "Tab: Off") end
    if ui.filterBlockButton then self:UpdateButtonText(ui.filterBlockButton, actions.block == true and "Hide: On" or "Hide: Off") end
    if ui.filterCopyButton then self:UpdateButtonText(ui.filterCopyButton, actions.copyFiltered == true and "Copy: On" or "Copy: Off") end
    if ui.filterStashButton then self:UpdateButtonText(ui.filterStashButton, actions.saveToStash == true and "Stash: On" or "Stash: Off") end
    if ui.filterActionLabel then
        if filter then
            local notes = {}
            if actions.block == true then table.insert(notes, "Hide Line active") end
            if actions.copyFiltered == true then table.insert(notes, "Copy -> Filtered") end
            if actions.saveToStash == true then table.insert(notes, "Save -> Stash") end
            if table.getn(notes) == 0 then table.insert(notes, "Actions apply per rule; global toggles below can still mute markers, sound, or tab alerts.") end
            ui.filterActionLabel:SetText(table.concat(notes, " | "))
        else
            ui.filterActionLabel:SetText("")
        end
    end
    if ui.filterScopeLabel then ui.filterScopeLabel:SetText(filter and ("Scope: " .. self:GetFilterScopeText(filter)) or "Scope: none") end
    if ui.filterScopeButtons then
        for key, b in pairs(ui.filterScopeButtons) do
            local active = false
            if filter then
                if key == "all" then active = type(filter.channels) ~= "table" or filter.channels.all == true else active = type(filter.channels) == "table" and filter.channels[key] == true end
            end
            local original = key
            if b and b.text and b.text.GetText then original = string.gsub(b.text:GetText() or key, "^%*%s*", "") end
            self:UpdateButtonText(b, (active and "* " or "") .. tostring(original))
        end
    end
    if ui.filterGlobalEnable then self:UpdateButtonText(ui.filterGlobalEnable, self.frameDB.watchFiltersEnabled ~= false and "Engine: On" or "Engine: Off") end
    if ui.filterGlobalMark then self:UpdateButtonText(ui.filterGlobalMark, self.frameDB.watchFiltersMark ~= false and "Markers: On" or "Markers: Off") end
    if ui.filterGlobalSound then self:UpdateButtonText(ui.filterGlobalSound, self.frameDB.watchFiltersSound == true and "Sound: On" or "Sound: Off") end
    if ui.filterGlobalTabs then self:UpdateButtonText(ui.filterGlobalTabs, self.frameDB.watchFiltersTabAlert ~= false and "Tabs: On" or "Tabs: Off") end
    if ui.filterGlobalStatus then ui.filterGlobalStatus:SetText("Enabled: " .. tostring(self.frameDB.watchFiltersEnabled ~= false) .. "  |  Markers: " .. tostring(self.frameDB.watchFiltersMark ~= false) .. "  |  Default sound: " .. tostring(self.frameDB.watchFiltersSound == true) .. "  |  Tab alerts: " .. tostring(self.frameDB.watchFiltersTabAlert ~= false)) end
    if ui.filterStashStatus then ui.filterStashStatus:SetText("Stash entries: " .. tostring(table.getn(self:GetStashEntries())) .. "  |  Filtered tab: automatic when a rule uses Copy tab") end
end


function CS:RefreshControlCenter()
    if not self.controlFrame or not self.frameDB then return end
    self:UpdateControlScrollbars()
    local ui = self.controlUI or {}
    if ui.xBox then ui.xBox:SetText(tostring(CS_Round(self.frameDB.x or 0))) end
    if ui.yBox then ui.yBox:SetText(tostring(CS_Round(self.frameDB.y or 0))) end
    if ui.wBox then ui.wBox:SetText(tostring(CS_Round(self.frameDB.width or 0))) end
    if ui.hBox then ui.hBox:SetText(tostring(CS_Round(self.frameDB.height or 0))) end
    if ui.windowStatus then
        ui.windowStatus:SetText("Locked: " .. tostring(self.frameDB.locked) .. "  |  Offscreen: " .. tostring(self.frameDB.allowOffscreen))
    end
    if ui.layoutStatus then
        ui.layoutStatus:SetText("Header: " .. tostring(self.frameDB.headerMode) .. "  |  Title: " .. tostring(self.frameDB.showHeaderTitle ~= false) .. " / auto " .. tostring(self.frameDB.autoHideHeaderTitle ~= false) .. "  |  Align: " .. string.lower(tostring(self.frameDB.messageAlign or "CENTER")))
    end
    if ui.inputStatus then
        ui.inputStatus:SetText("Priority: " .. tostring(self.frameDB.inputPriority or "cs") .. "   Enter: " .. tostring(self.frameDB.captureEnter ~= false) .. "   Slash: " .. tostring(self.frameDB.captureSlash ~= false) .. "   Native: " .. tostring(self.frameDB.nativeInputMode == true))
    end
    if ui.searchPanelStatus then
        ui.searchPanelStatus:SetText("Search panel placement: " .. (self.frameDB.searchPanelDetached and "outside frame" or "inside frame"))
    end
    if ui.channelStatus then
        ui.channelStatus:SetText("Current: " .. tostring(self:GetInputChannelLabel()) .. "   Selector: " .. tostring(self.frameDB.showChannelSelector ~= false) .. "   Tooltip: " .. tostring(self.frameDB.channelTooltip ~= false) .. "   Menu: " .. tostring(self.frameDB.channelMenuDirection or "up"))
    end
    if ui.urlToggleButton then self:UpdateButtonText(ui.urlToggleButton, self.frameDB.clickableURLs ~= false and "Links: On" or "Links: Off") end
    if ui.formatStatus then
        local overrideCount = 0
        if type(self.frameDB.channelLabelOverrides) == "table" then for _, __ in pairs(self.frameDB.channelLabelOverrides) do overrideCount = overrideCount + 1 end end
        ui.formatStatus:SetText("Time: " .. tostring(self.frameDB.timestampMode or "seconds") .. "  |  Colors: " .. tostring(self.frameDB.colorMode or "prat") .. "  |  Brackets: " .. tostring(self.frameDB.bracketStyle or "square") .. "  |  Link tips: " .. tostring(self.frameDB.hyperlinkTooltip ~= false) .. "\nLabels: " .. tostring(self.frameDB.channelNameMode or "full") .. " / " .. tostring(self.frameDB.channelNameBrackets ~= false) .. "  |  Overrides: " .. tostring(overrideCount) .. "  |  Whisper: " .. tostring(self.frameDB.whisperPratFormat == true) .. "  |  Emote close: " .. tostring(self.frameDB.emoteCloseOnWorldClick == true))
    end
    if ui.watchFilterStatus then
        local filters = self:GetWatchFilters()
        ui.watchFilterStatus:SetText("Enabled: " .. tostring(self.frameDB.watchFiltersEnabled ~= false) .. "  |  Mark: " .. tostring(self.frameDB.watchFiltersMark ~= false) .. "  |  Sound: " .. tostring(self.frameDB.watchFiltersSound == true) .. "  |  Tab alert: " .. tostring(self.frameDB.watchFiltersTabAlert ~= false) .. "  |  Count: " .. tostring(table.getn(filters)))
    end
    if ui.watchFilterList then ui.watchFilterList:SetText(self:WatchFilterListText(5)) end
    self:RefreshFilterManagerUI()
    if ui.formatPreview then
        ui.formatPreview:SetText(CS_FormatEvent("CHAT_MSG_GUILD", "format preview", UnitName and UnitName("player") or "Player", nil, nil, UnitGUID and UnitGUID("player") or nil))
    end
    if ui.themeStatus then
        ui.themeStatus:SetText("Current: " .. (self:GetTheme().name or "Blizzard Familiar"))
    end
    if ui.friendStatus then
        ui.friendStatus:SetText("Friends: " .. tostring(self.frameDB.showFriendButton ~= false) .. " / " .. tostring(self.frameDB.friendButtonMode or "shortcolon") .. "   Config: " .. tostring(self.frameDB.configButtonStyle or "gear") .. "   Rail: " .. tostring(self.frameDB.showScrollRail ~= false) .. "   Resize: " .. tostring(self.frameDB.resizeHandleStyle or "corner"))
    end
    if ui.blizzToggleButton then self:UpdateButtonText(ui.blizzToggleButton, self.frameDB.hideBlizzard and "Restore Blizzard" or "Hide Blizzard Chat") end
    if ui.mirrorToggleButton then self:UpdateButtonText(ui.mirrorToggleButton, self.frameDB.mirrorBlizzard ~= false and "Mirror: On" or "Mirror: Off") end
    if ui.dedupeToggleButton then self:UpdateButtonText(ui.dedupeToggleButton, self.frameDB.mirrorDedupe ~= false and "Dedupe: On" or "Dedupe: Off") end
    if ui.blizzStatus then
        ui.blizzStatus:SetText("Hidden: " .. tostring(self.frameDB.hideBlizzard) .. "   Mirror: " .. tostring(self.frameDB.mirrorBlizzard ~= false) .. "   Dedupe: " .. tostring(self.frameDB.mirrorDedupe ~= false))
    end
    if ui.tabMaxRowsBox then ui.tabMaxRowsBox:SetText(tostring(self.frameDB.tabMaxRows or 3)) end
    if ui.tabMinWidthBox then ui.tabMinWidthBox:SetText(tostring(self.frameDB.tabMinWidth or 58)) end
    if ui.tabMaxWidthBox then ui.tabMaxWidthBox:SetText(tostring(self.frameDB.tabMaxWidth or 128)) end
    if ui.tabNameBoxes and self.db and self.db.tabs then
        for _, tab in ipairs(self.tabs or self.defaultTabs) do
            local cfg = self.db.tabs[tab.id]
            if cfg and ui.tabNameBoxes[tab.id] then ui.tabNameBoxes[tab.id]:SetText(cfg.name or tab.name or tab.id) end
            if cfg and ui.tabShownLabels and ui.tabShownLabels[tab.id] then
                self:UpdateButtonText(ui.tabShownLabels[tab.id], cfg.shown ~= false and "Shown" or "Hidden")
            end
        end
    end
    if ui.tabsStatus then ui.tabsStatus:SetText("Visible: " .. tostring(table.getn(self.tabs or {})) .. "   Drag: " .. (self.frameDB.tabDragLocked and "locked" or "unlocked")) end
    if ui.tabDragButton then self:UpdateButtonText(ui.tabDragButton, self.frameDB.tabDragLocked and "Unlock Drag" or "Lock Drag") end
    self:ScheduleMessageRefresh()
end

function CS:ShowControlCenter()
    if not self.controlFrame then self:CreateControlCenter() end
    self.controlFrame:Show()
    if self.controlFrame.Raise then self.controlFrame:Raise() end
    self:RefreshControlCenter()
end

function CS:ToggleControlCenter()
    if not self.controlFrame then self:CreateControlCenter() end
    if self.controlFrame:IsShown() then self.controlFrame:Hide(); self:SaveControlGeometry() else self:ShowControlCenter() end
end

function CS:ParseWhisper(text)
    local target, body = string.match(text, "^/w%s+(%S+)%s+(.+)$")
    if not target then target, body = string.match(text, "^/whisper%s+(%S+)%s+(.+)$") end
    if not target then target, body = string.match(text, "^/t%s+(%S+)%s+(.+)$") end
    if not target then target, body = string.match(text, "^/tell%s+(%S+)%s+(.+)$") end
    return target, body
end

function CS:IsProtectedTargetSlash(text)
    local cmd = string.match(tostring(text or ""), "^/(%S+)")
    cmd = string.lower(tostring(cmd or ""))
    if cmd == "tar" or cmd == "target" or cmd == "targetexact" or cmd == "cleartarget" or cmd == "assist" or cmd == "focus" or cmd == "clearfocus" then return true end
    for name in pairs(SecureCmdList or {}) do
        local index = 1
        while _G["SLASH_" .. name .. index] do
            if string.lower(tostring(_G["SLASH_" .. name .. index])) == "/" .. cmd then return true end
            index = index + 1
        end
    end
    return false
end

function CS:HandProtectedSlashToBlizzard(text)
    -- WotLK treats target/focus/assist slash execution as protected when driven from an addon-owned editbox.
    -- Prefilling or sending Blizzard's editbox from here can taint it too, so do not automate it.
    -- The safe behavior is to stop here, avoid the blocked-action popup, and tell the user to use native Blizzard input/keybinds.
    if not self._protectedSlashWarned then
        self._protectedSlashWarned = true
        self:Print("Protected command blocked in custom input. Use /cs nativeinput on and keep ownership on Blizzard; Blizzard editbox will point-dock into ChatSmithing when opened. Use /cs nativeopen if needed.", 1, 0.55, 0.25)
    else
        self:Print("Protected command not run: " .. tostring(text or ""), 1, 0.55, 0.25)
    end
    return true
end

function CS:RunBlizzardSlash(text)
    if not text or string.sub(text, 1, 1) ~= "/" then return false end
    if self:IsProtectedTargetSlash(text) then
        if self.frameDB and self.frameDB.nativeInputMode then return false end
        return self:HandProtectedSlashToBlizzard(text)
    end
    local edit = ChatFrameEditBox or (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox)
    if edit and ChatEdit_SendText then
        local oldText = edit.GetText and edit:GetText() or ""
        local hadFocus = edit.HasFocus and edit:HasFocus() or false
        edit:SetText(text)
        local ok = pcall(ChatEdit_SendText, edit, 1)
        if not ok then ok = pcall(ChatEdit_SendText, edit) end
        if edit.SetText then edit:SetText(oldText or "") end
        if not hadFocus and edit.ClearFocus then edit:ClearFocus() end
        if ok then return true end
    end

    -- Fallback parser for simple slash commands if ChatEdit_SendText is unavailable.
    local cmd, rest = string.match(text, "^/(%S+)%s*(.*)$")
    if not cmd then return false end
    local needle = "/" .. string.lower(cmd)
    for name, func in pairs(SlashCmdList or {}) do
        local i = 1
        while _G["SLASH_" .. name .. i] do
            if string.lower(_G["SLASH_" .. name .. i]) == needle then
                func(rest or "")
                return true
            end
            i = i + 1
        end
    end
    return false
end

function CS:SendInput(text)
    text = CS_Trim(text)
    if text == "" then return end
    self:RememberSentInput(text)
    local slashCmd = string.lower(tostring(text or ""))
    if slashCmd == "/clear" or slashCmd == "/cls" then
        self:ClearActiveTab()
        return
    end
    if string.sub(text, 1, 1) == "/" then
        if not self:RunBlizzardSlash(text) then
            self:Print("Unknown command or Blizzard slash parser unavailable: " .. tostring(text), 1, 0.75, 0.25)
        end
        return
    end
    local channel = self:NormalizeInputChannel(self.frameDB.inputChannel or "SAY")
    local whisperTarget = string.match(channel, "^WHISPER:(.+)$")
    if whisperTarget then
        SendChatMessage(text, "WHISPER", self.GetForgeInputLanguage and self:GetForgeInputLanguage(), whisperTarget)
        return
    end
    local channelId = string.match(channel, "^CHANNEL:(%d+)$")
    if channelId then
        SendChatMessage(text, "CHANNEL", self.GetForgeInputLanguage and self:GetForgeInputLanguage(), tonumber(channelId))
    else
        SendChatMessage(text, channel, self.GetForgeInputLanguage and self:GetForgeInputLanguage())
    end
end

local function CS_GetObjState(obj)
    if not obj then return nil end
    local state = {}
    if obj.IsShown then state.shown = obj:IsShown() end
    state.alpha = obj.GetAlpha and obj:GetAlpha() or nil
    if obj.IsMouseEnabled then state.mouse = obj:IsMouseEnabled() end
    return state
end

local function CS_SaveBlizzObjectState(obj)
    if not obj then return end
    CS._blizzObjectStates = CS._blizzObjectStates or {}
    if not CS._blizzObjectStates[obj] then
        CS._blizzObjectStates[obj] = CS_GetObjState(obj)
    end
end

local function CS_HideBlizzObject(obj, index, name)
    if not obj then return end
    CS_SaveBlizzObjectState(obj)
    -- Non-invasive hide: do not call Hide() on Blizzard chat/dock pieces.
    -- Some 3.3.5a clients rebuild dock/resizer state badly after hidden tabs/buttons.
    if obj.SetAlpha then obj:SetAlpha(0) end
    if obj.EnableMouse then obj:EnableMouse(false) end
end

local function CS_ShowBlizzObject(obj)
    if not obj then return end
    if obj.SetAlpha then obj:SetAlpha(1) end
    if obj.EnableMouse then obj:EnableMouse(true) end
    if obj.Show then obj:Show() end
end

local function CS_RestoreBlizzObject(obj)
    if not obj then return end
    local st = CS._blizzObjectStates and CS._blizzObjectStates[obj]
    if st and st.alpha ~= nil and obj.SetAlpha then obj:SetAlpha(st.alpha) elseif obj.SetAlpha then obj:SetAlpha(1) end
    if obj.EnableMouse then obj:EnableMouse(not st or st.mouse ~= false) end
    -- Preserve Blizzard's live shown/docked state; hide never changed it.
end

function CS:ForEachBlizzardChatObject(callback)
    local max = NUM_CHAT_WINDOWS or 7
    for i = 1, max do
        local names = {
            "ChatFrame" .. i,
            "ChatFrame" .. i .. "Tab",
            "ChatFrame" .. i .. "EditBox",
            "ChatFrame" .. i .. "ButtonFrame",
            "ChatFrame" .. i .. "ResizeButton",
            "ChatFrame" .. i .. "Background",
            "ChatFrame" .. i .. "ButtonFrameUpButton",
            "ChatFrame" .. i .. "ButtonFrameDownButton",
            "ChatFrame" .. i .. "ButtonFrameBottomButton",
            "ChatFrame" .. i .. "ButtonFrameMinimizeButton",
        }
        for _, name in ipairs(names) do callback(_G[name], i, name) end
    end
    local globals = {
        "ChatFrameMenuButton", "ChatFrameChannelButton", "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton",
        "FriendsMicroButton", "GeneralDockManager", "GeneralDockManagerScrollFrame", "GeneralDockManagerScrollFrameChild",
        "FCFDockOverflowButton", "FCFDockOverflowList", "FCFDockScrollFrame", "FCFDockScrollFrameChild",
        "ChatFrame1ButtonFrame", "ChatFrame2ButtonFrame",
    }
    for _, name in ipairs(globals) do callback(_G[name], nil, name) end
end

function CS:ReleaseBlizzardChatObject(obj)
    if not obj or not self._blizzObjectStates or not self._blizzObjectStates[obj] then return end
    local st = self._blizzObjectStates[obj]
    -- Release only suppression we still own; activation may already have set
    -- Blizzard's live input alpha after the output was hidden.
    if obj.SetAlpha and obj.GetAlpha and obj:GetAlpha() == 0 then obj:SetAlpha(st.alpha or 1) end
    if obj.EnableMouse then obj:EnableMouse(st.mouse ~= false) end
    self._blizzObjectStates[obj] = nil
end

function CS:ApplyBlizzardChatHiddenState()
    -- Do not call FCF_HideChatFrame here. It can alter Blizzard's dock/layout state and leave
    -- the default chat visually broken after restoration on 3.3.5a clients. We only suppress
    -- visibility/mouse state, then restore/show safely later.
    local edit = self.frameDB and self.frameDB.nativeInputMode and self:GetNativeEditBox()
    local parents = {}
    local parent = edit and edit:GetParent()
    while parent and parent ~= UIParent and not parents[parent] do
        parents[parent] = true
        parent = parent.GetParent and parent:GetParent()
    end
    self:ForEachBlizzardChatObject(function(obj, index, name)
        if obj and (obj == edit or parents[obj]) then
            -- Never Show/focus or overwrite live alpha on the borrowed editor.
            -- If a first attachment is deferred by combat, keep its native
            -- ancestors visible until the existing regen handler can detach it.
            self:ReleaseBlizzardChatObject(obj)
        else
            CS_HideBlizzObject(obj, index, name)
        end
    end)
end

function CS:StartBlizzardHideWatcher()
    if self.blizzHideWatcher then return end
    local f = CreateFrame("Frame")
    f.elapsed = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = (self.elapsed or 0) + (elapsed or 0)
        if self.elapsed < 0.25 then return end
        self.elapsed = 0
        if CS.frameDB and CS.frameDB.hideBlizzard then
            CS:ApplyBlizzardChatHiddenState()
        else
            self:Hide()
        end
    end)
    self.blizzHideWatcher = f
end

function CS:HideBlizzardChat()
    if not self.frameDB then return end
    self.frameDB.hideBlizzard = true
    if self.frameDB.nativeInputMode then self:ScheduleNativeEditBoxDock() end
    self:ApplyBlizzardChatHiddenState()
    self:StartBlizzardHideWatcher()
    if self.blizzHideWatcher then self.blizzHideWatcher:Show() end
    self:ApplyKeyCapture()
    self:RefreshControlCenter()
    self:Print("Blizzard chat hidden. Use /cs restoreblizz or /cs panicrestore.")
end

function CS:RepairBlizzardChat()
    -- Manual repair for layouts already damaged by older experimental hide builds.
    -- Only touch ChatFrame1. Combat Log / docked static windows like ChatFrame2
    -- can throw errors when SetUserPlaced/resizing is forced.
    local frame = ChatFrame1
    if frame then
        if frame.ClearAllPoints then frame:ClearAllPoints() end
        if frame.SetPoint then frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 32, 84) end
        if frame.SetWidth then frame:SetWidth(470) end
        if frame.SetHeight then frame:SetHeight(180) end
        if frame.SetAlpha then frame:SetAlpha(1) end
        if frame.EnableMouse then frame:EnableMouse(true) end
        if frame.SetUserPlaced then pcall(frame.SetUserPlaced, frame, true) end
        if frame.Show then frame:Show() end
        if FCF_SavePositionAndDimensions then pcall(FCF_SavePositionAndDimensions, frame) end
    end
    CS_ShowBlizzObject(ChatFrame1Tab)
    CS_ShowBlizzObject(ChatFrame1ButtonFrame)
    CS_ShowBlizzObject(ChatFrame1ResizeButton)
    CS_ShowBlizzObject(ChatFrame1EditBox)
    local bg = _G["ChatFrame1Background"]
    if bg and bg.SetAlpha then bg:SetAlpha(0.35) end
    self:Print("Blizzard chat repair applied to ChatFrame1. /reload if Blizzard still keeps an old dock state.")
end

function CS:RestoreBlizzardChat()
    if self.frameDB then self.frameDB.hideBlizzard = false end
    if self.blizzHideWatcher then self.blizzHideWatcher:Hide() end
    self:ForEachBlizzardChatObject(function(obj, index)
        if obj and self._blizzObjectStates and self._blizzObjectStates[obj] then
            CS_RestoreBlizzObject(obj)
        end
    end)
    self._blizzObjectStates = nil
    self:ApplyKeyCapture()
    self:RefreshControlCenter()
    self:Print("Blizzard chat restored. /reload if Blizzard needs to rebuild its dock layout.")
end

function CS:PanicRestore()
    if self.mainWindow then self.mainWindow:Show() end
    self:RestoreBlizzardChat()
    self:Print("panic restore complete.")
end

function CS:PrintHelp()
    self:Print("/cs config, status, show, hide, clear")
    self:Print("/cs lock, unlock, reset")
    self:Print("/cs header full|compact|hidden")
    self:Print("/cs title on|off, /cs titleauto on|off, /cs titlesense low|normal|high")
    self:Print("/cs align left|center|right")
    self:Print("/cs theme blizzard|darkglass|darkwhite|hightech|amber")
    self:Print("/cs priority cs|blizzard|auto, /cs nativeinput on|off, /cs nativeopen")
    self:Print("/cs channel say|guild|party|raid|yell|1..n")
    self:Print("/cs timestamp seconds|minutes|off")
    self:Print("/cs colors prat|full|plain")
    self:Print("/cs namebrackets on|off")
    self:Print("/cs bracketcolor neutral|class")
    self:Print("/cs bracketstyle square|angle|paren|curly|none")
    self:Print("/cs channellabels on|off")
    self:Print("/cs labelmode full|short|number")
    self:Print("/cs labelpreset compact|minimal|reset")
    self:Print("/cs labelset guild G, /cs labelclear guild")
    self:Print("/cs whisperformat on|off")
    self:Print("/cs sent, transcript, search, headerbutton friends left|right|dockleft|dockright")
    self:Print("/cs emotebuttons both|single, emoteshortcuts top|bottom")
    self:Print("/cs emotecloseworld on|off - close custom emote menu by clicking the world")
    self:Print("/cs searchoutside on|off - show the Find panel outside or inside the frame")
    self:Print("/cs stash - open the filter stash viewer")
    self:Print("/cs stash clear - clear stashed filter hits")
    self:Print("/cs configbutton family|cog|spanner|faders|switches|dial|sliders|nodes|bars|bracket|cross|dots|prat|quill|glass|orbit|text")
    self:Print("/cs hideblizz, restoreblizz, panicrestore, blizzrepair")
    self:Print("/cs colordebug on|off|last|clear, /cs colorlast")
    self:Print("/cs renderprobe on|off - final Blizzard/Prat fontstring color probe")
    self:Print("/cs linktooltip on|off - item/spell/quest hover previews")
    self:Print("/cs urls on|off - clickable web links with a copy window")
    self:Print("/cs search text, /cs find text, /cs search next|prev|clear")
    self:Print("/cs watch add word, remove word, list, clear, sound on|off")
end

function CS:HandleSlash(msg)
    msg = CS_Trim(msg or "")
    local cmd, rest = string.match(msg, "^(%S+)%s*(.*)$")
    cmd = string.lower(cmd or "")
    rest = rest or ""

    if cmd == "" or cmd == "help" then self:PrintHelp(); if self.mainWindow then self.mainWindow:Show() end; return end
    if cmd == "config" or cmd == "options" or cmd == "control" then self:ShowControlCenter(); if self.mainWindow then self.mainWindow:Show() end; return end
    if cmd == "status" then
        self:Print("loaded=" .. tostring(self.loaded) .. " initialized=" .. tostring(self.initialized) .. " version=" .. tostring(self.version))
        if self.mainWindow then self:Print("main window exists. shown=" .. tostring(self.mainWindow:IsShown())) else self:Print("main window missing.", 1, 0.3, 0.3) end
        return
    end
    if cmd == "colordebug" or cmd == "colourdebug" then
        local arg, extra = string.match(rest or "", "^(%S+)%s*(.*)$")
        arg = string.lower(CS_Trim(arg or ""))
        if arg == "on" or arg == "true" or arg == "1" or arg == "yes" then
            self.frameDB.colorDebug = true
            self:DiagnosticPrint("color debug enabled. Use /cs colordebug last after reproducing a line.")
        elseif arg == "off" or arg == "false" or arg == "0" or arg == "no" then
            self.frameDB.colorDebug = false
            self:DiagnosticPrint("color debug disabled.")
        elseif arg == "clear" then
            self.colorDebugLog = {}
            self:DiagnosticPrint("color debug log cleared.")
        elseif arg == "last" or arg == "show" or arg == "" then
            self:PrintColorDebug(tonumber(extra) or 10)
        else
            self:DiagnosticPrint("color debug usage: /cs colordebug on|off|last|clear")
        end
        return
    end
    if cmd == "colorlast" or cmd == "colourlast" then self:PrintLastMessageRecord(rest); return end
    if cmd == "renderprobe" then
        local arg = string.lower(CS_Trim(rest or ""))
        if arg == "off" or arg == "0" or arg == "false" or arg == "no" then
            self.frameDB.renderedColorProbe = false
            self:DiagnosticPrint("rendered color probe disabled.")
        else
            self.frameDB.renderedColorProbe = true
            self:DiagnosticPrint("rendered color probe enabled.")
        end
        return
    end
    if cmd == "urls" or cmd == "url" or cmd == "clickablelinks" then
        local arg = string.lower(CS_Trim(rest or ""))
        if arg == "off" or arg == "0" or arg == "false" then self:SetClickableURLs(false)
        elseif arg == "on" or arg == "1" or arg == "true" then self:SetClickableURLs(true)
        else self:SetClickableURLs(self.frameDB.clickableURLs == false) end
        return
    end
    if cmd == "linktooltip" or cmd == "linktooltips" or cmd == "itemtooltip" or cmd == "itemtooltips" or cmd == "hoverlinks" then
        local arg = string.lower(CS_Trim(rest or ""))
        if arg == "off" or arg == "0" or arg == "false" or arg == "no" or arg == "disable" then
            self:SetHyperlinkTooltip(false)
        elseif arg == "on" or arg == "1" or arg == "true" or arg == "yes" or arg == "enable" then
            self:SetHyperlinkTooltip(true)
        else
            self:SetHyperlinkTooltip(not (self.frameDB and self.frameDB.hyperlinkTooltip ~= false))
        end
        return
    end
    if cmd == "search" or cmd == "find" then
        local arg = CS_Trim(rest or "")
        local lower = string.lower(arg)
        if lower == "clear" or lower == "off" or lower == "reset" then
            self:ClearSearch()
        elseif lower == "next" then
            self:SearchNext(1)
        elseif lower == "prev" or lower == "previous" then
            self:SearchNext(-1)
        elseif arg ~= "" then
            self:ShowSearchPanel(self.mainWindow and self.mainWindow.searchButton or UIParent)
            self:SetSearchQuery(arg)
        else
            self:ShowSearchPanel(self.mainWindow and self.mainWindow.searchButton or UIParent)
        end
        return
    end
    if cmd == "watch" or cmd == "filter" or cmd == "filters" then self:HandleWatchCommand(rest); return end
    if cmd == "show" then if self.mainWindow then self.mainWindow:Show(); self.frameDB.shown = true end; return end
    if cmd == "hide" then if self.mainWindow then self.mainWindow:Hide(); self.frameDB.shown = false end; return end
    if cmd == "clear" then self:ClearActiveTab(); return end
    if cmd == "reset" then self:ResetWindow(); if self.mainWindow then self.mainWindow:Show() end; self:Print("window reset."); return end
    if cmd == "lock" then if self.frameDB then self.frameDB.locked = true; self:LayoutMainWindow(); self:Print("window locked.") end; return end
    if cmd == "unlock" then if self.frameDB then self.frameDB.locked = false; self:LayoutMainWindow(); self:Print("window unlocked.") end; return end
    if cmd == "header" then self:SetHeaderMode(rest); self:RefreshControlCenter(); return end
    if cmd == "title" or cmd == "headertitle" then rest = string.lower(CS_Trim(rest or "")); self:SetHeaderTitleShown(not (rest == "off" or rest == "hide" or rest == "hidden" or rest == "false" or rest == "0")); return end
    if cmd == "titleauto" or cmd == "autotitle" or cmd == "titleautohide" then rest = string.lower(CS_Trim(rest or "")); self:SetHeaderTitleAutoHide(not (rest == "off" or rest == "false" or rest == "0")); return end
    if cmd == "titlesense" or cmd == "titlewidth" then rest = string.lower(CS_Trim(rest or "")); local n = tonumber(rest); if rest == "low" then n = 420 elseif rest == "normal" or rest == "" then n = 520 elseif rest == "high" then n = 620 end; if n then self.frameDB.titleMinWidth = CS_Clamp(n, 340, 900); self:LayoutMainWindow(); self:RefreshControlCenter(); self:Print("title auto-hide width: " .. tostring(self.frameDB.titleMinWidth)) end; return end
    if cmd == "align" or cmd == "justify" then self:SetMessageAlign(rest); self:RefreshControlCenter(); return end
    if cmd == "theme" then self:SetTheme(rest); return end
    if cmd == "mirror" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetBlizzardMirror(rest == "on" or rest == "true" or rest == "1" or rest == "yes")
        return
    end
    if cmd == "priority" or cmd == "inputpriority" then self:SetInputPriority(rest); return end
    if cmd == "nativeopen" or cmd == "blizzopen" then self:OpenNativeInput(rest or ""); return end
    if cmd == "nativeinput" or cmd == "blizzinput" then rest = string.lower(CS_Trim(rest or "")); self:SetNativeInputMode(rest == "on" or rest == "true" or rest == "1" or rest == "yes" or rest == "native"); return end
    if cmd == "headerbutton" or cmd == "headermove" then local key, dir = string.match(rest or "", "^(%S+)%s+(%S+)$"); self:MoveHeaderButton(key or "", dir or "left"); return end
    if cmd == "headerorder" then rest = string.lower(CS_Trim(rest or "")); if rest == "reset" or rest == "default" or rest == "" then self:ResetHeaderButtonOrder() end; return end
    if cmd == "channel" or cmd == "chan" then self:SetInputChannel(rest); return end
    if cmd == "channelselector" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetChannelSelectorShown(rest ~= "off" and rest ~= "false" and rest ~= "0" and rest ~= "no")
        return
    end
    if cmd == "chantooltip" or cmd == "channeltooltip" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetChannelTooltip(rest ~= "off" and rest ~= "false" and rest ~= "0" and rest ~= "no")
        return
    end
    if cmd == "channelmenu" or cmd == "chanmenu" or cmd == "menudir" then self:SetChannelMenuDirection(rest); return end
    if cmd == "timestamp" or cmd == "timestamps" or cmd == "time" then self:SetTimestampMode(rest); return end
    if cmd == "colors" or cmd == "colour" or cmd == "colours" or cmd == "colormode" then self:SetColorMode(rest); return end
    if cmd == "tabs" then
        rest = string.lower(CS_Trim(rest or ""))
        if rest == "reset" then self:ResetTabsToDefault(); return end
        self:ShowControlCenter(); self:SetControlPage("tabs"); return
    end
    if cmd == "tabcreate" or cmd == "newtab" or cmd == "createtab" then self:CreateCustomTab(rest); return end
    if cmd == "tabdrag" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetTabDragLocked(rest == "lock" or rest == "locked" or rest == "on" or rest == "true")
        return
    end
    if cmd == "namecolors" or cmd == "namecolor" then
        rest = string.lower(CS_Trim(rest or ""))
        self.frameDB.nameColorMode = (rest == "white" or rest == "off") and "white" or "class"
        self:Print("name colors: " .. self.frameDB.nameColorMode); return
    end
    if cmd == "format" or cmd == "formatting" then self:ShowControlCenter(); self:SetControlPage("formatting"); return end
    if cmd == "channellabels" or cmd == "labelbrackets" or cmd == "channelbrackets" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetChannelLabels(not (rest == "off" or rest == "false" or rest == "0" or rest == "plain"))
        return
    end
    if cmd == "bracketcolor" or cmd == "bracketcolour" then
        self:SetPlayerBracketColor(rest)
        return
    end
    if cmd == "bracketstyle" or cmd == "bracketsstyle" then
        self:SetBracketStyle(rest)
        return
    end
    if cmd == "labelmode" or cmd == "channellabelmode" or cmd == "labelnames" then
        self:SetChannelNameMode(rest)
        return
    end
    if cmd == "labelpreset" or cmd == "labelspreset" then
        self:ApplyChannelLabelPreset(rest)
        return
    end
    if cmd == "labelreset" or cmd == "labelsreset" then
        self:ResetChannelLabelOverrides()
        return
    end
    if cmd == "labelclear" or cmd == "labeldefault" then
        self:SetChannelLabelOverride(rest, "")
        return
    end
    if cmd == "labelset" or cmd == "setlabel" then
        local key, value = string.match(rest or "", "^(%S+)%s+(.+)$")
        self:SetChannelLabelOverride(key or "", value or "")
        return
    end
    if cmd == "whisperformat" or cmd == "whisperfmt" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetWhisperPratFormat(rest == "on" or rest == "true" or rest == "prat" or rest == "1" or rest == "yes")
        return
    end
    if cmd == "namebrackets" or cmd == "playerbrackets" or cmd == "brackets" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetPlayerBrackets(not (rest == "off" or rest == "false" or rest == "0" or rest == "plain"))
        return
    end
    if cmd == "sent" or cmd == "history" then self:ShowSentHistoryMenu(self.mainWindow and self.mainWindow.historyButton or UIParent); return end
    if cmd == "sentcount" then self.frameDB.sentHistoryCount = CS_Clamp(tonumber(rest) or 10, 1, 30); self:Print("sent history count: " .. tostring(self.frameDB.sentHistoryCount)); return end
    if cmd == "senthistory" then rest = string.lower(CS_Trim(rest or "")); self.frameDB.sentHistoryEnabled = rest ~= "off" and rest ~= "false"; self:RefreshControlCenter(); self:LayoutMainWindow(); self:Print(self.frameDB.sentHistoryEnabled and "sent history enabled." or "sent history disabled."); return end
    if cmd == "searchoutside" or cmd == "searchdetach" or cmd == "searchpanel" then
        rest = string.lower(CS_Trim(rest or ""))
        if rest == "outside" or rest == "out" or rest == "on" or rest == "true" then self.frameDB.searchPanelDetached = true
        elseif rest == "inside" or rest == "in" or rest == "off" or rest == "false" then self.frameDB.searchPanelDetached = false
        else self.frameDB.searchPanelDetached = not self.frameDB.searchPanelDetached end
        self:RefreshControlCenter(); self:Print("search panel: " .. (self.frameDB.searchPanelDetached and "outside frame" or "inside frame")); return
    end
    if cmd == "stash" then
        rest = string.lower(CS_Trim(rest or ""))
        if rest == "clear" or rest == "reset" then self:ClearStashEntries(); self:RefreshControlCenter(); self:Print("stash cleared.") else self:ShowStashViewer() end
        return
    end
    if cmd == "transcript" or cmd == "textgrab" or cmd == "grab" then if rest and CS_Trim(rest) ~= "" then rest = string.lower(CS_Trim(rest)); self.frameDB.transcriptEnabled = rest ~= "off" and rest ~= "false"; self:LayoutMainWindow(); self:Print(self.frameDB.transcriptEnabled and "transcript enabled." or "transcript disabled.") else self:ShowTranscriptViewer() end; return end
    if cmd == "emotebuttons" or cmd == "emoterail" then rest = string.lower(CS_Trim(rest or "")); if rest ~= "single" then rest = "both" end; self.frameDB.emoteRailMode = rest; self:LayoutMainWindow(); self:Print("emote rail buttons: " .. rest); return end
    if cmd == "emoteshortcuts" or cmd == "shortcutpos" then rest = string.lower(CS_Trim(rest or "")); self.frameDB.emoteShortcutsTop = (rest == "top" or rest == "up" or rest == "first" or rest == "on"); if self.customEmoteMenu then self.customEmoteMenu:Hide(); self.customEmoteMenu = nil end; self:Print(self.frameDB.emoteShortcutsTop and "emote shortcuts: top" or "emote shortcuts: bottom"); return end
    if cmd == "emotecloseworld" or cmd == "emoteworldclose" or cmd == "worldcloseemote" then
        local arg = string.lower(CS_Trim(rest or ""))
        if arg == "on" or arg == "true" or arg == "1" or arg == "yes" or arg == "enable" then self:SetEmoteCloseOnWorldClick(true)
        elseif arg == "off" or arg == "false" or arg == "0" or arg == "no" or arg == "disable" then self:SetEmoteCloseOnWorldClick(false)
        else self:SetEmoteCloseOnWorldClick(not (self.frameDB and self.frameDB.emoteCloseOnWorldClick)) end
        return
    end
    if cmd == "inputborder" or cmd == "editborder" then rest = string.lower(CS_Trim(rest or "")); self.frameDB.editBoxChannelBorder = not (rest == "off" or rest == "theme" or rest == "false"); self:UpdateChannelButton(); self:LayoutMainWindow(); self:Print(self.frameDB.editBoxChannelBorder and "editbox border follows input channel." or "editbox border follows theme."); return end
    if cmd == "blizzemote" or cmd == "defaultemote" then self:OpenDefaultBlizzardChatMenu(); return end
    if cmd == "configbutton" or cmd == "cfgbutton" then self:SetConfigButtonStyle(rest); return end
    if cmd == "dedupe" or cmd == "mirrorfilter" or cmd == "mirrordupes" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetMirrorDedupe(rest ~= "off" and rest ~= "false" and rest ~= "0" and rest ~= "no")
        return
    end
    if cmd == "tabalpha" then
        local which, val = string.match(rest or "", "^(%S+)%s+(%S+)$")
        self:SetTabAlpha(which, tonumber(val))
        return
    end
    if cmd == "scrollrail" or cmd == "rail" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetScrollRailShown(rest ~= "off" and rest ~= "false" and rest ~= "0" and rest ~= "no")
        return
    end
    if cmd == "resizehandle" or cmd == "handle" then self:SetResizeHandleStyle(rest); return end
    if cmd == "friends" or cmd == "friend" or cmd == "friendbutton" then
        rest = string.lower(CS_Trim(rest or ""))
        if rest == "hide" or rest == "off" then self:SetFriendButtonShown(false); return end
        if rest == "show" or rest == "on" then self:SetFriendButtonShown(true); return end
        if rest == "reset" or rest == "default" then self:ResetSystemButtons(); return end
        if rest == "friends" or rest == "count" or rest == "legacy" or rest == "short" or rest == "f" or rest == "colon" or rest == "shortcolon" then self:SetFriendButtonMode(rest); return end
        self:Print("/cs friends short|friends|count|legacy|hide|show|reset")
        return
    end
    if cmd == "offscreen" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetOffscreenAllowed(rest == "on" or rest == "true" or rest == "1" or rest == "yes")
        return
    end
    if cmd == "clamp" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetOffscreenAllowed(not (rest == "on" or rest == "true" or rest == "1" or rest == "yes"))
        return
    end
    if cmd == "enter" or cmd == "captureenter" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetEnterCapture(rest ~= "off" and rest ~= "false" and rest ~= "0" and rest ~= "no")
        return
    end
    if cmd == "slashkey" or cmd == "slashcapture" then
        rest = string.lower(CS_Trim(rest or ""))
        self:SetSlashCapture(rest ~= "off" and rest ~= "false" and rest ~= "0" and rest ~= "no")
        return
    end
    if cmd == "hideblizz" or cmd == "hideblizzard" then self:HideBlizzardChat(); return end
    if cmd == "restoreblizz" or cmd == "restoreblizzard" then self:RestoreBlizzardChat(); return end
    if cmd == "blizzrepair" or cmd == "repairblizz" then self:RepairBlizzardChat(); return end
    if cmd == "panicrestore" or cmd == "panic" then self:PanicRestore(); return end
    self:PrintHelp()
end

function CS:RegisterSlash()
    if self.slashRegistered then return end
    SLASH_CHATSMITHING1 = "/chatsmithing"
    SLASH_CHATSMITHING2 = "/cs"
    SLASH_CHATSMITHING3 = "/csmith"
    SLASH_CHATSMITHING4 = "/chatsmith"
    SlashCmdList["CHATSMITHING"] = function(msg)
        if not CS.initialized then CS:Initialize() end
        CS:HandleSlash(msg)
    end
    local clearTaken = false
    for key, value in pairs(_G) do
        if type(key) == "string" and string.find(key, "^SLASH_") and type(value) == "string" and string.lower(value) == "/clear" then clearTaken = true; break end
    end
    if not clearTaken then
        SLASH_CHATSMITHINGCLEAR1 = "/clear"
        SlashCmdList["CHATSMITHINGCLEAR"] = function(msg)
            if not CS.initialized then CS:Initialize() end
            CS:ClearActiveTab()
        end
    end
    self.slashRegistered = true
end

function CS:RegisterEvents()
    if self.chatEventFrame then return end
    local f = CreateFrame("Frame")
    self.chatEventFrame = f
    for _, event in ipairs(self.chatEvents) do
        pcall(f.RegisterEvent, f, event)
    end
    f:RegisterEvent("FRIENDLIST_UPDATE")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("GUILD_ROSTER_UPDATE")
    f:RegisterEvent("PARTY_MEMBERS_CHANGED")
    f:RegisterEvent("RAID_ROSTER_UPDATE")
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    f:RegisterEvent("PLAYER_FOCUS_CHANGED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:SetScript("OnEvent", function(self, event, ...)
        if event == "PLAYER_REGEN_ENABLED" then
            CS:ApplyKeyCapture()
            if CS._nativeParentPending or CS._nativeRestorePending then CS:UpdateNativeInputMode() end
            return
        end
        if event == "FRIENDLIST_UPDATE" then CS:UpdateFriendButton(); return end
        if event == "GUILD_ROSTER_UPDATE" or event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" or event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" then CS.classCacheDirty = true; return end
        if event == "PLAYER_ENTERING_WORLD" then
            if CS.frameDB and CS.frameDB.hideBlizzard then CS:HideBlizzardChat() end
            CS:RegisterChatFrameMirrors()
            CS:ApplyKeyCapture()
            CS:UpdateFriendButton()
            return
        end
        local message, author, language, channelString, target, flags, zoneChannelID, channelIndex, channelBaseName, unused, lineID, guid = ...
        if CS.EvaluateWorkflowPolicy and CS:EvaluateWorkflowPolicy(event,message,author,language,flags,lineID) then return end
        if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then
            if author and author ~= "" then CS.lastWhisperTarget = author end
        end
        if event == "UI_ERROR_MESSAGE" then
            message = tostring(message or "")
            author = ""
            channelString = ""
        end
        if event == "CHAT_MSG_ACHIEVEMENT" or event == "CHAT_MSG_GUILD_ACHIEVEMENT" then
            message = CS_FixAchievementFormat(message, author, language, channelString, target, flags, zoneChannelID, channelIndex, channelBaseName, unused, lineID, guid)
            if CS_IsRawAchievementFormatLine(message) then return end
        end
        local args = {...}
        local meta = {clientArgs=args,language=language}
        CS:QueueClientChatEvent(event,message,author,channelString,flags,guid,meta)
    end)
end

function CS:Initialize()
    if self.initialized then return end
    self:InitDatabase()
    self:InstallSentHistoryHooks()
    self:InstallChatLinkBridge()
    self:InstallWorldClickEmoteCloseHook()
    self:RegisterChatFrameMirrors()
    self:InitTabConfig()
    for _, tab in ipairs(self.tabs) do
        self.messages[tab.id] = self.messages[tab.id] or {}
        self.unread[tab.id] = self.unread[tab.id] or 0
    end
    if GuildRoster then pcall(GuildRoster) end
    self:CreateMainWindow()
    self:InstallChatHyperlinkEscapeHooks()
    self:ApplyKeyCapture()
    self:UpdateFriendButton()
    self:RegisterEvents()
    self.initialized = true
    self.loaded = true
    if self.frameDB and self.frameDB.hideBlizzard then self:HideBlizzardChat() end
    if self.db.tabs.system then self:AddLine("system", "|cff66ccffChatSmithing loaded.|r Use |cffffff00/cs config|r or |cffffff00/cs status|r.") end
    if self.db.tabs.general then self:AddLine("general", "|cff66ccffChatSmithing loaded.|r Use |cffffff00/cs config|r or |cffffff00/cs status|r.") end
    self:FlushEarlyMirrorLines()
    self:RefreshMessages()
    CS_Print("loaded. Use /cs status.")
end

CS:RegisterSlash()
CS:RegisterChatFrameMirrors()

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, addonName)
    if event == "ADDON_LOADED" and addonName == "ChatSmithing" then
        CS.loaded = true
    end
    if event == "PLAYER_LOGIN" then
        CS:Initialize()
        self:UnregisterEvent("PLAYER_LOGIN")
    end
end)
