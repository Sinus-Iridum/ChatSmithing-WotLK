local CS, F = ChatSmithing, ChatSmithing.Forge
CS.languages = CS.languages or {}
local upper = { ["á"]="Á", ["à"]="À", ["â"]="Â", ["ã"]="Ã", ["é"]="É", ["ê"]="Ê", ["í"]="Í", ["ó"]="Ó", ["ô"]="Ô", ["õ"]="Õ", ["ú"]="Ú", ["ü"]="Ü", ["ç"]="Ç" }
function F.Lower(s)
    -- Lua 5.1's byte-wise lower() can corrupt UTF-8 under a Windows ANSI locale.
    s = tostring(s or ""):gsub("[A-Z]", function(c) return string.char(string.byte(c) + 32) end)
    for low, high in pairs(upper) do s = s:gsub(high, low) end
    return s
end

local function writingLetter(c)
 local a,b,d,e=c:byte(1,4);local cp=a
 if a and a>=194 and a<=223 and b then cp=(a-192)*64+b-128 elseif a and a>=224 and a<=239 and b and d then cp=(a-224)*4096+(b-128)*64+d-128 elseif a and a>=240 and b and d and e then cp=(a-240)*262144+(b-128)*4096+(d-128)*64+e-128 end
 return cp and (cp>=65 and cp<=90 or cp>=97 and cp<=122 or cp>=192 and cp<=687 and cp~=215 and cp~=247 or cp>=880 and cp<=1327 or cp>=7680 and cp<=7935)
