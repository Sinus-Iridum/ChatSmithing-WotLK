-- Original palettes, utility artwork and per-tab presentation for Interface 30300.
local CS,F=ChatSmithing,ChatSmithing.Forge
local ControlTooltip=CS:GetUITooltip()
CS.iconFamilies={"line","solid","rounded","pixel","terminal","stencil","circuit","hex","facet","badge"}
CS.utilityGlyphs={"config","up","down","top","bottom","friends","emote","csemote","search","history","copy","transcript","clipboard","lock","unlock","overflow","held","blocked","timed","stop","dnd","guard","archive","combat","native","invites","minimize","restore","bookmarks","clear","config_cog","config_wrench","config_faders","config_toggles","config_dial"}
CS.iconFamilyInfo={
 legacy={name="Original",desc="Original drawn symbols and text labels."},
 line={name="Line",desc="The original light outlines. Clean and understated."},
 solid={name="Solid",desc="The original bold symbols and filled arrows."},
 rounded={name="Rounded",desc="Soft corners, filled figures and bold rounded forms."},
 pixel={name="Pixel",desc="Crisp pixel steps and square retro artwork."},
 terminal={name="Terminal",desc="Readable two-letter action codes, with no pictograms."},
 stencil={name="Stencil",desc="Cut-out symbols on strong square plates."},
 circuit={name="Circuit",desc="Fine angular traces and connection points."},
 hex={name="Hex",desc="Geometric symbols inside hexagonal instrument faces."},
 facet={name="Facet",desc="Cut corners, diamond heads and angular silhouettes."},
 badge={name="Badge",desc="Reverse symbols cut into filled round badges."},
}
CS.settingsGlyphOptions={
 {value="family",label="Family default",desc="Use the chosen family's Settings artwork. Original keeps your previous Settings glyph."},
 {value="cog",label="Cog",desc="A toothed settings wheel."},
 {value="spanner",label="Wrench",desc="A diagonal workshop wrench."},
 {value="faders",label="Mixer",desc="Three vertical adjustment faders."},
 {value="switches",label="Switches",desc="Two independent toggle switches."},
 {value="dial",label="Dial",desc="A round instrument dial and pointer."},
 {value="sliders",label="Sliders"},{value="nodes",label="Nodes"},{value="bracket",label="Bracket"},
 {value="bars",label="Menu bars"},{value="cross",label="Cross controls"},{value="dots",label="Dot grid"},
 {value="prat",label="Stepped bars"},{value="quill",label="Quill"},{value="glass",label="Frame"},
 {value="orbit",label="Orbit"},{value="leatrix",label="Tapered bars"},{value="text",label="Cfg text"},
}
CS.settingsGlyphMap={cog="config_cog",spanner="config_wrench",faders="config_faders",switches="config_toggles",dial="config_dial"}
local glyphIndex={}; for i,id in ipairs(CS.utilityGlyphs) do glyphIndex[id]=i-1 end
local defs={
 {"midnight","Midnight Sapphire","76b8ff","0a1228","b7a2ff"},{"emerald","Emerald Canopy","69dfb0","091e19","b6ed7b"},
 {"amethyst","Amethyst","cc9aff","1b102b","ffacde"},{"rosewood","Rosewood","f29cae","251319","fbc6a4"},
 {"copper","Copper Workshop","e6a97a","251a14","ffd68c"},{"arctic","Arctic","a3e9f4","10242b","9dbdff"},
 {"slate","Slate","bfccd7","171e25","8bd8ef"},{"sunset","Sunset","ffac88","271726","e9a6ee"},
 {"ocean","Ocean Depths","62d3e6","071b28","8caeff"},{"parchment","Parchment & Ink","dec895","252116","b8d3a4"},
}
for _,d in ipairs(defs) do
 local r,g,b=F.RGB(d[3]); local br,bg,bb=F.RGB(d[4]); local ur,ug,ub=F.RGB(d[5])
 CS.themes[d[1]]={name=d[2],bg={br,bg,bb,.94},header={br*.8,bg*.8,bb*.8,.98},input={br*.6,bg*.6,bb*.6,.98},
 border={r*.55,g*.55,b*.55,.95},inactive={br*1.3,bg*1.3,bb*1.3,.96},active={r*.18,g*.18,b*.18,1},
 unread={ur*.18,ug*.18,ub*.18,1},activeBorder={r,g,b,1},unreadBorder={ur,ug,ub,1},notifyText="|cff"..d[5]}
