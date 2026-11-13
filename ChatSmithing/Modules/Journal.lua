-- Optional Elephant-inspired archive, independent of visible tabs/scrollback.
-- Original implementation. Saved text stays outside exported profiles.
local CS,F=ChatSmithing,ChatSmithing.Forge

local function termsMatch(list,text)
    if F.Trim(list)=="" then return true end
    text=F.Lower(text)
    for term in tostring(list):gmatch("[^,\r\n]+") do term=F.Lower(F.Trim(term)); if term~="" and text:find(term,1,true) then return true end end
    return false
end

function CS:GetForgeJournal(create)
    if not ChatSmithingDB then return nil end
    local root=ChatSmithingDB.journal
    if not root then if not create then return nil end; root={}; ChatSmithingDB.journal=root end
    local key=self:GetCharacterKey()
    if not root[key] and create then root[key]={version=1,logs={},nextId=1} end
    return root[key]
end

function CS:ApplyForgeJournal()
    if not self.forge.journal.enabled then self.journalActive=false; return end
    local journal=self:GetForgeJournal(true)
    if not self.journalActive then
        self.journalSession=tostring(date("%Y-%m-%d %H:%M:%S")).." / "..tostring(GetTime())
        self.journalActive=true
    end
    journal.logs=journal.logs or {}; journal.nextId=journal.nextId or 1
    self:TrimForgeJournal()
end

function CS:TrimForgeJournal()
    local journal=self:GetForgeJournal(false); if not journal then return end
    local o=self.forge.journal; local total=0
    for key,log in pairs(journal.logs) do
        local limit=math.floor(F.Clamp(key=="combat" and o.combatPerLog or o.perLog,50,5000))
        while #log.entries>limit do table.remove(log.entries,1) end
        total=total+#log.entries
    end
    local max=math.floor(F.Clamp(o.total,100,20000))
    while total>max do
        local oldest,order
        for _,log in pairs(journal.logs) do
            local entry=log.entries[1]
            if entry and (not order or entry.id<order) then oldest=log; order=entry.id end
        end
        if not oldest then break end
        table.remove(oldest.entries,1); total=total-1
    end
    journal.count=total
end

function CS:JournalLog(key,name)
    local journal=self:GetForgeJournal(true)
    local log=journal.logs[key]
    if not log then
        local n=0; for _ in pairs(journal.logs) do n=n+1 end
        if n>=math.floor(F.Clamp(self.forge.journal.maxLogs,5,100)) then self.journalDroppedLogs=(self.journalDroppedLogs or 0)+1; return nil end
        log={name=tostring(name):sub(1,100),enabled=self.forge.journal.defaultLog,entries={}}; journal.logs[key]=log
    end
    return log
end

function CS:JournalCategory(record)
    local event=tostring(record.event or "")
    if event=="CS_COMBAT_LOG" then return "combat","Combat" end
    if event=="CHAT_MSG_CHANNEL" then
        local name=tostring(record.channelString or "Channel"):gsub("^%d+%.%s*",""):gsub("%s+%-%s+.*$","")
        return "channel:"..F.Lower(name):sub(1,100),"Channel: "..name
    end
    local category=self:FilterEventCategory(record) or "system"
    if event=="CS_MIRROR" then category="addons" end
    return "type:"..category,category:sub(1,1):upper()..category:sub(2)
end

