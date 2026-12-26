local _, ns = ...

local Conjure = {}
ns.Conjure = Conjure

function Conjure.LevelOf(order, kind)
  return ns.Supplies.Level(order, kind) or ns.Conjured.MAX_LEVEL
end

local function usable(kind, level, floor)
  local total = 0
  for _, entry in ipairs(ns.Conjured.RANKS[kind]) do
    if entry.level <= level and entry.level >= floor then total = total + ns.Stock.Count(entry) end
  end
  return total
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

-- Pieces still to make for one order.
function Conjure.Missing(order)
  local total = 0
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local level = Conjure.LevelOf(order, kind)
    total = total + math.max(0, ns.Supplies.Items(order, kind) - usable(kind, level, ns.Supplies.Floor(kind, level)))
  end
  return total
end

function Conjure.Needs()
  local needs, bySpell = {}, {}
  if not ns.Supplies:On() then return needs end
  for _, order in ipairs(ns.Supplies:All()) do
    if not order.demo and not (order.hidden and not ns.Supplies.InTrade(order.key)) then
      for _, kind in ipairs(ns.Conjured.KINDS) do
        local level = Conjure.LevelOf(order, kind)
        local floor = ns.Supplies.Floor(kind, level)
        local missing = ns.Supplies.Items(order, kind) - usable(kind, level, floor)
        local entry = missing > 0 and ns.Conjured.Best(kind, level, known)
        if entry and entry.level >= floor then add(needs, bySpell, entry, missing, order.name) end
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