end
CS.defaults.profiles.Default.forge.appearance.iconFamily="line"
CS.defaults.profiles.Default.forge.appearance.settingsGlyph="family"
CS.defaults.profiles.Default.forge.ui.pairedControls=false
CS.defaults.profiles.Default.forge.ui.collectionMode="dropdown"
CS.defaults.profiles.Default.forge.ui.collapsedSections={}

function CS:ApplyUtilityGlyph(button,glyph,family)
 if not button then return end
 family=family or self.forge.appearance.iconFamily
 if not glyphIndex[glyph] or family=="legacy" then return end
 local valid=false; for _,id in ipairs(self.iconFamilies) do if family==id then valid=true end end; if not valid then return end
 self:ClearDrawnIcon(button)
 if button._csUtilityKey~=family..":"..glyph then
  self:SetButtonIcon(button,"Interface\\AddOns\\ChatSmithing\\Media\\Icons\\utility2-"..family..".tga",3)
  local i=glyphIndex[glyph]; button.icon:SetTexCoord((i%8)/8,(i%8+1)/8,math.floor(i/8)/8,(math.floor(i/8)+1)/8)
  button.icon:ClearAllPoints(); button.icon:SetPoint("CENTER",button,"CENTER",0,0); button._csUtilityKey=family..":"..glyph
 else button.icon:Show(); if button.text then button.text:SetText("") end end
 if button._csGlyphAtLeft then button.icon:ClearAllPoints(); button.icon:SetPoint("CENTER",button,"CENTER",0,0); button._csGlyphAtLeft=nil end
 local size=math.min(20,math.max(12,button:GetHeight()-2),math.max(12,button:GetWidth()-4)); button.icon:SetWidth(size); button.icon:SetHeight(size)
 local c=self:GetChromePalette(self:GetChromeScope(button)).icon; button.icon:SetVertexColor(c[1],c[2],c[3],1); button._csUtilityGlyph=glyph
end
function CS:GetSettingsGlyphChoices() return self.settingsGlyphOptions end
function CS:ApplySettingsGlyph(button,style,family)
 if not button then return end
 style=style or self.forge.appearance.settingsGlyph
 family=family or self.forge.appearance.iconFamily
 if style=="family" then
  if family~="legacy" then return self:ApplyUtilityGlyph(button,"config",family) end
  local _,_,_,drawn=self:GetConfigButtonVisual(self.frameDB.configButtonStyle);style=drawn or "text"
 end
 local glyph=self.settingsGlyphMap[style]
 if glyph then return self:ApplyUtilityGlyph(button,glyph,family=="legacy" and "line" or family) end
 button._csUtilityKey=nil;button._csUtilityGlyph=nil;self:ClearDrawnIcon(button);self:SetButtonIcon(button,nil)
 if style=="text" then button.text:SetText("Cfg") else self:ApplyDrawnIcon(button,style) end
end
local rail=CS.ApplyRailIcon
function CS:ApplyRailIcon(button,kind)
 if self.forge and self.forge.appearance.iconFamily~="legacy" then self:ApplyUtilityGlyph(button,kind)
 else rail(self,button,kind) end
