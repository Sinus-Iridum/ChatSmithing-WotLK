-- Original 30300 catalog; all-at-once menu by default, optional pages.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS.clientEmoteFallback={"AGREE","AMAZE","ANGRY","APOLOGIZE","APPLAUD","BASHFUL","BECKON","BEG","BITE","BLEED","BLINK","BLUSH","BONK","BORED","BOUNCE","BRB","BOW","BURP","BYE","CACKLE","CHEER","CHICKEN","CHUCKLE","CLAP","CONFUSED","CONGRATULATE","COUGH","COWER","CRACK","CRINGE","CRY","CURIOUS","CURTSEY","DANCE","DRINK","DROOL","EAT","EYE","FART","FIDGET","FLEX","FROWN","GASP","GAZE","GIGGLE","GLARE","GLOAT","GREET","GRIN","GROAN","GROVEL","GUFFAW","HAIL","HAPPY","HELLO","HUG","HUNGRY","KISS","KNEEL","LAUGH","LAYDOWN","MASSAGE","MOAN","MOON","MOURN","NO","NOD","NOSEPICK","PANIC","PEER","PLEAD","POINT","POKE","PRAY","ROAR","ROFL","RUDE","SALUTE","SCRATCH","SEXY","SHAKE","SHOUT","SHRUG","SHY","SIGH","SIT","SLEEP","SNARL","SPIT","STARE","SURPRISED","SURRENDER","TALK","TALKEX","TALKQ","TAP","THANK","THREATEN","TIRED","VICTORY","WAVE","WELCOME","WHINE","WHISTLE","WORK","YAWN","BOGGLE","CALM","COLD","COMFORT","CUDDLE","DUCK","INSULT","INTRODUCE","JK","LICK","LISTEN","LOST","MOCK","PONDER","POUNCE","PRAISE","PURR","PUZZLE","RAISE","READY","SHIMMY","SHIVER","SHOO","SLAP","SMIRK","SNIFF","SNUB","SOOTHE","STINK","TAUNT","TEASE","THIRSTY","VETO","SNICKER","TICKLE","STAND","VIOLIN","SMILE","RASP","GROWL","BARK","PITY","SCARED","FLOP","LOVE","MOO","COMMEND","TRAIN","HELPME","INCOMING","OPENFIRE","CHARGE","FLEE","ATTACKMYTARGET","OOM","FOLLOW","WAIT","FLIRT","HEALME","JOKE","WINK","PAT","GOLFCLAP","MOUNTSPECIAL","BLAME","BLANK","BRANDISH","BREATH","DISAGREE","DOUBT","EMBARRASS","ENCOURAGE","ENEMY","EYEBROW","HIGHFIVE","ABSENT","ARM","AWE","BACKPACK","BADFEELING","CHALLENGE","CHUG","DING","FACEPALM","FAINT","GO","GOING","GLOWER","HEADACHE","HICCUP","HISS","HOLDHAND","HURRY","IDEA","JEALOUS","LUCK","MAP","MERCY","MUTTER","NERVOUS","OFFER","PET","PINCH","PROUD","PROMISE","PULSE","PUNCH","POUT","REGRET","REVENGE","ROLLEYES","RUFFLE","SAD","SCOFF","SCOLD","SCOWL","SEARCH","SHAKEFIST","SHIFTY","SHUDDER","SIGNAL","SILENCE","SING","SMACK","SNEAK","SNEEZE","SNORT","SQUEAL","SUSPICIOUS","THINK","TRUCE","TWIDDLE","WARN","SNAP","CHARM","COVEREARS","CROSSARMS","LOOK","OBJECT","SWEAT","YW"}
local favorites={"WAVE","SALUTE","CHEER","APPLAUD","DANCE","LAUGH","BOW","POINT","YES","NO","CHICKEN","CRY","KISS","RUDE","TALK","STAND","SIT","SLEEP"}
-- Estimated convenience preset, informed by player self-reports. There are no
-- reliable population frequency statistics; this is not a measured ranking.
local common={"WAVE","THANK","DANCE","LAUGH","HUG","CHEER","BOW","SALUTE","KISS","APPLAUD","CONGRATULATE","HELLO","BYE","NOD","NO","POINT","SMILE","JOKE","TRAIN"}
local commonRank={}; for i,token in ipairs(common) do commonRank[token]=i end
local speechFallback={"HELPME","INCOMING","CHARGE","FLEE","ATTACKMYTARGET","OOM","FOLLOW","WAIT","HEALME","CHEER","OPENFIRE","RASP","HELLO","BYE","NOD","NO","THANK","WELCOME","CONGRATULATE","FLIRT","JOKE","TRAIN"}

