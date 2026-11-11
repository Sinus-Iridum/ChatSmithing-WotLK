-- Independent CS history and native controls; saved memory fields retain their paths.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolution("memory",{ageHours=0,replayLoginSpam=false,sentLimit=0,nativeHistory=0,tabHistory={},buttons=false,buttonSide="left",buttonPlacement="outside",buttonAlpha=1,buttonFrame=true,reminder=true,arrows=true,menu=true,channel=true,voice=true,minimize=true,tabFade="native",tabAlpha=1,copyButtons=false,copySide="right",copyX=0,copyY=0,copyAlpha=1,copyActiveAlpha=1},function(c)
 if not CS:EvolutionNumber(c.ageHours,0,8760) or not CS:EvolutionNumber(c.sentLimit,0,500) or not CS:EvolutionNumber(c.nativeHistory,0,500) or not CS:EvolutionNumber(c.buttonAlpha,0,1) or not CS:EvolutionNumber(c.copyAlpha,0,1) or not CS:EvolutionNumber(c.tabAlpha,0,1) or not CS:EvolutionNumber(c.copyX,-1000,1000) or not CS:EvolutionNumber(c.copyY,-1000,1000) or not CS:EvolutionChoice(c.buttonSide,{"left","right"}) or not CS:EvolutionChoice(c.copySide,{"left","right"}) or not CS:EvolutionChoice(c.tabFade,{"native","always","hidden"}) then return nil,"Invalid native memory/history policy" end
 if not CS:EvolutionChoice(c.buttonPlacement,{"inside","outside"}) or not CS:EvolutionNumber(c.copyActiveAlpha,0,1) or c.sentLimit%1~=0 or c.nativeHistory%1~=0 then return nil,"Invalid native control policy" end
 for id,p in pairs(c.tabHistory) do if type(id)~="string" or type(p)~="table" or type(p.enabled)~="boolean" or not CS:EvolutionNumber(p.limit,1,5000) or p.limit%1~=0 or not CS:EvolutionNumber(p.hours,0,8760) then return nil,"Invalid tab history policy" end end;return true
end)
CS:RegisterEvolutionLoader("NativeMemory",function()
local function epoch() return time and time() or 0 end
local create=CS.CreateMessageRecord
function CS:CreateMessageRecord(text,meta) local record=create(self,text,meta);record.evolutionAt=meta and meta.evolutionAt or epoch();if self.forge and self.ForgeTimestamp then local stamp=self:ForgeTimestamp();if stamp and stamp~="" and tostring(text):sub(1,#stamp)==stamp then record.evolutionTimestamp=stamp end end;return record end
function CS:PruneEvolutionHistory(id,trimShared)
 local c=self:GetEvolution("memory");local p=c.tabHistory[id];local hours=p and p.enabled and p.hours or c.ageHours;local limit=p and p.enabled and p.limit or trimShared and self.frameDB.maxLines;local list=self.messages[id] or {};local cutoff=hours>0 and epoch()-hours*3600 or nil
 if cutoff then for i=#list,1,-1 do local r=list[i];if type(r)=="table" and r.evolutionAt and r.evolutionAt<cutoff then table.remove(list,i) end end end
 while limit and #list>limit do table.remove(list,1) end
end
local add=CS.AddLine
function CS:AddLine(id,record,...)
 local c=self.forge and self:GetEvolution("memory");local p=c and c.tabHistory[id];local previous=self.frameDB and self.frameDB.maxLines;if p and p.enabled then self.frameDB.maxLines=math.max(previous or 700,p.limit) end
 local ok,result=pcall(add,self,id,record,...);if self.frameDB then self.frameDB.maxLines=previous end;if not ok then error(result) end;if c then self:PruneEvolutionHistory(id,true) end;return result
end
local save=CS.SaveSessionData
function CS:SaveSessionData(...)
 if self.forge then for id in pairs(self.messages or {}) do self:PruneEvolutionHistory(id) end end
 local result=save(self,...);if not self.forge then return result end
 local saved=ChatSmithingDB.savedChat and ChatSmithingDB.savedChat[self:GetCharacterKey()];if not saved then return result end
 local lookup={};for _,list in pairs(self.messages or {}) do for _,r in ipairs(list) do if type(r)=="table" then local k=tostring(r.event).."\001"..tostring(r.author).."\001"..tostring(r.text);local old=lookup[k];if not old or (r.evolutionAt or 0)>(old or 0) then lookup[k]=r.evolutionAt or epoch() end end end end
 for _,r in ipairs(saved) do r.evolutionAt=lookup[tostring(r.event).."\001"..tostring(r.author).."\001"..tostring(r.text)] or epoch();if self.EvolutionTimestampPrefix then r.evolutionTimestamp=self:EvolutionTimestampPrefix(r.text) end end;return result
end
local restore=CS.RestoreSessionData
function CS:RestoreSessionData(...)
 if not self.forge then return restore(self,...) end;local c=self:GetEvolution("memory");local key=self:GetCharacterKey();local original=ChatSmithingDB.savedChat and ChatSmithingDB.savedChat[key];if type(original)~="table" then return restore(self,...) end
 local filtered={};local cutoff=c.ageHours>0 and epoch()-c.ageHours*3600 or nil
 for _,r in ipairs(original) do local spam=c.replayLoginSpam and (r.event=="CHAT_MSG_CHANNEL_NOTICE" or r.event=="CHAT_MSG_CHANNEL_JOIN" or r.event=="CHAT_MSG_CHANNEL_LEAVE" or r.author=="Guild notice");if not spam and (not cutoff or not r.evolutionAt or r.evolutionAt>=cutoff) then filtered[#filtered+1]=r end end
 ChatSmithingDB.savedChat[key]=filtered;local ok,result=pcall(restore,self,...);ChatSmithingDB.savedChat[key]=original;if not ok then error(result) end
 -- The baseline serializer deliberately whitelists fields; attach persisted epoch to restored records.
 local index={};for _,r in ipairs(filtered) do index[tostring(r.text)]=r.evolutionAt end;for id,list in pairs(self.messages or {}) do for _,r in ipairs(list) do if type(r)=="table" and r.restored then r.evolutionAt=index[tostring(r.text)] or epoch() end end;self:PruneEvolutionHistory(id) end;return result
end
local sent=CS.RememberSentInput
function CS:RememberSentInput(text,source)
 local limit=self.forge and self:GetEvolution("memory").sentLimit or 0;if limit==0 then return sent(self,text,source) end
 if not self.frameDB or self.frameDB.sentHistoryEnabled==false then return end;text=F.Trim(text);if text=="" then return end
 self.sentHistory=self.sentHistory or {};local now=GetTime and GetTime() or 0;local last=self.sentHistory[#self.sentHistory];if last and last.text==text and now-(last.time or 0)<.75 then return end
 self.sentHistory[#self.sentHistory+1]={text=text,time=now,source=source or "cs"};while #self.sentHistory>limit do table.remove(self.sentHistory,1) end
end
CS:RegisterEvolutionApply(function(self) for id in pairs(self.messages or {}) do self:PruneEvolutionHistory(id) end end)
CS:RegisterEvolutionRows(function(self,page)
 local rows={};local c=self:GetEvolution("memory");local function field(label,kind,t,k,section,lo,hi,values) local d={kind=kind,label=label,target=t,key=k,section=section,min=lo,max=hi,values=values,desc="Optional; zero retains the existing policy where indicated.",get=function() return t[k] end,set=function(_,v) t[k]=v end};rows[#rows+1]=d;return d end
 if page=="history" then field("Scrollback expiry hours (0 keeps all ages)","number",c,"ageHours","Scrollback retention",0,8760);field("Remove login notices only during replay","toggle",c,"replayLoginSpam","Scrollback retention").desc="Skips saved channel join/leave/notice and delayed guild notices on restore; live messages keep normal routing.";field("Sent history limit (0 inherits)","number",c,"sentLimit","Sent input",0,500)
 elseif page=="tabs" then local id=self.forgeSelection.tabs or self.frameDB.activeTab;if self.db.tabs[id] then c.tabHistory[id]=c.tabHistory[id] or {enabled=false,limit=self.frameDB.maxLines,hours=0};local p=c.tabHistory[id];field("Independent retained history for this tab","toggle",p,"enabled","Tab history");field("Retained tab messages","number",p,"limit","Tab history",1,5000);field("Retained tab expiry hours","number",p,"hours","Tab history",0,8760) end

 end;return rows
end)
end)

CS:RegisterEvolutionLoader("NativeControls",function()
local function epoch() return time and time() or 0 end
local cvars={"chatStyle","conversationMode","whisperMode","wholeChatWindowClickable","showTimestamps","guildMemberNotify","showToastOnline","showToastOffline","showToastBroadcast","showToastFriendRequest"}
function CS:GetNativeMemoryStore()
 ChatSmithingDB.nativeMemory=ChatSmithingDB.nativeMemory or {};local k=self:GetCharacterKey();ChatSmithingDB.nativeMemory[k]=ChatSmithingDB.nativeMemory[k] or {slots={}};return ChatSmithingDB.nativeMemory[k]
end
function CS:CaptureNativeMemory()
 local snapshot={frames={},colors={},cvars={},memberships={},at=epoch()}
 if GetChannelList then local channels={GetChannelList()};for i=1,#channels,2 do if type(channels[i+1])=="string" then snapshot.memberships[#snapshot.memberships+1]=channels[i+1] end end end
 for i=1,(NUM_CHAT_WINDOWS or 10) do local frame=_G["ChatFrame"..i];if frame then
  local name,size,r,g,b,a,shown,locked,docked,uninteractable;if GetChatWindowInfo then name,size,r,g,b,a,shown,locked,docked,uninteractable=GetChatWindowInfo(i) end
  local point,_,relative,x,y=frame:GetPoint(1);local font,fontSize,flags=frame:GetFont();local groups=GetChatWindowMessages and {GetChatWindowMessages(i)} or F.Copy(frame.messageTypeList or {});local channels=GetChatWindowChannels and {GetChatWindowChannels(i)} or F.Copy(frame.channelList or {})
  snapshot.frames[i]={name=name or ("Chat "..i),size=size or fontSize,font=font,flags=flags,point=point or "BOTTOMLEFT",relative=relative or "BOTTOMLEFT",x=x or 0,y=y or 0,width=frame:GetWidth(),height=frame:GetHeight(),scale=frame:GetScale(),r=r,g=g,b=b,a=a,shown=shown,locked=locked,docked=docked,uninteractable=uninteractable,groups=groups,channels=channels,buttonSide=FCF_GetButtonSide and FCF_GetButtonSide(frame)}
 end end
 for name,v in pairs(ChatTypeInfo or {}) do if type(v)=="table" and v.r and v.g and v.b then snapshot.colors[name]={r=v.r,g=v.g,b=v.b} end end
 if GetCVar then for _,name in ipairs(cvars) do local ok,v=pcall(GetCVar,name);if ok and v~=nil then snapshot.cvars[name]=tostring(v) end end end
 return snapshot
end
function CS:SaveNativeMemory(name)
 name=F.Trim(name);if name=="" then name="Saved" end;if #name>80 or name:find("[|%c]") then return nil,"Use a short snapshot name" end
 local store=self:GetNativeMemoryStore();local count=0;for _ in pairs(store.slots) do count=count+1 end;if count>=10 and not store.slots[name] then return nil,"Maximum ten native snapshots" end
 store.slots[name]=self:CaptureNativeMemory();self.evolutionMemorySelection=name;return true
end
function CS:PreviewNativeMemory(name,recovery)
 local store=self:GetNativeMemoryStore();local snapshot=recovery and store.recovery or store.slots[name];if not snapshot then return nil,"Capture a native snapshot first" end
 local lines={"Native window memory: "..tostring(name or "recovery"),"Restore changes native layout, routing, channel membership and chat colors/CVars only after the explicit Restore action."}
 for i,f in pairs(snapshot.frames) do lines[#lines+1]="ChatFrame"..i.." / "..f.name.." / "..math.floor(f.width).." x "..math.floor(f.height).." / "..#f.groups.." groups / "..#f.channels.." channels" end
 if self.frameDB.nativeInputMode then lines[#lines+1]="ChatSmithing owns the docked native input; its input position remains under Input settings." end
 self.evolutionMemoryPreview={name=name,recovery=recovery,snapshot=F.Copy(snapshot)};return table.concat(lines,"\n")
end
function CS:RestoreNativeMemory(preview)
 if preview~=self.evolutionMemoryPreview or type(preview)~="table" or type(preview.snapshot)~="table" then return nil,"Preview this snapshot first" end
 if InCombatLockdown and InCombatLockdown() then return nil,"Restore native chat after combat" end
 local store=self:GetNativeMemoryStore();local current=self:CaptureNativeMemory();local snapshot=preview.snapshot;store.recovery=current
 local errors={};local function call(fn,...) if fn then local ok,err=pcall(fn,...);if not ok then errors[#errors+1]=tostring(err) end end end
 if snapshot.memberships and GetChannelList then local desired={};for _,channel in ipairs(snapshot.memberships) do desired[F.Lower(channel)]=true end;local currentChannels={GetChannelList()};local joined={};for i=1,#currentChannels,2 do local channel=currentChannels[i+1];if type(channel)=="string" then joined[F.Lower(channel)]=true;if not desired[F.Lower(channel)] then call(LeaveChannelByName,channel) end end end;for _,channel in ipairs(snapshot.memberships) do if not joined[F.Lower(channel)] then call(JoinPermanentChannel,channel,nil,1,1) end end end
 for i,f in pairs(snapshot.frames) do local frame=_G["ChatFrame"..i];if frame then
  call(SetChatWindowName,i,f.name);call(SetChatWindowSize,i,f.size);call(SetChatWindowColor,i,f.r,f.g,f.b);call(SetChatWindowAlpha,i,f.a);call(SetChatWindowLocked,i,f.locked);call(SetChatWindowUninteractable,i,f.uninteractable)
  frame:ClearAllPoints();frame:SetPoint(f.point,UIParent,f.relative,f.x,f.y);frame:SetWidth(f.width);frame:SetHeight(f.height);frame:SetScale(f.scale or 1);if f.font then frame:SetFont(f.font,f.size,f.flags) end
  call(SetChatWindowSavedPosition,i,f.point,f.x,f.y);call(SetChatWindowSavedDimensions,i,f.width,f.height)
  call(ChatFrame_RemoveAllMessageGroups,frame);for _,group in ipairs(f.groups) do call(ChatFrame_AddMessageGroup,frame,group) end
  call(ChatFrame_RemoveAllChannels,frame);for _,channel in ipairs(f.channels) do call(ChatFrame_AddChannel,frame,channel) end
  -- Membership changes occur only here, after preview and explicit restore.
  if not snapshot.memberships and JoinPermanentChannel then for _,channel in ipairs(f.channels) do call(JoinPermanentChannel,channel,nil,i,1) end end
  if f.docked and f.docked~=0 and FCF_DockFrame then call(FCF_DockFrame,frame,f.docked) elseif FCF_UnDockFrame then call(FCF_UnDockFrame,frame) end
  if f.shown==true or f.shown==1 then frame:Show() else frame:Hide() end;call(SetChatWindowShown,i,f.shown)
  if f.buttonSide then call(FCF_SetButtonSide,frame,f.buttonSide,true) end
 end end
 for name,color in pairs(snapshot.colors) do call(ChangeChatColor,name,color.r,color.g,color.b);local info=ChatTypeInfo and ChatTypeInfo[name];if info then info.r,info.g,info.b=color.r,color.g,color.b end end
 for name,value in pairs(snapshot.cvars) do call(SetCVar,name,value) end
 self.evolutionMemoryPreview=nil;if #errors>0 then return nil,"Native restore completed with "..#errors.." unavailable operations; recovery snapshot retained" end;return true
end
local function setvisible(frame,show) if show then frame:Show() else frame:Hide() end end
function CS:ApplyEvolutionNativeControls()
 local c=self:GetEvolution("memory");self.evolutionNativeOriginal=self.evolutionNativeOriginal or {};local original=self.evolutionNativeOriginal
 local function style(frame,visible,alpha)
  if not frame then return end;local old=original[frame];if not old then old={shown=frame:IsShown(),alpha=frame:GetAlpha()};original[frame]=old end
  frame._csEvolutionControl={visible=visible,alpha=alpha}
  if frame.HookScript and not frame._csEvolutionControlHooked then frame._csEvolutionControlHooked=true;frame:HookScript("OnShow",function(owner) local p=owner._csEvolutionControl;if p and not p.visible then owner:Hide() end end);if hooksecurefunc then hooksecurefunc(frame,"SetAlpha",function(owner,value) local p=owner._csEvolutionControl;if p and value~=p.alpha and not owner._csEvolutionAlphaBusy then owner._csEvolutionAlphaBusy=true;owner:SetAlpha(p.alpha);owner._csEvolutionAlphaBusy=nil end end) end end
  setvisible(frame,visible);frame:SetAlpha(alpha)
 end
 for i=1,(NUM_CHAT_WINDOWS or 10) do local f=_G["ChatFrame"..i];if f then
  if c.buttons then
   if not original[f] then original[f]={side=FCF_GetButtonSide and FCF_GetButtonSide(f)} end;if FCF_SetButtonSide then FCF_SetButtonSide(f,c.buttonSide,true) end
   local bf=f.buttonFrame or _G["ChatFrame"..i.."ButtonFrame"]
   if bf and c.buttonPlacement=="inside" then bf:ClearAllPoints();local side=c.buttonSide=="right";bf:SetPoint(side and "TOPRIGHT" or "TOPLEFT",f,side and "TOPRIGHT" or "TOPLEFT",0,0);bf:SetPoint(side and "BOTTOMRIGHT" or "BOTTOMLEFT",f,side and "BOTTOMRIGHT" or "BOTTOMLEFT",0,0) end
   for _,part in ipairs({{"UpButton","upButton",c.arrows},{"DownButton","downButton",c.arrows},{"BottomButton","bottomButton",c.arrows}}) do style(_G["ChatFrame"..i.."ButtonFrame"..part[1]] or bf and bf[part[2]],part[3],c.buttonAlpha) end
   style(bf,c.buttonFrame,c.buttonAlpha);style(_G["ChatFrame"..i.."MinimizeButton"] or f.minimizeButton,c.minimize,c.buttonAlpha)
   local flash=_G["ChatFrame"..i.."ButtonFrameBottomButtonFlash"] or bf and bf.bottomButton and bf.bottomButton.flash;if flash and not c.reminder then style(flash,false,c.buttonAlpha) elseif flash and original[flash] then flash._csEvolutionControl=nil;setvisible(flash,original[flash].shown);flash:SetAlpha(original[flash].alpha);original[flash]=nil end
  end
  local tab=_G["ChatFrame"..i.."Tab"];if tab and c.tabFade~="native" then style(tab,c.tabFade~="hidden",c.tabAlpha) end
  local edit=_G["ChatFrame"..i.."EditBox"];if c.nativeHistory>0 and edit and edit.SetHistoryLines then if not original[edit] then original[edit]={history=edit.GetHistoryLines and edit:GetHistoryLines() or 32} end;edit:SetHistoryLines(c.nativeHistory) end
  if c.copyButtons then self.evolutionNativeCopies=self.evolutionNativeCopies or {};local b=self.evolutionNativeCopies[i];if not b then b=self:CreateButton(f,"Copy",42,18);self.evolutionNativeCopies[i]=b;local frame=f;b:SetScript("OnEnter",function(owner) owner:SetAlpha(CS:GetEvolution("memory").copyActiveAlpha) end);b:SetScript("OnLeave",function(owner) owner:SetAlpha(CS:GetEvolution("memory").copyAlpha) end);b:SetScript("OnClick",function() local lines={};if frame.GetNumMessages and frame.GetMessageInfo then for j=1,frame:GetNumMessages() do local text=frame:GetMessageInfo(j);if text then local copied=F.Plain(text);if CS.StripEvolutionTimestamp and CS:GetEvolution("formatting").copyTimestamps==false then copied=F.Plain(CS:StripEvolutionTimestamp(text)) end;lines[#lines+1]=copied end end end;CS:ShowForgeText("Copy Blizzard chat",table.concat(lines,"\n"),true) end) end;b:ClearAllPoints();b:SetPoint(c.copySide=="left" and "TOPLEFT" or "TOPRIGHT",f,c.copySide=="left" and "TOPLEFT" or "TOPRIGHT",c.copyX,c.copyY);b:SetAlpha(c.copyAlpha);b:Show() elseif self.evolutionNativeCopies and self.evolutionNativeCopies[i] then self.evolutionNativeCopies[i]:Hide() end
 end end
 if c.buttons then style(_G.ChatFrameMenuButton,c.menu,c.buttonAlpha);style(_G.ChatFrameChannelButton,c.channel,c.buttonAlpha);style(_G.ChatFrameToggleVoiceDeafenButton,c.voice,c.buttonAlpha);style(_G.ChatFrameToggleVoiceMuteButton,c.voice,c.buttonAlpha) end
 -- Restore only properties ChatSmithing changed when each optional policy is disabled.
 for frame,old in pairs(original) do
  if old.side and not c.buttons then if FCF_SetButtonSide then FCF_SetButtonSide(frame,old.side,true) end;original[frame]=nil
  elseif old.history and c.nativeHistory==0 then frame:SetHistoryLines(old.history);original[frame]=nil
  elseif old.shown~=nil then local isTab=frame.GetName and tostring(frame:GetName() or ""):match("Tab$");if isTab and c.tabFade=="native" or not isTab and not c.buttons then frame._csEvolutionControl=nil;setvisible(frame,old.shown);frame:SetAlpha(old.alpha);original[frame]=nil end end
 end
end
CS:RegisterEvolutionApply(function(self) self:ApplyEvolutionNativeControls() end)
CS:RegisterEvolutionCommand("nativememory",function(self,args)
 local action,name=args:match("^(%S+)%s*(.-)$");name=name~="" and name or self.evolutionMemorySelection or "Saved"
 if action=="capture" then return self:SaveNativeMemory(name) elseif action=="preview" or action=="recovery" then local text,err=self:PreviewNativeMemory(name,action=="recovery");if text then self:ShowForgeText("Native memory preview",text,true) end;return text~=nil,err elseif action=="restore" then return self:RestoreNativeMemory(self.evolutionMemoryPreview) elseif action=="delete" then self:GetNativeMemoryStore().slots[name]=nil;return true end
 self:Print("/cs nativememory capture|preview|restore|recovery|delete [name]")
end,"nativememory capture|preview|restore|recovery|delete [name]")
CS:RegisterEvolutionRows(function(self,page)
 local rows={};local c=self:GetEvolution("memory");local function field(label,kind,t,k,section,lo,hi,values) local d={kind=kind,label=label,target=t,key=k,section=section,min=lo,max=hi,values=values,desc="Optional; zero retains the existing policy where indicated.",get=function() return t[k] end,set=function(_,v) t[k]=v end};rows[#rows+1]=d;return d end
 if page=="history" then field("Native command history (0 inherits)","number",c,"nativeHistory","Native command history",0,500) elseif page=="profiles" then local store=self:GetNativeMemoryStore();self.evolutionMemorySelection=self.evolutionMemorySelection or "Saved";rows[#rows+1]={kind="text",label="Native snapshot name",section="Native window memory",get=function() return self.evolutionMemorySelection end,set=function(_,v) self.evolutionMemorySelection=v end,desc="Native snapshots are separate character data, outside CS profiles. Imports never restore them."};local slots={};for _,name in ipairs(F.Keys(store.slots)) do slots[#slots+1]={label=name,value=name} end;rows[#rows+1]={kind="select",label="Saved native snapshot",section="Native window memory",values=slots,get=function() return self.evolutionMemorySelection end,set=function(_,v) self.evolutionMemorySelection=v end,noApply=true,desc="Choose a captured snapshot, then preview it."}
  for _,spec in ipairs({{"Capture native windows","capture"},{"Preview native restore","preview"},{"Restore previewed native windows","restore"},{"Preview recovery before last restore","recovery"},{"Delete selected native snapshot","delete"}}) do local command=spec[2];rows[#rows+1]={kind="action",label=spec[1],section="Native window memory",desc="Restore is explicit and unavailable during combat. Before restore, the current native state is saved for recovery.",run=function() local ok,err=self:HandleSlash("nativememory "..command.." "..self.evolutionMemorySelection);if err then self:ForgeStatus(err,false) end end} end
 elseif page=="blizzard" then field("Customize native chat buttons","toggle",c,"buttons","Native chat controls");local function choices(t) local a={};for _,s in ipairs(t) do a[#a+1]={label=s,value=s} end;return a end
  field("Native button side","select",c,"buttonSide","Native chat controls",nil,nil,choices({"left","right"}));field("Native button opacity","number",c,"buttonAlpha","Native chat controls",0,1).fractional=true
  for _,s in ipairs({{"Native scroll arrows","arrows"},{"Native chat menu button","menu"},{"Native channel button","channel"},{"Native voice buttons where present","voice"},{"Native minimize buttons","minimize"}}) do field(s[1],"toggle",c,s[2],"Native chat controls") end
  field("Native tab fading","select",c,"tabFade","Native tabs",nil,nil,choices({"native","always","hidden"}));field("Native tab opacity","number",c,"tabAlpha","Native tabs",0,1).fractional=true;field("Add native copy buttons","toggle",c,"copyButtons","Native copying");field("Native copy side","select",c,"copySide","Native copying",nil,nil,choices({"left","right"}));field("Native copy horizontal offset","number",c,"copyX","Native copying",-1000,1000);field("Native copy vertical offset","number",c,"copyY","Native copying",-1000,1000);field("Native copy opacity","number",c,"copyAlpha","Native copying",0,1).fractional=true;field("Native copy hover opacity","number",c,"copyActiveAlpha","Native copying",0,1).fractional=true;field("Native button placement","select",c,"buttonPlacement","Native chat controls",nil,nil,choices({"inside","outside"}));field("Native button frame","toggle",c,"buttonFrame","Native chat controls");field("Native unread reminder","toggle",c,"reminder","Native chat controls")
 end;return rows
end)
end)