end
function CS:RefreshUtilityIcons()
 if not self.mainWindow or not self.forge then return end
 local family=self.forge.appearance.iconFamily
 if family=="legacy" and not self._csUtilityActive and not self._csSettingsGlyphActive and self.forge.appearance.settingsGlyph=="family" then return end
 self._csUtilityActive=family~="legacy"
 self._csSettingsGlyphActive=self.forge.appearance.settingsGlyph~="family"
 local map,list=self:ControlRegistry(true)
 for _,e in ipairs(list) do
  local b=e.button; local key=e.id:match("^header:(.+)"); local glyph=e.id=="config" and "config" or key
  if e.kind=="rail" then glyph=b._csRailKey=="blizzemote" and "emote" or b._csRailKey end
  if b._csActionGlyph then glyph=b._csActionGlyph end
  if glyph=="friends" then glyph="friends" elseif glyph=="lock" then glyph=self.frameDB.locked and "lock" or "unlock" end
  if e.id=="config" and (self.forge.appearance.settingsGlyph~="family" or family=="legacy") then
   self:UpdateConfigButtonStyle(); local _,w=self:GetConfigButtonVisual();b._csIconWidth=w
  elseif family~="legacy" and glyphIndex[glyph] and not b.cfg then self:ApplyUtilityGlyph(b,glyph); b._csIconWidth=28
  elseif b._csUtilityGlyph then
   b._csUtilityGlyph=nil; b._csUtilityKey=nil; b._csIconWidth=nil; self:SetButtonIcon(b,nil); if b.icon then b.icon:SetTexCoord(0,1,0,1) end
   if e.kind=="rail" then rail(self,b,b._csRailKey=="blizzemote" and "emote" or b._csRailKey)
   elseif e.id=="config" then self:UpdateConfigButtonStyle()
   else b.text:SetText(b._csTopText or self.headerButtonNames[key] or key or ""); if key=="friends" then self:UpdateFriendButton() end end
  end
 end
end
local friend=CS.UpdateFriendButton
function CS:UpdateFriendButton(...)
 friend(self,...)
 if self.forge and self.forge.appearance.iconFamily~="legacy" and self.mainWindow then self:ApplyUtilityGlyph(self.mainWindow.friendButton,"friends") end
end
local layout=CS.LayoutDockedControls
function CS:LayoutDockedControls(...)
 self:RefreshUtilityIcons(); local result=layout(self,...); self:RefreshUtilityIcons(); return result
end
function CS:StyledTabLabel(tab,cfg)
 local a=cfg.visual; if not a or not a.enabled then return end
 local label=tab.name
 if a.mode=="short" then label=cfg.shortName~="" and cfg.shortName or tab.name
 elseif a.mode=="letter" then
  label=a.letter~="" and a.letter or tab.name:match("^[%z\1-\127\194-\244][\128-\191]*") or "?"
 elseif a.mode=="icon" then label=""
 elseif a.mode=="icon_text" then label=cfg.shortName and cfg.shortName~="" and cfg.shortName or tab.name end
 local n=self.unread[tab.id] or 0
 if n>0 and a.count~=false and self:ShouldShowTabUnread(tab.id) then label=label..(label~="" and " " or "")..self:GetTabUnreadLabel(tab.id) end
 local watch=self.watchUnread and (self.watchUnread[tab.id] or 0)>0
 if watch and a.mark~=false and not self.forge.notifications.hideTabExclamation then label="!"..label end
 return label
