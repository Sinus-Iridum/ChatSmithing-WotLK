-- Original Interface 30300 adapters. Formatting only: never call Blizzard's event
-- handler a second time (it applies filters, sounds, tell targets and other state).
local CS,F=ChatSmithing,ChatSmithing.Forge
local extra={"MONSTER_PARTY","COMBAT_MISC_INFO","AFK","DND","IGNORED","FILTERED","RESTRICTED",
    "CHANNEL_JOIN","CHANNEL_LEAVE","CHANNEL_NOTICE","CHANNEL_NOTICE_USER","CHANNEL_LIST",
    "BN_WHISPER","BN_WHISPER_INFORM","BN_CONVERSATION","BN_CONVERSATION_NOTICE","BN_CONVERSATION_LIST",
    "BN_INLINE_TOAST_ALERT","BN_INLINE_TOAST_BROADCAST","BN_INLINE_TOAST_BROADCAST_INFORM","BN_INLINE_TOAST_CONVERSATION"}
local seen={}; for _,event in ipairs(CS.chatEvents) do seen[event]=true end
for _,kind in ipairs(extra) do local event="CHAT_MSG_"..kind; if not seen[event] then CS.chatEvents[#CS.chatEvents+1]=event; seen[event]=true end end
-- Servers may expose additional original chat groups. Register those as chat,
-- keeping binary CHAT_MSG_ADDON traffic in its separate, opt-in diagnostic path.
for _,events in pairs(ChatTypeGroup or {}) do
    for _,event in ipairs(events) do
        if event:match("^CHAT_MSG_") and event~="CHAT_MSG_ADDON" and not seen[event] then CS.chatEvents[#CS.chatEvents+1]=event; seen[event]=true end
    end
end

local function formatted(pattern,...)
    if type(pattern)~="string" then return nil end
    local ok,result=pcall(_G.format or string.format,pattern,...)
    return ok and result or nil
end
local function paint(color,text) return (color or "")..tostring(text or "")..(color~="" and "|r" or "") end
local function bnLink(name,args,kind)
    name=tostring(name or ""); args=args or {}
    kind=kind or "BN_WHISPER"
    local group=Chat_GetChatCategory and Chat_GetChatCategory(kind) or (kind=="BN_WHISPER_INFORM" and "BN_WHISPER" or kind)
    local target=group=="BN_WHISPER" and name:upper() or (kind:find("INLINE_TOAST",1,true) and 0 or (args[8] or 0))
    return "|HBNplayer:"..name..":"..tostring(args[13] or 0)..":"..tostring(args[11] or 0)..":"..group..":"..tostring(target).."|h["..name.."]|h"
end

function CS:NormalizeClientMessage(event,message,author,meta)
    local text=tostring(message or "")
    local npc=event:match("^CHAT_MSG_MONSTER_") or event:match("^CHAT_MSG_RAID_BOSS_") or event:match("^CHAT_MSG_BOSS_")
    if (npc or event=="CHAT_MSG_TEXT_EMOTE") and author and author~="" and text:find("%%s") then
        local completed=formatted(text,tostring(author),tostring(author))
        if completed then meta.originalRawText=text; text=completed end
    end
    -- Raid icon tags are client presentation, including localized aliases.
    if event~="CS_MIRROR" and event~="CHAT_MSG_SYSTEM" then
        text=text:gsub("%b{}",function(tag)
            local key=tag:sub(2,-2):lower()
            local index=ICON_TAG_LIST and ICON_TAG_LIST[key]
            local icon=index and ICON_LIST and ICON_LIST[index]
            return icon and (icon.."0|t") or tag
        end)
    end
    local language=meta and meta.language
    local default=DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.defaultLanguage or (GetDefaultLanguage and GetDefaultLanguage("player"))
    if language and language~="" and language~="Universal" and default and language~=default and
        (self:IsForgeReformatEvent(event) or npc or event=="CHAT_MSG_TEXT_EMOTE") then
        meta.originalRawText=meta.originalRawText or tostring(message or "")
        text="["..tostring(language):gsub("[|%c]","").."] "..text
    end
    return text
end

function CS:FormatClientSpecialEvent(event,msg,who,meta,color)
    local kind=event:gsub("^CHAT_MSG_",""); local a=meta and meta.clientArgs or {}
    local channel=tostring(a[4] or ""); local number=tonumber(a[8]) or 0
    if kind:match("^MONSTER_") or kind:match("^RAID_BOSS_") or kind:match("^BOSS_") then
        if kind:find("EMOTE",1,true) then return paint(color,msg) end
        local nativeKind=kind:gsub("^BOSS_","RAID_BOSS_")
        local get=formatted(_G["CHAT_"..nativeKind.."_GET"],who,who) or ("[NPC] "..who..": ")
        return paint(color,get..msg)
    end
    if kind=="IGNORED" or kind=="FILTERED" then return paint(color,formatted(_G["CHAT_"..kind],who) or msg) end
    if kind=="RESTRICTED" then return paint(color,CHAT_RESTRICTED or msg) end
    if kind=="CHANNEL_NOTICE" or kind=="CHANNEL_NOTICE_USER" then
        local pattern=_G["CHAT_"..msg.."_NOTICE_BN"] or _G["CHAT_"..msg.."_NOTICE"]
        local body
        if kind=="CHANNEL_NOTICE_USER" then
            if a[5] and a[5]~="" then body=formatted(pattern,number,channel,who,a[5])
            elseif msg=="INVITE" then body=formatted(pattern,channel,who)
            else body=formatted(pattern,number,channel,who) end
        else
            if tonumber(a[10]) and a[10]>0 then channel=channel.." "..a[10] end
            body=formatted(pattern,number,channel)
        end
        return paint(color,body or ("[Channel "..channel.."] "..msg))
    end
    if kind=="CHANNEL_LIST" then
        return paint(color,channel~="" and (formatted((CHAT_CHANNEL_LIST_GET or "[%s. %s] ")..msg,number,channel) or msg) or msg)
    end
    if kind=="CHANNEL_JOIN" or kind=="CHANNEL_LEAVE" then
        local pattern=_G["CHAT_"..kind.."_GET"]
        local player=self.FormatClientPlayerLink and self:FormatClientPlayerLink(who) or who
        local body=formatted(pattern,player) or (who.." "..kind:gsub("CHANNEL_",""):lower())
        local prefix=channel~="" and ("|Hchannel:channel:"..number.."|h["..channel:gsub("%s%-%s.*","").."]|h ") or ""
        return paint(color,prefix..body..msg)
    end
    if kind=="BN_WHISPER" or kind=="BN_WHISPER_INFORM" or kind=="BN_CONVERSATION" then
        local name=bnLink(who,a,kind)
        local get=_G["CHAT_"..kind.."_GET"] or (kind=="BN_WHISPER_INFORM" and "To %s: " or "%s: ")
        local body=(formatted(get,name) or (name..": "))..msg
        if kind=="BN_CONVERSATION" then body=(formatted(CHAT_BN_CONVERSATION_GET_LINK,number,(MAX_WOW_CHAT_CHANNELS or 10)+number) or ("[BN "..number.."] "))..body end
        return paint(color,body)
    end
    if kind=="BN_CONVERSATION_NOTICE" then
        local link=formatted(CHAT_BN_CONVERSATION_GET_LINK,number,(MAX_WOW_CHAT_CHANNELS or 10)+number) or ("[BN "..number.."]")
        return paint(color,formatted(_G["CHAT_CONVERSATION_"..msg.."_NOTICE"],link,bnLink(who,a,kind)) or (link.." "..msg.." "..who))
    end
    if kind=="BN_CONVERSATION_LIST" then
        local link=formatted(CHAT_BN_CONVERSATION_GET_LINK,number,(MAX_WOW_CHAT_CHANNELS or 10)+number) or ("[BN "..number.."]")
        return paint(color,formatted(CHAT_BN_CONVERSATION_LIST,link,msg) or (link.." "..msg))
    end
    if kind=="BN_INLINE_TOAST_ALERT" then
        local pattern=_G["BN_INLINE_TOAST_"..msg]
        if msg=="FRIEND_PENDING" then return paint(color,formatted(pattern,BNGetNumFriendInvites and BNGetNumFriendInvites() or 0) or msg) end
        return paint(color,formatted(pattern,msg=="FRIEND_REMOVED" and who or bnLink(who,a,kind)) or msg)
    end
    if kind=="BN_INLINE_TOAST_BROADCAST" then return paint(color,formatted(BN_INLINE_TOAST_BROADCAST,bnLink(who,a,kind),msg) or msg) end
    if kind=="BN_INLINE_TOAST_BROADCAST_INFORM" then return paint(color,BN_INLINE_TOAST_BROADCAST_INFORM or msg) end
    if kind=="BN_INLINE_TOAST_CONVERSATION" then return paint(color,formatted(BN_INLINE_TOAST_CONVERSATION,msg) or msg) end
    if kind:match("^COMBAT_") or kind:match("^SPELL_") then return paint(color,msg) end
    if kind=="AFK" or kind=="DND" then
        local player=self.FormatClientPlayerLink and self:FormatClientPlayerLink(who) or who
        return paint(color,formatted(_G["CHAT_"..kind.."_GET"],player) and (formatted(_G["CHAT_"..kind.."_GET"],player)..msg) or ("["..kind.."] "..who..": "..msg))
    end
end

function CS:IsClientSingleColorEvent(event)
    local kind=tostring(event):gsub("^CHAT_MSG_","")
    return kind:match("^MONSTER_") or kind:match("^RAID_BOSS_") or kind:match("^CHANNEL_") or kind:match("^BN_")
        or kind:match("^COMBAT_") or kind:match("^SPELL_") or kind=="AFK" or kind=="DND" or kind=="FILTERED" or kind=="RESTRICTED" or kind=="IGNORED"
end

function CS:RouteClientEvent(event,message,author,channel,flags,guid,meta)
    -- Metadata includes the original 13-argument shape; BN links never become
    -- ordinary player links or WIM recipients.
    if (event=="CHAT_MSG_BN_INLINE_TOAST_BROADCAST" or event=="CHAT_MSG_BN_INLINE_TOAST_BROADCAST_INFORM") and (not message or message=="") then return end
    return self:RouteMessage(event,message,author,channel,flags,guid,meta)
end

local accepts=CS.DefaultTabAccepts
function CS:DefaultTabAccepts(id,record)
    local e=record.event or ""
    if id=="whispers" and (e=="CHAT_MSG_AFK" or e=="CHAT_MSG_DND" or e:match("^CHAT_MSG_BN_WHISPER")) then return true end
    if id=="party" and e=="CHAT_MSG_MONSTER_PARTY" then return true end
    if id=="system" and (e:match("^CHAT_MSG_CHANNEL_") or e=="CHAT_MSG_IGNORED" or e=="CHAT_MSG_FILTERED" or e=="CHAT_MSG_RESTRICTED" or e:find("INLINE_TOAST",1,true)) then return true end
    if id=="loot" and e=="CHAT_MSG_COMBAT_MISC_INFO" then return true end
    if id=="general" and (e:match("^CHAT_MSG_COMBAT_") or e:match("^CHAT_MSG_SPELL_")) then return false end
    return accepts(self,id,record)
end

local category=CS.FilterEventCategory
function CS:FilterEventCategory(record)
    local e=record.event or ""
    if e:match("^CHAT_MSG_BN_WHISPER") or e=="CHAT_MSG_AFK" or e=="CHAT_MSG_DND" then return "whispers" end
    if e=="CHAT_MSG_MONSTER_PARTY" then return "party" end
    if e:match("^CHAT_MSG_CHANNEL_") or e:find("INLINE_TOAST",1,true) or e=="CHAT_MSG_IGNORED" or e=="CHAT_MSG_FILTERED" or e=="CHAT_MSG_RESTRICTED" then return "system" end
    if e:match("^CHAT_MSG_COMBAT_") or e:match("^CHAT_MSG_SPELL_") then return "loot" end
    return category(self,record)
end

function CS:IsPrivateChatRecord(record)
    local e=tostring(record.event or "")
    return e=="CHAT_MSG_WHISPER" or e=="CHAT_MSG_WHISPER_INFORM" or e:match("^CHAT_MSG_BN_")~=nil
end

function CS:IsForgeReformatEvent(event)
    if tostring(event):match("^CHAT_MSG_MONSTER_") or tostring(event):match("^CHAT_MSG_RAID_BOSS_") or tostring(event):match("^CHAT_MSG_BOSS_") then return true end
    return ({CHAT_MSG_SAY=true,CHAT_MSG_YELL=true,CHAT_MSG_GUILD=true,CHAT_MSG_OFFICER=true,CHAT_MSG_PARTY=true,
        CHAT_MSG_PARTY_LEADER=true,CHAT_MSG_RAID=true,CHAT_MSG_RAID_LEADER=true,CHAT_MSG_RAID_WARNING=true,
        CHAT_MSG_BATTLEGROUND=true,CHAT_MSG_BATTLEGROUND_LEADER=true,CHAT_MSG_CHANNEL=true,
        CHAT_MSG_WHISPER=true,CHAT_MSG_WHISPER_INFORM=true,CHAT_MSG_EMOTE=true,
        CHAT_MSG_ACHIEVEMENT=true,CHAT_MSG_GUILD_ACHIEVEMENT=true})[event]
end

function CS:ForgeNameColor(name)
    local o=self.forge and self.forge.names; if not o then return end
    if self.frameDB.nameColorMode=="custom" then return "|cff"..F.Hex(o.customColor) end
    if self.frameDB.nameColorMode=="random" then
        local key=F.Lower(name); local hash=0; for i=1,#key do hash=(hash*33+key:byte(i))%16777213 end
        local palette={"ff8080","80cfff","b0e57c","dba4ff","ffc47c","7fe5cc","ff9fcf","ddd580"}
        return "|cff"..palette[hash%#palette+1]
    end
end

function CS:ForgePlayerBrackets()
    local o=self.forge and self.forge.names; if not o or o.brackets=="inherit" then return end
    if o.brackets=="custom" then return tostring(o.leftBracket or ""):gsub("[|%c]",""):sub(1,8),tostring(o.rightBracket or ""):gsub("[|%c]",""):sub(1,8) end
    local pairs={square={"[","]"},angle={"<",">"},paren={"(",")"},curly={"{","}"},none={"",""}}
    local pair=pairs[o.brackets]; if pair then return pair[1],pair[2] end
end

function CS:ForgeColorBodyNames(text)
    local o=self.forge and self.forge.names
    if not o or self.frameDB.colorMode=="plain" or not (o.colorInText or o.selfInText or o.bracketSelf) then return text end
    local own=F.Lower(UnitName and UnitName("player") or "")
    local color=""
    return F.MapPlain(text,function(run)
        return run:gsub("[%a\128-\255][%w\128-\255%-]*",function(word)
            local key=F.Lower(word:gsub("%-.+$","")); local isSelf=key==own
            local class=self.classCache and self.classCache[key]
            local c=class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
            if not isSelf and not (o.colorInText and c) then return word end
            local shown=word
            if isSelf and o.bracketSelf then
                local l,r=self:ForgePlayerBrackets(); shown=(l or "[")..word..(r or "]")
            end
            if (isSelf and (o.selfInText or o.colorInText)) or (o.colorInText and c) then
                local tint=self:ForgeNameColor(word) or (c and ("|cff"..string.format("%02x%02x%02x",c.r*255,c.g*255,c.b*255))) or "|cffffffff"
                return tint..shown.."|r"..color
            end
            return shown
        end)
    end,function(markup)
        if markup:match("^|c%x%x%x%x%x%x%x%x$") then color=markup elseif markup=="|r" then color="" end
    end)
end

local render=CS.GetRenderableLine
function CS:GetRenderableLine(record)
    return self:ForgeColorBodyNames(render(self,record))
end

function CS:CompleteForgePlayerName(edit)
    if not self.forge.names.completion or not edit then return false end
    local text=edit:GetText() or ""; local cursor=edit.GetCursorPosition and edit:GetCursorPosition() or #text
    local before,after=text:sub(1,cursor),text:sub(cursor+1)
    local prefix=before:match("([^%s]+)$"); if not prefix or #prefix<2 then return false end
    local state=self.forgeNameCompletion
    local candidates={}
    if state and state.result==text and state.cursor==cursor then candidates=state.candidates; prefix=state.prefix; before=state.before; after=state.after
    else
        local names={}
        for _,record in ipairs(self.recentColorRecords or {}) do if record.author and record.author~="" and not tostring(record.event):match("MONSTER") and not tostring(record.event):match("BN_") then names[record.author]=true end end
        for name,info in pairs(self.forgePlayerInfo or {}) do names[info.name or name]=true end
        if GetNumFriends and GetFriendInfo then for i=1,GetNumFriends() do local name=GetFriendInfo(i); if name then names[name]=true end end end
        for _,name in ipairs(F.Keys(names)) do if F.Lower(name):sub(1,#prefix)==F.Lower(prefix) then candidates[#candidates+1]=name end end
    end
    if #candidates==0 then return false end
    local index=state and state.result==text and state.index or 0; index=index+(IsShiftKeyDown and IsShiftKeyDown() and -1 or 1)
    index=((index-1)%#candidates)+1
    local replacement=candidates[index]; local lead=before:sub(1,#before-#prefix)
    local result=lead..replacement..after; edit:SetText(result)
    if edit.SetCursorPosition then edit:SetCursorPosition(#lead+#replacement) end
    self.forgeNameCompletion={result=result,cursor=#lead+#replacement,index=index,prefix=prefix,before=before,after=after,candidates=candidates}
    return true
end

local init=CS.Initialize
function CS:Initialize()
    if self.initialized then return end
    init(self)
    if self.mainWindow and self.mainWindow.input then
        local edit=self.mainWindow.input; local previous=edit:GetScript("OnTabPressed")
        edit:SetScript("OnTabPressed",function(owner) if not CS:CompleteForgePlayerName(owner) and previous then previous(owner) end end)
    end
end
