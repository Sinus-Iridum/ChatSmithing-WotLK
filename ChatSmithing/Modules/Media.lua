-- Original-client media selection and optional channel sounds. No copied libraries.
local CS,F=ChatSmithing,ChatSmithing.Forge
CS.defaults.profiles.Default.forge.media={watchSound="TellMessage",channelSounds=false,cooldown=1,incoming={},outgoing={}}
local builtins={
 font={{label="Friz Quadrata",value="Fonts\\FRIZQT__.TTF"},{label="Arial Narrow",value="Fonts\\ARIALN.TTF"},{label="Morpheus",value="Fonts\\MORPHEUS.TTF"},{label="Skurri",value="Fonts\\SKURRI.TTF"}},
 sound={{label="None",value=""},{label="Whisper",value="TellMessage"},{label="Raid warning",value="RaidWarning"},{label="Ready check",value="ReadyCheck"}},
 background={{label="Solid",value=""},{label="Tooltip",value="Interface\\Tooltips\\UI-Tooltip-Background"},{label="Chat background",value="Interface\\ChatFrame\\ChatFrameBackground"}},
}
function CS:ConnectConfigMedia()
 if not LibStub then return end
 local ok,lib=pcall(function() return LibStub("LibSharedMedia-3.0",true) end)
 if not ok or not lib or not lib.HashTable then return end
 if self.configMediaLibrary~=lib then
  self.configMediaLibrary=lib; self.configMediaRevision=(self.configMediaRevision or 0)+1
  if lib.RegisterCallback then
   lib.RegisterCallback(self,"LibSharedMedia_Registered",function()
    CS.configMediaRevision=(CS.configMediaRevision or 0)+1
    local popup=CS.forgeDropdown
    if popup and popup._configPopup and popup:IsShown() and popup.mediaKind then popup.values=CS:GetConfigMedia(popup.mediaKind,popup.current); CS:RenderConfigPopup() end
   end)
  end
 end
 return lib
end
local loader=CreateFrame("Frame"); loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent",function() CS:ConnectConfigMedia() end)
function CS:GetConfigMedia(kind,current)
 local lib=self:ConnectConfigMedia(); local out,seen={},{}
 local function add(label,value) if type(value)=="string" and #value<=512 and not seen[value:lower()] then out[#out+1]={label=tostring(label),value=value}; seen[value:lower()]=true end end
 for _,entry in ipairs(builtins[kind] or {}) do add(entry.label,entry.value) end
 if lib then
  local ok,list=pcall(lib.HashTable,lib,kind)
  if ok and type(list)=="table" then for _,name in ipairs(F.Keys(list)) do if #out<1000 then add(name,list[name]) end end end
 end
 table.sort(out,function(a,b) return a.label:lower()<b.label:lower() end)
 if type(current)=="string" and current~="" and not seen[current:lower()] then out[#out+1]={label="Custom: "..(current:match("([^\\/]+)$") or current),value=current,custom=true} end
 return out
end
function CS:ConfigMediaName(kind,value)
 for _,entry in ipairs(self:GetConfigMedia(kind,value)) do if self:ConfigMediaSame(kind,entry.value,value) then return entry.label end end
 return "Choose..."
end
function CS:ConfigMediaSame(kind,a,b)
 if a==b then return true end
 return (kind=="font" or kind=="background") and type(a)=="string" and type(b)=="string" and a:lower()==b:lower()
end
function CS:PlayConfigSound(value)
 if not value or value=="" then return false end
 if value:find("[\\/]") then
  if not PlaySoundFile then return false end
  return pcall(PlaySoundFile,value)
 end
 if not PlaySound then return false end
 return pcall(PlaySound,value)
end
function CS:PlayWatchFilterSound()
 if self._lastWatchSoundAt and GetTime()-self._lastWatchSoundAt<.35 then return end
 self._lastWatchSoundAt=GetTime()
 return self:PlayConfigSound(self.forge and self.forge.media.watchSound or "TellMessage")
end
function CS:ObserveConfigSound(record)
 if not self.forge or type(record)~="table" or record.restored or record._csChannelSoundSeen then return end
 record._csChannelSoundSeen=true
 local cfg=self.forge.media; if not cfg.channelSounds then return end
 local event=record.event or ""; if event:find("MONSTER",1,true) or event:find("BOSS",1,true) then return end
 local kind=event:match("^CHAT_MSG_(.+)$"); if not kind then return end
 local own=UnitName and UnitName("player") or ""
 local author=F.Lower(record.author or ""):match("^[^-]+") or ""
 local outgoing=kind:find("_INFORM",1,true)~=nil or own~="" and author==F.Lower(own)
 kind=kind:gsub("_INFORM$",""):gsub("_LEADER$","")
 local map=outgoing and cfg.outgoing or cfg.incoming
 local channel=F.Lower(record.channelString or ""):gsub("^%d+%.%s*","")
 local value=channel~="" and map["channel:"..channel] or nil
 if value==nil then value=map[kind] end
 if not value or value=="" then return end
 local key=(outgoing and "out:" or "in:")..kind..":"..channel; self.configSoundTimes=self.configSoundTimes or {}
 if GetTime()-(self.configSoundTimes[key] or -1000)<F.Clamp(cfg.cooldown,0,30) then return end
 self.configSoundTimes[key]=GetTime(); self:PlayConfigSound(value)
end
local added=CS.ForgeRecordAdded
function CS:ForgeRecordAdded(id,record) added(self,id,record); self:ObserveConfigSound(record) end
local validate=CS.ValidateProfile
function CS:ValidateProfile(data)
 local p,err=validate(self,data); if not p then return nil,err end
 local m=p.forge.media
 if type(m.watchSound)~="string" or #m.watchSound>512 or type(m.cooldown)~="number" then return nil,"Invalid sound settings" end
 for _,map in ipairs({m.incoming,m.outgoing}) do
  local n=0; for key,value in pairs(map) do n=n+1; if n>100 or type(key)~="string" or #key>100 or type(value)~="string" or #value>512 then return nil,"Invalid channel sound" end end
 end
 return p
end
