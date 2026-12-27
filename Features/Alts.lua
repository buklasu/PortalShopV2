local _, ns = ...

local L = ns.L

-- Your friends on their other characters. Battle.net says which character a
-- friend is on right now: it is remembered, so the next time counts too, even
-- when Battle.net says nothing. Anyone else you link by hand in Conversations.
-- An alt is a friend in everything: free, never removed, never blocked.

local Alts = ns.addon:NewModule("Alts", "AceEvent-3.0")
ns.Alts = Alts

local WOW = "WoW"
local WAIT = 1

local tags = {}          -- your Battle.net friends, by the name in their tag
local loaded = false
local pending = false

local function store()
  ns.db.global.alts = ns.db.global.alts or {}
  return ns.db.global.alts
end

local function tagName(tag)
  tag = ns.Text(tag)
  return tag and tag ~= "" and (string.gsub(tag, "#%d+$", "")) or nil
end

local function base(key)
  return string.match(key or "", "^([^%-]+)") or key
end

-- Whose other character this is, or nil.
function Alts.Of(key)
  if not key or not ns.db then return nil end
  local alt = store()[key] or store()[base(key)]
  if not alt then return nil end
  -- No longer on your Battle.net list: no longer a friend.
  if alt.via == "bnet" and loaded and not tags[alt.of] then return nil end
  return alt.of, alt.via
end

function Alts.Names()
  local list = {}
  for key, alt in pairs(store()) do if Alts.Of(key) then list[#list + 1] = alt.name end end
  table.sort(list)
  return list
end

function Alts.Link(name, friend)
  local key = ns.Key(name)
  store()[key] = { name = name, of = friend, via = "hand", at = time() }
  if ns.db.global.blocked[key] then ns.Group:Unblock(name) end
  local text = string.format(L["alt of %s"], friend)
  ns.Log.Add("group", name, "", text)
  ns.Group:UpdateRoster()
  ns.Changed()
end

function Alts.Unlink(name)
  local key = ns.Key(name)
  store()[key], store()[base(key)] = nil, nil
  ns.Log.Add("group", name, "", L["no longer an alt"])
  ns.Changed()
end

local function seen(name, owner)
  local key = ns.Key(name)
  local known = store()[key]
  if ns.Free.OnList(key) or known and (known.via == "hand" or known.of == owner) then return end
  store()[key] = { name = name, of = owner, via = "bnet", at = time() }
  if ns.db.global.blocked[key] then
    ns.Notify(string.format(L["%s is %s's alt and is blocked. Click here to unblock."], name, owner), "warn", 30, function()
      ns.Group:Unblock(name)
      ns.Changed()
    end)
  end
end

local function sameRealm(game)
  local realm = ns.Text(game.realmName)
  local mine = GetRealmName and GetRealmName()
  return not realm or realm == "" or realm == mine or ns.Text(game.realmDisplayName) == mine
end

local function look(owner, game)
  if type(game) ~= "table" or ns.Text(game.clientProgram) ~= WOW then return end
  local name = ns.Text(game.characterName)
  if name and name ~= "" and sameRealm(game) then seen(name, owner) end
end

local function scan()
  local net = C_BattleNet
  if not net or not net.GetFriendAccountInfo or not BNGetNumFriends then return end
  local ok, total = pcall(BNGetNumFriends)
  total = ok and ns.Number(total) or 0
  if total == 0 then return end
  local found = {}
  for i = 1, total do
    local okInfo, account = pcall(net.GetFriendAccountInfo, i)
    local owner = okInfo and type(account) == "table" and tagName(account.battleTag)
    if owner then
      found[owner] = true
      look(owner, account.gameAccountInfo)
      -- More than one game at once.
      local okCount, count = pcall(net.GetFriendNumGameAccounts or function() return 0 end, i)
      for j = 1, okCount and ns.Number(count) or 0 do
        local okGame, game = pcall(net.GetFriendGameAccountInfo, i, j)
        if okGame then look(owner, game) end
      end
    end
  end
  tags, loaded = found, true
end

local function soon()
  if pending then return end
  pending = true
  C_Timer.After(WAIT, function()
    pending = false
    scan()
  end)
end

-- Everyone an alt can belong to: the game's friends list, then Battle.net.
function Alts.Owners()
  local list, had = {}, {}
  local function add(name)
    if name and not had[name] then
      had[name] = true
      list[#list + 1] = name
    end
  end
  for _, name in ipairs(ns.Free.Names()) do add(name) end
  for name in pairs(tags) do add(name) end
  table.sort(list, function(a, b) return string.lower(a) < string.lower(b) end)
  return list
end

function Alts:OnEnable()
  for _, event in ipairs({ "BN_FRIEND_INFO_CHANGED", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_CONNECTED",
    "BN_FRIEND_ACCOUNT_ONLINE", "PLAYER_ENTERING_WORLD" }) do
    pcall(self.RegisterEvent, self, event, soon)
  end
  soon()
end
