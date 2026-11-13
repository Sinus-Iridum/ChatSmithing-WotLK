local CS, F = ChatSmithing, ChatSmithing.Forge

function CS:ForgeTimestamp()
    if not self.forge then return nil end
    if self.frameDB.timestampMode == "off" then return "" end
    local o = self.forge.formats
    local pattern = o.customTimestamp and tostring(o.timestamp or "%H:%M:%S"):sub(1, 80) or (self.frameDB.timestampMode == "minutes" and "%H:%M" or "%H:%M:%S")
    local ok, stamp = pcall(date, pattern)
    if not ok then stamp = date("%H:%M:%S") end
    stamp = tostring(stamp):gsub("|", "")
    if o.timestampBrackets then stamp = "[" .. stamp .. "]" end
    return "|cff" .. F.Hex(o.timestampColor, "888888") .. stamp .. "|r" .. (o.timestampSpace and " " or "")
end

function CS:ForgeChatColor(event, channel)
    if not self.forge then return end
    local colors = self.forge.formats
    local key = tostring(event or ""):gsub("^CHAT_MSG_", "")
    local hex
    if event == "CHAT_MSG_CHANNEL" then
        local name = F.Lower(tostring(channel or ""):gsub("^%d+%.%s*", ""))
        hex = colors.channelColors[name]
    end
    hex = hex or colors.messageColors[key] or colors.messageColors[event]
    if hex and tostring(hex):match("^#?%x%x%x%x%x%x$") then return "|cff" .. F.Hex(hex) end
end

function CS:ForgePlayerDisplay(name, shown, nameColor, preview)
    if not self.forge then return shown end
    local o = preview and preview.names or self.forge.names
    if o.realm == "hide" then shown = shown:gsub("%-.+$", "") end
    if o.realm == "short" then shown = shown:gsub("%-(.+)$", function(realm) return "-" .. realm:sub(1, 3) end) end
    local alt = preview and preview.main or o.altNames[F.Lower(name)] or o.altNames[F.Lower(name:gsub("%-.+$", ""))]
    if o.showAlt and alt and alt ~= "" then shown = shown .. " (" .. alt:gsub("|", "") .. ")" end
    local info = preview and preview.info or self.forgePlayerInfo and self.forgePlayerInfo[F.Lower(name:gsub("%-.+$", ""))]
    if info then
        if o.showLevel and info.level and info.level > 0 then
            local level=tostring(info.level)
            if o.levelColor=="difficulty" and GetQuestDifficultyColor then local c=GetQuestDifficultyColor(info.level); if c then level="|cff"..string.format("%02x%02x%02x",c.r*255,c.g*255,c.b*255)..level.."|r" end end
            shown = level .. ":" .. tostring(nameColor or "") .. shown
        end
        if o.raidIcons and info.icon then shown="|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_"..info.icon..":12|t "..shown end
        if o.showGroup and info.group then shown = shown .. " / " .. tostring(info.group) end
    end
    return shown
end

function CS:RefreshForgePlayerInfo()
    if not self.forge.names.showLevel and not self.forge.names.showGroup and not self.forge.names.raidIcons and not self.forge.names.completion then return end
    local info = {}; self.forgePlayerInfo = info
    local function unit(id, group)
        if UnitExists and UnitExists(id) then
            local name = UnitName(id)
            if name then info[F.Lower(name)] = {name=name,level = UnitLevel and UnitLevel(id), group = group,icon=GetRaidTargetIndex and GetRaidTargetIndex(id)} end
        end
    end
    unit("player"); unit("target"); unit("focus")
    for i = 1, 4 do unit("party" .. i) end
    if GetNumRaidMembers and GetRaidRosterInfo then
        for i = 1, GetNumRaidMembers() do
            local name, rank, group, level = GetRaidRosterInfo(i)
            if name then info[F.Lower(name:gsub("%-.+$", ""))] = {name=name,level = level, group = group,icon=GetRaidTargetIndex and GetRaidTargetIndex("raid"..i)} end
        end
    end
    if GetNumGuildMembers and GetGuildRosterInfo then
        for i = 1, GetNumGuildMembers() do
            local name, rank, rankIndex, level = GetGuildRosterInfo(i)
            if name then local key = F.Lower(name:gsub("%-.+$", "")); info[key] = info[key] or {name=name,level = level} end
        end
    end
end

local shape = CS.EnsureFilterShape
function CS:EnsureFilterShape(rule)
    if type(rule) ~= "table" then return end
    local mode = rule.matchMode; shape(self, rule)
    if mode == "pattern" or mode == "word" then rule.matchMode = mode end
    if rule.direction ~= "inbound" and rule.direction ~= "outbound" and rule.direction ~= "both" then rule.direction = "inbound" end
    return rule
