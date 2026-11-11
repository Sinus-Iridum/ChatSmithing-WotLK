-- Shared dictionary/menu service. Custom input retains its working marks.
-- Native input colors words in the real editbox and cleans only its display tags
-- at the final send/history boundaries. No duplicate glyph layer or GUI step.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionLoader("InlineWriting",function()
CS:RegisterEvolution("inlineWriting",{enabled=true,color="ff6666",delay=.15,maxWords=32,nativeOwner="auto",custom=true},function(o)
 if type(o.enabled)~="boolean" or type(o.custom)~="boolean" or not CS:EvolutionNumber(o.delay,.05,1) or not CS:EvolutionNumber(o.maxWords,4,64) or o.maxWords%1~=0 or not CS:EvolutionChoice(o.nativeOwner,{"auto","chatsmithing","off"}) or type(o.color)~="string" or not o.color:match("^%x%x%x%x%x%x$") then return nil,"Invalid inline spelling settings" end
 return true
end)
CS.inlineEditors=setmetatable({},{__mode="k"});CS.inlinePending=setmetatable({},{__mode="k"});CS.inlineIgnored={}
local function config() return CS:GetEvolution("inlineWriting") end
local function lower(word) return F.Lower(word) end
function CS:MisspelledOwnsInlineEditor(edit)
 local addon=_G.Misspelled;if type(addon)~="table" then return false end
 -- Presence alone can outlive AceAddon Disable() or a removed editbox hook.
 -- Query public state without enabling/disabling or replacing its handlers.
 if type(addon.IsEnabled)=="function" then local ok,enabled=pcall(addon.IsEnabled,addon);if ok and (enabled==false or enabled==0) then return false end end
 if type(addon.IsHooked)=="function" then local ok,hooked=pcall(addon.IsHooked,addon,edit,"OnTextChanged");if ok and hooked==false then return false end end
 -- Older/unknown integrations retain the conservative ownership policy.
 return true
end
function CS:CanInlineWriting(edit,native)
 if not self.forge or not self.forge.writing.enabled or not config().enabled then return false end
 if edit.GetName and tostring(edit:GetName() or ""):find("WIM",1,true) then return false end
 if not native then return config().custom end
 local owner=config().nativeOwner
 if owner=="off" or owner=="auto" and self:MisspelledOwnsInlineEditor(edit) then return false end
 return true
end
local function markupAt(text,pos)
 local patterns={"|H.-|h.-|h","|T.-|t","|c%x%x%x%x%x%x%x%x","|r","||"};local first,last
 for _,pattern in ipairs(patterns) do local a,b=text:find(pattern,pos);if a and (not first or a<first) then first,last=a,b end end
 return first,last
end
function CS:InlineWordRanges(text)
 local out={};if type(text)~="string" or text:match("^[ \t]*/") then return out end
 text=text:sub(1,4096);local pos=1;local language=self.forge.writing.language
 local ignored=self.inlineIgnored[language] or {}
 while pos<=#text and #out<config().maxWords do
  local mark,last=markupAt(text,pos);local stop=(mark or #text+1)-1;local part=text:sub(pos,stop)
  local cursor=1
  while cursor<=#part and #out<config().maxWords do
   local a,b=part:find("[^ \t\r\n\f\v]+",cursor);if not a then break end
   local token=part:sub(a,b)
   if not token:find("://",1,true) and not token:find("www.",1,true) and not token:find("@",1,true) and not token:find("[0-9]") then
    for _,span in ipairs(F.WritingWordSpans(token)) do
     if #out>=config().maxWords then break end
     local word=span.word;local allCaps=word:find("[A-Z]") and not word:find("[a-z\128-\255]")
     if #word<=96 and not allCaps and not ignored[lower(word)] and not self:IsKnownWord(word) then out[#out+1]={word=word,first=pos+a+span.first-2,last=pos+a+span.last-2} end
    end
   end
   cursor=b+1
  end
  if not mark then break end;pos=last+1
 end
 return out
end
function CS:InlineWordAt(text,cursor,ranges)
 for _,range in ipairs(ranges or self:InlineWordRanges(text)) do if cursor>=range.first-1 and cursor<=range.last then return range end end
end
-- Bounded geometry shared by actual rendering and wrap/clip regression tests.
function CS:InlineWordRects(text,ranges,measure,width,wrap,lineHeight)
 local plain=F.Plain(text);local wanted={}
 for _,r in ipairs(ranges) do wanted[#wanted+1]={offset=#F.Plain(text:sub(1,r.first-1))+1,range=r} end
 local out={};local x,y,pos=0,0,1;width=math.max(10,width);lineHeight=lineHeight or 16
 while pos<=#plain and #out<64 do
  local char=plain:sub(pos,pos)
  if char=="\n" or char=="\r" then x=0;y=y+lineHeight;if char=="\r" and plain:sub(pos+1,pos+1)=="\n" then pos=pos+1 end;pos=pos+1
  elseif char==" " or char=="\t" then x=x+measure(char=="\t" and "    " or " ");pos=pos+1
  else
   local a,b=plain:find("[^ \t\r\n]+",pos);if not a then break end;local token=plain:sub(a,b);local size=measure(token)
   if wrap and x>0 and x+size>width then x=0;y=y+lineHeight end
   if wrap and size>width then
    local localPos=0
    for _,c in ipairs(F.Characters(token)) do
     local cw=measure(c);if x>0 and x+cw>width then x=0;y=y+lineHeight end
     for _,entry in ipairs(wanted) do local offset=a+localPos;if offset>=entry.offset and offset<entry.offset+#entry.range.word and #out<64 then out[#out+1]={x=x,y=y,w=cw,range=entry.range} end end
     x=x+cw;localPos=localPos+#c
    end
   else
    for _,entry in ipairs(wanted) do if entry.offset>=a and entry.offset<=b and #out<64 then out[#out+1]={x=x+measure(plain:sub(a,entry.offset-1)),y=y,w=measure(entry.range.word),range=entry.range} end end
    x=x+size
   end
   pos=b+1
  end
 end
 return out
end
function CS:HideInlineMarks(state)
 for _,mark in ipairs(state.marks or {}) do mark:Hide() end
 state.hits={};state.rendered=0
end
function CS:IsNativeSpellingEditor(edit)
 if not edit or edit== (self.mainWindow and self.mainWindow.input) then return false end
 local name=edit.GetName and edit:GetName() or ""
 if name:find("WIM",1,true) then return false end
 return edit==self:GetNativeEditBox() or name=="ChatFrameEditBox" or name:match("^ChatFrame%d+EditBox$")~=nil
end
function CS:GetInlineNativeEditBox()
 if ChatEdit_GetActiveWindow then local ok,edit=pcall(ChatEdit_GetActiveWindow);if ok and self:IsNativeSpellingEditor(edit) and edit:IsShown() then return edit end end
 local edit=self.inlineLastNativeEditor
 if self:IsNativeSpellingEditor(edit) and edit:IsShown() then return edit end
 return self:GetNativeEditBox()
end
-- Native spelling colors belong to the editbox's own rich-text renderer.
-- The reserved alpha byte distinguishes our display tags from item colors.
local function colorTag(text,pos)
 local tag=text:sub(pos,pos+9)
 return #tag==10 and tag:sub(1,2):lower()=="|c" and tag:sub(3):match("^%x+$") and tag
end
local function opaqueEnd(text,pos)
 local start=pos;local tag=colorTag(text,pos)
 if tag and text:sub(pos+10,pos+11)=="|H" then start=pos+10 end
 if text:sub(start,start+1)=="|H" then
  local a=text:find("|h",start+2,true);local b=a and text:find("|h",a+2,true)
  if b then local last=b+1;if tag and text:sub(last+1,last+2)=="|r" then last=last+2 end;return last end
 elseif text:sub(pos,pos+1)=="|T" then
  local last=text:find("|t",pos+2,true);if last then return last+1 end
 end
end
function CS:StripNativeSpellingText(text,cursor,orphans)
 if type(text)~="string" then return text,cursor end
 cursor=math.max(0,math.min(#text,tonumber(cursor) or #text))
 if not text:find("|",1,true) then return text,cursor end
 local out,stack={},{};local pos,mapped=1,0
 local function copy(first,last)
  out[#out+1]=text:sub(first,last)
  if cursor>=first then mapped=mapped+math.min(last-first+1,cursor-first+1) end
 end
 while pos<=#text do
  local pair=text:sub(pos,pos+1);local last
  if pair=="||" then copy(pos,pos+1);pos=pos+2
  else
   last=opaqueEnd(text,pos)
   if last then copy(pos,last);pos=last+1
   else
    local tag=colorTag(text,pos)
    if tag then
     local own=tag:sub(3,4):lower()=="fd";stack[#stack+1]=own
     if not own then copy(pos,pos+9) end;pos=pos+10
    elseif pair=="|r" then
     local own=stack[#stack];if #stack>0 then stack[#stack]=nil end
     if own==false or own==nil and not orphans then copy(pos,pos+1) end;pos=pos+2
    else
     local pipe=text:find("|",pos+1,true);last=(pipe or #text+1)-1;copy(pos,last);pos=last+1
    end
   end
  end
 end
 return table.concat(out),mapped
end
function CS:GetInlineDraft(edit,cursor)
 local text=edit:GetText() or "";cursor=cursor or edit:GetCursorPosition()
 local state=self.inlineEditors[edit]
 if state and state.native then return self:StripNativeSpellingText(text,cursor,state.hadNativeColors) end
 return text,cursor
end
function CS:CleanNativeSpellingOutput(text)
 if type(text)~="string" or not text:lower():find("|cfd",1,true) then return text end
 -- Links/textures are opaque. Only our colors (and their orphan resets) leave.
 local clean=self:StripNativeSpellingText(text,nil,true);return clean
end
function CS:InstallNativeSpellingOutputs()
 if self._nativeSpellingOutputsInstalled then return end
 self._nativeSpellingOutputsInstalled=true
 -- Keep ChatEdit_SendText, its secure parser, and the native key scripts intact.
 -- All native destinations pass through one of these final message APIs.
 if type(SendChatMessage)=="function" then
  local original=SendChatMessage
  SendChatMessage=function(text,...) return original(CS:CleanNativeSpellingOutput(text),...) end
 end
 for _,name in ipairs({"BNSendWhisper","BNSendConversationMessage"}) do
  if type(_G[name])=="function" then
   local original=_G[name]
   _G[name]=function(target,text,...) return original(target,CS:CleanNativeSpellingOutput(text),...) end
  end
 end
end
function CS:WriteNativeSpellingDraft(edit,text,cursor)
 local state=self.inlineEditors[edit];local previous=self._inputPlusEditing;local ignore=edit.ignoreTextChange
 state.editing=true;self._inputPlusEditing=true;edit.ignoreTextChange=true
 local ok,why=pcall(function()
  edit:SetText(text)
  if edit:GetText()~=text then error("The editbox did not retain the complete draft") end
  edit:SetCursorPosition(math.max(0,math.min(#text,cursor or #text)))
 end)
 state.editing=nil;self._inputPlusEditing=previous;edit.ignoreTextChange=ignore
 if not ok then error(why) end
end
function CS:RestoreNativeSpellingDraft(edit)
 local state=self.inlineEditors[edit];if not state or not state.native or state.editing then return end
 local raw=edit:GetText() or "";local text,cursor=self:StripNativeSpellingText(raw,edit:GetCursorPosition(),state.hadNativeColors)
 if raw~=text then self:WriteNativeSpellingDraft(edit,text,cursor) end
 state.hadNativeColors=nil;state.nativeDisplay=nil;state.ranges={};state.text=text;state.rendered=0
end
function CS:RenderNativeSpelling(edit,state)
 if state.editing or state.selecting then return end
 if not self:CanInlineWriting(edit,true) or not edit:IsShown() then return self:RestoreNativeSpellingDraft(edit) end
 local raw=edit:GetText() or "";local text,cursor=self:GetInlineDraft(edit)
 if text~=state.text then self:QueueInlineEditor(edit);return end
 local parts={};local pos=1;local mapped=cursor;local tag="|cfd"..config().color:lower()
 for _,range in ipairs(state.ranges) do
  parts[#parts+1]=text:sub(pos,range.first-1);parts[#parts+1]=tag
  parts[#parts+1]=range.word;parts[#parts+1]="|r";pos=range.last+1
  if cursor>=range.first-1 then mapped=mapped+#tag end
  if cursor>=range.last then mapped=mapped+2 end
 end
 parts[#parts+1]=text:sub(pos);local display=table.concat(parts)
 if display~=raw then
  local ok,why=pcall(self.WriteNativeSpellingDraft,self,edit,display,mapped)
  if not ok then
   -- A native length limit must never destroy words while adding display tags.
   self:WriteNativeSpellingDraft(edit,text,cursor);state.hadNativeColors=nil;error(why)
  end
 end
 state.nativeRenderer="editbox colors";state.nativeDisplay=display
 state.hadNativeColors=#state.ranges>0;state.rendered=#state.ranges
end
function CS:NativeSpellingTextChanged(edit,userInput)
 local state=self.inlineEditors[edit];if not state or state.editing then return end
 if userInput then state.selecting=nil;state.error=nil end
 local text,cursor=self:GetInlineDraft(edit)
 if text:match("^[ \t]*/") or not self:CanInlineWriting(edit,true) then
  self.inlinePending[edit]=nil;self:RestoreNativeSpellingDraft(edit);return
 end
 if userInput and not self._inputPlusEditing then
  -- Membership checks are cheap; completed words color immediately. The current
  -- word waits only for the ordinary short typing pause, never a GUI action.
  local ok,why=pcall(self.RefreshInlineEditor,self,edit,true)
  if not ok then state.error=tostring(why);pcall(self.RestoreNativeSpellingDraft,self,edit) end
 end
 self:QueueInlineEditor(edit)
end

function CS:RenderInlineMarks(edit)
 local state=self.inlineEditors[edit];if not state then return end
 if state.native then return self:RenderNativeSpelling(edit,state) end
 self:HideInlineMarks(state)
 if state.error or not self:CanInlineWriting(edit,state.native) or not edit:IsShown() or state.text~=edit:GetText() or #state.ranges==0 then return end
 if not state.measure then state.measure=edit:CreateFontString(nil,"OVERLAY");state.measure:Hide() end
 local face,height,flags;if edit.GetFont then face,height,flags=edit:GetFont() end
 face=type(face)=="string" and face or self.forge.appearance.font or "Fonts\\FRIZQT__.TTF";height=tonumber(height) or 14;flags=type(flags)=="string" and flags or ""
 local key=face..":"..height..":"..flags
 if state.fontKey~=key then state.measure:SetFont(face,height,flags);state.fontKey=key;state.widths={};state.widthCount=0 end
 local function measure(value)
  if value=="" then return 0 end
  if state.widths[value] then return state.widths[value] end
  state.measure:SetText(value);local size=state.measure:GetStringWidth()
  if type(size)~="number" or size<=0 then size=#F.Characters(value)*height*(value==" " and .33 or .55) end
  if state.widthCount>=128 then state.widths={};state.widthCount=0 end;state.widthCount=state.widthCount+1;state.widths[value]=size;return size
 end
 local left,right,top,bottom=6,6,0,0
 if edit.GetTextInsets then local ok,a,b,c,d=pcall(edit.GetTextInsets,edit);if ok and type(a)=="number" then left,right,top,bottom=a,b or 0,c or 0,d or 0 end end
 local width=math.max(10,edit:GetWidth()-left-right);local lineHeight=edit._inputPlusLineHeight or height+3
 local scrollX=0
 local view=self.mainWindow and self.mainWindow.editorViewport
 local customView=view and self.mainWindow.input==edit and self.mainWindow.editorContent and edit:GetParent()==self.mainWindow.editorContent
 local scrollY=customView and ((view:GetVerticalScroll() or 0)-(edit._inputPlusTopPadding or 0)) or 0
 if not customView then top=top+math.max(0,(edit:GetHeight()-top-bottom-height)/2) end
 local visibleHeight=view and view:GetHeight() or edit:GetHeight()
 local rects=self:InlineWordRects(state.text,state.ranges,measure,width,true,lineHeight)
 if not state.layer then state.layer=CreateFrame("Frame",nil,edit);state.layer:SetAllPoints(edit);state.layer:EnableMouse(false);state.layer:SetFrameLevel(edit:GetFrameLevel()+8) end
 local color=config().color;local r,g,b=tonumber(color:sub(1,2),16)/255,tonumber(color:sub(3,4),16)/255,tonumber(color:sub(5,6),16)/255
 local count=0;state.hits={}
 for _,rect in ipairs(rects) do
  local x1=math.max(0,rect.x-scrollX);local x2=math.min(width,rect.x+rect.w-scrollX);local y=top+rect.y+height
  if x2>x1 and y>=scrollY and y<=scrollY+visibleHeight and count<64 then
   count=count+1;local mark=state.marks[count]
   if not mark then mark=state.layer:CreateTexture(nil,"OVERLAY");mark:SetTexture("Interface\\Buttons\\WHITE8X8");state.marks[count]=mark end
   mark:ClearAllPoints();mark:SetPoint("TOPLEFT",edit,"TOPLEFT",left+x1,-y);mark:SetWidth(math.max(1,x2-x1));mark:SetHeight(2);mark:SetVertexColor(r,g,b,1);mark:Show()
   state.hits[#state.hits+1]={left=left+x1,right=left+x2,top=math.max(scrollY,top+rect.y),bottom=math.min(scrollY+visibleHeight,y+3),range=rect.range}
  end
 end
 state.rendered=count
end
function CS:InlineWordAtPointer(edit)
 local state=self.inlineEditors[edit];if not state then return nil end
 -- The native EditBox resolves the mouse click to a byte cursor before
 -- OnMouseUp. Use that position, stripping only our display-color bytes.
 -- A second rectangle/font hit test can reject a click the client accepted.
 if state.native then
  local text,cursor=self:GetInlineDraft(edit)
  return self:InlineWordAt(text,cursor,state.ranges)
 end
 if not edit.GetLeft or not edit.GetTop then return nil end
 local left,top=edit:GetLeft(),edit:GetTop();if not left or not top then return nil end
 local sx,sy=GetCursorPosition();local scale=edit:GetEffectiveScale();local x,y=sx/scale-left,top-sy/scale
 if state.text~=edit:GetText() then return nil end
 for _,hit in ipairs(state.hits or {}) do if x>=hit.left-1 and x<=hit.right+1 and y>=hit.top and y<=hit.bottom then return hit.range end end
end
function CS:RefreshInlineEditor(edit,typing)
 local state=self.inlineEditors[edit];if not state or state.editing then return end
 if not self:CanInlineWriting(edit,state.native) or not edit:IsShown() then
  if state.native then self:RestoreNativeSpellingDraft(edit) end;self:HideInlineMarks(state);return
 end
 if state.native and state.selecting then return end
 local text,cursor=self:GetInlineDraft(edit);state.text=text;state.language=self.forge.writing.language;state.ranges={};state.error=nil
 if #text>4096 or self.AutomaticDictionaryReady and not self:AutomaticDictionaryReady() then
  if state.native then self:RestoreNativeSpellingDraft(edit) end;self:HideInlineMarks(state);return
 end
 for _,range in ipairs(self:InlineWordRanges(text)) do
  if not (state.native and typing and cursor>=range.first-1 and cursor<=range.last) then state.ranges[#state.ranges+1]=range end
 end
 self:RenderInlineMarks(edit)
end
function CS:QueueInlineEditor(edit,immediate)
 local state=self.inlineEditors[edit];if not state then return end
 if state.editing then return end
 if state.error or not self:CanInlineWriting(edit,state.native) or not edit:IsShown() or (edit:GetText() or "")=="" then self.inlinePending[edit]=nil;if state.native then self:RestoreNativeSpellingDraft(edit) end;self:HideInlineMarks(state);return end
 self.inlinePending[edit]=(GetTime and GetTime() or 0)+(immediate and 0 or config().delay)
 if not self.inlineWorker then
  local worker=CreateFrame("Frame");self.inlineWorker=worker;worker:Hide();worker:SetScript("OnUpdate",function(owner)
   local now=GetTime()
   for pending,due in pairs(CS.inlinePending) do if due<=now then
    CS.inlinePending[pending]=nil;local ok,why=pcall(CS.RefreshInlineEditor,CS,pending)
    if not ok then local s=CS.inlineEditors[pending];if s then s.error=tostring(why);if s.native then pcall(CS.RestoreNativeSpellingDraft,CS,pending) end;CS:HideInlineMarks(s) end end
    break
   end end
   if not next(CS.inlinePending) then owner:Hide() end
  end)
 end
 self.inlineWorker:Show()
end
function CS:ReplaceInlineWord(edit,range,replacement,snapshot,language)
 if not edit or not edit:IsShown() or self.forge.writing.language~=language or self:GetInlineDraft(edit)~=snapshot or snapshot:sub(range.first,range.last)~=range.word then return nil,"The draft changed or closed; right-click the word again." end
 local state=self.inlineEditors[edit];if not state or not self:CanInlineWriting(edit,state.native) then return nil,"Inline spelling is off." end
 if state.native and InCombatLockdown and InCombatLockdown() then return nil,"Change the native draft after combat." end
 local _,cursor=self:GetInlineDraft(edit)
 local updated=snapshot:sub(1,range.first-1)..replacement..snapshot:sub(range.last+1)
 local newCursor=cursor;if cursor>=range.last then newCursor=cursor+#replacement-#range.word elseif cursor>=range.first-1 then newCursor=range.first-1+#replacement end
 if state.native then self:WriteNativeSpellingDraft(edit,updated,newCursor) else self._inputPlusEditing=true;edit:SetText(updated);if edit.SetCursorPosition then edit:SetCursorPosition(newCursor) end;self._inputPlusEditing=nil end
 edit:SetFocus();self:QueueInlineEditor(edit,true);return true
end
function CS:ShowInlineSuggestions(edit,cursor,atPointer)
 local state=self.inlineEditors[edit];if not state or not self:CanInlineWriting(edit,state.native) then return false end
 if state.error then self:ForgeStatus("Inline spelling paused: "..state.error..". Use Retry inline spelling.",false);return false end
 local text,position=self:GetInlineDraft(edit,cursor);self:RefreshInlineEditor(edit);local range
 if atPointer then range=self:InlineWordAtPointer(edit) else range=self:InlineWordAt(text,position,state.ranges) end
 if not range then return false end
 local language=self.forge.writing.language;local choices={};local replacements={}
 for i,candidate in ipairs(self:GetWordSuggestions(range.word,6)) do
  if range.word==F.Capitalize(range.word) then candidate=F.Capitalize(candidate) end
  replacements[i]=candidate;choices[#choices+1]={label=candidate,value=i}
 end
 if #choices==0 then choices[#choices+1]={label="No suggestions for "..range.word,value="none"} end
 choices[#choices+1]={label="Ignore "..range.word.." for this session",value="ignore"}
 choices[#choices+1]={label="Add "..range.word.." to dictionary",value="learn"}
 choices[#choices+1]={label="Cancel",value="cancel"}
 if not state.anchor then state.anchor=CreateFrame("Frame",nil,UIParent);state.anchor:SetWidth(1);state.anchor:SetHeight(1);state.anchor:EnableMouse(false) end
 local x,y=GetCursorPosition();local scale=UIParent:GetEffectiveScale();state.anchor:ClearAllPoints();state.anchor:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x/scale,y/scale);state.anchor:Show()
 if CloseDropDownMenus then CloseDropDownMenus() end
 self:ForgeDropdown(state.anchor,choices,nil,function(value)
  if self.forge.writing.language~=language or self:GetInlineDraft(edit)~=text then self:ForgeStatus("The draft changed; right-click the word again.",false);return end
  if value=="ignore" then self.inlineIgnored[language]=self.inlineIgnored[language] or {};local count=0;for _ in pairs(self.inlineIgnored[language]) do count=count+1 end;if count>=2000 then self:ForgeStatus("Maximum 2000 session ignored words per language; clear the list in Writing assistant.",false);return end;self.inlineIgnored[language][lower(range.word)]=true;self:QueueInlineEditor(edit,true)
  elseif value=="learn" then local ok,why=self:AddDictionaryWord(range.word);self:ForgeStatus(ok and "Word added to your dictionary." or why,not not ok);self:QueueInlineEditor(edit,true)
  elseif replacements[value] then local ok,why=self:ReplaceInlineWord(edit,range,replacements[value],text,language);if not ok then self:ForgeStatus(why,false) end end
 end)
 return true
end
function CS:InlineMouseDown(owner,button)
 local state=self.inlineEditors[owner];if not state or not state.native or button~="LeftButton" then return end
 local x,y=GetCursorPosition();local now=GetTime();local old=state.mouseDown
 local repeated=old and now-old.time<.4 and math.abs(x-old.x)<=3 and math.abs(y-old.y)<=3
 state.mouseDown={x=x,y=y,time=now,repeated=repeated};state.selecting=true
end
function CS:InlineMouseUp(owner,button)
 local state=self.inlineEditors[owner];if not state then return end
 if button=="RightButton" then self:ShowInlineSuggestions(owner,nil,true)
 else
  if state.native and button=="LeftButton" then
   local x,y=GetCursorPosition();local down=state.mouseDown
   if down and not down.repeated and not (IsShiftKeyDown and IsShiftKeyDown()) and math.abs(x-down.x)<=3 and math.abs(y-down.y)<=3 then state.selecting=nil;self:QueueInlineEditor(owner,true) end
  end
  self:RenderInlineMarks(owner)
 end
end
function CS:EnsureInlineMouseHandlers(edit,force)
 local state=self.inlineEditors[edit];if not state or state.repairingMouse then return end
 state.mouseHandlers=state.mouseHandlers or {};state.mouseGeneration=state.mouseGeneration or {}
 for _,event in ipairs({"OnMouseUp","OnMouseDown"}) do
  if force==event or not state.mouseGeneration[event] or edit:GetScript(event)~=state.mouseHandlers[event] then
   local generation=(state.mouseGeneration[event] or 0)+1;state.mouseGeneration[event]=generation
   local callback=event=="OnMouseUp" and self.InlineMouseUp or self.InlineMouseDown
   state.repairingMouse=true
   local ok,why=pcall(edit.HookScript,edit,event,function(owner,button)
    -- Clients/add-ons that retain old posthooks still execute our action once.
    if state.mouseGeneration[event]==generation then callback(CS,owner,button) end
   end)
   state.repairingMouse=nil;if not ok then error(why) end
   state.mouseHandlers[event]=edit:GetScript(event)
  end
 end
 if state.native and self.frameDB.nativeInputMode and self:CanInlineWriting(edit,true) and edit.EnableMouse and edit.IsMouseEnabled and not edit:IsMouseEnabled() then edit:EnableMouse(true) end
end
function CS:AttachInlineEditor(edit,native)
 if not edit then return end
 if self.inlineEditors[edit] then self:EnsureInlineMouseHandlers(edit);return end
 self.inlineEditors[edit]={native=native,marks={},ranges={},text=""}
 -- Prat's SetAttach replaces/clears both mouse scripts. Observe those changes
 -- and append our observers to the replacement, leaving its handler in place.
 if hooksecurefunc then hooksecurefunc(edit,"SetScript",function(owner,event)
  if event=="OnMouseUp" or event=="OnMouseDown" then CS:EnsureInlineMouseHandlers(owner,event) end
 end) end
 self:EnsureInlineMouseHandlers(edit)
 edit:HookScript("OnTextChanged",function(owner,userInput)
  if native then self:EnsureInlineMouseHandlers(owner);self:NativeSpellingTextChanged(owner,userInput) else self:QueueInlineEditor(owner) end
 end)
 edit:HookScript("OnKeyUp",function(owner) self:RenderInlineMarks(owner) end)
 edit:HookScript("OnSizeChanged",function(owner) self:RenderInlineMarks(owner) end)
 edit:HookScript("OnShow",function(owner) self:EnsureInlineMouseHandlers(owner);if native then self.inlineLastNativeEditor=owner end;self:QueueInlineEditor(owner,true) end)
 edit:HookScript("OnHide",function(owner) self.inlinePending[owner]=nil;if native then self:RestoreNativeSpellingDraft(owner) end;self:HideInlineMarks(self.inlineEditors[owner]);if self.inlineWorker and not next(self.inlinePending) then self.inlineWorker:Hide() end end)
 if native then
  local history=edit.AddHistoryLine
  if type(history)=="function" then edit.AddHistoryLine=function(owner,text,...) return history(owner,CS:CleanNativeSpellingOutput(text),...) end end
  edit:HookScript("OnKeyDown",function(owner,key)
   local state=self.inlineEditors[owner]
   if key=="TAB" then self:RestoreNativeSpellingDraft(owner)
   elseif IsShiftKeyDown and IsShiftKeyDown() or key=="A" and IsControlKeyDown and IsControlKeyDown() then state.selecting=true
   elseif key=="LEFT" or key=="RIGHT" or key=="HOME" or key=="END" then state.selecting=nil;self:QueueInlineEditor(owner,true) end
  end)
  edit:HookScript("OnEditFocusGained",function(owner) self:EnsureInlineMouseHandlers(owner);self.inlineLastNativeEditor=owner;self:QueueInlineEditor(owner,true) end)
 end
 self:QueueInlineEditor(edit,true)
end
function CS:OnWritingDictionaryReady(id)
 if not self.forge or id~=self.forge.writing.language then return end
 for edit in pairs(self.inlineEditors) do self:QueueInlineEditor(edit,true) end
end
function CS:AttachNativeSpellingEditors()
 local function attach(edit) if self:IsNativeSpellingEditor(edit) then self:AttachInlineEditor(edit,true);if self.InstallInputPlusNative then self:InstallInputPlusNative(edit) end end end
 attach(self:GetNativeEditBox());attach(self:GetInlineNativeEditBox());attach(_G.ChatFrameEditBox)
 for i=1,math.min(20,NUM_CHAT_WINDOWS or 10) do attach(_G["ChatFrame"..i.."EditBox"]) end
end
CS:RegisterEvolutionInitializer(function(self)
 self:InstallNativeSpellingOutputs();self:AttachInlineEditor(self.mainWindow and self.mainWindow.input,false);self:AttachNativeSpellingEditors()
 if hooksecurefunc and type(ChatEdit_ActivateChat)=="function" then hooksecurefunc("ChatEdit_ActivateChat",function(edit) if CS:IsNativeSpellingEditor(edit) then CS.inlineLastNativeEditor=edit;CS:AttachInlineEditor(edit,true);if CS.InstallInputPlusNative then CS:InstallInputPlusNative(edit) end end end) end
 if hooksecurefunc and type(ChatEdit_UpdateHeader)=="function" then hooksecurefunc("ChatEdit_UpdateHeader",function(edit) if CS.inlineEditors[edit] then CS:RenderInlineMarks(edit) end end) end
 if hooksecurefunc and type(ChatEdit_OnTextChanged)=="function" then hooksecurefunc("ChatEdit_OnTextChanged",function(edit)
  if CS:IsNativeSpellingEditor(edit) then
   CS:AttachInlineEditor(edit,true);CS:NativeSpellingTextChanged(edit,false)
  end
 end) end
end)
CS:RegisterEvolutionApply(function(self)
 self:AttachNativeSpellingEditors();for edit in pairs(self.inlineEditors) do self:QueueInlineEditor(edit,true) end
end)
function CS:InlineWritingStatus()
 if not self.forge.writing.enabled then return "Writing assistant is off. Enable it above to check draft spelling." end
 if not config().enabled then return "Inline spelling marks are off. Correction level Off still allows manual spelling marks when this switch is enabled." end
 local edit=self:GetInlineNativeEditBox();local prefix
 local custom=not self.frameDB.nativeInputMode
 if custom then edit=self.mainWindow and self.mainWindow.input;prefix=config().custom and "ChatSmithing input: ChatSmithing checks spelling." or "ChatSmithing input: marks are off."
 elseif config().nativeOwner=="off" then prefix="Blizzard input: marks are off."
 elseif config().nativeOwner=="auto" and self:MisspelledOwnsInlineEditor(edit) then prefix="Blizzard input: Misspelled owns checking. Select ChatSmithing in Blizzard inline owner to use CS marks. Use Misspelled dictionary is a separate dictionary-source setting."
 else prefix="Blizzard input: ChatSmithing checks spelling with colored word highlights." end
 local dict=self.lexiconIndexes and self.lexiconIndexes[self.forge.writing.language]
 if dict and dict.state=="failed" then return prefix.." Dictionary indexing stopped: "..tostring(dict.error)..". Retry selected dictionary on Dictionaries." end
 if self.lexiconResources and self.lexiconResources[self.forge.writing.language] and (not dict or not dict.ready) then return prefix.." Dictionary is still indexing; marks appear when it is ready." end
 local state=edit and self.inlineEditors[edit]
 if state and state.error then return prefix.." Inline spelling paused: "..state.error..". Use Retry inline spelling below." end
 if state and state.nativeNotice then return prefix.." "..state.nativeNotice end
 if edit and edit:IsShown() and (edit:GetText() or "")~="" then
  if state and state.text==self:GetInlineDraft(edit) then return prefix.." Last check: "..#state.ranges.." unknown words, "..(state.rendered or 0)..(custom and " visible marks." or " visible highlighted words.").." Correction level Off keeps suggestions manual." end
  return prefix.." Spelling checks automatically as you type and after a short pause."
 end
 return prefix.." Type an unsent draft and right-click a marked word. Correction level Off keeps suggestions manual."
end
function CS:CheckInlineWritingNow()
 self:AttachNativeSpellingEditors();self:AttachInlineEditor(self.mainWindow and self.mainWindow.input,false)
 for edit,state in pairs(self.inlineEditors) do
  if not state.error then local ok,why=pcall(self.RefreshInlineEditor,self,edit);if not ok then state.error=tostring(why);self:HideInlineMarks(state) end end
 end
 return self:InlineWritingStatus()
end
CS:RegisterEvolutionRows(function(self,page)
 if page~="writing" then return {} end
 local rows={self:EvolutionRow("Inline spelling marks","toggle","evolution.inlineWriting.enabled","Inline spelling","Blizzard input colors misspelled words. ChatSmithing input uses its existing marks. Right-click for suggestions, session Ignore or Add to dictionary. Native display colors are removed automatically before sending and saving history. No check button is needed."),self:EvolutionRow("Mark ChatSmithing drafts","toggle","evolution.inlineWriting.custom","Inline spelling","Enable marks in the custom editor."),self:EvolutionRow("Spelling color","color","evolution.inlineWriting.color","Inline spelling","Color of native word highlights and custom-input marks.")}
 local owner=self:EvolutionRow("Blizzard inline owner","select","evolution.inlineWriting.nativeOwner","Inline spelling","Automatic yields only when Misspelled owns this input. ChatSmithing explicitly enables CS marks; it does not disable Misspelled. Use Misspelled dictionary only chooses an extra dictionary source.");owner.values={{label="Automatic",value="auto"},{label="ChatSmithing",value="chatsmithing"},{label="Off",value="off"}};rows[#rows+1]=owner
 rows[#rows+1]={label="Inline spelling status",kind="info",section="Inline spelling",desc=self:InlineWritingStatus()}
 rows[#rows+1]={label="Check inline spelling now",kind="action",section="Inline spelling",run=function() CS:CheckInlineWritingNow();CS:BuildForgePage() end}
 rows[#rows+1]={label="Retry inline spelling",kind="action",section="Inline spelling",run=function() for edit,state in pairs(CS.inlineEditors) do state.error=nil;CS:QueueInlineEditor(edit,true) end end}
 rows[#rows+1]={label="Clear session ignored words",kind="action",section="Inline spelling",run=function() CS.inlineIgnored={};for edit in pairs(CS.inlineEditors) do CS:QueueInlineEditor(edit,true) end end}
 return rows
end)
-- Keep the feature switch and ownership/status beside the master writing switch.
-- Other inline appearance/maintenance options retain their existing section.
local descriptors=CS.GetConfigDescriptors
function CS:GetConfigDescriptors(...)
 local all=descriptors(self,...);local lifted={};local order={"Inline spelling marks","Blizzard inline owner","Inline spelling status","Check inline spelling now"};local wanted={}
 for _,label in ipairs(order) do wanted[label]=true end
 local out={}
 for _,d in ipairs(all) do if d.page=="writing" and wanted[d.label] then lifted[d.label]=d end end
 for _,d in ipairs(all) do
  if not (d.page=="writing" and wanted[d.label]) then
   out[#out+1]=d
   if d.page=="writing" and d.path=="writing.enabled" then for _,label in ipairs(order) do local item=lifted[label];if item then item.section=d.section;out[#out+1]=item;lifted[label]=nil end end end
  end
 end
 for _,label in ipairs(order) do if lifted[label] then out[#out+1]=lifted[label] end end
 return out
end
CS:RegisterEvolutionCommand("spelling",function(self,args)
 if args=="check" then self:Print(self:CheckInlineWritingNow()) else self:Print(self:InlineWritingStatus()) end
end,"/cs spelling status|check: show checker status; check refreshes display without sending")
end)