end
function CS:StyledTabWidth(tab,cfg,fallback)
 local a=cfg.visual; if not a or not a.enabled then return fallback end
 if a.square or a.mode=="icon" or a.mode=="letter" then return F.Clamp(a.size or 24,20,64) end
 if cfg.width and cfg.width>0 then return math.max(24,cfg.width) end
 local label=self:StyledTabLabel(tab,cfg) or tab.name
 return F.Clamp(#F.Plain(label)*7+(a.mode=="icon_text" and 40 or 18),24,self.frameDB.tabMaxWidth or 128)
end
function CS:StyleTabButton(tab,cfg,b)
 local a=cfg.visual
 if not a or not a.enabled then if b._csTabGlyph then self:SetButtonIcon(b,nil); b._csTabGlyph=nil; b.text:ClearAllPoints(); b.text:SetPoint("CENTER",b,"CENTER",0,0); b.text:SetFont("Fonts\\FRIZQT__.TTF",11,"") end; return end
 b.text:SetText(self:StyledTabLabel(tab,cfg)); b.text:ClearAllPoints(); b.text:SetPoint("CENTER",b,"CENTER",a.mode=="icon_text" and 11 or 0,0); b.text:SetWidth(math.max(1,b:GetWidth()-(a.mode=="icon_text" and 26 or 6))); b.text:SetHeight(18)
 if a.mode=="icon" or a.mode=="icon_text" then
  self:ApplyUtilityGlyph(b,a.icon or "transcript",a.family or "line"); b._csTabGlyph=true
  if a.mode=="icon_text" then b.icon:ClearAllPoints(); b.icon:SetPoint("LEFT",b,"LEFT",3,0); b._csGlyphAtLeft=true; b.text:SetFont("Fonts\\FRIZQT__.TTF",11,""); b.text:SetText(self:StyledTabLabel(tab,cfg)) elseif a.count~=false and self:ShouldShowTabUnread(tab.id) and (self.unread[tab.id] or 0)>0 then b.text:SetText(self:StyledTabLabel(tab,cfg)); b.text:SetFont("Fonts\\FRIZQT__.TTF",9,"OUTLINE"); b.text:ClearAllPoints(); b.text:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-1,0) end
 else if b._csTabGlyph then self:SetButtonIcon(b,nil); b._csTabGlyph=nil end; b.text:SetFont("Fonts\\FRIZQT__.TTF",11,"") end
 if a.customColors then
  local active=tab.id==self.frameDB.activeTab; local unread=(self.unread[tab.id] or 0)>0
  local fill=active and a.active or unread and a.unread or a.idle
  local r,g,c=F.RGB(fill or "101d28"); self:ApplyBackdrop(b,{r,g,c,1},{F.RGB(a.border or "408dcc")})
  b.text:SetTextColor(F.RGB(a.text or "d7ebff"))
 end
 if not b._csStyledTabTip then b._csStyledTabTip=true; b:HookScript("OnEnter",function(owner) if ControlTooltip and owner.tabId then ControlTooltip:SetOwner(owner,"ANCHOR_TOP"); ControlTooltip:SetText(CS.tabNames[owner.tabId] or owner.tabId); ControlTooltip:AddLine("Right-click for tab settings.",.7,.8,.9); ControlTooltip:Show() end end); b:HookScript("OnLeave",function() if ControlTooltip then ControlTooltip:Hide() end end) end
end
function CS:GetShortChannelLabel(display)
 local number,name=tostring(display):match("^(%d+%.%s*)(.+)$"); name=name or tostring(display); local base=name:gsub("%s%-%s.*$","")
 local map={say="S",yell="Y",emote="E",guild="G",officer="O",party="P",raid="R",["raid warning"]="RW",battleground="BG",whisper="W",["w from"]="W From",["w to"]="W To",to="To",system="Sys",error="Err",channel="Chan",general="Gen",trade="Tr",localdefense="LD",worlddefense="WD",lookingforgroup="LFG",global="Glo"}
 for i,short in ipairs({"Gen","Tr","LD","WD","Guild","LFG"}) do local localized=_G["CHANNEL_NAME_"..i]; if type(localized)=="string" then map[F.Lower(localized)]=short end end
 local label=map[F.Lower(base)]
 if not label then local initials=""; for word in base:gmatch("[^%s%-]+") do initials=initials..(word:match("^[%z\1-\127\194-\244][\128-\191]*") or "") end; label=#initials>1 and initials or base:sub(1,3) end
 return (number or "")..label
end
