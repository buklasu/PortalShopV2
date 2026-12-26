local _, ns = ...

local Free = ns.addon:NewModule("Free", "AceEvent-3.0")
ns.Free = Free

-- Free portals, food and water for your guild and your friends, each switched
-- on only when you want it. Guild members then get Polish whispers without
-- prices.

local guild, friends = {}, {}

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
  guild = {}
  if not IsInGuild or not IsInGuild() or not GetNumGuildMembers then return end
  local ok, total = pcall(GetNumGuildMembers)
  for i = 1, (ok and ns.Number(total)) or 0 do
    local okInfo, name = pcall(GetGuildRosterInfo, i)
    if okInfo then add(guild, name) end
  end
end

local function readFriends()
  friends = {}
  local info = C_FriendList
  if not info or not info.GetNumFriends then return end
  local ok, total = pcall(info.GetNumFriends)
  for i = 1, (ok and ns.Number(total)) or 0 do
    local okInfo, friend = pcall(info.GetFriendInfoByIndex, i)
    if okInfo and friend then add(friends, friend.name) end
  end
end

local function has(list, key)
  return key ~= nil and (list[key] or list[base(key)]) == true
end

function Free.InGuild(key)
  return has(guild, key)
end

function Free.IsFriend(key)
  return has(friends, key)
end

-- A friend or guild member, whatever they pay: never removed from your group.
function Free.Pal(key)
  return Free.IsFriend(key) or Free.InGuild(key)
end

-- Gets everything for nothing right now?
function Free.Is(key)
  if not key or not ns.db then return false end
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
