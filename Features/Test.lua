local _, ns = ...

local L = ns.L
local Test = ns.addon:NewModule("Test", "AceEvent-3.0")
ns.Test = Test

-- Tester mode: the shop works for real, but only for the players you tick
-- (friends or names you add). No ads. Blocks stay on this character and are
-- lifted when the test ends; sales do not go into your earnings.

local testBlocks = {}

function Test.On()
  return ns.db and ns.db.profile.testMode == true
end

function Test.Testers()
  local global = ns.db.global
  global.testers = global.testers or {}
  return global.testers
end

local function base(key)
  return (string.match(key, "^([^%-]+)")) or key
end

-- "name" from the friends list and "name-realm" from a whisper are the same player.
function Test.IsTester(key)
  if not key then return false end
  local testers = Test.Testers()
  if testers[key] then return true end
  local short = base(key)
  for tester in pairs(testers) do
    if base(tester) == short then return true end
  end
  return false
end

-- In tester mode, may the shop deal with this player?
function Test.Allows(key)
  if not Test.On() then return true end
  return Test.IsTester(key)
end

function Test.AllowsName(name)
  return not Test.On() or (name ~= nil and Test.IsTester(ns.Key(name)))
end

function Test.Set(name, on)
  if not name or name == "" then return end
  local testers = Test.Testers()
  local key = ns.Key(name)
  testers[key] = on and name or nil
  if not on then
    for tester in pairs(testers) do
      if base(tester) == base(key) then testers[tester] = nil end
    end
  end
  ns.Changed()
end

-- Your friends, online first, each marked if they are a tester.
function Test.Friends()
  local list, seen = {}, {}
  local info = C_FriendList
  local count = 0
  if info and info.GetNumFriends then
    local ok, total = pcall(info.GetNumFriends)
    count = ok and ns.Number(total) or 0
  end
  for i = 1, count do
    local ok, friend = pcall(info.GetFriendInfoByIndex, i)
    local name = ok and friend and ns.Text(friend.name)
    if name and not seen[ns.Key(name)] then
      seen[ns.Key(name)] = true
      list[#list + 1] = { name = name, key = ns.Key(name), online = friend.connected == true, friend = true }
    end
  end
  for key, name in pairs(Test.Testers()) do
    if not seen[key] then list[#list + 1] = { name = name, key = key, online = false, friend = false } end
  end
  for _, item in ipairs(list) do item.tester = Test.IsTester(item.key) end
  table.sort(list, function(a, b)
    if a.online ~= b.online then return a.online end
    return a.name < b.name
  end)
  return list
end

function Test.NoteBlock(key)
  testBlocks[key] = true
end

function Test.SetOn(on)
  local profile = ns.db.profile
  if on == Test.On() then return end
  profile.testMode = on
  if on then
    ns.Session:SetOpen(true)
    local count = 0
    for _ in pairs(Test.Testers()) do count = count + 1 end
    ns.Notify(string.format(L["Tester mode on: only your %d testers are served, no ads."], count), "warn", 10)
  else
    for key in pairs(testBlocks) do
      ns.db.global.blocked[key] = nil
      ns.Reports.Forget(key)
    end
    testBlocks = {}
    ns.Session:SetOpen(false)
    ns.Notify(L["Tester mode off. Blocks from the test are lifted."], "info", 8)
  end
  ns.Changed()
end

function Test:OnEnable()
  if Test.On() then
    -- After a reload the shop opens again in tester mode.
    C_Timer.After(1, function() if Test.On() and not ns.Session:IsOpen() then ns.Session:SetOpen(true) end end)
  end
  if C_FriendList and C_FriendList.ShowFriends then pcall(C_FriendList.ShowFriends) end
end
