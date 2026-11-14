-- Independent combat views. Original 30300 CLEU has eight common arguments:
-- timestamp,event,srcGUID,srcName,srcFlags,dstGUID,dstName,dstFlags,payload...
-- Evidence: client-30300/Blizzard_CombatLog.lua CombatLog_AddEvent/OnEvent.
-- Never use later hideCaster/raidFlags positions or CombatLogGetCurrentEventInfo.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS:RegisterEvolutionLoader("CombatEngine",function()
local categories={self=true,pet=true,friends=true,enemies=true,neutral=true,unknown=true}
local families={damage=true,healing=true,miss=true,aura=true,cast=true,interrupt=true,dispel=true,power=true,death=true,enchant=true,summon=true,other=true}
local eventFamilies={}
local function events(family,text) for event in text:gmatch("%S+") do eventFamilies[event]=family end end
events("damage","SWING_DAMAGE RANGE_DAMAGE SPELL_DAMAGE SPELL_BUILDING_DAMAGE SPELL_PERIODIC_DAMAGE DAMAGE_SHIELD DAMAGE_SPLIT ENVIRONMENTAL_DAMAGE")
events("healing","SPELL_HEAL SPELL_PERIODIC_HEAL SPELL_BUILDING_HEAL")
events("miss","SWING_MISSED RANGE_MISSED SPELL_MISSED SPELL_PERIODIC_MISSED DAMAGE_SHIELD_MISSED")
events("aura","SPELL_AURA_APPLIED SPELL_AURA_REMOVED SPELL_AURA_REFRESH SPELL_AURA_APPLIED_DOSE SPELL_AURA_REMOVED_DOSE SPELL_AURA_BROKEN SPELL_AURA_BROKEN_SPELL")
events("cast","SPELL_CAST_START SPELL_CAST_SUCCESS SPELL_CAST_FAILED")
events("interrupt","SPELL_INTERRUPT")
events("dispel","SPELL_DISPEL SPELL_STOLEN SPELL_DISPEL_FAILED")
events("power","SPELL_ENERGIZE SPELL_PERIODIC_ENERGIZE SPELL_DRAIN SPELL_PERIODIC_DRAIN SPELL_LEECH SPELL_PERIODIC_LEECH SPELL_EXTRA_ATTACKS")
events("death","PARTY_KILL UNIT_DIED UNIT_DESTROYED UNIT_DISSIPATES SPELL_INSTAKILL")
events("enchant","ENCHANT_APPLIED ENCHANT_REMOVED")
events("summon","SPELL_SUMMON SPELL_CREATE SPELL_RESURRECT")
events("other","SPELL_DURABILITY_DAMAGE SPELL_DURABILITY_DAMAGE_ALL")
local missKinds={ABSORB=true,BLOCK=true,DEFLECT=true,DODGE=true,EVADE=true,IMMUNE=true,MISS=true,PARRY=true,REFLECT=true,RESIST=true}
local tokens={time=true,source=true,target=true,spell=true,event=true,amount=true,result=true,school=true,extra=true,message=true}
local stackEvents={SPELL_AURA_APPLIED_DOSE=true,SPELL_AURA_REMOVED_DOSE=true}
local schoolNames={[1]="Physical",[2]="Holy",[4]="Fire",[8]="Nature",[16]="Frost",[32]="Shadow",[64]="Arcane"}
local schoolColors={[1]="e6ddc4",[2]="fff2a6",[4]="ff8040",[8]="80d966",[16]="80cfff",[32]="c999ff",[64]="cc99ff"}
local palette={damage="ff8080",healing="80e699",miss="cccccc",aura="d6b3ff",cast="a6d9ff",interrupt="ffbf66",dispel="99ffee",power="80bfff",death="ff6666",enchant="ffd966",summon="a6e6a6",other="dddddd"}
local profile={name="All combat",doneBy="all",doneTo="all",relation="either",events="all",schoolMask=0,critical="any",miss="any",missKinds="all",minAmount=0,maxAmount=0,source="",target="",spell="",colorMode="type",color="dddddd",colors=palette,format="{source} > {target}: {spell} {amount} {result}",amountMode="effective",maxLines=300,timestamp=false}
local defaults={enabled=false,capacity=500,selected="all",selectedPane="main",newName="My combat",profiles={all=F.Copy(profile)},paneProfiles={},tabProfiles={},tabLines=700,saveTabs=false,savedLimit=1000}
defaults.profiles.done=F.Copy(profile);defaults.profiles.done.name="My damage";defaults.profiles.done.doneBy="self,pet";defaults.profiles.done.relation="both";defaults.profiles.done.events="damage,miss"
defaults.profiles.taken=F.Copy(profile);defaults.profiles.taken.name="Damage taken";defaults.profiles.taken.doneTo="self";defaults.profiles.taken.relation="both";defaults.profiles.taken.events="damage,miss"
defaults.profiles.heals=F.Copy(profile);defaults.profiles.heals.name="My healing";defaults.profiles.heals.doneBy="self,pet";defaults.profiles.heals.relation="both";defaults.profiles.heals.events="healing"
local builtinProfiles=defaults.profiles;defaults.profiles={};defaults.presetsInitialized=false
local function seed(cfg)
 if type(cfg.profiles)=="table" and cfg.presetsInitialized==false then
  F.Merge(cfg.profiles,builtinProfiles);cfg.presetsInitialized=true
 end
 return cfg
end
local function combatConfig(self) return seed(self:GetEvolution("combat")) end
local function number(v,lo,hi) return type(v)=="number" and v==v and v>=lo and v<=hi end
local function plain(v,max) return type(v)=="string" and #v<=(max or 100) and not v:find("[|%c]") end
local function id(v) return type(v)=="string" and #v>0 and #v<=64 and v:match("^[%w_-]+$") end
local function choice(v,values) for _,key in ipairs(values) do if v==key then return true end end end
local function csv(text,allowed,exact)
 if not plain(text,1024) then return nil end
 local set,n={},0
 for word in text:gmatch("[^,%s]+") do
  if word~="all" and not allowed[word] and not (exact and eventFamilies[word]) then return nil end
  set[word]=true;n=n+1
 end
 if n==0 then return nil end
 return set
end
local function validateProfile(p)
 if type(p)~="table" then return nil,"Invalid combat profile" end
 if not plain(p.name,80) or p.name=="" or not csv(p.doneBy,categories) or not csv(p.doneTo,categories) or not csv(p.events,families,true) or not csv(p.missKinds,missKinds) then return nil,"Invalid combat name/source/event/miss selection" end
 if not choice(p.relation,{"both","either"}) or not choice(p.critical,{"any","only","exclude"}) or not choice(p.miss,{"any","only","exclude"}) or not choice(p.colorMode,{"type","school","custom"}) or not choice(p.amountMode,{"effective","raw"}) then return nil,"Invalid combat filter mode" end
 if not number(p.schoolMask,0,127) or p.schoolMask%1~=0 or not number(p.minAmount,0,1000000000) or not number(p.maxAmount,0,1000000000) or p.maxAmount>0 and p.maxAmount<p.minAmount or not number(p.maxLines,50,2000) or p.maxLines%1~=0 then return nil,"Invalid combat school/amount/retention bounds" end
 for _,k in ipairs({"source","target","spell"}) do if not plain(p[k],100) then return nil,"Combat predicates must be plain text up to 100 characters" end end
 if type(p.timestamp)~="boolean" or not plain(p.format,500) or p.format=="" or not plain(p.color,6) or not p.color:match("^%x%x%x%x%x%x$") then return nil,"Invalid combat format/color" end
 local tail=p.format:gsub("{([%a]+)}",function(key) return tokens[key] and "" or "{" end)
 if tail:find("[{}]") then return nil,"Unknown combat format token" end
 if type(p.colors)~="table" then return nil,"Invalid combat color map" end
 for key,value in pairs(p.colors) do if not families[key] or type(value)~="string" or not value:match("^%x%x%x%x%x%x$") then return nil,"Invalid combat event color" end end
 return true
end
local function validate(cfg)
 seed(cfg)
 if type(cfg.enabled)~="boolean" or type(cfg.presetsInitialized)~="boolean" or not number(cfg.capacity,50,2000) or cfg.capacity%1~=0 or type(cfg.profiles)~="table" or type(cfg.paneProfiles)~="table" or not plain(cfg.newName,80) or not id(cfg.selectedPane) then return nil,"Invalid independent combat settings" end
 local n=0
 for key,p in pairs(cfg.profiles) do n=n+1;if n>32 or not id(key) then return nil,"Maximum 32 named combat profiles" end;local ok,why=validateProfile(p);if not ok then return nil,why end end
 if not cfg.profiles[cfg.selected] then return nil,"Select an existing combat profile" end
 n=0;for key,value in pairs(cfg.paneProfiles) do n=n+1;if n>64 or not id(key) or not cfg.profiles[value] then return nil,"Invalid pane combat selection" end end
 if type(cfg.saveTabs)~="boolean" or not number(cfg.tabLines,50,5000) or cfg.tabLines%1~=0 or not number(cfg.savedLimit,50,2000) or cfg.savedLimit%1~=0 or type(cfg.tabProfiles)~="table" then return nil,"Invalid combat-tab history settings" end
 n=0;for key,v in pairs(cfg.tabProfiles) do n=n+1;if n>100 or not id(key) or type(v)~="table" or not ({self=true,everything=true,tome=true,kills=true,custom=true})[v.preset] or type(v.profile)~="string" or (v.preset=="custom" and not cfg.profiles[v.profile]) then return nil,"Invalid combat-tab selection" end end
 return true
end
CS:RegisterEvolution("combat",defaults,validate)
local function band(a,b)
 if bit and bit.band then return bit.band(a or 0,b or 0) end
 local out,power=0,1;a,b=a or 0,b or 0
 while a>0 and b>0 do if a%2==1 and b%2==1 then out=out+power end;a=math.floor(a/2);b=math.floor(b/2);power=power*2 end
 return out
end
local function category(guid,flags)
 if guid and UnitGUID and guid==UnitGUID("player") then return "self" end
 if guid and UnitGUID and guid==UnitGUID("pet") then return "pet" end
 flags=tonumber(flags) or 0
 if band(flags,1)>0 and band(flags,0x3000)>0 then return "pet" end -- mine + pet/guardian
 if band(flags,0x10)>0 then return "friends" end
 if band(flags,0x40)>0 then return "enemies" end
 if band(flags,0x20)>0 then return "neutral" end
 return "unknown"
end
local function clean(value) return tostring(value or "Unknown"):gsub("|","||"):gsub("[%c]"," "):sub(1,160) end
local function recordAmount(event,value,deduction)
 local amount=tonumber(value)
 event.amountMissing=amount==nil or nil
 event.rawAmount=amount or 0
 event.amount=deduction and math.max(0,event.rawAmount-math.max(0,deduction)) or event.rawAmount
end
function CS:ParseEvolutionCombatEvent(timestamp,event,srcGUID,srcName,srcFlags,dstGUID,dstName,dstFlags,...)
 if not eventFamilies[event] or not number(timestamp,0,100000000000) then return end
 local a={...};local e={timestamp=timestamp,event=event,family=eventFamilies[event],sourceGUID=srcGUID,targetGUID=dstGUID,source=clean(srcName),target=clean(dstName),sourceKind=category(srcGUID,srcFlags),targetKind=category(dstGUID,dstFlags),school=1,spell="Melee",amount=0,rawAmount=0,extra="",critical=false}
 local spell=event:match("^SPELL_") or event:match("^RANGE_") or event:match("^DAMAGE_")
 local offset=0
 if spell then e.spellID=tonumber(a[1]);e.spell=clean(a[2]);e.school=tonumber(a[3]) or 1;offset=3 end
 if event=="ENVIRONMENTAL_DAMAGE" then e.spell=clean(a[1]);offset=1 end
 if e.family=="damage" then
  e.overkill=tonumber(a[offset+2]) or 0;recordAmount(e,a[offset+1],e.overkill)
  e.school=tonumber(a[offset+3]) or e.school;e.critical=a[offset+7]==true
  e.resisted=tonumber(a[offset+4]) or 0;e.blocked=tonumber(a[offset+5]) or 0;e.absorbed=tonumber(a[offset+6]) or 0
 elseif e.family=="healing" then
  e.overheal=tonumber(a[5]) or 0;recordAmount(e,a[4],e.overheal)
  e.absorbed=tonumber(a[6]) or 0;e.critical=a[7]==true
 elseif e.family=="miss" then e.miss=clean(a[offset+1]);recordAmount(e,a[offset+2])
 elseif e.family=="power" then
  recordAmount(e,a[4]);e.extra=clean(a[5] or "");e.extraAmount=tonumber(a[6])
 elseif e.family=="interrupt" or e.family=="dispel" or event=="SPELL_AURA_BROKEN_SPELL" then
  e.extraSpellID=tonumber(a[4]);e.extra=clean(a[5] or "")
  if a[7]=="BUFF" or a[7]=="DEBUFF" then e.auraType=a[7] end
  if event=="SPELL_DISPEL_FAILED" then e.failed=true end
 elseif e.family=="aura" then
  e.extra=clean(a[4] or "")
  if stackEvents[event] then recordAmount(e,a[5]) end
 elseif e.family=="enchant" then e.spell=clean(a[1]);e.extra=clean(a[3] or "")
 elseif e.family=="death" and event~="SPELL_INSTAKILL" then e.spell=event=="PARTY_KILL" and "Kill" or "Death"
 elseif event=="SPELL_CAST_FAILED" then e.extra=clean(a[4] or "") end
 e.result=e.miss or (e.critical and "Critical" or e.failed and "Failed" or "")
 return e
end
function CS:CompileEvolutionCombatProfile(p)
 local ok,why=validateProfile(p);if not ok then return nil,why end
 local c=F.Copy(p);c.by=csv(p.doneBy,categories);c.to=csv(p.doneTo,categories);c.types=csv(p.events,families,true);c.misses=csv(p.missKinds,missKinds)
 c.source=p.source:lower();c.target=p.target:lower();c.spell=p.spell:lower()
 return c
end
function CS:EvolutionCombatMatches(c,e)
 if not c or not e then return false end
 local by=c.by.all or c.by[e.sourceKind];local to=c.to.all or c.to[e.targetKind]
 if c.relation=="both" and not (by and to) or c.relation=="either" and not (by or to) then return false end
 if not (c.types.all or c.types[e.family] or c.types[e.event]) then return false end
 if c.schoolMask>0 and band(c.schoolMask,e.school)==0 then return false end
 if c.critical=="only" and not e.critical or c.critical=="exclude" and e.critical or c.miss=="only" and not e.miss or c.miss=="exclude" and e.miss then return false end
 if e.miss and not (c.misses.all or c.misses[e.miss]) then return false end
 local amount=c.amountMode=="raw" and e.rawAmount or e.amount
 if amount<c.minAmount or c.maxAmount>0 and amount>c.maxAmount then return false end
 if c.source~="" and not (e.source:lower():find(c.source,1,true) or tostring(e.sourceGUID or ""):lower():find(c.source,1,true)) then return false end
 if c.target~="" and not (e.target:lower():find(c.target,1,true) or tostring(e.targetGUID or ""):lower():find(c.target,1,true)) then return false end
 if c.spell~="" and not (e.spell:lower():find(c.spell,1,true) or tostring(e.spellID or "")==c.spell) then return false end
 return true
end
local function validSpellID(value)
 return number(value,1,2147483647) and value%1==0
end
local function validUnitGUID(guid)
 return type(guid)=="string" and #guid==18 and guid:match("^0[xX]%x+$") and guid:find("[1-9a-fA-F]",3)
end
local function hasName(name) return name and name~="" and name~="Unknown" end
local function linkableName(name) return hasName(name) and plain(name,160) end
local function spellLink(spellID,name,label)
 label=label or name
 if validSpellID(spellID) and linkableName(name) then return "|Hspell:"..spellID.."|h"..label.."|h" end
 return label
end
local function unitLink(guid,name,label)
 label=label or name
 if validUnitGUID(guid) and linkableName(name) then return "|Hcscombatunit:"..guid..":"..name.."|h"..label.."|h" end
 return label
end
local function eventAmount(c,e)
 if e.amountMissing then return end
 local family=e.family
 if family=="damage" or family=="healing" or family=="power" or stackEvents[e.event] or (family=="miss" and e.rawAmount>0) then
  return c.amountMode=="raw" and e.rawAmount or e.amount
 end
end

local damageDetails={
 {"resisted","RESIST","(%d Resisted)"}, {"blocked","BLOCK","(%d Blocked)"}, {"absorbed","ABSORB","(%d Absorbed)"},
 {"overheal","OVERHEALING","(%d Overhealed)"}, {"overkill","OVERKILLING","(%d Overkill)"},
}
local missAmounts={ABSORB="(%d Absorbed)",BLOCK="(%d Blocked)",RESIST="(%d Resisted)"}
local function amountDetail(kind,amount,fallback)
 return string.format(_G["TEXT_MODE_A_STRING_RESULT_"..kind] or fallback,amount)
end
local function eventDetails(e,amount)
 if e.event=="SPELL_CAST_FAILED" and hasName(e.extra) then return " ("..e.extra..")" end
 if e.family=="miss" and amount and missAmounts[e.miss] then
  return " "..amountDetail(e.miss,amount,missAmounts[e.miss])
 end
 if e.family~="damage" and e.family~="healing" then return "" end
 local text=""
 if e.resisted and e.resisted<0 then text=" "..amountDetail("VULNERABILITY",-e.resisted,"(%d Vulnerability Damage)") end
 for _,detail in ipairs(damageDetails) do
  local value=e[detail[1]]
  if value and value>0 then text=text.." "..amountDetail(detail[2],value,detail[3]) end
 end
 if e.critical then text=text.." "..(TEXT_MODE_A_STRING_RESULT_CRITICAL or "(Critical)") end
 return text
end

local auraEvents={SPELL_AURA_APPLIED=true,SPELL_AURA_REMOVED=true,SPELL_AURA_REFRESH=true,SPELL_AURA_APPLIED_DOSE=true,SPELL_AURA_REMOVED_DOSE=true,SPELL_AURA_BROKEN=true}
local environmentalTypes={DROWNING=true,FALLING=true,FATIGUE=true,FIRE=true,LAVA=true,SLIME=true}
local powerNames={[0]="MANA","RAGE","FOCUS","ENERGY","HAPPINESS","RUNES","RUNIC_POWER"}
local noTargetTemplates={
 SPELL_CAST_START="%1$s begins casting %2$s.",
 SPELL_CAST_SUCCESS="%1$s casts %2$s.",
}
local fallbackTemplates={
 SPELL_AURA_APPLIED="%4$s gains %1$s %2$s.",
 SPELL_AURA_APPLIED_DOSE="%4$s gains %1$s %2$s (%9$s).",
 SPELL_AURA_REMOVED="%1$s %2$s fades from %4$s.",
 SPELL_AURA_REMOVED_DOSE="%1$s %2$s diminishes on %4$s (%9$s).",
 SPELL_AURA_REFRESH="%1$s %2$s is refreshed on %4$s.",
 SPELL_AURA_BROKEN="%1$s breaks %2$s on %4$s.",
 SPELL_AURA_BROKEN_SPELL="%1$s breaks %2$s on %4$s with %5$s.",
 SPELL_CAST_START="%1$s begins casting %2$s at %4$s.",
 SPELL_CAST_SUCCESS="%1$s casts %2$s at %4$s.",
 SPELL_CAST_FAILED="%1$s fails to cast %2$s.%6$s",
 SPELL_INTERRUPT="%1$s %2$s interrupts %4$s %5$s.",
 SPELL_SUMMON="%1$s %2$s summons %4$s.",
 SPELL_CREATE="%1$s %2$s creates %4$s.",
 SPELL_RESURRECT="%1$s %2$s resurrects %4$s.",
 SPELL_INSTAKILL="%1$s %2$s kills %4$s.",
 UNIT_DIED="%4$s died.",
 UNIT_DESTROYED="%4$s was destroyed.",
 UNIT_DISSIPATES="%4$s dissipates.",
 PARTY_KILL="%1$s has slain %4$s!",
 SPELL_DURABILITY_DAMAGE="%4$s loses item durability from %2$s.",
 SPELL_DURABILITY_DAMAGE_ALL="%4$s loses durability on all items from %2$s.",
}
local familyTemplates={
 damage="%1$s %2$s hits %4$s for %5$s.%6$s",
 healing="%1$s %2$s heals %4$s for %9$s.%6$s",
 miss="%1$s %2$s missed %4$s (%3$s).%6$s",
 dispel="%1$s %2$s dispels %4$s %5$s.",
 power="%4$s gains %9$s %8$s from %1$s %2$s.",
}
local sentenceTemplates={}
local templateOverrides={
 ACTION_SPELL_DURABILITY_DAMAGE_FULL_TEXT=fallbackTemplates.SPELL_DURABILITY_DAMAGE,
 ACTION_SPELL_STOLEN_DEBUFF_FULL_TEXT="%1$s %2$s transfers %4$s %5$s to %1$s.",
 ACTION_SPELL_STOLEN_DEBUFF_FULL_TEXT_NO_SOURCE="%2$s transfers %4$s %5$s.",
}
local function clientTemplate(key) return templateOverrides[key] or _G[key] end
local function localizedSentence(key,source,target)
 local full=key.."_FULL_TEXT"
 if not target and _G[full.."_NO_DEST"] then return _G[full.."_NO_DEST"] end
 if not source and clientTemplate(full.."_NO_SOURCE") then return clientTemplate(full.."_NO_SOURCE") end
 return clientTemplate(full)
end
local function sentenceTemplate(event,family,action,base,source,target)
 local template=localizedSentence(action,source,target)
 if not template and action~=base then template=localizedSentence(base,source,target) end
 if event=="SPELL_CAST_START" and source and target and template and not template:find("%1$s",1,true) then
  template=_G[base.."_FULL_TEXT_NO_SOURCE"] or template
 end
 template=template or (not target and noTargetTemplates[event]) or fallbackTemplates[event]
     or familyTemplates[family] or "%1$s %2$s: %4$s."
 local pieces=sentenceTemplates[template]
 if not pieces then
  -- The client uses positional placeholders such as %4$s.
  pieces={}
  local start=1
  for first,index,last in template:gmatch("()%%(%d+)%$s()") do
   if first>start then pieces[#pieces+1]=template:sub(start,first-1) end
   pieces[#pieces+1]=tonumber(index)
   start=last
  end
  if start<=#template then pieces[#pieces+1]=template:sub(start) end
  sentenceTemplates[template]=pieces
 end
 return pieces
end
local function sentenceUnit(guid,name,possessive,interactive)
 if not hasName(name) then return UNKNOWN or "Unknown" end
 local label=possessive and string.format(TEXT_MODE_A_STRING_POSSESSIVE or "%s's",name) or name
 label="["..label.."]"
 return interactive and unitLink(guid,name,label) or label
end
local function sentenceSpell(id,name,interactive)
 if not hasName(name) then return "" end
 if not validSpellID(id) then return name end
 local label="["..name.."]"
 return interactive and spellLink(id,name,label) or label
end
local function combatSentence(e,amount,interactive)
 local event,source,target=e.event,hasName(e.source),hasName(e.target)
 local base="ACTION_"..event
 local action=base
 local auraType=e.auraType or (auraEvents[event] and e.extra)
 if auraType=="BUFF" or auraType=="DEBUFF" then action=base.."_"..auraType
 elseif e.family=="miss" and missKinds[e.miss] then action=base.."_"..e.miss
 elseif event=="ENVIRONMENTAL_DAMAGE" and environmentalTypes[e.spell] then action=base.."_"..e.spell end
 local template=sentenceTemplate(event,e.family,action,base,source,target)

 local possessive=_G[action.."_POSSESSIVE"] or _G[base.."_POSSESSIVE"]
 local name=sentenceUnit(e.sourceGUID,e.source,possessive=="1",interactive)
 local targetName=sentenceUnit(e.targetGUID,e.target,e.extraSpellID~=nil or e.family=="enchant",interactive)
 local spell=e.spell
 if event=="SPELL_INSTAKILL" and spell=="Death" then spell=nil end -- Older saved records.
 if event=="ENVIRONMENTAL_DAMAGE" and action~=base then spell=_G[action] or spell end
 local spellText=sentenceSpell(e.spellID,spell,interactive)
 local extraText=(e.extraSpellID or e.family=="dispel" or e.family=="interrupt" or e.family=="enchant") and sentenceSpell(e.extraSpellID,e.extra,interactive) or ""
 local school=schoolNames[e.school]
 if school then school=_G["STRING_SCHOOL_"..school:upper()] or school end
 local value=amount
 if amount and e.family=="damage" and school then value=amount.." "..school end
 local power=e.family=="power" and powerNames[tonumber(e.extra)]
 local values={name,spellText,_G[action] or e.miss or "",targetName,extraText~="" and extraText or value,
  eventDetails(e,amount),school,power and (_G[power] or power:lower()),amount,e.extraAmount}
 local output={}
 for i,piece in ipairs(template) do output[i]=type(piece)=="number" and (values[piece] or "") or piece end
 local text=table.concat(output)
 return (text:gsub(" +([.,])","%1"):gsub("  +"," "):gsub("^ +",""):gsub(" +$",""))
end

function CS:FormatEvolutionCombat(c,e,interactive)
 local second=math.floor(e.timestamp)
 if self._combatClockSecond~=second then self._combatClockSecond=second;self._combatClockText=date and date("%H:%M:%S",second) or tostring(second) end
 local clock=self._combatClockText
 local amount=eventAmount(c,e)
 local line
 if c.format=="{message}" then line=combatSentence(e,amount,interactive)
 else
  local values={time=clock,source=e.source,target=e.target,spell=e.spell,event=e.event,amount=amount,result=e.result,school=schoolNames[e.school] or tostring(e.school),extra=e.extra}
  if interactive then
   values.source=unitLink(e.sourceGUID,e.source)
   values.target=unitLink(e.targetGUID,e.target)
   if e.event~="SPELL_INSTAKILL" or e.spell~="Death" then values.spell=spellLink(e.spellID,e.spell) end
   values.extra=spellLink(e.extraSpellID,e.extra)
  end
  line=c.format:gsub("{([%a]+)}",function(key)
   if key=="message" then return combatSentence(e,amount,interactive) end
   return values[key] or ""
  end):gsub(" +$","")
 end
 if c.timestamp then line="["..clock.."] "..line end
 local color=c.colorMode=="custom" and c.color or c.colorMode=="school" and (schoolColors[e.school] or c.color) or c.colors[e.family] or c.color
 return line,tonumber(color:sub(1,2),16)/255,tonumber(color:sub(3,4),16)/255,tonumber(color:sub(5,6),16)/255
end
local function state(self)
 if not self.evolutionCombat then self.evolutionCombat={records={},head=1,count=0,serial=0,generation=1,compiled={},views={}} end
 return self.evolutionCombat
end
local function shown(pane) return not pane.IsShown or pane:IsShown() end
local function chat(pane) return pane.chat or pane.chatframe end
local function combatTabQuery(self, pane, tabId)
 if not tabId then return "" end
 local paneId = pane.cfg and pane.cfg.id or "main"
 local query
 if paneId ~= "main" then
  query = pane.cfg.search
 elseif self.searchPanel and self.searchPanel:IsShown() then
  query = self:GetSearchState().query
 end
 return F.Lower(F.Trim(query or ""))
end
local function settings(self)
 local value=self.forge and self.forge.evolution and self.forge.evolution.combat
 return type(value)=="table" and seed(value) or combatConfig(self)
end
local function selected(self,pane)
 local cfg=settings(self);local tabId=self:GetCombatTabForPane(pane.cfg and pane.cfg.id or "main")
 if tabId then local key,p=self:GetCombatTabProfile(tabId);return key,p,cfg,tabId end
 local key=type(cfg.paneProfiles)=="table" and cfg.paneProfiles[pane.cfg and pane.cfg.id or "main"]
 local p=type(cfg.profiles)=="table" and cfg.profiles[key]
 return key,type(p)=="table" and p or nil,cfg
end
local function linkFilter(self,pane,key,tabId)
 local filter=pane._csCombatLinkFilter
 if filter and filter.profile==self.db and filter.key==key and filter.tab==tabId then return filter end
end
local function matchesLinkFilter(filter,event)
 if not filter then return true end
 if filter.spellID then return event.spellID==filter.spellID or event.extraSpellID==filter.spellID end
 return (filter.direction~="target" and event.sourceGUID==filter.guid)
     or (filter.direction~="source" and event.targetGUID==filter.guid)
end
local function paneFrame(self,pane)
 return pane.cfg and pane.cfg.id=="main" and self.mainWindow or pane
end
local function setLinkFilter(self,pane,filter)
 self:HideChatHyperlinkTooltip("combat-filter")
 pane._csCombatLinkFilter=filter
 pane.pending=0
 self:RenderEvolutionCombatPane(pane)
 chat(pane):ScrollToBottom()
 if pane.bottom then pane.bottom.text:SetText("End") end
 self:LayoutCombatTabBar(paneFrame(self,pane))
end
function CS:HandleEvolutionCombatHyperlink(owner,link,text,button)
 local guid,name=link:match("^cscombatunit:([^:]+):(.+)$")
 local spellID
 if not guid then
  spellID=tonumber(link:match("^spell:(%d+)$"))
  if not validSpellID(spellID) then return end
 elseif not validUnitGUID(guid) or not linkableName(name) then return true end

 local pane=self.evolutionCombat and self.evolutionCombat.views[owner._csViewId or "main"]
 if not pane or chat(pane)~=owner then return guid~=nil end
 local key,p,_,tabId=selected(self,pane)
 if not p then return guid~=nil end
 if IsModifiedClick and IsModifiedClick("CHATLINK") then
  if spellID and GetSpellLink then
   local ok,spell=pcall(GetSpellLink,spellID)
   if ok and type(spell)=="string" and spell~="" then name=spell end
  end
  if not name and spellID then
   local label=F.Plain(text)
   if label~=link and plain(label,162) and label~="" then
    if label:sub(1,1)~="[" or label:sub(-1)~="]" then label="["..label.."]" end
    name="|cff71d5ff|Hspell:"..spellID.."|h"..label.."|h|r"
   end
  end
  if name then self:InsertChatLinkText(name) end
  return true
 end
 if guid and button=="LeftButton" then
  self:HideChatHyperlinkTooltip("combat-unit-details")
  self:DismissTransientMenus()
  -- The left click uses the native unit card. Right-click filtering stays in this pane.
  local unit="unit:"..guid..":"..name
  local label=F.Plain(text)
  if label==link or label=="" then label=name end
  local origin=self:GetForgeCombatSource() or DEFAULT_CHAT_FRAME
  if SetItemRef and pcall(SetItemRef,unit,"|H"..unit.."|h"..label.."|h",button,origin) then
   self:RememberLinkDebug("combat-unit-details",unit,label,button)
  else
   local message="Unit details are unavailable for "..name.."."
   if self.AppendDiagnosticLine then self:AppendDiagnosticLine(message,.85,.85,.85) else self:Print(message) end
  end
  return true
 end
 if button~="RightButton" then return guid~=nil end
 self:HideChatHyperlinkTooltip("combat-link-menu")
 self:DismissTransientMenus()
 local anchor=self.combatLinkMenuAnchor
 if not anchor then
  anchor=CreateFrame("Frame",nil,UIParent);anchor:SetWidth(1);anchor:SetHeight(1)
  self.combatLinkMenuAnchor=anchor
 end
 local x,y=GetCursorPosition();local scale=UIParent:GetEffectiveScale()
 anchor:ClearAllPoints();anchor:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x/scale,y/scale)
 local options
 if spellID then
  options={{label="Show only this spell",value="spell"}}
 else
  options={{label="Show events involving "..name,value="either"},
           {label="Show events by "..name,value="source"},
           {label="Show events to "..name,value="target"}}
 end
 if linkFilter(self,pane,key,tabId) then options[#options+1]={label="Clear combat filter",value="clear"} end
 local profile=self.db
 self:ForgeDropdown(anchor,options,nil,function(value)
  local currentKey,currentProfile,_,currentTab=selected(self,pane)
  if self.db~=profile or not currentProfile or currentKey~=key or currentTab~=tabId or not shown(pane) then return end
  local filter
  if value~="clear" then filter={profile=profile,key=key,tab=tabId,guid=guid,spellID=spellID,direction=value} end
  setLinkFilter(self,pane,filter)
 end)
 return true
end
function CS:IsEvolutionCombatPane(paneId)
 if self:GetCombatTabForPane(paneId) then return true end
 local cfg=settings(self);local key=type(cfg.paneProfiles)=="table" and cfg.paneProfiles[paneId or "main"]
 return type(cfg.profiles)=="table" and type(cfg.profiles[key])=="table" or false
end
local function compiled(self,s,key,p)
 if s.compiled[key]==nil then s.compiled[key]=self:CompileEvolutionCombatProfile(p) or false end
 return s.compiled[key] or nil
end
function CS:UpdateEvolutionCombatCollector()
 local s=state(self);local cfg=settings(self);local needed=cfg.enabled and self:HasCombatTabs() or false
 if cfg.enabled then for _,pane in pairs(s.views) do local key,p=selected(self,pane);if p and shown(pane) and chat(pane) and compiled(self,s,key,p) then needed=true;break end end end
 if (needed or cfg.saveTabs) and not s.frame then s.frame=CreateFrame("Frame");s.frame:SetScript("OnEvent",function(_,event,...) if event=="COMBAT_LOG_EVENT_UNFILTERED" then CS:CaptureEvolutionCombatEvent(...) elseif event=="PLAYER_LOGOUT" then CS:SaveCombatTabHistory() end end) end
 if s.frame then if cfg.saveTabs then s.frame:RegisterEvent("PLAYER_LOGOUT") else s.frame:UnregisterEvent("PLAYER_LOGOUT") end end
 if s.frame and needed~=s.registered then
  if needed then s.frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED") else s.frame:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED") end
  s.registered=needed
 end
 return needed
end
function CS:CaptureEvolutionCombatEvent(...)
 local s=state(self);if not s.registered or not settings(self).enabled then return end
 local e=self:ParseEvolutionCombatEvent(...);if not e then return end
 local matched,active={},self:HasCombatTabs()
 for _,pane in pairs(s.views) do
  local key,p=selected(self,pane)
  if p and shown(pane) then
   if matched[key]==nil then matched[key]=self:EvolutionCombatMatches(compiled(self,s,key,p),e) end
   if matched[key] then active=true end
  end
 end
 if not active then return end
 local cap=settings(self).capacity;if not number(cap,50,2000) or cap%1~=0 then return end;s.serial=s.serial+1;e.serial=s.serial
 local index=(s.head+s.count-1)%cap+1
 if s.count==cap then index=s.head;s.head=s.head%cap+1 else s.count=s.count+1 end
 s.records[index]=e
 self:StoreCombatTabEvent(e)
 for _,pane in pairs(s.views) do
  local key,p,_,tabId=selected(self,pane);local output=chat(pane)
  if p and matched[key] and output and shown(pane) and matchesLinkFilter(linkFilter(self,pane,key,tabId),e) then
   local c=s.compiled[key];local text,r,g,b=self:FormatEvolutionCombat(c,e,true)
   local query = combatTabQuery(self, pane, tabId)
   if query=="" or F.Lower(F.Plain(text)):find(query,1,true) then
    local offset=output.GetCurrentScroll and output:GetCurrentScroll() or 0;output:AddMessage(text,r,g,b)
    if offset>0 and output.SetScrollOffset then output:SetScrollOffset(offset+1);pane.pending=(pane.pending or 0)+1 end
    pane._csCombatSerial=s.serial
    if pane.bottom and pane.bottom.text then pane.bottom.text:SetText((pane.pending or 0)>0 and ("End "..pane.pending) or "End") end
   end
  end
 end
end
function CS:RenderEvolutionCombatPane(pane,incoming)
 local key,p,cfg,tabId=selected(self,pane);if not p then return false end
 local s=state(self);local paneId=pane.cfg and pane.cfg.id or "main";s.views[paneId]=pane
 if pane.HookScript and not pane._csCombatObserved then
  pane._csCombatObserved=true;pane:HookScript("OnShow",function() CS:UpdateEvolutionCombatCollector() end);pane:HookScript("OnHide",function() CS:UpdateEvolutionCombatCollector() end)
 end
 self:UpdateEvolutionCombatCollector()
 local output=chat(pane);if not output then return true end
 if pane.title and pane.title.SetText then pane.title:SetText(tostring(pane.cfg and pane.cfg.name or "Main").." / "..tostring(p.name or "Invalid combat profile")..(cfg.enabled and "" or " (capture off)")) end
 if incoming then return true end -- Ordinary chat never appends/replays combat.
 if self._csHyperlinkTooltipOwner==output and self._csHyperlinkTooltipLink then return true end
 local c=compiled(self,s,key,p)
 if not c then output:Clear();output:AddMessage("This combat profile is invalid. Choose or reset it in Combat view settings.",1,.65,.4);return true end
 if not number(cfg.capacity,50,2000) or cfg.capacity%1~=0 then return true end
 local offset=output.GetCurrentScroll and output:GetCurrentScroll() or 0
 output._csViewId=paneId
 self:ApplyForgeFont(output,pane.cfg and pane.cfg.fontSize and pane.cfg.fontSize>0 and pane.cfg.fontSize or nil)
 output:SetMaxLines(p.maxLines);output:Clear()
 local filter=linkFilter(self,pane,key,tabId)
 if tabId then
  local query = combatTabQuery(self, pane, tabId)
  for _,record in ipairs(self.messages[tabId] or {}) do
   if self:IsForgeRecordVisible(tabId,record) and matchesLinkFilter(filter,record.combatEvent) then
    local text,r,g,b=self:FormatEvolutionCombat(c,record.combatEvent,true)
    if query=="" or F.Lower(F.Plain(text)):find(query,1,true) then output:AddMessage(text,r,g,b) end
   end
  end
 else for i=1,s.count do local e=s.records[(s.head+i-2)%cfg.capacity+1];if e and matchesLinkFilter(filter,e) and self:EvolutionCombatMatches(c,e) then output:AddMessage(self:FormatEvolutionCombat(c,e,true)) end end end
 self:RenderCombatDiagnosticLines(output,tabId or pane.cfg and pane.cfg.tab or self.frameDB.activeTab)
 if offset>0 and output.SetScrollOffset then output:SetScrollOffset(offset) elseif output.ScrollToBottom then output:ScrollToBottom() end
 pane._csCombatSerial=s.serial;pane._csCombatGeneration=s.generation
 return true
end
function CS:ClearEvolutionCombat(keepTabs)
 self.combatDiagnosticLines=nil
 local s=state(self);s.records={};s.head=1;s.count=0;s.serial=0
 if not keepTabs then
  for id,tab in pairs(self.db.tabs or {}) do if tab.kind=="combat" then self.messages[id]={};self.unread[id]=0;if self.chatClearFloors then self.chatClearFloors[id]=nil end end end
  if self.SaveCombatTabHistory then self:SaveCombatTabHistory() end
 end
 for _,pane in pairs(s.views) do if shown(pane) then self:RenderEvolutionCombatPane(pane) end end
end
function CS:SetPaneCombatProfile(paneId,profileId)
 local cfg=combatConfig(self)
 if not id(paneId) then return nil,"Invalid pane identifier" end
 if profileId=="none" or profileId=="" then profileId=nil end
 if profileId and not cfg.profiles[profileId] then return nil,"Unknown combat profile" end
 cfg.paneProfiles[paneId]=profileId
 local s=state(self);local pane=s.views[paneId]
 if pane then
  pane.pending=0;pane._csCombatLinkFilter=nil
  if profileId then self:RenderEvolutionCombatPane(pane)
  elseif paneId=="main" and self.RefreshMessages then self:RefreshMessages()
  elseif self.RefreshForgePane then self:RefreshForgePane(pane) end
  self:LayoutCombatTabBar(paneFrame(self,pane))
 end
 self:UpdateEvolutionCombatCollector();return true
end
function CS:CopyEvolutionCombatProfile(from,name)
 local cfg=combatConfig(self);if not cfg.profiles[from] or not plain(name,80) or name=="" then return nil,"Choose an existing profile and a name up to 80 characters" end
 local n=0;for _ in pairs(cfg.profiles) do n=n+1 end;if n>=32 then return nil,"Maximum 32 combat profiles" end
 local key="custom1";local serial=1;while cfg.profiles[key] do serial=serial+1;key="custom"..serial end
 cfg.profiles[key]=F.Copy(cfg.profiles[from]);cfg.profiles[key].name=name;cfg.selected=key;return key
end
function CS:RemoveEvolutionCombatProfile(key)
 local cfg=combatConfig(self);if not cfg.profiles[key] then return nil,"Unknown combat profile" end
 if #F.Keys(cfg.profiles)<=1 then return nil,"Keep at least one combat profile" end
 local views={};for paneId,value in pairs(cfg.paneProfiles) do if value==key then views[#views+1]=paneId end end
 for _,paneId in ipairs(views) do self:SetPaneCombatProfile(paneId,nil) end
 cfg.profiles[key]=nil;if cfg.selected==key then cfg.selected=F.Keys(cfg.profiles)[1] end
 for _,spec in pairs(cfg.tabProfiles) do if spec.profile==key then spec.profile=cfg.selected;if spec.preset=="custom" then spec.preset="everything" end end end
 state(self).compiled[key]=nil
 if self.UpdateCombatTabBars then self:UpdateCombatTabBars() end
 self:RefreshMessages();return true
end
function CS:GetEvolutionCombatSummary()
 local cfg=combatConfig(self);local p=cfg.profiles[cfg.selected];local s=state(self)
 return (cfg.enabled and "Capture enabled" or "Capture off").."; collector "..(s.registered and "active" or "sleeping").."; "..s.count.." / "..cfg.capacity.." session events.\n"..p.name..": By "..p.doneBy.."; To "..p.doneTo.." ("..p.relation.."); events "..p.events..".\nNative combat filtering, repair and file logging remain independently available."
end
local function apply(self)
 local s=state(self);local cfg=combatConfig(self);s.compiled={};s.generation=s.generation+1
 if s.capacity and s.capacity~=cfg.capacity then self:ClearEvolutionCombat(true) end;s.capacity=cfg.capacity
 for _,pane in pairs(s.views) do if shown(pane) then self:RenderEvolutionCombatPane(pane) end end
 self:UpdateEvolutionCombatCollector()
end
CS:RegisterEvolutionInitializer(apply);CS:RegisterEvolutionApply(apply)
local function control(label,kind,key,section,desc,values,lo,hi)
 local selectedId=combatConfig(CS).selected
 local d=CS:EvolutionRow(label,kind,"evolution.combat.profiles."..selectedId.."."..key,section,desc,lo,hi);d.uid="combat.profile."..key
 d.get=function() local p=settings(CS).profiles[selectedId];return p and p[key] end
 d.set=function(_,v) local cfg=settings(CS);if not cfg.profiles[selectedId] then return end;local p=F.Copy(cfg.profiles[selectedId]);p[key]=v;local ok,why=validateProfile(p);if ok then cfg.profiles[selectedId]=p else CS:ForgeStatus(why,false) end end
 d.values=values;return d
end
local function choices(values) local out={};for _,v in ipairs(values) do out[#out+1]={label=v,value=v} end;return out end
CS:RegisterEvolutionRows(function(self,page)
 if page=="help" then return {{kind="action",label="Independent combat commands",section="Commands",run=function() CS:ShowForgeText("Combat commands",CS.Evolution.commands.combat.help,true) end}} end
 if page~="combat" then return {} end
 local cfg=combatConfig(self);local p=cfg.profiles[cfg.selected]
 local out={
  self:EvolutionRow("Independent combat capture","toggle","evolution.combat.enabled","Pane & profile","Off by default; creating a combat tab enables it. Capture continues while any combat tab exists, or a visible independent pane selects a combat profile. Native filters remain independent."),
  self:EvolutionRow("Shared event capacity","number","evolution.combat.capacity","Pane & profile","One bounded raw session ring for independent panes. Changing capacity clears this ring while preserving retained combat-tab history.",50,2000),
  {kind="select",label="Combat profile",section="Pane & profile",uid="combat.selected",path="evolution.combat.selected",selection=true,noApply=true,values=function() local a={};for _,key in ipairs(F.Keys(cfg.profiles)) do a[#a+1]={label=cfg.profiles[key].name,value=key} end;return a end},
  {kind="select",label="Pane",section="Pane & profile",path="evolution.combat.selectedPane",selection=true,noApply=true,values=function() local a={{label="Main pane",value="main"}};for _,v in ipairs(CS.forge.workspace.panes) do a[#a+1]={label=v.name,value=v.id} end;return a end},
  {kind="select",label="Pane source",section="Pane & profile",uid="combat.panesource",path="evolution.combat.paneProfiles."..cfg.selectedPane,get=function() return cfg.paneProfiles[cfg.selectedPane] or "none" end,set=function(_,v) CS:SetPaneCombatProfile(cfg.selectedPane,v) end,values=function() local a={{label="Ordinary chat tabs",value="none"}};for _,key in ipairs(F.Keys(cfg.profiles)) do a[#a+1]={label=cfg.profiles[key].name,value=key} end;return a end},
  {kind="text",label="New profile name",section="Pane & profile",path="evolution.combat.newName",desc="Name for a copy of the selected profile."},
  {kind="action",label="Copy selected profile",section="Pane & profile",run=function() local ok,why=CS:CopyEvolutionCombatProfile(cfg.selected,cfg.newName);if not ok then CS:ForgeStatus(why,false) end;CS:RefreshControlCenter() end},
  {kind="action",label="Delete selected profile",section="Pane & profile",run=function() local key=cfg.selected;CS:ConfirmConfigAction("Delete "..p.name.."?","Assigned independent panes return to ordinary chat. Combat tabs using this custom profile return to Everything.",function() local ok,why=CS:RemoveEvolutionCombatProfile(key);if not ok then CS:ForgeStatus(why,false) end;CS:RefreshControlCenter() end) end},
  control("Profile name","text","name","Sources","A local name; copied profiles are independent."),
  control("Done By","text","doneBy","Sources","Comma-separated self, pet, friends, enemies, neutral, unknown; or all."),
  control("Done To","text","doneTo","Sources","Same categories, evaluated independently for the destination."),
  control("Combine By/To","select","relation","Sources","Both requires both predicates. Either accepts an event matching either side.",{{label="Both source and target",value="both"},{label="Either source or target",value="either"}}),
  control("Source contains","text","source","Sources","Literal name or GUID substring; empty accepts all. No Lua patterns."),
  control("Target contains","text","target","Sources","Literal name or GUID substring; empty accepts all."),
  control("Event families / exact events","text","events","Types","all, damage, healing, miss, aura, cast, interrupt, dispel, power, death, enchant, summon, other; or exact original-client event names."),
  control("School mask","number","schoolMask","Types","0 all; combine Physical 1, Holy 2, Fire 4, Nature 8, Frost 16, Shadow 32, Arcane 64.",nil,0,127),
  control("Critical events","select","critical","Types","Require or exclude critical hits/heals.",choices({"any","only","exclude"})),
  control("Missed events","select","miss","Types","Require or exclude misses.",choices({"any","only","exclude"})),
  control("Miss results","text","missKinds","Types","all or ABSORB, BLOCK, DEFLECT, DODGE, EVADE, IMMUNE, MISS, PARRY, REFLECT, RESIST."),
  control("Spell contains / ID","text","spell","Types","Literal spell-name substring or exact numeric spell ID."),
  control("Minimum amount","number","minAmount","Types","Minimum selected raw/effective amount; 0 includes non-numeric events.",nil,0,1000000000),
  control("Maximum amount","number","maxAmount","Types","0 means no upper limit.",nil,0,1000000000),
  control("Amount display & filter","select","amountMode","Formatting","Effective subtracts overkill/overhealing using the original-client payload.",choices({"effective","raw"})),
  control("Color policy","select","colorMode","Colors","Type colors are independently editable; school uses original school bits.",choices({"type","school","custom"})),
  control("Custom / fallback color","color","color","Colors","Applies to this profile only."),
  control("Line format","text","format","Formatting","Use {message} for full combat sentences. Custom tokens: {time} {source} {target} {spell} {event} {amount} {result} {school} {extra}."),
  control("Timestamp prefix","toggle","timestamp","Formatting","Use this event's original timestamp with local clock formatting."),
  control("Pane line limit","number","maxLines","Settings","Visible line limit for this profile. Combat tabs have a separate retained-event limit; independent profile panes use the shared raw ring.",nil,50,2000),
  {kind="info",label="Combat status",section="Preview",desc=self:GetEvolutionCombatSummary()},
  {kind="info",label="Combat links",section="Preview",desc="Left-click a spell, player, or NPC for details. Right-click for filters in that view. Shift-click inserts the spell link or name into the active chat input."},
  {kind="info",label="Sample line",section="Preview",desc=self:FormatEvolutionCombat(self:CompileEvolutionCombatProfile(p),{timestamp=0,source="Player",target="Target",spell="Fireball",event="SPELL_DAMAGE",amount=900,rawAmount=1000,result="Critical",school=4,extra="",family="damage"})},
  {kind="action",label="Clear session combat",section="Settings",run=function() CS:ClearEvolutionCombat() end},
  {kind="action",label="Reset selected combat profile",section="Settings",run=function() local name=p.name;cfg.profiles[cfg.selected]=F.Copy(profile);cfg.profiles[cfg.selected].name=name;apply(CS);CS:RefreshControlCenter() end},
  {kind="action",label="Native combat view",section="Native combat",run=function() CS:OpenForgeCombatView() end},
  {kind="action",label="Native combat filter settings",section="Native combat",run=function() CS:ShowForgeCombatConfig() end}
 }
 local selectedId,paneId=cfg.selected,cfg.selectedPane
 for _,d in ipairs(out) do if d.uid=="combat.panesource" then d.get=function() return settings(CS).paneProfiles[paneId] or "none" end;d.set=function(_,v) CS:SetPaneCombatProfile(paneId,v) end end end
 for _,family in ipairs(F.Keys(families)) do
  local key=family;local d=self:EvolutionRow(key.." color","color","evolution.combat.profiles."..selectedId..".colors."..key,"Colors","Independent event-family color for this combat profile.")
  d.get=function() local item=settings(CS).profiles[selectedId];return item and item.colors[key] end
  d.set=function(_,v) local item=settings(CS).profiles[selectedId];if item and type(v)=="string" and v:match("^%x%x%x%x%x%x$") then item.colors[key]=v end end
  out[#out+1]=d
 end
 return out
end)
CS:RegisterEvolutionCommand("combat",function(self,args)
 local action,rest=args:match("^(%S*)%s*(.-)$");local cfg=combatConfig(self)
 local ok,why
 if action=="tab" then local id,err=self:CreateCombatLogTab(rest);self:ForgeStatus(id and "Combat log tab created." or err,not not id);return id
 elseif action=="preset" then local key=rest:lower();local id=self.frameDB.activeTab;ok,why=self:SetCombatTabPreset(id,key)
 elseif action=="view" then return self:OpenForgeCombatView()
 elseif action=="settings" then self:ShowControlCenter();self:SetControlPage("combat");return true
 elseif action=="repair" then return self:RepairNativeCombatLog("Manual command")
 elseif action=="recovery" then if rest=="on" or rest=="off" then self.forge.workflow.combat.enabled=rest=="on";self:ConfigureWorkflow();return true end;why="Use combat recovery on|off"
 elseif action=="on" or action=="off" then cfg.enabled=action=="on";apply(self);ok=true
 elseif action=="pane" then local paneId,key=rest:match("^(%S+)%s+(%S+)$");ok,why=self:SetPaneCombatProfile(paneId,key)
 elseif action=="copy" then local from,name=rest:match("^(%S+)%s+(.+)$");ok,why=self:CopyEvolutionCombatProfile(from,name)
 elseif action=="delete" then ok,why=self:RemoveEvolutionCombatProfile(rest)
 elseif action=="set" then
  local key,field,value=rest:match("^(%S+)%s+(%S+)%s+(.*)$");local p=cfg.profiles[key]
  if p and profile[field]~=nil and field~="colors" then
   local next=F.Copy(p);if type(profile[field])=="number" then value=tonumber(value) elseif type(profile[field])=="boolean" then if value=="true" then value=true elseif value=="false" then value=false else value=nil end end
   next[field]=value;ok,why=validateProfile(next);if ok then cfg.profiles[key]=next;apply(self) end
  else why="Unknown profile or editable field" end
 elseif action=="color" then
  local key,family,color=rest:match("^(%S+)%s+(%S+)%s+(%S+)$");local p=cfg.profiles[key]
  if p and families[family] and color and color:match("^%x%x%x%x%x%x$") then p.colors[family]=color;apply(self);ok=true else why="Use: combat color profile family RRGGBB" end
 elseif action=="clear" then self:ClearEvolutionCombat();ok=true
 elseif action=="list" or action=="" then local lines={self:GetEvolutionCombatSummary(),""};for _,key in ipairs(F.Keys(cfg.profiles)) do lines[#lines+1]=key.." = "..cfg.profiles[key].name end;self:ShowForgeText("Combat profiles",table.concat(lines,"\n"),true);return true
 else why="Unknown combat command; see Help > Independent combat commands" end
 self:ForgeStatus(ok and "Combat setting saved." or why or "Invalid combat command",ok);return ok
end,"/cs combat tab [name]\n/cs combat preset self|everything|tome|kills\n/cs combat view|settings|repair|recovery on|off\n/cs combat on|off|clear|list\n/cs combat pane main|paneID profileID|none\n/cs combat copy sourceID New name\n/cs combat delete profileID\n/cs combat set profileID field value\nFields: name, doneBy, doneTo, relation, events, schoolMask, critical, miss, missKinds, minAmount, maxAmount, source, target, spell, colorMode, color, format, amountMode, maxLines, timestamp\n/cs combat color profileID family RRGGBB\nProfiles are copied as part of ordinary data-only CS profile export/import. Imports remain inactive until applied. Native combat remains independently available.")

-- Real chat tabs backed by CS-owned records, independent of the native log buffer.
local tabPresets={self="Self",everything="Everything",tome="What happened to me?",kills="Kills",custom="Custom profile"}
local tabPresetProfiles={}
for _,key in ipairs({"self","everything","tome","kills"}) do
 local p=F.Copy(profile);p.name=tabPresets[key];p.timestamp=true;p.format="{message}"
 if key=="self" then p.doneBy="self,pet";p.doneTo="self,pet";p.relation="either"
 elseif key=="tome" then p.doneTo="self,pet";p.relation="both"
 elseif key=="kills" then p.events="death" end
 tabPresetProfiles[key]=p
end
function CS:IsCombatTab(tabId)
 return self.db and self.db.tabs and self.db.tabs[tabId] and self.db.tabs[tabId].kind=="combat" or false
end
function CS:GetCombatTabForPane(paneId)
 local tab
 if not paneId or paneId=="main" then tab=self.frameDB and self.frameDB.activeTab
 else local pane=self.forgePanes and self.forgePanes[paneId];if pane then tab=pane.cfg.tab end end
 return tab and self:IsCombatTab(tab) and tab or nil
end
function CS:GetCombatTabProfile(tabId)
 local cfg=settings(self);local spec=cfg.tabProfiles[tabId]
 if type(spec)~="table" then spec={preset="everything",profile="all"};cfg.tabProfiles[tabId]=spec end
 local p=spec.preset=="custom" and cfg.profiles[spec.profile] or tabPresetProfiles[spec.preset]
 return spec.preset=="custom" and spec.profile or ("tab_"..tostring(spec.preset)),p
end
function CS:GetCombatTabRoutingIds()
 local s=state(self)
 if not s.tabIds or s.tabProfile~=self.db then
  local ids={};for id,tab in pairs(self.db and self.db.tabs or {}) do if tab.kind=="combat" then ids[#ids+1]=id end end
  table.sort(ids,function(a,b) local x,y=self.db.tabs[a],self.db.tabs[b];if (x.order or 0)==(y.order or 0) then return a<b end;return (x.order or 0)<(y.order or 0) end)
  s.tabIds,s.tabProfile=ids,self.db
 end
 return s.tabIds
end
function CS:HasCombatTabs() return #self:GetCombatTabRoutingIds()>0 end
local rebuild=CS.RebuildTabs
function CS:RebuildTabs(...)
 if self.evolutionCombat then self.evolutionCombat.tabIds=nil end
 return rebuild(self,...)
end
function CS:CreateCombatLogTab(name)
 name=F.Trim(name or "");if name=="" then name="Combat Log" end
 local id=self:CreateCustomTab(name,true);if not id then return nil,"Unable to create the tab." end
 self.db.tabs[id].kind="combat";settings(self).tabProfiles[id]={preset="everything",profile="all"};settings(self).enabled=true
 self.forgeSelection.tabs=id;self:RebuildTabs();self:SetActiveTab(id);self:LayoutMainWindow();self:UpdateEvolutionCombatCollector()
 return id
end
function CS:SetCombatTabPreset(tabId,preset,custom)
 if not self:IsCombatTab(tabId) or not tabPresets[preset] then return nil,"Choose a combat tab and preset." end
 local cfg=settings(self);custom=custom or cfg.selected
 if preset=="custom" and not cfg.profiles[custom] then return nil,"Choose an existing custom combat profile." end
 cfg.tabProfiles[tabId]={preset=preset,profile=custom or "all"}
 for _,pane in pairs(state(self).views) do
  if pane._csCombatLinkFilter and pane._csCombatLinkFilter.tab==tabId then pane._csCombatLinkFilter=nil end
 end
 self.unread[tabId]=0;if self.watchUnread then self.watchUnread[tabId]=0 end
 self:RefreshMessages();for _,pane in pairs(self.forgePanes or {}) do if pane:IsShown() and pane.cfg.tab==tabId then self:RefreshForgePane(pane) end end
 self:RefreshTabs();self:UpdateCombatTabBars();return true
end
function CS:CombatTabRecordMatches(tabId,record)
 if type(record)~="table" or type(record.combatEvent)~="table" then return false end
 local s=state(self);local key,p=self:GetCombatTabProfile(tabId)
 return p and self:EvolutionCombatMatches(compiled(self,s,key,p),record.combatEvent) or false
end
function CS:NewCombatTabRecord(e)
 local s=state(self);s.commonProfile=s.commonProfile or self:CompileEvolutionCombatProfile(tabPresetProfiles.everything)
 local text,r,g,b=self:FormatEvolutionCombat(s.commonProfile,e)
 self.messageSerial=(self.messageSerial or 0)+1
 return {text=text,rawText=text,event="CS_COMBAT",source="combat",rgb={r=r,g=g,b=b},createdAt=GetTime(),messageId=self.messageSerial,combatEvent=e}
end
function CS:StoreCombatTabEvent(e)
 if not self:HasCombatTabs() then return end
 local record=self:NewCombatTabRecord(e);local cfg=settings(self)
 for _,tabId in ipairs(self:GetCombatTabRoutingIds()) do
  local match=self:CombatTabRecordMatches(tabId,record)
  self:AddLine(tabId,record,true,not match)
  local list=self.messages[tabId];while #list>cfg.tabLines do table.remove(list,1) end
 end
 local s=state(self)
 if self.tabActivityDirty and s.frame then
  s.flush=s.flush or function(owner) owner:SetScript("OnUpdate",nil);CS:RefreshChatActivityTabs() end
  s.frame:SetScript("OnUpdate",s.flush)
 end
end
local visible=CS.IsForgeRecordVisible
function CS:IsForgeRecordVisible(tabId,record)
 if self:IsCombatTab(tabId) and not self:CombatTabRecordMatches(tabId,record) then return false end
 return visible(self,tabId,record)
end
local renderLine=CS.GetRenderableLine
function CS:GetRenderableLine(record,tabId,...)
 tabId=tabId or self.frameDB.activeTab
 if self:IsCombatTab(tabId) and type(record)=="table" and record.combatEvent then
  local key,p=self:GetCombatTabProfile(tabId);local c=p and compiled(self,state(self),key,p)
  if c then local text,r,g,b=self:FormatEvolutionCombat(c,record.combatEvent);return string.format("|cff%02x%02x%02x%s|r",r*255,g*255,b*255,text) end
 end
 return renderLine(self,record,tabId,...)
end

function CS:LayoutCombatTabBar(frame)
 if not frame or not frame.chat then return end
 local id=frame==self.mainWindow and self.frameDB.activeTab or frame.cfg and frame.cfg.tab
 local active=self:IsCombatTab(id)
 local pane=frame==self.mainWindow and self.evolutionMainCombatView or frame
 local filter=pane._csCombatLinkFilter
 if filter then
  local key,p,_,tabId=selected(self,pane)
  filter=p and linkFilter(self,pane,key,tabId)
  pane._csCombatLinkFilter=filter or nil
 end
 local clear=frame.clearCombatLinkFilter
 if filter and not clear then
  clear=self:CreateButton(frame,"Clear filter",90,21);frame.clearCombatLinkFilter=clear
  clear:SetFrameLevel(frame.chat:GetFrameLevel()+2)
  clear:SetScript("OnClick",function() setLinkFilter(CS,pane,nil) end)
  self:SetSimpleTooltip(clear,"Clear combat filter","Show all retained events matching the selected combat preset or profile.")
 end
 local width=frame.chat:GetWidth()
 local reserved=0
 if filter then
  local clearWidth=math.min(90,width/2)
  clear:SetWidth(clearWidth);clear.text:SetText(clearWidth>=80 and "Clear filter" or "Clear");clear:Show()
  reserved=clearWidth+6
 elseif clear then clear:Hide() end
 local bar=frame.combatTabBar
 if not active then
  if bar then bar:Hide() end
  if filter then clear:ClearAllPoints();clear:SetPoint("TOPRIGHT",frame.chat,"TOPRIGHT",0,0) end
  return
 end
 if not bar then
  bar=CreateFrame("Frame",nil,frame);frame.combatTabBar=bar;bar:SetHeight(23);bar.buttons={}
  for _,preset in ipairs({"self","everything","tome","kills"}) do
   local key=preset;local b=self:CreateButton(bar,tabPresets[key],70,21);bar.buttons[key]=b
   b:SetScript("OnClick",function() CS:SetCombatTabPreset(bar.tabId,key) end)
   self:SetSimpleTooltip(b,tabPresets[key],key=="self" and "Combat involving you or your pet." or key=="tome" and "Events directed at you or your pet." or key=="kills" and "Deaths, kills and destroyed units." or "All supported combat events received by this client.")
  end
  bar.dropdown=self:CreateButton(bar,"View",130,21)
  bar.dropdown:SetScript("OnClick",function(anchor)
   local options={};for _,key in ipairs({"self","everything","tome","kills"}) do options[#options+1]={label=tabPresets[key],value=key} end
   for _,key in ipairs(F.Keys(settings(CS).profiles)) do options[#options+1]={label="Custom: "..settings(CS).profiles[key].name,value="custom:"..key} end
   CS:ForgeDropdown(anchor,options,nil,function(value) local custom=value:match("^custom:(.+)$");CS:SetCombatTabPreset(bar.tabId,custom and "custom" or value,custom) end)
  end)
 end
 bar.tabId=id;bar:ClearAllPoints();bar:SetPoint("BOTTOMLEFT",frame.chat,"TOPLEFT",0,3);bar:SetPoint("BOTTOMRIGHT",frame.chat,"TOPRIGHT",0,3)
 if filter then clear:ClearAllPoints();clear:SetPoint("TOPRIGHT",bar,"TOPRIGHT",0,0) end
 width=math.max(1,width-reserved);local cfg=settings(self);local spec=cfg.tabProfiles[id] or {preset="everything"};local long=width>=420
 local widths={self=44,everything=78,tome=long and 146 or 55,kills=42};local total=44+78+widths.tome+42+12
 local x=0
 if width>=total+36 then
  for _,key in ipairs({"self","everything","tome","kills"}) do local b=bar.buttons[key];b:ClearAllPoints();b:SetPoint("TOPLEFT",bar,"TOPLEFT",x,0);b:SetWidth(widths[key]);b.text:SetWidth(widths[key]-6);b.text:SetText(key=="tome" and not long and "To me" or tabPresets[key]);self:StyleChromeButton(b,spec.preset==key);b:Show();x=x+widths[key]+4 end
  bar.dropdown:SetWidth(28);bar.dropdown.text:SetText("...")
 else for _,b in pairs(bar.buttons) do b:Hide() end;bar.dropdown:SetWidth(math.min(250,width));bar.dropdown.text:SetText("View: "..(tabPresets[spec.preset] or "Everything"));x=0 end
 bar.dropdown.text:SetWidth(math.max(1,bar.dropdown:GetWidth()-6))
 bar.dropdown:ClearAllPoints();bar.dropdown:SetPoint("TOPLEFT",bar,"TOPLEFT",x,0);bar:Show()
end
function CS:UpdateCombatTabBars()
 if self.mainWindow then self:LayoutCombatTabBar(self.mainWindow) end
 for _,pane in pairs(self.forgePanes or {}) do self:LayoutCombatTabBar(pane) end
end
-- Keep the original container/tab-strip anchors. Restore only a reservation
-- that is still ours; another layout may already have supplied fresh anchors.
local function combatSpace(frame,reserve)
 if not frame or not frame.chat then return end
 local chat=frame.chat;local old=frame._combatSpace
 if old then
  local same=chat:GetNumPoints()==#old.applied
  if same then for i,a in ipairs(old.applied) do local b={chat:GetPoint(i)};for j=1,5 do if a[j]~=b[j] then same=false;break end end;if not same then break end end end
  if same and (not old.fixedHeight or math.abs(chat:GetHeight()-old.appliedHeight)<.01) then
   chat:ClearAllPoints();for _,a in ipairs(old.points) do chat:SetPoint(unpack(a)) end
   if old.fixedHeight then chat:SetHeight(old.height) end
  end
  frame._combatSpace=nil
 end
 if not reserve then return end
 local saved={points={},applied={},height=chat:GetHeight()};local bottom=false
 for i=1,chat:GetNumPoints() do local a={chat:GetPoint(i)};saved.points[i]=a;if a[1]:find("BOTTOM",1,true) then bottom=true end end
 chat:ClearAllPoints()
 for i,a in ipairs(saved.points) do local b={unpack(a)};if b[1]:find("TOP",1,true) then b[5]=(b[5] or 0)-26 end;chat:SetPoint(unpack(b));saved.applied[i]=b end
 saved.fixedHeight=not bottom
 if saved.fixedHeight then chat:SetHeight(math.max(1,saved.height-26));saved.appliedHeight=chat:GetHeight() end
 frame._combatSpace=saved
end
local panes=CS.LayoutForgePanes
function CS:LayoutForgePanes(...)
 combatSpace(self.mainWindow,false)
 for _,p in pairs(self.forgePanes or {}) do combatSpace(p,false) end
 local result=panes(self,...)
 if self.mainWindow then combatSpace(self.mainWindow,self:IsCombatTab(self.frameDB.activeTab));self:LayoutCombatTabBar(self.mainWindow) end
 for _,p in pairs(self.forgePanes or {}) do
  combatSpace(p,p.cfg and self:IsCombatTab(p.cfg.tab));self:LayoutCombatTabBar(p)
 end
 return result
end
if CS.SetWorkspaceTab then
 local workspaceTab=CS.SetWorkspaceTab
 function CS:SetWorkspaceTab(paneId,tabId,...)
  local old=self:GetCombatTabForPane(paneId);local result,why=workspaceTab(self,paneId,tabId,...)
  if result and (old or self:IsCombatTab(tabId)) then
   if paneId=="main" then self:LayoutMainWindow() else self:LayoutForgePanes() end
   self:UpdateEvolutionCombatCollector()
  end
  return result,why
 end
end
local activeTab=CS.SetActiveTab
function CS:SetActiveTab(id,...)
 local before=self:IsCombatTab(self.frameDB.activeTab);local result=activeTab(self,id,...)
 if result then if before~=self:IsCombatTab(id) then self:LayoutMainWindow() else self:UpdateCombatTabBars() end;self:UpdateEvolutionCombatCollector() end
 return result
end
local deleteTab=CS.DeleteForgeTab
function CS:DeleteForgeTab(id,...)
 local result,why=deleteTab(self,id,...)
 if result then settings(self).tabProfiles[id]=nil;self:UpdateEvolutionCombatCollector() end
 return result,why
end
local duplicateTab=CS.DuplicateForgeTab
function CS:DuplicateForgeTab(id,...)
 local source=settings(self).tabProfiles[id];local new,why=duplicateTab(self,id,...)
 if new and self:IsCombatTab(new) then settings(self).tabProfiles[new]=F.Copy(source or {preset="everything",profile="all"});settings(self).enabled=true;self:UpdateEvolutionCombatCollector() end
 return new,why
end

local archiveFields={timestamp="number",event="string",family="string",sourceGUID="string",targetGUID="string",source="string",target="string",sourceKind="string",targetKind="string",school="number",spell="string",spellID="number",extraSpellID="number",amount="number",rawAmount="number",amountMissing="boolean",extra="string",extraAmount="number",auraType="string",critical="boolean",overkill="number",overheal="number",absorbed="number",resisted="number",blocked="number",failed="boolean",miss="string",result="string"}
local function archiveEvent(e)
 if type(e)~="table" or not eventFamilies[e.event] or e.family~=eventFamilies[e.event] or not categories[e.sourceKind] or not categories[e.targetKind] or not number(e.timestamp,0,100000000000) then return end
 local out={}
 for key,kind in pairs(archiveFields) do
  local v=e[key]
  if v~=nil then
   if type(v)~=kind then return end
   if kind=="number" and not number(v,-1000000000000,1000000000000) then return end
   if kind=="string" and (#v>320 or v:find("[%z\1-\31]")) then return end
   out[key]=v
  end
 end
 if type(out.source)~="string" or type(out.target)~="string" or type(out.spell)~="string" or type(out.result)~="string" or type(out.amount)~="number" or type(out.rawAmount)~="number" or type(out.school)~="number" then return end
 return out
end
function CS:CombatArchiveKey() return self:GetCharacterKey().." / "..tostring(ChatSmithingDB.profile or "Default") end
function CS:SaveCombatTabHistory()
 local cfg=settings(self);local key=self:CombatArchiveKey()
 if not cfg.saveTabs then if ChatSmithingDB.combatTabArchives then ChatSmithingDB.combatTabArchives[key]=nil end;return end
 local ordered,seen={},{}
 for id,tab in pairs(self.db.tabs) do if tab.kind=="combat" then for _,r in ipairs(self.messages[id] or {}) do if type(r)=="table" and r.combatEvent and not seen[r] then seen[r]=true;ordered[#ordered+1]=r end end end end
 table.sort(ordered,function(a,b) return a.messageId<b.messageId end)
 local archive={version=1,records={},tabs={},seen=time and time() or 0};local indexes={}
 for i=math.max(1,#ordered-cfg.savedLimit+1),#ordered do local e=archiveEvent(ordered[i].combatEvent);if e then archive.records[#archive.records+1]=e;indexes[ordered[i]]=#archive.records end end
 for id,tab in pairs(self.db.tabs) do if tab.kind=="combat" then local refs={};for _,r in ipairs(self.messages[id] or {}) do if indexes[r] then refs[#refs+1]=indexes[r] end end;archive.tabs[id]=refs end end
 ChatSmithingDB.combatTabArchives=ChatSmithingDB.combatTabArchives or {};ChatSmithingDB.combatTabArchives[key]=archive
 local owners={};for owner,a in pairs(ChatSmithingDB.combatTabArchives) do owners[#owners+1]={key=owner,seen=type(a)=="table" and tonumber(a.seen) or 0} end
 table.sort(owners,function(a,b) return (a.seen or 0)>(b.seen or 0) end)
 for i=11,#owners do ChatSmithingDB.combatTabArchives[owners[i].key]=nil end
end
function CS:RestoreCombatTabHistory()
 local cfg=settings(self);if not cfg.saveTabs then return end
 local archive=ChatSmithingDB.combatTabArchives and ChatSmithingDB.combatTabArchives[self:CombatArchiveKey()]
 if type(archive)~="table" or archive.version~=1 or type(archive.records)~="table" or type(archive.tabs)~="table" then return end
 local key=self:CombatArchiveKey();if self._combatHistoryRestoredKey==key then return end;self._combatHistoryRestoredKey=key
 local records={};local first=math.max(1,#archive.records-cfg.savedLimit+1)
 for i=first,math.min(#archive.records,2000) do local e=archiveEvent(archive.records[i]);if e then local r=self:NewCombatTabRecord(e);r.restored=true;records[i]=r end end
 for id,refs in pairs(archive.tabs) do if self:IsCombatTab(id) and type(refs)=="table" then
  local n=0;for i=math.max(1,#refs-cfg.tabLines+1),math.min(#refs,5000) do local r=records[refs[i]];if r then self:AddLine(id,r,true,true);n=n+1 end end
 end end
 self:RefreshMessages()
end
CS:RegisterEvolutionInitializer(function(self) self:RestoreCombatTabHistory();self:UpdateCombatTabBars() end)
local applyProfile=CS.ApplyProfile
function CS:ApplyProfile(name,...)
 if not ChatSmithingDB.profiles[name] or InCombatLockdown and InCombatLockdown() then return applyProfile(self,name,...) end
 if name==ChatSmithingDB.profile then return applyProfile(self,name,...) end
 self:SaveCombatTabHistory()
 local result,why=applyProfile(self,name,...)
 if result then
  -- Combat archives belong to character/profile. Do not let reused tab IDs
  -- bring a previous profile's fight records into the newly selected one.
  for id,list in pairs(self.messages) do
   for i=#list,1,-1 do if type(list[i])=="table" and list[i].source=="combat" then table.remove(list,i) end end
   if self:IsCombatTab(id) then self.unread[id]=0;if self.chatClearFloors then self.chatClearFloors[id]=nil end end
  end
  self._combatHistoryRestoredKey=nil;self:RestoreCombatTabHistory();self:RefreshMessages()
 end
 return result,why
end

local function tabControl(label,kind,key,section,desc,values,lo,hi)
 local d=CS:EvolutionRow(label,kind,"evolution.combat."..key,section,desc,lo,hi);d.values=values;return d
end
local disabledReason=CS.ConfigDisabledReason
function CS:ConfigDisabledReason(d)
 local why=disabledReason(self,d);if why then return why end
 if d.applyKind=="routing" and self:IsCombatTab(d.applyTab) then return "Combat tabs use Combat tab view and Custom combat profile below. Edit detailed combat filters in Tabs & panes > Combat view." end
end
CS:RegisterEvolutionRows(function(self,page)
 if page~="tabs" and page~="combat" then return {} end
 local rows={
  {kind="action",label="Create combat log tab",section="Combat log tabs",desc="Add a real CS tab with Self, Everything, What happened to me? and Kills. Uses CS-owned records; native log clears do not delete captured history.",run=function() local id,why=self:CreateCombatLogTab(self.forgeForm.tabName);if not id then self:ForgeStatus(why,false) end;self:RefreshControlCenter() end},
 }
 local id=self.forgeSelection.tabs or self.frameDB.activeTab
 if self:IsCombatTab(id) then
  local cfg=settings(self);local spec=cfg.tabProfiles[id] or {preset="everything",profile="all"};cfg.tabProfiles[id]=spec
  local d={label="Combat tab view",kind="select",section="Selected combat tab",get=function() return spec.preset end,set=function(_,v) self:SetCombatTabPreset(id,v,spec.profile) end,values={{label="Self",value="self"},{label="Everything",value="everything"},{label="What happened to me?",value="tome"},{label="Kills",value="kills"},{label="Custom profile",value="custom"}}};rows[#rows+1]=d
  rows[#rows+1]={label="Custom combat profile",kind="select",section="Selected combat tab",get=function() return spec.profile end,set=function(_,v) spec.profile=v;if spec.preset=="custom" then self:SetCombatTabPreset(id,"custom",v) end end,values=function() local a={};for _,key in ipairs(F.Keys(cfg.profiles)) do a[#a+1]={label=cfg.profiles[key].name,value=key} end;return a end}
 end
 if page=="combat" then
  rows[#rows+1]=tabControl("Combat-tab retained events","number","tabLines","Independent combat history","Shared record objects with bounded per-tab references. Quick filters use these captured events; no native log reread.",nil,50,5000)
  rows[#rows+1]=tabControl("Save combat tabs across reloads","toggle","saveTabs","Independent combat history","Off by default. Saves a bounded data-only copy for this character/profile at logout or UI reload. Independent of ordinary chat saving. Up to ten recent character/profile archives.")
  rows[#rows+1]=tabControl("Saved unique combat events","number","savedLimit","Independent combat history","One copy of each event shared between saved tabs; oldest events are discarded beyond this limit.",nil,50,2000)
  rows[#rows+1]={kind="action",label="Delete saved combat-tab archive",section="Independent combat history",desc="Remove this character/profile's stored combat archive. Current session history stays visible.",run=function() if ChatSmithingDB.combatTabArchives then ChatSmithingDB.combatTabArchives[self:CombatArchiveKey()]=nil end;self:ForgeStatus("Saved combat archive removed.",true) end}
  rows[#rows+1]={kind="info",label="Independent capture and recovery",section="Independent combat history",desc="Native CombatLogClearEntries and native frame clears never delete CS-owned records. If the client stops emitting combat events, no addon can reconstruct the missing events. Existing combat-feed recovery remains available below."}
 end
 return rows
end)

end)
