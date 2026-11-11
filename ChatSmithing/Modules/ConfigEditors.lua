-- Named entry editors. Imports remain data-only; drafts apply as one explicit edit.
local CS,F=ChatSmithing,ChatSmithing.Forge
function CS:SaveConfigMapEntry()
 local f=self.configMap; if not f then return end
 local key=F.Trim(f.key:GetText()); if key=="" then return true end
 local mode=f.options.mode or "text"
 if #key>80 or key:find("[|\r\n%c]") then f.note:SetText("Use a name up to 80 characters without chat markup."); return end
 if f.options.keyCase=="upper" then key=key:upper() elseif f.options.keyCase~="preserve" then key=F.Lower(key) end
 local value; if mode=="boolean" then value=f.booleanValue else value=F.Trim(f.value:GetText()) end
 if mode=="color" then value=tostring(value):gsub("^#",""); if not value:match("^%x%x%x%x%x%x$") then f.note:SetText("Choose a color or enter six hexadecimal digits."); return end end
 if type(value)=="string" and #value>1000 then f.note:SetText("Values can contain up to 1000 characters."); return end
 if key~=f.selected and f.draft[key]~=nil then f.note:SetText("That name exists. Select it in the list to edit it."); return end
 if key~=f.selected and not (f.selected and f.draft[f.selected]~=nil) and #F.Keys(f.draft)>=(f.options.limit or 500) then f.note:SetText("The entry limit has been reached."); return end
 if f.selected and f.selected~=key then f.draft[f.selected]=nil end
 f.draft[key]=value; f.selected=key; f.note:SetText("Entry saved to this draft. Apply saves the complete list."); self:RefreshConfigMap(); return true
end
function CS:RefreshConfigMap()
 local f=self.configMap; if not f then return end
 local list={}; for _,key in ipairs(F.Keys(f.draft)) do list[#list+1]={label=key,value=key} end
 f.list:SetItems(list,f.selected,function(item)
  f.selected=item.value; f.key:SetText(item.value); local value=f.draft[item.value]
  f.value:SetText(type(value)=="boolean" and tostring(value) or value or ""); f.booleanValue=value==true
  f.boolean.text:SetText(value and "Enabled" or "Disabled"); CS:RefreshConfigMap()
 end)
 if f.options.mode=="boolean" then f.value:Hide(); f.color:Hide(); f.boolean.text:SetText(f.booleanValue and "Enabled" or "Disabled"); f.boolean:Show()
 else f.value:Show(); f.boolean:Hide(); if f.options.mode=="color" then f.color:Show() else f.color:Hide() end end
end
function CS:OpenConfigMap(title,map,options)
 options=options or {}
 if not self.configMap then
  local f=CreateFrame("Frame","ChatSmithing_EntryEditor",UIParent); self.configMap=f; f:SetWidth(700); f:SetHeight(440); f:SetPoint("CENTER",UIParent,"CENTER",0,0); f:SetClampedToScreen(true); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true)
  f.title=self:ConfigText(f,"",15,"title"); f.title:SetPoint("TOPLEFT",f,"TOPLEFT",16,-14); f.title:SetHeight(24); f.title:SetWidth(620)
  f.close=self:ConfigButton(f,"X",26,24,function() f:Hide() end); f.close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-12,-12)
  f.list=self:CreateConfigList(f); f.list:SetPoint("TOPLEFT",f,"TOPLEFT",14,-54); f.list:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",14,74); f.list:SetWidth(194); f.list:SetHeight(310)
  f.keyLabel=self:ConfigText(f,"Name",12); f.keyLabel:SetPoint("TOPLEFT",f,"TOPLEFT",226,-58); f.keyLabel:SetWidth(430); f.keyLabel:SetHeight(18)
  f.key=self:CreateEditBox(f,440,28); f.key:SetPoint("TOPLEFT",f,"TOPLEFT",226,-82)
  f.valueLabel=self:ConfigText(f,"Value",12); f.valueLabel:SetPoint("TOPLEFT",f,"TOPLEFT",226,-126); f.valueLabel:SetWidth(430); f.valueLabel:SetHeight(18)
  f.value=self:CreateEditBox(f,440,28); f.value:SetPoint("TOPLEFT",f,"TOPLEFT",226,-150); f.value:SetMaxLetters(1000)
  f.boolean=self:ConfigButton(f,"Enabled",150,28,function(b) f.booleanValue=not f.booleanValue; b.text:SetText(f.booleanValue and "Enabled" or "Disabled") end); f.boolean:SetPoint("TOPLEFT",f,"TOPLEFT",226,-150)
  f.color=self:ConfigButton(f,"Choose color",120,26,function()
   CS:OpenConfigColor({label="Entry color",kind="color",noApply=true,get=function() return f.value:GetText() end,set=function(_,v) f.value:SetText(v) end})
  end); f.color:SetPoint("TOPLEFT",f,"TOPLEFT",226,-186)
  f.new=self:ConfigButton(f,"New entry",90,27,function() f.selected=nil; f.key:SetText(""); f.value:SetText(""); f.booleanValue=true; CS:RefreshConfigMap(); f.key:SetFocus() end); f.new:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",16,38)
  f.remove=self:ConfigButton(f,"Remove",90,27,function() if f.selected then f.draft[f.selected]=nil; f.selected=nil; f.key:SetText(""); f.value:SetText(""); CS:RefreshConfigMap() end end); f.remove:SetPoint("LEFT",f.new,"RIGHT",8,0)
  f.save=self:ConfigButton(f,"Save entry",110,28,function() CS:SaveConfigMapEntry() end); f.save:SetPoint("TOPLEFT",f,"TOPLEFT",226,-228)
  f.note=self:ConfigText(f,"",11,"muted"); f.note:SetPoint("TOPLEFT",f,"TOPLEFT",226,-272); f.note:SetWidth(430); f.note:SetHeight(70)
  f.apply=self:ConfigButton(f,"Apply list",110,28,function()
   if not CS:SaveConfigMapEntry() then return end
   for k in pairs(f.target) do f.target[k]=nil end; for k,v in pairs(f.draft) do f.target[k]=v end
   if f.options.applied then f.options.applied(f.target) end
   CS.configUndo={}; CS:ApplyForgeSettings(); f:Hide(); CS:RefreshControlCenter(); CS:ForgeStatus("Saved "..f.title:GetText()..".",true)
  end); f.apply:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-16,14)
  f.cancel=self:ConfigButton(f,"Cancel",90,28,function() f:Hide() end); f.cancel:SetPoint("RIGHT",f.apply,"LEFT",-8,0)
  for _,edit in ipairs({f.key,f.value}) do edit:SetScript("OnEscapePressed",function() f:Hide() end); edit:SetScript("OnEnterPressed",function() CS:SaveConfigMapEntry() end) end
  f:SetScript("OnHide",function() f.key:ClearFocus(); f.value:ClearFocus() end)
  self:RegisterEscapeMenu(f)
 end
 local f=self.configMap; f.options=options; f.target=map; f.draft=F.Copy(map); f.selected=nil; f.title:SetText(title); f.key:SetText(""); f.value:SetText(""); f.booleanValue=true
 f.note:SetText("Select an entry to edit it, or choose New entry. Changes stay in this draft until Apply list. Cancel discards the draft.")
 f.valueLabel:SetText(options.mode=="color" and "Color" or options.mode=="boolean" and "Enabled state" or "Replacement / value")
 f:SetScale(math.max(.3,math.min(1,(UIParent:GetWidth()-24)/700,(UIParent:GetHeight()-24)/440)))
 self:ApplyBackdrop(f,{.025,.035,.05,1},self:GetChromePalette("settings").buttonBorder); f:Show(); self:RefreshConfigMap()
