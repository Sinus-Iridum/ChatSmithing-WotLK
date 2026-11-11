-- Optional client-facing presentation. No replacement of Blizzard send/Enter handlers.
local CS,F=ChatSmithing,ChatSmithing.Forge
local defaults={bubbles=false,bubbleFont=false,bubbleSize=12,bubbleBorder=false,bubbleAlpha=1,bubbleShort=false,
    bubbleIcons=false,nativeSticky=false,broker=true,itemIcons=false,spellIcons=false,achievementIcons=false,
    itemDetails=false,inviteLinks=false,inviteWords="invite,inv",motdDelay=0,saveSent=false,addonTraffic=false,rememberChannels=false}
CS.defaults.profiles.Default.forge.compat=F.Copy(defaults)

function CS:ApplyForgeCompatibility()
    F.Merge(self.forge.compat,defaults)
    local c=self.forge.compat
    self.nativeStickySaved=self.nativeStickySaved or {}
    if c.nativeSticky and ChatTypeInfo then
        for key,info in pairs(ChatTypeInfo) do
            if type(info)=="table" and info.sticky~=nil then
                local value=self.forge.input.stickyModes[key]
                if value==nil then value=self.forge.input.sticky end
                local desired=value and 1 or 0
                if not self.nativeStickySaved[key] then self.nativeStickySaved[key]={previous=info.sticky} end
                info.sticky=desired; self.nativeStickySaved[key].applied=desired
            end
        end
    else
        for key,saved in pairs(self.nativeStickySaved) do
            if ChatTypeInfo and ChatTypeInfo[key] and ChatTypeInfo[key].sticky==saved.applied then ChatTypeInfo[key].sticky=saved.previous end
        end
        self.nativeStickySaved={}
    end
    if c.bubbles then
        if not self.bubbleScanner then
            local f=CreateFrame("Frame"); self.bubbleScanner=f
            f:SetScript("OnUpdate",function(owner,elapsed)
                owner.elapsed=(owner.elapsed or 0)+elapsed
                if owner.elapsed<0.2 then return end; owner.elapsed=0; CS:UpdateForgeBubbles()
            end)
        end
        self.bubbleScanner:Show()
    else
        if self.bubbleScanner then self.bubbleScanner:Hide() end
        self:RestoreForgeBubbles()
    end
    self:RegisterForgeBroker()
end

function CS:PratOwnsChatBubbles()
    local addon=Prat and (Prat.Addon or Prat)
    if not addon or type(addon.GetModule)~="function" then return false end
    local ok,module=pcall(addon.GetModule,addon,"Bubbles",true)
    if not ok or not module or type(module.IsEnabled)~="function" then return false end
    local enabled,active=pcall(module.IsEnabled,module)
    if not enabled or not active or active==0 then return false end
    if module.update and module.update.IsShown then
        local checked,shown=pcall(module.update.IsShown,module.update)
        if checked then return shown~=nil and shown~=false and shown~=0 end
    end
    local profile=module.db and module.db.profile
    if profile then return not not (profile.shorten or profile.color or profile.format or profile.icons or profile.font) end
    return false
end
function CS:GetBubbleControllerStatus()
    if self:PratOwnsChatBubbles() then return "Prat controls chat bubbles. CS pauses its bubble changes while Prat's Bubbles module is active. Disable that Prat module to use CS styling." end
    if self.forge and self.forge.compat.bubbles then return "ChatSmithing controls chat bubbles. Its font, wrapping, raid-icon and surface options apply below." end
    return "CS bubble styling is off. Blizzard and any other active bubble add-on keep control. Enable Style native chat bubbles to use CS." 
end

