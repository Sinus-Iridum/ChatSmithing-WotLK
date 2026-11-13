-- Explicit saved snapshots, outside profiles and ordinary scrollback retention.
local CS,F=ChatSmithing,ChatSmithing.Forge
_G.BINDING_NAME_CHATSMITHING_BOOKMARKS="Open message bookmarks"
CS:RegisterEvolutionPage({id="bookmarks",group="history",label="Bookmarks & notes",desc="Save important messages and attach searchable personal notes."})
CS.utilityActions[#CS.utilityActions+1]={id="bookmarks",label="Bookmarks & notes",short="Marks",glyph="bookmarks",action="bookmarks"}
local action=CS.ForgeHeaderAction
function CS:ForgeHeaderAction(kind,...)
 if kind=="bookmarks" then if self.ShowBookmarks then return self:ShowBookmarks() end;self:ShowControlCenter();return self:SetControlPage("bookmarks") end
 return action(self,kind,...)
end
CS:RegisterEvolutionCommand("bookmarks",function(self,args)
 if self.ShowBookmarks then if F.Trim(args)=="pick" then return self:PickBookmarkMessage() end;return self:ShowBookmarks() end
 self:ShowControlCenter();self:SetControlPage("bookmarks")
end,"/cs bookmarks: searchable saved messages and notes\n/cs bookmarks pick: choose a message to save")
CS:RegisterEvolutionLoader("Bookmarks",function()
CS:RegisterEvolution("bookmarks",{capacity=0,markers=false},function(c)
 if not CS:EvolutionNumber(c.capacity,0,2147483646) or c.capacity%1~=0 or type(c.markers)~="boolean" then return nil,"Invalid bookmark settings" end;return true
end)
local function plain(s,n) return type(s)=="string" and #s<=n and not s:find("%z") end
local function number(n) return type(n)=="number" and n==n and n>=0 and n<=2147483646 and n%1==0 end
local function config(self) return self:GetEvolution("bookmarks") end
function CS:BookmarkSessionKey()
 if not self.bookmarkSession then self.bookmarkSession=tostring(time and time() or 0)..":"..tostring(GetTime())..":"..tostring({}) end;return self.bookmarkSession
end
function CS:GetBookmarks()
 local db=ChatSmithingDB.bookmarks
 if type(db)~="table" or db~=self.bookmarkStore then
  local clean={version=1,nextID=1,entries={}};local ids={}
  if type(db)=="table" and type(db.entries)=="table" then for _,b in ipairs(db.entries) do
   if type(b)=="table" and number(b.id) and b.id>0 and not ids[b.id] and plain(b.text,4000) and plain(b.note,2000) and plain(b.author,200) and plain(b.tab,80) and plain(b.tabID,80) and plain(b.character,200) and number(b.savedAt) and plain(b.event,100) then
    clean.entries[#clean.entries+1]={id=b.id,text=b.text,note=b.note,author=b.author,tab=b.tab,tabID=b.tabID,character=b.character,savedAt=b.savedAt,event=b.event,sourceMessage=number(b.sourceMessage) and b.sourceMessage or 0,sourceSession=plain(b.sourceSession,100) and b.sourceSession or ""};ids[b.id]=true;clean.nextID=math.max(clean.nextID,b.id+1)
   end
  end end
  if clean.nextID>2147483646 then clean.nextID=1;while ids[clean.nextID] do clean.nextID=clean.nextID+1 end end
  ChatSmithingDB.bookmarks=clean;self.bookmarkStore=clean;db=clean
 end
 return db
end
function CS:GetBookmark(id) for _,b in ipairs(self:GetBookmarks().entries) do if b.id==id then return b end end end
function CS:AddMessageBookmark(record,tabID,note)
 if type(record)~="table" and type(record)~="string" then return nil,"Choose a retained message." end
 if type(record)=="table" and record.filterBlocked then return nil,"Blocked messages are not eligible for bookmarks." end
 local db=self:GetBookmarks();local capacity=config(self).capacity
 if capacity>0 and #db.entries>=capacity then local why="Your optional bookmark limit is full. Raise it or use 0 for unlimited in Bookmarks & notes. Existing bookmarks have been kept.";self:ToolStatus(why,false);return nil,why end
 local text
 if type(record)=="table" then
  local old=self.bookmarkRendering;self.bookmarkRendering=true;local ok,value=pcall(self.GetRenderableLine,self,record,tabID);self.bookmarkRendering=old;if not ok then return nil,"This message could not be formatted." end;text=value
 else text=record end
 if not plain(text,4000) or not plain(note or "",2000) then return nil,"Bookmark text must be at most 4000 bytes and notes at most 2000 bytes." end
 local b={id=db.nextID,text=text,note=note or "",author=type(record)=="table" and tostring(record.author or record.combatEvent and record.combatEvent.source or "") or "",tab=tostring(self.tabNames[tabID] or tabID or "Chat"),tabID=tostring(tabID or ""),character=self:GetCharacterKey(),savedAt=time and time() or 0,event=type(record)=="table" and tostring(record.event or "") or "",sourceMessage=type(record)=="table" and record.messageId or 0}
 b.author=b.author:sub(1,200);b.tab=b.tab:sub(1,80);b.tabID=b.tabID:sub(1,80);b.character=b.character:sub(1,200);b.event=b.event:sub(1,100)
 b.sourceSession=self:BookmarkSessionKey()
 db.nextID=db.nextID+1;if db.nextID>2147483646 then db.nextID=1;while self:GetBookmark(db.nextID) do db.nextID=db.nextID+1 end end
 db.entries[#db.entries+1]=b
 self.bookmarkSelection=b.id;self:ForgeStatus("Message bookmarked. Add a note in Bookmarks & notes.",true);return b
end
function CS:SetBookmarkNote(id,note)
 local b=self:GetBookmark(id);if not b then return nil,"Bookmark no longer exists." end
 if not plain(note,2000) then return nil,"Notes must be at most 2000 bytes." end;b.note=note;return true
end
function CS:DeleteMessageBookmark(id)
 local db=self:GetBookmarks();for i,b in ipairs(db.entries) do if b.id==id then table.remove(db.entries,i);if self.bookmarkSelection==id then self.bookmarkSelection=nil end;self:RefreshBookmarks();return true end end
 return false
end
function CS:FindMessageBookmarks(query,allCharacters)
 local out={};query=F.Lower(F.Trim(query));local character=self:GetCharacterKey()
 for i=#self:GetBookmarks().entries,1,-1 do local b=self.bookmarkStore.entries[i]
  if (allCharacters or b.character==character) and (query=="" or F.Lower(F.Plain(b.text).."\n"..b.note.."\n"..b.author.."\n"..b.tab.."\n"..b.character):find(query,1,true)) then out[#out+1]=b end
 end;return out
end
function CS:FindBookmarkSource(messageID,tabID)
 for _,r in ipairs(self.messages[tabID] or {}) do if type(r)=="table" and r.messageId==messageID then return r end end
end
function CS:JumpToBookmark(id)
 local b=self:GetBookmark(id);if not b then return nil,"Bookmark no longer exists." end
 if b.character~=self:GetCharacterKey() or not self.db.tabs[b.tabID] then return nil,"The original tab is unavailable here. Your saved copy is retained." end
 if b.sourceSession~=self:BookmarkSessionKey() then return nil,"The original message belongs to an earlier UI session. Your saved copy is retained." end
 local r=self:FindBookmarkSource(b.sourceMessage,b.tabID);if not r or not self:IsForgeRecordVisible(b.tabID,r) then return nil,"The original message is no longer visible in retained chat. Your saved copy is retained." end
 if self.IsChatMinimized and self:IsChatMinimized() then self:RestoreMinimizedChat() end
 self:SetActiveTab(b.tabID);self:ClearSearch(true);local after=0;local found=false
 for _,rec in ipairs(self.messages[b.tabID]) do if found and self:IsForgeRecordVisible(b.tabID,rec) then after=after+1 end;if rec==r then found=true end end
 local f=self.mainWindow;if f and f.chat and f.chat.SetScrollOffset then f.chat:SetScrollOffset(after);self.userScrolledUp=after>0 end
 return true
end
function CS:OpenRecentBookmarkPicker(anchor)
 local id=self.frameDB.activeTab;local list=self.messages[id] or {};local choices={}
 for i=#list,1,-1 do local r=list[i];if self:IsForgeRecordVisible(id,r) then
  local text=F.Plain(type(r)=="table" and r.text or r);choices[#choices+1]={label=text:sub(1,110),value=i,detail=type(r)=="table" and r.author or nil};if #choices>=100 then break end
 end end
 if #choices==0 then self:ForgeStatus("No retained messages in this tab to bookmark.",false);return false end
 self:ForgeDropdown(anchor or self.mainWindow,choices,nil,function(index)
  -- Resolve the selected object from this snapshot; new arrivals may trim the list.
  local record=self._bookmarkPickerRecords and self._bookmarkPickerRecords[index]
  if record then local b,why=self:AddMessageBookmark(record,id);if b then self:ShowBookmarks(b.id) else self:ForgeStatus(why,false) end end
 end)
 self._bookmarkPickerRecords={};for _,v in ipairs(choices) do self._bookmarkPickerRecords[v.value]=list[v.value] end;return true
end
function CS:PickBookmarkMessage()
 if self.IsCombatTab and self:IsCombatTab(self.frameDB.activeTab) then return self:OpenRecentBookmarkPicker(self.bookmarksFrame and self.bookmarksFrame.add or self.mainWindow) end
 self.bookmarkPicking=not self.bookmarkPicking
 if self.bookmarksFrame then self.bookmarksFrame:Hide() end
 if self.bookmarkPicking and self.IsChatMinimized and self:IsChatMinimized() then self:RestoreMinimizedChat() end
 self:RefreshMessages();self:ForgeStatus(self.bookmarkPicking and "Click [+] beside a chat message to bookmark it. /cs bookmarks pick cancels." or "Bookmark picking cancelled.",true);return true
end
local render=CS.GetRenderableLine
function CS:GetRenderableLine(record,tabID,...)
 local text=render(self,record,tabID,...)
 if not self.bookmarkRendering and not self._buildingTranscript and (self.bookmarkPicking or config(self).markers) and type(record)=="table" and number(record.messageId) and not record.filterBlocked then
  tabID=tabID or self.evolutionRenderView and self.forgePanes and self.forgePanes[self.evolutionRenderView] and self.forgePanes[self.evolutionRenderView].cfg.tab or self.frameDB.activeTab
  if type(tabID)=="string" and tabID:match("^[%w_-]+$") then return "|cff73cfff|Hcsbookmark:"..record.messageId..":"..tabID.."|h[+]|h|r "..text end
 end
 return text
end
local click=CS.HandleChatHyperlink
function CS:HandleChatHyperlink(payload,text,button,owner,...)
 local num,tab=tostring(payload or ""):match("^csbookmark:(%d+):([%w_-]+)$")
 if num then local record=self:FindBookmarkSource(tonumber(num),tab);if record then local b,why=self:AddMessageBookmark(record,tab);if b then self.bookmarkPicking=nil;self:RefreshMessages();self:ShowBookmarks(b.id) else self:ForgeStatus(why,false) end else self:ForgeStatus("That message has left retained chat. Use the recent-message picker.",false) end;return end
 return click(self,payload,text,button,owner,...)
end
local tooltip=CS.ShowChatHyperlinkTooltip
function CS:ShowChatHyperlinkTooltip(owner,payload,text)
 if tostring(payload or ""):match("^csbookmark:") then
  owner=self:PrepareChatHyperlinkTooltip(owner)
  if not owner or not GameTooltip then return end
  GameTooltip:SetOwner(owner,"ANCHOR_CURSOR")
  GameTooltip:SetText("Bookmark this message")
  GameTooltip:AddLine("Save a copy and attach personal notes. Saved bookmarks survive clearing chat.",.8,.9,1,true)
  GameTooltip:Show()
  self:TrackChatHyperlinkTooltip(GameTooltip,owner,payload,text)
  return
 end
 return tooltip(self,owner,payload,text)
end
function CS:RefreshBookmarks()
 local f=self.bookmarksFrame;if not f or not f:IsShown() then return end
 local matches=self:FindMessageBookmarks(f.search:GetText(),f.allCharacters);local items={};local selected
 for _,b in ipairs(matches) do if b.id==self.bookmarkSelection then selected=b end;items[#items+1]={label=F.Plain(b.text):sub(1,110),value=b.id,detail=(b.author~="" and b.author.." / " or "")..b.tab} end
 if not selected then selected=matches[1];self.bookmarkSelection=selected and selected.id end
 f.list:SetItems(items,self.bookmarkSelection,function(item) self:SaveBookmarkDraft();self.bookmarkSelection=item.value;self:RefreshBookmarks() end)
 f.loading=true;f.selected=selected and selected.id;f.preview:Clear()
 if selected then self:PaintChatMessage(f.preview,selected,selected.text);f.meta:SetText(selected.tab.." / "..selected.character.." / "..date("%Y-%m-%d %H:%M",selected.savedAt));f.note:SetText(selected.note)
 else f.meta:SetText("Select a bookmark, or add a message from the current chat tab.");f.note:SetText("") end
 f.loading=nil;local capacity=config(self).capacity;f.status:SetText(tostring(#matches).." matching / "..#self:GetBookmarks().entries.." saved; "..(capacity==0 and "unlimited" or ("optional limit "..capacity)));f.characters.text:SetText(f.allCharacters and "All characters" or "This character")
 self:ApplyBackdrop(f,self:GetTheme().bg,self:GetTheme().border)
end
function CS:SaveBookmarkDraft()
 local f=self.bookmarksFrame;if f and f.selected and not f.loading then local ok,why=self:SetBookmarkNote(f.selected,f.note:GetText());if not ok then self:ForgeStatus(why,false) end;return ok end
end
function CS:ShowBookmarks(id)
 if not self.bookmarksFrame then
  local f=CreateFrame("Frame","ChatSmithing_Bookmarks",UIParent);self.bookmarksFrame=f;f:SetWidth(780);f:SetHeight(500);f:SetPoint("CENTER",UIParent,"CENTER",0,0);f:SetFrameStrata("DIALOG");f:EnableMouse(true);f:SetMovable(true);f:SetClampedToScreen(true)
  f.title=self:ConfigText(f,"Bookmarks & notes",16,"title");f.title:SetPoint("TOPLEFT",f,"TOPLEFT",14,-12);f.title:SetWidth(300);f.title:SetHeight(24)
  local header=CreateFrame("Frame",nil,f);header:SetPoint("TOPLEFT",f,"TOPLEFT",0,0);header:SetPoint("TOPRIGHT",f,"TOPRIGHT",-48,0);header:SetHeight(42);header:EnableMouse(true);header:SetScript("OnMouseDown",function(_,b) if b=="LeftButton" then f:StartMoving() end end);header:SetScript("OnMouseUp",function() f:StopMovingOrSizing() end)
  local close=self:ConfigButton(f,"X",26,24,function() f:Hide() end);close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-10,-10)
  f.search=self:CreateEditBox(f,420,26);f.search:SetPoint("TOPLEFT",f,"TOPLEFT",14,-48);f.search:SetMaxBytes(200);f.search:SetScript("OnTextChanged",function() self:SaveBookmarkDraft();self:RefreshBookmarks() end);f.search:SetScript("OnEscapePressed",function() if f.search:GetText()~="" then f.search:SetText("") else f:Hide() end end)
  self:SetSimpleTooltip(f.search,"Search bookmarks","Search message text, notes, sender, tab and character. Only explicitly saved messages are stored.")
  f.characters=self:ConfigButton(f,"This character",140,26,function() f.allCharacters=not f.allCharacters;self:RefreshBookmarks() end);f.characters:SetPoint("LEFT",f.search,"RIGHT",8,0)
  f.list=self:CreateConfigList(f);f.list:SetPoint("TOPLEFT",f,"TOPLEFT",14,-86);f.list:SetWidth(260);f.list:SetHeight(290)
  f.meta=self:ConfigText(f,"",11,"muted");f.meta:SetPoint("TOPLEFT",f,"TOPLEFT",290,-86);f.meta:SetWidth(470);f.meta:SetHeight(36)
  f.preview=CreateFrame("ScrollingMessageFrame",nil,f);f.preview:SetPoint("TOPLEFT",f,"TOPLEFT",290,-128);f.preview:SetWidth(470);f.preview:SetHeight(142);f.preview:SetFontObject(ChatFontNormal);f.preview:SetFading(false);f.preview:SetMaxLines(40);f.preview:SetHyperlinksEnabled(true);f.preview:EnableMouse(true);f.preview:EnableMouseWheel(true)
  f.preview:SetScript("OnMouseWheel",function(o,d) if d>0 then o:ScrollUp() else o:ScrollDown() end end)
  f.preview:SetScript("OnHyperlinkClick",function(o,p,t,b) self:HandleChatHyperlink(p,t,b,o) end);f.preview:SetScript("OnHyperlinkEnter",function(o,p,t) self:ShowChatHyperlinkTooltip(o,p,t) end);f.preview:SetScript("OnHyperlinkLeave",function() self:HideChatHyperlinkTooltip("bookmark-leave") end)
  local label=self:ConfigText(f,"Personal note",12,"title");label:SetPoint("TOPLEFT",f,"TOPLEFT",290,-282);label:SetWidth(300);label:SetHeight(20)
  f.noteScroll=self:ForgeScroll(f,470,90);f.noteScroll:SetPoint("TOPLEFT",f,"TOPLEFT",290,-306)
  f.note=self:CreateEditBox(f.noteScroll.child,450,90);f.note:SetPoint("TOPLEFT",f.noteScroll.child,"TOPLEFT",0,0);f.note:SetMultiLine(true);f.note:SetMaxBytes(2000)
  f.note:SetScript("OnTextChanged",function(edit)
   local value=edit:GetText() or "";local _,lines=value:gsub("\n","");local height=math.max(90,(lines+math.ceil(#value/45)+1)*18+12)
   edit:SetHeight(height);f.noteScroll.child:SetHeight(height);f.noteScroll:UpdateRange()
  end)
  f.note:SetScript("OnCursorChanged",function(_,x,y,w,h)
   local top=math.abs(y or 0);local offset=f.noteScroll.bar:GetValue();if top<offset then offset=top elseif top+(h or 16)>offset+90 then offset=top+(h or 16)-90 end
   local lo,hi=f.noteScroll.bar:GetMinMaxValues();f.noteScroll.bar:SetValue(F.Clamp(offset,lo,hi))
  end)
  f.note:SetScript("OnEditFocusLost",function() self:SaveBookmarkDraft() end);f.note:SetScript("OnEscapePressed",function() self:SaveBookmarkDraft();f:Hide() end)
  f.noteScroll:BindMouseWheel(f.note)
  f.add=self:ConfigButton(f,"Add from current tab",260,26,function(b) self:SaveBookmarkDraft();self:OpenRecentBookmarkPicker(b) end);f.add:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",14,76)
  local pick=self:ConfigButton(f,"Pick in chat",260,26,function() self:PickBookmarkMessage() end);pick:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",14,42);f.pick=pick
  local save=self:ConfigButton(f,"Save note",95,26,function() self:SaveBookmarkDraft();self:RefreshBookmarks() end);save:SetPoint("TOPLEFT",f.noteScroll,"BOTTOMLEFT",0,-8);f.saveNote=save
  local copy=self:ConfigButton(f,"Copy",65,26,function() self:SaveBookmarkDraft();local b=self:GetBookmark(f.selected);if b then self:ShowForgeText("Saved bookmark",F.Plain(b.text)..(b.note~="" and ("\n\nNote: "..b.note) or ""),true) end end);copy:SetPoint("LEFT",save,"RIGHT",8,0)
  local jump=self:ConfigButton(f,"Find original",110,26,function() self:SaveBookmarkDraft();local ok,why=self:JumpToBookmark(f.selected);if not ok then self:ForgeStatus(why,false);f.meta:SetText(why) else f:Hide() end end);jump:SetPoint("LEFT",copy,"RIGHT",8,0)
  local delete=self:ConfigButton(f,"Delete",75,26,function() local id=f.selected;if id then self:ConfirmConfigAction("Delete bookmark?","Delete this saved message and its personal note? Chat history is unaffected.",function() self:DeleteMessageBookmark(id) end) end end);delete:SetPoint("LEFT",jump,"RIGHT",8,0)
  f.status=self:ConfigText(f,"",11,"muted");f.status:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",14,16);f.status:SetWidth(730);f.status:SetHeight(22)
  f:SetScript("OnHide",function() self:SaveBookmarkDraft();f.note:ClearFocus();f.search:ClearFocus();self._bookmarkPickerRecords=nil;self:HideChatHyperlinkTooltip("bookmark-close") end)
  self:RegisterEscapeMenu(f)
 end
 local f=self.bookmarksFrame;self:SaveBookmarkDraft();if id then self.bookmarkSelection=id end
 local scale=math.min(1,(UIParent:GetWidth()-24)/780,(UIParent:GetHeight()-24)/500);f:SetScale(math.max(.25,scale));f:Show();self:RefreshBookmarks();if self.PresentConfigWindow then self:PresentConfigWindow(f) end
end
CS:RegisterEvolutionInitializer(function(self) self:GetBookmarks() end)
CS:RegisterEvolutionRows(function(self,page)
 if page~="bookmarks" then return {} end
 local capacity=self:EvolutionRow("Optional bookmark limit (0 = unlimited)","number","evolution.bookmarks.capacity","Storage","Unlimited by default, including existing collections. A positive limit stops new saves when full and never deletes saved bookmarks. Lowering it also keeps existing entries. RAM grows with what you explicitly save.",0,2147483646);capacity.noSlider=true
 return {
  {kind="action",label="Open bookmarks",section="Saved messages",run=function() self:ShowBookmarks() end},
  {kind="action",label="Bookmark a recent message",section="Saved messages",run=function() self:OpenRecentBookmarkPicker(self.controlFrame) end},
  {kind="action",label="Pick a message in chat",section="Saved messages",desc="Temporarily show [+] links in ordinary CS chat. Click one to save it and open its notes. Combat records use the recent-message picker.",run=function() self:PickBookmarkMessage() end},
  capacity,
  self:EvolutionRow("Always show bookmark links","toggle","evolution.bookmarks.markers","In-chat controls","Off by default. Show [+] next to retained ordinary CS messages. Does not affect native chat, copied text or saved bookmark content."),
  {kind="info",label="Independent saved copies",section="Storage",desc="Bookmarks stay until you explicitly delete them. They survive clearing chat, deleting tabs and switching profiles, and are separate account data outside profile exports/imports. The old automatic limit is no longer used. Notes retain their 2000-byte and messages their 4000-byte individual limits. Disabling the module keeps saved data."},
 }
end)
_G.BINDING_NAME_CHATSMITHING_BOOKMARKS="Open message bookmarks"
end)
