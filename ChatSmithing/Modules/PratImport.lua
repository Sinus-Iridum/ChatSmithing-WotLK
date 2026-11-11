-- Prat 3 AceDB migration. Read known values only; never run imported code.
local CS,F=ChatSmithing,ChatSmithing.Forge
local function get(t,k,fallback) if type(t)~="table" then return fallback end; local v=rawget(t,k); if v==nil then return fallback end; return v end
local function text(v,limit) return type(v)=="string" and #v<=(limit or 160) and not v:find("[|%c]") end
local function number(v) return type(v)=="number" and v==v and v~=math.huge and v~=-math.huge end
local function color(v)
 if type(v)~="table" then return end
 local r,g,b=get(v,"r"),get(v,"g"),get(v,"b"); if not number(r) or not number(g) or not number(b) then return end
 if r<0 or r>1 or g<0 or g>1 or b<0 or b>1 then return end
 return string.format("%02x%02x%02x",math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5))
end
local disabled={Clear=true,AddonMsgs=true,CustomFilters=true,EventNames=true,Substitutions=true,Experimental=true,Filtering=true,KeyBindings=true,OriginalEditbox=true,ChatTabs=true}
local moduleDefaults={Paragraph=false,Sounds=false,Alias=false,AltNames=false,Filtering=false,CustomFilters=false,ChatLog=false,ChatTabs=false}
local groups={{"text","Fonts & timestamps"},{"names","Player names"},{"channels","Channel labels & URLs"},{"history","History & presentation"},{"input","Custom-input preferences"},{"filters","Simple custom filters"}}
for _,label in ipairs({"Prat migration","Prat source profile","Prat source window","New CS profile name","Fonts & timestamps","Player names","Channel labels & URLs","History & presentation","Custom-input preferences","Simple custom filters","Preview Prat migration","Create profile from Prat"}) do
 CS.configPlacement["profiles|"..label]={page="profiles",section="Import from Prat"}
end
CS.pratImportState={profile="",frame="ChatFrame1",groups={text=true,names=true,channels=true,history=true,input=false,filters=false}}
function CS:GetPratImportProfiles()
 local root=_G.Prat3DB; local found={}
 for name in pairs(get(root,"profiles",{})) do if text(name,160) and name~="" then found[name]=true end end
 -- AceDB may remove an empty default profile while retaining its assignment.
 for _,name in pairs(get(root,"profileKeys",{})) do if text(name,160) and name~="" then found[name]=true end end
 local out={}; for _,name in ipairs(F.Keys(found)) do if #out<100 then out[#out+1]={label=name,value=name} end end
 return out
end
local function frameValue(p,key,frame,fallback)
 local v=get(p,key); if type(v)~="table" then return fallback end
 return get(v,frame,get(v,"*",fallback))
