-- Shared presentation with explicit per-view/tab overrides and bounded alerts.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionLoader("ViewStyles",function()
local viewDefaults={enabled=false,font="",size=12,outline="",spacing=0,paragraph=false,align="LEFT",fading=false,timeVisible=120,fadeDuration=3,monochrome=false,shadowEnabled=false,shadowColor="000000",shadowOpacity=1,shadowX=1,shadowY=-1,timestamps=true,timestampColor="inherit",eventNames=false,eventBypass=false,notificationsEnabled=true,notificationDestination="inherit",scrollEnabled=true,scrollLines=3,scrollModified=9,returnDelay=0}
local tabDefaults={enabled=false,font="Fonts\\FRIZQT__.TTF",fontSize=11,height=22,gap=3,offsetX=0,offsetY=0,scale=1,normalizeScale=false,textColor="d7ebff",textAlpha=1,labelVisible=true,shape="text",marker="none",markerColor="73cfff",flash=false,duration=10,forever=false,keepInactive=false,alertText="ffffff",alertBorder="73cfff"}
local function hex(v) return type(v)=="string" and v:match("^%x%x%x%x%x%x$") end
CS:RegisterEvolution("presentation",{views={},tabs={},tabStyles={},tabTextures=true,minWidth=320,maxWidth=1600,minHeight=175,maxHeight=1200,wheelPolicy="legacy",searchActive=1,searchInactive=1},function(c,p)
 for _,key in ipairs({"views","tabs","tabStyles"}) do if type(c[key])~="table" then return nil,"Invalid view presentation" end end
 if not CS:EvolutionNumber(c.minWidth,80,4000) or not CS:EvolutionNumber(c.maxWidth,c.minWidth,8000) or not CS:EvolutionNumber(c.minHeight,50,3000) or not CS:EvolutionNumber(c.maxHeight,c.minHeight,6000) or not CS:EvolutionChoice(c.wheelPolicy,{"legacy","prat","normal"}) or not CS:EvolutionNumber(c.searchActive,0,1) or not CS:EvolutionNumber(c.searchInactive,0,1) then return nil,"Invalid window or wheel limits" end
 for _,key in ipairs({"views","tabs"}) do
  local n=0;for id,v in pairs(c[key]) do
   n=n+1;if n>117 or type(id)~="string" or #id>80 or type(v)~="table" then return nil,"Invalid scoped style" end;F.Merge(v,viewDefaults)
   for field,default in pairs(viewDefaults) do if type(v[field])~=type(default) then return nil,"Invalid view "..field end end
   if not CS:EvolutionNumber(v.size,4,100) or not CS:EvolutionNumber(v.spacing,0,30) or not CS:EvolutionNumber(v.timeVisible,1,3600) or not CS:EvolutionNumber(v.fadeDuration,0,60) or not CS:EvolutionNumber(v.shadowOpacity,0,1) or not CS:EvolutionNumber(v.shadowX,-10,10) or not CS:EvolutionNumber(v.shadowY,-10,10) or not hex(v.shadowColor) or not CS:EvolutionChoice(v.align,{"LEFT","CENTER","RIGHT"}) or not CS:EvolutionChoice(v.outline,{"","OUTLINE","THICKOUTLINE"}) or not CS:EvolutionNumber(v.scrollLines,1,50) or not CS:EvolutionNumber(v.scrollModified,1,100) or not CS:EvolutionNumber(v.returnDelay,0,3600) or not (v.timestampColor=="inherit" or v.timestampColor=="message" or hex(v.timestampColor)) or #v.font>260 then return nil,"Invalid scoped font, clock or scroll style" end
   if #v.notificationDestination>100 then return nil,"Invalid view notification destination" end
  end
 end
 local n=0;for id,t in pairs(c.tabStyles) do
  n=n+1;if n>100 or not p.tabs[id] or type(t)~="table" then return nil,"Invalid detailed tab style" end;F.Merge(t,tabDefaults)
  for field,default in pairs(tabDefaults) do if type(t[field])~=type(default) then return nil,"Invalid tab "..field end end
  if not hex(t.textColor) or not CS:EvolutionNumber(t.textAlpha,0,1) or not CS:EvolutionChoice(t.shape,{"text","square","circle"}) then return nil,"Invalid tab label color or shape" end
  if not CS:EvolutionNumber(t.fontSize,4,100) or not CS:EvolutionNumber(t.height,12,120) or not CS:EvolutionNumber(t.gap,0,30) or not CS:EvolutionNumber(t.offsetX,-500,500) or not CS:EvolutionNumber(t.offsetY,-500,500) or not CS:EvolutionNumber(t.scale,.5,3) or not CS:EvolutionNumber(t.duration,0,3600) or not hex(t.markerColor) or not hex(t.alertText) or not hex(t.alertBorder) or #t.font>260 or not CS:EvolutionChoice(t.marker,{"none","circle","star","circle_raid","diamond","triangle","moon","square","cross","skull"}) then return nil,"Invalid detailed tab appearance" end
 end;return true
end)
function CS:GetEvolutionViewConfig(id,tabScope)
 local p=self:GetEvolution("presentation");local map=tabScope and p.tabs or p.views
 if not map[id] then
  local v=F.Copy(viewDefaults);local a=self.forge.appearance
  for _,k in ipairs({"font","size","outline","spacing","paragraph","fading","timeVisible","fadeDuration","monochrome","shadowEnabled","shadowColor","shadowOpacity","shadowX","shadowY"}) do if a[k]~=nil then v[k]=a[k] end end
  v.align=self.frameDB.messageAlign or "LEFT";v.eventNames=self.forge.formats.showEventNames;v.scrollLines=a.scrollLines or 3;map[id]=v
 end
 return map[id]
end
function CS:GetEvolutionView(tabId)
 if not self.forge then return end
 local p=self:GetEvolution("presentation");local view=p.views[self.evolutionRenderView or "main"]
 if view and view.enabled then return view end
 if self.IsEvolutionCombatPane and self:IsEvolutionCombatPane(self.evolutionRenderView or "main") then return end
 local tab=p.tabs[tabId or self.frameDB.activeTab];if tab and tab.enabled then return tab end
end
function CS:GetEvolutionTabStyle(id)
 local p=self:GetEvolution("presentation");if not p.tabStyles[id] then p.tabStyles[id]=F.Copy(tabDefaults) end;return p.tabStyles[id]
end
local font=CS.ApplyForgeFont
function CS:ApplyForgeFont(owner,size)
 if owner and self.mainWindow and owner==self.mainWindow.input and self.LayoutInputPlus and self.frameDB and not self.frameDB.nativeInputMode then return end
 local id=owner and owner._csViewId
 local old=self.evolutionRenderView;if id then self.evolutionRenderView=id end
 local style=id and self:GetEvolutionView(owner._csTabId)
 local a=self.forge and self.forge.appearance;local result
 if style and a then
  local effective=owner._csEffectiveStyle;local key=tostring(self.formatRevision)..":"..tostring(style.font)..":"..style.size..":"..style.spacing..":"..tostring(style.fading)..":"..style.timeVisible..":"..style.fadeDuration..":"..style.outline..":"..tostring(style.monochrome)..":"..tostring(style.shadowEnabled)..":"..style.shadowColor..":"..style.shadowOpacity..":"..style.shadowX..":"..style.shadowY
  if not effective or owner._csEffectiveStyleKey~=key then effective=F.Copy(a);for k,v in pairs(style) do if k~="font" or v~="" then effective[k]=v end end;owner._csEffectiveStyle=effective;owner._csEffectiveStyleKey=key end
  self.forge.appearance=effective;local ok,value=pcall(font,self,owner,style.size);self.forge.appearance=a;if not ok then error(value) end;result=value
 else result=font(self,owner,size) end
 local align=style and style.align or self.frameDB and self.frameDB.messageAlign or "LEFT"
 if owner and owner.SetJustifyH and owner._csViewId and owner._csEvolutionAlign~=align then owner:SetJustifyH(align);owner._csEvolutionAlign=align end
 self.evolutionRenderView=old;return result
end
local render=CS.GetRenderableLine
function CS:GetRenderableLine(record,tabId,...)
 local v=self:GetEvolutionView(tabId)
 if not v then return render(self,record,tabId,...) end
 local event,paragraph=self.forge.formats.showEventNames,self.forge.appearance.paragraph
 self.forge.formats.showEventNames=v.eventNames;self.forge.appearance.paragraph=v.paragraph
 local ok,text=pcall(render,self,record,tabId,...);self.forge.formats.showEventNames=event;self.forge.appearance.paragraph=paragraph
 if not ok then error(text) end;return text
end
function CS:EvolutionWheel(owner,id,delta)
 local old=self.evolutionRenderView;self.evolutionRenderView=id;local view=self:GetEvolutionView(owner._csTabId);self.evolutionRenderView=old
 if view and not view.scrollEnabled then return end
 self:HideChatHyperlinkTooltip("scroll")
 local policy=self:GetEvolution("presentation").wheelPolicy
 local shift=IsShiftKeyDown and IsShiftKeyDown();local control=IsControlKeyDown and IsControlKeyDown()
 if id=="main" and not view and policy=="legacy" then for i=1,F.Clamp(self.forge.appearance.scrollLines,1,10) do self:ScrollChat(delta>0 and "up" or "down",shift,"mousewheel") end;return end
 local endpoint=policy=="legacy" and shift or policy=="prat" and control
 if endpoint then if delta>0 then owner:ScrollToTop() else owner:ScrollToBottom() end
 else local speed=view and (shift and policy=="prat" and view.scrollModified or view.scrollLines) or self.forge.appearance.scrollLines or 3;for i=1,math.floor(speed) do if delta>0 then owner:ScrollUp() else owner:ScrollDown() end end end
 if id=="main" then self.userScrolledUp=not owner:AtBottom();if not self.userScrolledUp then self.scrollPending=false end;self:UpdateScrollNotice(self.scrollPending==true) end
 if view and view.returnDelay>0 and not owner:AtBottom() then
  self.evolutionScrollReturns=self.evolutionScrollReturns or {};self.evolutionScrollReturns[id]={owner=owner,due=GetTime()+view.returnDelay}
  if not self.evolutionReturnTimer then self.evolutionReturnTimer=CreateFrame("Frame");self.evolutionReturnTimer:Hide();self.evolutionReturnTimer:SetScript("OnUpdate",function(timer)
   local now=GetTime();for key,state in pairs(self.evolutionScrollReturns) do if now>=state.due then if self._csHyperlinkTooltipOwner==state.owner and self._csHyperlinkTooltipLink then state.due=now+.5 else state.owner:ScrollToBottom();if key=="main" then self.userScrolledUp=false end;self.evolutionScrollReturns[key]=nil end end end
   if not next(self.evolutionScrollReturns) then timer:Hide() end
  end) end;self.evolutionReturnTimer:Show()
 end
end
local build=CS.BuildForgePane
function CS:BuildForgePane(cfg)
 local p=build(self,cfg);p.chat._csViewId=cfg.id;p.chat._csTabId=cfg.tab
 p.chat:SetScript("OnMouseWheel",function(owner,delta) self:EvolutionWheel(owner,cfg.id,delta);if owner:AtBottom() then p.pending=0;p.bottom.text:SetText("End") end end)
 return p
end
local paneRefresh=CS.RefreshForgePane
function CS:RefreshForgePane(pane,incoming)
 if self.IsEvolutionCombatPane and self:IsEvolutionCombatPane(pane.cfg.id) then if not incoming then self:RenderEvolutionCombatPane(pane) end;return end
 local old=self.evolutionRenderView;self.evolutionRenderView=pane.cfg.id;pane.chat._csViewId=pane.cfg.id;pane.chat._csTabId=pane.cfg.tab
 local view=self:GetEvolutionView(pane.cfg.tab)
 if view and view.eventBypass then
  if not incoming then self:RenderEvolutionAllEvents(pane.chat,pane.cfg.id,pane.cfg.search or "") end
  self:ApplyForgeFont(pane.chat);pane.title:SetText(pane.cfg.name.." / All accepted events")
 else local ok,why=pcall(paneRefresh,self,pane,incoming);if not ok then self.evolutionRenderView=old;error(why) end end
 self.evolutionRenderView=old
end
function CS:EvolutionAllEventList()
 local ring=self.evolutionAllEvents;local list={};if not ring then return list end
 for i=1,ring.count do list[i]=ring.items[(ring.head+i-2)%1000+1] end;return list
end
function CS:RenderEvolutionAllEvents(chat,id,query,incoming)
 if not chat then return end
 if not incoming and self._csHyperlinkTooltipOwner==chat and self._csHyperlinkTooltipLink then self:ScheduleMessageRefresh();return end
 local old=self.evolutionRenderView;self.evolutionRenderView=id;local offset=chat.GetCurrentScroll and chat:GetCurrentScroll() or 0
 local tab=id=="main" and self.frameDB.activeTab or self.forgePanes and self.forgePanes[id] and self.forgePanes[id].cfg.tab
 local function paint(rec) if self:IsChatRecordAfterClear(tab,rec) and (F.Trim(query)=="" or F.Lower(F.Plain(rec.text)):find(F.Lower(query),1,true)) then local r,g,b=self:GetLineRenderRGB(rec);chat:AddMessage(self:GetRenderableLine(rec),r or 1,g or 1,b or 1);return true end end
 if incoming then if paint(incoming) and offset>0 and chat.SetScrollOffset then chat:SetScrollOffset(offset+1) end
 else
  chat:Clear();for _,rec in ipairs(self:EvolutionAllEventList()) do paint(rec) end
  for _,rec in ipairs(self.messages[tab] or {}) do if type(rec)=="table" and rec.diagnostic and self:IsChatRecordAfterClear(tab,rec) then local r,g,b=self:GetLineRenderRGB(rec);chat:AddMessage(rec.text,r,g,b) end end
  if chat.SetScrollOffset then chat:SetScrollOffset(offset) end
 end
 self.evolutionRenderView=old
end
local append=CS.AppendActiveLinePreserveScroll
function CS:AppendActiveLinePreserveScroll(item)
 if self.IsEvolutionCombatPane and self:IsEvolutionCombatPane("main") then return end
 local v=self:GetEvolutionView(self.frameDB.activeTab);if v and v.eventBypass then return end
 return append(self,item)
end
local route=CS.RouteMessage
function CS:RouteMessage(...)
 local rec=route(self,...)
 if type(rec)=="table" and self.evolutionAllCapture and not rec.filterBlocked then
  local ring=self.evolutionAllEvents;if not ring then ring={items={},head=1,count=0};self.evolutionAllEvents=ring end
  if ring.count<1000 then ring.count=ring.count+1;ring.items[(ring.head+ring.count-2)%1000+1]=rec else ring.items[ring.head]=rec;ring.head=ring.head%1000+1 end
  local old=self.evolutionRenderView;self.evolutionRenderView="main";local v=self:GetEvolutionView(self.frameDB.activeTab)
  if v and v.eventBypass and not (self.IsEvolutionCombatPane and self:IsEvolutionCombatPane("main")) then self:RenderEvolutionAllEvents(self.mainWindow.chat,"main",self:GetSearchState().query or "",rec) end
  for id,p in pairs(self.forgePanes or {}) do self.evolutionRenderView=id;v=self:GetEvolutionView(p.cfg.tab);if p:IsShown() and v and v.eventBypass and not (self.IsEvolutionCombatPane and self:IsEvolutionCombatPane(id)) then self:RenderEvolutionAllEvents(p.chat,id,p.cfg.search or "",rec) end end
  self.evolutionRenderView=old
 end;return rec
end
local refresh=CS.RefreshMessages
function CS:RefreshMessages(force)
 local custom=self.IsEvolutionCombatPane and self:IsEvolutionCombatPane("main")
 if custom and self.mainWindow then
  if not self.evolutionMainCombatView then
   local main=self.mainWindow;self.evolutionMainCombatView={cfg={id="main"},chat=main.chat,IsShown=function() return main:IsShown() end}
   main:HookScript("OnHide",function() self:UpdateEvolutionCombatCollector() end);main:HookScript("OnShow",function() self:UpdateEvolutionCombatCollector() end)
  end
  self:RenderEvolutionCombatPane(self.evolutionMainCombatView)
 else local view=self:GetEvolutionView(self.frameDB and self.frameDB.activeTab)
  if view and view.eventBypass then self:RenderEvolutionAllEvents(self.mainWindow and self.mainWindow.chat,"main",self:GetSearchState().query or "")
  else return refresh(self,force) end
 end
 for _,pane in pairs(self.forgePanes or {}) do if pane:IsShown() then self:RefreshForgePane(pane) end end
end
local style=CS.StyleTabButton
function CS:StyleTabButton(tab,cfg,b)
 style(self,tab,cfg,b);if not self.forge then return end
 if not self:GetEvolution("presentation").tabTextures then self:ApplyBackdrop(b,{0,0,0,0},{0,0,0,0}) end
 local t=self:GetEvolution("presentation").tabStyles[tab.id];if not t or not t.enabled then
  if b._csDetailedFont then b._csDetailedFont=nil;b.text:SetFont("Fonts\\FRIZQT__.TTF",11,"");b:SetScale(1) end;if b.evolutionLabel then b.evolutionLabel:Hide() end;b.text:Show()
  local alert=self.evolutionTabAlerts and self.evolutionTabAlerts[tab.id]
  if alert and (not t or t.keepInactive or self.frameDB.activeTab~=tab.id) and alert.bright then self:ApplyBackdrop(b,self:GetTheme().active,{F.RGB(t and t.alertBorder or "73cfff")}) end
  return
 end
 if b._csDetailedFont~=t.font..":"..t.fontSize then b.text:SetFont(t.font,t.fontSize,"");b._csDetailedFont=t.font..":"..t.fontSize end
 b:SetHeight(t.height);local parent=b.GetParent and b:GetParent();local relative=parent and parent:GetEffectiveScale()/math.max(.01,UIParent:GetEffectiveScale()) or 1;b:SetScale(t.normalizeScale and t.scale/math.max(.01,relative) or t.scale)
 local r,g,blue=F.RGB(t.textColor);b.text:SetTextColor(r,g,blue,t.textAlpha)
 local marker=t.marker
 if marker=="circle" then b.text:SetText("|cff"..t.markerColor.."●|r "..(self:StyledTabLabel(tab,cfg) or self.tabNames[tab.id] or tab.name))
 elseif marker~="none" then
  local icons={star=1,circle_raid=2,diamond=3,triangle=4,moon=5,square=6,cross=7,skull=8};local index=icons[marker]
  if index then b.text:SetText("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_"..index..":14|t "..(self:StyledTabLabel(tab,cfg) or self.tabNames[tab.id] or tab.name)) end
 end
 if t.shape~="text" and t.labelVisible then
  if not b.evolutionLabel then b.evolutionLabel=b:CreateTexture(nil,"OVERLAY");b.evolutionLabel:SetTexture("Interface\\AddOns\\ChatSmithing\\Media\\Icons\\labels.tga");b.evolutionLabel:SetPoint("CENTER",b,"CENTER",0,0) end
  local label=b.evolutionLabel;label:SetWidth(math.max(8,math.min(t.height-4,24)));label:SetHeight(math.max(8,math.min(t.height-4,24)));label:SetTexCoord(t.shape=="square" and 0 or .5,t.shape=="square" and .5 or 1,0,1);label:SetVertexColor(r,g,blue,t.textAlpha);label:Show();b.text:Hide()
 else if b.evolutionLabel then b.evolutionLabel:Hide() end;if t.labelVisible then b.text:Show() else b.text:Hide() end end
 local alert=self.evolutionTabAlerts and self.evolutionTabAlerts[tab.id]
 if alert and (t.keepInactive or self.frameDB.activeTab~=tab.id) then b.text:SetTextColor(F.RGB(t.alertText));if not t.flash or alert.bright then self:ApplyBackdrop(b,self:GetTheme().active,{F.RGB(t.alertBorder)}) end end
end
local tabLayout=CS.LayoutForgeTabs
function CS:LayoutForgeTabs(...)
 local result=tabLayout(self,...);if not self.mainWindow or not self.forge then return result end
 local changed=false;for _,t in pairs(self:GetEvolution("presentation").tabStyles) do if t.enabled then changed=true;break end end
 if not changed then return result end
 local dock=self.mainWindow.tabDock;local vertical=self.forge.appearance.tabSide=="left" or self.forge.appearance.tabSide=="right"
 local x,y,row=0,0,1;local rowHeight=22;local available=math.max(80,dock:GetWidth()-30)
 for i,tab in ipairs(self.tabs) do local b=dock.buttons[i];if b and b:IsShown() then
  local t=self:GetEvolution("presentation").tabStyles[tab.id];local h=t and t.enabled and t.height*t.scale or b:GetHeight();local gap=t and t.enabled and t.gap or 3
  if vertical then x=0 elseif x>0 and x+b:GetWidth()*b:GetScale()>available then y=y+rowHeight;row=row+1;x=0;rowHeight=22 end
  rowHeight=math.max(rowHeight,h+gap);b:ClearAllPoints();b:SetPoint("TOPLEFT",dock,"TOPLEFT",x+(t and t.enabled and t.offsetX or 0),-y+(t and t.enabled and t.offsetY or 0));x=x+b:GetWidth()*b:GetScale()+gap;if vertical then y=y+h+gap end
 end end
 if not vertical then dock._csRowHeight=rowHeight;dock.rows=math.min(row,self.frameDB.tabMaxRows or 2);dock:SetHeight(math.max(22,dock.rows*rowHeight)) end
 return result
end
function CS:StartEvolutionTabAlert(id)
 local t=self:GetEvolution("presentation").tabStyles[id];if not t or self.frameDB.activeTab==id and not t.keepInactive then return end
 if not t.flash and not t.keepInactive then return end
 self.evolutionTabAlerts=self.evolutionTabAlerts or {};self.evolutionTabAlerts[id]={untilTime=t.forever and math.huge or GetTime()+t.duration,bright=true}
 if not self.evolutionAlertTimer then self.evolutionAlertTimer=CreateFrame("Frame");self.evolutionAlertTimer:Hide();self.evolutionAlertTimer:SetScript("OnUpdate",function(timer,elapsed)
  timer.elapsed=(timer.elapsed or 0)+(elapsed or 0);if timer.elapsed<.35 then return end;timer.elapsed=0;local now=GetTime()
  for tab,a in pairs(self.evolutionTabAlerts) do if now>=a.untilTime or not self.db.tabs[tab] then self.evolutionTabAlerts[tab]=nil else a.bright=not a.bright end end
  self:RefreshTabs();if not next(self.evolutionTabAlerts) then timer:Hide() end
 end) end;self.evolutionAlertTimer:Show()
end
local added=CS.ForgeRecordAdded
function CS:ForgeRecordAdded(id,record)
 added(self,id,record);if self.forge then self:StartEvolutionTabAlert(id) end
end
local notify=CS.ForgeNotifyRecord
function CS:ForgeNotifyRecord(record)
 if self.evolutionEmitting then return end
 if not self.forge or type(record)~="table" then return notify(self,record) end
 local matches,allowed,destination=0,0,nil;local oldView=self.evolutionRenderView
 local function view(id,tab)
  self.evolutionRenderView=id;local v=self:GetEvolutionView(tab)
  if (v and v.eventBypass) or tab and self:ForgeTabAccepts(tab,record,true) then
   matches=matches+1;if not v or v.notificationsEnabled~=false then allowed=allowed+1;if v and v.notificationDestination~="inherit" and not destination then destination=v.notificationDestination end end
  end
 end
 if self.mainWindow and self.mainWindow:IsShown() and not (self.IsEvolutionCombatPane and self:IsEvolutionCombatPane("main")) then view("main",self.frameDB.activeTab) end
 for _,id in ipairs(F.Keys(self.forgePanes or {})) do local p=self.forgePanes[id];if p:IsShown() and not (self.IsEvolutionCombatPane and self:IsEvolutionCombatPane(id)) then view(id,p.cfg.tab) end end
 self.evolutionRenderView=oldView;if matches>0 and allowed==0 then return end
 local old=self.evolutionNotificationDestination;self.evolutionNotificationDestination=destination
 local ok,result=pcall(notify,self,record);self.evolutionNotificationDestination=old;if not ok then error(result) end;return result
end
local active=CS.SetActiveTab
function CS:SetActiveTab(id,...)
 if id and self.evolutionTabAlerts then local t=self.forge and self:GetEvolution("presentation").tabStyles[id];if not t or not t.keepInactive then self.evolutionTabAlerts[id]=nil end end
 return active(self,id,...)
end
function CS:ApplyEvolutionViews()
 if not self.mainWindow then return end
 local p=self:GetEvolution("presentation")
 self.mainWindow.chat._csViewId="main";self.mainWindow.chat._csTabId=self.frameDB.activeTab
 self.mainWindow.chat:SetScript("OnMouseWheel",function(owner,delta) self:EvolutionWheel(owner,"main",delta) end)
 self.evolutionAllCapture=false;for _,map in ipairs({p.views,p.tabs}) do for _,v in pairs(map) do if v.enabled and v.eventBypass then self.evolutionAllCapture=true end end end
 local search=self.mainWindow.searchBox or self.mainWindow.searchEdit or self.mainWindow.search
 if search and search.SetAlpha then search:SetAlpha(search.HasFocus and search:HasFocus() and p.searchActive or p.searchInactive);if not search._csAlphaHook then search._csAlphaHook=true;search:HookScript("OnEditFocusGained",function(e) e:SetAlpha(self:GetEvolution("presentation").searchActive) end);search:HookScript("OnEditFocusLost",function(e) e:SetAlpha(self:GetEvolution("presentation").searchInactive) end) end end
end
local layout=CS.LayoutMainWindow
function CS:LayoutMainWindow(...)
 local result=layout(self,...);if self.forge then self:ApplyEvolutionViews() end;return result
end
CS:RegisterEvolutionInitializer(function(self) self:ApplyEvolutionViews() end)
CS:RegisterEvolutionApply(function(self) self:ApplyEvolutionViews() end)
local function field(self,label,kind,target,key,section,desc,lo,hi,values)
 return {label=label,kind=kind,target=target,key=key,section=section,desc=desc or "",min=lo,max=hi,values=values,get=function() return target[key] end,set=function(_,v)
  local pair={minWidth="maxWidth",minHeight="maxHeight",maxWidth="minWidth",maxHeight="minHeight"}
  if pair[key] and ((key:sub(1,3)=="min" and v>target[pair[key]]) or (key:sub(1,3)=="max" and v<target[pair[key]])) then self:ForgeStatus("Minimum must not exceed maximum.",false);return end
  target[key]=v
 end}
end
CS:RegisterEvolutionRows(function(self,page)
 local rows={};local function add(d) rows[#rows+1]=d end;local p=self:GetEvolution("presentation")
 if page=="window" then for _,spec in ipairs({{"Minimum width","minWidth",80,4000},{"Maximum width","maxWidth",80,8000},{"Minimum height","minHeight",50,3000},{"Maximum height","maxHeight",50,6000}}) do add(field(self,spec[1],"number",p,spec[2],"Resize boundaries","The minimum must not exceed its maximum.",spec[3],spec[4])) end end
 if page=="tabstrip" then add(field(self,"Tab background textures","toggle",p,"tabTextures","Tab surface","Show the tab fill and border independently of its label.")) end
 if page=="fonts" or page=="timestamps" or page=="panes" then
  local tabScope=self.evolutionStyleKind=="tab";local choices={}
  if tabScope then for _,t in ipairs(self:GetForgeRoutingTabs()) do choices[#choices+1]={label=t.name or t.id,value=t.id} end else choices=self:WorkspaceContainerChoices() end
  local id=tabScope and (self.evolutionStyleTab or self.frameDB.activeTab) or self.evolutionStyleView or "main"
  if tabScope and not self.db.tabs[id] then id=choices[1] and choices[1].value end
  if not id then return rows end
  add({label="Override scope",kind="select",section="View overrides",values={{label="View / pane",value="view"},{label="Tab message defaults",value="tab"}},noApply=true,get=function() return self.evolutionStyleKind or "view" end,set=function(_,value) self.evolutionStyleKind=value;self:BuildForgePage() end})
  add({label="Presentation scope",kind="select",section="View overrides",values=choices,noApply=true,get=function() return id end,set=function(_,value) if tabScope then self.evolutionStyleTab=value else self.evolutionStyleView=value end;self:BuildForgePage() end})
  local v=self:GetEvolutionViewConfig(id,tabScope);add(field(self,"Override shared presentation","toggle",v,"enabled","View overrides","Off uses shared appearance and this tab's optional defaults."))
  if page=="fonts" or page=="panes" then
   add(field(self,"View font","font",v,"font","View font","A named client or registered font."));add(field(self,"View font size","number",v,"size","View font","Font size for this view.",4,100))
   add(field(self,"View outline","select",v,"outline","View font","Text outline.",nil,nil,{{label="None",value=""},{label="Outline",value="OUTLINE"},{label="Thick",value="THICKOUTLINE"}}))
   add(field(self,"View monochrome","toggle",v,"monochrome","View font","Independent glyph rendering."));add(field(self,"View custom shadow","toggle",v,"shadowEnabled","View font","Independent shadow override."));add(field(self,"View shadow color","color",v,"shadowColor","View font","Shadow color."))
   for _,spec in ipairs({{"View shadow opacity","shadowOpacity",0,1},{"View shadow horizontal offset","shadowX",-10,10},{"View shadow vertical offset","shadowY",-10,10}}) do local d=field(self,spec[1],"number",v,spec[2],"View font","Independent shadow presentation.",spec[3],spec[4]);d.fractional=true;add(d) end
   add(field(self,"View alignment","select",v,"align","View paragraph","Alignment for this view.",nil,nil,{{label="Left",value="LEFT"},{label="Center",value="CENTER"},{label="Right",value="RIGHT"}}))
   add(field(self,"View line spacing","number",v,"spacing","View paragraph","Additional line spacing.",0,30));add(field(self,"Paragraph gap","toggle",v,"paragraph","View paragraph","Separate records with an extra line."))
   add(field(self,"Fade this view","toggle",v,"fading","View fading","Independent fading."));add(field(self,"View hold time","number",v,"timeVisible","View fading","Seconds before fading.",1,3600));add(field(self,"View fade duration","number",v,"fadeDuration","View fading","Fade duration in seconds.",0,60))
  end
  if page=="timestamps" or page=="panes" then
   add(field(self,"Timestamps in this view","toggle",v,"timestamps","View labels","Hide timestamps in this view without removing saved text."))
   add({label="View timestamp color mode",kind="select",section="View labels",values={{label="Shared color",value="inherit"},{label="Message color",value="message"},{label="Custom color",value="custom"}},get=function() return hex(v.timestampColor) and "custom" or v.timestampColor end,set=function(_,value) v.timestampColor=value=="custom" and self.forge.formats.timestampColor or value end})
   add({label="View timestamp custom color",kind="color",section="View labels",get=function() return hex(v.timestampColor) and v.timestampColor or self.forge.formats.timestampColor end,set=function(_,value) v.timestampColor=value end})
   add(field(self,"Message type labels in this view","toggle",v,"eventNames","View labels","Add diagnostic prefixes such as <SAY> or <CHANNEL> in this view. Unrelated to calendar events."))
   add(field(self,"All accepted events","toggle",v,"eventBypass","View labels","Session-only shared event view while enabled, bounded to 1,000 records. Privacy and blocking still apply. Does not recover uncaptured history."))
  end
  if page=="panes" then
   add(field(self,"Notifications from this view","toggle",v,"notificationsEnabled","View alerts","Apply global match/cooldown rules to this view. Other accepting views keep their own notification policy."))
   local sinks={{label="Use global destination",value="inherit"}};if self.EvolutionSinkChoices then for _,sink in ipairs(self:EvolutionSinkChoices()) do sinks[#sinks+1]=sink end end
   add(field(self,"View notification destination","select",v,"notificationDestination","View alerts","One notification per matching record; a visible view override takes precedence.",nil,nil,sinks))
   add(field(self,"Enable wheel scrolling","toggle",v,"scrollEnabled","View scrolling","Allow mouse-wheel scrolling in this view."));add(field(self,"Lines per wheel notch","number",v,"scrollLines","View scrolling","Normal speed.",1,50));add(field(self,"Modified wheel lines","number",v,"scrollModified","View scrolling","Shift speed with Prat wheel policy.",1,100));add(field(self,"Return to latest after","number",v,"returnDelay","View scrolling","Seconds after scrolling. Zero disables the timer.",0,3600))
  end
 end
 if page=="tabs" then
  local id=self.forgeSelection.tabs or self.frameDB.activeTab
  if id and self.db.tabs[id] then
   local t=self:GetEvolutionTabStyle(id);add(field(self,"Detailed tab style","toggle",t,"enabled","Tab geometry","Override font, height, gap, offset and alert presentation."));add(field(self,"Tab font","font",t,"font","Tab geometry","Named font for this tab."))
   for _,spec in ipairs({{"Tab font size","fontSize",4,100},{"Tab height","height",12,120},{"Tab gap","gap",0,30},{"Tab horizontal offset","offsetX",-500,500},{"Tab vertical offset","offsetY",-500,500},{"Tab scale","scale",.5,3}}) do local d=field(self,spec[1],"number",t,spec[2],"Tab geometry","Independent tab geometry.",spec[3],spec[4]);d.fractional=spec[2]=="scale";add(d) end
   add(field(self,"Normalize tab UI scale","toggle",t,"normalizeScale","Tab geometry","Keep the chosen tab scale independent of the chat parent's scale."));add(field(self,"Normal tab text color","color",t,"textColor","Tab label","Independent normal label color."));local alpha=field(self,"Tab label opacity","number",t,"textAlpha","Tab label","Label opacity.",0,1);alpha.fractional=true;add(alpha);add(field(self,"Show tab label","toggle",t,"labelVisible","Tab label","Hide text and shape without deleting the tab."));add(field(self,"Tab label shape","select",t,"shape","Tab label","Text or a solid colored shape.",nil,nil,{{label="Text / existing icon",value="text"},{label="Square",value="square"},{label="Circle",value="circle"}}))
   local markers={};for _,marker in ipairs({"none","circle","star","circle_raid","diamond","triangle","moon","square","cross","skull"}) do markers[#markers+1]={label=marker,value=marker} end;add(field(self,"Tab marker","select",t,"marker","Tab marker","Optional circle or native raid marker.",nil,nil,markers));add(field(self,"Tab marker color","color",t,"markerColor","Tab marker","Circle color."))
   for _,spec in ipairs({{"Flash for new messages","flash"},{"Flash indefinitely","forever"},{"Keep inactive highlight","keepInactive"}}) do add(field(self,spec[1],"toggle",t,spec[2],"Tab alerts","Alert policy for this tab.")) end
   add(field(self,"Alert duration","number",t,"duration","Tab alerts","Seconds for finite alerts.",0,3600));add(field(self,"Alert text color","color",t,"alertText","Tab alerts","Text while alerting."));add(field(self,"Alert border color","color",t,"alertBorder","Tab alerts","Border while flashing."))
   local v=self:GetEvolutionViewConfig(id,true);add(field(self,"Tab default presentation","toggle",v,"enabled","Tab message defaults","Used in any view of this tab unless that view has its own override."));add(field(self,"Tab message font","font",v,"font","Tab message defaults","Font for messages from this tab."));add(field(self,"Tab message size","number",v,"size","Tab message defaults","Font size for this tab's messages.",4,100))
  end
 end
 if page=="history" then add({label="Wheel modifiers",kind="select",path="evolution.presentation.wheelPolicy",section="Wheel behavior",values={{label="Legacy: Shift to endpoints",value="legacy"},{label="Prat: Ctrl endpoints, Shift speed",value="prat"},{label="Normal wheel only",value="normal"}}}) end
 if page=="interface" then for _,s in ipairs({{"Focused search opacity","searchActive"},{"Inactive search opacity","searchInactive"}}) do local d=field(self,s[1],"number",p,s[2],"Search box","Opacity of the chat search field.",0,1);d.fractional=true;add(d) end end
 return rows
end)
local descriptors=CS.GetConfigDescriptors
function CS:GetConfigDescriptors(...)
 local rows=descriptors(self,...);local limits=self:GetEvolution("presentation")
 for _,d in ipairs(rows) do if d.path=="frame.width" then d.min=limits.minWidth;d.max=limits.maxWidth elseif d.path=="frame.height" then d.min=limits.minHeight;d.max=limits.maxHeight end end
 return rows
end
CS:RegisterEvolution("bubbles",{format=true,transparent=false},function() return true end)
CS:RegisterEvolutionRows(function(self,page)
 if page~="bubbles" then return {} end
 return {self:EvolutionRow("Format bubble text","toggle","evolution.bubbles.format","Bubble text","Control font, wrapping and icon formatting independently of the background."),self:EvolutionRow("Transparent bubble background","toggle","evolution.bubbles.transparent","Bubble surface","Hide the bubble fill and tail; keep border and text visible.")}
end)
end)
