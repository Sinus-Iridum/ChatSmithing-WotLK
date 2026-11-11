-- Compact, typed configuration controls for original Interface 30300.
local CS,F=ChatSmithing,ChatSmithing.Forge
local ControlTooltip=CS:GetUITooltip()
function CS:ConfigText(parent,text,size,role)
 local label=self:CreateText(parent,text or "","LEFT"); label:SetFont("Fonts\\FRIZQT__.TTF",size or 12,"")
 self:SetChromeText(label,role or "text",parent); return label
end
function CS:ConfigButton(parent,label,width,height,fn)
 local b=self:CreateButton(parent,label,width or 120,height or 26); b._csChromeScope="settings"; self:ForgeStyleButton(b)
 b.text:SetHeight(math.max(16,(height or 26)-6)); b.text:SetJustifyV("MIDDLE")
 self:BindForgeScrollWheel(b,parent)
 if fn then b:SetScript("OnClick",fn) end; return b
end
function CS:ConfigTip(owner,title,desc)
 local function refresh()
  if not ControlTooltip then return end
  local heading=type(title)=="function" and title(owner) or title
  local body=type(desc)=="function" and desc(owner) or desc
  ControlTooltip:SetOwner(owner,"ANCHOR_RIGHT"); ControlTooltip:SetText(heading or "")
  if body and body~="" then ControlTooltip:AddLine(body,.75,.82,.9,true) end
  if owner.disabledReason then ControlTooltip:AddLine(owner.disabledReason,1,.7,.3,true) end
  ControlTooltip:Watch(function() if owner:IsVisible() then refresh() else ControlTooltip:Hide() end end)
  ControlTooltip:Show()
 end
 owner:HookScript("OnEnter",refresh)
 owner:HookScript("OnLeave",function() if ControlTooltip then ControlTooltip:Hide() end end)
