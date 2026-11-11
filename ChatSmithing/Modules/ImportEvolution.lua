-- Deterministic additions to the read-only Prat migration preview.
local CS,F=ChatSmithing,ChatSmithing.Forge
local function get(t,k) if type(t)=="table" then return rawget(t,k) end;return nil end
local function value(t,key,frame) local v=get(t,key);if type(v)=="table" then local item=rawget(v,frame);if item==nil then item=rawget(v,"*") end;return item end;return v end
local function color(c)
 if type(c)~="table" then return end
 local r,g,b=get(c,"r") or get(c,1),get(c,"g") or get(c,2),get(c,"b") or get(c,3)
 for _,n in ipairs({r,g,b}) do if type(n)~="number" or n~=n or n<0 or n>1 then return end end
 if not r or not g or not b then return end
 return string.format("%02x%02x%02x",math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5))
end
local build=CS.BuildPratImportPlan
function CS:BuildPratImportPlan(name,frame,selection,source)
 local plan,err=build(self,name,frame,selection,source);if not plan then return nil,err end
 local root=source or Prat3DB;local namespaces=get(root,"namespaces") or {};local sourceProfile=get(get(root,"profiles"),name) or {}
 local groups=selection or self.pratImportState.groups;local imported={}
 local function module(id)
  local m=get(get(get(namespaces,"Prat_"..id),"profiles"),name) or {};local state=get(get(sourceProfile,"modules"),id)
  if get(m,"on")==false or state==1 or state==2 or state==4 then return {} end
  return m
 end
 local function put(path,v,label)
  if v==nil then return end;F.SetPath(plan.settings,path,v);plan.mapped[#plan.mapped+1]=(label or path).." = "..tostring(v);return true
 end
 local function boolean(path,v,label) if type(v)=="boolean" then return put(path,v,label) end end
 local function number(path,v,lo,hi,label) if type(v)=="number" and v==v and v~=math.huge and v~=-math.huge then return put(path,F.Clamp(v,lo,hi),label) end end
 local function str(path,v,limit,label) if type(v)=="string" and #v<=(limit or 100) and not v:find("[|%c]") then return put(path,v,label) end end
 local function hex(path,v,label) local c=color(v);if c then return put(path,c,label) end end
 local function media(kind,v)
  if type(v)~="string" or #v>512 then return end
  for _,item in ipairs(self:GetConfigMedia(kind)) do if item.value==v or item.label==v then return item.value end end
  if v:find("[\\/]") and not v:find("[|%c]") then return v end
 end
 if groups.text then
  local font=module("Font");boolean("forge.appearance.monochrome",get(font,"monochrome"),"Monochrome font")
  if get(font,"monochrome")~=nil then imported.Font=true;boolean("forge.appearance.shadowEnabled",get(font,"monochrome"),"Font shadow override") end
  hex("forge.appearance.shadowColor",get(font,"shadowcolor"),"Font shadow color");number("forge.appearance.shadowOpacity",get(get(font,"shadowcolor"),"a"),0,1,"Font shadow opacity")
  local time=module("Timestamps")
  if type(get(time,"localtime"))=="boolean" then put("forge.evolution.formatting.clock",get(time,"localtime") and "local" or "server","Timestamp clock");imported.Timestamps=true end
  if type(get(time,"colortimestamp"))=="boolean" then put("forge.evolution.formatting.timestampInherit",not get(time,"colortimestamp"),"Timestamp inherits message color") end
  local achievements=module("Achievements");boolean("forge.evolution.formatting.achievementDate",get(achievements,"showCompletedDate"),"Own achievement date");boolean("forge.evolution.formatting.grats",get(achievements,"showGratsLink"),"Achievement Grats links")
  -- Prat custom Grats substitution syntax is different; never guess a conversion.
  if get(achievements,"customGratsText") then plan.skipped[#plan.skipped+1]="Achievements custom reply: review source tokens and choose CS $name/$achievement text; no automatic send was enabled." end
  local fade=module("Fading");boolean("forge.appearance.fading",value(fade,"textfade",frame),"View fading");number("forge.appearance.timeVisible",get(fade,"duration"),1,3600,"Fade hold seconds")
 end
 if groups.channels then
  local url=module("UrlCopy");boolean("forge.formats.urlBrackets",get(url,"bracket"),"URL brackets");boolean("forge.formats.urlColorEnabled",get(url,"colorurl"),"Independent URL color");hex("forge.formats.urlColor",get(url,"color"),"URL color")
  if type(get(url,"popup"))=="boolean" then put("forge.evolution.formatting.urlInsert",not get(url,"popup"),"Direct URL insertion") end
  local channel=module("ChannelNames");boolean("forge.formats.channelSpace",get(channel,"space"),"Channel gap");boolean("forge.formats.playerColon",get(channel,"colon"),"Player header colon")
 end
 if groups.names then
  local alts=module("AltNames");local positions={LEFT="left",RIGHT="right",REPLACE="replace"};put("forge.evolution.identity.mainPosition",positions[get(alts,"mainpos")],"Main-name position")
  boolean("forge.evolution.identity.noClobber",get(alts,"noclobber"),"Keep existing alt mappings");boolean("forge.evolution.identity.tooltipMain",get(alts,"tooltip_showmain"),"Main-name tooltip");boolean("forge.evolution.identity.tooltipAlts",get(alts,"tooltip_showalts"),"Alt-name tooltip");boolean("forge.evolution.identity.discovery",get(alts,"autoguildalts"),"Guild-note discovery")
  local altHex=get(alts,"maincolour");if type(altHex)=="string" and altHex:match("^%x%x%x%x%x%x$") then put("forge.evolution.identity.altHex",altHex:lower(),"Alt label color");put("forge.evolution.identity.altColor","custom","Alt label coloring") end
  local names=module("PlayerNames");local level={PLAYER="player",CHANNEL="channel",DIFFICULTY="difficulty"};put("forge.evolution.identity.levelColor",level[get(names,"levelcolor")],"Level color source")
  local server=module("ServerNames");if get(server,"randomclr")~=nil then boolean("forge.evolution.identity.realmColor",get(server,"randomclr"),"Realm colors") end
 end
 if groups.history then
  local copy=module("CopyChat");boolean("forge.evolution.formatting.copyTimestamps",get(copy,"copytimestamps"),"Copy timestamps")
  local history=module("History");number("forge.evolution.memory.sentLimit",get(history,"maxlines"),1,500,"Sent history capacity");number("forge.evolution.memory.ageHours",get(history,"scrollbackduration"),0,8760,"Saved history age hours");boolean("forge.evolution.memory.replayLoginSpam",get(history,"removespam"),"Remove notices on replay")
  local bubble=module("Bubbles");boolean("forge.evolution.bubbles.format",get(bubble,"format"),"Bubble formatting");boolean("forge.evolution.bubbles.transparent",get(bubble,"transparent"),"Bubble background transparency");boolean("forge.compat.bubbleIcons",get(bubble,"icons"),"Bubble raid icons");number("forge.compat.bubbleSize",get(bubble,"fontsize"),4,100,"Bubble font size")
  local tabs=module("ChatTabs");boolean("forge.evolution.presentation.tabTextures",get(tabs,"showtabtextures"),"Tab backgrounds")
  local id=plan.settings.frame.activeTab;local presentation=plan.settings.forge.evolution.presentation
  if id and plan.settings.tabs[id] and presentation then
   local side=module("SideTabs");local t=presentation.tabStyles[id] or {};presentation.tabStyles[id]=t
   local function tabnum(key,v,lo,hi) if type(v)=="number" and v==v then t.enabled=true;t[key]=F.Clamp(v,lo,hi);plan.mapped[#plan.mapped+1]="Tab "..key.." = "..tostring(t[key]) end end
   tabnum("height",get(side,"tabheight"),12,120);tabnum("gap",get(side,"spacing"),0,30);tabnum("scale",get(side,"tabscale"),.5,3);tabnum("offsetX",get(side,"xoffset"),-500,500);tabnum("offsetY",get(side,"yoffset"),-500,500);local size=get(side,"fontsize");if type(size)=="number" and size>0 then tabnum("fontSize",size,4,100) end
   local font=media("font",get(side,"fontface"));if font then t.font=font;t.enabled=true end
   if type(get(side,"normalizeuiscale"))=="boolean" then t.normalizeScale=get(side,"normalizeuiscale");t.enabled=true end
   local tint=color(get(side,"fontcolor"));if tint then t.textColor=tint;t.textAlpha=get(get(side,"fontcolor"),"a") or 1;t.enabled=true end
   if type(get(side,"labelsenabled"))=="boolean" and get(side,"labelsenabled") then local mode=value(side,"labelmode",frame);if mode=="shape" then local shape=value(side,"labelshape",frame);t.shape=shape=="CIRCLE" and "circle" or "square";t.enabled=true end end
   local alert=value(tabs,"highlighttabs",frame);if type(alert)=="table" then t.enabled=true;if type(get(alert,"flash"))=="boolean" then t.flash=get(alert,"flash") end;t.alertBorder=color(get(alert,"flashcolor")) or t.alertBorder;t.alertText=color(get(alert,"fontcolor")) or t.alertText end
   if type(get(tabs,"foreveralert"))=="boolean" then t.forever=get(tabs,"foreveralert");t.enabled=true end;tabnum("duration",get(tabs,"alerttimeout"),0,3600)
   tabnum("fontSize",get(tabs,"tabfontsize"),4,100)
  end
 end
 if groups.input and plan.settings.forge.evolution.editor then
  local edit=module("Editbox");str("forge.evolution.editor.font",media("font",get(edit,"font")),512,"Editor font");str("forge.evolution.editor.background",media("background",get(edit,"background")),512,"Editor background");str("forge.evolution.editor.border",media("border",get(edit,"border")),512,"Editor border")
  for _,spec in ipairs({{"inset",0,30},{"edgeSize",1,40},{"tileSize",1,128}}) do number("forge.evolution.editor."..spec[1],get(edit,spec[1]),spec[2],spec[3],"Editor "..spec[1]) end
  hex("forge.evolution.editor.fill",get(edit,"backgroundColor"),"Editor fill");number("forge.evolution.editor.alpha",get(get(edit,"backgroundColor"),"a"),0,1,"Editor opacity");hex("forge.evolution.editor.borderColor",get(edit,"borderColor"),"Editor border color")
  local attach={TOP="top",BOTTOM="bottom",FREE="free"};put("forge.evolution.editor.attachment",attach[get(edit,"attach")],"Editor attachment")
  if type(get(edit,"useAltKey"))=="boolean" then put("forge.evolution.editor.altArrows",get(edit,"useAltKey") and "history" or "plainhistory","History arrow modifier") end
 end
 if (groups.text or groups.layout) and plan.settings.forge.evolution.presentation then
  local scroll=module("Scroll");number("forge.appearance.scrollLines",get(scroll,"normscrollspeed"),1,50,"Wheel lines")
  local main=plan.settings.forge.evolution.presentation.views.main
  if not main then
   main={enabled=false,align=plan.settings.frame.messageAlign or "LEFT",eventNames=plan.settings.forge.formats.showEventNames}
   for _,key in ipairs({"font","size","outline","spacing","paragraph","fading","timeVisible","fadeDuration","monochrome","shadowEnabled","shadowColor","shadowOpacity","shadowX","shadowY"}) do main[key]=plan.settings.forge.appearance[key] end
   plan.settings.forge.evolution.presentation.views.main=main
  end
  local changed=false
  local wheel=value(scroll,"mousewheel",frame);if type(wheel)=="boolean" then main.scrollEnabled=wheel;changed=true end
  local speed=get(scroll,"ctrlscrollspeed");if type(speed)=="number" and speed==speed then main.scrollModified=F.Clamp(speed,1,100);changed=true end
  if value(scroll,"lowdown",frame)==true and type(get(scroll,"lowdowndelay"))=="number" then main.returnDelay=F.Clamp(get(scroll,"lowdowndelay"),0,3600);changed=true end
  if changed then main.enabled=true;put("forge.evolution.presentation.wheelPolicy","prat","Prat wheel modifiers") end
 end
 if imported.Font or imported.Timestamps then
  local kept={};for _,note in ipairs(plan.skipped) do
   if not (imported.Font and note:find("Font: shadow styling",1,true)) and not (imported.Timestamps and note:find("Timestamps: server-clock",1,true)) and not (imported.Timestamps and note:find("Inherited timestamp color",1,true)) then kept[#kept+1]=note end
  end;plan.skipped=kept
 end
 plan.skipped[#plan.skipped+1]="Native window snapshots, pane topology, external private state and executable replacement code require separate deliberate setup; they are never restored or executed by migration."
 local checked,why=self:ValidateProfile(plan.settings);if not checked then return nil,"Advanced migration validation failed: "..tostring(why) end
 plan.settings=checked;return plan
end

-- Read native windows into plain data, then append tabs to the active CS profile.
-- No native setter, subscription change, channel join or EEN restore is used.
do
local function finite(v,lo,hi) return type(v)=="number" and v==v and v>=lo and v<=hi end
local function safe(v,n) return type(v)=="string" and #v<=n and not v:find("[|%c]") end
local function on(v) return v==true or type(v)=="number" and v>0 end
local function read(fn,...)
 if type(fn)~="function" then return nil end
 local args={...};local ok,result=pcall(function() return {fn(unpack(args))} end)
 return ok and result or nil
end
local aliases={SYSTEM_NOMENU="SYSTEM",MONSTER_BOSS_EMOTE="RAID_BOSS_EMOTE",MONSTER_BOSS_WHISPER="RAID_BOSS_WHISPER",BG_HORDE="BG_SYSTEM_HORDE",BG_ALLIANCE="BG_SYSTEM_ALLIANCE",BG_NEUTRAL="BG_SYSTEM_NEUTRAL",AFK="WHISPER",DND="WHISPER",BN_WHISPER_INFORM="BN_WHISPER"}
CS.nativeImportState={appearance=true,combat=true}
function CS:CaptureNativeChatSettings()
 if type(GetChatWindowInfo)~="function" or type(GetChatWindowMessages)~="function" or type(GetChatWindowChannels)~="function" then return nil,"This client does not expose native chat-window settings." end
 local snapshot={windows={},colors={}}
 for key,info in pairs(ChatTypeInfo or {}) do
  if safe(key,80) and type(info)=="table" then
   local hex=color(info)
   if hex then snapshot.colors[key]={hex=hex,classes=on(info.colorNameByClass)} end
  end
 end
 local dockOrder={};local dock=GENERAL_CHAT_DOCK
 local dockFrames=dock and dock.DOCKED_CHAT_FRAMES
 if type(dockFrames)~="table" and dock then local result=read(FCFDock_GetChatFrames,dock);dockFrames=result and result[1] end
 if type(dockFrames)~="table" then dockFrames=DOCKED_CHAT_FRAMES end
 if type(dockFrames)=="table" then
  for index,frame in ipairs(dockFrames) do
   if index>10 then break end
   local result=frame and read(frame.GetID,frame);local id=result and result[1]
   if finite(id,1,10) and id%1==0 and frame==_G["ChatFrame"..id] then dockOrder[id]=index end
  end
 end
 -- The client has ten persistent slots even if another add-on changes its count.
 for id=1,10 do
  local info=read(GetChatWindowInfo,id)
  if not info then return nil,"Could not read native chat window "..id..". Try again after loading finishes." end
  -- Native inactive visibility can be nil. Default unpack loses fields after
  -- that hole, including the ninth (docked) return value on original Lua 5.1.
  local name,size,r,g,b,a,shown,locked,docked=unpack(info,1,10)
  local frame=_G["ChatFrame"..id];local tab=_G["ChatFrame"..id.."Tab"]
  local visible=tab and read(tab.IsVisible,tab);local frameShown=frame and read(frame.IsShown,frame)
  if dockOrder[id] or frame and on(frame.isDocked) or on(shown) or on(docked) or frameShown and on(frameShown[1]) or safe(name,80) and name~="" and visible and on(visible[1]) then
   local groups,channels=read(GetChatWindowMessages,id),read(GetChatWindowChannels,id)
   if not groups or not channels then return nil,"Could not read subscriptions for native chat window "..id.."." end
   local font=frame and read(frame.GetFont,frame)
   local width=frame and read(frame.GetWidth,frame);local height=frame and read(frame.GetHeight,frame)
   local align=frame and read(frame.GetJustifyH,frame)
   local w={id=id,name=name,size=font and font[2] or size,font=font and font[1],outline=font and font[3],groups=groups,channels={},order=dockOrder[id] or (finite(docked,1,100) and docked or 100+id),combat=frame and self:IsNativeCombatFrame(frame) or false,locked=on(locked),width=width and width[1],height=height and height[1],align=align and align[1],background=color({r=r,g=g,b=b}),alpha=a}
   -- Original 30300 returns (channel name, zone-channel ID) pairs, not names only.
   for _,channel in ipairs(channels) do
    if safe(channel,100) and channel~="" then
     local key=self:TabChannelKey(channel);local number=read(GetChannelName,channel)
     local native=number and finite(number[1],1,10) and snapshot.colors["CHANNEL"..number[1]]
     w.channels[#w.channels+1]={name=key,hex=native and native.hex,classes=native and native.classes or false}
    end
   end
   snapshot.windows[#snapshot.windows+1]=w
  end
 end
 if #snapshot.windows==0 then return nil,"No open or docked Blizzard chat windows were found." end
 return snapshot
end
function CS:BuildNativeChatImportPlan(snapshot,options)
 if snapshot==nil then local why;snapshot,why=self:CaptureNativeChatSettings();if not snapshot then return nil,why end end
 if type(snapshot)~="table" or type(snapshot.windows)~="table" or #snapshot.windows>10 or type(snapshot.colors)~="table" then return nil,"Invalid native chat snapshot." end
 options=options or self.nativeImportState
 local p=F.Copy(self.db);p.tabsInitialized=true
 local evolution=p.forge.evolution or {};p.forge.evolution=evolution
 local plan={settings=p,windows={},skipped={},source="Blizzard chat"};local selected,seen,known={}, {},{}
 local maxOrder=0
 for _,tab in pairs(p.tabs) do local order=tab.order or 999;if finite(order,0,1e12) then maxOrder=math.max(maxOrder,order) end end
 for _,section in ipairs(self.chatGroupSections) do for _,entry in ipairs(section[2]) do known[entry[1]]=true end end
 known.CHANNEL_MESSAGES=true
 for index,w in pairs(snapshot.windows) do
  if type(index)~="number" or index%1~=0 or index<1 or index>#snapshot.windows or type(w)~="table" or not finite(w.id,1,10) or w.id%1~=0 or seen[w.id] or not safe(w.name,80) or w.name=="" or type(w.groups)~="table" or #w.groups>100 or type(w.channels)~="table" or #w.channels>20 then return nil,"Invalid native chat window." end
  seen[w.id]=true
  if w.combat and (options.combat==false or not self:IsEvolutionModuleAvailable("CombatEngine")) then
   plan.skipped[#plan.skipped+1]=w.name..": native combat tab skipped. Enable Detailed combat view under Integration > Feature modules, reload, then import with Include combat log enabled."
  else selected[#selected+1]=w end
 end
 table.sort(selected,function(a,b) local x=finite(a.order,1,1000) and a.order or a.id;local y=finite(b.order,1,1000) and b.order or b.id;return x==y and a.id<b.id or x<y end)
 for order,w in ipairs(selected) do
  local stem="blizzard_"..w.id;local id=stem;local suffix=1
  while p.tabs[id] do suffix=suffix+1;id=stem.."_"..suffix end
  local route={custom=true,categories={},groupEnabled={},groupColors={},groupClasses={},channelEnabled={},channelColors={},channelClasses={}}
  for group in pairs(known) do route.groupEnabled[group]=false end
  local nativeGroups={}
  for _,group in ipairs(w.groups) do
   if not safe(group,80) then return nil,"Invalid native message category." end
   nativeGroups[group]=true;local key=aliases[group] or group
   if known[key] then
    route.groupEnabled[key]=true;local tint=snapshot.colors[key]
    if type(tint)=="table" and safe(tint.hex,6) and tint.hex:match("^%x%x%x%x%x%x$") then route.groupColors[key]=tint.hex;route.groupClasses[key]=tint.classes==true end
   else plan.skipped[#plan.skipped+1]=w.name..": unsupported native category "..group end
  end
  if not nativeGroups.WHISPER and (nativeGroups.AFK or nativeGroups.DND) then plan.skipped[#plan.skipped+1]=w.name..": AFK/DND share CS's Whisper category; other whispers are included. Review Message categories if needed." end
  for _,channel in ipairs(w.channels) do
   if type(channel)~="table" or not safe(channel.name,100) or channel.name=="" then return nil,"Invalid native channel subscription." end
   local key=self:TabChannelKey(channel.name);route.channelEnabled[key]=true
   if safe(channel.hex,6) and channel.hex:match("^%x%x%x%x%x%x$") then route.channelColors[key]=channel.hex end
   if type(channel.classes)=="boolean" then route.channelClasses[key]=channel.classes end
  end
  p.tabs[id]={name=w.name,order=maxOrder+order,shown=true,custom=true,routing=route}
  if w.combat then
   p.tabs[id].kind="combat";evolution.combat.tabProfiles[id]={preset="everything",profile="all"};evolution.combat.enabled=true
   plan.skipped[#plan.skipped+1]=w.name..": uses CS's independent combat presets. Blizzard's custom combat filters and old combat messages are not translated."
  end
  if options.appearance~=false and evolution.presentation then
   local view={enabled=true}
   if safe(w.font,260) then view.font=w.font end
   if finite(w.size,4,100) then view.size=w.size end
   if w.outline=="" or w.outline=="OUTLINE" or w.outline=="THICKOUTLINE" then view.outline=w.outline end
   if w.align=="LEFT" or w.align=="CENTER" or w.align=="RIGHT" then view.align=w.align end
   evolution.presentation.tabs[id]=view
  end
  plan.windows[#plan.windows+1]={id=id,nativeID=w.id,name=w.name,combat=w.combat==true,groups=#w.groups,channels=#w.channels}
 end
 if #selected==0 then return nil,"No ordinary chat tabs are available with these import options." end
 if options.appearance~=false and not evolution.presentation then plan.skipped[#plan.skipped+1]="Native tab fonts require Detailed view styles; imported tabs use the existing CS font until that module is enabled." end
 plan.skipped[#plan.skipped+1]="Adds tabs after your existing tabs in the current profile. Existing tabs, messages, panes and global appearance stay as configured. Same-name tabs coexist; repeating Import adds another set. Native chat history is not transferred."
 plan.skipped[#plan.skipped+1]="Direct add-on prints follow CS's System category. Prat-specific label/format options use the separate Prat importer. Fonts provided by another add-on still require its installed files."
 local checked,why=self:ValidateProfile(p);if not checked then return nil,"Native chat import validation failed: "..tostring(why) end
 plan.settings=checked;return plan
end
function CS:FormatNativeChatImportPlan(plan)
 local out={"Blizzard chat -> append tabs to current CS profile","Existing tabs are kept, including tabs with the same name. Original chat settings are read only.","","TABS TO ADD ("..#plan.windows..")"}
 for index,w in ipairs(plan.windows) do out[#out+1]=index..". "..w.name.." (native window "..w.nativeID..") / "..(w.combat and "independent combat log" or w.groups.." message categories / "..w.channels.." channels") end
 out[#out+1]="";out[#out+1]="REVIEW"
 for _,note in ipairs(plan.skipped) do out[#out+1]="- "..note end
 return table.concat(out,"\n")
end
function CS:ImportNativeChatTabs()
 if InCombatLockdown and InCombatLockdown() then return nil,"Import tabs after combat." end
 local plan,why=self:BuildNativeChatImportPlan();if not plan then return nil,why end
 -- Only additions are committed. Existing tab/config/buffer identities are kept;
 -- applying an entire profile would reset unrelated state and active views.
 local target=self.forge.evolution;local prepared=plan.settings.forge.evolution;local combat=false
 for _,w in ipairs(plan.windows) do
  local id=w.id;self.db.tabs[id]=plan.settings.tabs[id];self.messages[id]={};self.unread[id]=0
  if self.watchUnread then self.watchUnread[id]=0 end
  if prepared.presentation and prepared.presentation.tabs[id] then target.presentation.tabs[id]=prepared.presentation.tabs[id] end
  if w.combat then
   target.combat.tabProfiles[id]=prepared.combat.tabProfiles[id];target.combat.enabled=true;combat=true
  end
 end
 self.db.tabsInitialized=true;self.nativeLastImportReport=self:FormatNativeChatImportPlan(plan)
 self:RebuildTabs();self:LayoutMainWindow();self:RefreshControlCenter()
 if combat then self:UpdateEvolutionCombatCollector() end
 return #plan.windows
end
local labels={"Blizzard chat tabs","Copy native tab fonts","Include native combat log tab","Preview Blizzard chat import","Import tabs from Blizzard chat"}
for _,label in ipairs(labels) do CS.configPlacement["tabs|"..label]={page="tabs",section="Import from Blizzard chat"} end
local manager=CS.ForgeManagerRows
function CS:ForgeManagerRows(page)
 local out=manager(self,page);if page~="tabs" then return out end
 local state=self.nativeImportState;local section="Import from Blizzard chat"
 out[#out+1]={kind="info",label=labels[1],section=section,desc="Add this character's native chat tabs, category/channel choices and colors to your current CS profile. Existing tabs are kept, even with the same name. Repeating Import adds another set."}
 for _,item in ipairs({{2,"appearance","Copies fonts into imported tabs only. Requires Detailed view styles. Your shared CS font and window appearance stay as configured."},{3,"combat","Uses CS's own Everything/Self/Kills presets when Detailed combat view is enabled. Custom Blizzard combat filters are reported as untranslated."}}) do
  local label,key,desc=labels[item[1]],item[2],item[3]
  out[#out+1]={kind="toggle",label=label,section=section,noApply=true,get=function() return state[key] end,set=function(_,v) state[key]=v end,desc=desc}
 end
 out[#out+1]={kind="action",label=labels[4],section=section,run=function() local p,why=CS:BuildNativeChatImportPlan();if p then CS:ShowForgeText("Blizzard chat import preview",CS:FormatNativeChatImportPlan(p),true) else CS:ForgeStatus(why,false) end end}
 out[#out+1]={kind="action",label=labels[5],section=section,desc="Append new tabs to the current CS profile. Existing same-name tabs are not overwritten.",run=function() local count,why=CS:ImportNativeChatTabs();CS:ForgeStatus(count and ("Added "..count.." tabs to the current profile.") or why,not not count) end}
 return out
end
CS:RegisterEvolutionCommand("importblizz",function(self,args)
 local command=F.Trim(args)
 if command=="add" then local result,why=self:ImportNativeChatTabs();self:ForgeStatus(result and ("Added "..result.." tabs to the current profile.") or why,not not result);return result,why end
 if command~="" and command~="preview" then return self:ForgeStatus("Use /cs importblizz preview or /cs importblizz add",false) end
 local plan,why=self:BuildNativeChatImportPlan();if plan then self:ShowForgeText("Blizzard chat import preview",self:FormatNativeChatImportPlan(plan),true);return plan end
 self:ForgeStatus(why,false)
end,"/cs importblizz preview: preview native tabs to add to the current CS profile\n/cs importblizz add: append native tabs without overwriting existing tabs")
end