local function sameBubbleValues(a,b)
    if not a or not b then return false end
    if type(a[1])=="string" and type(b[1])=="string" and (a.n==2 or a.n==3) and (b.n==2 or b.n==3) then
        local size=a[2]==b[2] or type(a[2])=="number" and type(b[2])=="number" and math.abs(a[2]-b[2])<.000001
        return a[1]:lower():gsub("/","\\")==b[1]:lower():gsub("/","\\") and size and (a[3] or "")== (b[3] or "")
    end
    if a.n~=b.n then return false end
    for i=1,a.n do
        if a[i]~=b[i] and not (type(a[i])=="number" and type(b[i])=="number" and math.abs(a[i]-b[i])<.000001) then return false end
    end
    return true
end
local function bubbleValues(...)
    return {n=select("#",...),...}
end
local function readBubbleProperty(region,getter)
    if not region[getter] then return nil end
    local result=bubbleValues(pcall(region[getter],region))
    if not result[1] then return nil end
    local value={n=result.n-1};for i=2,result.n do value[i-1]=result[i] end
    if getter=="CanWordWrap" then value={n=1,(value[1]==true or value[1]==1) and 1 or 0} end
    return value
end
local function restoreBubbleProperty(region,state,key)
    local property=state.props and state.props[key];if not property then return end
    local current=readBubbleProperty(region,property.get)
    if sameBubbleValues(current,property.applied) and region[property.set] then pcall(region[property.set],region,unpack(property.original,1,property.original.n)) end
    state.props[key]=nil
end
local function applyBubbleProperty(region,state,key,getter,setter,...)
    if not region[getter] or not region[setter] then return end
    local desired=bubbleValues(...);local current=readBubbleProperty(region,getter);if not current then return end
    state.props=state.props or {};local property=state.props[key]
    if not property or property.applied and not sameBubbleValues(current,property.applied) then
        local original=current
        if getter=="CanWordWrap" then local ok,value=pcall(region[getter],region);if ok then original=bubbleValues(value) end end
        property={original=original,get=getter,set=setter};state.props[key]=property
    end
    if not sameBubbleValues(current,desired) then
        local ok,result=pcall(region[setter],region,unpack(desired,1,desired.n))
        if not ok or result==false then return end
    end
    property.applied=readBubbleProperty(region,getter)
end
local function baseBubbleProperty(region,state,key,getter)
    local current=readBubbleProperty(region,getter)
    local property=state.props and state.props[key]
    return property and sameBubbleValues(current,property.applied) and property.original or current
