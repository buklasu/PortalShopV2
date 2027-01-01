local _, ns = ...

local L = ns.L
local Stock = {}
ns.Stock = Stock

local function held(entry)
  return ns.ItemCount(entry.item) > 0
end

local function known(entry)
  return ns.SpellKnown(entry.spell)
end

-- What you drink comes from your own, not from the stacks put aside for someone;
-- with the next water you make yours is whole again.
local KEEP_LEAST = 2
local drunk = 0

function Stock.Drank()
  drunk = drunk + 1
end

function Stock.Made()
  drunk = 0
end

-- Pieces you keep for yourself: of the best rank you can use, never sold and
-- not counted as stock.
function Stock.Reserve(entry)
  if not entry then return 0 end
  local profile = ns.db.profile
  local keep = tonumber(entry.kind == "water" and profile.keepWater or profile.keepFood) or 0
  if keep <= 0 then return 0 end
  local mine = ns.Conjured.Best(entry.kind, ns.UnitLevel("player"), held)
  if not mine or mine.item ~= entry.item then return 0 end
  if entry.kind == "water" then return math.max(math.min(keep, KEEP_LEAST), keep - drunk) end
  return keep
end

-- The water or food you keep some of, and how much.
function Stock.Kept(kind)
  local mine = ns.Conjured.Best(kind, ns.UnitLevel("player"), held)
  local keep = Stock.Reserve(mine)
  if keep <= 0 then return nil, 0 end
  return mine, keep
end

function Stock.Count(entry)
  if not entry then return 0 end
  -- Yours are not stock, and only whole and half stacks are sold.
  return math.floor(math.max(0, ns.ItemCount(entry.item) - Stock.Reserve(entry)) / 10) * 10
end

function Stock.Name(entry)
  return ns.ItemName(entry.item) or entry.name
end

function Stock.Short(entry)
  local name, prefix = Stock.Name(entry), L["Conjured "]
  if string.sub(name, 1, #prefix) == prefix then return string.sub(name, #prefix + 1) end
  return name
end

function Stock.Icon(entry)
  return ns.ItemIcon(entry.item) or ns.SpellIcon(entry.spell)
end

function Stock.Best(kind, level)
  return ns.Conjured.Best(kind, level, held)
end

function Stock.Offer(kind, level)
  return ns.Conjured.Best(kind, level, function(entry) return known(entry) or held(entry) end)
end

function Stock.Wanted(kind, level)
  return ns.Conjured.Best(kind, level, known) or ns.Conjured.Best(kind, level)
end

function Stock.Top(kind)
  local entry = Stock.Best(kind)
  return entry, Stock.Count(entry)
end

function Stock.Known()
  local list = {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    for _, entry in ipairs(ns.Conjured.RANKS[kind]) do
      if known(entry) or held(entry) then list[#list + 1] = entry end
    end
  end
  return list
end
