local _, ns = ...

local Layer = ns.addon:NewModule("Layer", "AceEvent-3.0", "AceTimer-3.0")
ns.Layer = Layer

local VOTES = 5
local AGREE = 2
local SEEN_MAX = 200
local SCAN_EVERY = 15
local PLATES = 40
local CREATURE = { Creature = true, Vehicle = true }
local GUID_PATTERN = "^(%a+)%-%d+%-(%d+)%-%d+%-%d+%-"

local votes, seen, seenCount = {}, {}, 0
local current

local function reset()
  wipe(votes)
  wipe(seen)
  seenCount, current = 0, nil
end

local function serverOf(unit)
  local ok, guid = pcall(UnitGUID, unit)
  guid = ok and ns.Text(guid)
  if not guid then return nil end
  local kind, server = string.match(guid, GUID_PATTERN)
  if not CREATURE[kind] then return nil end
  local okOwned, owned = pcall(UnitPlayerControlled, unit)
  if okOwned and not ns.IsSecret(owned) and owned == true then return nil end
  return server, guid
end

local function vote(unit)
  local server, guid = serverOf(unit)
  if not server or seen[guid] then return end
  if seenCount >= SEEN_MAX then
    wipe(seen)
    seenCount = 0
  end
  seen[guid], seenCount = true, seenCount + 1
  votes[#votes + 1] = server
  if #votes > VOTES then table.remove(votes, 1) end
  local count = 0
  for _, other in ipairs(votes) do
    if other == server then count = count + 1 end
  end
  if count >= AGREE and server ~= current then
    current = server
    ns.addon:SendMessage(ns.LAYER_CHANGED, current)
  end
end

function Layer:Scan()
  vote("target")
  vote("mouseover")
  for i = 1, PLATES do vote("nameplate" .. i) end
end

function Layer.Current()
  return current
end

function Layer:PLAYER_ENTERING_WORLD()
  reset()
  self:Scan()
end

function Layer:NAME_PLATE_UNIT_ADDED(_, unit)
  vote(unit)
end

function Layer:PLAYER_TARGET_CHANGED()
  vote("target")
end

function Layer:UPDATE_MOUSEOVER_UNIT()
  vote("mouseover")
end

function Layer:OnEnable()
  self:RegisterEvent("PLAYER_ENTERING_WORLD")
  self:RegisterEvent("NAME_PLATE_UNIT_ADDED")
  self:RegisterEvent("PLAYER_TARGET_CHANGED")
  self:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
  self:ScheduleRepeatingTimer("Scan", SCAN_EVERY)
end
