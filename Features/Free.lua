local _, ns = ...

local L = ns.L
local Free = ns.addon:NewModule("Free", "AceEvent-3.0")
ns.Free = Free

-- Free portals, food and water for your guild and your friends, each switched
-- on only when you want it. Guild members then get Polish whispers without
-- prices.

local guild, friends = {}, {}
local friendNames, guildNames = {}, {}

local function base(key)
  return (string.match(key or "", "^([^%-]+)")) or key
end

local function add(list, name)
  name = ns.Text(name)
  if not name or name == "" then return end
  local key = ns.Key(name)
  list[key] = true
  list[base(key)] = true
end

local function readGuild()
  guild, guildNames = {}, {}
  if not IsInGuild or not IsInGuild() or not GetNumGuildMembers then return end
  local ok, total = pcall(GetNumGuildMembers)
  for i = 1, (ok and ns.Number(total)) or 0 do
    local okInfo, name = pcall(GetGuildRosterInfo, i)
    if okInfo then
      add(guild, name)
      guildNames[#guildNames + 1] = ns.Text(name)
    end
  end
end

local function readFriends()
  friends, friendNames = {}, {}
  local info = C_FriendList
  if not info or not info.GetNumFriends then return end
  local ok, total = pcall(info.GetNumFriends)
  for i = 1, (ok and ns.Number(total)) or 0 do
    local okInfo, friend = pcall(info.GetFriendInfoByIndex, i)
    if okInfo and friend then
      add(friends, friend.name)
      friendNames[#friendNames + 1] = ns.Text(friend.name)
    end
  end
end

local function has(list, key)
  return key ~= nil and (list[key] or list[base(key)]) == true
end

function Free.InGuild(key)
  return has(guild, key)
end

-- On the game's own friends list, by this very name.
function Free.OnList(key)
  return has(friends, key)
end

function Free.Names()
  return friendNames
end

function Free.GuildNames()
  return guildNames
end

-- Them, or any of them on another character.
function Free.IsFriend(key)
  return has(friends, key) or ns.Alts.Of(key) ~= nil
end

-- A friend or guild member, whatever they pay: never removed from your group.
function Free.Pal(key)
  return Free.IsFriend(key) or Free.InGuild(key)
end

-- One deal for nothing, given by hand in Conversations: until it is done, an
-- hour at most, or until you take it back.
local GIFT_SECONDS = 3600

local function gifts()
  ns.db.global.gifts = ns.db.global.gifts or {}
  return ns.db.global.gifts
end

function Free.Given(key)
  if not key or not ns.db then return false end
  local at = gifts()[key]
  if at and time() - at > GIFT_SECONDS then gifts()[key], at = nil, nil end
  return at ~= nil
end

function Free.Give(name, on)
  local key = ns.Key(name)
  gifts()[key] = on and time() or nil
  local customer = ns.Customers:Find(key)
  if customer then customer.agreedPrice = nil end
  local text = on and L["this one is for free"] or L["no longer for free"]
  ns.Log.Add("group", name, "", text)
  if on and ns.Group:IsBlocked(key) then ns.Freeload.Pardon(name) end
  ns.Group:UpdateRoster()
end

-- The deal is over: the next one costs again. A moment later, so that nobody
-- who just took a free portal is seen as one who did not pay.
function Free.Used(key)
  if not Free.Given(key) then return end
  C_Timer.After(90, function() gifts()[key] = nil end)
end

-- Gets everything for nothing right now?
function Free.Is(key)
  if not key or not ns.db then return false end
  if Free.Given(key) then return true end
  local profile = ns.db.profile
  return (profile.freeGuild == true and Free.InGuild(key)) or (profile.freeFriends == true and Free.IsFriend(key))
    or (profile.friendSupply == true and Free.IsFriend(key))
end

-- Whispers in Polish, without prices: guild members while the guild is free.
function Free.Polish(key)
  if not key or not ns.db then return false end
  local profile = ns.db.profile
  return profile.freeGuild == true and profile.guildPolish ~= false and Free.InGuild(key)
end

function Free:OnEnable()
  self:RegisterEvent("GUILD_ROSTER_UPDATE", readGuild)
  self:RegisterEvent("FRIENDLIST_UPDATE", readFriends)
  self:RegisterEvent("PLAYER_GUILD_UPDATE", readGuild)
  if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end
  if C_FriendList and C_FriendList.ShowFriends then pcall(C_FriendList.ShowFriends) end
  readGuild()
  readFriends()
end
