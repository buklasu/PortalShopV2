local _, ns = ...

local L = ns.L
local Conjure = {}
ns.Conjure = Conjure

function Conjure.LevelOf(order, kind)
  return ns.Supplies.Level(order, kind) or ns.Conjured.MAX_LEVEL
end

local function known(entry)
  return ns.SpellKnown(entry.spell)
end

local function add(needs, bySpell, entry, missing, name)
  local need = bySpell[entry.spell]
  if not need then
    need = { entry = entry, missing = 0, names = {} }
    bySpell[entry.spell] = need
    needs[#needs + 1] = need
  end
  need.missing = need.missing + missing
  need.names[#need.names + 1] = name
end

-- One line for everyone: what is in the bags goes to the first in it, then to the
-- next, so the same water is never counted for two people. First those who were
-- told that theirs is ready, then those who were told to wait for it,
-- then whoever is trading you, then the order they came in.
local HELD = 120             -- told it is ready: kept for them this long
local PER_CAST = 10
local CAST_SECONDS = 9       -- one cast of water and the drinking it takes
local PORTAL_SECONDS = 11

local function ready(order)
  return order.promised ~= nil and GetTime() - order.promised < HELD
end

function Conjure.IsHeld(order)
  return ready(order) or order.making == true
end

local function rank(order)
  if ready(order) then return 1 end
  if Conjure.IsHeld(order) then return 2 end
  if ns.Supplies.InTrade(order.key) then return 3 end
  return order.phase and not order.agreed and 5 or 4
end

local function line()
  local list, at = {}, {}
  for i, order in ipairs(ns.Supplies:All()) do
    if not order.demo and not (order.hidden and not ns.Supplies.InTrade(order.key)) then
      list[#list + 1] = order
      at[order] = rank(order) * 1000 + i
    end
  end
  table.sort(list, function(x, y) return at[x] < at[y] end)
  return list
end

-- What each of them still lacks, and how much of every item is put aside.
local function share(extra)
  local pool, missing, held = {}, {}, {}
  local list = line()
  if extra then
    local found = false
    for _, order in ipairs(list) do found = found or order == extra end
    if not found then list[#list + 1] = extra end
  end
  for _, order in ipairs(list) do
    missing[order] = {}
    for _, kind in ipairs(ns.Conjured.KINDS) do
      local want = ns.Supplies.Items(order, kind)
      if want > 0 then
        local level = Conjure.LevelOf(order, kind)
        local floor = ns.Supplies.Floor(kind, level)
        for _, entry in ipairs(ns.Conjured.RANKS[kind]) do
          if want > 0 and entry.level <= level and entry.level >= floor then
            pool[entry] = pool[entry] or ns.Stock.Count(entry)
            local take = math.min(want, pool[entry])
            pool[entry], want = pool[entry] - take, want - take
            if take > 0 and Conjure.IsHeld(order) then
              held[entry] = held[entry] or {}
              held[entry][order.key] = take
            end
          end
        end
      end
      missing[order][kind] = want
    end
  end
  return list, missing, held
end

local function sum(missing)
  return (missing.water or 0) + (missing.food or 0)
end

-- Pieces still to make for one order.
function Conjure.Missing(order)
  local _, missing = share(order)
  return sum(missing[order])
end

-- Pieces of this item put aside for someone else.
function Conjure.Held(entry, key)
  local _, _, held = share()
  local total = 0
  for owner, count in pairs(held[entry] or {}) do
    if owner ~= key then total = total + count end
  end
  return total
end

-- Pieces still to make for everybody in the line.
function Conjure.Short()
  if not ns.Supplies:On() then return 0 end
  local list, missing = share()
  local total = 0
  for _, order in ipairs(list) do total = total + sum(missing[order]) end
  return total
end

-- More orders than water: nobody is talked into more of it.
function Conjure.Rush()
  return Conjure.Short() >= ns.Conjured.STACK * 2
end

-- Whether someone who ordered earlier still waits for theirs.
function Conjure.Ahead(order)
  local list, missing = share(order)
  for _, one in ipairs(list) do
    if one == order then return false end
    if ready(one) or sum(missing[one]) > 0 and one.agreed then return true end
  end
  return false
end

-- Seconds until theirs is made, with all those before them.
function Conjure.Seconds(order)
  local list, missing = share(order)
  local casts = 0
  for _, one in ipairs(list) do
    casts = casts + math.ceil(sum(missing[one]) / PER_CAST)
    if one == order then break end
  end
  return casts * CAST_SECONDS + #ns.Customers:WithStatus("paid") * PORTAL_SECONDS
end

-- The same in words.
function Conjure.Wait(order)
  local seconds = Conjure.Seconds(order)
  if seconds <= 40 then return L["under a minute"] end
  local minutes = math.ceil(seconds / 60)
  return minutes <= 1 and L["about a minute"] or string.format(L["about %d minutes"], minutes)
end

function Conjure.Needs()
  local needs, bySpell = {}, {}
  if not ns.Supplies:On() then return needs end
  local list, missing = share()
  for _, order in ipairs(list) do
    for _, kind in ipairs(ns.Conjured.KINDS) do
      local lacks = missing[order][kind]
      if lacks > 0 then
        local level = Conjure.LevelOf(order, kind)
        local entry = ns.Conjured.Best(kind, level, known)
        if entry and entry.level >= ns.Supplies.Floor(kind, level) then add(needs, bySpell, entry, lacks, order.name) end
      end
    end
  end
  return needs
end

function Conjure.Promise(order, kind)
  local named = ns.Supplies.Named(order, kind)
  local level = Conjure.LevelOf(order, kind)
  local entry, asked = ns.Stock.Offer(kind, level), ns.Conjured.Best(kind, level)
  return entry, named ~= nil and entry ~= nil and asked ~= nil and entry.rank < asked.rank
end

function Conjure.Key(needs)
  local parts = {}
  for i, need in ipairs(needs) do parts[i] = need.entry.spell end
  return table.concat(parts, ",")
end
