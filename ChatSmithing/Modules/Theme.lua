-- Shared chrome palette. Chat-message/source colors are handled separately.
local CS,F=ChatSmithing,ChatSmithing.Forge
local function rgb(hex) return {F.RGB(hex)} end
local function same(state,key,c)
    return state[key.."1"]==c[1] and state[key.."2"]==c[2] and state[key.."3"]==c[3] and state[key.."4"]==c[4]
end
local function save(state,key,c)
    state[key.."1"],state[key.."2"],state[key.."3"],state[key.."4"]=c[1],c[2],c[3],c[4]
end
local backdrop={bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",tile=true,tileSize=16,edgeSize=12,insets={left=3,right=3,top=3,bottom=3}}

function CS:ApplyBackdrop(frame,color,border)
    if not frame or not frame.SetBackdrop then return end
    color=color or {0.025,0.025,0.035,0.84}; border=border or {0.5,0.65,0.8,0.9}
    local state=frame._csBackdropState
    if not state then state={}; frame._csBackdropState=state; frame:SetBackdrop(backdrop) end
    if not same(state,"bg",color) then frame:SetBackdropColor(color[1],color[2],color[3],color[4] or 1); save(state,"bg",color) end
    if not same(state,"border",border) then frame:SetBackdropBorderColor(border[1],border[2],border[3],border[4] or 1); save(state,"border",border) end
end

function CS:InvalidateChrome()
    self.chromeRevision=(self.chromeRevision or 0)+1; self.chromePalettes={}; self._chromeApplied=nil
end

function CS:GetChromeScope(frame)
    for i=1,60 do
        if not frame then break end
        if frame._csChromeScope then return frame._csChromeScope end
        if frame==self.controlFrame then return "settings" end
        frame=frame.GetParent and frame:GetParent()
    end
    return "chat"
end

function CS:GetChromePalette(scope)
    scope=scope or "chat"
    local settings=scope=="settings"
    local key=settings and (self.forge and self.forge.ui.theme or "darkwhite") or (self.frameDB and self.frameDB.theme or "blizzard")
    local cacheKey=scope..":"..key..":"..tostring(self.chromeRevision or 0)
    self.chromePalettes=self.chromePalettes or {}
    if self.chromePalettes[cacheKey] then return self.chromePalettes[cacheKey] end
    local t=settings and self:GetForgeUITheme() or self:GetTheme()
    local accent=t.activeBorder or {0.45,0.8,1}
    local p={text={0.91,0.95,0.99},muted={0.61,0.69,0.76},title=F.Copy(accent),buttonText=F.Copy(accent),
        buttonBorder=F.Copy(t.border),buttonFill=F.Copy(t.inactive),icon=F.Copy(accent),hover={math.min(1,accent[1]*0.4+0.6),math.min(1,accent[2]*0.4+0.6),math.min(1,accent[3]*0.4+0.6),1},
        tabText=F.Copy(accent),tabActive={0.9,0.97,1},notice=F.Copy(t.unreadBorder or accent),search=F.Copy(accent)}
    local cfg=self.forge and (settings and self.forge.ui.chrome or self.forge.appearance.chrome)
    if cfg and cfg.custom then for role,value in pairs(cfg) do if p[role] and type(value)=="string" then p[role]=rgb(value) end end end
    self.chromePalettes[cacheKey]=p
    return p
end

function CS:ChromeHex(role,frame)
    local p=self:GetChromePalette(self:GetChromeScope(frame)); local c=p[role] or p.text
    return string.format("|cff%02x%02x%02x",math.floor(c[1]*255+0.5),math.floor(c[2]*255+0.5),math.floor(c[3]*255+0.5))
end

function CS:SetChromeText(text,role,parent)
    if not text or not text.SetTextColor then return end
    self.chromeTexts=self.chromeTexts or setmetatable({},{__mode="k"})
    local state=self.chromeTexts[text] or {}; self.chromeTexts[text]=state
    state.role=role or state.role or "text"; state.parent=parent or state.parent or (text.GetParent and text:GetParent())
    if state.role=="buttonText" and state.parent and state.parent._csChromeSkip then return end
    local palette=self:GetChromePalette(self:GetChromeScope(state.parent)); local c=palette[state.role] or palette.text
    local r,g,b,a
    if text.GetTextColor then r,g,b,a=text:GetTextColor() end
    if not same(state,"color",c) or (r and (r~=c[1] or g~=c[2] or b~=c[3] or a~=(c[4] or 1))) then
        text:SetTextColor(c[1],c[2],c[3],c[4] or 1); save(state,"color",c)
    end
end

function CS:StyleChromeButton(button,hover)
    if not button or button._csChromeSkip then return end
    self.chromeButtons=self.chromeButtons or setmetatable({},{__mode="k"}); self.chromeButtons[button]=true
    if hover~=nil then button._csChromeHover=hover end
    local palette=self:GetChromePalette(self:GetChromeScope(button))
    local selected=button._csNavSelected or button._csPersistentSelected
    local fill=selected and {palette.icon[1]*.16,palette.icon[2]*.16,palette.icon[3]*.16,1} or palette.buttonFill
    local border=selected and palette.icon or button._csChromeHover and palette.hover or palette.buttonBorder
    self:ApplyBackdrop(button,fill,border)
    if button._csNavSelected~=nil then
        if not button._csNavMark then button._csNavMark=button:CreateTexture(nil,"OVERLAY");button._csNavMark:SetTexture("Interface\\Buttons\\WHITE8X8");button._csNavMark:SetPoint("TOPLEFT",button,"TOPLEFT",2,-3);button._csNavMark:SetPoint("BOTTOMLEFT",button,"BOTTOMLEFT",2,3);button._csNavMark:SetWidth(3) end
        if selected then button._csNavMark:SetVertexColor(palette.icon[1],palette.icon[2],palette.icon[3],1);button._csNavMark:Show() else button._csNavMark:Hide() end
    end
    if button.text then self:SetChromeText(button.text,selected and "tabActive" or "buttonText",button) end
    for _,texture in ipairs(button.drawnIcon or {}) do texture:SetVertexColor(palette.icon[1],palette.icon[2],palette.icon[3],0.95) end
    if button.icon then button.icon:SetVertexColor(palette.icon[1],palette.icon[2],palette.icon[3],0.95) end
end

function CS:RefreshChrome()
    local token=tostring(self.frameDB and self.frameDB.theme)..":"..tostring(self.forge and self.forge.ui.theme)..":"..tostring(self.chromeRevision or 0)
    if token==self._chromeApplied then return end
    self._chromeApplied=token
    for button in pairs(self.chromeButtons or {}) do self:StyleChromeButton(button) end
    for text,state in pairs(self.chromeTexts or {}) do self:SetChromeText(text,state.role,state.parent) end
    for slider,vertical in pairs(self.chromeSliders or {}) do self:StyleForgeSlider(slider,vertical) end
    local f=self.mainWindow
    if f and f.header then self:SetChromeText(f.header.title,"title",f.header) end
    if self.controlFrame then
        local c=self.controlFrame
        for _,label in ipairs({c.title or false,c.pageTitle or false}) do if label then self:SetChromeText(label,"title",c) end end
    end
    if self.customEmoteMenu then self:ApplyCustomEmoteMenuTheme() end
    if self.controlFrame and self.controlFrame.drawer then self:BuildControlDrawerVisual(self.controlFrame.drawer,false) end
end

local apply=CS.ApplyForgeSettings
function CS:ApplyForgeSettings(...)
    self:InvalidateChrome()
    return apply(self,...)
end