end
function F.WritingWordSpans(text)
 local chars=F.Characters(text);local out={};local byte=1;local first,last
 for i,c in ipairs(chars) do
  local letter=writingLetter(c);local apostrophe=(c=="'" or c=="’") and first and chars[i+1] and writingLetter(chars[i+1])
  if letter or apostrophe then first=first or byte;last=byte+#c-1
  elseif first then out[#out+1]={first=first,last=last,word=text:sub(first,last)};first=nil end
  byte=byte+#c
 end
 if first then out[#out+1]={first=first,last=last,word=text:sub(first,last)} end
 return out
end
function F.Capitalize(s)
    local first = s:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
    local byte=first:byte();local capital=upper[first] or (#first==1 and byte and byte>=97 and byte<=122 and string.char(byte-32)) or first
    return capital .. s:sub(#first + 1)
end

-- Capitalization never consults the spelling engine. It is cheap enough to run
-- synchronously on a typed character, before a fast Enter can send the draft.
function CS:CapitalizeWriting(text)
 if not self.forge.writing.enabled or not self.forge.writing.capitalize or text:match("^[ \t]*/") then return text end
 local needCapital=true;local afterStop=false;local dotRun=0
 return F.MapPlain(text,function(run)
  local out,pos={},1
  while pos<=#run do
   local a,b=run:find("[^ \t\r\n\f\v]+",pos)
   local spaces=run:sub(pos,(a or #run+1)-1)
   if spaces:find("[\r\n]") or afterStop and #spaces>0 then needCapital=true end
   if #spaces>0 then dotRun=0 end
   out[#out+1]=spaces;if not a then break end
   local token=run:sub(a,b)
   if token:find("://",1,true) or token:find("www.",1,true) or token:find("@",1,true) then needCapital=false
   else
    local span=F.WritingWordSpans(token)[1];local first,last=span and span.first,span and span.last
    if first then
     if needCapital then local word=token:sub(first,last);token=token:sub(1,first-1)..F.Capitalize(word)..token:sub(last+1) end
     needCapital=false
    end
   end
   local tail=F.Characters(token);local closing={['"']=true,["'"]=true,[")"]=true,["]"]=true,["}"]=true,["”"]=true,["’"]=true};local i=#tail;while i>0 and closing[tail[i]] do i=i-1 end
   local dots=0;while i-dots>0 and tail[i-dots]=="." do dots=dots+1 end
   -- Count the whole visible run, including across color markup. Only a
   -- singleton full stop is a sentence boundary; any longer run is a pause.
   if dots==i and i==#tail then dots=dots+dotRun end
   dotRun=i==#tail and dots or 0
   afterStop=dots==1 or tail[i]=="!" or tail[i]=="?"
   if dots>1 then needCapital=false end
   out[#out+1]=token;pos=b+1
  end
  return table.concat(out)
 end,function(markup)
  if markup:match("^|H") or markup=="||" then needCapital=false;afterStop=false;dotRun=0 end
 end)
end
function F.Characters(s)
    local out = {}; for c in tostring(s):gmatch("[%z\1-\127\194-\244][\128-\191]*") do out[#out + 1] = c end
    return out
end

function CS:RegisterLanguage(id, label, words, isBase)
    if type(id) ~= "string" or not id:match("^[%w_%-]+$") or #id > 20 then return nil, "Invalid language identifier" end
    local dict = {label = tostring(label or id), words = {}, buckets = {}, count = 0}
    local function add(word)
        word = F.Lower(F.Trim(word))
        if #word > 0 and #word <= 64 and not word:find("[ \t\r\n\f\v|/0-9%z\1-\31\127]") and not dict.words[word] then
            dict.words[word] = true; dict.count = dict.count + 1
            local len = #F.Characters(word); dict.buckets[len] = dict.buckets[len] or {}; dict.buckets[len][#dict.buckets[len] + 1] = word
        end
    end
    if type(words) == "string" then for word in words:gmatch("[^ \t\r\n\f\v]+") do add(word) end
    elseif type(words) == "table" then for k, v in pairs(words) do add(type(k) == "number" and v or k) end end
    for _, bucket in pairs(dict.buckets) do table.sort(bucket) end
    CS.languages[id] = dict
    if isBase then self.languageBases = self.languageBases or {}; self.languageBases[id] = F.Copy(dict.words) end
    return dict.count
end

function CS:ImportDictionary(id, text)
    id = F.Trim(id)
    if not id:match("^[%w_%-]+$") or #id > 20 then return nil, "Use a short language identifier, such as ptBR" end
    if #text > 500000 then return nil, "Dictionary import is limited to 500000 bytes" end
    local words, count = {}, 0
    for line in (text .. "\n"):gmatch("([^\r\n]*)[\r\n]") do
        local word = F.Lower(F.Trim(line):match("^([^/ \t\r\n\f\v]+)") or "")
        if word ~= "" and #word <= 64 and not word:find("[0-9|%z\1-\31\127]") and not words[word] then
            count = count + 1; if count > 20000 then return nil, "Maximum 20000 words per imported language" end
            words[word] = true
        end
    end
    if count == 0 then return nil, "Paste one UTF-8 word per line. Hunspell root words are accepted; affix rules are not expanded." end
    self.forge.writing.customWords[id] = words
    self:RegisterLanguage(id, id .. " (custom)", words)
    self.forge.writing.language = id
    return count
end

function CS:LoadCustomLanguages()
    self.loadedCustomLanguages=self.loadedCustomLanguages or {}
    for id in pairs(self.loadedCustomLanguages) do
        if not self.forge.writing.customWords[id] then
            if self.languageBases and self.languageBases[id] then self:RegisterLanguage(id,id.." (starter)",self.languageBases[id]) else self.languages[id]=nil end
            self.loadedCustomLanguages[id]=nil
        end
    end
    for id, words in pairs(self.forge.writing.customWords or {}) do
        if self.loadedCustomLanguages[id]~=words then
            local combined = F.Copy(self.languageBases and self.languageBases[id] or {})
            for word,enabled in pairs(words) do if enabled then combined[word] = true end end
            self:RegisterLanguage(id, id .. " (custom)", combined)
            self.loadedCustomLanguages[id]=words
        end
    end
end

function CS:IsKnownWord(word)
    if #word < 2 or word:find("%d") or word:find("|", 1, true) then return true end
    local low = F.Lower(word)
    if self.forge.writing.misspelled and WordDict and type(WordDict.Contains) == "function" then
        local ok, known = pcall(WordDict.Contains, WordDict, word)
        if ok and known then return true end
    end
    local dict = self.languages[self.forge.writing.language] or self.languages.enUS
    if dict and dict.words[low] then return true end
    if self.classCache and self.classCache[low] then return true end
    return false
end

local function distance(a, b, cutoff)
    a, b = F.Characters(a), F.Characters(b)
    if math.abs(#a - #b) > cutoff then return cutoff + 1 end
    local previous = {}; for j = 0, #b do previous[j] = j end
    for i = 1, #a do
        local current, best = {[0] = i}, i
        for j = 1, #b do
            current[j] = math.min(current[j - 1] + 1, previous[j] + 1, previous[j - 1] + (a[i] == b[j] and 0 or 1))
            best = math.min(best, current[j])
        end
        if best > cutoff then return cutoff + 1 end
        previous = current
    end
    return previous[#b]
end

function CS:GetWordSuggestions(word, limit)
    local low = F.Lower(word); local personal = self.forge.writing.replacements[low]
    if personal and personal ~= "" then return {personal} end
    local dict = self.languages[self.forge.writing.language] or self.languages.enUS
    if not dict or #low > 48 then return {} end
    local found, scanned = {}, 0; local len = #F.Characters(low)
    for size = math.max(1, len - 1), len + 1 do
        for _, candidate in ipairs(dict.buckets[size] or {}) do
            scanned = scanned + 1
            if scanned > 2000 then break end
            local d = distance(low, candidate, 2)
            if d <= 2 then found[#found + 1] = {word = candidate, score = d} end
        end
    end
    table.sort(found, function(a, b) return a.score == b.score and a.word < b.word or a.score < b.score end)
    local out = {}; for i = 1, math.min(limit or 4, #found) do out[#out + 1] = found[i].word end
    return out
end

-- Transform only plain runs. Hyperlinks, texture payloads and URL/email tokens stay opaque.
function F.MapPlain(text, transform, onMarkup)
    local out, pos = {}, 1
    while pos <= #text do
        local a, b = text:find("|H.-|h.-|h", pos)
        local ta, tb = text:find("|T.-|t", pos)
        if ta and (not a or ta < a) then a, b = ta, tb end
        for _,pattern in ipairs({"|c%x%x%x%x%x%x%x%x","|r","||"}) do
            local ca,cb=text:find(pattern,pos)
            if ca and (not a or ca<a) then a,b=ca,cb end
        end
        if not a then out[#out + 1] = transform(text:sub(pos)); break end
        out[#out + 1] = transform(text:sub(pos, a - 1)); out[#out + 1] = text:sub(a, b)
        if onMarkup then onMarkup(text:sub(a,b)) end
        pos = b + 1
    end
    return table.concat(out)
end

function CS:TransformWriting(text)
    local w = self.forge.writing
    if not w.enabled or text:match("^[ \t]*/") then return text end
    local function plain(run)
        return run:gsub("([^ \t\r\n\f\v]+)", function(token)
            if token:find("://", 1, true) or token:find("www.", 1, true) or token:find("@", 1, true) or token:find("|", 1, true) then return token end
            local out,pos={},1
            for _,span in ipairs(F.WritingWordSpans(token)) do
                local word=span.word
                local replacement
                if w.correction == "personal" or w.correction == "suggest" then replacement = w.replacements[F.Lower(word)] end
                if not replacement and w.correction == "suggest" and self.GetAccentCorrection and (not self.AutomaticDictionaryReady or self:AutomaticDictionaryReady()) then replacement = self:GetAccentCorrection(word) end
                if replacement then
                    if word == word:upper() and not word:find("[\128-\255]") then replacement=replacement:upper()
                    elseif word == F.Capitalize(word) then replacement=F.Capitalize(replacement) end
                end
                out[#out+1]=token:sub(pos,span.first-1);out[#out+1]=replacement or word;pos=span.last+1
            end
            out[#out+1]=token:sub(pos);return table.concat(out)
        end)
    end
    text = F.MapPlain(text, plain)
    if w.capitalize then text=self:CapitalizeWriting(text) end
    return text
end

function CS:CheckWritingText(text)
    local unknown, seen = {}, {}
    if not self.forge.writing.enabled or text:sub(1, 1) == "/" then return unknown end
    F.MapPlain(text, function(run)
        for token in run:gmatch("[^ \t\r\n\f\v]+") do
            if not token:find("://", 1, true) and not token:find("@", 1, true) and not token:find("www.", 1, true) then
                for _,span in ipairs(F.WritingWordSpans(token)) do
                    local word=span.word
                    local low = F.Lower(word)
                    if not seen[low] and not self:IsKnownWord(word) then unknown[#unknown + 1] = word; seen[low] = true end
                    if #unknown >= 12 then return run end
                end
            end
        end
        return run
    end)
    return unknown
end

function CS:AddDictionaryWord(word)
    word = F.Lower(F.Trim(word)); if word == "" or #word > 64 or word:find("[ \t\r\n\f\v|/%z\1-\31\127]") then return nil, "Enter one word" end
    local id = self.forge.writing.language
    self.forge.writing.customWords[id] = self.forge.writing.customWords[id] or {}
    self.forge.writing.customWords[id][word] = true
    local dict = self.languages[id]
    local words = F.Copy(dict and dict.words or {}); words[word] = true
    self:RegisterLanguage(id, dict and dict.label or id, words)
    return true
end

function CS:ShowWritingAssistant()
    if not self.forge.writing.enabled then self:ForgeStatus("Enable Writing assistant first.",false);return end
    local edit = self:GetFocusedChatEditBox()
    if not edit and self.frameDB.nativeInputMode then edit=self:GetNativeEditBox() end
    edit = edit or (not self.frameDB.nativeInputMode and self.mainWindow and self.mainWindow.input)
    if not edit or (edit:GetText() or "")=="" then self:ForgeStatus("Type an unsent draft first, then inspect it.",false);return end
    local text = edit:GetText() or ""; local words = self:CheckWritingText(text)
    self.writingEdit = edit
    if self.ShowForgeWriting then self:ShowForgeWriting(words, text) end
end
