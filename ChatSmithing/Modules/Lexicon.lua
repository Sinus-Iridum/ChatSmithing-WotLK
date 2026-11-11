-- Data-only Hunspell lexicons. Index work is sliced; lookup never scans the dictionary.
local CS,F=ChatSmithing,ChatSmithing.Forge
local ControlTooltip=CS:GetUITooltip()
CS:RegisterEvolutionLoader("Lexicon",function()
CS.lexiconResources={};CS.lexiconIndexes={};CS.lexiconJobs={}
CS:RegisterEvolution("language",{debounce=.35,candidateLimit=512,cacheLimit=256,importAffixes={},imports={},draft="",testLanguage=""},function(o)
 if not CS:EvolutionNumber(o.debounce,.1,2) or not CS:EvolutionNumber(o.candidateLimit,64,1024) or not CS:EvolutionNumber(o.cacheLimit,32,512) then return nil,"Invalid dictionary work limits" end
 if type(o.imports)~="table" or type(o.importAffixes)~="table" or type(o.draft)~="string" or #o.draft>4000 or type(o.testLanguage)~="string" then return nil,"Invalid language data" end
 local n=0;for id,text in pairs(o.imports) do n=n+1;if n>8 or type(id)~="string" or not id:match("^[%w_%-]+$") or #id>20 or type(text)~="string" or #text>500000 then return nil,"Invalid imported dictionary" end;local aff=o.importAffixes[id];if aff~=nil and (type(aff)~="string" or #aff>250000) then return nil,"Invalid imported affixes" end end
 local bytes=0;for id,text in pairs(o.imports) do bytes=bytes+#text+#(o.importAffixes[id] or "") end;if bytes>750000 then return nil,"Imported language data exceeds profile budget" end
 return true
end)
local function config() return CS:GetEvolution("language") end
function CS:RegisterLexiconResource(id,meta,loader) self.lexiconResources[id]={meta=meta,load=loader} end
local unicodeLower={}
do local highs=F.Characters("ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÐÑÒÓÔÕÖØÙÚÛÜÝÞŠŽŒŸ");local lows=F.Characters("àáâãäåæçèéêëìíîïðñòóôõöøùúûüýþšžœÿ");for i,c in ipairs(highs) do unicodeLower[c]=lows[i] end end
local function normalize(word)
 return tostring(word or ""):gsub("’","'"):gsub("[A-Z]",function(c) return string.char(c:byte()+32) end):gsub("[\194-\244][\128-\191]+",function(c) return unicodeLower[c] or c end):gsub("^['%-]+",""):gsub("['%-]+$","")
end
local function flagsContain(flags,flag) return flag=="" or flags and flags:find(flag,1,true)~=nil end
-- The original client has a much smaller allocation envelope than the test
-- runtime. Keep dictionary hash blocks small, and share affix condition tokens.
local function indexMap(dict)
 local pages={};dict.indexPageSets[#dict.indexPageSets+1]=pages
 local function pageFor(key,create)
  local hash=0;for i=1,#key do hash=(hash*33+key:byte(i))%4096 end
  local page=pages[hash];if not page and create then page={count=0,values={}};pages[hash]=page end
  return page
 end
 return setmetatable({},{__index=function(_,key) local p=pageFor(key);return p and p.values[key] end,__newindex=function(_,key,value)
  local p=pageFor(key,true);if p.values[key]==nil and value~=nil then
   if p.count>=1024 then error("Dictionary index block limit reached") end
   p.count=p.count+1;dict.maxIndexPage=math.max(dict.maxIndexPage or 0,p.count)
  end;p.values[key]=value
 end})
end
local accents={['á']='a',['à']='a',['â']='a',['ã']='a',['ä']='a',['å']='a',['é']='e',['è']='e',['ê']='e',['ë']='e',['í']='i',['ì']='i',['î']='i',['ï']='i',['ó']='o',['ò']='o',['ô']='o',['õ']='o',['ö']='o',['ú']='u',['ù']='u',['û']='u',['ü']='u',['ç']='c',['ñ']='n'}
local function unaccent(word) return (word:gsub('[\194-\244][\128-\191]+',function(c) return accents[c] or c end)) end
local ruleFields={kind=1,flag=2,strip=3,add=4,continuation=5,condition=6,tokens=7,cross=8}
local ruleMeta={__index=function(rule,name) return rawget(rule,ruleFields[name]) end}
local function byteLessEqual(a,b)
 for i=1,math.min(#a,#b) do local x,y=a:byte(i),b:byte(i);if x~=y then return x<y end end;return #a<=#b
end
local function packedGet(index,key)
 local lo,hi,best=1,#index.first,nil
 while lo<=hi do local mid=math.floor((lo+hi)/2);if byteLessEqual(index.first[mid],key) then best=mid;lo=mid+1 else hi=mid-1 end end
 if not best then return nil end;local block=index.blocks[best];local _,stop=block:find("\n"..key.."\t",1,true)
 if stop then local last=block:find("\n",stop+1,true) or #block+1;return block:sub(stop+1,last-1) end
 return nil
end
local function unpackWords(value,limit)
 local words={};for word in tostring(value or ""):gmatch("[^|]+") do words[#words+1]=word;if #words>=(limit or 1024) then break end end;return words
end
local function compiledMaps(dict,data)
 dict.compiled=data
 dict.roots=setmetatable({},{__index=function(_,key) return packedGet(data.roots,key) end})
 dict.accents=setmetatable({},{__index=function(_,key) return unpackWords(packedGet(data.accents,key),8) end})
 dict.buckets=setmetatable({},{__index=function(_,key)
  local value=packedGet(data.buckets,key);local id=tonumber(value);if not id then return nil end
  local out={};for _,chunk in ipairs(data.lists[id] or {}) do for word in chunk:gmatch("[^|]+") do out[#out+1]=word;if #out>=1024 then return out end end end;return out
 end})
end
local function conditionTokens(pattern)
 local chars=F.Characters(pattern);local tokens,i={},1
 while i<=#chars do
  local c=chars[i]
  if c=="[" then local token={set={},neg=chars[i+1]=="^"};i=i+(token.neg and 2 or 1);while i<=#chars and chars[i]~="]" do token.set[chars[i]]=true;i=i+1 end;tokens[#tokens+1]=token
  else tokens[#tokens+1]=c end;i=i+1
 end
 return tokens
end
local function matchesCondition(word,rule)
 if rule.condition=="." then return true end
 local chars=F.Characters(word);local tokens=rule.tokens;local start=rule.kind=="PFX" and 1 or #chars-#tokens+1;if start<1 then return false end
 for i,t in ipairs(tokens) do local c=chars[start+i-1];if not c then return false end;if type(t)=="table" then if (not not t.set[c])==t.neg then return false end elseif t~="." and t~=c then return false end end
 return true
end
local function affixLine(dict,line)
 line=line:gsub("\r$","");local kind,flag,a,b,c=line:match("^([A-Z]+)[ \t]+([^ \t]+)[ \t]+([^ \t]+)[ \t]+([^ \t]+)[ \t]+([^ \t]+)")
 if (kind=="PFX" or kind=="SFX") and flag and a and b and c then
  local add,continuation=b:match("^([^/]+)/?(.*)$");add=add=="0" and "" or add
  local tokens=dict.conditions[c];if not tokens then tokens=conditionTokens(c);dict.conditions[c]=tokens end
  local rule=setmetatable({kind,flag,a=="0" and "" or a,add,continuation or "",c,tokens,dict.cross[kind..flag]},ruleMeta)
  local index=kind=="PFX" and dict.prefix or dict.suffix;index[add]=index[add] or {};index[add][#index[add]+1]=rule;dict.ruleCount=dict.ruleCount+1
 else
  local k,f,cross=line:match("^(PFX)[ \t]+([^ \t]+)[ \t]+([YN])[ \t]+%d+");if not k then k,f,cross=line:match("^(SFX)[ \t]+([^ \t]+)[ \t]+([YN])[ \t]+%d+") end
  if k then dict.cross[k..f]=cross=="Y" end
  local key,value=line:match("^(FORBIDDENWORD)[ \t]+([^ \t]+)");if key then dict.forbiddenFlag=value end
  key,value=line:match("^(NEEDAFFIX)[ \t]+([^ \t]+)");if key then dict.needFlag=value end
  key,value=line:match("^(ONLYINCOMPOUND)[ \t]+([^ \t]+)");if key then dict.compoundOnlyFlag=value end
  key,value=line:match("^(NOSUGGEST)[ \t]+([^ \t]+)");if key then dict.noSuggestFlag=value end
  local br=line:match("^BREAK[ \t]+([^ \t0-9]+)");if br then dict.breaks[#dict.breaks+1]=br end
 end
end
local function dictionaryLine(dict,line)
 line=line:gsub("\r$","");local entry=line:match("^([^ \t\r\n\f\v]+)");if not entry or entry:match("^%d+$") then return end
 local word,flags=entry:match("^([^/]+)/?(.*)$");if not word or #word>96 or word:find("[|%z\1-\31\127]") then return end
 local low=normalize(word);if low=="" then return end
 local prior=dict.roots[low];if prior==nil then dict.count=dict.count+1;dict.roots[low]=flags or ""
  if not flagsContain(flags,dict.noSuggestFlag or "\0") and not flagsContain(flags,dict.forbiddenFlag or "\0") and low:match("^[%a\128-\255]") then
   local chars=F.Characters(low);local prefix=(chars[1] or "")..(chars[2] or "");local key=prefix..":"..#chars;dict.buckets[key]=dict.buckets[key] or {};dict.buckets[key][#dict.buckets[key]+1]=low
   local folded=unaccent(low);if folded~=low then
    local variants=dict.accents[folded];if not variants then variants={};dict.accents[folded]=variants end
    if #variants<8 then variants[#variants+1]=low end
   end
  end
 else dict.roots[low]=prior..(flags or "") end
 if dict.forbiddenFlag and flagsContain(flags,dict.forbiddenFlag) then dict.forbidden[low]=true end
end
function CS:StepLexicon(job,limit,milliseconds)
 if job.done then return true,0 end
 local dict=job.dict;local operations=0;local started=milliseconds and debugprofilestop and debugprofilestop()
 while operations<(limit or 600) do
  local data=job.phase=="aff" and job.aff or job.dic
  if job.pos>#data then
   if job.phase=="aff" then job.phase="dic";job.pos=1;if dict.compiled then dict.count=dict.compiled.count end else dict.ready=true;dict.state="ready";job.done=true;job.dic=nil;job.aff=nil;dict.job=nil;dict.conditions=nil;dict.cache={};dict.cacheOrder={};if self.OnWritingDictionaryReady then self:OnWritingDictionaryReady(dict.id) end;return true,operations end
  else
   local stop=data:find("\n",job.pos,true) or #data+1;local line=data:sub(job.pos,stop-1);job.pos=stop+1;operations=operations+1
   if job.phase=="aff" then affixLine(dict,line) else dictionaryLine(dict,line) end
   if started and operations%16==0 and debugprofilestop()-started>=milliseconds then break end
  end
 end
 dict.indexOperations=(dict.indexOperations or 0)+operations;return false,operations
end
function CS:EnsureLexicon(id,synchronous)
 local existing=self.lexiconIndexes[id];if existing and (existing.ready or existing.state=="failed") then return existing end
 local resource=self.lexiconResources[id];local custom=config().imports[id]
 if not resource and not custom then return nil end
 local job=existing and existing.job
 if not job then
  -- Only one full language index is retained. Personal/imported source data is
  -- separate and survives language switches; inactive expanded indexes do not.
  for other,index in pairs(self.lexiconIndexes) do if other~=id then if index.job then index.job.done=true;index.job.dic=nil;index.job.aff=nil end;self.lexiconIndexes[other]=nil end end
  local dic,aff,packed;if custom then dic,aff=custom,config().importAffixes[id] or "" else dic,aff,packed=resource.load() end
  local dict={id=id,indexPageSets={},forbidden={},prefix={},suffix={},cross={},breaks={},conditions={},count=0,ruleCount=0,ready=false,state="indexing",meta=resource and resource.meta or {label=id.." (imported)",license="User supplied",coverage="Imported roots and supported affixes"}}
  if packed then compiledMaps(dict,packed) else dict.roots=indexMap(dict);dict.buckets=indexMap(dict);dict.accents=indexMap(dict) end
  job={dict=dict,dic=dic or "",aff=aff or "",phase="aff",pos=1};dict.job=job;self.lexiconIndexes[id]=dict;self.lexiconJobs[#self.lexiconJobs+1]=job;existing=dict
 end
 if synchronous then while not job.done do if not self:RunLexiconStep(job,10000) then break end end
 else
  if not self.lexiconWorker then local worker=CreateFrame("Frame");worker:Hide();self.lexiconWorker=worker;worker:SetScript("OnUpdate",function(owner)
   if not CS.forge or not CS.forge.writing.enabled then owner:Hide();return end
   local current=CS.lexiconJobs[1];while current and current.done do table.remove(CS.lexiconJobs,1);current=CS.lexiconJobs[1] end
   if not current then owner:Hide();return end;CS:RunLexiconStep(current,debugprofilestop and 600 or 120,2)
   if current.done and #CS.lexiconJobs==1 then table.remove(CS.lexiconJobs,1);owner:Hide() end
  end) end
  self.lexiconWorker:Show()
 end
 return existing
end
function CS:RunLexiconStep(job,limit,milliseconds)
 local ok,done=pcall(self.StepLexicon,self,job,limit,milliseconds)
 if ok then return true,done end
 -- Stop a failed job once, release its expanded tables and keep chat usable.
 local d=job.dict;job.done=true;job.dic=nil;job.aff=nil;d.job=nil;d.ready=false;d.state="failed";d.error=tostring(done):sub(1,160)
 d.roots={};d.forbidden={};d.prefix={};d.suffix={};d.buckets={};d.accents={};d.compiled=nil;d.conditions=nil;d.indexPageSets={}
 return false
end
local function allowedRoot(dict,word,flag,affixed)
 local flags=dict.roots[word];return flags~=nil and not dict.forbidden[word] and (not dict.forbiddenFlag or not flagsContain(flags,dict.forbiddenFlag)) and (not flag or flagsContain(flags,flag)) and (affixed or not dict.needFlag or not flagsContain(flags,dict.needFlag)) and (not dict.compoundOnlyFlag or not flagsContain(flags,dict.compoundOnlyFlag))
end
function CS:AutomaticDictionaryReady()
 local id=self.forge.writing.language;if not self.lexiconResources[id] and not config().imports[id] then return true end
 local d=self:EnsureLexicon(id);return d and d.ready or false
end
function CS:GetAccentCorrection(word)
 local low=normalize(word);local dict=self:EnsureLexicon(self.forge.writing.language)
 if not dict or not dict.ready or self:LexiconContains(dict,low) then return nil end
 local folded=unaccent(low);local result
 for _,candidate in ipairs(dict.accents[folded] or {}) do
  if candidate~=low and unaccent(candidate)==folded and allowedRoot(dict,candidate,nil,false) then
   if result and result~=candidate then return nil end;result=candidate
  end
 end
 return result
end
local function inverse(word,rule)
 local stem
 if rule.kind=="PFX" then if word:sub(1,#rule.add)~=rule.add then return nil end;stem=rule.strip..word:sub(#rule.add+1)
 else if #rule.add>0 and word:sub(-#rule.add)~=rule.add then return nil end;stem=(#rule.add>0 and word:sub(1,#word-#rule.add) or word)..rule.strip end
 return matchesCondition(stem,rule) and stem or nil
end
function CS:LexiconContains(dict,word,compound)
 word=normalize(word);if dict.forbidden[word] then return false end
 if #word>96 then return false end
 if allowedRoot(dict,word,nil,false) then dict.lastAttempts=0;return true end
 local budget=4096;local attempts=0;local suffixes={};local chars=F.Characters(word);local prefixes={};local starts,ends={""},{""};local p,s="",""
 for i=1,#chars do p=p..chars[i];starts[#starts+1]=p;s=chars[#chars-i+1]..s;ends[#ends+1]=s end
 for _,add in ipairs(ends) do for _,r in ipairs(dict.suffix[add] or {}) do
  attempts=attempts+1;if attempts>budget then dict.lastAttempts=attempts;return false end;local stem=inverse(word,r)
  if stem then if allowedRoot(dict,stem,r.flag,true) then dict.lastAttempts=attempts;return true end;suffixes[#suffixes+1]={stem=stem,rule=r} end
 end end
 for _,add in ipairs(starts) do for _,r in ipairs(dict.prefix[add] or {}) do
  attempts=attempts+1;if attempts>budget then dict.lastAttempts=attempts;return false end;local stem=inverse(word,r)
  if stem then if allowedRoot(dict,stem,r.flag,true) then dict.lastAttempts=attempts;return true end;prefixes[#prefixes+1]={stem=stem,rule=r} end
 end end
 for _,sfx in ipairs(suffixes) do
  for _,pfx in ipairs(prefixes) do
   attempts=attempts+1;if attempts>budget then dict.lastAttempts=attempts;return false end
   if sfx.rule.cross and pfx.rule.cross then local stem=inverse(sfx.stem,pfx.rule);if stem and allowedRoot(dict,stem,sfx.rule.flag,true) and flagsContain(dict.roots[stem],pfx.rule.flag) then dict.lastAttempts=attempts;return true end end
  end
  -- A second suffix may only follow its explicitly declared continuation class.
  local stemEnds={""};local stemChars=F.Characters(sfx.stem);local ending="";for i=#stemChars,1,-1 do ending=stemChars[i]..ending;stemEnds[#stemEnds+1]=ending end
  for _,add in ipairs(stemEnds) do for _,r in ipairs(dict.suffix[add] or {}) do
   attempts=attempts+1;if attempts>budget then dict.lastAttempts=attempts;return false end
   if r.continuation~="" and flagsContain(r.continuation,sfx.rule.flag) then local stem=inverse(sfx.stem,r);if stem and allowedRoot(dict,stem,r.flag,true) then dict.lastAttempts=attempts;return true end end
  end end
 end
 dict.lastAttempts=attempts
 if not compound then
  if word:find("-",1,true) then local count=0;local ok=true;for part in word:gmatch("[^%-]+") do count=count+1;if count>4 or not self:LexiconContains(dict,part,true) then ok=false;break end end;if ok and count>1 then return true end end
  for _,br in ipairs(dict.breaks) do if br:sub(1,1)=="^" then local prefix=br:sub(2);if word:sub(1,#prefix)==prefix and self:LexiconContains(dict,word:sub(#prefix+1),true) then return true end elseif br:sub(-1)=="$" then local ending=br:sub(1,-2);if word:sub(-#ending)==ending and self:LexiconContains(dict,word:sub(1,#word-#ending),true) then return true end end end
 end
 return false
end
local known=CS.IsKnownWord
function CS:IsKnownWord(word)
 local low=normalize(word);local id=self.forge.writing.language;local personal=self.forge.writing.customWords[id]
 if personal and personal[low] then return true end
 if #F.Characters(low)<2 or low:find("%d") or low:find("[|/@]") then return true end
 if self.classCache and (self.classCache[low] or self.classCache[word]) then return true end
 if self.forgePlayerInfo and self.forgePlayerInfo[low] then return true end
 local dict=self:EnsureLexicon(id);if not dict or not dict.ready then return known(self,word) end
 if self.forge.writing.misspelled and WordDict and type(WordDict.Contains)=="function" then local ok,result=pcall(WordDict.Contains,WordDict,word);if ok and result then return true end end
 if dict.cache[low]~=nil then return dict.cache[low] end
 local result=self:LexiconContains(dict,low);dict.cache[low]=result;dict.cacheOrder[#dict.cacheOrder+1]=low
 if #dict.cacheOrder>config().cacheLimit then dict.cache[table.remove(dict.cacheOrder,1)]=nil end
 return result
end
local function editDistance(a,b,cutoff)
 cutoff=cutoff or 2;local x,y=F.Characters(a),F.Characters(b);if math.abs(#x-#y)>cutoff then return cutoff+1 end;local prior={};for j=0,#y do prior[j]=j end
 for i=1,#x do local row={[0]=i};local best=i;for j=1,#y do row[j]=math.min(row[j-1]+1,prior[j]+1,prior[j-1]+(x[i]==y[j] and 0 or 1));best=math.min(best,row[j]) end;if best>cutoff then return cutoff+1 end;prior=row end
 return prior[#y]
end
local suggestions=CS.GetWordSuggestions
function CS:GetWordSuggestions(word,limit)
 local low=normalize(word);local personal=self.forge.writing.replacements[low];if personal and personal~="" then return {personal} end
 local dict=self:EnsureLexicon(self.forge.writing.language);if not dict or not dict.ready then return suggestions(self,word,limit) end
 if #low>64 then return {} end
 local chars=F.Characters(low);local found,seen={},{};local operations=0;local cap=math.floor(config().candidateLimit)
 -- Manual choices can recover a longer word with several missing letters.
 -- Automatic accent/personal correction remains a separate, unchanged path.
 local cutoff=#chars>=6 and 3 or 2
 local function add(candidate,accent)
  if operations>=cap or seen[candidate] then return end;seen[candidate]=true;operations=operations+1
  if dict.forbidden[candidate] or dict.noSuggestFlag and flagsContain(dict.roots[candidate],dict.noSuggestFlag) or not allowedRoot(dict,candidate,nil,false) then return end;local score=editDistance(low,candidate,cutoff);if accent or score<=cutoff then found[#found+1]={word=candidate,score=score,accent=accent and 0 or 1} end
 end
 for _,candidate in ipairs(dict.accents[unaccent(low)] or {}) do add(candidate,true) end
 if limit==1 and #found==1 then dict.lastCandidates=operations;return {found[1].word} end
 local function direct(candidate) if dict.roots[candidate]~=nil then add(candidate) end end
 for i=1,#chars do
  local copy={};for j=1,#chars do if j~=i then copy[#copy+1]=chars[j] end end;direct(table.concat(copy))
  if i<#chars then local swap={};for j=1,#chars do swap[j]=chars[j] end;swap[i],swap[i+1]=swap[i+1],swap[i];direct(table.concat(swap)) end
 end
 local alphabet=F.Characters("abcdefghijklmnopqrstuvwxyzáàâãéêíóôõúüç'")
 for i=1,math.min(#chars+1,48) do for _,c in ipairs(alphabet) do
  local before=table.concat(chars,"",1,i-1);local after=table.concat(chars,"",i,#chars);direct(before..c..after)
  if i<=#chars then direct(before..c..table.concat(chars,"",i+1,#chars)) end
 end end
 local prefix=(chars[1] or "")..(chars[2] or "")
 for size=math.max(1,#chars-cutoff),#chars+cutoff do for _,candidate in ipairs(dict.buckets[prefix..":"..size] or {}) do add(candidate);if operations>=cap then break end end;if operations>=cap then break end end
 table.sort(found,function(a,b) if a.accent~=b.accent then return a.accent<b.accent end;return a.score==b.score and a.word<b.word or a.score<b.score end)
 dict.lastCandidates=operations;local out={};for i=1,math.min(limit or 4,#found) do out[#out+1]=found[i].word end;return out
end
function CS:GetLanguageStatus(id)
 id=id or self.forge.writing.language;local resource=self.lexiconResources[id];local dict=self.lexiconIndexes[id]
 if dict and dict.state=="failed" then return id..": dictionary indexing stopped: "..tostring(dict.error)..". Personal corrections remain available. Use Retry selected dictionary to try again." end
 if resource then return resource.meta.label..": "..(dict and (dict.ready and (dict.count.." indexed roots, "..dict.ruleCount.." affix rules") or ("indexing — "..dict.count.." roots ready")) or (resource.meta.roots.." source entries; index loads on demand"))..". "..resource.meta.coverage..". License: "..resource.meta.license..". Source: "..resource.meta.source end
 if config().imports[id] then return id..": imported data; "..(dict and dict.ready and dict.count.." indexed roots" or "index loads on demand")..". Source/license supplied by the importer." end
 return id..": starter / personal vocabulary only; full resource unavailable. Suggestions use the starter fallback."
end
function CS:ImportHunspellDictionary(id,dic,aff)
 id=F.Trim(id or "");if not id:match("^[%w_%-]+$") or #id>20 then return nil,"Use a short language identifier." end
 if self.lexiconResources[id] then return nil,"Choose a new language ID for imported roots; bundled dictionaries remain intact. Use personal vocabulary to add words." end
 if type(dic)~="string" or #dic>500000 or type(aff or "")~="string" or #(aff or "")>250000 then return nil,"Import limit: 500000 dictionary bytes and 250000 affix bytes." end
 local bytes=#dic+#(aff or "");for key,text in pairs(config().imports) do if key~=id then bytes=bytes+#text+#(config().importAffixes[key] or "") end end;if bytes>750000 then return nil,"Imported language data is limited to 750000 bytes across all languages so profiles remain portable." end
 if aff and aff~="" then
  if not aff:match("SET%s+UTF%-8") then return nil,"Imported affixes must declare SET UTF-8." end
  local mode=aff:match("FLAG%s+(%S+)");if mode and mode~="UTF-8" then return nil,"Only UTF-8 single-character affix flags are supported." end
  for _,unsupported in ipairs({"CIRCUMFIX","COMPLEXPREFIXES","AF","COMPOUNDFLAG","COMPOUNDRULE","KEEPCASE"}) do if ("\n"..aff):find("\n"..unsupported.."%s") then return nil,"Unsupported imported Hunspell directive: "..unsupported end end
 end
 local count=0;for line in (dic.."\n"):gmatch("([^\r\n]*)[\r\n]") do if line:match("^[%a\128-\255]") then count=count+1 end end;if count==0 then return nil,"Paste UTF-8 dictionary words, one per line; imports never execute Lua." end
 config().imports[id]=dic;config().importAffixes[id]=aff or "";self.lexiconIndexes[id]=nil;self.forge.writing.language=id;self:RegisterLanguage(id,id.." (imported)","");self:EnsureLexicon(id);return count
end
function CS:ExportPersonalDictionary(id)
 local words={};for word,enabled in pairs(self.forge.writing.customWords[id or self.forge.writing.language] or {}) do if enabled then words[#words+1]=word end end;table.sort(words);return table.concat(words,"\n")
end
local addWord=CS.AddDictionaryWord
function CS:AddDictionaryWord(word)
 word=normalize(F.Trim(word));if word=="" or #word>64 or word:find("[ \t\r\n\f\v|/0-9%z\1-\31\127]") then return nil,"Enter one UTF-8 word." end
 if self.lexiconResources[self.forge.writing.language] or config().imports[self.forge.writing.language] then local id=self.forge.writing.language;self.forge.writing.customWords[id]=self.forge.writing.customWords[id] or {};local words=self.forge.writing.customWords[id];if not words[word] then local count=0;for _ in pairs(words) do count=count+1 end;if count>=5000 then return nil,"Maximum 5000 personal words per language." end end;words[word]=true;return true end
 return addWord(self,word)
end
local loadCustom=CS.LoadCustomLanguages
function CS:LoadCustomLanguages()
 loadCustom(self)
 for id in pairs(config().imports) do if not self.languages[id] then self:RegisterLanguage(id,id.." (imported)","") end end
 for id,r in pairs(self.lexiconResources) do if self.languages[id] then self.languages[id].label=r.meta.label end end
end
CS:RegisterEvolutionInitializer(function(self)
 self:LoadCustomLanguages();if self.forge.writing.enabled then self:EnsureLexicon(self.forge.writing.language) end
 local timer=self.writingTimer;local edit=self.mainWindow and self.mainWindow.input
 if timer and edit then edit:HookScript("OnTextChanged",function() if self.forge.writing.enabled then timer.due=GetTime()+config().debounce else timer:Hide() end end) end
 local button=self.mainWindow and self.mainWindow.writingStatus
 if button then button:SetScript("OnEnter",function(owner) if ControlTooltip then ControlTooltip:SetOwner(owner,"ANCHOR_TOPRIGHT");ControlTooltip:SetText("Writing assistant");ControlTooltip:AddLine(CS:GetLanguageStatus(),.8,.9,1,true);ControlTooltip:AddLine("Click for suggestions; replacements require an explicit choice.",.7,.8,.9,true);ControlTooltip:Show() end end) end
end)
CS:RegisterEvolutionApply(function(self)
 if self.forge.writing.enabled then self:EnsureLexicon(self.forge.writing.language) end
 if self.writingTimer and not self.forge.writing.enabled then self.writingTimer:Hide() end
 if self.lexiconWorker and not self.forge.writing.enabled then self.lexiconWorker:Hide() end
end)
CS:RegisterEvolutionRows(function(self,page)
 local rows={};if page~="dictionaries" and page~="writing" then return rows end
 local function action(label,section,desc,fn) rows[#rows+1]={label=label,kind="action",section=section,desc=desc,run=fn} end
 if page=="writing" then rows[#rows+1]={label="Language availability",kind="info",section="Dictionary data",desc=self:GetLanguageStatus()};return rows end
 local values={};local seen={};for id,r in pairs(self.lexiconResources) do values[#values+1]={label=r.meta.label,value=id};seen[id]=true end;for id,d in pairs(self.languages) do if not seen[id] then values[#values+1]={label=d.label,value=id} end end;table.sort(values,function(a,b) return a.label<b.label end)
 rows[#rows+1]={label="Language browser",kind="select",path="writing.language",section="Available dictionaries",desc="Full upstream EN-US and PT-BR resources are bundled. Index only the selected language; starter words serve while indexing.",values=values}
 rows[#rows+1]={label="Source, completeness and license",kind="info",section="Available dictionaries",desc=self:GetLanguageStatus()}
 action("Retry selected dictionary","Available dictionaries","Discard the current expanded index and rebuild it in small batches. Personal words and imported source data remain.",function() local id=CS.forge.writing.language;local d=CS.lexiconIndexes[id];if d and d.job then d.job.done=true end;CS.lexiconIndexes[id]=nil;CS:EnsureLexicon(id);CS:RefreshControlCenter() end)
 rows[#rows+1]={label="Supported morphology",kind="info",section="Available dictionaries",desc="UTF-8 roots, accents, apostrophes, prefix/suffix conditions, cross products, continuation suffixes, forbidden words and bounded hyphen/BREAK compounds. Full source data is retained. This is a bounded chat checker, not complete Hunspell engine parity; numeric compound rules are skipped as nonwords."}
 rows[#rows+1]=self:EvolutionRow("Typing debounce","number","evolution.language.debounce","Lookup limits","Seconds after the latest draft edit.",.1,2);rows[#rows].fractional=true;rows[#rows].precision=2
 rows[#rows+1]=self:EvolutionRow("Suggestion candidate limit","number","evolution.language.candidateLimit","Lookup limits","At most this many indexed candidate comparisons per request.",64,1024)
 rows[#rows+1]=self:EvolutionRow("Known-word cache limit","number","evolution.language.cacheLimit","Lookup limits","Bounded per loaded language.",32,512)
 action("Export personal vocabulary","Personal vocabulary","Copy only your learned words for the selected language.",function() CS:ShowForgeText("Personal vocabulary",CS:ExportPersonalDictionary(),true) end)
 action("Edit personal vocabulary","Personal vocabulary","One word per line. Applying replaces this language's personal list; base data remains intact.",function() local id=CS.forge.writing.language;CS:ShowForgeText("Personal vocabulary",CS:ExportPersonalDictionary(id),false,function(text) if #text>100000 then return nil,"Maximum 100000 bytes." end;local words,n={},0;for word in text:gmatch("[^ \t\r\n\f\v]+") do word=normalize(word);if #word>64 or word:find("[0-9|/%z\1-\31\127]") then return nil,"Use one UTF-8 word per line." end;if not words[word] then n=n+1;if n>5000 then return nil,"Maximum 5000 personal words." end;words[word]=true end end;CS.forge.writing.customWords[id]=words;return true end) end)
 action("Reset personal vocabulary","Personal vocabulary","Confirm removal of learned words in this language. Replacements and bundled resources remain.",function() CS:ConfirmConfigAction("Reset personal vocabulary","Remove this language's learned words?",function() CS.forge.writing.customWords[CS.forge.writing.language]=nil end) end)
 action("Import dictionary roots","Data imports","Paste UTF-8 roots, optionally /flags. Use a new language ID in the raw command to preserve an existing import.",function() local id=CS.forgeForm.dictionary or "custom";CS:ShowForgeText("Import dictionary: "..id,"",false,function(text) return CS:ImportHunspellDictionary(id,text,config().importAffixes[id]) end) end)
 action("Import affix rules","Data imports","Data only. Paste supported UTF-8 Hunspell affixes after importing dictionary roots.",function() local id=CS.forge.writing.language;if not config().imports[id] then CS:ForgeStatus("Select an imported dictionary first.",false);return end;CS:ShowForgeText("Import affixes: "..id,config().importAffixes[id] or "SET UTF-8\n",false,function(text) return CS:ImportHunspellDictionary(id,config().imports[id],text) end) end)
 action("Export imported data","Data imports","Copy the selected imported roots and affixes, with a clear separator.",function() local id=CS.forge.writing.language;CS:ShowForgeText("Imported dictionary: "..id,(config().imports[id] or "No imported roots.").."\n--- AFFIX RULES ---\n"..(config().importAffixes[id] or ""),true) end)
 action("Remove selected import","Data imports","Confirm removal of imported source data; bundled and personal words remain.",function() local id=CS.forge.writing.language;CS:ConfirmConfigAction("Remove dictionary import","Remove imported dictionary "..id.."?",function() config().imports[id]=nil;config().importAffixes[id]=nil;CS.lexiconIndexes[id]=nil;if not CS.lexiconResources[id] then CS.languages[id]=nil;CS.forge.writing.language="enUS" end end) end)
 rows[#rows+1]=self:EvolutionRow("Test draft","text","evolution.language.draft","Test draft","Nothing is sent. Apply the test below to inspect unknown words.");rows[#rows].maxLength=4000
 action("Check test draft","Test draft","Run the selected language checker without sending or changing any editbox.",function() if not CS.forge.writing.enabled then CS:ForgeStatus("Enable Writing assistant first.",false);return end;local words=CS:CheckWritingText(config().draft);CS:ShowForgeText("Dictionary test",CS:GetLanguageStatus().."\n\nUnknown: "..(#words>0 and table.concat(words,", ") or "none"),true) end)
 action("Reset language work limits","Lookup limits","Return debounce/cache/candidate bounds to defaults.",function() local o=config();o.debounce=.35;o.candidateLimit=512;o.cacheLimit=256 end)
 return rows
end)
CS:RegisterEvolutionCommand("dictionary",function(self,args)
 local command,value=args:match("^(%S+)%s*(.*)$");command=command or "status"
 if command=="status" then self:Print(self:GetLanguageStatus(value~="" and value or nil))
 elseif command=="use" then if self.lexiconResources[value] or self.languages[value] or config().imports[value] then self.forge.writing.language=value;self:EnsureLexicon(value);self:Print(self:GetLanguageStatus()) else self:Print("Dictionary unavailable: "..value) end
 elseif command=="learn" then local ok,why=self:AddDictionaryWord(value);self:ForgeStatus(ok and "Word learned." or why,not not ok)
 elseif command=="export" then self:ShowForgeText("Personal vocabulary",self:ExportPersonalDictionary(),true)
 elseif command=="import" then local id=value~="" and value or "custom";self:ShowForgeText("Import dictionary: "..id,"",false,function(text) return self:ImportHunspellDictionary(id,text,"") end)
 elseif command=="check" then self:Print(table.concat(self:CheckWritingText(value),", "))
 else self:Print("/cs dictionary status [id] | use id | learn word | export | import id | check draft") end
end,"Language source/status, selection, learned words and data-only import")
end)