end

function CS:FilterMatchesText(rule, text, record)
    if not rule or rule.enabled == false then return false end
    local direction = record and record.direction or "inbound"
    if rule.direction and rule.direction ~= "both" and rule.direction ~= direction then return false end
    if not self:FilterAllowsRecord(rule, record) then return false end
    if rule.author and rule.author ~= "" and not F.Lower(record and record.author or ""):find(F.Lower(rule.author), 1, true) then return false end
    if rule.channel and rule.channel ~= "" and not F.Lower(record and record.channelString or ""):find(F.Lower(rule.channel), 1, true) then return false end
    local needle = F.Trim(rule.match or rule.text); if needle == "" then return false end
    local hay = tostring(text or "")
    if rule.matchBody and record then hay = self:GetFilterMessageBody(record) end
    if not rule.caseSensitive then needle = F.Lower(needle); hay = F.Lower(hay) end
    local mode = rule.matchMode or "contains"
    if mode == "exact" then return hay == needle end
    if mode == "starts" then return hay:sub(1, #needle) == needle end
    if mode == "ends" then return #hay >= #needle and hay:sub(-#needle) == needle end
    if mode == "pattern" then
        -- Limit expensive repetition; malformed patterns never escape into the event handler.
        if #needle > 160 or select(2, needle:gsub("[%*%+%-]", "")) > 6 then return false end
        local ok, at = pcall(string.find, hay:sub(1, 4000), needle)
        rule.patternError = not ok and tostring(at) or nil
        return ok and at ~= nil
    end
    if mode == "word" then
        local start = 1
        while true do
            local a, b = hay:find(needle, start, true); if not a then return false end
            if (a == 1 or not hay:sub(a - 1, a - 1):match("[%w\128-\255_]")) and (b == #hay or not hay:sub(b + 1, b + 1):match("[%w\128-\255_]")) then return true end
            start = b + 1
        end
    end
    return hay:find(needle, 1, true) ~= nil
end

function CS:RewriteFilterText(rule, text)
    local replacement = tostring(rule.replacement or "")
    local needle = tostring(rule.match or rule.text or "")
    if needle == "" or #replacement > 2000 then return text end
    return F.MapPlain(text, function(run)
        if rule.matchMode == "pattern" then
            local ok, result = pcall(string.gsub, run, needle, replacement)
            return ok and result or run
        end
        local out, pos = {}, 1; local hay = rule.caseSensitive and run or F.Lower(run)
        local find = rule.caseSensitive and needle or F.Lower(needle)
        while true do
            local a, b = hay:find(find, pos, true)
            if not a then out[#out + 1] = run:sub(pos); break end
            out[#out + 1] = run:sub(pos, a - 1); out[#out + 1] = replacement; pos = b + 1
        end
        return table.concat(out)
    end)
end

local inbound = CS.ApplyInboundFiltersToRecord
function CS:ForgeReapplyRewrites(record)
    if self.frameDB.watchFiltersEnabled == false or not record.filterMatches then return end
    local text=self:GetFilterPlainText(record)
    for _,rule in ipairs(self:GetWatchFilters()) do
        if rule.actions and rule.actions.rewrite and self:FilterMatchesText(rule,text,record) then
            record.text=self:RewriteFilterText(rule,record.text); record.rewritten=true
        end
    end
end
function CS:ApplyInboundFiltersToRecord(record)
    inbound(self, record)
    if not self.forge or self.frameDB.watchFiltersEnabled == false then return end
    local text = self:GetFilterPlainText(record)
    for _, rule in ipairs(self:GetWatchFilters()) do
        if self:FilterMatchesText(rule, text, record) then
            if rule.actions.rewrite then record.text = self:RewriteFilterText(rule, record.text); record.rewritten = true end
            if rule.actions.popup then self:ShowForgeNotification(F.Plain(record.text), "filter") end
        end
    end
end

local capturedBody=CS.ApplyCapturedBodyMarkup
function CS:ApplyCapturedBodyMarkup(record,...)
    local changed=capturedBody(self,record,...)
    if changed and self.forge then
        self:ForgeReapplyRewrites(record)
        if record._filteredCopy then record._filteredCopy.text=record.text end
    end
    return changed
end

function CS:ApplyOutboundFilters(text, kind, target)
    if self.frameDB.watchFiltersEnabled == false then return text end
    local record = {direction = "outbound", event = "CHAT_MSG_" .. kind, rawText = text, text = text,
        author = UnitName and UnitName("player") or "", channelString = tostring(target or kind)}
    for _, rule in ipairs(self:GetWatchFilters()) do
        self:EnsureFilterShape(rule)
        if self:FilterMatchesText(rule, F.Plain(text), record) then
            self:RememberFilterHit(rule, record, text)
            if rule.actions.block then return nil, "Message blocked by filter: " .. tostring(rule.name) end
            if rule.actions.rewrite then text = self:RewriteFilterText(rule, text) end
            if rule.actions.saveToStash then record.text = text; self:AddRecordToStash(record) end
        end
    end
    return text
end

function CS:GetSmartGroupChannel()
    local inside, kind
    if IsInInstance then inside, kind = IsInInstance() end
    if inside and (kind == "pvp" or kind == "arena") then return "BATTLEGROUND" end
    if GetNumRaidMembers and GetNumRaidMembers() > 0 then return "RAID" end
    if GetNumPartyMembers and GetNumPartyMembers() > 0 then return "PARTY" end
    return "SAY"
end

function CS:ExpandForgeInput(text)
    local o = self.forge.input
    if o.aliasesEnabled then
        local visited = {}
        for i = 1, 6 do
            local command, rest = text:match("^/([^%s]+)%s*(.*)$")
            local alias = command and o.aliases[F.Lower(command)]
            if not alias then break end
            if visited[command] then return nil, "Alias cycle detected" end
            visited[command] = true
            local args = {}; for word in rest:gmatch("%S+") do args[#args + 1] = word end
            text = tostring(alias):gsub("%$%*", function() return rest end):gsub("%$(%d)", function(n) return args[tonumber(n)] or "" end)
            if not tostring(alias):find("$", 1, true) and rest ~= "" then text = text .. " " .. rest end
            if #text > 10000 then return nil, "Alias expansion is too long" end
            if i == 6 then return nil, "Alias nesting is too deep" end
        end
    end
    return text
end

function CS:ExpandSubstitutions(text)
    if not self.forge.input.substitutions then return text end
    local tokens = {player = UnitName and UnitName("player") or "", target = UnitName and UnitName("target") or "",
        focus = UnitName and UnitName("focus") or "", level = UnitLevel and tostring(UnitLevel("player")) or "",
        zone = GetRealZoneText and GetRealZoneText() or "", subzone = GetSubZoneText and GetSubZoneText() or ""}
    text = F.MapPlain(text, function(run) return run:gsub("%$([%a]+)", function(key) return tokens[key] or self.forge.input.replacements[key] or ("$" .. key) end) end)
    return text
end

function CS:SplitOutboundText(text, limit)
    limit = math.floor(F.Clamp(limit, 80, 255))
    local tokens, pos = {}, 1
    while pos <= #text do
        local a, b = text:find("|H.-|h.-|h", pos)
        if a == pos then tokens[#tokens + 1] = text:sub(a, b); pos = b + 1
        else
            local stop = a and a - 1 or #text
            local plain = text:sub(pos, stop)
            local leading = plain:match("^%s+"); if leading then tokens[#tokens + 1] = leading end
            for token in plain:gmatch("%S+%s*") do
                if #token <= limit then tokens[#tokens + 1] = token
                else
                    local chunk = ""
                    for _, c in ipairs(F.Characters(token)) do
                        if #chunk + #c > limit then tokens[#tokens + 1] = chunk; chunk = "" end
                        chunk = chunk .. c
                    end
                    if chunk ~= "" then tokens[#tokens + 1] = chunk end
                end
            end
            pos = stop + 1
        end
    end
    local out, current = {}, ""
    for _, token in ipairs(tokens) do
        if #token > limit then return nil, "A hyperlink is too long to send intact" end
        if #current + #token > limit then out[#out + 1] = F.Trim(current); current = "" end
        current = current .. token
    end
    if F.Trim(current) ~= "" then out[#out + 1] = F.Trim(current) end
    if #out > 20 then return nil, "Maximum 20 parts per message" end
    return out
end

function CS:CancelSendQueue()
    self.sendQueue = {}; if self.sendQueueFrame then self.sendQueueFrame:Hide() end
end

function CS:QueueOutbound(parts, kind, target)
    self.sendQueue = self.sendQueue or {}
    if #parts + #self.sendQueue > 40 then return nil, "Send queue is full" end
    for _, part in ipairs(parts) do self.sendQueue[#self.sendQueue + 1] = {part, kind, self.GetForgeInputLanguage and self:GetForgeInputLanguage(), target} end
    if not self.sendQueueFrame then
        local f = CreateFrame("Frame"); self.sendQueueFrame = f
        f:SetScript("OnUpdate", function(owner, elapsed)
            owner.elapsed = (owner.elapsed or 0) + elapsed
            if owner.elapsed < F.Clamp(CS.forge.input.queueInterval, 0.5, 5) then return end
            owner.elapsed = 0
            local message = table.remove(CS.sendQueue, 1)
            if message then SendChatMessage(unpack(message, 1, 4)) end
            if #CS.sendQueue == 0 then owner:Hide() end
        end)
    end
    self.sendQueueFrame.elapsed = F.Clamp(self.forge.input.queueInterval, 0.5, 5)
    self.sendQueueFrame:Show()
    return true
end

local originalSend = CS.SendInput
function CS:SendInput(text)
    if not self.forge then return originalSend(self, text) end
    text = F.Trim(text); if text == "" then return true end
    local original = text
    local err; text, err = self:ExpandForgeInput(text); if not text then self:Print(err); return nil, err end
    local command, rest = text:match("^/([^%s]+)%s*(.*)$")
    command = command and command:lower()
    local channels = {s = "SAY", say = "SAY", y = "YELL", yell = "YELL", p = "PARTY", party = "PARTY",
        g = "GUILD", guild = "GUILD", o = "OFFICER", officer = "OFFICER", ra = "RAID", raid = "RAID", bg = "BATTLEGROUND", rw = "RAID_WARNING", e = "EMOTE", em = "EMOTE", me = "EMOTE"}
    local kind, target = self:NormalizeInputChannel(self.frameDB.inputChannel)
    if kind:match("^WHISPER:") then target = kind:sub(9); kind = "WHISPER"
    elseif kind:match("^CHANNEL:") then target = tonumber(kind:sub(9)); kind = "CHANNEL" end
    if command then
        if self.forge.input.smartGroup and (command == "gr" or command == "group") then kind = self:GetSmartGroupChannel(); text = rest
        elseif self.forge.input.tellTarget and command == "tt" then
            if not UnitExists or not UnitExists("target") or (UnitIsPlayer and not UnitIsPlayer("target")) then self:Print("Select a player target first."); return nil, "No player target" end
            kind = "WHISPER"; target = UnitName("target"); text = rest
        elseif command == "w" or command == "whisper" or command == "tell" then
            target, text = rest:match("^(%S+)%s+(.+)$"); kind = "WHISPER"
            if not target then return originalSend(self, original) end
        elseif channels[command] then kind = channels[command]; text = rest
        elseif command:match("^%d+$") then kind = "CHANNEL"; target = tonumber(command); text = rest
        else originalSend(self, text); return true end
    end
    if F.Trim(text) == "" then return true end
    text = self:TransformWriting(self:ExpandSubstitutions(text))
    text, err = self:ApplyOutboundFilters(text, kind, target)
    if not text then self:Print(err); return nil, err end
    local parts
    if self.forge.input.split then parts, err = self:SplitOutboundText(text, self.forge.input.splitBytes)
    elseif #text <= 255 then parts = {text}
    else err = "Message exceeds 255 bytes. Enable long-message splitting in Input settings." end
    if not parts then self:Print(err); return nil, err end
    if kind == "WHISPER" and (not target or target == "") then self:Print("Choose a whisper recipient first."); return nil, "No whisper recipient" end
    self:RememberSentInput(original)
    if #parts == 1 and #(self.sendQueue or {}) == 0 then SendChatMessage(parts[1], kind, self.GetForgeInputLanguage and self:GetForgeInputLanguage(), target)
    else local ok; ok, err = self:QueueOutbound(parts, kind, target); if not ok then self:Print(err); return nil, err end end
    local sticky = self.forge.input.stickyModes[kind]
    if sticky == nil then sticky = self.forge.input.sticky end
    if not sticky then self:SetInputChannel("SAY", true) end
    return true
end

function CS:ShowForgeNotification(text, source)
    if not self.forge then return end
    self.lastForgeNotification = {text = tostring(text), source = source}
    if not self.forgePopup then
        local f = CreateFrame("Frame", nil, UIParent); self.forgePopup = f
        f:SetWidth(460); f:SetHeight(72); f:SetPoint("TOP", UIParent, "TOP", 0, -140); f:SetClampedToScreen(true)
        f:SetFrameStrata("DIALOG"); f:EnableMouse(true)
        f.text = self:CreateText(f, "", "CENTER"); f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -12); f.text:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)
        f:SetScript("OnMouseDown", function(owner) owner:Hide() end)
        f:SetScript("OnUpdate", function(owner, elapsed) owner.remaining = (owner.remaining or 0) - elapsed; if owner.remaining <= 0 then owner:Hide() end end)
    end
    local f = self.forgePopup; local theme = self:GetTheme(); self:ApplyBackdrop(f, theme.bg, theme.border)
    f.text:SetText(tostring(text):sub(1, 400)); f.remaining = 7; f:Show()
end

function CS:ForgeNotifyRecord(record)
    if not self.forge then return end
    local o = self.forge.notifications; if not o.enabled or record.restored or record.filterBlocked then return end
    local own = UnitName and UnitName("player") or ""
    if record.author == own or record.event == "CHAT_MSG_WHISPER_INFORM" then return end
    local text = F.Lower(F.Plain(record.rawText or record.text)); local words = {}
    if o.ownName and own ~= "" then words[#words + 1] = F.Lower(own) end
    for word in tostring(o.words):gmatch("[^,\r\n]+") do if F.Trim(word) ~= "" then words[#words + 1] = F.Lower(F.Trim(word)) end end
    local hit = o.whispers and record.event == "CHAT_MSG_WHISPER"
    for _, word in ipairs(words) do if text:find(word, 1, true) then hit = true; break end end
    if not hit then return end
    record.forgeMention = true
    local now = GetTime(); if now - (self.lastForgeAlert or -100) < F.Clamp(o.cooldown, 0, 120) then return end
    self.lastForgeAlert = now
    if o.sound then self:PlayWatchFilterSound() end
    if o.popup then self:ShowForgeNotification(F.Plain(record.text), "mention") end
    if o.flash and FlashClientIcon then FlashClientIcon() end
end

local render = CS.GetRenderableLine
function CS:GetRenderableLine(record)
    local text = render(self, record)
    if self.forge and type(record) == "table" then
        local explicit=self:ForgeChatColor(record.event,record.channelString)
        if explicit and self.frameDB.colorMode~="plain" then text=self:RecolorDisplayBody(text,explicit) or text end
        if record.forgeMention then text = "|cff" .. F.Hex(self.forge.notifications.color, "ffd166") .. "*|r " .. text end
        if self.forge.formats.showEventNames and record.event then text = "|cff888888<" .. tostring(record.event):gsub("^CHAT_MSG_", "") .. ">|r " .. text end
        if self.forge.appearance.paragraph then text = text .. "\n" end
    end
    return text
end

local wim = CS.TryOpenWIMWhisper
function CS:TryOpenWIMWhisper(target)
    if self.forge and not self.forge.names.wim then return false end
    return wim(self, target)
end

local link = CS.HandleChatHyperlink
function CS:HandleChatHyperlink(payload, text, button, owner)
    local player = tostring(payload or ""):match("^player:([^:]+)") or tostring(payload or ""):match("^csplayer:(.+)$")
    if player and self.forge and button == "LeftButton" then
        local mod = self.forge.names.inviteModifier
        local pressed = (mod == "alt" and IsAltKeyDown and IsAltKeyDown()) or (mod == "control" and IsControlKeyDown and IsControlKeyDown())
        if pressed and InviteUnit then InviteUnit(player); return end
    end
    return link(self, payload, text, button, owner)
end

local urlCopy = CS.ShowURLCopy
function CS:ShowURLCopy(url) self:AddClipboard(url, "URL"); return urlCopy(self, url) end

function CS:ApplyForgeLogging()
    if not self.forge then return end
    -- Restore only logging state that ChatSmithing itself changed.
    for _, spec in ipairs({{"logChat", "LoggingChat"}, {"logCombat", "LoggingCombat"}}) do
        local api = _G[spec[2]]
        if api then
            self.forgeLogState = self.forgeLogState or {}
            local state = self.forgeLogState[spec[1]]
            if self.forge.history[spec[1]] then
                if not state then self.forgeLogState[spec[1]] = {previous = api()} end
                api(true)
            elseif state then api(state.previous); self.forgeLogState[spec[1]] = nil end
        end
    end
end

local roster = CreateFrame("Frame")
for _, event in ipairs({"GUILD_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "RAID_TARGET_UPDATE"}) do roster:RegisterEvent(event) end
roster:SetScript("OnEvent", function()
    if CS.forge then
        CS:RefreshForgePlayerInfo(); CS.classCacheDirty=true
        CS.formatRevision=(CS.formatRevision or 0)+1
        if CS.mainWindow and (CS.forge.names.showLevel or CS.forge.names.showGroup or CS.forge.names.raidIcons) then CS:ScheduleMessageRefresh() end
    end
end)