function CS:JournalFinalizeRecord(record)
    if not self.forge or not self.forge.journal.enabled or self.journalPaused or record.restored or record._journalLogged then return end
    local o=self.forge.journal
    if record.filterBlocked and not o.blocked then return end
    if self:IsPrivateChatRecord(record) and not o.includeWhispers then return end
    local category,name=self:JournalCategory(record)
    if F.Trim(o.exclude)~="" and termsMatch(o.exclude,record.channelString or category) then return end
    self:ApplyForgeJournal()
    local journal=self:GetForgeJournal(true)
    local entry={id=journal.nextId,at=date("%Y-%m-%d %H:%M:%S"),text=tostring(record.text or ""):sub(1,8000),
        event=record.event,author=record.author,channel=record.channelString,rgb=F.Copy(record.rgb),renderHex=record.renderHex,
        nativeBaseRGB=F.Copy(record.nativeBaseRGB)}
    journal.nextId=journal.nextId+1
    local keys={{"all","All chat"},{category,name}}
    if category=="combat" then keys={{category,name}} end
    for _,catch in ipairs(o.catchers) do
        if catch.enabled~=false and termsMatch(catch.events,record.event) and termsMatch(catch.channels,record.channelString) and termsMatch(catch.text,F.Plain(record.rawText or record.text)) then
            keys[#keys+1]={"catch:"..catch.id,catch.name}
        end
    end
    for _,pair in ipairs(keys) do
        local log=self:JournalLog(pair[1],pair[2])
        if log and log.enabled~=false then
            if o.sessions and log.session~=self.journalSession then
                log.entries[#log.entries+1]={id=entry.id,at=entry.at,text="--- Session: "..entry.at.." ---",session=true}
                log.session=self.journalSession
            end
            log.entries[#log.entries+1]=entry
        end
    end
    record._journalLogged=true
    self.journalLive=self.journalLive or {}; self.journalLiveOrder=self.journalLiveOrder or {}
    self.journalLive[record]=entry; self.journalLiveOrder[#self.journalLiveOrder+1]=record
    while #self.journalLiveOrder>256 do self.journalLive[table.remove(self.journalLiveOrder,1)]=nil end
    self:TrimForgeJournal()
    if self.journalFrame and self.journalFrame:IsShown() then self:ScheduleJournalRefresh() end
end

function CS:JournalSyncRecord(record)
    local entry=self.journalLive and self.journalLive[record]; if not entry then return end
    entry.text=tostring(record.text or ""):sub(1,8000); entry.rgb=F.Copy(record.rgb); entry.renderHex=record.renderHex; entry.nativeBaseRGB=F.Copy(record.nativeBaseRGB)
    if self.journalFrame and self.journalFrame:IsShown() then self:ScheduleJournalRefresh() end
end

local sourceColor=CS.ApplySourceColorToRecord
function CS:ApplySourceColorToRecord(record,...)
    local changed=sourceColor(self,record,...); if changed then self:JournalSyncRecord(record) end; return changed
end
local bodyMarkup=CS.ApplyCapturedBodyMarkup
function CS:ApplyCapturedBodyMarkup(record,...)
    local changed=bodyMarkup(self,record,...); if changed then self:JournalSyncRecord(record) end; return changed
end
local captured=CS.CaptureBlizzardLine
function CS:CaptureBlizzardLine(text,r,g,b,importantOnly,sourceFrame,...)
    if self.forge and self.forge.journal.enabled and self.forge.journal.combat and sourceFrame and
        self:IsNativeCombatFrame(sourceFrame) then
        -- Store the rendered combat frame; don't decode combat packets or duplicate
        -- combat spam into the main transcript.
        self:JournalFinalizeRecord({event="CS_COMBAT_LOG",text=text,rawText=text,rgb={r=r or 1,g=g or 1,b=b or 1}})
    end
    local record=captured(self,text,r,g,b,importantOnly,sourceFrame,...)
    if record then self:JournalSyncRecord(record) end
    return record
end

local function sessionKey(entry) return tostring(entry.id or "")..":"..tostring(entry.at or "") end
local function entryCursor(entry) return entry and (tostring(entry.id or "")..(entry.session and ":session" or ":text")) end
function CS:JournalSessions(key)
    local journal=self:GetForgeJournal(false); local log=journal and journal.logs[key or "all"]
    local out={{label="All sessions",value=""}}
    for i=#(log and log.entries or {}),1,-1 do
        local entry=log.entries[i]
        if entry.session then out[#out+1]={label=tostring(entry.at or "Session"),value=sessionKey(entry)} end
    end
    return out
end

function CS:JournalEntries(key,query,session)
    local journal=self:GetForgeJournal(false); local log=journal and journal.logs[key or "all"]
    local out={}; query=F.Lower(F.Trim(query))
    if query=="" and (not session or session=="") then return log and log.entries or out end
    local current=""
    for _,entry in ipairs(log and log.entries or {}) do
        if entry.session then current=sessionKey(entry) end
        if (not session or session=="" or current==session) and (query=="" or F.Lower(F.Plain(entry.text)):find(query,1,true)) then out[#out+1]=entry end
    end
    return out
end

function CS:ExportForgeJournal(key,query,style,session)
    local out={}
    for _,entry in ipairs(self:JournalEntries(key,query,session)) do
        local text=F.Plain(entry.text)
        if style=="bbcode" then
            local hex=entry.renderHex and entry.renderHex:match("(%x%x%x%x%x%x)$")
            if not hex and entry.rgb then hex=string.format("%02x%02x%02x",math.floor((entry.rgb.r or 1)*255),math.floor((entry.rgb.g or 1)*255),math.floor((entry.rgb.b or 1)*255)) end
            if hex then text="[color=#"..hex.."]"..text.."[/color]" end
        end
        out[#out+1]=entry.session and text or ("["..tostring(entry.at or "").."] "..text)
    end
    return table.concat(out,"\n")
end

function CS:ClearForgeJournal(key,remove)
    local journal=self:GetForgeJournal(false); if not journal then return end
    if key then
        local log=journal.logs[key]
        if remove then journal.logs[key]=nil
        elseif log then log.entries={}; log.session=nil end
    else for _,log in pairs(journal.logs) do log.entries={}; log.session=nil end end
    self.journalLive={}; self.journalLiveOrder={}; self:TrimForgeJournal()
    if self.journalFrame then self:RefreshForgeJournal() end
end

function CS:ScheduleJournalRefresh(delay)
    if not self.journalFrame or not self.journalFrame:IsShown() then return end
    if not self.journalTimer then self.journalTimer=CreateFrame("Frame") end
    if delay then self.journalRefreshAt=GetTime()+delay end
    self.journalTimer:SetScript("OnUpdate",function(owner)
        if not CS.journalFrame:IsShown() then owner:SetScript("OnUpdate",nil); CS.journalRefreshAt=nil; return end
        if CS.journalRefreshAt and GetTime()<CS.journalRefreshAt then return end
        if CS._csHyperlinkTooltipOwner==CS.journalFrame.chat and CS._csHyperlinkTooltipLink then return end
        owner:SetScript("OnUpdate",nil); CS.journalRefreshAt=nil; CS:RefreshForgeJournal()
    end)
end

local function logKind(key)
    if key=="all" then return "all","All chat",1 end
    if key:sub(1,8)=="channel:" then return "channel","Channel",3 end
    if key:sub(1,6)=="catch:" then return "catch","Catcher",4 end
    if key=="combat" then return "combat","Combat",5 end
    return "type","Chat type",2
end
function CS:RefreshJournalLogList()
    local f=self.journalFrame; local journal=self:GetForgeJournal(false); local items={}
    local query=F.Lower(F.Trim(f.logSearch:GetText()))
    for key,log in pairs(journal and journal.logs or {}) do
        local kind,label,order=logKind(key)
        if (not f.logKind or kind==f.logKind) and (query=="" or F.Lower(log.name):find(query,1,true)) then
            items[#items+1]={value=key,label=log.name,detail=label.." / "..#log.entries..(log.enabled==false and " / off" or ""),order=order}
        end
    end
    table.sort(items,function(a,b) if a.order~=b.order then return a.order<b.order end; return F.Lower(a.label)<F.Lower(b.label) end)
    f.logs:SetItems(items,self.forgeJournalKey,function(item) CS:SelectForgeJournalLog(item.value) end)
    f.logEmpty:SetText(#items==0 and "No matching logs" or "")
end

function CS:SelectForgeJournalLog(key)
    local f=self.journalFrame; if not f then return end
    self.forgeJournalKey=key; f.cursor=nil; f.sessionKey=""; f.follow=true; f.chat:ScrollToBottom()
    self:HideChatHyperlinkTooltip("archive-log"); self:RefreshForgeJournal()
end

function CS:NavigateForgeJournal(action)
    local f=self.journalFrame; if not f then return end
    local entries=f.entries or {}; local count=#entries; local last=f.endIndex or count; local target=last
    if action=="first" then target=math.min(200,count)
    elseif action=="previous" then target=math.max(math.min(200,count),last-200)
    elseif action=="next" then target=math.min(count,last+200)
    elseif action=="latest" then target=count
    elseif action=="follow" then f.follow=not f.follow; target=f.follow and count or last end
    if action~="follow" then f.follow=action=="latest" end
    f.cursor=entryCursor(entries[target]); f.chat:ScrollToBottom()
    self:HideChatHyperlinkTooltip("archive-page"); self:RefreshForgeJournal()
end

function CS:UpdateJournalPosition()
    local f=self.journalFrame; if not f then return end
    local count=#(f.entries or {}); local last=f.endIndex or 0; local first=count>0 and math.max(1,last-199) or 0
    f.position:SetText("Entries "..first.."-"..last.." / "..count.." matching")
    f.followButton.text:SetText(f.follow and "Follow: on" or "Follow: off")
    for _,button in ipairs({f.first,f.previous}) do if first>1 then button:Enable() else button:Disable() end end
    if last<count then f.next:Enable() else f.next:Disable() end
    if last<count or count>0 and (not f.follow or (f.chat.GetCurrentScroll and f.chat:GetCurrentScroll() or 0)>0) then f.latest:Enable() else f.latest:Disable() end
end

function CS:RefreshForgeJournal()
    local f=self.journalFrame; if not f then return end
    if self.journalTimer then self.journalTimer:SetScript("OnUpdate",nil) end
    self.journalRefreshAt=nil
    local journal=self:GetForgeJournal(false); local key=self.forgeJournalKey or "all"
    local log=journal and journal.logs[key]
    if not log and journal then
        key=journal.logs.all and "all" or F.Keys(journal.logs)[1]
        log=key and journal.logs[key]; self.forgeJournalKey=key; f.cursor=nil; f.sessionKey=""
    end
    self.forgeJournalKey=log and key or nil
    f.select.text:SetText(log and log.name or "Choose log")
    f.pause.text:SetText(self.journalPaused and "Resume all" or "Pause all")
    f.record.text:SetText(self.forge.journal.enabled and "Recording: on" or "Recording: off")
    f.logRecord.text:SetText(log and log.enabled~=false and "Log: on" or "Log: off")
    for _,button in ipairs({f.logRecord,f.clear,f.copy,f.copyBB}) do if log then button:Enable() else button:Disable() end end
    local sessions=self:JournalSessions(key); local sessionLabel="All sessions"; local found=false
    for _,item in ipairs(sessions) do if item.value==(f.sessionKey or "") then sessionLabel=item.label; found=true end end
    if not found then f.sessionKey=""; f.cursor=nil end
    f.session.text:SetText(sessionLabel)
    local entries=self:JournalEntries(key,f.search:GetText(),f.sessionKey); f.entries=entries
    local last=#entries
    if not f.follow and f.cursor then
        last=math.min(200,#entries)
        for i,entry in ipairs(entries) do if entryCursor(entry)==f.cursor then last=i; break end end
    end
    f.endIndex=last; f.cursor=entryCursor(entries[last])
    local offset=f.chat.GetCurrentScroll and f.chat:GetCurrentScroll() or 0
    self:ApplyForgeFont(f.chat); f.chat:Clear()
    -- Bound viewer redraws independently of retention. Copy still includes every
    -- matching entry; opening or navigating a large archive paints at most 200.
    for i=math.max(1,last-199),last do
        local entry=entries[i]
        local rgb=entry.nativeBaseRGB or entry.rgb or {r=1,g=1,b=1}
        self:PaintChatMessage(f.chat,entry,self:FormatURLLinks(entry.text),rgb.r,rgb.g,rgb.b)
    end
    if not f.follow and offset>0 and f.chat.SetScrollOffset then f.chat:SetScrollOffset(offset) else f.chat:ScrollToBottom() end
    f.status:SetText(tostring(journal and journal.count or 0).." stored"..(not self.forge.journal.enabled and " / Recording off" or self.journalPaused and " / Paused" or " / Recording"))
    f.empty:SetText(#entries>0 and "" or not log and "No archived messages yet.\nUse Recording: on to start; it is off by default." or "No messages match this log, search and session.")
    self:RefreshJournalLogList(); self:UpdateJournalPosition()
end

function CS:LayoutForgeJournal()
    local f=self.journalFrame; if not f then return end
    local w,h=f:GetWidth(),f:GetHeight(); local left=222
    f.logs:SetHeight(math.max(120,h-150)); f.logs:UpdateRange(); f.logs:RenderItems()
    f.search:SetWidth(math.max(100,w-left-96)); f.select:SetWidth(math.max(110,w-left-326))
    f.select.text:SetWidth(f.select:GetWidth()-16)
    f.chat:SetWidth(math.max(200,w-left-16)); f.chat:SetHeight(math.max(120,h-212))
    f.status:SetWidth(198); f.position:SetWidth(math.max(180,w-left-24))
end

function CS:ShowForgeJournal()
    if not self.journalFrame then
        local f=CreateFrame("Frame","ChatSmithing_Journal",UIParent); self.journalFrame=f
        f.follow=true; f.sessionKey=""; f._csChromeScope="settings"
        f:SetWidth(980); f:SetHeight(560); f:SetPoint("CENTER",UIParent,"CENTER",0,0); f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true); f:EnableMouse(true); f:SetMovable(true)
        f:SetResizable(true); f:SetMinResize(820,420); f:SetMaxResize(1600,1100)
        f:SetScale(math.max(.3,math.min(1,(UIParent:GetWidth()-24)/980,(UIParent:GetHeight()-24)/560)))
        f.title=self:CreateLabel(f,"Chat archive",14,-12,400,"LEFT")
        f.drag=CreateFrame("Frame",nil,f); f.drag:SetHeight(32); f.drag:SetPoint("TOPLEFT",f,"TOPLEFT",0,0); f.drag:SetPoint("TOPRIGHT",f,"TOPRIGHT",-40,0); f.drag:EnableMouse(true)
        f.drag:SetScript("OnMouseDown",function() f:StartMoving() end); f.drag:SetScript("OnMouseUp",function() f:StopMovingOrSizing() end)
        local close=self:CreateButton(f,"X",24,20); close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-10,-10); close:SetScript("OnClick",function() f:Hide(); if CS._csHyperlinkTooltipOwner==f.chat then CS:HideChatHyperlinkTooltip("archive-close") end end)
        f.logFilter=self:ConfigButton(f,"All logs",198,24,function(button)
            CS:ForgeDropdown(button,{{label="All logs",value=""},{label="Chat types",value="type"},{label="Channels",value="channel"},{label="Catchers",value="catch"},{label="Combat",value="combat"}},f.logKind or "",function(kind) f.logKind=kind~="" and kind or nil; for _,choice in ipairs({{"","All logs"},{"type","Chat types"},{"channel","Channels"},{"catch","Catchers"},{"combat","Combat"}}) do if choice[1]==kind then f.logFilter.text:SetText(choice[2]) end end; CS:RefreshJournalLogList() end)
        end); f.logFilter:SetPoint("TOPLEFT",f,"TOPLEFT",12,-42)
        f.logSearch=self:CreateEditBox(f,198,24); f.logSearch:SetPoint("TOPLEFT",f,"TOPLEFT",12,-74)
        self:SetSimpleTooltip(f.logSearch,"Find a log","Type part of a log or channel name. The log list filters immediately.")
        f.logSearch.hint=self:ConfigText(f.logSearch,"Find a log...",11,"muted"); f.logSearch.hint:SetPoint("LEFT",f.logSearch,"LEFT",7,0); f.logSearch.hint:SetWidth(178); f.logSearch.hint:SetHeight(18)
        f.logSearch:SetScript("OnTextChanged",function(edit) if edit:GetText()=="" then edit.hint:Show() else edit.hint:Hide() end; CS:RefreshJournalLogList() end)
        f.logSearch:SetScript("OnEscapePressed",function(edit) edit:SetText(""); edit:ClearFocus(); CS:RefreshJournalLogList() end)
        f.logs=self:CreateConfigList(f); f.logs:SetWidth(200); f.logs:SetPoint("TOPLEFT",f,"TOPLEFT",12,-108); f.logs:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",12,42)
        f.logEmpty=self:ConfigText(f,"",11,"muted"); f.logEmpty:SetPoint("TOPLEFT",f.logs,"TOPLEFT",6,-8); f.logEmpty:SetWidth(185); f.logEmpty:SetHeight(28)
        f.select=self:ConfigButton(f,"Choose log",280,24); f.select:SetPoint("TOPLEFT",f,"TOPLEFT",222,-42)
        f.select:SetScript("OnClick",function(button)
            local journal=CS:GetForgeJournal(false); local choices={}
            for _,key in ipairs(F.Keys(journal and journal.logs or {})) do local log=journal.logs[key]; choices[#choices+1]={label=log.name.." ("..#log.entries..")",value=key} end
            CS:ForgeDropdown(button,choices,CS.forgeJournalKey or "all",function(key) CS:SelectForgeJournalLog(key) end)
        end)
        f.record=self:ConfigButton(f,"Recording: off",126,24,function() CS.forge.journal.enabled=not CS.forge.journal.enabled; CS:ApplyForgeJournal(); CS:RefreshForgeJournal() end); f.record:SetPoint("TOPRIGHT",f,"TOPRIGHT",-192,-42)
        self:SetSimpleTooltip(f.record,"Archive recording","Start or stop recording. Off by default. Existing logs remain readable. Whisper capture stays controlled by the separate privacy setting.")
        f.pause=self:ConfigButton(f,"Pause all",80,24,function() CS.journalPaused=not CS.journalPaused; if not CS.journalPaused then CS.journalActive=false end; CS:RefreshForgeJournal() end); f.pause:SetPoint("TOPRIGHT",f,"TOPRIGHT",-106,-42)
        f.options=self:ConfigButton(f,"Options",88,24,function() f:Hide(); CS:SetControlPage("journal"); CS:ShowControlCenter() end); f.options:SetPoint("TOPRIGHT",f,"TOPRIGHT",-12,-42)
        local searchLabel=self:ConfigText(f,"Search",12); searchLabel:SetPoint("TOPLEFT",f,"TOPLEFT",222,-80); searchLabel:SetWidth(50); searchLabel:SetHeight(20)
        f.search=self:CreateEditBox(f,300,24); f.search:SetPoint("TOPLEFT",f,"TOPLEFT",276,-74); f.search:SetPoint("TOPRIGHT",f,"TOPRIGHT",-42,-74)
        f.search:SetScript("OnEnterPressed",function(edit) edit:ClearFocus(); CS:RefreshForgeJournal() end)
        f.search:SetScript("OnTextChanged",function() f.cursor=nil; if f.chat then f.chat:ScrollToBottom() end; CS:ScheduleJournalRefresh(.15) end)
        f.search:SetScript("OnEscapePressed",function(edit) edit:SetText(""); edit:ClearFocus(); f.cursor=nil; CS:RefreshForgeJournal() end)
        self:SetSimpleTooltip(f.search,"Search messages in this log","Filters while typing. Searches all stored entries in the selected session. Escape or X clears the search.")
        local searchClear=self:ConfigButton(f,"X",24,24,function() f.search:SetText(""); f.search:ClearFocus(); f.cursor=nil; CS:RefreshForgeJournal() end); searchClear:SetPoint("TOPRIGHT",f,"TOPRIGHT",-12,-74)
        f.session=self:ConfigButton(f,"All sessions",210,24,function(button) CS:ForgeDropdown(button,CS:JournalSessions(CS.forgeJournalKey),f.sessionKey or "",function(value) f.sessionKey=value; f.cursor=nil; f.chat:ScrollToBottom(); CS:RefreshForgeJournal() end) end); f.session:SetPoint("TOPLEFT",f,"TOPLEFT",222,-106)
        f.logRecord=self:ConfigButton(f,"Log: on",92,24,function() local j=CS:GetForgeJournal(false); local log=j and j.logs[CS.forgeJournalKey]; if log then log.enabled=log.enabled==false; CS:RefreshForgeJournal() end end); f.logRecord:SetPoint("LEFT",f.session,"RIGHT",6,0)
        self:SetSimpleTooltip(f.logRecord,"Record this log","Pause or resume only the selected log. Global recording and whisper privacy still apply.")
        f.clear=self:ConfigButton(f,"Clear log",74,24,function() local key=CS.forgeJournalKey; if not key then return end; CS:ConfirmConfigAction("Clear archive log","Clear the stored entries in "..f.select.text:GetText().."? Other logs and chat tabs are retained.",function() CS:ClearForgeJournal(key) end) end); f.clear:SetPoint("LEFT",f.logRecord,"RIGHT",6,0)
        f.copy=self:ConfigButton(f,"Copy",58,24,function() CS:ShowForgeText("Copy archive",CS:ExportForgeJournal(CS.forgeJournalKey,f.search:GetText(),nil,f.sessionKey),true) end); f.copy:SetPoint("LEFT",f.clear,"RIGHT",6,0)
        f.copyBB=self:ConfigButton(f,"BBCode",78,24,function() CS:ShowForgeText("Copy archive as BBCode",CS:ExportForgeJournal(CS.forgeJournalKey,f.search:GetText(),"bbcode",f.sessionKey),true) end); f.copyBB:SetPoint("LEFT",f.copy,"RIGHT",6,0)
        self:SetSimpleTooltip(f.copy,"Copy matching messages","Includes every match in this log and session, across all pages.")
        f.chat=CreateFrame("ScrollingMessageFrame",nil,f); f.chat:SetPoint("TOPLEFT",f,"TOPLEFT",222,-142); f.chat:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-16,70)
        f.chat:SetMaxLines(200); f.chat:SetFontObject(ChatFontNormal); f.chat:SetJustifyH("LEFT"); f.chat:SetFading(false); f.chat:SetHyperlinksEnabled(true); f.chat:EnableMouse(true); f.chat:EnableMouseWheel(true)
        f.chat:SetScript("OnMouseWheel",function(chat,delta)
            CS:HideChatHyperlinkTooltip("archive-scroll")
            if IsControlKeyDown and IsControlKeyDown() then CS:NavigateForgeJournal(delta>0 and "previous" or "next"); return end
            if delta>0 then f.follow=false end
            for i=1,3 do if delta>0 then chat:ScrollUp() else chat:ScrollDown() end end; CS:UpdateJournalPosition()
        end)
        f.chat:SetScript("OnHyperlinkEnter",function(owner,link,text) CS:ShowChatHyperlinkTooltip(owner,link,text) end)
        f.chat:SetScript("OnHyperlinkLeave",function() CS:HideChatHyperlinkTooltip("archive-leave") end)
        f.chat:SetScript("OnHyperlinkClick",function(owner,link,text,button) CS:HandleChatHyperlink(link,text,button,owner) end)
        f.empty=self:ConfigText(f,"",12,"muted"); f.empty:SetPoint("CENTER",f.chat,"CENTER",0,0); f.empty:SetWidth(420); f.empty:SetHeight(64)
        f.status=self:ConfigText(f,"",11,"muted"); f.status:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",14,14); f.status:SetHeight(24)
        f.position=self:ConfigText(f,"",11,"muted"); f.position:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",222,43); f.position:SetHeight(20)
        local previous
        for _,spec in ipairs({{"first","First",50},{"previous","Previous",72},{"next","Next",56},{"latest","Latest",64},{"follow","Follow: on",100}}) do
            local action=spec[1]; local button=self:ConfigButton(f,spec[2],spec[3],24,function() CS:NavigateForgeJournal(action) end)
            if previous then button:SetPoint("LEFT",previous,"RIGHT",6,0) else button:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",222,12) end
            previous=button; if action=="follow" then f.followButton=button else f[action]=button end
        end
        self:SetSimpleTooltip(f.followButton,"Follow newest messages","Turning this off keeps your place as new messages arrive. Latest resumes following. Ctrl+wheel moves between groups of 200 entries.")
        f.resize=CreateFrame("Frame",nil,f); f.resize:SetWidth(16); f.resize:SetHeight(16); f.resize:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-2,2); f.resize:EnableMouse(true)
        local grip=f.resize:CreateTexture(nil,"ARTWORK"); grip:SetAllPoints(f.resize); grip:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        f.resize:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then f:StartSizing("BOTTOMRIGHT") end end)
        f.resize:SetScript("OnMouseUp",function() f:StopMovingOrSizing(); CS:LayoutForgeJournal() end)
        f:SetScript("OnSizeChanged",function() CS:LayoutForgeJournal() end)
        f:SetScript("OnHide",function() f.search:ClearFocus(); f.logSearch:ClearFocus(); if CS.journalTimer then CS.journalTimer:SetScript("OnUpdate",nil) end; CS.journalRefreshAt=nil; if CS._csHyperlinkTooltipOwner==f.chat then CS:HideChatHyperlinkTooltip("archive-close") end end)
        self:RegisterEscapeMenu(f)
    end
    local f=self.journalFrame; local theme=self:GetForgeUITheme(); self:ApplyBackdrop(f,theme.bg,theme.activeBorder); self:ApplyBackdrop(f.logs,{.02,.031,.045,1},theme.border); f:Show(); self:LayoutForgeJournal(); self:RefreshForgeJournal()
end
