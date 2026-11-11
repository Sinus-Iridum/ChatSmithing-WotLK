-- Independent presentation controls for original-client font and URL rendering.
local CS,F=ChatSmithing,ChatSmithing.Forge
local defaults=CS.defaults.profiles.Default.forge
defaults.appearance.monochrome=false
defaults.appearance.shadowEnabled=false
defaults.appearance.shadowColor="000000"
defaults.appearance.shadowOpacity=1
defaults.appearance.shadowX=1
defaults.appearance.shadowY=-1
defaults.formats.urlColorEnabled=true
defaults.formats.urlColor="8080ff"
defaults.formats.urlBrackets=true
defaults.formats.channelSpace=true
defaults.formats.playerColon=true

local function option(label,kind,path,section,desc,lo,hi)
 return {label=label,kind=kind,path=path,section=section,desc=desc,min=lo,max=hi}
end
local extra=CS.ConfigExtraRows
function CS:ConfigExtraRows(page)
 local rows=extra(self,page)
 if page=="fonts" then
  rows[#rows+1]=option("Monochrome font","toggle","appearance.monochrome","Font rendering","Use crisp monochrome glyphs instead of font smoothing. Independent of the outline.")
  rows[#rows+1]=option("Custom font shadow","toggle","appearance.shadowEnabled","Font shadow","Override the font's own shadow. Off preserves its existing appearance.")
  rows[#rows+1]=option("Font shadow color","color","appearance.shadowColor","Font shadow","Color of the optional text shadow.")
  rows[#rows].requires="appearance.shadowEnabled"
  rows[#rows+1]=option("Font shadow opacity","number","appearance.shadowOpacity","Font shadow","Opacity of the optional text shadow.",0,1)
  rows[#rows].requires="appearance.shadowEnabled"; rows[#rows].fractional=true
  for _,axis in ipairs({{"Horizontal shadow offset","shadowX"},{"Vertical shadow offset","shadowY"}}) do
   rows[#rows+1]=option(axis[1],"number","appearance."..axis[2],"Font shadow","Shadow offset in pixels. Negative values move left or down.",-10,10)
   rows[#rows].requires="appearance.shadowEnabled"; rows[#rows].fractional=true
  end
 elseif page=="formatting" then
  rows[#rows+1]=option("Color web links","toggle","formats.urlColorEnabled","Web link appearance","Use an independent color for clickable web links. Off inherits the surrounding message color.")
  rows[#rows+1]=option("Web link color","color","formats.urlColor","Web link appearance","Changes the visible link color without changing the copied address.")
  rows[#rows].requires="formats.urlColorEnabled"
  rows[#rows+1]=option("Web link brackets","toggle","formats.urlBrackets","Web link appearance","Show square brackets around generated web links. Brackets typed as ordinary message text are retained.")
  rows[#rows+1]=option("Space after channel name","toggle","formats.channelSpace","Header punctuation","Separate the channel label from the player name with a space.")
  rows[#rows+1]=option("Colon after player name","toggle","formats.playerColon","Header punctuation","Show a colon between a chat header and its message. Emotes and system notices retain their original punctuation.")
 end
 return rows
end

function CS:ForgeChannelGap() return self.forge.formats.channelSpace~=false and " " or "" end
function CS:ForgePlayerColon() return self.forge.formats.playerColon~=false and ":" or "" end

-- The base font helper already caches ordinary font and layout setters. Only
-- extend it when these optional settings change, including a per-pane size.
function CS:ApplyPratFontPresentation(owner,appearance,force)
 if not owner then return end
 local a=appearance or self.forge.appearance
 local state=owner._csPratFontState
 if not state then state={}; owner._csPratFontState=state end
 local base=owner._csFontState or {}
 local mono=a.monochrome==true
 local key=tostring(base.font)..":"..tostring(base.height)..":"..tostring(base.outline)..":"..tostring(mono)
 if owner.SetFont and (force or state.fontKey~=key) and (mono or state.monochrome) then
  local font,height,flags
  if owner.GetFont then font,height,flags=owner:GetFont() end
  font=type(font)=="string" and font or (base.missing and "Fonts\\FRIZQT__.TTF" or base.font or a.font)
  height=type(height)=="number" and height or base.height or a.size
  flags=force and (a.outline or "") or (base.outline or "")
  if mono then flags=flags~="" and (flags..",MONOCHROME") or "MONOCHROME" end
  pcall(owner.SetFont,owner,font,height,flags)
 end
 state.fontKey=key; state.monochrome=mono
 if a.shadowEnabled then
  if not state.shadowOriginal then
   local r,g,b,alpha,x,y
   if owner.GetShadowColor then r,g,b,alpha=owner:GetShadowColor() end
   if owner.GetShadowOffset then x,y=owner:GetShadowOffset() end
   state.shadowOriginal={color={r or 0,g or 0,b or 0,alpha or 1},offset={x or 0,y or 0}}
  end
  local color=F.Hex(a.shadowColor,"000000"); local opacity=F.Clamp(a.shadowOpacity,0,1)
  local x,y=F.Clamp(a.shadowX,-10,10),F.Clamp(a.shadowY,-10,10)
  local shadowKey=color..":"..opacity..":"..x..":"..y
  if state.shadowKey~=shadowKey then
   if owner.SetShadowColor then local r,g,b=F.RGB(color); owner:SetShadowColor(r,g,b,opacity) end
   if owner.SetShadowOffset then owner:SetShadowOffset(x,y) end
   state.shadowKey=shadowKey
  end
 elseif state.shadowKey then
  local old=state.shadowOriginal
  if old and owner.SetShadowColor then owner:SetShadowColor(unpack(old.color)) end
  if old and owner.SetShadowOffset then owner:SetShadowOffset(unpack(old.offset)) end
  state.shadowKey=nil; state.shadowOriginal=nil
 end
end
local font=CS.ApplyForgeFont
function CS:ApplyForgeFont(owner,size)
 local result=font(self,owner,size)
 if owner and self.forge then self:ApplyPratFontPresentation(owner) end
 return result
end

local function colors(segment,current)
 local pos=1
 while true do
  local first,last,kind=segment:find("|([cr])",pos); if not first then break end
  if kind=="r" then current=""
  elseif segment:sub(last+1,last+8):match("^%x%x%x%x%x%x%x%x$") then current=segment:sub(first,last+8) end
  pos=last+1
 end
 return current
end
local urls=CS.FormatURLLinks
function CS:FormatURLLinks(text)
 local result=urls(self,text)
 if not self.forge or self.frameDB and self.frameDB.clickableURLs==false then return result end
 local cfg=self.forge.formats
 local overrides=self._csPratPreview and self.configPreviewOverrides or {}
 local function value(key) local v=overrides["formats."..key]; if v==nil then v=cfg[key] end; return v end
 local colored=value("urlColorEnabled")~=false
 local hex=F.Hex(value("urlColor"),"8080ff")
 local brackets=value("urlBrackets")~=false
 if colored and hex=="8080ff" and brackets then return result end
 local out,pos,current={},1,""
 while true do
  local first,last,payload,label=result:find("|H([^|]+)|h(.-)|h",pos)
  local tf,tl=result:find("|T.-|t",pos)
  if tf and (not first or tf<first) then first,last,payload=tf,tl,nil end
  if not first then out[#out+1]=result:sub(pos); break end
  local before=result:sub(pos,first-1)
  if payload and payload:match("^csurl:") then
   -- A color immediately wrapping this URL belongs to the link. Remember the
   -- preceding body's color before replacing it, and restore that body below.
   local tint=before:match("|c%x%x%x%x%x%x%x%x$")
   local wrapped=result:sub(last+1,last+2)=="|r"
   if tint and wrapped then before=before:sub(1,#before-#tint) end
   current=colors(before,current); out[#out+1]=before
   if brackets then
    if label:sub(1,1)~="[" or label:sub(-1)~="]" then label="["..label.."]" end
   elseif label:sub(1,1)=="[" and label:sub(-1)=="]" then label=label:sub(2,-2) end
   out[#out+1]=(colored and ("|cff"..hex) or current).."|H"..payload.."|h"..label.."|h|r"..current
   if wrapped then last=last+2 end
  else
   current=colors(before,current); out[#out+1]=before; out[#out+1]=result:sub(first,last)
  end
  pos=last+1
 end
 return table.concat(out)
end

local preview=CS.UpdateConfigPreview
function CS:UpdateConfigPreview(...)
 local previous=self._csPratPreview; self._csPratPreview=true
 local ok,result=pcall(preview,self,...); self._csPratPreview=previous
 if not ok then error(result) end
 local frame=self.controlFrame
 if frame and frame.preview and frame.preview:IsShown() then
  local a=F.Copy(self.forge.appearance)
  for path,value in pairs(self.configPreviewOverrides or {}) do
   local key=path:match("^appearance%.(.+)$"); if key then a[key]=value end
  end
  self:ApplyPratFontPresentation(frame.preview.sample,a,true)
 end
 return result
end

local validate=CS.ValidateProfile
local function number(v,lo,hi) return type(v)=="number" and v==v and v>=lo and v<=hi end
function CS:ValidateProfile(data)
 local profile,err=validate(self,data); if not profile then return nil,err end
 local a,o=profile.forge.appearance,profile.forge.formats
 if type(a.monochrome)~="boolean" or type(a.shadowEnabled)~="boolean" or type(a.shadowColor)~="string" or not a.shadowColor:match("^%x%x%x%x%x%x$")
  or not number(a.shadowOpacity,0,1) or not number(a.shadowX,-10,10) or not number(a.shadowY,-10,10) then return nil,"Invalid font rendering settings" end
 if type(o.urlColorEnabled)~="boolean" or type(o.urlBrackets)~="boolean" or type(o.urlColor)~="string" or not o.urlColor:match("^%x%x%x%x%x%x$")
  or type(o.channelSpace)~="boolean" or type(o.playerColon)~="boolean" then return nil,"Invalid link or header settings" end
 return profile
end
