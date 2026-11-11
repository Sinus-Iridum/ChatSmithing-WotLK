-- Optional formatting preserves original hyperlink payloads and capture-time stamps.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionLoader("FormattingPlus",function()
CS:RegisterEvolution("formatting",{clock="local",timePreset="legacy",datePreset="none",copyTimestamps=true,urlInsert=false,itemsSplit=false,itemLevel=false,itemType=false,achievementDate=false,grats=false,gratsLabel="Grats",gratsText="Grats, $name!",timestampInherit=false},function(c)
 if not CS:EvolutionChoice(c.clock,{"local","server"}) or not CS:EvolutionChoice(c.timePreset,{"legacy","24h","24h-seconds","12h","12h-seconds"}) or not CS:EvolutionChoice(c.datePreset,{"none","iso","day-month","month-day"}) then return nil,"Invalid timestamp preset" end
 if type(c.gratsText)~="string" or #c.gratsText>220 or c.gratsText:find("[|\r\n]") or type(c.gratsLabel)~="string" or #c.gratsLabel>30 or c.gratsLabel:find("[|%c]") then return nil,"Invalid achievement reply" end;return true
end)
function CS:EvolutionTimestampPrefix(text,record)
 text=tostring(text or "");local prefix,content=text:match("^(|c%x%x%x%x%x%x%x%x(.-)|r%s*)")
 if record and record.evolutionTimestamp and text:sub(1,#record.evolutionTimestamp)==record.evolutionTimestamp then return record.evolutionTimestamp end
 local numeric=content and content:gsub("^[%[%(%{<]",""):gsub("[%]%)%}>]$","")
 if prefix and numeric and (numeric:match("^%d%d?:%d%d") or numeric:match("^%d%d%d%d[/%-%.]%d%d?[/%-%.]%d%d?%s+%d%d?:%d%d")) and not content:find("|",1,true) then return prefix,content end
 local plain=text:match("^(%[%d[%d%s:/%.%-APMapm]+%]%s*)");return plain,plain
end
function CS:StripEvolutionTimestamp(text,record) local prefix=self:EvolutionTimestampPrefix(text,record);return prefix and tostring(text):sub(#prefix+1) or text end
function CS:EvolutionMessageHex(record)
 if type(record)=="table" then local rgb=record.nativeBaseRGB or record.rgb;if rgb then return string.format("%02x%02x%02x",(rgb.r or 1)*255,(rgb.g or 1)*255,(rgb.b or 1)*255) end;local hex=tostring(record.renderHex or record.addMessageHex or ""):match("(%x%x%x%x%x%x)$");if hex then return hex end;local info=ChatTypeInfo and ChatTypeInfo[tostring(record.event):gsub("^CHAT_MSG_","")];if info then return string.format("%02x%02x%02x",info.r*255,info.g*255,info.b*255) end end
 return "ffffff"
end
local timestamp=CS.ForgeTimestamp
function CS:ForgeTimestamp()
 if not self.forge then return timestamp(self) end
 local c=self:GetEvolution("formatting");if self.frameDB.timestampMode=="off" then return "" end
 if c.clock=="local" and c.timePreset=="legacy" and c.datePreset=="none" then return timestamp(self) end
 local stamp;local formats={['24h']="%H:%M",['24h-seconds']="%H:%M:%S",['12h']="%I:%M %p",['12h-seconds']="%I:%M:%S %p"}
 if c.clock=="server" then
  -- Original GetGameTime reports hour/minute only: never synthesize server date/seconds.
  if not GetGameTime then return timestamp(self) end
  local h,m=GetGameTime();if type(h)~="number" or type(m)~="number" then return timestamp(self) end
  if c.timePreset=="12h" or c.timePreset=="12h-seconds" then stamp=string.format("%02d:%02d %s",(h+11)%12+1,m,h>=12 and "PM" or "AM") else stamp=string.format("%02d:%02d",h,m) end
 else
  local pattern=formats[c.timePreset] or (self.frameDB.timestampMode=="minutes" and "%H:%M" or "%H:%M:%S")
  local dates={iso="%Y-%m-%d ",['day-month']="%d/%m ",['month-day']="%m/%d "};stamp=date((dates[c.datePreset] or "")..pattern)
 end
 local o=self.forge.formats;if o.timestampBrackets then stamp="["..stamp.."]" end
 return "|cff"..F.Hex(o.timestampColor,"888888")..stamp.."|r"..(o.timestampSpace and " " or "")
end
function CS:EvolutionBBCode(text,base)
 text=tostring(text or "");local out,open={},false;local pos=1
 -- Parse escaped pipes before format tokens. Literal diagnostic codes must stay
 -- copyable; link payloads/textures are omitted while label colors are retained.
 base=type(base)=="string" and base:match("^%x%x%x%x%x%x$") or nil
 if base then out[#out+1]="[color=#"..base.."]";open=true end
 while pos<=#text do
  local pipe=text:find("|",pos,true)
  if not pipe then out[#out+1]=text:sub(pos);break
  elseif pipe>pos then out[#out+1]=text:sub(pos,pipe-1);pos=pipe
  else
   local token=text:sub(pos,pos+1);local hex=text:sub(pos,pos+9):match("^|c%x%x(%x%x%x%x%x%x)$")
   if token=="||" then out[#out+1]="|";pos=pos+2
   elseif hex or token=="|r" then
    if open then out[#out+1]="[/color]";open=false end
    local color=hex or base;if color then out[#out+1]="[color=#"..color.."]";open=true end
    pos=pos+(hex and 10 or 2)
   elseif token=="|H" or token=="|T" then
    local last=text:find(token=="|H" and "|h" or "|t",pos+2,true)
    if last then pos=last+2 else out[#out+1]="|";pos=pos+1 end
   elseif token=="|h" then pos=pos+2
   else out[#out+1]="|";pos=pos+1 end
  end
 end
 if open then out[#out+1]="[/color]" end;return table.concat(out)
end
local render=CS.GetRenderableLine
function CS:GetRenderableLine(record,tabId)
 if not self.forge then return render(self,record,tabId) end
 local c=self:GetEvolution("formatting");local compat=self.forge.compat;local old=compat.itemDetails
 if c.itemsSplit then compat.itemDetails=false end
 local ok,text=pcall(render,self,record,tabId);compat.itemDetails=old;if not ok then error(text) end
 if c.itemsSplit and (c.itemLevel or c.itemType) and GetItemInfo then text=text:gsub("(|Hitem:(%d+)[^|]*|h.-|h)",function(link,id) local n,_,_,level,_,kind,subtype=GetItemInfo(tonumber(id));if not n then return link end;local details={};if c.itemLevel and level then details[#details+1]=tostring(level) end;if c.itemType then details[#details+1]=tostring(subtype or kind or "") end;return link.." |cff999999("..table.concat(details," ")..")|r" end) end
 if (c.achievementDate or c.grats) and type(record)=="table" and (record.event=="CHAT_MSG_ACHIEVEMENT" or record.event=="CHAT_MSG_GUILD_ACHIEVEMENT") then
  text=text:gsub("(|Hachievement:(%d+)[^|]*|h.-|h)",function(link,id)
   local suffix="";if c.achievementDate and GetAchievementInfo then local _,_,_,done,month,day,year=GetAchievementInfo(tonumber(id));if done and month and day and year then suffix=suffix..string.format(" |cff999999(earned %04d-%02d-%02d)|r",year<100 and year+2000 or year,month,day) end end
   if c.grats and type(record.author)=="string" and record.author~="" and not record.author:find("[|%c%s:]") then
    self.evolutionGrats=self.evolutionGrats or {};self.evolutionGratsOrder=self.evolutionGratsOrder or {};local token=tostring(record.messageId or record.createdAt or "").."-"..id
    if not self.evolutionGrats[token] then self.evolutionGratsOrder[#self.evolutionGratsOrder+1]=token end
    self.evolutionGrats[token]={name=record.author,id=tonumber(id)};while #self.evolutionGratsOrder>100 do self.evolutionGrats[table.remove(self.evolutionGratsOrder,1)]=nil end
    suffix=suffix.." |Hcsgrats:"..token.."|h["..c.gratsLabel.."]|h"
   end
   return link..suffix
  end)
 end
 local view=self.GetEvolutionView and self:GetEvolutionView(tabId)
 if view and type(record)=="table" and record.event then local label="|cff888888<"..record.event:gsub("^CHAT_MSG_","")..">|r ";if text:sub(1,#label)==label then text=text:sub(#label+1) end;if view.eventNames then text=label..text end end
 local eventPrefix,body=text:match("^(|cff888888<[^>]+>|r%s+)(.*)$");body=body or text;local prefix=self:EvolutionTimestampPrefix(body,record)
 if prefix then
  if view and view.timestamps==false then body=body:sub(#prefix+1)
  elseif c.timestampInherit or view and view.timestampColor=="message" then body=prefix:gsub("^|c%x%x%x%x%x%x%x%x", "|cff"..self:EvolutionMessageHex(record))..body:sub(#prefix+1)
  elseif view and view.timestampColor and view.timestampColor~="inherit" then body=prefix:gsub("^|c%x%x%x%x%x%x%x%x","|cff"..F.Hex(view.timestampColor,"888888"))..body:sub(#prefix+1) end
 end
 return (eventPrefix or "")..body
end
local hyperlink=CS.HandleChatHyperlink
function CS:HandleChatHyperlink(payload,text,button,owner)
 local token=tostring(payload or ""):match("^csgrats:(.+)$");if token then local c=self:GetEvolution("formatting");local target=self.evolutionGrats and self.evolutionGrats[token];if c.grats and target and button=="LeftButton" then local message=c.gratsText:gsub("%$name",function() return target.name end):gsub("%$achievement",function() return tostring(target.id) end);return self:SendInput("/w "..target.name.." "..message) end;return end
 return hyperlink(self,payload,text,button,owner)
end
local url=CS.ShowURLCopy
function CS:ShowURLCopy(value) if self.forge and self:GetEvolution("formatting").urlInsert then return self:InsertChatLinkText(value) end;return url(self,value) end
local transcript=CS.BuildTranscriptText
function CS:BuildTranscriptText(tabId,colored)
 local text,stats=transcript(self,tabId,colored)
 if self:GetEvolution("formatting").copyTimestamps then return text,stats end
 local lines={};for line in (text.."\n"):gmatch("([^\n]*)\n") do local stripped=self:StripEvolutionTimestamp(line);lines[#lines+1]=colored and stripped or F.Plain(stripped) end
 return table.concat(lines,"\n"),stats
end
local copy=CS.CopyForgeTab
function CS:CopyForgeTab(id,query,style)
 local cfg=self:GetEvolution("formatting");if cfg.copyTimestamps and style~="bbcode" then return copy(self,id,query) end
 id=id or self.frameDB.activeTab;query=F.Lower(F.Trim(query));local out={}
 for _,r in ipairs(self.messages[id] or {}) do
  local text=self:GetRenderableLine(r,id);if not cfg.copyTimestamps then text=self:StripEvolutionTimestamp(text,r) end
  if (not self.IsForgeRecordVisible or self:IsForgeRecordVisible(id,r)) and (query=="" or F.Lower(self:GetPlainDisplayText(text)):find(query,1,true)) then
   local red,green,blue=self:GetLineRenderRGB(r)
   local base=string.format("%02x%02x%02x",math.floor(red*255+.5),math.floor(green*255+.5),math.floor(blue*255+.5))
   out[#out+1]=style=="bbcode" and self:EvolutionBBCode(text,base) or self:GetPlainDisplayText(text)
  end
 end
 local text=table.concat(out,"\n");self:AddClipboard(text,"Tab "..tostring(self.tabNames[id]));self:ShowForgeText("Copy chat",text,true);return text
end
local journal=CS.ExportForgeJournal
function CS:ExportForgeJournal(key,query,style,session)
 local c=self:GetEvolution("formatting");if c.copyTimestamps and style~="bbcode" then return journal(self,key,query,style,session) end
 local out={};for _,r in ipairs(self:JournalEntries(key,query,session)) do local text=c.copyTimestamps and r.text or self:StripEvolutionTimestamp(r.text);local hex=r.renderHex and r.renderHex:match("(%x%x%x%x%x%x)$");if not hex and r.rgb then hex=string.format("%02x%02x%02x",r.rgb.r*255,r.rgb.g*255,r.rgb.b*255) end;text=style=="bbcode" and self:EvolutionBBCode(text,hex) or F.Plain(text);out[#out+1]=(not r.session and c.copyTimestamps and "["..tostring(r.at or "").."] " or "")..text end;return table.concat(out,"\n")
end
CS:RegisterEvolutionCommand("copybb",function(self,args) return self:CopyForgeTab(self.frameDB.activeTab,args,"bbcode") end,"copybb [search text]: copy active tab with inline colors")
CS:RegisterEvolutionRows(function(self,page)
 local rows={};local c=self:GetEvolution("formatting");local function add(label,kind,k,section,values) local d=self:EvolutionRow(label,kind,"evolution.formatting."..k,section);d.values=values;rows[#rows+1]=d;return d end;local function choices(t) local v={};for _,s in ipairs(t) do v[#v+1]={label=s,value=s} end;return v end
 if page=="timestamps" then add("Timestamp clock","select","clock","Clock and presets",choices({"local","server"}));add("Time preset","select","timePreset","Clock and presets",choices({"legacy","24h","24h-seconds","12h","12h-seconds"}));add("Date preset","select","datePreset","Clock and presets",choices({"none","iso","day-month","month-day"}));add("Timestamp follows message color","toggle","timestampInherit","Clock and presets");rows[#rows+1]={kind="info",label="Server clock precision",section="Clock and presets",desc="Original 30300 GetGameTime provides hours and minutes. Server mode omits seconds and dates; local mode supports both."}
 elseif page=="formatting" then add("Insert ordinary-click URL into input","toggle","urlInsert","URL action");for _,v in ipairs({{"Show item level","itemLevel"},{"Show item type","itemType"}}) do local field=v[2];rows[#rows+1]={kind="toggle",label=v[1],section="Item information",target=c,key=field,get=function() if c.itemsSplit then return c[field] end;return self.forge.compat.itemDetails end,set=function(_,value) if not c.itemsSplit then c.itemLevel=self.forge.compat.itemDetails;c.itemType=self.forge.compat.itemDetails;c.itemsSplit=true end;c[field]=value end,desc="Independent item detail. Existing combined preference is preserved until either switch is changed."} end
  add("Show own achievement completion date","toggle","achievementDate","Achievements");add("Show clickable Grats action","toggle","grats","Achievements");add("Grats link label","text","gratsLabel","Achievements");add("Grats reply text","text","gratsText","Achievements").desc="$name inserts the player; $achievement inserts the ID. Only clicking Grats sends a whisper through the existing sender."
 elseif page=="history" or page=="journal" then add("Include timestamps in copies","toggle","copyTimestamps","Copy formatting");rows[#rows+1]={kind="action",label="Copy active tab as inline-color BBCode",section="Copy formatting",desc="Copies retained visible messages with individual text/link-label colors.",run=function() self:CopyForgeTab(self.frameDB.activeTab,nil,"bbcode") end} end
 return rows
end)
end)