end
function CS:EditForgeMap(title,map)
 local colors=title:lower():find("color",1,true)~=nil
 self:OpenConfigMap(title,map,{mode=colors and "color" or "text"})
end
function CS:EditForgeColorTypes()
 local map={}; for k,v in pairs(self.forge.formats.messageColors) do map[k:upper()]=v end
 self:OpenConfigMap("Message colors",map,{mode="color",keyCase="upper",applied=function(result) CS.forge.formats.messageColors=F.Copy(result) end})
end
local extra=CS.ConfigExtraRows
function CS:ConfigExtraRows(page)
 local out=extra(self,page)
 if page=="dictionaries" then
  out[#out+1]={kind="action",label="Manage learned words",section="Personal vocabulary",desc="Browse or remove imported and learned words in the selected language.",run=function()
   local lang=CS.forge.writing.language; CS.forge.writing.customWords[lang]=CS.forge.writing.customWords[lang] or {}
   CS:OpenConfigMap("Personal words: "..lang,CS.forge.writing.customWords[lang],{mode="boolean",limit=20000,applied=function() if CS.loadedCustomLanguages then CS.loadedCustomLanguages[lang]=nil end end})
  end}
 end
 return out
end
local descriptors=CS.GetConfigDescriptors
function CS:GetConfigDescriptors(...)
 local out=descriptors(self,...)
 for _,d in ipairs(out) do
  if d.label=="Per-mode sticky settings" then d.run=function() CS:OpenConfigMap("Sticky modes",CS.forge.input.stickyModes,{mode="boolean",keyCase="upper"}) end end
 end
 return out
end
local text=CS.ShowForgeText
function CS:ShowForgeText(...)
 text(self,...)
 local f=self.forgeText
 f:SetScale(math.max(.3,math.min(1,(UIParent:GetWidth()-24)/680,(UIParent:GetHeight()-24)/460)))
 f.viewport:ClearAllPoints(); f.viewport:SetPoint("TOPLEFT",f,"TOPLEFT",16,-48); f.viewport:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-16,90)
 f.edit:ClearAllPoints(); f.edit:SetPoint("TOPLEFT",f.viewport.child,"TOPLEFT",0,0); f.edit:SetWidth(628)
 f.note:ClearAllPoints(); f.note:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",16,12); f.note:SetWidth(510); f.note:SetHeight(66)
 self:ApplyBackdrop(f,{.025,.035,.05,1},self:GetChromePalette("settings").buttonBorder)
 if not f._configCleanup then f._configCleanup=true; f:HookScript("OnHide",function() f.edit:ClearFocus() end); f.edit:SetScript("OnEscapePressed",function() f:Hide() end) end
end
local applyProfile=CS.ApplyProfile
function CS:ApplyProfile(name)
 if InCombatLockdown and InCombatLockdown() then return applyProfile(self,name) end
 if not ChatSmithingDB.profiles[name] then return applyProfile(self,name) end
 -- Finish this profile's pending color edit before changing its field context.
 if ColorPickerFrame and ColorPickerFrame._csConfigColorFinish then ColorPickerFrame:Hide() end
 if self.configMap then self.configMap:Hide() end
 self.configUndo={}; return applyProfile(self,name)
end