function CS:BuildClientEmoteCatalog()
    if self.clientEmoteCatalog then return self.clientEmoteCatalog,self.clientVoiceCatalog end
    local byToken={}
    for key,token in pairs(_G) do
        local id=type(key)=="string" and key:match("^EMOTE(%d+)_TOKEN$")
        if id and type(token)=="string" and token:match("^[A-Z_]+$") and token~="UNUSED" then
            local alias=_G["EMOTE"..id.."_CMD1"]
            local label=type(alias)=="string" and alias:gsub("^/","") or token:lower()
            if not byToken[token] then byToken[token]={label=label,value=token,kind="emote"} end
        end
    end
    if not next(byToken) then
        for _,token in ipairs(self.clientEmoteFallback or favorites) do byToken[token]={label=token:lower(),value=token,kind="emote"} end
    end
    local emotes={}; for _,entry in pairs(byToken) do emotes[#emotes+1]=entry end
    local function alpha(a,b) local al,bl=F.Lower(a.label),F.Lower(b.label); if al==bl then return a.value<b.value end; return al<bl end
    table.sort(emotes,alpha)
    local voices,seen={},{}
    for _,token in ipairs(TextEmoteSpeechList or speechFallback) do if byToken[token] and not seen[token] then voices[#voices+1]=byToken[token]; seen[token]=true end end
    table.sort(voices,alpha)
    self.clientEmoteByToken=byToken
    self.clientEmoteCatalog,self.clientVoiceCatalog=emotes,voices
    return emotes,voices
end

function CS:GetEmoteUsage(create)
    if type(ChatSmithingDB)~="table" then return end
    local root=ChatSmithingDB.emoteUsage
    if root==nil and create then root={}; ChatSmithingDB.emoteUsage=root end
    if type(root)~="table" then return end
    local key=self:GetCharacterKey(); local state=root[key]
    if state==nil and create then
        local n=0; for _ in pairs(root) do n=n+1; if n>=64 then return end end
        state={counts={}}; root[key]=state
    end
    if type(state)~="table" or type(state.counts)~="table" then return end
    return state
end

local function uses(state,token)
    local n=state and state.counts[token]
    return type(n)=="number" and n==n and n>0 and math.min(n,1000000000) or 0
end
function CS:RecordEmoteUse(token)
    if not self.forge or self.forge.appearance.emoteOrder~="personal" or type(token)~="string" then return end
    if not self.clientEmoteByToken then self:BuildClientEmoteCatalog() end
    token=token:upper(); if not self.clientEmoteByToken[token] then return end
    local state=self:GetEmoteUsage(true); if not state then return end
    state.counts[token]=math.min(1000000000,uses(state,token)+1)
    self.emoteUsageRevision=(self.emoteUsageRevision or 0)+1
end
function CS:ResetEmoteUsage()
    local root=ChatSmithingDB and ChatSmithingDB.emoteUsage
    if type(root)=="table" then root[self:GetCharacterKey()]=nil end
    self.emoteUsageRevision=(self.emoteUsageRevision or 0)+1; self.emoteOrderCache=nil
end
function CS:InstallEmoteUsageObserver()
    if self.emoteUsageHooked or type(DoEmote)~="function" or type(hooksecurefunc)~="function" then return end
    -- Native slash commands, voice/emote menus, macros and CS buttons all reach
    -- this function. Observing it once also catches silent animation emotes.
    hooksecurefunc("DoEmote",function(token) CS:RecordEmoteUse(token) end)
    self.emoteUsageHooked=true
end
function CS:OrderedEmoteEntries(category)
    local emotes,voices=self:BuildClientEmoteCatalog(); local source=category=="voice" and voices or emotes
    local mode=self.forge.appearance.emoteOrder or "alphabetical"
    if mode=="alphabetical" then return source end
    local key=mode..":"..self:GetCharacterKey()..":"..tostring(mode=="personal" and self.emoteUsageRevision or 0)
    self.emoteOrderCache=self.emoteOrderCache or {}; local cached=self.emoteOrderCache[category]
    if cached and cached.key==key and cached.source==source then return cached.entries end
    local state=mode=="personal" and self:GetEmoteUsage(false); local ordered={}
    for i,entry in ipairs(source) do ordered[i]=entry end
    table.sort(ordered,function(a,b)
        if mode=="personal" then local ac,bc=uses(state,a.value),uses(state,b.value); if ac~=bc then return ac>bc end
        else local ar,br=commonRank[a.value] or 1000,commonRank[b.value] or 1000; if ar~=br then return ar<br end end
        local al,bl=F.Lower(a.label),F.Lower(b.label); if al==bl then return a.value<b.value end; return al<bl
    end)
    self.emoteOrderCache[category]={key=key,source=source,entries=ordered}; return ordered
end

function CS:ApplyCustomEmoteMenuTheme()
    local m=self.customEmoteMenu; if not m then return end
    local p=self:GetChromePalette("chat"); self:ApplyBackdrop(m,self:GetTheme().bg,p.buttonBorder)
    for _,b in ipairs(m._csButtons or {}) do self:StyleChromeButton(b,b._csHover or false) end
    for _,b in pairs(m.categories or {}) do self:StyleChromeButton(b,b.category==m.category) end
    if m.title then self:SetChromeText(m.title,"title",m) end
    for _,header in ipairs(m._csHeaders or {}) do
        self:SetChromeText(header.text,"title",header)
        for _,line in ipairs({header.l1 or false,header.l2 or false}) do if line then line:SetVertexColor(p.buttonBorder[1],p.buttonBorder[2],p.buttonBorder[3],.86) end end
    end
end

function CS:EmoteMenuEntries(category)
    if category=="emotes" or category=="voice" then return self:OrderedEmoteEntries(category) end
    local entries={}
    for _,language in ipairs(self:GetPlayerLanguages()) do entries[#entries+1]={label=language,value=language,kind="language"} end
    for _,spec in ipairs({{"Roll","/roll"},{"Ready check","/readycheck"},{"AFK","/afk"},{"DND","/dnd"},{"Emote text","/me "},{"Raid warning","/rw "},{"Assist","/assist"},{"Follow","/follow"},{"Invite","/invite "},{"Who","/who "},{"Trade","/trade"},{"Duel","/duel"},{"Inspect","/inspect"},{"Target","/target "},{"Focus","/focus"},{"Clear focus","/clearfocus"},{"Played","/played"},{"Reload","/reload"},{"Camp","/camp"},{"Logout","/logout"},{"Macros","/macro"},{"Calendar","/calendar"},{"Help","/help"}}) do
        entries[#entries+1]={label=spec[1],value=spec[2],kind="command"}
    end
    return entries
end

function CS:FitControlLabel(button,label)
    if not button.text then return end
    button.text:SetWidth(math.max(8,button:GetWidth()-8)); button.text:SetHeight(18); button.text:SetText(label)
    if button.text.GetStringWidth then
        local available=math.max(8,button:GetWidth()-8); local shown=label
        for i=1,150 do
            if button.text:GetStringWidth()<=available or #shown<=1 then break end
            shown=shown:gsub("[\1-\127\194-\244][\128-\191]*$",""); button.text:SetText(shown..".")
        end
    end
end

function CS:RenderPagedEmoteMenu()
    local frame=self.customEmoteMenu; frame:SetScale(1)
    for _,header in ipairs(frame._csHeaders or {}) do header:Hide() end
    for _,button in pairs(frame.categories) do button:Show() end
    frame.prev:Show(); frame.next:Show(); frame.status:Show()
    local m=self.customEmoteMenu; if not m then return end
    local width=math.max(230,math.min(860,UIParent:GetWidth()-24)); local height=math.max(170,math.min(520,UIParent:GetHeight()-24))
    m:SetWidth(width); m:SetHeight(height)
    local cols=math.max(1,math.floor((width-24)/104)); local bw=(width-24-(cols-1)*6)/cols
    local rows=math.max(1,math.floor((height-112)/26)); local count=rows*cols
    local entries=self:EmoteMenuEntries(m.category); local pages=math.max(1,math.ceil(#entries/count))
    m.page=math.floor(F.Clamp(m.page or 1,1,pages)); m.pageCount=pages
    m.title:SetText("Emotes, voice & shortcuts"); m.status:SetText(tostring(m.page).." / "..pages.."   ("..#entries..")")
    local categories=self.frameDB.emoteShortcutsTop and {"shortcuts","emotes","voice"} or {"emotes","voice","shortcuts"}
    local names={emotes="Emotes",voice="Voice",shortcuts="Languages & shortcuts"}
    for i,key in ipairs(categories) do local b=m.categories[key]; b:ClearAllPoints(); b:SetWidth((width-24)/3-4); b:SetPoint("TOPLEFT",m,"TOPLEFT",12+(i-1)*(width-24)/3,-36); self:FitControlLabel(b,names[key]) end
    for _,b in ipairs(m._csButtons) do b:Hide() end
    local first=(m.page-1)*count+1
    for slot=1,count do
        local entry=entries[first+slot-1]; if not entry then break end
        local b=m._csButtons[slot]
        if not b then
            b=self:CreateButton(m,"",bw,22); m._csButtons[slot]=b
            b:SetScript("OnClick",function(owner)
                local e=owner.entry
                if e.kind=="emote" then CS:DoEmoteToken(e.value)
                elseif e.kind=="language" then CS:SetForgeInputLanguage(e.value)
                else CS:SendMacroText(e.value) end
            end)
        end
        b.entry=entry; b._csEmoteToken=entry.kind=="emote" and entry.value or nil
        b:SetWidth(bw); b:SetHeight(22); b:ClearAllPoints(); b:SetPoint("TOPLEFT",m,"TOPLEFT",12+((slot-1)%cols)*(bw+6),-72-math.floor((slot-1)/cols)*26)
        self:FitControlLabel(b,entry.label); b:Show()
        self:SetSimpleTooltip(b,entry.label,entry.kind=="language" and "Use this language for chat." or (entry.kind=="emote" and "Play this emote." or "Prepare this command in the editbox."))
    end
    if m.page>1 then m.prev:Enable() else m.prev:Disable() end
    if m.page<pages then m.next:Enable() else m.next:Disable() end
    self:ApplyCustomEmoteMenuTheme()
    self:PositionClientEmoteMenu()
end

-- Compute parent-space bounds before anchoring a scaled menu. The legacy clamp
-- shrinks dimensions in place; that would cut buttons off an all-at-once grid.
function CS:PositionClientEmoteMenu()
    local m=self.customEmoteMenu; if not m then return end
    local sw,sh=UIParent:GetWidth(),UIParent:GetHeight(); local scale=m:GetScale()
    local width,height=m:GetWidth()*scale,m:GetHeight()*scale
    local anchor=m.anchor or UIParent
    local ratio=anchor.GetEffectiveScale and anchor:GetEffectiveScale()/UIParent:GetEffectiveScale() or 1
    local al=(anchor.GetLeft and anchor:GetLeft() or 0)*ratio
    local ar=(anchor.GetRight and anchor:GetRight() or 0)*ratio
    local at=(anchor.GetTop and anchor:GetTop() or sh)*ratio
    local ab=(anchor.GetBottom and anchor:GetBottom() or 0)*ratio
    local x=ar+5; if x+width>sw-8 then x=al-width-5 end
    x=math.max(8,math.min(sw-width-8,x))
    local y=at; if y-height<8 then y=ab+height end
    y=math.max(height+8,math.min(sh-8,y))
    m:ClearAllPoints(); m:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x/scale,y/scale)
    m._csScreenBounds={x=x,y=y,width=width,height=height}
end

function CS:RenderAllEmoteMenu()
    local m=self.customEmoteMenu
    for _,button in pairs(m.categories) do button:Hide() end
    m.prev:Hide(); m.next:Hide(); m.status:Hide()
    for _,button in ipairs(m._csButtons) do button:Hide() end
    for _,header in ipairs(m._csHeaders or {}) do header:Hide() end
    local names={emotes="Emotes",voice="Voice emotes",shortcuts="Languages and shortcuts"}
    local order=self.frameDB.emoteShortcutsTop and {"shortcuts","emotes","voice"} or {"emotes","voice","shortcuts"}
    local entries={}; for _,key in ipairs(order) do entries[key]=self:EmoteMenuEntries(key) end
    local sw,sh=UIParent:GetWidth()-24,UIParent:GetHeight()-24
    local cols,width,height,scale=10,0,0,0
    -- Prefer the familiar ten-column grid when it fits at normal scale. More
    -- columns can keep every entry visible on a smaller or wider screen.
    for candidate=10,20 do
        local w=24+candidate*82-6; local h=38+8
        for _,key in ipairs(order) do h=h+30+math.ceil(#entries[key]/candidate)*22 end
        local fit=math.min(1,sw/w,sh/h)
        if fit>scale+.00001 then cols,width,height,scale=candidate,w,h,fit end
        if scale>=1 then break end
    end
    m:SetWidth(width); m:SetHeight(height); m:SetScale(scale)
    m.title:SetText("Emotes, voice & shortcuts"); m.page=1; m.pageCount=1
    m.allHeaders=m.allHeaders or {}; local y=-38; local slot=0
    for _,key in ipairs(order) do
        local header=m.allHeaders[key]
        if not header then header=self:CreateEmoteMenuHeader(m,names[key],12,y,width-24); m.allHeaders[key]=header end
        header:ClearAllPoints(); header:SetPoint("TOPLEFT",m,"TOPLEFT",12,y); header:SetWidth(width-24); header:Show()
        local half=header.text:GetStringWidth()/2+12
        header.l1:ClearAllPoints(); header.l1:SetPoint("LEFT",header,"LEFT",0,0); header.l1:SetPoint("RIGHT",header,"CENTER",-half,0)
        header.l2:ClearAllPoints(); header.l2:SetPoint("LEFT",header,"CENTER",half,0); header.l2:SetPoint("RIGHT",header,"RIGHT",0,0)
        y=y-24
        for i,entry in ipairs(entries[key]) do
            slot=slot+1; local button=m._csButtons[slot]
            if not button then
                button=self:CreateButton(m,"",76,18); m._csButtons[slot]=button
                button:SetScript("OnClick",function(owner)
                    local e=owner.entry
                    if e.kind=="emote" then CS:DoEmoteToken(e.value)
                    elseif e.kind=="language" then CS:SetForgeInputLanguage(e.value)
                    else CS:SendMacroText(e.value) end
                end)
            end
            button.entry=entry; button._csEmoteToken=entry.kind=="emote" and entry.value or nil
            button:SetWidth(76); button:SetHeight(18); button:ClearAllPoints()
            button:SetPoint("TOPLEFT",m,"TOPLEFT",12+((i-1)%cols)*82,y-math.floor((i-1)/cols)*22)
            self:FitControlLabel(button,entry.label); button:Show()
            self:SetSimpleTooltip(button,entry.label,entry.kind=="language" and "Use this language for chat." or (entry.kind=="emote" and "Play this emote." or "Prepare this command in the editbox."))
        end
        y=y-math.ceil(#entries[key]/cols)*22-6
    end
    m._csAllEntries=slot; m._csAllColumns=cols
    self:ApplyCustomEmoteMenuTheme(); self:PositionClientEmoteMenu()
end

function CS:RenderClientEmoteMenu()
    local m=self.customEmoteMenu; if not m then return end
    m._csMenuLayout=self.forge.appearance.emoteLayout=="pages" and "pages" or "all"
    if m._csMenuLayout=="pages" then self:RenderPagedEmoteMenu() else self:RenderAllEmoteMenu() end
    local close=self.forge.appearance.emoteCloseButton
    if close then m.close:Show() else m.close:Hide() end
    m.title:SetWidth(math.max(100,m:GetWidth()-(close and 52 or 24)))
end

function CS:OpenCustomEmoteMenu(anchor)
    if self.customEmoteMenu and self.customEmoteMenu:IsShown() then self:HideCustomEmoteMenu(); return end
    if not self.customEmoteMenu then
        local m=CreateFrame("Frame","ChatSmithing_CustomEmoteMenu",UIParent); self.customEmoteMenu=m
        m:SetFrameStrata("DIALOG"); m:SetFrameLevel(110); m:EnableMouse(true); m:SetClampedToScreen(true)
        m._csButtons={}; m.categories={}; m.category=self.frameDB.emoteShortcutsTop and "shortcuts" or "emotes"
        m.title=self:CreateText(m,"","LEFT"); m.title:SetPoint("TOPLEFT",m,"TOPLEFT",12,-10); m.title:SetHeight(20)
        local close=self:CreateButton(m,"X",24,20); m.close=close; close:SetPoint("TOPRIGHT",m,"TOPRIGHT",-8,-8); close:SetScript("OnClick",function() CS:HideCustomEmoteMenu() end); close:Hide()
        for _,key in ipairs({"emotes","voice","shortcuts"}) do
            local b=self:CreateButton(m,"",100,24); m.categories[key]=b; b.category=key
            b:SetScript("OnClick",function(owner) m.category=owner.category; m.page=1; CS:RenderClientEmoteMenu() end)
        end
        m.prev=self:CreateButton(m,"Prev",52,22); m.prev:SetPoint("BOTTOMLEFT",m,"BOTTOMLEFT",12,8)
        m.next=self:CreateButton(m,"Next",52,22); m.next:SetPoint("BOTTOMRIGHT",m,"BOTTOMRIGHT",-12,8)
        m.prev:SetScript("OnClick",function() m.page=(m.page or 1)-1; CS:RenderClientEmoteMenu() end)
        m.next:SetScript("OnClick",function() m.page=(m.page or 1)+1; CS:RenderClientEmoteMenu() end)
        m.status=self:CreateText(m,"","CENTER"); m.status:SetPoint("BOTTOM",m,"BOTTOM",0,10); m.status:SetHeight(18)
        self:RegisterEscapeMenu(m)
    end
    local m=self.customEmoteMenu; m.anchor=anchor or UIParent
    self:DismissTransientMenus(); self:InstallWorldClickEmoteCloseHook()
    local edit=GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if edit and edit.HookScript and not edit._csEmoteEscape then edit._csEmoteEscape=true; edit:HookScript("OnEscapePressed",function() CS:HideCustomEmoteMenu() end) end
    m:Show(); self:RenderClientEmoteMenu()
end

local initialize=CS.Initialize
function CS:Initialize(...)
    local result=initialize(self,...); self:InstallEmoteUsageObserver(); return result
end

local apply=CS.ApplyForgeSettings
function CS:ApplyForgeSettings(...)
    local result=apply(self,...)
    if self.customEmoteMenu and self.customEmoteMenu:IsShown() then self:RenderClientEmoteMenu() end
    return result
end