end
function CS:CreateConfigList(parent)
 local list=self:ForgeScroll(parent,170,250); list.items={}; list.buttons={}; list.itemHeight=30
 function list:RenderItems()
  local first=math.max(1,math.floor(self.bar:GetValue()/self.itemHeight)+1)
  local count=math.min(50,math.ceil(self:GetHeight()/self.itemHeight)+2)
  for slot=1,count do
   local index=first+slot-1; local item=self.items[index]; local b=self.buttons[slot]
   if item then
    if not b then
     b=CS:ConfigButton(self.child,"",150,28,function(button) if self.choose then self.choose(button.item) end end); self.buttons[slot]=b
     self:BindMouseWheel(b)
     b.status=CS:ConfigText(b,"",10,"muted"); b.status:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT",7,3)
    end
    b.item=item; b:ClearAllPoints(); b:SetPoint("TOPLEFT",self.child,"TOPLEFT",0,-(index-1)*30); b:SetWidth(math.max(80,self:GetWidth()-20))
    b.text:SetText(item.label or tostring(item.value)); b.text:ClearAllPoints(); b.text:SetPoint("TOPLEFT",b,"TOPLEFT",7,-4); b.text:SetWidth(b:GetWidth()-14); b.text:SetHeight(item.detail and 12 or 19)
    b.status:SetText(item.detail or ""); b.status:SetWidth(b:GetWidth()-14)
    local active=item.value==self.current; CS:StyleChromeButton(b,active); b:Show()
   elseif b then b:Hide() end
  end
  for i=count+1,#self.buttons do self.buttons[i]:Hide() end
 end
 function list:SetItems(items,current,choose)
  self.items,self.current,self.choose=items or {},current,choose
  self.child:SetHeight(math.max(1,#self.items*self.itemHeight)); self:UpdateRange(); self:RenderItems()
 end
 list.bar:HookScript("OnValueChanged",function() list:RenderItems() end)
 list:HookScript("OnSizeChanged",function() list:RenderItems() end)
 return list
end

function CS:RenderConfigPopup()
 local f=self.forgeDropdown; if not f or not f._configPopup then return end
 if f.rendering then return end; f.rendering=true
 local query=F.Lower(F.Trim(f.search:GetText())); local items={}
 for _,v in ipairs(f.values or {}) do if query=="" or F.Lower(v.label):find(query,1,true) then items[#items+1]=v end end
 f.filtered=items; local line=f.mediaKind=="font" and 40 or 28
 f.viewport.child:SetHeight(math.max(1,#items*line)); f.viewport:UpdateRange()
 local first=math.floor(f.viewport.bar:GetValue()/line)+1; local visible=math.min(30,math.ceil(f.viewport:GetHeight()/line)+2)
 for slot=1,visible do
  local index=first+slot-1; local v=items[index]; local b=f.buttons[slot]
  if v then
   if not b then
    b=self:ConfigButton(f.viewport.child,"",280,line-2,function(owner)
     owner=owner or b; local value=owner.choice.value; local choose=f.choose; f:Hide(); if choose then choose(value) end
    end); f.buttons[slot]=b
    b.sample=self:ConfigText(b,"",15); b.sample:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT",22,4)
    b.mark=self:ConfigText(b,"",12,"title"); b.mark:SetPoint("TOPLEFT",b,"TOPLEFT",5,-4); b.mark:SetWidth(14); b.mark:SetHeight(18)
    b.audition=self:ConfigButton(b,"Play",38,22,function(owner) CS:PlayConfigSound(owner:GetParent().choice.value) end); b.audition:SetPoint("RIGHT",b,"RIGHT",-3,0)
    f.viewport:BindMouseWheel(b); f.viewport:BindMouseWheel(b.audition)
   end
   -- Explicitly restore the pooled descendants after raising/reusing the popup.
   b:SetFrameStrata("FULLSCREEN_DIALOG"); b:SetFrameLevel(f:GetFrameLevel()+5); b:EnableMouse(true); b:Enable()
   b.audition:SetFrameStrata("FULLSCREEN_DIALOG"); b.audition:SetFrameLevel(f:GetFrameLevel()+6)
   b.choice=v; b:ClearAllPoints(); b:SetPoint("TOPLEFT",f.viewport.child,"TOPLEFT",0,-(index-1)*line); b:SetWidth(math.max(80,f:GetWidth()-35)); b:SetHeight(line-2)
   b.text:ClearAllPoints(); b.text:SetPoint("TOPLEFT",b,"TOPLEFT",22,-4); b.text:SetWidth(b:GetWidth()-(f.mediaKind=="sound" and 70 or 30)); b.text:SetHeight(18); b.text:SetText(v.label)
   local selected=f.mediaKind and self:ConfigMediaSame(f.mediaKind,v.value,f.current) or v.value==f.current
   b.mark:SetText(selected and ">" or ""); self:StyleChromeButton(b,selected)
   b.sample:Hide(); b.audition:Hide()
   if f.mediaKind=="font" then
    b.sample:SetText("Aa Bb Cc 123  /guild"); b.sample:SetWidth(b:GetWidth()-28); b.sample:SetHeight(17)
    local ok,res=pcall(b.sample.SetFont,b.sample,v.value,14,""); if not ok or res==false then b.sample:SetFont("Fonts\\FRIZQT__.TTF",14,"") end; b.sample:Show()
   elseif f.mediaKind=="sound" then b.audition:Show() end
   b:Show()
  elseif b then b:Hide() end
 end
 for i=visible+1,#f.buttons do f.buttons[i]:Hide() end
 f.empty:SetText(#items==0 and "No matches" or ""); f.rendering=nil
end
function CS:OpenConfigDropdown(anchor,values,current,choose,mediaKind)
 if self.forgeDropdown and self.forgeDropdown:IsShown() and self.forgeDropdown.anchor==anchor then self:DismissTransientMenus(); return end
 if self.forgeDropdown then self.forgeDropdown:Hide() end
 local f=self.forgeDropdown
 if not f or not f._configPopup then
  f=CreateFrame("Frame","ChatSmithing_ForgeDropdown",UIParent); self.forgeDropdown=f; f._configPopup=true; f.buttons={}
  f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetClampedToScreen(true); f:EnableMouse(true)
  f.search=self:CreateEditBox(f,260,24); f.search:SetPoint("TOPLEFT",f,"TOPLEFT",8,-8); f.search:SetPoint("TOPRIGHT",f,"TOPRIGHT",-8,-8)
  f.search:SetScript("OnTextChanged",function() if not f.filling then f.viewport.bar:SetValue(0); CS:RenderConfigPopup() end end)
  f.search:SetScript("OnEscapePressed",function(edit) edit:ClearFocus(); CS:DismissTransientMenus() end)
  f.viewport=self:ForgeScroll(f,300,240); f.viewport.bar:HookScript("OnValueChanged",function() if not f.filling then CS:RenderConfigPopup() end end)
  f.empty=self:ConfigText(f,"",12,"muted"); f.empty:SetPoint("TOPLEFT",f,"TOPLEFT",14,-45); f.empty:SetHeight(20); f.empty:SetWidth(200)
  f:HookScript("OnHide",function() f.search:ClearFocus(); for _,b in ipairs(f.buttons) do b:Hide() end end)
 end
 if type(values)=="function" then values=values(self) end
 f.filling=true; f.values=values or {}; f.current=current; f.choose=choose; f.mediaKind=mediaKind; f.anchor=anchor
 f._csChromeScope=self:GetChromeScope(anchor); f.search:SetText("")
 local search=#f.values>12 or mediaKind~=nil; local top=search and 38 or 8
 if search then f.search:Show() else f.search:Hide() end
 local scale=f:GetEffectiveScale(); local ratio=UIParent:GetEffectiveScale()/scale
 local sw,sh=UIParent:GetWidth()*ratio,UIParent:GetHeight()*ratio
 local w=math.min(sw-16,math.max(260,math.min(380,anchor:GetWidth())))
 local line=mediaKind=="font" and 40 or 28; local height=math.min(sh-24,360,math.max(top+36,#f.values*line+top+8))
 f:SetWidth(w); f:SetHeight(height); f.viewport:ClearAllPoints(); f.viewport:SetPoint("TOPLEFT",f,"TOPLEFT",8,-top); f.viewport:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-5,8); f.viewport:SetWidth(w-13); f.viewport:SetHeight(height-top-8)
 local ar=anchor:GetEffectiveScale()/scale; local x=(anchor:GetRight() or 0)*ar-w; x=F.Clamp(x,8,sw-w-8)
 local y=(anchor:GetBottom() or 0)*ar-3; if y-height<8 then y=(anchor:GetTop() or 0)*ar+height+3 end; y=F.Clamp(y,height+8,sh-8)
 f:ClearAllPoints(); f:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x,y)
 local p=self:GetChromePalette(f._csChromeScope); self:ApplyBackdrop(f,{.025,.035,.05,1},p.buttonBorder)
 if not f.solid then f.solid=f:CreateTexture(nil,"BACKGROUND"); f.solid:SetAllPoints(f); f.solid:SetTexture("Interface\\Buttons\\WHITE8X8") end
 f.solid:SetVertexColor(.025,.035,.05,1); f:SetToplevel(true)
 local level=math.max(100,anchor.GetFrameLevel and anchor:GetFrameLevel()+20 or 100)
 f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetFrameLevel(level)
 for i,child in ipairs({f.viewport,f.viewport.scroll,f.viewport.child}) do child:SetFrameStrata("FULLSCREEN_DIALOG"); child:SetFrameLevel(level+i) end
 -- Keep the scrollbar above the rows, with a separate hit area. Rows also
 -- forward wheel input, including when the pointer rests over a menu item.
 for _,child in ipairs({f.viewport.bar,f.search}) do child:SetFrameStrata("FULLSCREEN_DIALOG"); child:SetFrameLevel(level+8) end
 f.viewport.bar:EnableMouse(true); f.viewport:BindMouseWheel(f.search)
 -- Scroll children are containers, never opaque mouse shields over their rows.
 f.viewport:EnableMouse(false); f.viewport.child:EnableMouse(false)
 if f.Raise then f:Raise() end
 f.viewport.bar:SetValue(0); f.filling=nil; f:Show(); self:TrackTransientMenu(f,anchor); self:RenderConfigPopup()
end
function CS:ForgeDropdown(anchor,values,current,choose) return self:OpenConfigDropdown(anchor,values,current,choose) end

function CS:CreateForgeOptionRow(parent)
 local row=CreateFrame("Frame",nil,parent); row:SetHeight(62); row._configWidget=true
 row.label=self:ConfigText(row,"",12); row.label:SetPoint("TOPLEFT",row,"TOPLEFT",2,-2); row.label:SetHeight(18)
 row.desc=self:ConfigText(row,"",11,"muted"); row.desc:SetPoint("TOPLEFT",row,"TOPLEFT",2,-24)
 row.button=self:ConfigButton(row,"",180,26); row.button:SetPoint("TOPLEFT",row,"TOPLEFT",2,-23)
 row.colorButton=row.button
 row.edit=self:CreateEditBox(row,160,26); row.edit:SetPoint("TOPLEFT",row,"TOPLEFT",2,-23); row.edit:SetMaxLetters(1000)
 row.slider=CreateFrame("Slider",nil,row); row.slider:SetOrientation("HORIZONTAL"); row.slider:SetPoint("TOPLEFT",row,"TOPLEFT",2,-27); row.slider:SetHeight(18); self:StyleForgeSlider(row.slider,false)
 row.swatch=row.button:CreateTexture(nil,"OVERLAY"); row.swatch:SetPoint("LEFT",row.button,"LEFT",6,0); row.swatch:SetWidth(18); row.swatch:SetHeight(16)
 row.check=row.button:CreateTexture(nil,"OVERLAY"); row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); row.check:SetAllPoints(row.button)
 row.extra=self:ConfigButton(row,"",48,24); row.extra:SetPoint("TOPRIGHT",row,"TOPRIGHT",-2,-24)
 row.edit:SetScript("OnEnterPressed",function(edit) CS:CommitConfigEdit(row); edit:ClearFocus() end)
 row.edit:SetScript("OnEditFocusLost",function() if not row.updating and not CS.configBuilding then CS:CommitConfigEdit(row) end; if CS.forgeUIRefreshPending then CS.forgeUIRefreshPending=nil; CS:BuildForgePage() end end)
 row.edit:SetScript("OnEscapePressed",function(edit) row.updating=true; local value=CS:ForgeGetOption(row.descriptor); edit:SetText(value==nil and "" or tostring(value)); row.updating=nil; edit:ClearFocus(); CS:DismissTransientMenus() end)
 row.slider:SetScript("OnValueChanged",function(_,value)
  if row.updating or not row.descriptor then return end
  local d=row.descriptor; value=d.fractional and value or math.floor(value+.5)
  row.pendingValue=value; row.edit:SetText(d.fractional and string.format("%."..(d.precision or 2).."f",value) or tostring(value)); CS:UpdateConfigPreview(d.path,value)
 end)
 row.slider:SetScript("OnMouseUp",function() if row.pendingValue~=nil then local v=row.pendingValue; row.pendingValue=nil; CS:ForgeSetOption(row.descriptor,v) end end)
 row.slider:SetScript("OnEnter",function() local d=row.descriptor; if d and ControlTooltip then ControlTooltip:SetOwner(row.slider,"ANCHOR_RIGHT"); ControlTooltip:SetText(d.displayLabel or d.label); ControlTooltip:AddLine(d.desc or "",.75,.82,.9,true); if row.disabledReason then ControlTooltip:AddLine(row.disabledReason,1,.7,.3,true) end; ControlTooltip:Watch(function() if row.slider:IsVisible() then local enter=row.slider:GetScript("OnEnter");if enter then enter(row.slider) end else ControlTooltip:Hide() end end);ControlTooltip:Show() end end)
 row.slider:SetScript("OnLeave",function() if ControlTooltip then ControlTooltip:Hide() end end)
 row:EnableMouse(true); row:SetScript("OnEnter",function()
  local d=row.descriptor; if d and ControlTooltip then ControlTooltip:SetOwner(row,"ANCHOR_RIGHT"); ControlTooltip:SetText(d.label); ControlTooltip:AddLine(d.desc or "",.75,.82,.9,true); if row.disabledReason then ControlTooltip:AddLine(row.disabledReason,1,.7,.3,true) end;ControlTooltip:Watch(function() if row:IsVisible() then local enter=row:GetScript("OnEnter");if enter then enter(row) end else ControlTooltip:Hide() end end); ControlTooltip:Show() end
 end); row:SetScript("OnLeave",function() if ControlTooltip then ControlTooltip:Hide() end end)
 for _,owner in ipairs({row,row.button,row.edit,row.slider,row.extra}) do self:BindForgeScrollWheel(owner,parent) end
 return row
end
function CS:CommitConfigEdit(row)
 local d=row.descriptor; if row.updating or not d or not row.edit:IsShown() or row.disabledReason then return end
 local value=row.edit:GetText(); if tostring(self:ForgeGetOption(d) or "")~=value then self:ForgeSetOption(d,value) end
end
function CS:RenderForgeRow(row,d,y,width)
 row.updating=true
 -- Search/navigation highlights belong to one descriptor, not a pooled row.
 if self.configHighlighted==row and (not d.uid or not row.descriptor or row.descriptor.uid~=d.uid) then self:ApplyBackdrop(row,{0,0,0,0},{0,0,0,0});self.configHighlighted=nil end
 row.descriptor=d; row:ClearAllPoints(); row:SetPoint("TOPLEFT",row:GetParent(),"TOPLEFT",0,-y); row:SetWidth(width)
 row.label:ClearAllPoints(); row.label:SetPoint("TOPLEFT",row,"TOPLEFT",2,-2)
 row.edit:ClearAllPoints(); row.edit:SetPoint("TOPLEFT",row,"TOPLEFT",2,-23)
 row.edit:SetMultiLine(d.multiline and true or false); row.edit:SetHeight(d.multiline and 58 or 26); row.edit:SetMaxLetters(d.maxLength or 1000)
 row.button.descriptor=d
 row.label:SetWidth(width-8); row.label:SetText(d.displayLabel or d.label or ""); row.label:SetHeight(18)
 self:SetChromeText(row.label,d.kind=="heading" and "title" or "text",row)
 row.button:Hide(); row.edit:Hide(); row.slider:Hide(); row.swatch:Hide(); row.check:Hide(); row.extra:Hide(); row.desc:Hide(); if row.button.arrow then row.button.arrow:Hide() end
 row.disabledReason=self.ConfigDisabledReason and self:ConfigDisabledReason(d) or nil
 local v=self:ForgeGetOption(d); local height=60
 if d.kind=="heading" then row.label:SetHeight(22); self:SetChromeText(row.label,"title",row); height=30
 elseif d.kind=="info" then
  row.desc:SetWidth(width-8); row.desc:SetText(d.desc or ""); row.desc:SetHeight(math.min(120,math.max(32,row.desc:GetStringHeight()))); row.desc:Show(); height=28+row.desc:GetHeight()+8
 elseif d.kind=="toggle" then
  row.button:ClearAllPoints(); row.button:SetPoint("TOPLEFT",row,"TOPLEFT",2,-1); row.button:SetWidth(20); row.button:SetHeight(20)
  row.button.text:SetText(""); row.button:Show(); if v then local c=self:GetChromePalette("settings").icon; row.check:SetVertexColor(c[1],c[2],c[3],1); row.check:Show() end
  row.label:ClearAllPoints(); row.label:SetPoint("TOPLEFT",row,"TOPLEFT",29,-2); row.label:SetWidth(width-34); row.label:SetHeight(math.max(18,row.label:GetStringHeight())); height=math.max(32,row.label:GetHeight()+8)
  if d.path=="frame.nativeInputMode" then
   row.label:SetWidth(0);local textWidth=math.min(width-34,math.ceil(row.label:GetStringWidth()));row.label:SetWidth(textWidth)
   row.label:SetHeight(math.max(18,row.label:GetStringHeight()));height=math.max(32,row.label:GetHeight()+8)
   local groupWidth=20+9+textWidth
   row.button:ClearAllPoints();row.button:SetPoint("CENTER",row,"CENTER",10-groupWidth/2,0)
   row.label:ClearAllPoints();row.label:SetPoint("LEFT",row.button,"RIGHT",9,0)
  end
  row.button:SetScript("OnClick",function() if not row.disabledReason then CS:ForgeSetOption(d,not CS:ForgeGetOption(d)) end end)
 elseif d.kind=="text" then
  row.edit:SetWidth(width-8); row.edit:SetText(v==nil and "" or tostring(v)); row.edit:Show()
  if d.multiline then height=90 end
 elseif d.kind=="number" then
  row.edit:ClearAllPoints(); row.edit:SetPoint("TOPRIGHT",row,"TOPRIGHT",-2,-23); row.edit:SetWidth(66); row.edit:SetText(d.fractional and string.format("%."..(d.precision or 2).."f",tonumber(v) or 0) or tostring(v or 0)); row.edit:Show()
  if d.min and d.max and not d.noSlider then row.slider:SetWidth(math.max(60,width-86)); row.slider:SetMinMaxValues(d.min,d.max); row.slider:SetValueStep(d.fractional and 10^-(d.precision or 2) or 1); row.slider:SetValue(tonumber(v) or d.min); row.slider:Show() end
 else
  row.button:ClearAllPoints(); row.button:SetPoint("TOPLEFT",row,"TOPLEFT",2,-23); row.button:SetWidth(math.min(width-8,d.controlWidth or (d.kind=="action" and 280 or d.kind=="select" and 360 or width-8))); row.button:SetHeight(26); row.button.text:SetWidth(math.max(20,row.button:GetWidth()-12)); row.button:Show()
  local label=tostring(v or "Choose...")
  if d.kind=="action" then label=d.button or d.label; row.label:Hide(); row.button:ClearAllPoints(); row.button:SetPoint("TOPLEFT",row,"TOPLEFT",2,-1); height=34
  elseif d.kind=="color" then label="#"..tostring(v or "ffffff"); row.swatch:SetTexture(F.RGB(v)); row.swatch:Show()
  elseif d.kind=="font" or d.kind=="sound" or d.kind=="background" then label=self:ConfigMediaName(d.kind,v); if d.kind=="sound" then row.button:SetWidth(width-64); row.extra.text:SetText("Play"); row.extra:SetScript("OnClick",function() CS:PlayConfigSound(CS:ForgeGetOption(d)) end); row.extra:Show() end
  elseif d.kind=="select" then local values=type(d.values)=="function" and d.values(self) or d.values or {}; for _,entry in ipairs(values) do if entry.value==v then label=entry.label end end end
  row.button.text:SetText(label)
  if not row.button.arrow then row.button.arrow=row.button:CreateTexture(nil,"OVERLAY"); row.button.arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up"); row.button.arrow:SetWidth(18); row.button.arrow:SetHeight(18); row.button.arrow:SetPoint("RIGHT",row.button,"RIGHT",-3,0) end
  local dropdown=d.kind=="select" or d.kind=="font" or d.kind=="background" or d.kind=="sound"
  if dropdown then local c=self:GetChromePalette("settings").icon; row.button.arrow:SetVertexColor(c[1],c[2],c[3],1); row.button.arrow:Show(); row.button.text:SetWidth(math.max(20,row.button:GetWidth()-32)) else row.button.arrow:Hide() end
  row.button:SetScript("OnClick",function(button)
   if row.disabledReason then return end
   if d.kind=="action" then CS:RunConfigAction(d)
   elseif d.kind=="color" then CS:OpenConfigColor(d)
   else local values=d.values; local media=d.kind=="font" or d.kind=="sound" or d.kind=="background"; if media then values=CS:GetConfigMedia(d.kind,CS:ForgeGetOption(d)) end; CS:OpenConfigDropdown(button,values,CS:ForgeGetOption(d),function(value) CS:ForgeSetOption(d,value) end,media and d.kind or nil) end
  end)
 end
 if d.kind~="action" then row.label:Show() end
 row.label:SetAlpha(row.disabledReason and .5 or 1); row.desc:SetAlpha(row.disabledReason and .6 or 1); row.button:SetAlpha(row.disabledReason and .45 or 1); row.edit:SetAlpha(row.disabledReason and .45 or 1); row.slider:SetAlpha(row.disabledReason and .45 or 1); row.extra:SetAlpha(row.disabledReason and .45 or 1)
 if row.disabledReason then
  row.button:Disable(); row.extra:Disable(); row.edit:ClearFocus(); row.edit:EnableMouse(false); if row.edit.EnableKeyboard then row.edit:EnableKeyboard(false) end; row.slider:EnableMouse(false)
  if not row.disabledCover then
   local cover=CreateFrame("Frame",nil,row); row.disabledCover=cover; cover:SetAllPoints(row); cover:EnableMouse(true); CS:BindForgeScrollWheel(cover,row:GetParent())
   cover:SetScript("OnEnter",function() local fn=row:GetScript("OnEnter"); if fn then fn(row) end end)
   cover:SetScript("OnLeave",function() if ControlTooltip then ControlTooltip:Hide() end end)
  end
  row.disabledCover:SetFrameLevel(row:GetFrameLevel()+20); row.disabledCover:Show()
 else
  row.button:Enable(); row.extra:Enable(); row.edit:EnableMouse(true); if row.edit.EnableKeyboard then row.edit:EnableKeyboard(true) end; row.slider:EnableMouse(true)
  if row.disabledCover then row.disabledCover:Hide() end
 end
 row:SetHeight(height); row.updating=nil; row:Show(); return height+4
end