end
function CS:RestoreForgeBubbles()
    for _,saved in pairs(self.forgeBubbles or {}) do
        for region,state in pairs(saved) do
            local keys={};for key in pairs(state.props or {}) do keys[#keys+1]=key end
            for _,key in ipairs(keys) do restoreBubbleProperty(region,state,key) end
            if state.changedText and region.GetText and region:GetText()==state.changedText then region:SetText(state.originalText) end
        end
    end
    self.forgeBubbles=setmetatable({},{__mode="k"})
end
local raidIcons={star=1,circle=2,diamond=3,triangle=4,moon=5,square=6,cross=7,skull=8}
local function bubbleTexture(region)
    local texture=region.GetTexture and region:GetTexture()
    return type(texture)=="string" and texture:lower():gsub("/","\\"):gsub("%.blp$","") or ""
end
function CS:UpdateForgeBubbles()
    if not self.forge or not self.forge.compat.bubbles or self:PratOwnsChatBubbles() then
        if self.forgeBubbles and next(self.forgeBubbles) then self:RestoreForgeBubbles() end
        return
    end
    if not WorldFrame or not WorldFrame.GetChildren then return end
    self.forgeBubbles=self.forgeBubbles or setmetatable({},{__mode="k"})
    local options=self.forge.compat
    local style=self.GetEvolution and self:GetEvolution("bubbles") or {};local format=style.format~=false
    for _,frame in ipairs({WorldFrame:GetChildren()}) do
        if frame.GetRegions and frame:IsShown() then
            local regions={frame:GetRegions()};local backdrop=frame.GetBackdrop and frame:GetBackdrop()
            local isBubble=type(backdrop)=="table" and type(backdrop.bgFile)=="string" and backdrop.bgFile:lower():gsub("/","\\"):find("interface\\tooltips\\chatbubble-background",1,true)
            if not isBubble then for _,region in ipairs(regions) do if bubbleTexture(region)=="interface\\tooltips\\chatbubble-background" then isBubble=true;break end end end
            if isBubble then
                local saved=self.forgeBubbles[frame] or {};self.forgeBubbles[frame]=saved
                local red,green,blue=1,1,1
                for _,region in ipairs(regions) do if region.GetObjectType and region:GetObjectType()=="FontString" and region.GetTextColor then red,green,blue=region:GetTextColor();break end end
                local surface=saved[frame] or {};saved[frame]=surface
                if type(backdrop)=="table" and frame.GetBackdropColor then
                    if style.transparent or options.bubbleAlpha~=1 then
                        local c=baseBubbleProperty(frame,surface,"background","GetBackdropColor")
                        if c then applyBubbleProperty(frame,surface,"background","GetBackdropColor","SetBackdropColor",c[1],c[2],c[3],style.transparent and 0 or (c[4] or 1)*F.Clamp(options.bubbleAlpha,0,1)) end
                    else restoreBubbleProperty(frame,surface,"background") end
                end
                if type(backdrop)=="table" and frame.GetBackdropBorderColor then
                    if options.bubbleBorder or options.bubbleAlpha~=1 then
                        local c=baseBubbleProperty(frame,surface,"border","GetBackdropBorderColor")
                        if c then applyBubbleProperty(frame,surface,"border","GetBackdropBorderColor","SetBackdropBorderColor",options.bubbleBorder and red or c[1],options.bubbleBorder and green or c[2],options.bubbleBorder and blue or c[3],(c[4] or 1)*F.Clamp(options.bubbleAlpha,0,1)) end
                    else restoreBubbleProperty(frame,surface,"border") end
                end
                for _,region in ipairs(regions) do
                    local state=saved[region] or {};saved[region]=state
                    if region.GetObjectType and region:GetObjectType()=="FontString" then
                        if format and options.bubbleFont then applyBubbleProperty(region,state,"font","GetFont","SetFont",self.forge.appearance.font,F.Clamp(options.bubbleSize,4,100),self.forge.appearance.outline or "")
                        else restoreBubbleProperty(region,state,"font") end
                        if format then
                            local hover=frame.IsMouseOver and frame:IsMouseOver() or MouseIsOver and MouseIsOver(frame)
                            applyBubbleProperty(region,state,"wrap","CanWordWrap","SetWordWrap",(not options.bubbleShort or hover) and 1 or 0)
                        else restoreBubbleProperty(region,state,"wrap") end
                        if format and options.bubbleIcons then
                            local text=region:GetText() or ""
                            if text~=state.changedText then
                                state.originalText=text;state.changedText=nil
                                local changed=F.MapPlain(text,function(run) return run:gsub("{([%w_]+)}",function(tag)
                                    local lower=tag:lower();local id=raidIcons[lower] or tonumber(lower:match("^rt([1-8])$") or "")
                                    return id and ("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_"..id..":14|t") or "{"..tag.."}"
                                end) end)
                                if changed~=text then region:SetText(changed);state.changedText=changed end
                            end
                        elseif state.changedText then
                            if region:GetText()==state.changedText then region:SetText(state.originalText) end;state.changedText=nil
                        end
                    elseif region.GetObjectType and region:GetObjectType()=="Texture" and region.GetAlpha then
                        local texture=bubbleTexture(region)
                        local background=texture=="interface\\tooltips\\chatbubble-background" or texture:find("interface\\tooltips\\chatbubble-tail",1,true)
                        if style.transparent and background or options.bubbleAlpha~=1 then
                            local original=baseBubbleProperty(region,state,"alpha","GetAlpha")
                            if original then applyBubbleProperty(region,state,"alpha","GetAlpha","SetAlpha",style.transparent and background and 0 or original[1]*F.Clamp(options.bubbleAlpha,0,1)) end
                        else restoreBubbleProperty(region,state,"alpha") end
                    end
                end
            end
        end
    end
end

function CS:RegisterForgeBroker()
    if self.forgeBroker then self.forgeBroker.icon="Interface\\Icons\\INV_Inscription_Tradeskill01"; return end
    if not self.forge.compat.broker or not LibStub then return end
    local ok,lib=pcall(function() return LibStub:GetLibrary("LibDataBroker-1.1",true) end)
    if not ok or not lib or not lib.NewDataObject then return end
    self.forgeBroker=lib:NewDataObject("ChatSmithing",{type="launcher",label="ChatSmithing",text="ChatSmithing",icon="Interface\\Icons\\INV_Inscription_Tradeskill01",
        OnClick=function(_,button) if not CS.forge.compat.broker then return end; if button=="RightButton" then CS:ToggleControlCenter() elseif CS.mainWindow then if CS.mainWindow:IsShown() then CS.mainWindow:Hide(); CS.frameDB.shown=false else CS.mainWindow:Show(); CS.frameDB.shown=true end end end,
        OnTooltipShow=function(tip) tip:AddLine("ChatSmithing (v"..CS.version..")"); tip:AddLine("Left-click: show/hide chat",1,1,1); tip:AddLine("Right-click: settings",1,1,1) end})
end

local render=CS.GetRenderableLine
function CS:GetRenderableLine(record)
    local text=render(self,record)
    if not self.forge or not self.forge.compat then return text end
    local c=self.forge.compat
    if c.itemIcons or c.spellIcons or c.achievementIcons or c.itemDetails then
        text=text:gsub("(|H([^:|]+):(%d+)[^|]*|h.-|h)",function(link,kind,id)
            local icon,level,itemType,itemSubType,equip
            if kind=="item" and GetItemInfo then
                local name,itemLink,quality,itemLevel,requiredLevel,itemClass,itemSubclass,stack,equipLoc,texture=GetItemInfo(tonumber(id))
                if c.itemIcons then icon=texture end
                if c.itemDetails and name then level=itemLevel; itemType=itemClass; itemSubType=itemSubclass; equip=equipLoc end
            elseif kind=="spell" and c.spellIcons and GetSpellInfo then icon=select(3,GetSpellInfo(tonumber(id)))
            elseif kind=="achievement" and c.achievementIcons and GetAchievementInfo then icon=select(10,GetAchievementInfo(tonumber(id))) end
            -- Payload remains byte-for-byte intact; details are outside the hyperlink.
            return (icon and ("|T"..icon..":14|t ") or "")..link..(level and (" |cff999999("..level.." "..tostring(itemSubType or itemType or "")..")|r") or "")
        end)
    end
    if c.inviteLinks and type(record)=="table" and record.author and record.author~="" then
        local keywords={}; for word in c.inviteWords:gmatch("[^,]+") do keywords[F.Lower(F.Trim(word))]=true end
        text=F.MapPlain(text,function(run) return run:gsub("(%a+)",function(word)
            if keywords[F.Lower(word)] then return "|Hcsinvite:"..record.author.."|h["..word.."]|h" end
            return word
        end) end)
    end
    return text
end

local link=CS.HandleChatHyperlink
function CS:HandleChatHyperlink(payload,text,button,owner)
    local player=tostring(payload or ""):match("^csinvite:([^:|]+)$")
    if player then if self.forge.compat.inviteLinks and InviteUnit and button=="LeftButton" then InviteUnit(player) end; return end
    return link(self,payload,text,button,owner)
end

local apply=CS.ApplyForgeSettings
function CS:ApplyForgeSettings(geometry)
    apply(self,geometry)
    if self.forge then self:ApplyForgeCompatibility() end
end

local initialize=CS.Initialize
function CS:Initialize()
    if self.initialized then return end
    initialize(self)
    self:ApplyForgeCompatibility()
    if self.forge.compat.saveSent and ChatSmithingDB.savedSent and ChatSmithingDB.savedSent[self:GetCharacterKey()] then
        self.sentHistory=F.Copy(ChatSmithingDB.savedSent[self:GetCharacterKey()])
    end
    if self.forge.compat.motdDelay>0 and GetGuildRosterMOTD then
        local f=CreateFrame("Frame"); f.remaining=F.Clamp(self.forge.compat.motdDelay,1,30)
        f:SetScript("OnUpdate",function(owner,elapsed)
            owner.remaining=owner.remaining-elapsed; if owner.remaining>0 then return end
            owner:SetScript("OnUpdate",nil); owner:Hide()
            local motd=GetGuildRosterMOTD(); if motd and F.Trim(motd)~="" then CS:RouteMessage("CHAT_MSG_GUILD",motd,"Guild notice","") end
        end)
    end
end

local events=CreateFrame("Frame")
for _,event in ipairs({"ADDON_LOADED","PLAYER_LOGOUT","CHAT_MSG_ADDON","UPDATE_CHAT_COLOR"}) do events:RegisterEvent(event) end
events:SetScript("OnEvent",function(_,event,...)
    if not CS.forge then return end
    if event=="ADDON_LOADED" then CS:RegisterForgeBroker()
    elseif event=="PLAYER_LOGOUT" then
        ChatSmithingDB.savedSent=ChatSmithingDB.savedSent or {}
        ChatSmithingDB.savedSent[CS:GetCharacterKey()]=CS.forge.compat.saveSent and F.Copy(CS.sentHistory) or nil
    elseif event=="UPDATE_CHAT_COLOR" and CS.forge.compat.rememberChannels then
        local kind,r,g,b=...; local id=tostring(kind):match("^CHANNEL(%d+)$")
        if id and GetChannelName and r and g and b then
            local number,name=GetChannelName(tonumber(id))
            if name and name~="" then CS.forge.formats.channelColors[F.Lower(name)]=string.format("%02x%02x%02x",F.Clamp(r*255+0.5,0,255),F.Clamp(g*255+0.5,0,255),F.Clamp(b*255+0.5,0,255)) end
        end
    elseif event=="CHAT_MSG_ADDON" and CS.forge.compat.addonTraffic then
        local now=GetTime(); if not CS.addonTrafficWindow or now-CS.addonTrafficWindow>=1 then CS.addonTrafficWindow=now; CS.addonTrafficCount=0 end
        if CS.addonTrafficCount>=20 then CS.addonTrafficDropped=(CS.addonTrafficDropped or 0)+1; return end
        CS.addonTrafficCount=CS.addonTrafficCount+1
        local prefix,message,channel,sender=...
        local text=("[Addon: "..tostring(prefix).." / "..tostring(channel).."] "..tostring(sender)..": "..tostring(message)):sub(1,1200):gsub("[%z\1-\31]",".")
        CS:RouteMessage("CS_MIRROR",text,"","")
    end
end)

BINDING_NAME_CHATSMITHING_CONFIG="ChatSmithing settings"
BINDING_NAME_CHATSMITHING_COPY="Copy active chat"
BINDING_NAME_CHATSMITHING_SEARCH="Search active chat"
BINDING_NAME_CHATSMITHING_NEXTTAB="Next ChatSmithing tab"
BINDING_NAME_CHATSMITHING_PREVTAB="Previous ChatSmithing tab"
BINDING_NAME_CHATSMITHING_WRITING="Writing assistant"
function ChatSmithing_NextTab(direction)
    local c=ChatSmithing; if not c.frameDB or #c.tabs==0 then return end
    local index=1; for i,t in ipairs(c.tabs) do if t.id==c.frameDB.activeTab then index=i; break end end
    index=((index-1+(direction or 1))%#c.tabs)+1; c:SetActiveTab(c.tabs[index].id)
end
