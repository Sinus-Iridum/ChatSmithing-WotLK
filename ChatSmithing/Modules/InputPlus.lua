-- Custom editor and explicit native draft assistance. Native Enter remains Blizzard-owned.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionLoader("InputPlus",function()
local defaults={multiline=true,maxLines=6,attachment="bottom",freeX=0,freeY=0,font="",fontSize=14,outline="",background="Interface\\Tooltips\\UI-Tooltip-Background",border="Interface\\Tooltips\\UI-Tooltip-Border",fill="07121e",borderColor="315477",alpha=.95,inset=6,edgeSize=12,tile=false,tileSize=16,altArrows="history",aliasNoOverwrite=true,inlineAliases=false,mentionCompletion=false,mentionCopies=false,mentionLimit=3,nativeAssist=false,nativeWhileTyping=false,nativeWriting=true,nativeWritingDelay=.35}
CS:RegisterEvolution("editor",defaults,function(o)
 for _,k in ipairs({"multiline","tile","aliasNoOverwrite","inlineAliases","mentionCompletion","mentionCopies","nativeAssist","nativeWhileTyping","nativeWriting"}) do if type(o[k])~="boolean" then return nil,"Invalid editor switch: "..k end end
 if not CS:EvolutionNumber(o.nativeWritingDelay,.2,2) then return nil,"Invalid native writing delay" end
 for k,r in pairs({maxLines={1,16},freeX={-2000,2000},freeY={-2000,2000},fontSize={4,100},alpha={0,1},inset={0,30},edgeSize={1,40},tileSize={1,128},mentionLimit={1,3}}) do if not CS:EvolutionNumber(o[k],r[1],r[2]) then return nil,"Invalid editor value: "..k end end
 if not CS:EvolutionChoice(o.attachment,{"bottom","top","free"}) or not CS:EvolutionChoice(o.altArrows,{"history","cursor","plainhistory"}) or not CS:EvolutionChoice(o.outline,{"","OUTLINE","THICKOUTLINE"}) then return nil,"Invalid editor policy" end
 for _,k in ipairs({"font","background","border"}) do if type(o[k])~="string" or #o[k]>512 or o[k]:find("[%c|]") then return nil,"Invalid editor media" end end
 for _,k in ipairs({"fill","borderColor"}) do if type(o[k])~="string" or not o[k]:match("^%x%x%x%x%x%x$") then return nil,"Invalid editor color" end end
 return true
end)
local function cfg() return CS:GetEvolution("editor") end
local builtins={s=true,say=true,y=true,yell=true,p=true,party=true,g=true,guild=true,o=true,officer=true,ra=true,raid=true,bg=true,rw=true,w=true,whisper=true,tell=true,e=true,em=true,me=true,tt=true,gr=true,group=true}
function CS:IsOccupiedInputAlias(name)
 name=F.Lower(name or ""):gsub("^/","")
 if builtins[name] or name:match("^%d+$") or self:IsProtectedTargetSlash("/"..name) then return true end
 for key,value in pairs(_G) do if type(key)=="string" and key:match("^SLASH_.+%d+$") and type(value)=="string" and F.Lower(value)=="/"..name then return true end end
 return false
end
function CS:SetInputAlias(name,value)
 name=F.Lower(F.Trim(name)):gsub("^/","");value=F.Trim(value)
 if not name:match("^[%w_%-]+$") or #name>60 or #value>1000 then return nil,"Use alias=command, up to 60 / 1000 characters." end
 if cfg().aliasNoOverwrite and self:IsOccupiedInputAlias(name) then return nil,"That command already belongs to the client or another add-on." end
 if value=="" then self.forge.input.aliases[name]=nil else self.forge.input.aliases[name]=value end
 return true
end
function CS:ExpandForgeInput(text)
 if not self.forge.input.aliasesEnabled then return text end
 local visited={}
 for i=1,6 do
  local command,rest=text:match("^/([^%s]+)%s*(.*)$");command=command and F.Lower(command)
  if not command or cfg().aliasNoOverwrite and self:IsOccupiedInputAlias(command) then return text end
  local alias=self.forge.input.aliases[command];if not alias then return text end
  if visited[command] then return nil,"Alias cycle detected" end;visited[command]=true
  local args={};for word in rest:gmatch("%S+") do args[#args+1]=word end
  text=tostring(alias):gsub("%$%*",function() return rest end):gsub("%$(%d)",function(n) return args[tonumber(n)] or "" end)
  if not tostring(alias):find("$",1,true) and rest~="" then text=text.." "..rest end
  if #text>10000 then return nil,"Alias expansion is too long" end
  if i==6 then return nil,"Alias nesting is too deep" end
 end
 return text
end
local tokenInfo={{"player","Player name"},{"target","Target name"},{"focus","Focus name"},{"level","Player level"},{"class","Player class"},{"race","Player race"},{"realm","Realm name"},{"guild","Guild name"},{"zone","Zone"},{"subzone","Subzone"},{"targetlevel","Target level"},{"targetclass","Target class"},{"health","Player health"},{"maxhealth","Maximum health"},{"mana","Player mana / power"},{"maxmana","Maximum mana / power"},{"targethealth","Target health"},{"time","Local clock"},{"date","Local date"},{"group","Smart group destination"},{"x","Map X percent"},{"y","Map Y percent"}}
for _,e in ipairs({{"healthpercent","Player health percent"},{"healthdeficit","Player missing health"},{"power","Player current power"},{"maxpower","Player maximum power"},{"powerpercent","Player power percent"},{"powerdeficit","Player missing power"},{"powertype","Player power type"},{"targetmaxhealth","Target maximum health"},{"targethealthpercent","Target health percent"},{"targethealthdeficit","Target missing health"},{"targetpower","Target current power"},{"targetmaxpower","Target maximum power"},{"targetpowerpercent","Target power percent"},{"targetpowerdeficit","Target missing power"},{"targetpowertype","Target power type"},{"targettarget","Target's target name"},{"targetrace","Target race / creature family"},{"targetsex","Target sex"},{"targetpronoun","Target pronoun"},{"targetpossessive","Target possessive"},{"targetguild","Target guild"},{"targeticon","Target raid icon"},{"mouseover","Mouseover name"},{"position","Map coordinates"},{"location","Minimap location"},{"random","Random integer 1–100"},{"combo","Combo points"},{"happiness","Pet happiness"},{"avgitemlevel","Average cached equipped item level"}}) do tokenInfo[#tokenInfo+1]=e end
local legacyTokens={thd="targethealthdeficit",thp="targethealthpercent",tpn="targetpronoun",hc="health",pn="player",hm="maxhealth",hd="healthdeficit",hp="healthpercent",mc="power",mm="maxpower",mp="powerpercent",pmd="powerdeficit",ail="avgitemlevel",tn="target",tt="targettarget",tc="targetclass",th="targethealth",tr="targetrace",ts="targetsex",ti="targeticon",tl="targetlevel",tps="targetpossessive",tmd="targetpowerdeficit",tg="targetguild",mn="mouseover",zon="zone",loc="location",pos="position",ypos="y",xpos="x",rnd="random"}
function CS:GetInputAverageItemLevel()
 if GetAverageItemLevel then local ok,value=pcall(GetAverageItemLevel);if ok and tonumber(value) then return tostring(math.floor(value)) end end
 if not GetInventoryItemLink or not GetItemInfo then return "<item API unavailable>" end
 local now=GetTime and GetTime() or 0;if self.inputItemLevelCache and now-self.inputItemLevelCache.time<5 then return self.inputItemLevelCache.value end
 local total,count=0,0
 for _,slot in ipairs({1,2,3,5,6,7,8,9,10,11,12,13,14,15,16,17,18}) do
  local link=GetInventoryItemLink("player",slot)
  if link then local _,_,_,level=GetItemInfo(link);if type(level)~="number" then return "<item data pending>" end;total=total+level;count=count+1 end
 end
 local value=count>0 and tostring(math.floor(total/count)) or "<no equipment>";self.inputItemLevelCache={time=now,value=value};return value
end
function CS:GetSubstitutionTokens()
 local function call(fn,...) if type(fn)~="function" then return "" end;local ok,value=pcall(fn,...);return ok and value~=nil and tostring(value) or "" end
 local x,y;if GetPlayerMapPosition then x,y=GetPlayerMapPosition("player") end
 local t={player=call(UnitName,"player"),target=call(UnitName,"target"),focus=call(UnitName,"focus"),level=call(UnitLevel,"player"),class=call(UnitClass,"player"),race=call(UnitRace,"player"),realm=call(GetRealmName),guild=call(GetGuildInfo,"player"),zone=call(GetRealZoneText),subzone=call(GetSubZoneText),targetlevel=call(UnitLevel,"target"),targetclass=call(UnitClass,"target"),health=call(UnitHealth,"player"),maxhealth=call(UnitHealthMax,"player"),mana=call(UnitPower or UnitMana,"player"),maxmana=call(UnitPowerMax or UnitManaMax,"player"),targethealth=call(UnitHealth,"target"),time=call(date,"%H:%M"),date=call(date,"%Y-%m-%d"),group=self:GetSmartGroupChannel(),x=x and string.format("%.1f",x*100) or "",y=y and string.format("%.1f",y*100) or ""}
 local function percent(value,maximum) value,maximum=tonumber(value),tonumber(maximum);return value and maximum and maximum>0 and tostring(math.floor(100*value/maximum)).."%" or "<unavailable>" end
 local function deficit(value,maximum) value,maximum=tonumber(value),tonumber(maximum);return value and maximum and tostring(math.max(0,maximum-value)) or "<unavailable>" end
 t.power=t.mana;t.maxpower=t.maxmana;t.powerpercent=percent(t.power,t.maxpower);t.powerdeficit=deficit(t.power,t.maxpower);t.healthpercent=percent(t.health,t.maxhealth);t.healthdeficit=deficit(t.health,t.maxhealth)
 local function powerType(unit) if not UnitPowerType then return "<unavailable>" end;local ok,id,label=pcall(UnitPowerType,unit);if not ok then return "<unavailable>" end;return label or ({[0]="MANA",[1]="RAGE",[2]="FOCUS",[3]="ENERGY",[4]="HAPPINESS",[6]="RUNIC_POWER"})[id] or tostring(id or "<unavailable>") end
 t.powertype=powerType("player");t.targetpowertype=powerType("target")
 t.targetmaxhealth=call(UnitHealthMax,"target");t.targethealthpercent=percent(t.targethealth,t.targetmaxhealth);t.targethealthdeficit=deficit(t.targethealth,t.targetmaxhealth);t.targetpower=call(UnitPower or UnitMana,"target");t.targetmaxpower=call(UnitPowerMax or UnitManaMax,"target");t.targetpowerpercent=percent(t.targetpower,t.targetmaxpower);t.targetpowerdeficit=deficit(t.targetpower,t.targetmaxpower)
 local function unitName(unit) return (not UnitExists or UnitExists(unit)) and (call(UnitName,unit)~="" and call(UnitName,unit) or "<notarget>") or "<notarget>" end
 t.targettarget=unitName("targettarget");t.mouseover=unitName("mouseover")
 t.targetrace=call(UnitRace,"target");if UnitIsPlayer and not UnitIsPlayer("target") then t.targetrace=call(UnitCreatureFamily,"target");if t.targetrace=="" then t.targetrace=call(UnitCreatureType,"target") end end
 local sex=tonumber(call(UnitSex,"target"));t.targetsex=sex==2 and (MALE or "male") or sex==3 and (FEMALE or "female") or "unknown";t.targetpronoun=sex==2 and "him" or sex==3 and "her" or "it";t.targetpossessive=sex==2 and "his" or sex==3 and "hers" or "its"
 t.targetguild=call(GetGuildInfo,"target");if t.targetguild=="" then t.targetguild="<noguild>" end;local icon=tonumber(call(GetRaidTargetIndex,"target"));t.targeticon=icon and ("{rt"..icon.."}") or ""
 if UnitExists and not UnitExists("target") then t.target="<notarget>";for _,key in ipairs({"targetlevel","targetclass","targethealth","targetmaxhealth","targethealthpercent","targethealthdeficit","targetpower","targetmaxpower","targetpowerpercent","targetpowerdeficit","targetpowertype","targetrace","targetsex","targetpronoun","targetpossessive","targetguild","targeticon"}) do t[key]="<notarget>" end end
 t.position=x and y and string.format("(%d,%d)",math.floor(x*100+.5),math.floor(y*100+.5)) or "<map position unavailable>";t.location=call(GetMinimapZoneText);if t.location=="" then t.location=t.subzone end
 t.random=tostring(math.random(1,100));t.combo=call(GetComboPoints,"player","target");if t.combo=="" then t.combo="<unavailable>" end;local happiness=tonumber(call(GetPetHappiness));t.happiness=happiness and (({[1]="unhappy",[2]="content",[3]="happy"})[happiness] or tostring(happiness)) or "<no pet happiness>"
 -- Item information is requested lazily: ordinary substitutions never query equipment.
 setmetatable(t,{__index=function(values,key) if key=="avgitemlevel" then local value=CS:GetInputAverageItemLevel();rawset(values,key,value);return value end end})
 return t
end
function CS:ExpandSubstitutions(text)
 if not self.forge.input.substitutions then return text end
 local t=self:GetSubstitutionTokens()
 return F.MapPlain(text,function(run) return run:gsub("%S+",function(part)
  if part:find("://",1,true) or part:find("www.",1,true) then return part end
  return part:gsub("%${([%a][%w_]*)}",function(k) return self.forge.input.replacements[k] or t[k] or ("${"..k.."}") end):gsub("%$([%a][%w_]*)",function(k) return self.forge.input.replacements[k] or t[k] or ("$"..k) end):gsub("%%([%a]+)",function(k)
   local custom=self.forge.input.replacements["%"..k];if custom then return custom end;local named=legacyTokens[k];if not named then return "%"..k end
   local value=self.forge.input.replacements[named] or t[named];if k=="hp" then value=value:gsub("%%$","") elseif (k=="xpos" or k=="ypos") and tonumber(value) then value=tostring(math.floor(tonumber(value)+.5)) end;return value
  end)
 end) end)
end
function CS:ShowInputTokenPicker(anchor)
 local values={};local t=self:GetSubstitutionTokens()
 for _,e in ipairs(tokenInfo) do values[#values+1]={label="$"..e[1].." — "..e[2]..(t[e[1]]~="" and (": "..t[e[1]]) or ""),value=e[1]} end
 self:ForgeDropdown(anchor or (self.mainWindow and self.mainWindow.input),values,nil,function(key) self:InsertChatLinkText("${"..key.."}") end)
end
function CS:InputTokenHelp()
 local lines={"Use $token or ${token}; Prat %tokens are also accepted. Unknown tokens stay literal. Links and URLs stay intact. Personal values override built-ins. Missing targets/APIs are labeled, never guessed."}
 for _,e in ipairs(tokenInfo) do lines[#lines+1]="$"..e[1].." — "..e[2] end
 lines[#lines+1]="";for _,key in ipairs(F.Keys(legacyTokens)) do lines[#lines+1]="%"..key.." = ${"..legacyTokens[key].."}" end
 lines[#lines+1]="avgitemlevel uses the available API, or the arithmetic mean of occupied equipment slots whose item data is cached. It labels missing item data; no inspect queries or server requests."
 return table.concat(lines,"\n")
end
function CS:GetInputPlusOwnershipStatus()
 return self.frameDB.nativeInputMode and ("Blizzard owns Enter and commands. Draft assistance: "..(cfg().nativeAssist and "opted in" or "off").."; protected commands and combat drafts are untouched. WIM remains a separate owner.") or "ChatSmithing owns custom input. Multiline, aliases, writing and splitting use its existing sender; queued copies share Stop and pacing."
end
function CS:InputPlusBinding(action,arg)
 if action=="whisper" then self:OpenInput("/w ");return true end
 if action=="scrolltop" or action=="scrollbottom" then self:ScrollChat(action=="scrolltop" and "top" or "bottom",true,"binding");return true end
 local destinations={say="SAY",yell="YELL",party="PARTY",raid="RAID",raidwarning="RAID_WARNING",guild="GUILD",officer="OFFICER",battleground="BATTLEGROUND"}
 local channel=destinations[action]
 if action=="smart" then channel=self:GetSmartGroupChannel()
 elseif action=="channel" then local n=tonumber(arg);if n and n>=1 and n<=9 and n==math.floor(n) then channel="CHANNEL:"..n end
 elseif action=="telltarget" then
  if not UnitExists or not UnitExists("target") or UnitIsPlayer and not UnitIsPlayer("target") then return nil,"Select a player target first." end
  channel="WHISPER:"..tostring(UnitName("target") or "")
 end
 if not channel then return nil,"Choose say/yell/party/raid/guild/officer/battleground/smart/telltarget/channel 1–9/scrolltop/scrollbottom." end
 self:SetInputChannel(channel,true)
 if self.frameDB.nativeInputMode then self:OpenNativeInput("") elseif self.mainWindow and self.mainWindow.input then self.mainWindow.input:SetFocus() end
 return true
end
function CS_InputPlusBinding(action,arg) return CS:InputPlusBinding(action,arg) end
function CS:CompleteInputMention(edit)
 if not cfg().mentionCompletion or not edit then return false end
 local text=edit:GetText() or "";local cursor=edit.GetCursorPosition and edit:GetCursorPosition() or #text
 local before=text:sub(1,cursor);local prefix=before:match("@([%a\128-\255][%w\128-\255%-]*)$");if not prefix then return false end
 local choices,seen={},{};local low=F.Lower(prefix)
 local function add(name) if type(name)=="string" and #name<=80 and F.Lower(name):sub(1,#low)==low and not seen[F.Lower(name)] and #choices<100 then seen[F.Lower(name)]=true;choices[#choices+1]=name end end
 for name,info in pairs(self.forgePlayerInfo or {}) do add(type(info)=="table" and info.name or name) end
 for name in pairs(self.classCache or {}) do add(name) end
 if GetNumFriends and GetFriendInfo then for i=1,math.min(200,GetNumFriends()) do add(GetFriendInfo(i)) end end
 table.sort(choices);if #choices==0 then return false end
 local state=self.inputMentionCycle
 if not state or state.text~=text or state.cursor~=cursor then state={index=0,prefix=prefix,before=before:sub(1,#before-#prefix),after=text:sub(cursor+1),choices=choices};self.inputMentionCycle=state end
 state.index=((state.index+(IsShiftKeyDown and IsShiftKeyDown() and -2 or 0))%#state.choices)+1
 local result=state.before..state.choices[state.index]..state.after;edit:SetText(result);local pos=#state.before+#state.choices[state.index];if edit.SetCursorPosition then edit:SetCursorPosition(pos) end;state.text=result;state.cursor=pos
 return true
end
function CS:BrowseInputHistory(edit,direction)
 local h=self.sentHistory or {};if #h==0 then return end
 if not self.inputHistoryIndex then self.inputHistoryDraft=edit:GetText() or "";self.inputHistoryIndex=#h+1 end
 self.inputHistoryIndex=math.max(1,math.min(#h+1,self.inputHistoryIndex+(direction=="UP" and -1 or 1)))
 local entry=h[self.inputHistoryIndex];edit:SetText(entry and (type(entry)=="table" and entry.text or entry) or self.inputHistoryDraft or "");if edit.SetCursorPosition then edit:SetCursorPosition(#edit:GetText()) end
end
function CS:InputEditorEnter(edit)
 if cfg().multiline and IsShiftKeyDown and IsShiftKeyDown() then edit:Insert("\n");return end
 if self.FlushCustomInputDraft then self:FlushCustomInputDraft() end
 local ok,err=self:SendInput(edit:GetText());if ok then self.inputHistoryIndex=nil;edit:SetText("");edit:ClearFocus() elseif err and self.ForgeStatus then self:ForgeStatus(err,false) end
end
function CS:AssistCustomInputAlias(edit)
 if not cfg().inlineAliases or not edit or edit~=self.mainWindow.input or self._inputPlusEditing then return false end
 local text=edit:GetText() or "";if not text:match("^/[^%s]+%s") or not text:match("%s$") then return false end
 local result,err=self:ExpandForgeInput(text);if not result or result==text then return false,err end
 local cursor=edit.GetCursorPosition and edit:GetCursorPosition() or #text;self._inputPlusEditing=true;edit:SetText(result);if edit.SetCursorPosition then edit:SetCursorPosition(math.max(0,math.min(#result,cursor+#result-#text))) end;self._inputPlusEditing=nil;return true
end
function CS:NativeDraftAssistance(edit,explicit)
 local o=cfg();if not o.nativeAssist or not edit or InCombatLockdown and InCombatLockdown() then return nil,"Native draft assistance is off or unavailable during combat." end
 local state=self.inlineEditors and self.inlineEditors[edit];if state and state.selecting and not explicit then return false end
 local focused,owner=self:GetFocusedChatEditBox();if focused~=edit or owner=="custom" or owner=="wim" or (edit.GetName and tostring(edit:GetName() or ""):find("WIM",1,true)) then return nil,"Choose the focused Blizzard draft." end
 if not explicit and not o.nativeWhileTyping then return false end
 local text,cursor;if self.GetInlineDraft then text,cursor=self:GetInlineDraft(edit) else text=edit:GetText() or "";cursor=edit:GetCursorPosition() end;if text=="" or self:IsProtectedTargetSlash(text) then return false end
 local result=text
 if text:sub(1,1)=="/" then
  local name,rest=text:match("^/([^%s]+)%s+(.*)$")
  if not name then return false end
  if name=="tt" and self.forge.input.tellTarget then
   if UnitExists and UnitExists("target") and (not UnitIsPlayer or UnitIsPlayer("target")) then result="/w "..tostring(UnitName("target")).." "..rest end
  elseif self.forge.input.aliases[F.Lower(name)] and not self:IsOccupiedInputAlias(name) then result=self:ExpandForgeInput(text) or text
  elseif not builtins[F.Lower(name)] then return false end
 end
 if self:IsProtectedTargetSlash(result) or result:match("^/?%s*[Rr][Uu][Nn]%s") or result:match("^/?%s*[Ss][Cc][Rr][Ii][Pp][Tt]%s") then return nil,"Executable and protected commands are left to Blizzard." end
 if explicit or text:match("%s$") then result=self:ExpandSubstitutions(result) end
 if explicit and result:sub(1,1)~="/" then result=self:TransformWriting(result) end
 if result==text then return false end
 local pos=cursor or #text;self._inputPlusEditing=true;edit:SetText(result);if edit.SetCursorPosition then edit:SetCursorPosition(math.min(#result,pos+(#result-#text))) end;self._inputPlusEditing=nil
 return true
end
function CS:InstallInputPlusNative(edit)
 edit=edit or self:GetNativeEditBox();if not edit or edit._csInputPlusObserved then return end;edit._csInputPlusObserved=true
 edit:HookScript("OnTextChanged",function(owner,userInput)
  local o=cfg();local writing=CS.forge and CS.forge.writing
  if userInput and not CS._inputPlusEditing then CS:CapitalizeInputDraft(owner,true) end
  if not userInput or CS._inputPlusEditing or not (o.nativeAssist and o.nativeWhileTyping or writing and writing.enabled and o.nativeWriting and (writing.capitalize or writing.correction~="off")) then return end
  if not CS.inputNativeDraftTimer then local timer=CreateFrame("Frame");timer:Hide();CS.inputNativeDraftTimer=timer;timer:SetScript("OnUpdate",function(frame) if GetTime()<(frame.due or 0) then return end;frame:Hide();CS:NativeDraftAssistance(frame.edit,false);CS:CorrectNativeWritingDraft(frame.edit) end) end
  CS.inputNativeDraftTimer.edit=owner;CS.inputNativeDraftTimer.due=GetTime()+(writing and writing.enabled and o.nativeWriting and o.nativeWritingDelay or .25);CS.inputNativeDraftTimer:Show()
 end)
end
function CS:CapitalizeInputDraft(edit,native)
 if not edit or self._inputPlusEditing or not self.forge.writing.enabled or not self.forge.writing.capitalize then return false end
 if native then
  if not cfg().nativeWriting or InCombatLockdown and InCombatLockdown() then return false end
  local focused,owner=self:GetFocusedChatEditBox();if focused~=edit or owner=="custom" or owner=="wim" or edit.GetName and tostring(edit:GetName() or ""):find("WIM",1,true) then return false end
 end
 local text,pos;if native and self.GetInlineDraft then text,pos=self:GetInlineDraft(edit) else text=edit:GetText() or "";pos=edit.GetCursorPosition and edit:GetCursorPosition() or #text end
 local updated=self:CapitalizeWriting(text);if updated==text then return false end
 self._inputPlusEditing=true;edit:SetText(updated);if edit.SetCursorPosition then edit:SetCursorPosition(math.max(0,math.min(#updated,pos+#updated-#text))) end;self._inputPlusEditing=nil
 return true
end
function CS:CorrectNativeWritingDraft(edit)
 local o=cfg();if not o.nativeWriting or not self.forge.writing.enabled or not edit or InCombatLockdown and InCombatLockdown() then return false end
 local state=self.inlineEditors and self.inlineEditors[edit];if state and state.selecting then return false end
 local focused,owner=self:GetFocusedChatEditBox();if focused~=edit or owner=="custom" or owner=="wim" or edit.GetName and tostring(edit:GetName() or ""):find("WIM",1,true) then return false end
 local text,cursor;if self.GetInlineDraft then text,cursor=self:GetInlineDraft(edit) else text=edit:GetText() or "";cursor=edit.GetCursorPosition and edit:GetCursorPosition() or #text end
 if text=="" or text:sub(1,1)=="/" then return false end
 -- Do not replace a word while the user is editing its middle or selecting it.
 if cursor<#text then return false end
 local updated=self:TransformWriting(text);if updated==text then return false end
 self._inputPlusEditing=true;edit:SetText(updated);if edit.SetCursorPosition then edit:SetCursorPosition(#updated) end;self._inputPlusEditing=nil;return true
end
local filters=CS.ApplyOutboundFilters
function CS:ApplyOutboundFilters(text,kind,target)
 local value,err=filters(self,text,kind,target)
 if self._inputPlusSending and value then self._inputPlusOutgoing={text=value,kind=kind,target=target} end
 return value,err
end
local sender=CS.SendInput
function CS:SendMultilineInput(text)
 local original=text;text=F.Trim(text);if text=="" then return true end
 local err;text,err=self:ExpandForgeInput(text);if not text then self:Print(err);return nil,err end
 local command,rest=text:match("^/([^%s]+)%s*(.*)$");command=command and F.Lower(command)
 local channels={s="SAY",say="SAY",y="YELL",yell="YELL",p="PARTY",party="PARTY",g="GUILD",guild="GUILD",o="OFFICER",officer="OFFICER",ra="RAID",raid="RAID",bg="BATTLEGROUND",rw="RAID_WARNING",e="EMOTE",em="EMOTE",me="EMOTE"}
 local kind,target=self:NormalizeInputChannel(self.frameDB.inputChannel)
 if kind:match("^WHISPER:") then target=kind:sub(9);kind="WHISPER" elseif kind:match("^CHANNEL:") then target=tonumber(kind:sub(9));kind="CHANNEL" end
 if command then
  if self.forge.input.smartGroup and (command=="gr" or command=="group") then kind=self:GetSmartGroupChannel();text=rest
  elseif command=="tt" and self.forge.input.tellTarget then if not UnitExists or not UnitExists("target") or UnitIsPlayer and not UnitIsPlayer("target") then return nil,"Select a player target first." end;kind="WHISPER";target=UnitName("target");text=rest
  elseif command=="w" or command=="whisper" or command=="tell" then target,text=rest:match("^(%S+)%s+(.+)$");kind="WHISPER";if not target then return nil,"Choose a whisper recipient first." end
  elseif channels[command] then kind=channels[command];text=rest
  elseif command:match("^%d+$") then kind="CHANNEL";target=tonumber(command);text=rest
  else return sender(self,original) end
 end
 text=self:TransformWriting(self:ExpandSubstitutions(text));text,err=self:ApplyOutboundFilters(text,kind,target);if not text then self:Print(err);return nil,err end
 local parts={}
 for line in (text:gsub("\r\n","\n"):gsub("\r","\n").."\n"):gmatch("([^\n]*)\n") do
  line=F.Trim(line);if line~="" then
   local chunks;if self.forge.input.split then chunks,err=self:SplitOutboundText(line,self.forge.input.splitBytes) elseif #line<=255 then chunks={line} else err="A draft line exceeds 255 bytes. Enable long-message splitting." end
   if not chunks then self:Print(err);return nil,err end
   for _,part in ipairs(chunks) do parts[#parts+1]=part;if #parts>20 then return nil,"Maximum 20 parts per draft." end end
  end
 end
 if #parts==0 then return true end
 if kind=="WHISPER" and (not target or target=="") then return nil,"Choose a whisper recipient first." end
 if #parts+#(self.sendQueue or {})>40 then return nil,"Send queue is full." end
 if #parts==1 and #(self.sendQueue or {})==0 then SendChatMessage(parts[1],kind,self:GetForgeInputLanguage(),target) else local ok;ok,err=self:QueueOutbound(parts,kind,target);if not ok then return nil,err end end
 self:RememberSentInput(original);local sticky=self.forge.input.stickyModes[kind];if sticky==nil then sticky=self.forge.input.sticky end;if not sticky then self:SetInputChannel("SAY",true) end
 return true
end
local splitText=CS.SplitOutboundText
function CS:SplitOutboundText(text,limit)
 if not text:find("[\r\n]") then return splitText(self,text,limit) end
 local parts={};for line in (text:gsub("\r\n","\n"):gsub("\r","\n").."\n"):gmatch("([^\n]*)\n") do local chunks,err=splitText(self,line,limit);if not chunks then return nil,err end;for _,part in ipairs(chunks) do parts[#parts+1]=part;if #parts>20 then return nil,"Maximum 20 parts per message" end end end;return parts
end
function CS:SendInput(text)
 local o=cfg();local recipients,seen={},{}
 if o.mentionCopies then
  F.MapPlain(tostring(text),function(run) for name in run:gmatch("%f[%S]@([%a\128-\255][%w\128-\255%-]*)") do local key=F.Lower(name);if key~=F.Lower(UnitName and UnitName("player") or "") and not seen[key] and #recipients<o.mentionLimit then seen[key]=true;recipients[#recipients+1]=name end end;return run end)
 end
 self._inputPlusOutgoing=nil;self._inputPlusSending=true;local ok,err
 if tostring(text):find("[\r\n]") then ok,err=self:SendMultilineInput(text) else ok,err=sender(self,text) end
 self._inputPlusSending=nil
 local outgoing=self._inputPlusOutgoing;self._inputPlusOutgoing=nil
 if ok and outgoing and outgoing.kind~="WHISPER" and #recipients>0 then
  local parts,why=self:SplitOutboundText(outgoing.text,self.forge.input.split and self.forge.input.splitBytes or 255)
  if parts and #parts*#recipients+#(self.sendQueue or {})<=40 then for _,name in ipairs(recipients) do local copy,blocked=filters(self,outgoing.text,"WHISPER",name);if copy then local copyParts=self:SplitOutboundText(copy,self.forge.input.split and self.forge.input.splitBytes or 255);if copyParts then local queued,queueError=self:QueueOutbound(copyParts,"WHISPER",name);if not queued then self:Print(queueError) end end elseif blocked then self:Print(blocked) end end
  else self:Print(why or "Whisper copies skipped: the shared send queue is full.") end
 end
 return ok,err
end
function CS:FlushCustomInputDraft()
 local f=self.mainWindow;local edit=f and f.input
 if self.inputCustomLayout then self.inputCustomLayout:Hide() end
 local assist=self._customInputAssist;self._customInputAssist=nil
 if not edit or self.frameDB.nativeInputMode then return end
 if assist then self:AssistCustomInputAlias(edit);self:CapitalizeInputDraft(edit,false) end
 local cursor=edit.GetCursorPosition and edit:GetCursorPosition()
 if type(cursor)=="number" and cursor>#(edit:GetText() or "") then edit:SetCursorPosition(#edit:GetText()) end
 self:LayoutInputPlus()
end
function CS:QueueCustomInputLayout(userInput)
 if userInput then self._customInputAssist=true end
 if not self.inputCustomLayout then
  local worker=CreateFrame("Frame");self.inputCustomLayout=worker;worker:Hide()
  worker:SetScript("OnUpdate",function(owner) owner:Hide();CS:FlushCustomInputDraft() end)
 end
 self.inputCustomLayout:Show()
end
-- Point changes invalidate the legacy message frame's layout. A draft change
-- must not detach that frame unless its actual attachment changed.
local function inputChatPoints(chat,points)
 local same=chat:GetNumPoints()==#points
 if same then
  for i,p in ipairs(points) do
   local a,b,c,x,y=chat:GetPoint(i)
   if a~=p[1] or b~=p[2] or c~=p[3] or math.abs((x or 0)-(p[4] or 0))>.01 or math.abs((y or 0)-(p[5] or 0))>.01 then same=false;break end
  end
 end
 if same then return false end
 chat:ClearAllPoints();for _,p in ipairs(points) do chat:SetPoint(unpack(p,1,5)) end
 return true
end
function CS:LayoutInputPlus()
 local f=self.mainWindow;if not f or not f.input or not self.forge then return end
 local edit,o=f.input,cfg();if self.frameDB.nativeInputMode then if f.editorViewport then f.editorViewport:Hide() end;edit._inputPlusAnchorPadding=nil;edit._inputPlusTextHeight=nil;return end
 if not f.editorViewport then
  local view=CreateFrame("ScrollFrame",nil,f);f.editorViewport=view;view:SetClampedToScreen(true);view:EnableMouseWheel(true)
  view:SetScript("OnMouseWheel",function(owner,delta) local value=owner:GetVerticalScroll() or 0;owner:SetVerticalScroll(F.Clamp(value-delta*cfg().fontSize*3,0,owner.scrollRange or 0)) end)
  view:SetScript("OnVerticalScroll",function(owner,offset) if edit.SetHitRectInsets then local localOffset=offset-(edit._inputPlusTopPadding or 0);edit:SetHitRectInsets(0,0,math.max(0,localOffset),math.max(0,edit:GetHeight()-localOffset-owner:GetHeight())) end end)
  -- Multiline EditBoxes size themselves to their text in the legacy client.
  -- Keep padding in a real scroll child instead of stretching the EditBox or
  -- relying on its vertical text insets to position the first line.
  local content=CreateFrame("Frame",nil,view);f.editorContent=content;content:SetWidth(1);content:SetHeight(1)
  edit:SetParent(content);view:SetScrollChild(content);content:SetPoint("TOPLEFT",view,"TOPLEFT",0,0)
  view:EnableMouse(true);view:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then edit:SetFocus() end end)
  edit:HookScript("OnCursorChanged",function(_,x,y,w,h)
   local padding=edit._inputPlusTopPadding or 0;local top=padding+math.abs(y or 0);local current=view:GetVerticalScroll() or 0;local height=view:GetHeight()
   if top<current+padding then view:SetVerticalScroll(math.max(0,top-padding))
   elseif top+(h or cfg().fontSize)>current+height-padding then view:SetVerticalScroll(math.min(view.scrollRange or 0,top+(h or cfg().fontSize)+padding-height)) end
  end)
 end
 local view=f.editorViewport;view:Show();local face=o.font~="" and o.font or self.forge.appearance.font or "Fonts\\FRIZQT__.TTF"
 local fontKey=face..":"..o.fontSize..":"..o.outline
 if edit._inputPlusFontKey~=fontKey then edit:SetFont(face,o.fontSize,o.outline);edit._inputPlusFontKey=fontKey end
 if edit._inputPlusMultiline~=o.multiline then edit:SetMultiLine(o.multiline);edit._inputPlusMultiline=o.multiline end
 if edit._inputPlusAlt~=o.altArrows then edit:SetAltArrowKeyMode(o.altArrows=="cursor");edit._inputPlusAlt=o.altArrows end
 local width=math.max(100,(f:GetWidth() or 560)-(self:ShouldShowInputChannel() and 140 or 50));if math.abs(edit:GetWidth()-width)>.01 then edit:SetWidth(width) end
 local rightInset=self.forge.writing.enabled and o.inset+28 or o.inset;local insetKey=o.inset..":"..rightInset
 local actualLeft,actualRight,actualTop,actualBottom=edit:GetTextInsets()
 if edit._inputPlusInsetKey~=insetKey or actualLeft~=o.inset or actualRight~=rightInset or actualTop~=0 or actualBottom~=0 then edit:SetTextInsets(o.inset,rightInset,0,0);edit._inputPlusInsetKey=insetKey end
 local text=edit:GetText() or "";local charsPerLine=math.max(8,math.floor((width-o.inset*2)/(o.fontSize*.55)));local lines=0
 for line in (text.."\n"):gmatch("([^\n]*)\n") do lines=lines+math.max(1,math.ceil(#F.Characters(line)/charsPerLine)) end
 -- FontString measurement adds the actual client's proportional-font wrapping.
 -- Keep explicit newline estimates too: empty final lines must remain editable.
 if not f.editorMeasure then f.editorMeasure=f:CreateFontString(nil,"OVERLAY");f.editorMeasure:Hide() end
 if f.editorMeasure._inputPlusFontKey~=fontKey then f.editorMeasure:SetFont(face,o.fontSize,o.outline);f.editorMeasure._inputPlusFontKey=fontKey end
 f.editorMeasure:SetWidth(math.max(20,width-o.inset*2-(self.forge.writing.enabled and 28 or 0)));f.editorMeasure:SetText(text~="" and text or " ")
 local measured=f.editorMeasure:GetStringHeight();if type(measured)=="number" and measured>0 then lines=math.max(lines,math.ceil(measured/(o.fontSize+3))) end
 lines=o.multiline and math.max(1,lines) or 1;local lineH=o.fontSize+3;local visible=math.min(lines,math.floor(o.maxLines));local height=math.max(22,visible*lineH+o.inset*2)
 local content=f.editorContent;local contentHeight=height+(lines-visible)*lineH
 local textHeight=math.max(o.fontSize,lines*lineH-3);local padding=(height-(visible*lineH-3))/2
 if math.abs(view:GetWidth()-width)>.01 then view:SetWidth(width) end
 if math.abs(view:GetHeight()-height)>.01 then view:SetHeight(height) end
 if math.abs(content:GetWidth()-width)>.01 then content:SetWidth(width) end
 edit._inputPlusTopPadding=padding;edit._inputPlusLineHeight=lineH
 if edit._inputPlusAnchorPadding~=padding then edit:ClearAllPoints();edit:SetPoint("TOPLEFT",content,"TOPLEFT",0,-padding);edit._inputPlusAnchorPadding=padding end
 if edit._inputPlusTextHeight~=textHeight then edit:SetHeight(textHeight);edit._inputPlusTextHeight=textHeight end
 local actualHeight=edit:GetHeight();if type(actualHeight)=="number" and actualHeight>0 then contentHeight=math.max(height,actualHeight+padding*2) end
 if math.abs(content:GetHeight()-contentHeight)>.01 then content:SetHeight(contentHeight) end
 if f.writingStatus and f.writingStatus:GetParent()~=view then f.writingStatus:SetParent(view);f.writingStatus:SetFrameLevel(edit:GetFrameLevel()+1);f.writingStatus:ClearAllPoints();f.writingStatus:SetPoint("RIGHT",view,"RIGHT",-4,0) end
 if f.writingStatus and f.writingStatus:GetFrameLevel()<=edit:GetFrameLevel() then f.writingStatus:SetFrameLevel(edit:GetFrameLevel()+1) end
 view.scrollRange=math.max(0,contentHeight-height);local scroll=view:GetVerticalScroll() or 0;local clamped=math.min(scroll,view.scrollRange)
 if clamped~=scroll then view:SetVerticalScroll(clamped) end
 local onScroll=view:GetScript("OnVerticalScroll");if onScroll then onScroll(view,clamped) end
 local point=o.attachment=="top" and "TOPRIGHT" or "BOTTOMRIGHT"
 local positionKey=table.concat({o.attachment,o.freeX,o.freeY},":")
 if view._inputPlusPositionKey~=positionKey then
  view:ClearAllPoints();if o.attachment=="top" then view:SetPoint(point,f.tabDock,"BOTTOMRIGHT",-32,-6) else view:SetPoint(point,f,point,o.attachment=="free" and o.freeX or -40,o.attachment=="free" and o.freeY or 8) end
  view._inputPlusPositionKey=positionKey
 end
 if f.channelButton then f.channelButton:ClearAllPoints();f.channelButton:SetPoint("RIGHT",view,"LEFT",-5,0);f.channelButton:SetHeight(height) end
 local function rgb(hex) return tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255 end
 local backdropKey=table.concat({o.background,o.border,tostring(o.tile),o.tileSize,o.edgeSize,o.fill,o.alpha,o.borderColor},":")
 if view._inputPlusBackdropKey~=backdropKey then view:SetBackdrop({bgFile=o.background~="" and o.background or "Interface\\Buttons\\WHITE8X8",edgeFile=o.border~="" and o.border or nil,tile=o.tile,tileSize=o.tileSize,edgeSize=o.edgeSize,insets={left=2,right=2,top=2,bottom=2}});local r,g,b=rgb(o.fill);view:SetBackdropColor(r,g,b,o.alpha);r,g,b=rgb(o.borderColor);view:SetBackdropBorderColor(r,g,b,1);view._inputPlusBackdropKey=backdropKey end
 if not edit._inputPlusBackdropCleared then edit:SetBackdrop(nil);edit._inputPlusBackdropCleared=true end
 local points={}
 if o.attachment=="top" then
  points={{"TOPLEFT",view,"BOTTOMLEFT",0,-6},{"BOTTOMRIGHT",f,"BOTTOMRIGHT",-40,8}}
 else
  -- Preserve side-tab/rail/container offsets supplied by the owning layout.
  for i=1,f.chat:GetNumPoints() do
   local p,r,rp,x,y=f.chat:GetPoint(i)
   if o.attachment=="bottom" then if r==edit then r=view end
   elseif r==edit or r==view then r=f;rp="BOTTOMRIGHT";x=-40;y=8 end
   points[#points+1]={p,r,rp,x,y}
  end
 end
 local moved=inputChatPoints(f.chat,points)
 local geometryKey=table.concat({width,height,o.attachment,o.freeX,o.freeY,f:GetWidth(),f:GetHeight()},":")
 local resized=view._inputPlusGeometryKey~=geometryKey
 if resized then view._inputPlusGeometryKey=geometryKey;if self.LayoutWorkspaceAfterInput then self:LayoutWorkspaceAfterInput(view,o.attachment) end end
 -- A real grow/collapse/attachment change needs one settled-layout repaint.
 -- Ordinary typing and incoming messages retain the incremental append path.
 if moved or resized then self:ScheduleMessageRefresh() end
end
function CS:GetInputPlusLayout() local f=self.mainWindow;return f and f.editorViewport,cfg().attachment,f and f.editorViewport and f.editorViewport:GetHeight() or 0 end
local layout=CS.LayoutMainWindow
function CS:LayoutMainWindow(...) local result=layout(self,...);self:LayoutInputPlus();if self.LayoutWorkspaceAfterInput then self:LayoutWorkspaceAfterInput() end;return result end
CS:RegisterEvolutionInitializer(function(self)
 local edit=self.mainWindow and self.mainWindow.input;if not edit then return end
 edit:SetScript("OnEnterPressed",function(owner) CS:InputEditorEnter(owner) end)
 local tab=edit:GetScript("OnTabPressed");edit:SetScript("OnTabPressed",function(owner) if not CS:CompleteInputMention(owner) and tab then tab(owner) end end)
 -- Original 3.3.5a EditBoxes do not expose OnArrowPressed. Retain the
 -- existing Escape/key behavior and handle history through OnKeyDown.
 local keyDown=edit:GetScript("OnKeyDown")
 edit:SetScript("OnKeyDown",function(owner,key)
  if keyDown then keyDown(owner,key) end
  if key~="UP" and key~="DOWN" then return end
  local policy=cfg().altArrows;local alt=IsAltKeyDown and IsAltKeyDown()
  if policy=="history" and alt or policy=="plainhistory" and not alt then CS:BrowseInputHistory(owner,key) end
 end)
 edit:HookScript("OnTextChanged",function(owner,userInput)
  -- TextChanged may run before the legacy client finishes updating its caret.
  -- Coalesce work into the next frame; never rewrite text/anchors in that callback.
  CS:QueueCustomInputLayout(userInput)
 end)
 self:InstallInputPlusNative();self:LayoutInputPlus()
end)
CS:RegisterEvolutionApply(function(self) self:InstallInputPlusNative();self:LayoutInputPlus();local o=cfg();if self.inputNativeDraftTimer and not (o.nativeAssist and o.nativeWhileTyping or self.forge.writing.enabled and o.nativeWriting) then self.inputNativeDraftTimer:Hide() end end)
CS:RegisterEvolutionRows(function(self,page)
 local rows={};local function add(label,kind,key,section,desc,lo,hi) local r=self:EvolutionRow(label,kind,"evolution.editor."..key,section,desc,lo,hi);rows[#rows+1]=r;return r end
 local function action(label,section,desc,fn) rows[#rows+1]={label=label,kind="action",section=section,desc=desc,run=fn} end
 if page=="input" then
  rows[#rows+1]={label="Input ownership",kind="info",section="Growing editor",desc=self:GetInputPlusOwnershipStatus()}
  add("Growing multiline editor","toggle","multiline","Growing editor","Custom input: Enter sends; Shift+Enter inserts a newline. Extra lines scroll internally.")
  add("Maximum visible lines","number","maxLines","Growing editor","The full draft remains editable beyond this height.",1,16)
  add("Attachment","select","attachment","Attachment","Free uses the offsets below; top/bottom follow the main window.").values={{label="Bottom",value="bottom"},{label="Top",value="top"},{label="Free",value="free"}}
  add("Free horizontal offset","number","freeX","Attachment","Pixels from the main window's bottom right.",-2000,2000);add("Free vertical offset","number","freeY","Attachment","Pixels from the main window's bottom right.",-2000,2000)
  local font=add("Editor font","select","font","Editor appearance","Independent custom-input font; Shared follows the configured chat face.");font.values=self:GetConfigMedia("font",cfg().font);table.insert(font.values,1,{label="Shared chat font face",value=""});font.mediaKind="font"
  add("Editor font size","number","fontSize","Editor appearance","Client font size.",4,100);add("Font outline","select","outline","Editor appearance").values={{label="None",value=""},{label="Outline",value="OUTLINE"},{label="Thick outline",value="THICKOUTLINE"}}
  local bg=add("Background media","select","background","Editor appearance");bg.values=self:GetConfigMedia("background",cfg().background);bg.mediaKind="background"
  add("Border texture path","text","border","Editor appearance","Original-client texture path, or empty for no border.");add("Background color","color","fill","Editor appearance");add("Border color","color","borderColor","Editor appearance");local alpha=add("Background opacity","number","alpha","Editor appearance","0–1.",0,1);alpha.fractional=true;alpha.precision=2
  add("Text inset","number","inset","Editor appearance","Pixels on each side.",0,30);add("Border edge size","number","edgeSize","Editor appearance","Pixels.",1,40);add("Tile background","toggle","tile","Editor appearance");add("Tile size","number","tileSize","Editor appearance","Pixels.",1,128)
  add("Arrow key policy","select","altArrows","History and cursor","Cursor uses the client Alt-arrow cursor mode. History binds Up/Down with the chosen modifier.").values={{label="Alt+Up/Down: sent history",value="history"},{label="Alt arrows: cursor",value="cursor"},{label="Up/Down: sent history",value="plainhistory"}}
  add("Native draft assistance","toggle","nativeAssist","Blizzard draft assistance","Opt in to deliberate draft transformations and suggestions. Enter, protected commands, WIM and combat remain with their input owners.");add("Assist while typing","toggle","nativeWhileTyping","Blizzard draft assistance","Requires native assistance. Debounced completed aliases/tokens/tell-target edit the draft only; nothing is sent.")
  action("Apply assistance to focused draft","Blizzard draft assistance","Explicitly transform the focused Blizzard draft. Combat and protected/executable commands are untouched.",function() local edit=CS:GetFocusedChatEditBox();local ok,why=CS:NativeDraftAssistance(edit,true);CS:ForgeStatus(ok and "Draft updated." or why or "No change.",not not ok) end)
 elseif page=="writing" then
  rows[#rows+1]={label="How corrections work",kind="info",section="Blizzard input",desc="Capitalization updates immediately as you type, independently of spelling. Automatic spelling uses personal replacements or an unambiguous accent-only correction; it never accepts arbitrary dictionary guesses. Broader spelling changes are choices in the right-click menu. Blizzard spelling corrections run after a short pause outside combat; Enter sends the current draft without waiting."}
  add("Correct Blizzard drafts while typing","toggle","nativeWriting","Blizzard input","Requires Writing assistant plus a correction level or capitalization. Changes the unsent draft after a pause. Never replaces Blizzard Enter, runs slash commands, edits WIM or changes a combat draft.")
  local delay=add("Typing pause before correction","number","nativeWritingDelay","Blizzard input","Seconds to pause before the draft changes. Check the result before sending.",.2,2);delay.fractional=true;delay.precision=2
  rows[#rows+1]={label="Current dictionary status",kind="info",section="Blizzard input",desc=self.GetLanguageStatus and self:GetLanguageStatus() or "Choose a dictionary."}
 elseif page=="commands" then
  add("Do not overwrite existing commands","toggle","aliasNoOverwrite","Aliases and substitutions","Aliases cannot shadow client, protected, destination or another add-on's registered commands.")
  add("Expand aliases while typing","toggle","inlineAliases","Aliases and substitutions","Custom input only; a completed /alias followed by whitespace expands in the draft. Native input has its separate opt-in assistance.")
  action("Insert dynamic token","Aliases and substitutions","Pick a named token and insert it into the focused draft.",function() CS:ShowInputTokenPicker() end);action("Token help","Aliases and substitutions","Read every dynamic token and its meaning.",function() CS:ShowForgeText("Dynamic tokens",CS:InputTokenHelp(),true) end)
  add("Complete @player mentions","toggle","mentionCompletion","Mentions","Tab completes known player names after @ in custom input.");add("Whisper a copy to @players","toggle","mentionCopies","Mentions","Off by default. Explicit custom-input sends can queue copies to up to three mentioned players. Copies share pacing and Stop.");add("Maximum mention recipients","number","mentionLimit","Mentions","Unique recipients; never copies to yourself.",1,3)
  rows[#rows+1]={label="Destination and scroll bindings",kind="info",section="Keybindings and raw commands",desc="Game Keybindings offers channel 1–9, Say/Party/Raid/Guild/Officer, smart group, tell target and scroll endpoints. /cs inputbind <destination> [channel-number]; /cs alias name=command; /cs tokens; /cs nativeassist apply."}
 end
 return rows
end)
CS:RegisterEvolutionCommand("inputbind",function(self,args) local action,arg=args:match("^(%S+)%s*(.*)$");local ok,why=self:InputPlusBinding(F.Lower(action or ""),arg);if not ok then self:Print(why) end;return ok end,"inputbind destination [1–9]")
CS:RegisterEvolutionCommand("alias",function(self,args) local key,value=args:match("^([^=]+)=(.*)$");local ok,why=self:SetInputAlias(key or "",value or "");self:ForgeStatus(ok and "Alias updated." or why,not not ok);return ok end,"alias name=command; empty command deletes")
CS:RegisterEvolutionCommand("tokens",function(self) self:ShowForgeText("Dynamic tokens",self:InputTokenHelp(),true) end,"Show insertable dynamic tokens")
CS:RegisterEvolutionCommand("nativeassist",function(self,args) if args=="apply" then local edit=self:GetFocusedChatEditBox();local ok,why=self:NativeDraftAssistance(edit,true);self:Print(ok and "Draft updated." or why or "No draft change.");return ok end;self:Print("/cs nativeassist apply; enable draft assistance on Input & channels first.") end,"Deliberately apply opted-in native draft assistance")
end)
