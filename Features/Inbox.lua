local _, ns = ...

local L = ns.L
local Inbox = ns.addon:NewModule("Inbox", "AceEvent-3.0")
ns.Inbox = Inbox

local REPEAT_SECONDS = 3
local REPEAT_KEEP = 200
local ZONE_CHANNEL_ARG = 7
local CHANNEL_NAME_ARG = 9
local GUID_ARG = 10
local GENERAL_CHANNEL = 1
local SPOKEN = {
  say = { switch = "watchSay", name = L["Say"] },
  yell = { switch = "watchYell", name = L["Yell"] },
}

local recent, remembered = {}, 0

local function channelKey(name)
  return string.lower(ns.Templates.ChannelBase(name))
end

function Inbox:IsWatched(source, channel)
  local profile = ns.db.profile
  local spoken = SPOKEN[source]
  if spoken then return profile[spoken.switch] == true end
  return channel == nil or profile.watchOff[channelKey(channel)] ~= true
end

function Inbox:SetWatched(source, channel, on)
  local profile = ns.db.profile
  local spoken = SPOKEN[source]
  if spoken then
    profile[spoken.switch] = on == true
  else
    profile.watchOff[channelKey(channel)] = not on or nil
  end
end

function Inbox:Sources()
  local list = {}
  for _, source in ipairs({ "say", "yell" }) do
    list[#list + 1] = { source = source, name = SPOKEN[source].name, label = SPOKEN[source].name, here = true }
  end
  for _, channel in ipairs(ns.Ads:Channels()) do
    list[#list + 1] = {
      source = "channel", channel = channel.name, name = channel.name, label = channel.label, here = channel.here,
    }
  end
  for _, entry in ipairs(list) do entry.on = self:IsWatched(entry.source, entry.channel) end
  return list
end

local function channelSource(id, name)
  name = string.lower(name or "")
  if id == GENERAL_CHANNEL or string.find(name, "^general") then return "general" end
  if string.find(name, "^trade") then return "trade" end
  return "channel"
end

local function forget(now)
  for id, at in pairs(recent) do
    if now - at >= REPEAT_SECONDS then recent[id] = nil end
  end
  remembered = 0
  for _ in pairs(recent) do remembered = remembered + 1 end
end

local function repeated(msg)
  local id, now = msg.key .. "\n" .. msg.text, GetTime()
  local last = recent[id]
  if not last then remembered = remembered + 1 end
  recent[id] = now
  if remembered > REPEAT_KEEP then forget(now) end
  return last ~= nil and now - last < REPEAT_SECONDS
end

function Inbox.Read(source, message, sender, ...)
  message, sender = ns.Text(message), ns.Text(sender)
  if not message or not sender then return nil end
  local key = ns.Key(sender)
  local guid = select(GUID_ARG, ...)
  if ns.IsSecret(guid) then guid = nil end
  local class = ns.ClassOf(guid)
  ns.Trust.SawClass(key, class)
  if not ns.Session:IsOpen() then return nil end
  if key == ns.playerKey then return nil end
  ns.Messages:Heard(key, message)
  if ns.Group:IsBlocked(key) then
    if source == "whisper" then ns.Group:TellBlocked(sender, key) end
    return nil
  end
  return { source = source, text = message, sender = sender, key = key, guid = guid, class = class }
end

local function public(msg, channel)
  if not msg or repeated(msg) then return end
  local source = msg.source
  local spoken = SPOKEN[source]
  msg.nearby = spoken ~= nil or source == "general" or ns.IsNearby(msg.guid)
  msg.watched = Inbox:IsWatched(source, channel)
  msg.where = spoken and spoken.name or channel and ns.Templates.ChannelBase(channel) or nil
  ns.Leads:OnPublic(msg)
end

function Inbox:CHAT_MSG_WHISPER(_, ...)
  local msg = Inbox.Read("whisper", ...)
  if msg then ns.Chat:OnWhisper(msg) end
end

function Inbox:CHAT_MSG_CHANNEL(_, ...)
  if ns.Sync:FromOwnChannel(...) then return end
  local id, name = ns.Number((select(ZONE_CHANNEL_ARG, ...))), ns.Text((select(CHANNEL_NAME_ARG, ...)))
  public(Inbox.Read(channelSource(id, name), ...), name)
end

function Inbox:CHAT_MSG_SAY(_, ...)
  public(Inbox.Read("say", ...))
end

function Inbox:CHAT_MSG_YELL(_, ...)
  public(Inbox.Read("yell", ...))
end

function Inbox:OnGroupChat(_, ...)
  local msg = Inbox.Read("group", ...)
  if msg then ns.Chat:OnGroup(msg) end
end

function Inbox:OnEnable()
  self:RegisterEvent("CHAT_MSG_WHISPER")
  self:RegisterEvent("CHAT_MSG_CHANNEL")
  self:RegisterEvent("CHAT_MSG_SAY")
  self:RegisterEvent("CHAT_MSG_YELL")
  self:RegisterEvent("CHAT_MSG_PARTY", "OnGroupChat")
  self:RegisterEvent("CHAT_MSG_PARTY_LEADER", "OnGroupChat")
  self:RegisterEvent("CHAT_MSG_RAID", "OnGroupChat")
  self:RegisterEvent("CHAT_MSG_RAID_LEADER", "OnGroupChat")
end
