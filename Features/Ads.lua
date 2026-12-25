local _, ns = ...

local L = ns.L
local Ads = ns.addon:NewModule("Ads", "AceEvent-3.0")
ns.Ads = Ads

Ads.GAP_MIN = 30
Ads.GAP_DEFAULT = 60
Ads.lastPostedAt = -1000

local RETRY = 10
local YELL_EVERY = 3
local GUILD_EVERY = 4
local guildCount = 0

local posted = 0
local triedAt = -1000

function Ads:LastPostedAt()
  return self.lastPostedAt
end

function Ads:Text()
  return ns.Messages:Ad(posted)
end

function Ads:Gap()
  return math.max(self.GAP_MIN, tonumber(ns.db.profile.adEvery) or self.GAP_DEFAULT)
end

function Ads:ReadyIn()
  return math.max(0, math.ceil(self:Gap() - (GetTime() - self.lastPostedAt)))
end

function Ads:AutoArmed()
  return not ns.Test.On() and ns.Session:IsOpen() and ns.db.profile.autoAd == true and self:ReadyIn() == 0 and not ns.Portals:Paused()
    and not ns.Pickup:OnTrip() and not ns.Rescue:OnBreak()
end

local function channelKey(name)
  return string.lower(ns.Templates.ChannelBase(name))
end

local function usualChoice(key)
  local profile = ns.db.profile
  if string.find(key, "service", 1, true) then return profile.adServices == true end
  if string.find(key, "^trade") then return profile.adTrade == true end
  if string.find(key, "^general") then return profile.adGeneral == true end
  return false
end

function Ads:ChannelOn(name)
  local key = channelKey(name)
  local chosen = ns.db.profile.adChannels[key]
  if chosen == nil then return usualChoice(key) end
  return chosen == true
end

function Ads:SetChannel(name, on)
  ns.db.profile.adChannels[channelKey(name)] = on == true
end

function Ads:Channels()
  local list = { GetChannelList() }
  local channels = {}
  for i = 1, #list, 3 do
    local id, name, disabled = ns.Number(list[i]), ns.Text(list[i + 1]), list[i + 2]
    if id and name and not ns.Sync:Owns(name) then
      channels[#channels + 1] = {
        id = id,
        name = name,
        label = id .. ". " .. name,
        on = self:ChannelOn(name),
        here = disabled ~= true and ns.InChannel(id),
      }
    end
  end
  return channels
end

local function general(channels)
  if ns.Portals:Here() then return nil end
  for _, channel in ipairs(channels) do
    local key = channelKey(channel.name)
    if channel.here and string.find(key, "^general") and ns.db.profile.adChannels[key] ~= false then return channel end
  end
  return nil
end

local function post(text)
  local sent = 0
  local channels = Ads:Channels()
  for _, channel in ipairs(channels) do
    if channel.on and channel.here and ns.SendChannel(text, channel.id) then sent = sent + 1 end
  end
  local fallback = sent == 0 and general(channels)
  if fallback and ns.SendChannel(text, fallback.id) then sent = 1 end
  return sent
end

local function refuse(quiet, text, tone)
  if not quiet then ns.Notify(text, tone) end
  return false
end

-- Every fourth ad, a short Polish note in guild chat: where you stand, and
-- that water, food and portals are free for the guild.
function Ads:GuildAd()
  local profile = ns.db.profile
  if profile.guildAd == false or profile.freeGuild ~= true or not IsInGuild() then return end
  local line = ns.Messages:Line("pl_guildAd", { where = ns.Portals:Where(), cities = ns.Portals:Cities() })
  if line then ns.SendGuild(line) end
end

function Ads:Advertise(quiet)
  if ns.Test.On() then return refuse(quiet, L["No ads in tester mode."], "warn") end
  if self:ReadyIn() > 0 then return false end
  if ns.Portals:Paused() then return refuse(quiet, L["A portal is open. Ads wait until it closes."], "warn") end
  if ns.Rescue:OnBreak() then return refuse(quiet, L["You are on a break. Ads wait until you click Resume."], "warn") end
  if ns.Pickup:OnTrip() then return refuse(quiet, L["You are on a pickup. Ads wait until you are back."], "warn") end
  local can, why = ns.Session:CanOpen()
  if not can then return refuse(quiet, why, "bad") end
  local text = self:Text()
  if post(text) == 0 then
    local why = ns.Portals:Here() and L["No channel to advertise in. Trade is only joined inside a city."]
      or L["No channel to advertise in. Outside a city, join General or pick a channel."]
    return refuse(quiet, why, "bad")
  end
  self.lastPostedAt = GetTime()
  posted = posted + 1
  local every = math.max(1, tonumber(ns.db.profile.adYellEvery) or YELL_EVERY)
  if ns.db.profile.adYell and posted % every == 1 % every then ns.Yell(text) end
  -- The first ad after opening the shop always tells the guild, then every 4th.
  guildCount = ns.Session:IsOpen() and guildCount + 1 or 1
  if guildCount % GUILD_EVERY == 1 then pcall(self.GuildAd, self) end
  if not ns.Session:IsOpen() then ns.Session:SetOpen(true) end
  ns.Changed()
  return true
end

function Ads:OnInput()
  if not self:AutoArmed() then return end
  local now = GetTime()
  if now - triedAt < RETRY then return end
  triedAt = now
  self:Advertise(true)
end

function Ads:OnEnable()
  self:RegisterMessage(ns.INPUT, "OnInput")
end
