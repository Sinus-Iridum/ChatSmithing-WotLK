-- Persisted split containers; shared tab buffers, independent view state.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionLoader("Containers",function()
local function leaf(id) return {kind="leaf",pane=id} end
local function find(node,id,parent,slot)
 if type(node)~="table" then return end
 if node.kind=="leaf" and node.pane==id or node.kind=="split" and node.id==id then return node,parent,slot end
 if node.kind=="split" then local n,p,s=find(node.a,id,node,"a");if n then return n,p,s end;return find(node.b,id,node,"b") end
end
local function first(node) if not node then return end;if node.kind=="leaf" then return node.pane end;return first(node.a) end
local function remove(node,id)
 if not node then return end
 if node.kind=="leaf" then return node.pane~=id and node or nil end
 node.a=remove(node.a,id);node.b=remove(node.b,id)
 if not node.a then return node.b elseif not node.b then return node.a end;return node
end
local function count(node) if not node or not node.kind then return 0 end;return node.kind=="leaf" and 1 or count(node.a)+count(node.b) end
local function nodeDepth(node,id,level)
 if not node then return end;if node.kind=="leaf" then if node.pane==id then return level or 0 end;return end
 return nodeDepth(node.a,id,(level or 0)+1) or nodeDepth(node.b,id,(level or 0)+1)
end
CS:RegisterEvolution("workspace",{enabled=false,tree={},containers={},floating={},nextSplit=1,gap=5,minWidth=120,minHeight=70},function(cfg,p)
 if type(cfg.enabled)~="boolean" or not CS:EvolutionNumber(cfg.gap,3,20) or not CS:EvolutionNumber(cfg.minWidth,80,600) or not CS:EvolutionNumber(cfg.minHeight,50,400) or not CS:EvolutionNumber(cfg.nextSplit,1,1e9) then return nil,"Invalid split workspace limits" end
 if type(cfg.containers)~="table" or type(cfg.floating)~="table" or type(cfg.tree)~="table" then return nil,"Invalid workspace containers" end
 local known={main=true};for _,pane in ipairs(p.forge.workspace.panes) do known[pane.id]=true end
 local seen,nodes={},0
 local function check(node,depth)
  if type(node)~="table" or depth>8 then return false end
  if node.kind==nil then return not next(node) end
  nodes=nodes+1;if nodes>33 then return false end
  if node.kind=="leaf" then if not known[node.pane] or seen[node.pane] then return false end;seen[node.pane]=true;return true end
  if node.kind~="split" or type(node.id)~="string" or #node.id>80 or seen[node.id] or not CS:EvolutionChoice(node.axis,{"horizontal","vertical"}) or not CS:EvolutionNumber(node.ratio,.05,.95) then return false end
  seen[node.id]=true;return check(node.a,depth+1) and check(node.b,depth+1)
 end
 if not check(cfg.tree,0) then return nil,"Invalid split tree" end
 if cfg.enabled and next(cfg.tree) and not seen.main then return nil,"Split layout needs its main view" end
 local entries=0
 for id,c in pairs(cfg.containers) do
  entries=entries+1;if entries>17 or not known[id] or type(c)~="table" or type(c.tabs)~="table" or #c.tabs>100 or type(c.positions)~="table" then return nil,"Invalid pane tab list" end
  local tabs={};for index,t in pairs(c.tabs) do if type(index)~="number" or index%1~=0 or index<1 or index>#c.tabs or not p.tabs[t] or tabs[t] then return nil,"Invalid container tab source" end;tabs[t]=true end
  if c.active~=nil and not tabs[c.active] then return nil,"Invalid active container tab" end
  for tab,pos in pairs(c.positions) do if type(tab)~="string" or type(pos)~="table" or not CS:EvolutionNumber(pos.offset or 0,0,500000) or type(pos.search or "")~="string" or #(pos.search or "")>1000 then return nil,"Invalid container reading state" end end
 end
 for id,v in pairs(cfg.floating) do if id=="main" or not known[id] or type(v)~="boolean" then return nil,"Invalid floating pane" end end
 return true
end)
function CS:GetWorkspaceContainer(id)
 local w=self:GetEvolution("workspace");local c=w.containers[id]
 if not c then
  c={tabs={},positions={}};w.containers[id]=c
  if id=="main" then for _,tab in ipairs(self.tabs or {}) do c.tabs[#c.tabs+1]=tab.id end;c.active=self.frameDB.activeTab
  else for _,p in ipairs(self.forge.workspace.panes) do if p.id==id and p.tab and self.db.tabs[p.tab] then c.tabs={p.tab};c.active=p.tab end end end
 end
 local valid={};for _,tab in ipairs(c.tabs) do if self.db.tabs[tab] and not valid[tab] then valid[tab]=true end end
 for i=#c.tabs,1,-1 do if not self.db.tabs[c.tabs[i]] then table.remove(c.tabs,i) end end
 if not valid[c.active] then c.active=c.tabs[1] end
 return c
end
function CS:EnsureWorkspaceTree()
 local w=self:GetEvolution("workspace")
 if not next(w.tree) then
  w.tree=leaf("main");self:GetWorkspaceContainer("main")
  local old=self.forge.workspace.layout
  for i,p in ipairs(self.forge.workspace.panes) do
   self:GetWorkspaceContainer(p.id)
   if old=="free" or p.shown==false then w.floating[p.id]=true
   else w.tree={kind="split",id="split"..w.nextSplit,axis=old=="vertical" and "vertical" or old=="grid" and i%2==0 and "vertical" or "horizontal",ratio=i/(i+1),a=w.tree,b=leaf(p.id)};w.nextSplit=w.nextSplit+1 end
  end
 end
 return w.tree
end
function CS:SaveWorkspaceUndo()
 self.workspaceUndo={workspace=F.Copy(self:GetEvolution("workspace")),panes=F.Copy(self.forge.workspace.panes),nextPane=self.forge.workspace.nextPane,layout=self.forge.workspace.layout,presentation=F.Copy(self.forge.evolution.presentation),combatSources=F.Copy(self.forge.evolution.combat and self.forge.evolution.combat.paneProfiles),selected=self.evolutionPaneSelection,mainTab=self.frameDB.activeTab,mainSearch=self:GetSearchState().query or "",mainScroll=self.mainWindow and self.mainWindow.chat:GetCurrentScroll() or 0}
end
function CS:UndoWorkspaceChange()
 local u=self.workspaceUndo;if not u then return nil,"No workspace change to undo" end
 self.forge.evolution.workspace=u.workspace;self.forge.workspace.panes=u.panes;self.forge.workspace.nextPane=u.nextPane;self.forge.workspace.layout=u.layout;self.workspaceUndo=nil
 if u.presentation then self.forge.evolution.presentation=u.presentation end
 if u.combatSources and self.forge.evolution.combat then self.forge.evolution.combat.paneProfiles=u.combatSources end
 self.frameDB.activeTab=u.mainTab;self:GetSearchState().query=u.mainSearch or "";self.evolutionPaneSelection=u.selected or "main";self.forgeSelection.panes=self.evolutionPaneSelection~="main" and self.evolutionPaneSelection or nil
 self:LayoutMainWindow();self:RefreshMessages();if self.mainWindow.chat.SetScrollOffset then self.mainWindow.chat:SetScrollOffset(u.mainScroll or 0) end;self:UpdateWorkspaceSelection();return true
end
function CS:FindWorkspacePane(id)
 if id=="main" then return self.mainWindow end
 for _,p in ipairs(self.forge.workspace.panes) do if p.id==id then return p end end
end
function CS:SelectWorkspacePane(id)
 if not self:FindWorkspacePane(id) then return nil,"Choose an existing pane" end
 self.evolutionPaneSelection=id;self.forgeSelection.panes=id~="main" and id or nil;self.evolutionMergeTarget=nil;self:UpdateWorkspaceSelection();return true
end
function CS:UpdateWorkspaceSelection()
 if not self.mainWindow then return end
 local enabled=self:GetEvolution("workspace").enabled
 local function mark(id,frame)
  if not frame then return end
  if enabled and id==self.evolutionPaneSelection then
   if not frame.workspaceSelection then local border=CreateFrame("Frame",nil,frame);frame.workspaceSelection=border;border:SetAllPoints(frame);border:EnableMouse(false);border:SetFrameLevel(frame:GetFrameLevel()+12) end
   self:ApplyBackdrop(frame.workspaceSelection,{0,0,0,0},self:GetTheme().activeBorder);frame.workspaceSelection:Show()
  elseif frame.workspaceSelection then frame.workspaceSelection:Hide() end
 end
 mark("main",self.mainWindow.chat);for id,p in pairs(self.forgePanes or {}) do mark(id,p) end
end
function CS:SetWorkspaceTab(id,tab)
 if not self.db.tabs[tab] then return nil,"Unknown tab" end
 local c=self:GetWorkspaceContainer(id);local found=false;for _,v in ipairs(c.tabs) do if v==tab then found=true end end
 if not found then c.tabs[#c.tabs+1]=tab end
 local pane=id=="main" and self.mainWindow or self.forgePanes and self.forgePanes[id]
 local chat=pane and pane.chat;local search=""
 if id=="main" then search=self:GetSearchState().query or "" elseif pane then search=pane.cfg.search or "" end
 if c.active then c.positions[c.active]={offset=chat and chat.GetCurrentScroll and chat:GetCurrentScroll() or 0,search=search or ""} end
 c.active=tab
 if self.IsEvolutionCombatPane and self:IsEvolutionCombatPane(id) then self:SetPaneCombatProfile(id,nil) end
 if id=="main" then self.frameDB.activeTab=tab;self:GetSearchState().query=(c.positions[tab] or {}).search or "";self:RefreshMessages()
 elseif pane then pane.cfg.tab=tab;pane.cfg.search=(c.positions[tab] or {}).search or "";pane.search:SetText(pane.cfg.search);self:RefreshForgePane(pane) end
 if chat and chat.SetScrollOffset then chat:SetScrollOffset((c.positions[tab] or {}).offset or 0) end
 if pane then self:LayoutWorkspaceTabStrip(id,pane) end;self:SelectWorkspacePane(id);return true
end
function CS:MoveWorkspaceTab(tab,source,target,index,copy)
 if not self.db.tabs[tab] or not self:FindWorkspacePane(target) or not self:FindWorkspacePane(source) then return nil,"Unknown tab or container" end
 local found=false;for _,id in ipairs(self:GetWorkspaceContainer(source).tabs) do if id==tab then found=true end end;if not found then return nil,"That tab is not in the source pane" end
 self:SaveWorkspaceUndo();local to=self:GetWorkspaceContainer(target);local from=self:GetWorkspaceContainer(source)
 if not copy then for i=#from.tabs,1,-1 do if from.tabs[i]==tab then table.remove(from.tabs,i) end end;if from.active==tab then from.active=from.tabs[1] end end
 for i=#to.tabs,1,-1 do if to.tabs[i]==tab then table.remove(to.tabs,i) end end
 table.insert(to.tabs,math.floor(F.Clamp(index or #to.tabs+1,1,#to.tabs+1)),tab);to.active=tab
 if source=="main" then self.frameDB.activeTab=from.active elseif self.forgePanes[source] then self.forgePanes[source].cfg.tab=from.active end
 self:SetWorkspaceTab(target,tab);self:LayoutMainWindow();self:RefreshMessages();return true
end
function CS:RemoveWorkspaceTab(id,tab)
 self:SaveWorkspaceUndo();local c=self:GetWorkspaceContainer(id)
 for i=#c.tabs,1,-1 do if c.tabs[i]==tab then table.remove(c.tabs,i) end end
 if c.active==tab then c.active=c.tabs[1] end
 if id=="main" then self.frameDB.activeTab=c.active elseif self.forgePanes[id] then self.forgePanes[id].cfg.tab=c.active end
 self:LayoutMainWindow();self:RefreshMessages();return true
end
local create=CS.CreateForgePane
function CS:CreateForgePane(tab)
 local prior=self.forge and self:GetEvolution("workspace");if prior and prior.enabled and not self.workspaceSplitting then self:SaveWorkspaceUndo() end
 local id,err=create(self,tab);if not id then return nil,err end
 local w=self:GetEvolution("workspace");self:GetWorkspaceContainer(id)
 if w.enabled and not self.workspaceSplitting then w.floating[id]=true;self:SelectWorkspacePane(id) end
 return id
end
function CS:SplitWorkspacePane(id,axis)
 if not self:EvolutionChoice(axis,{"horizontal","vertical"}) then return nil,"Choose horizontal or vertical" end
 if not self:FindWorkspacePane(id) then return nil,"Choose an existing pane" end
 local w=self:GetEvolution("workspace");self:EnsureWorkspaceTree()
 local node,parent,slot=find(w.tree,id);if not node then return nil,"Dock this pane before splitting" end
 if (nodeDepth(w.tree,id) or 0)>=8 then return nil,"Maximum nested split depth reached; choose another pane" end
 if count(w.tree)>=17 then return nil,"Maximum 17 views" end
 self:SaveWorkspaceUndo();w.enabled=true
 self.workspaceSplitting=true;local pane,err=self:CreateForgePane(self:GetWorkspaceContainer(id).active);self.workspaceSplitting=nil;if not pane then return nil,err end
 w.floating[pane]=nil;local split={kind="split",id="split"..w.nextSplit,axis=axis,ratio=.5,a=node,b=leaf(pane)};w.nextSplit=w.nextSplit+1
 if parent then parent[slot]=split else w.tree=split end
 self:SelectWorkspacePane(pane);self:LayoutMainWindow();return pane
end
local delete=CS.DeleteForgePane
function CS:DeleteForgePane(id)
 local w=self:GetEvolution("workspace");w.tree=remove(w.tree,id) or {};w.containers[id]=nil;w.floating[id]=nil
 if self.IsEvolutionCombatPane and self:IsEvolutionCombatPane(id) then self:GetEvolution("combat").paneProfiles[id]=nil end
 local style=self.forge.evolution.presentation;if style and style.views then style.views[id]=nil end
 local result=delete(self,id);if self.evolutionPaneSelection==id then self:SelectWorkspacePane("main") end;return result
end
function CS:WorkspaceMergeChoices(id)
 local _,parent,slot=find(self:GetEvolution("workspace").tree,id);local out={};if not parent then return out end
 local function add(node) if node.kind=="leaf" then local p=self:FindWorkspacePane(node.pane);if p then out[#out+1]={label=node.pane=="main" and "Main" or p.name or node.pane,value=node.pane} end else add(node.a);add(node.b) end end
 add(parent[slot=="a" and "b" or "a"]);return out
end
function CS:MergeWorkspacePane(id,targetId)
 local w=self:GetEvolution("workspace");local node,parent,slot=find(w.tree,id)
 if not parent then return nil,"No adjacent split to merge" end
 local choices=self:WorkspaceMergeChoices(id);local neighbor=targetId or choices[1] and choices[1].value;local allowed=false;for _,v in ipairs(choices) do if v.value==neighbor then allowed=true end end;if not allowed then return nil,"Choose a pane from the neighboring split" end
 -- Main is a permanent container: merging with it always keeps Main.
 if id=="main" then id,neighbor=neighbor,"main" end
 self:SaveWorkspaceUndo();local target=self:GetWorkspaceContainer(neighbor);local present={};for _,t in ipairs(target.tabs) do present[t]=true end
 local source=self:GetWorkspaceContainer(id);for _,t in ipairs(source.tabs) do if not present[t] then target.tabs[#target.tabs+1]=t;present[t]=true end;if not target.positions[t] then target.positions[t]=source.positions[t] end end
 target.active=target.active or source.active;self:DeleteForgePane(id);self:SelectWorkspacePane(neighbor);if target.active then self:SetWorkspaceTab(neighbor,target.active) end;self:LayoutMainWindow();self:RefreshMessages();return true
end
function CS:FloatWorkspacePane(id)
 if id=="main" or not self:FindWorkspacePane(id) then return nil,"Choose a secondary pane" end
 self:SaveWorkspaceUndo();local w=self:GetEvolution("workspace");w.tree=remove(w.tree,id) or leaf("main");w.floating[id]=true
 self:LayoutMainWindow();return true
end
function CS:DockWorkspacePane(id,target,axis)
 if id=="main" or id==target or not self:FindWorkspacePane(id) then return nil,"Choose a floating pane and another target" end
 self:SaveWorkspaceUndo();local w=self:GetEvolution("workspace");w.enabled=true;self:EnsureWorkspaceTree();w.tree=remove(w.tree,id) or leaf("main")
 local node,parent,slot=find(w.tree,target or "main");if not node then return nil,"Unknown docking target" end
 local split={kind="split",id="split"..w.nextSplit,axis=axis=="vertical" and "vertical" or "horizontal",ratio=.5,a=node,b=leaf(id)};w.nextSplit=w.nextSplit+1
 if parent then parent[slot]=split else w.tree=split end;w.floating[id]=nil;self:LayoutMainWindow();return true
end
function CS:SetWorkspaceSplitRatio(id,value)
 local w=self:GetEvolution("workspace");local node=find(w.tree,id);if not node or node.kind~="split" then return nil,"Unknown divider" end
 node.ratio=F.Clamp(value,.05,.95);return true
end
function CS:BeginWorkspaceDivider(id)
 local node=find(self:GetEvolution("workspace").tree,id);if not node or self.frameDB.locked then return end
 self:SaveWorkspaceUndo();self.workspaceDivider=id;self._workspaceDividerActive=true
 local grip=self.mainWindow.evolutionDividers[id]
 grip:SetScript("OnUpdate",function()
  local r=grip.rect;local area=self.mainWindow.gridArea;if not r or not GetCursorPosition then return end
  local x,y=GetCursorPosition();local scale=area:GetEffectiveScale();x=x/scale;y=y/scale
  local ratio=node.axis=="horizontal" and (x-(area:GetLeft() or 0)-r.x)/(r.w-self:GetEvolution("workspace").gap) or ((area:GetTop() or r.h)-r.y-y)/(r.h-self:GetEvolution("workspace").gap)
  self:SetWorkspaceSplitRatio(id,ratio);self:LayoutForgePanes()
 end)
end
function CS:EndWorkspaceDivider()
 local id=self.workspaceDivider;if not id then return end
 local grip=self.mainWindow.evolutionDividers[id];if grip then grip:SetScript("OnUpdate",nil) end
 self.workspaceDivider=nil;self._workspaceDividerActive=nil;self:RefreshMessages()
end
local function contains(frame,x,y)
 if not frame or not frame:IsShown() then return false end
 local scale=frame:GetEffectiveScale();local l,r,t,b=frame:GetLeft(),frame:GetRight(),frame:GetTop(),frame:GetBottom()
 return l and r and t and b and x>=l*scale and x<=r*scale and y>=b*scale and y<=t*scale
end
function CS:WorkspaceDropTarget(x,y)
 local candidates={{id="main",frame=self.mainWindow and self.mainWindow.chat}}
 for id,p in pairs(self.forgePanes or {}) do candidates[#candidates+1]={id=id,frame=p} end
 for _,c in ipairs(candidates) do if contains(c.frame,x,y) then
  local f=c.frame;local s=f:GetEffectiveScale();local dx,dy=x/s-f:GetLeft(),f:GetTop()-y/s
  local zone=dx<math.min(40,f:GetWidth()*.2) and "left" or dx>f:GetWidth()-math.min(40,f:GetWidth()*.2) and "right" or dy<math.min(32,f:GetHeight()*.2) and "top" or dy>f:GetHeight()-math.min(32,f:GetHeight()*.2) and "bottom" or "center"
  return c.id,zone
 end end
 -- Main tabs sit outside the message rectangle.
 if self.mainWindow and contains(self.mainWindow.tabDock,x,y) then return "main","center" end
end
function CS:CancelWorkspaceTabDrag()
 self.workspaceTabDrag=nil;if self.workspaceDragFrame then self.workspaceDragFrame:SetScript("OnUpdate",nil);self.workspaceDragFrame:Hide() end
end
function CS:BeginWorkspaceTabDrag(source,tab)
 if not self:GetEvolution("workspace").enabled then self:GetEvolution("workspace").enabled=true;self:EnsureWorkspaceTree() end
 if not self.workspaceDragFrame then
  local f=CreateFrame("Frame","ChatSmithing_WorkspaceTabDrag",UIParent);self.workspaceDragFrame=f;f:SetFrameStrata("TOOLTIP");f:SetWidth(220);f:SetHeight(38);f:EnableMouse(false)
  f.text=self:CreateText(f,"","CENTER");f.text:SetAllPoints(f);self:RegisterEscapeMenu(f)
  f:HookScript("OnHide",function() self.workspaceTabDrag=nil;f:SetScript("OnUpdate",nil) end)
 end
 self.workspaceTabDrag={source=source,tab=tab};local f=self.workspaceDragFrame;f:Show()
 f:SetScript("OnUpdate",function()
  local x,y=GetCursorPosition();local scale=UIParent:GetEffectiveScale();f:ClearAllPoints();f:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x/scale+12,y/scale+12)
  local target,zone=self:WorkspaceDropTarget(x,y);f.text:SetText(tostring(self.tabNames[tab] or tab).." → "..tostring(target or "Cancel")..(target and (" / "..zone) or ""));self:ApplyBackdrop(f,self:GetTheme().bg,self:GetTheme().activeBorder)
 end)
end
function CS:EndWorkspaceTabDrag()
 local drag=self.workspaceTabDrag;if not drag then return end
 local x,y=GetCursorPosition();local target,zone=self:WorkspaceDropTarget(x,y);self:CancelWorkspaceTabDrag();if not target then return end
 local splitUndo
 if zone~="center" and target~=drag.source then
  local new=self:SplitWorkspacePane(target,(zone=="left" or zone=="right") and "horizontal" or "vertical")
  if not new then return end
  splitUndo=self.workspaceUndo;local created=self:GetWorkspaceContainer(new);created.tabs={};created.active=nil;self:FindWorkspacePane(new).tab=nil
  if zone=="left" or zone=="top" then local _,parent=find(self:GetEvolution("workspace").tree,new);parent.a,parent.b=parent.b,parent.a end
  target=new
 end
 local ok,why=self:MoveWorkspaceTab(drag.tab,drag.source,target,nil,IsControlKeyDown and IsControlKeyDown());if splitUndo then self.workspaceUndo=splitUndo end;return ok,why
end
function CS:BindWorkspaceTabDrag(button,id,tab)
 button:RegisterForDrag("LeftButton");button:SetScript("OnDragStart",function() self:BeginWorkspaceTabDrag(id,tab) end);button:SetScript("OnDragStop",function() self:EndWorkspaceTabDrag() end)
end
function CS:ShowContainerTabMenu(id,tab,anchor)
 local choices={{label="Select tab",value="select"},{label="Move earlier",value="earlier"},{label="Move later",value="later"},{label="Move to container",value="move"},{label="Copy to container",value="copy"},{label="Remove from this container",value="remove"},{label="Tab settings",value="settings"}}
 self:ForgeDropdown(anchor,choices,nil,function(action)
  if action=="select" then self:SetWorkspaceTab(id,tab)
  elseif action=="remove" then self:RemoveWorkspaceTab(id,tab)
  elseif action=="settings" then self:ShowForgeManager("tabs",tab)
  elseif action=="earlier" or action=="later" then local c=self:GetWorkspaceContainer(id);for i,t in ipairs(c.tabs) do if t==tab then self:MoveWorkspaceTab(tab,id,id,F.Clamp(i+(action=="earlier" and -1 or 1),1,#c.tabs));break end end
  else local list=self:WorkspaceContainerChoices();self:ForgeDropdown(anchor,list,nil,function(target) self:MoveWorkspaceTab(tab,id,target,nil,action=="copy") end) end
 end)
end
function CS:WorkspaceContainerChoices()
 local out={{label="Main",value="main"}};for _,p in ipairs(self.forge.workspace.panes) do out[#out+1]={label=p.name,value=p.id} end;return out
end
function CS:LayoutWorkspaceTabStrip(id,pane)
 local w=self:GetEvolution("workspace");if not w.enabled then return end
 local c=self:GetWorkspaceContainer(id)
 if id=="main" then return end
 if not pane.containerTabs then pane.containerTabs=CreateFrame("Frame",nil,pane);pane.containerTabs.buttons={} end
 local strip=pane.containerTabs;strip:Show();strip:ClearAllPoints();strip:SetPoint("TOPLEFT",pane.header,"BOTTOMLEFT",0,-2);strip:SetPoint("TOPRIGHT",pane.header,"BOTTOMRIGHT",0,-2);strip:SetHeight(#c.tabs>0 and 22 or 1)
 local x=0
 for i,tab in ipairs(c.tabs) do
  local b=strip.buttons[i];if not b then b=self:CreateButton(strip,"",80,20);strip.buttons[i]=b end
  b.tabId=tab;b.text:SetText(self.tabNames[tab] or tab);local width=F.Clamp(#F.Plain(self.tabNames[tab] or tab)*7+18,38,130)
  b:ClearAllPoints();b:SetPoint("TOPLEFT",strip,"TOPLEFT",x,0);b:SetWidth(width)
  if x+width<=pane:GetWidth()-36 then b:Show() else b:Hide() end;x=x+width+3
  self:StyleChromeButton(b,c.active==tab);if self.StyleTabButton then self:StyleTabButton({id=tab,name=self.tabNames[tab] or tab},self.db.tabs[tab],b) end;b:SetScript("OnClick",function(_,button) if button=="RightButton" then self:ShowContainerTabMenu(id,tab,b) else self:SetWorkspaceTab(id,tab) end end);b:RegisterForClicks("LeftButtonUp","RightButtonUp");self:BindWorkspaceTabDrag(b,id,tab)
 end
 for i=#c.tabs+1,#strip.buttons do strip.buttons[i]:Hide() end
 if not strip.more then strip.more=self:CreateButton(strip,"…",26,20);strip.more:SetPoint("TOPRIGHT",strip,"TOPRIGHT",0,0) end
 if x>pane:GetWidth()-36 then strip.more:Show() else strip.more:Hide() end
 strip.more:SetScript("OnClick",function() local values={};for _,tab in ipairs(c.tabs) do values[#values+1]={label=self.tabNames[tab] or tab,value=tab} end;self:ForgeDropdown(strip.more,values,c.active,function(tab) self:SetWorkspaceTab(id,tab) end) end)
 pane.chat:ClearAllPoints();pane.chat:SetPoint("TOPLEFT",strip,"BOTTOMLEFT",3,-4);pane.chat:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT",-8,pane:GetHeight()<150 and 8 or 28)
end
local layout=CS.LayoutForgePanes
function CS:LayoutForgePanes()
 if not self.forge or not self.mainWindow or not self:GetEvolution("workspace").enabled then
  for _,p in pairs(self.forgePanes or {}) do if p.containerTabs then p.containerTabs:Hide() end end
  local result=layout(self);self:UpdateWorkspaceSelection();return result
 end
 local w=self:GetEvolution("workspace");self:EnsureWorkspaceTree();self.forgePanes=self.forgePanes or {}
 local main=self.mainWindow
 if not main.gridArea then main.gridArea=CreateFrame("Frame",nil,main) end
 local area=main.gridArea
 if self._containerNewArea or not self._containerAreaReady then
  local points={};for i=1,main.chat:GetNumPoints() do points[i]={main.chat:GetPoint(i)} end
  if points[1] and points[1][2]~=area then main._containerBasePoints=points else points=main._containerBasePoints or points end
  area:ClearAllPoints();for _,point in ipairs(points) do if point[2]~=area then area:SetPoint(unpack(point)) end end
  self._containerNewArea=nil;self._containerAreaReady=true
 end
 local alive={}
 for _,cfg in ipairs(self.forge.workspace.panes) do
  alive[cfg.id]=true;local p=self.forgePanes[cfg.id];if not p then p=self:BuildForgePane(cfg);self.forgePanes[cfg.id]=p end;p.cfg=cfg
  local c=self:GetWorkspaceContainer(cfg.id);cfg.tab=c.active
  p.header:SetScript("OnMouseDown",function(_,button) if button=="RightButton" then self:ShowForgeManager("panes",cfg.id) elseif w.floating[cfg.id] and not cfg.locked then p:StartMoving() end end)
  p.header:SetScript("OnMouseUp",function() p:StopMovingOrSizing();if w.floating[cfg.id] and p:GetLeft() then local ratio=p:GetEffectiveScale()/math.max(.01,UIParent:GetEffectiveScale());cfg.x=p:GetLeft()*ratio;cfg.y=p:GetBottom()*ratio end end)
  if cfg.shown==false then p:Hide() end
 end
 for id,p in pairs(self.forgePanes) do if not alive[id] then p:Hide() end end
 main.evolutionDividers=main.evolutionDividers or {};for _,g in pairs(main.evolutionDividers) do g:Hide() end
 local function minimum(node)
  if node.kind=="leaf" then return w.minWidth,w.minHeight end
  local aw,ah=minimum(node.a);local bw,bh=minimum(node.b)
  if node.axis=="horizontal" then return aw+bw+w.gap,math.max(ah,bh) end;return math.max(aw,bw),ah+bh+w.gap
 end
 local function draw(node,x,y,width,height)
  if node.kind=="leaf" then
   local p=node.pane=="main" and main.chat or self.forgePanes[node.pane]
   if p then
    if node.pane~="main" then p:SetParent(main);p:SetScale(1);p:SetFrameStrata(main:GetFrameStrata());p:SetFrameLevel(main:GetFrameLevel()+5);p.resize:Hide() end
    p:ClearAllPoints();p:SetPoint("TOPLEFT",area,"TOPLEFT",x,-y);p:SetWidth(math.max(1,width));p:SetHeight(math.max(1,height));p:Show()
   end
   return
  end
  local span=(node.axis=="horizontal" and width or height)-w.gap;span=math.max(2,span)
  local aw,ah=minimum(node.a);local bw,bh=minimum(node.b);local lo=node.axis=="horizontal" and aw or ah;local hi=node.axis=="horizontal" and bw or bh
  local fraction=lo+hi>span and lo/(lo+hi) or F.Clamp(node.ratio,lo/span,1-hi/span)
  local a=math.max(1,span*fraction);local b=math.max(1,span-a)
  local grip=main.evolutionDividers[node.id]
  if not grip then grip=CreateFrame("Frame",nil,area);main.evolutionDividers[node.id]=grip;grip:EnableMouse(true);grip:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then self:BeginWorkspaceDivider(node.id) end end);grip:SetScript("OnMouseUp",function() self:EndWorkspaceDivider() end) end
  grip.rect={x=x,y=y,w=width,h=height};grip:ClearAllPoints();grip:SetPoint("TOPLEFT",area,"TOPLEFT",node.axis=="horizontal" and x+a or x,-(node.axis=="vertical" and y+a or y));grip:SetWidth(node.axis=="horizontal" and w.gap or width);grip:SetHeight(node.axis=="vertical" and w.gap or height);self:ApplyBackdrop(grip,self:GetTheme().header,self:GetTheme().border);grip:Show()
  if node.axis=="horizontal" then draw(node.a,x,y,a,height);draw(node.b,x+a+w.gap,y,b,height) else draw(node.a,x,y,width,a);draw(node.b,x,y+a+w.gap,width,b) end
 end
 local function visible(node)
  if node.kind=="leaf" then local p=node.pane~="main" and self.forgePanes[node.pane];if p and p.cfg.shown==false then return end;return node end
  local a,b=visible(node.a),visible(node.b);if not a then return b elseif not b then return a end
  return {kind="split",id=node.id,axis=node.axis,ratio=node.ratio,a=a,b=b}
 end
 draw(visible(w.tree) or leaf("main"),0,0,math.max(1,area:GetWidth()),math.max(1,area:GetHeight()))
 for id,p in pairs(self.forgePanes) do if alive[id] and p.cfg.shown~=false then
  if not p._workspaceSelectionHook then p._workspaceSelectionHook=true;local down=p.header:GetScript("OnMouseDown");p.header:SetScript("OnMouseDown",function(owner,button) self:SelectWorkspacePane(id);if not self:GetEvolution("workspace").enabled or self:GetEvolution("workspace").floating[id] then if down then down(owner,button) end end end) end
  if w.floating[id] then local c=p.cfg;p:SetParent(UIParent);p:SetScale(self.forge.appearance.scale);p:ClearAllPoints();local ratio=p:GetEffectiveScale()/math.max(.01,UIParent:GetEffectiveScale());p:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",c.x/ratio,c.y/ratio);p:SetWidth(c.width);p:SetHeight(c.height);if not c.locked then p.resize:Show() end;p:Show() end
  self:ApplyBackdrop(p,self:GetTheme().bg,self:GetTheme().border);self:ApplyBackdrop(p.header,self:GetTheme().header,self:GetTheme().border);self:LayoutWorkspaceTabStrip(id,p)
  if not self._mainResizeActive and not self._workspaceDividerActive and not self._skipPaneHistoryRefresh then self:RefreshForgePane(p) end
 end end
 self:UpdateWorkspaceSelection()
end
local mainLayout=CS.LayoutMainWindow
function CS:LayoutMainWindow(...)
 if not self._forgeLayout then self._containerNewArea=true end
 return mainLayout(self,...)
end
function CS:LayoutWorkspaceAfterInput(view,attachment)
 if not self:GetEvolution("workspace").enabled then return end
 local main=self.mainWindow;if not main or not main.gridArea then return end
 if not view and self.GetInputPlusLayout then view,attachment=self:GetInputPlusLayout() end
 if not view or self.frameDB.nativeInputMode then return end
 local area=main.gridArea;area:ClearAllPoints()
 for _,point in ipairs(main._containerBasePoints or {}) do
  local a,b,c,x,y=unpack(point)
  if a:find("BOTTOM",1,true) then if attachment=="bottom" then area:SetPoint(a,view,"TOPRIGHT",x,y) else area:SetPoint(a,main,"BOTTOMRIGHT",-8,8) end
  elseif attachment=="top" then area:SetPoint(a,view,"BOTTOMLEFT",0,-6) else area:SetPoint(a,b,c,x,y) end
 end
 self._containerNewArea=nil;local active=self._workspaceDividerActive;self._workspaceDividerActive=true
 self:LayoutForgePanes();self._workspaceDividerActive=active
end
local tabLayout=CS.LayoutForgeTabs
function CS:LayoutForgeTabs(...)
 local result=tabLayout(self,...)
 if not self.forge or not self:GetEvolution("workspace").enabled or not self.mainWindow then return result end
 local c=self:GetWorkspaceContainer("main");local allowed={};for i,id in ipairs(c.tabs) do allowed[id]=i end
 local byId={};for i,t in ipairs(self.tabs) do local b=self.mainWindow.tabDock.buttons[i];if b then if allowed[t.id] then byId[t.id]={tab=t,button=b} else b:Hide() end end end
 local ordered={};for _,id in ipairs(c.tabs) do if byId[id] then ordered[#ordered+1]=byId[id] end end
 local x,y=0,0;local width=math.max(80,self.mainWindow.tabDock:GetWidth()-30)
 for i,entry in ipairs(ordered) do local b=entry.button;local vertical=self.forge.appearance.tabSide=="left" or self.forge.appearance.tabSide=="right";if (vertical and i>1) or (not vertical and x+b:GetWidth()>width) then x=0;y=y+22 end;b:ClearAllPoints();b:SetPoint("TOPLEFT",self.mainWindow.tabDock,"TOPLEFT",x,-y);b:Show();self:BindWorkspaceTabDrag(b,"main",entry.tab.id);x=x+b:GetWidth()+3 end
 return result
end
local active=CS.SetActiveTab
function CS:SetActiveTab(id,...)
 if self.forge and self:GetEvolution("workspace").enabled and id and self.db.tabs[id] then
  local c=self:GetWorkspaceContainer("main");local found=false;for _,t in ipairs(c.tabs) do if t==id then found=true end end;if not found then c.tabs[#c.tabs+1]=id end;c.active=id
 end
 local result=active(self,id,...);if self.forge and self:GetEvolution("workspace").enabled and id and self.db.tabs[id] then self:SelectWorkspacePane("main") end;return result
end
local delTab=CS.DeleteForgeTab
function CS:DeleteForgeTab(id,...)
 local result,err=delTab(self,id,...);if not result then return result,err end
 for _,c in pairs(self:GetEvolution("workspace").containers) do for i=#c.tabs,1,-1 do if c.tabs[i]==id then table.remove(c.tabs,i) end end;c.positions[id]=nil;if c.active==id then c.active=c.tabs[1] end end
 local e=self.forge.evolution
 if e.presentation then e.presentation.tabs[id]=nil;e.presentation.tabStyles[id]=nil end
 if e.memory then e.memory.tabHistory[id]=nil end;if e.outputs then e.outputs.tabNotifications[id]=nil end
 return result
end
CS:RegisterEvolutionRows(function(self,page)
 if page~="panes" then return {} end
 local rows={};local function add(d) rows[#rows+1]=d end
 add(self:EvolutionRow("Split workspace","toggle","evolution.workspace.enabled","Container layout","Use nested splits and independent tab strips. Existing flat/floating layout remains available when disabled."))
 local selected=self.evolutionPaneSelection or "main";if not self:FindWorkspacePane(selected) then selected="main";self.evolutionPaneSelection=selected end
 add({label="Selected pane",kind="select",section="Container layout",values=self:WorkspaceContainerChoices(),noApply=true,get=function() return self.evolutionPaneSelection or "main" end,set=function(_,v) self:SelectWorkspacePane(v);self:BuildForgePage() end})
 add({label="How panes work",kind="info",section="Container layout",desc="A pane is an area displaying tabs. Splitting keeps the current area and creates a selected copy beside it. The outline shows the selected pane. Click its tab/header or choose it here. Merging keeps the destination and moves tab sources into it; messages are shared, not copied. Main is always kept."})
 if selected~="main" then local pane=self:FindWorkspacePane(selected)
  add({label="Pane name",kind="text",section="Container layout",get=function() return pane.name end,set=function(_,value) value=F.Trim(value);if #value>0 and #value<=80 then pane.name=value end end})
  add({label="Show advanced pane controls",kind="toggle",section="Container layout",noApply=true,get=function() return self.workspaceLegacyInspector or false end,set=function(_,value) self.workspaceLegacyInspector=value;self:BuildForgePage() end})
 end
 local function action(label,fn) add({kind="action",label=label,section="Container layout",run=fn}) end
 local function split(axis) local id,why=self:SplitWorkspacePane(selected,axis);if not id then self:ForgeStatus(why,false) end;self:BuildForgePage() end
 action("Split left / right",function() split("horizontal") end)
 action("Split top / bottom",function() split("vertical") end)
 local adjacent=self:WorkspaceMergeChoices(selected);local target=self.evolutionMergeTarget;local valid=false;for _,v in ipairs(adjacent) do if v.value==target then valid=true end end;if not valid then target=adjacent[1] and adjacent[1].value end
 if #adjacent>0 then
  add({label=selected=="main" and "Neighbor to merge into Main" or "Merge destination",kind="select",section="Merge panes",values=adjacent,noApply=true,get=function() return target end,set=function(_,v) self.evolutionMergeTarget=v;self:BuildForgePage() end})
  action(selected=="main" and "Merge neighbor into Main" or "Merge selected pane",function() local ok,why=self:MergeWorkspacePane(selected,target);if not ok then self:ForgeStatus(why,false) end;self:BuildForgePage() end)
 else add({label="Merge panes",kind="info",section="Merge panes",desc="Split a docked pane first. Floating panes can be docked beside Main."}) end
 action("New floating pane",function() local id,why=self:CreateForgePane(self:GetWorkspaceContainer(selected).active);if not id then self:ForgeStatus(why,false) end;self:LayoutMainWindow();self:BuildForgePage() end)
 action("Float selected pane",function() local ok,why=self:FloatWorkspacePane(selected);if not ok then self:ForgeStatus(why,false) end end)
 action("Dock beside Main",function() local ok,why=self:DockWorkspacePane(selected,"main","horizontal");if not ok then self:ForgeStatus(why,false) end end)
 local tabs=self:GetForgeRoutingTabs();local choices={};for _,t in ipairs(tabs) do choices[#choices+1]={label=t.name or self.tabNames[t.id] or t.id,value=t.id} end
 add({label="Add / select tab in container",kind="select",section="Container tabs",values=choices,noApply=true,get=function() return self:GetWorkspaceContainer(selected).active end,set=function(_,v) self:SetWorkspaceTab(selected,v) end})
 action("Undo workspace change",function() self:UndoWorkspaceChange();self:BuildForgePage() end)
 action("Reset container layout",function() self:ConfirmConfigAction("Reset container layout","Keep tabs, messages and panes, and return to the saved flat/floating layout?",function() self:SaveWorkspaceUndo();local w=self:GetEvolution("workspace");w.enabled=false;w.tree={};self:LayoutMainWindow();self:RefreshMessages() end) end)
 add({kind="info",label="Drag tabs",section="Container tabs",desc="Drag a tab to a pane center to move it, or an edge to split. Hold Ctrl to copy. Escape cancels. Right-click pane tabs to reorder, copy, move or remove a source without deleting its messages."})
 return rows
end)
local managerRows=CS.ForgeManagerRows
function CS:ForgeManagerRows(page)
 if page=="panes" and self:GetEvolution("workspace").enabled and not (self.workspaceLegacyInspector and self.evolutionPaneSelection~="main") then return {{kind="info",label="Split workspace inspector",desc="Select a pane below to create, split, dock or merge it. Advanced pane controls remain available for secondary panes."}} end
 local rows=managerRows(self,page)
 if page=="panes" and self:GetEvolution("workspace").enabled then for _,d in ipairs(rows or {}) do if d.label=="Pane" and d.kind=="select" then d.set=function(_,id) self:SelectWorkspacePane(id);self:BuildForgePage() end end end end
 return rows
end
CS:RegisterEvolutionCommand("workspace",function(self,args)
 local op,id,value=tostring(args):match("^(%S*)%s*(%S*)%s*(.-)$");id=id~="" and id or "main"
 if op=="split" then return self:SplitWorkspacePane(id,value=="vertical" and "vertical" or "horizontal")
 elseif op=="merge" then return self:MergeWorkspacePane(id) elseif op=="float" then return self:FloatWorkspacePane(id)
 elseif op=="dock" then return self:DockWorkspacePane(id,value~="" and value or "main","horizontal")
 elseif op=="undo" then return self:UndoWorkspaceChange() elseif op=="off" then self:GetEvolution("workspace").enabled=false;self:LayoutMainWindow()
 elseif op=="on" then self:GetEvolution("workspace").enabled=true;self:EnsureWorkspaceTree();self:LayoutMainWindow()
 else self:ShowForgeText("Workspace commands","/cs workspace on|off\n/cs workspace split <pane|main> horizontal|vertical\n/cs workspace merge <pane>\n/cs workspace float <pane>\n/cs workspace dock <pane> <target>\n/cs workspace undo",true) end
end,"Nested panes and container layout")
end)
