-- Strict data validation for the new optional settings; no functions are imported.
local CS,F=ChatSmithing,ChatSmithing.Forge
local validate=CS.ValidateProfile
local function num(v,lo,hi) return type(v)=="number" and v==v and v>=lo and v<=hi end
local function str(v,n) return type(v)=="string" and #v<=n end
local function enum(v,values) for _,x in ipairs(values) do if v==x then return true end end; return false end
local function map(t,limit,kind)
 if type(t)~="table" then return false end
 local n=0; for k,v in pairs(t) do n=n+1; if n>limit or not str(k,100) or type(v)~=kind or kind=="string" and not v:match("^%x%x%x%x%x%x$") then return false end end
 return true
end
function CS:ValidateProfile(data)
 local p,err=validate(self,data); if not p then return nil,err end
 local g=p.forge; local w=g.workflow
 if not enum(g.appearance.iconFamily,{"legacy",unpack(self.iconFamilies)}) then return nil,"Invalid icon family" end
 local settingsGlyphs={};for _,choice in ipairs(self.settingsGlyphOptions) do settingsGlyphs[#settingsGlyphs+1]=choice.value end
 if not enum(g.appearance.settingsGlyph,settingsGlyphs) then return nil,"Invalid Settings glyph" end
 if not map(g.ui.collapsedSections,500,"boolean") then return nil,"Invalid collapsed settings" end
 if not enum(g.ui.collectionMode,{"dropdown","list"}) then return nil,"Invalid item browser" end
 local o=w.privacy
 if not map(o.allow,500,"boolean") or not map(o.deny,500,"boolean") or not str(o.replyText,255) or o.replyText:find("[\r\n]") or not num(o.replyCooldown,0,3600) or not num(o.limit,10,500) or not num(o.blocked,0,1e12) or not num(o.accepted,0,1e12) then return nil,"Invalid whisper access settings" end
 local t=o.trigger
 if type(t)~="table" or type(t.enabled)~="boolean" or type(t.respectAllow)~="boolean" or type(t.persist)~="boolean" or not str(t.words,1000) or not enum(t.mode,{"word","exact","contains"}) or not map(t.senders,500,"boolean") then return nil,"Invalid keyword sender blocks" end
 if not enum(o.replyMode,{"fixed","cycle","random"}) or not self:CheckReplyList(o.replyMessages) then return nil,"Invalid blocker replies" end
 local r=w.responder
 if type(r)~="table" or not num(r.cooldown,0,3600) or not enum(r.mode,{"fixed","cycle","random"}) or not self:CheckReplyList(r.messages) or type(r.contexts)~="table" then return nil,"Invalid automatic replies" end
 for _,key in ipairs({"enabled","dnd","hold","nativeFlagReplies","notify","friends","guild","group"}) do if type(r[key])~="boolean" then return nil,"Invalid automatic reply switch" end end
 for _,id in ipairs(self.responderContexts) do local rule=r.contexts[id]; if type(rule)~="table" or type(rule.enabled)~="boolean" or not self:CheckReplyList(rule.messages) then return nil,"Invalid reply context" end end
 if type(g.ui.pinPreviews)~="boolean" or type(g.ui.buttonTooltips)~="boolean" or type(g.input.hideChannelWhenNative)~="boolean" or not map(g.workspace.controls.hidden,100,"boolean") then return nil,"Invalid preview or button settings" end
 o=w.spam
 if not str(o.events,1000) or not num(o.window,1,600) or not num(o.threshold,.5,.999) or not num(o.model.spam,0,10000) or not num(o.model.ham,0,10000) then return nil,"Invalid junk settings" end
 local n=0; for word,counts in pairs(o.model.words) do n=n+1; if n>2000 or not str(word,48) or type(counts)~="table" or not num(counts.spam,0,10000) or not num(counts.ham,0,10000) then return nil,"Invalid junk training" end end
 local b=w.broadcast; if #b.jobs>20 or not num(b.nextId,1,1e9) or b.nextId%1~=0 then return nil,"Invalid message schedules" end
 local seen={};n=0
 for index,job in pairs(b.jobs) do
  n=n+1
  if type(index)~="number" or index%1~=0 or index<1 or index>20 or type(job)~="table" or not str(job.id,80) or seen[job.id] or not str(job.name,80) or not str(job.text,255) or not str(job.channel,100) or type(job.enabled)~="boolean" or type(job.immediate)~="boolean" or not num(job.interval,5,3600) or not num(job.limit,0,10000) or not enum(job.kind,{"SAY","YELL","GUILD","OFFICER","PARTY","RAID","CHANNEL"}) then return nil,"Invalid message schedule" end
  if not job.id:match("^[%w_%-]+$") then return nil,"Invalid schedule identifier" end
  seen[job.id]=true
 end
 if n~=#b.jobs then return nil,"Invalid sparse schedules" end
 o=w.invite
 if not str(o.keywords,1000) or not str(o.events,1000) or not str(o.channel,100) or not num(o.maxMembers,2,40) or not num(o.cooldown,5,300) or not enum(o.mode,{"exact","word","contains"}) or not map(o.blacklist,500,"boolean") then return nil,"Invalid invitation settings" end
 if not num(w.combat.delay,3,30) then return nil,"Invalid recovery delay" end
 for _,cfg in pairs(p.tabs) do
  local r=cfg.routing or {}
  for _,key in ipairs({"groupEnabled","groupClasses","channelEnabled","channelClasses"}) do if r[key]~=nil and not map(r[key],500,"boolean") then return nil,"Invalid tab category switches" end end
  for _,key in ipairs({"groupColors","channelColors"}) do if r[key]~=nil and not map(r[key],500,"string") then return nil,"Invalid tab category colors" end end
  local a=cfg.visual
  if a then
   if type(a)~="table" or not enum(a.mode,{"full","short","letter","icon","icon_text"}) or not enum(a.icon,self.utilityGlyphs) or not enum(a.family,self.iconFamilies) or not str(a.letter,16) or not num(a.size,20,64) then return nil,"Invalid tab appearance" end
   for _,key in ipairs({"enabled","square","count","mark","customColors"}) do if type(a[key])~="boolean" then return nil,"Invalid tab appearance toggle" end end
   for _,key in ipairs({"text","border","idle","active","unread"}) do if not str(a[key],6) or not a[key]:match("^%x%x%x%x%x%x$") then return nil,"Invalid tab appearance color" end end
  end
 end
 for _,rule in ipairs(p.filters or {}) do for _,key in ipairs({"eventsCSV","excludes","excludeAuthors","excludeChannels"}) do if rule[key]~=nil and not str(rule[key],1000) then return nil,"Invalid filter refinement" end end end
 return p
end