end
function CS:BuildPratImportPlan(name,frame,selection,source)
 local root=source or _G.Prat3DB
 if type(root)~="table" or type(get(root,"namespaces"))~="table" then return nil,"Prat settings are unavailable. Enable Prat for one reload, then reopen Profiles. Prat can be disabled after migration." end
 if not text(name,160) or name=="" then return nil,"Choose a Prat profile." end
 local valid=get(get(root,"profiles",{}),name)~=nil
 for _,v in pairs(get(root,"profileKeys",{})) do if v==name then valid=true end end
 if not valid then return nil,"That Prat profile is no longer available." end
 if type(frame)~="string" or not frame:match("^ChatFrame%d+$") or (tonumber(frame:match("%d+")) or 0)<1 or (tonumber(frame:match("%d+")) or 0)>20 then return nil,"Choose a source chat frame." end
 local p=F.Copy(self.db); p.clipboard={}; p.stash={}; p.forge.input.draft=""
 local plan={settings=p,source=name,frame=frame,mapped={},skipped={},modules={}}; local seen={}
 local function note(s) plan.skipped[#plan.skipped+1]=s end
 local function set(path,value,label)
  if value==nil then return end
  F.SetPath(p,path,value)
  local shown=type(value)=="boolean" and (value and "On" or "Off") or tostring(value):sub(1,150)
  plan.mapped[#plan.mapped+1]=(label or path).." = "..shown
 end
 local function bool(path,value,label) if type(value)=="boolean" then set(path,value,label) else note((label or path)..": invalid boolean skipped") end end
 local function num(path,value,lo,hi,label) if number(value) then set(path,F.Clamp(value,lo,hi),label) else note((label or path)..": invalid number skipped") end end
 local profile=get(get(root,"profiles",{}),name,{})
 local function module(id)
  seen["Prat_"..id]=true; local ns=get(get(root,"namespaces",{}),"Prat_"..id,{})
  local m=get(get(ns,"profiles",{}),name,{})
  if type(m)~="table" then note(id..": malformed module skipped"); m={} end
  local state=get(get(profile,"modules",{}),id,disabled[id] and 1 or 3)
  local on=get(m,"on"); if type(on)~="boolean" then on=moduleDefaults[id]~=false end
  if state==1 or state==2 or state==4 then on=false elseif state==5 then on=true end
  plan.modules[id]=on and "enabled" or "disabled"
  return m,on
 end
 local function media(kind,value)
  if not text(value,512) or value=="" then return end
  for _,item in ipairs(self:GetConfigMedia(kind)) do if item.label==value or item.value==value then return item.value end end
  -- A path can survive disabling Prat as long as its folder remains installed.
  if value:find("[\\/]") then return value end
  note("Unavailable "..kind..": "..value.."; current selection retained")
 end
 selection=selection or self.pratImportState.groups
 if selection.text then
  local m,on=module("Font")
  if on then
   set("forge.appearance.font",media("font",get(m,"fontface","")),"Font face")
   num("forge.appearance.size",frameValue(m,"size",frame,12),4,100,"Font size ("..frame..")")
   local outline=get(m,"outlinemode",""); if outline=="" or outline=="OUTLINE" or outline=="THICKOUTLINE" then set("forge.appearance.outline",outline,"Font outline") else note("Font outline unsupported; retained") end
   note("Font: shadow styling, monochrome and native font restoration are not transferred")
  else note("Font module disabled; CS typography retained") end
  m,on=module("Timestamps")
  local show=frameValue(m,"show",frame,true)
  set("frame.timestampMode",on and show~=false and "seconds" or "off","Timestamp visibility ("..frame..")")
  if on then
   local format=get(m,"formatcode","%X"); local pre=get(m,"formatpre","["); local post=get(m,"formatpost","]")
   if text(format,60) and text(pre,8) and text(post,8) then
    local brackets=pre=="[" and post=="]"
    local pattern=brackets and format or pre:gsub("%%","%%%%")..format..post:gsub("%%","%%%%")
    if #pattern<=80 then set("forge.formats.customTimestamp",true,"Custom timestamp format"); set("forge.formats.timestamp",pattern,"Timestamp pattern"); set("forge.formats.timestampBrackets",brackets,"Timestamp delimiters") end
   else note("Timestamp format is invalid; retained") end
   bool("forge.formats.timestampSpace",get(m,"space",true),"Space after timestamp")
   if get(m,"colortimestamp",true) then set("forge.formats.timestampColor",color(get(m,"timestampcolor",{r=.5921568627,g=.5921568627,b=.5921568627})),"Timestamp color") else note("Inherited timestamp color has no exact CS equivalent; current color retained") end
   if get(m,"localtime",true)==false or get(m,"twocolumn",false) then note("Timestamps: server-clock and two-column modes are not transferred") end
  end
 end
 if selection.names then
  local m,on=module("PlayerNames")
  if on then
   local modes={CLASS="class",RANDOM="random",CUSTOM="custom"}; local mode=get(m,"colormode","CLASS")
   if modes[mode] then set("frame.nameColorMode",modes[mode],"Player-name coloring") else note("PlayerNames: unsupported color mode "..tostring(mode)) end
   local common=color(get(m,"color",{r=.65,g=.65,b=.65}))
   set("forge.names.customColor",common,"Custom name color")
   bool("forge.names.unknownCommon",get(m,"usecommoncolor",true),"Common color for unknown names"); set("forge.names.unknownColor",common,"Unknown-name color")
   local brackets={Square="square",Angle="angle",Angled="angle",Round="paren",Curly="curly",None="none"}; local b=brackets[get(m,"brackets","Square")]
   if b then set("forge.names.brackets",b,"Player-name brackets") else note("Player-name bracket style unsupported; retained") end
   set("forge.names.bracketColor",color(get(m,"bracketscolor",{r=.85,g=.85,b=.85})),"Name bracket color")
   set("frame.playerBracketColor",get(m,"bracketscommoncolor",true) and "custom" or "class","Name bracket color mode")
   bool("forge.names.showLevel",get(m,"level",true),"Show player level"); bool("forge.names.showGroup",get(m,"subgroup",true),"Show subgroup")
   bool("forge.names.raidIcons",get(m,"showtargeticon",false),"Raid target icons"); bool("forge.names.completion",get(m,"tabcomplete",true),"Custom-input name completion")
   bool("forge.names.colorInText",get(m,"coloreverywhere",true),"Color known names in text")
   set("forge.names.levelColor",get(m,"levelcolor","DIFFICULTY")=="DIFFICULTY" and "difficulty" or "neutral","Level colors")
   note("PlayerNames: cached levels/classes, /who behavior and invite modifiers are not transferred")
  else note("PlayerNames module disabled; CS name formatting retained") end
  m,on=module("AltNames")
  if on then
   local ns=get(get(root,"namespaces",{}),"Prat_AltNames",{})
   local realm=get(get(ns,"realm",{}),GetRealmName and GetRealmName() or "",{})
   local count=0
   for _,map in ipairs({get(m,"alts",{}),get(realm,"alts",{})}) do
    for alt,main in pairs(map) do if count<300 and text(alt,80) and text(main,80) then p.forge.names.altNames[F.Lower(alt)]=main; count=count+1 end end
   end
   if count>0 then set("forge.names.showAlt",true,"Alt-name mappings: "..count) end
   note("AltNames: only legacy profile/current-realm relationships transfer; LibAlts, other realms, automatic guild discovery and tooltip layouts stay separate")
  end
 end
 if selection.channels then
  local m,on=module("UrlCopy"); bool("frame.clickableURLs",on,"Clickable web links")
  note("URL popup chrome/brackets/colors stay controlled by CS")
  m,on=module("ChannelNames")
  if on then
   local keys={say="Say",yell="Yell",party="Party",guild="Guild",officer="Officer",raid="Raid",raidwarning="Raid Warning",battleground="Battleground"}
   local english={say="[S]",yell="[Y]",party="[P]",guild="[G]",officer="[O]",raid="[R]",raidwarning="[RW]",battleground="[B]",whisper="[W To]",whisperincome="[W From]"}
   local locale=GetLocale and GetLocale() or "enUS"; local defaults=(locale=="enUS" or locale=="enGB") and english or {}
   local replacements=get(m,"replace",{}); local shorts=get(m,"shortnames",{}); local n=0
   for key,label in pairs(keys) do
    local v=get(shorts,key,defaults[key]); if get(replacements,key,true)==false then v="["..label.."]" end
    if text(v,80) then p.frame.channelLabelOverrides[label:lower():gsub("[%s_%-]+","")]=v;n=n+1 end
   end
   for key,target in pairs({whisper="wto",whisperincome="wfrom"}) do
    local v=get(shorts,key,defaults[key]); if get(replacements,key,true) and text(v,80) then p.frame.channelLabelOverrides[target]=v;n=n+1;set("frame.whisperPratFormat",true,"From/to whisper labels") end
   end
   if n>0 then set("frame.channelNameBrackets",false,"Use the imported channel labels' own delimiters");set("frame.channelNameMode","full","Use explicit imported channel labels") end
   if n>0 then plan.mapped[#plan.mapped+1]="Custom channel labels: "..n end
   note("ChannelNames: leader-specific labels, numbered-channel slots, nicknames, punctuation and per-channel link behavior require manual review; localized defaults need explicit saved labels")
  end
  m,on=module("ChannelColorMemory")
  if on then local n=0; for channel,v in pairs(get(m,"colors",{})) do local hex=color(v); if n<200 and text(channel,100) and hex then p.forge.formats.channelColors[F.Lower(channel):gsub("^%d+%.%s*","")]=hex;n=n+1 end end; if n>0 then plan.mapped[#plan.mapped+1]="Remembered channel colors: "..n end end
 end
 if selection.history then
  local m,on=module("History")
  if on then num("frame.maxLines",get(m,"chatlines",384),50,5000,"Buffered chat-line limit"); bool("forge.compat.saveSent",get(m,"savehistory",false),"Save sent-input history"); num("frame.sentHistoryCount",get(m,"maxlines",50),1,30,"Sent-input history limit") end
  note("History: old chat text, command history and scrollback records are not imported")
  m,on=module("Fading"); bool("forge.appearance.fading",on and frameValue(m,"textfade",frame,true)~=false,"Chat text fading"); if on then num("forge.appearance.timeVisible",get(m,"duration",120),5,3600,"Time before fading") end
  m,on=module("Paragraph"); if on then local alignment=frameValue(m,"justification",frame,"LEFT"); if alignment=="LEFT" or alignment=="CENTER" or alignment=="RIGHT" then set("frame.messageAlign",alignment,"Message alignment") end end
  m,on=module("Scroll"); if on then num("forge.appearance.scrollLines",get(m,"normscrollspeed",1),1,10,"Wheel scroll speed") end
  m,on=module("ChatLog"); bool("forge.history.logChat",on and get(m,"chat",false)==true,"Client chat-file logging"); bool("forge.history.logCombat",on and get(m,"combat",false)==true,"Client combat-file logging")
  m,on=module("Sounds")
  if on then
   local n=0; local incoming={GUILD="Kachink",OFFICER="Link",PARTY="Text1",RAID="Text1",WHISPER="Heart",BN_WHISPER="Heart"}
   for _,direction in ipairs({"incoming","outgoing"}) do
    for _,kind in ipairs({"GUILD","OFFICER","PARTY","RAID","WHISPER","BN_WHISPER"}) do
     local value=get(get(m,direction,{}),kind,direction=="incoming" and incoming[kind] or "None"); local resolved=media("sound",value)
     if resolved~=nil then p.forge.media[direction][kind]=resolved;n=n+1 end
    end
   end
   if n>0 then set("forge.media.channelSounds",true,"Incoming/outgoing sound assignments: "..n) end
   note("Sounds: group-leader distinctions and per-channel custom sound lists need manual review")
  end
 end
 if selection.input then
  local m,on=module("ChannelSticky")
  if on then
   for _,kind in ipairs({"say","yell","party","guild","officer","raid","raid_warning","battleground","channel","whisper","emote"}) do local v=get(m,kind,true); if type(v)=="boolean" then p.forge.input.stickyModes[kind:upper()]=v end end
   bool("forge.input.smartGroup",get(m,"smartgroup",false),"Custom-input smart grouping"); plan.mapped[#plan.mapped+1]="Custom-input sticky modes"
  end
  m,on=module("Alias"); if on then
   local n=0
   for alias,value in pairs(get(m,"aliases",{})) do
    if n<200 and text(alias,60) and alias:match("^/?[%w_%-]+$") and text(value,1000) and not F.Lower(value):match("^%s*/?run[%s;]") and not F.Lower(value):match("^%s*/?script[%s;]") then p.forge.input.aliases[F.Lower(alias:gsub("^/",""))]=value;n=n+1 else note("Alias skipped: invalid, executable or over limit") end
   end
   plan.mapped[#plan.mapped+1]="Simple custom-input aliases: "..n; note("Alias argument syntax, inline expansion and native slash registration are not transferred")
  end
  note("Native editbox attachment, protected handlers and global sticky ownership remain unchanged")
 end
 if selection.filters then
  local m,on=module("CustomFilters"); local n=0; local used={}
  for _,rule in ipairs(p.filters) do if rule.id then used[rule.id]=true end end
  for id,rule in pairs(get(m,"inbound",{})) do
   if id~="*" and type(rule)=="table" then
    local pattern=get(rule,"searchfor"); local replacement=get(rule,"replacewith",pattern); local scoped=false
    for _,v in pairs(get(rule,"inchannels",{})) do if v==false then scoped=true end end
    local safe=text(pattern,160) and pattern~="" and select(2,pattern:gsub("[%*%+%-]",""))<=6 and pcall(string.find,"",pattern)
    local block=get(rule,"block",false)==true
    local rewrite=not block and text(replacement,1000) and replacement~=pattern and not pattern:find("[%^%$%(%)%%%.%[%]%*%+%-%?]") and not replacement:find("%%")
    if n<100 and #p.filters<200 and safe and not scoped and (block or rewrite) and not get(rule,"tosink",false) then
     local name=get(rule,"name",tostring(id)); if not text(name,80) then name="Prat filter" end
     local serial=1; while used["prat_import_"..serial] do serial=serial+1 end
     local id="prat_import_"..serial; used[id]=true
     local created={id=id,type="watch",name="Prat: "..name,match=pattern,matchMode=block and "pattern" or "contains",caseSensitive=true,pratBodyOnly=true,direction="inbound",enabled=on and get(rule,"enabled",true)~=false,actions={block=block,rewrite=rewrite,mark=false,tabAlert=false,copyFiltered=false,saveToStash=false},replacement=rewrite and replacement or "",hits=0}
     p.filters[#p.filters+1]=created;n=n+1
    else note("Custom filter "..tostring(id):sub(1,60)..": scope/output/pattern semantics need manual recreation") end
   end
  end
  if n>0 then plan.mapped[#plan.mapped+1]="Inbound block/literal-replacement filters: "..n end
  note("Outbound filters, sound/sink outputs and match-only highlighting are not transferred")
 end
 for ns in pairs(get(root,"namespaces",{})) do if type(ns)=="string" and not seen[ns] and #plan.skipped<100 then note(ns:sub(1,100)..": outside selected/supported migration scope") end end
 note("Chat-window geometry, tab subscriptions and split layouts are Blizzard/CS settings, not portable Prat profile data")
 local checked,err=self:ValidateProfile(p); if not checked then return nil,"Migration validation failed: "..tostring(err) end
 plan.settings=checked; return plan
end
local build=CS.BuildPratImportPlan
function CS:BuildPratImportPlan(...)
 local ok,plan,err=pcall(build,self,...)
 if not ok then return nil,"Prat data has an unsupported or malformed shape; no profiles were changed." end
 return plan,err
end
local profiles=CS.GetPratImportProfiles
function CS:GetPratImportProfiles() local ok,result=pcall(profiles,self); return ok and result or {} end
local matches=CS.FilterMatchesText
function CS:FilterMatchesText(rule,value,record)
 if rule and rule.pratBodyOnly==true then
  if not record or record.event=="CS_MIRROR" then return false end
  value=F.Plain(record.rawText or value)
 end
 return matches(self,rule,value,record)
end
local validate=CS.ValidateProfile
function CS:ValidateProfile(data)
 local p,err=validate(self,data); if not p then return nil,err end
 for _,rule in ipairs(p.filters or {}) do if rule.pratBodyOnly~=nil and type(rule.pratBodyOnly)~="boolean" then return nil,"Invalid imported rule scope" end end
 return p
end
function CS:FormatPratImportPlan(plan)
 local out={"Prat profile: "..plan.source,"Source window: "..plan.frame,"Destination: new CS profile; current profile remains active.","", "SOURCE MODULES"}
 for _,id in ipairs(F.Keys(plan.modules)) do out[#out+1]="- "..id..": "..plan.modules[id] end
 out[#out+1]=""; out[#out+1]="MAPPED ("..#plan.mapped..")"
 for _,s in ipairs(plan.mapped) do out[#out+1]="- "..s end
 out[#out+1]=""; out[#out+1]="SKIPPED / REVIEW"
 for _,s in ipairs(plan.skipped) do out[#out+1]="- "..s end
 out[#out+1]=""; out[#out+1]="Prat is read only. Imported profiles contain no Prat chat/history text. Fonts supplied by Prat still need its installed files, even after disabling it."
 return table.concat(out,"\n")
end
function CS:ImportPratProfile(name,source,frame,selection)
 name=F.Trim(name); if name=="" or #name>48 or name:find("[|%c]") then return nil,"Use a new profile name of 1 to 48 characters." end
 if ChatSmithingDB.profiles[name] then return nil,"Choose a new name; existing profiles are never overwritten." end
 local plan,err=self:BuildPratImportPlan(source,frame,selection); if not plan then return nil,err end
 if #plan.mapped==0 then return nil,"No supported settings selected. Preview the migration report." end
 ChatSmithingDB.profiles[name]=plan.settings; self.pratLastImportReport=self:FormatPratImportPlan(plan); self.forgeSelection.profiles=name
 return name
end
local manager=CS.ForgeManagerRows
function CS:ForgeManagerRows(page)
 local out=manager(self,page); if page~="profiles" then return out end
 local state=self.pratImportState; local choices=self:GetPratImportProfiles()
 if state.profile=="" and #choices>0 then state.profile=get(get(_G.Prat3DB,"profileKeys",{}),self:GetCharacterKey(),choices[1].value) end
 local section="Import from Prat"
 out[#out+1]={kind="info",label="Prat migration",section=section,desc="Enable Prat for one reload to expose its profiles. Preview supported settings, create a new CS profile, then use Apply selected profile. Neither source nor current profile is overwritten."}
 out[#out+1]={kind="select",label="Prat source profile",section=section,noApply=true,get=function() return state.profile end,set=function(_,v) state.profile=v end,values=function() return CS:GetPratImportProfiles() end}
 local frames={}; for i=1,(NUM_CHAT_WINDOWS or 7) do
  local label="ChatFrame"..i
  if GetChatWindowInfo then local ok,name=pcall(GetChatWindowInfo,i); if ok and text(name,80) and name~="" then label=name.." ("..i..")" end end
  frames[#frames+1]={label=label,value="ChatFrame"..i}
 end
 out[#out+1]={kind="select",label="Prat source window",section=section,noApply=true,desc="Font size, timestamp visibility, fading and alignment can differ by window.",get=function() return state.frame end,set=function(_,v) state.frame=v end,values=frames}
 local function destination() return state.destination or ("Prat - "..state.profile):sub(1,48) end
 out[#out+1]={kind="text",label="New CS profile name",section=section,noApply=true,maxLength=48,get=destination,set=function(_,v) state.destination=v end}
 for _,group in ipairs(groups) do local id,label=group[1],group[2]; out[#out+1]={kind="toggle",label=label,section=section,noApply=true,get=function() return state.groups[id] end,set=function(_,v) state.groups[id]=v end} end
 out[#out+1]={kind="action",label="Preview Prat migration",section=section,run=function() local plan,err=CS:BuildPratImportPlan(state.profile,state.frame,state.groups); if plan then CS:ShowForgeText("Prat migration preview",CS:FormatPratImportPlan(plan),true) else CS:ForgeStatus(err,false) end end}
 out[#out+1]={kind="action",label="Create profile from Prat",section=section,desc="Creates only; use Apply selected profile when ready.",run=function() local name,err=CS:ImportPratProfile(destination(),state.profile,state.frame,state.groups); CS:ForgeStatus(name and ("Created "..name..". Use Apply selected profile to switch.") or err,not not name); CS:RefreshControlCenter() end}
 return out
end
