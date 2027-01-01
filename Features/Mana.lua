local _, ns = ...

local L = ns.L
local Mana = ns.addon:NewModule("Mana", "AceEvent-3.0")
ns.Mana = Mana

-- Your mana on the wheel: not enough for the next portal or stack, and the key
-- becomes Evocation, or a drink of the best water you can use. The game keeps
-- the amount of mana from addons, so nothing here reads or compares it: the
-- game itself says whether a spell lacks mana. Every press is yours, and
-- moving ends a drink like always.

local EVOCATION = 12051
local EVOCATION_COOLDOWN = 480
local DRINK_SECONDS = 30
local SHORTEST = 2           -- anything shorter is the global cooldown
-- "Drink", one spell for every rank of water.
local DRINKS = { 430, 431, 432, 1133, 1135, 1137, 22734, 10250, 24355, 25696, 26261, 27089, 43182 }
-- Mana a second from each of them.
local GIVES = { [430] = 8, [431] = 21, [432] = 35, [1133] = 50, [1135] = 66, [1137] = 98, [22734] = 140, [10250] = 140 }
local GIVES_LEAST = 98
local SETTLE = 2             -- the first of it comes a moment after you sit down
local EVOCATION_LASTS = 10

local evokedAt, drankAt
local evoking = false
local last, traced

local function on()
  return ns.db.profile.manaWheel ~= false
end

local function usable(spell)
  local read = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
  if not read or not spell then return nil end
  local ok, ready, lacking = pcall(read, spell)
  if not ok or ns.IsSecret(ready) or ns.IsSecret(lacking) then return nil end
  return ready == true, lacking == true
end

-- True only when the game says so; not knowing never blocks a portal.
function Mana.Lacks(spell)
  local _, lacking = usable(spell)
  return lacking == true
end

function Mana.Cost(spell)
  local read = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
  local ok, costs = pcall(read or function() end, spell)
  if not ok or type(costs) ~= "table" then return nil end
  for _, cost in ipairs(costs) do
    if not ns.IsSecret(cost.type) and cost.type == 0 then return cost.cost end
  end
  return nil
end

-- How long a food or drink on you still lasts, nil when the game keeps it.
local function lasts(aura)
  local ends = type(aura) == "table" and aura.expirationTime
  if not ends or ns.IsSecret(ends) or type(ends) ~= "number" or ends <= 0 then return nil end
  return math.max(0, ends - GetTime())
end

local drinkLeft, drinkGives
function Mana.DrinkLeft()
  return drinkLeft
end

-- Full, though a drink still runs. The amount is the game's secret, but it tells
-- of every change: while you drink they come one after another, and when there is
-- nothing left to fill they stop.
local QUIET = 3.5            -- no change for this long: full
local QUIET_TWICE = 2.5      -- or this many times the longest wait between two
local SURE = 3               -- changes seen in a drink before their end means anything
local sipping, changes, lastChange, longest, known

local function powerChanged()
  if not sipping then return end
  local now = GetTime()
  if lastChange then longest = math.max(longest, now - lastChange) end
  changes, lastChange = changes + 1, now
  if changes >= SURE then known = true end
end

local function sip(drinking)
  if not drinking then
    sipping = nil
  elseif not sipping then
    sipping, changes, lastChange, longest = GetTime(), 0, nil, 0
  end
end

function Mana.Full()
  local now, most = UnitPower and UnitPower("player", 0), UnitPowerMax and UnitPowerMax("player", 0)
  if not ns.IsSecret(now) and not ns.IsSecret(most) and type(now) == "number" and type(most) == "number" and most > 0 then
    return now >= most
  end
  -- Changes never seen in any drink: this game does not tell, so no guess.
  if not sipping or not known then return false end
  return GetTime() - (lastChange or sipping) >= math.max(QUIET, longest * QUIET_TWICE)
end

function Mana.Drinking()
  drinkLeft = nil
  local read = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
  if read then
    for _, spell in ipairs(DRINKS) do
      local ok, aura = pcall(read, spell)
      if ok and not ns.IsSecret(aura) and aura then
        drinkLeft, drinkGives = lasts(aura), GIVES[spell]
        return true
      end
    end
    return false
  end
  return drankAt ~= nil and GetTime() - drankAt < DRINK_SECONDS
end

-- "Food" on you, by its name in your language: any rank, any dish.
function Mana.Eating()
  local read = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
  local name = read and ns.SpellName(433)
  if not name then return false end
  local ok, aura = pcall(read, "player", name, "HELPFUL")
  if not ok or ns.IsSecret(aura) or aura == nil then return false end
  return true, lasts(aura)
end

function Mana.Evoking()
  -- Its end was missed: it never lasts this long.
  if evoking and evokedAt and GetTime() - evokedAt > EVOCATION_LASTS then evoking = false end
  return evoking
end

-- A drink is worth it only when it lasts. Seconds still to sit before there is
-- enough for all that waits to be made, and how many stacks that is; nil when it
-- is enough, or when someone has paid for a portal.
function Mana.Hold(spell)
  if not sipping or Mana.Full() then return nil end
  local portal = ns.Customers:Next()
  if portal and portal.spell == spell then return nil end
  local casts, stacks = 0, 0
  for _, need in ipairs(ns.Conjure.Needs()) do
    casts = casts + math.ceil(need.missing / 10)
    stacks = stacks + math.ceil(need.missing / ns.Conjured.STACK)
  end
  local cost = Mana.Cost(spell)
  if casts == 0 or type(cost) ~= "number" or ns.IsSecret(cost) then return nil end
  local need = casts * cost / (drinkGives or GIVES_LEAST) + SETTLE
  local left = need - (GetTime() - sipping)
  left = math.min(left, drinkLeft or DRINK_SECONDS - (GetTime() - sipping))
  if left <= 0 then return nil end
  return left, stacks
end

local function evocationReady()
  if not ns.SpellKnown(EVOCATION) then return false end
  -- The game knows best; the own clock is only for when it does not tell.
  if not ns.CooldownKnown(EVOCATION) then
    return not evokedAt or GetTime() - evokedAt >= EVOCATION_COOLDOWN
  end
  local start, duration = ns.SpellCooldown(EVOCATION)
  return not (start and duration > SHORTEST)
end

-- Seconds until Evocation is back, 0 when it is ready; nil when you do not know it.
function Mana.EvocationLeft()
  if not ns.SpellKnown(EVOCATION) then return nil end
  local start, duration = ns.SpellCooldown(EVOCATION)
  if ns.CooldownKnown(EVOCATION) then
    if not start or duration <= SHORTEST then return 0 end
  elseif evokedAt then
    start, duration = evokedAt, EVOCATION_COOLDOWN
  else
    return 0
  end
  return math.max(0, start + duration - GetTime())
end

-- The best water you can drink, the pieces you keep for yourself included.
function Mana.Water()
  return ns.Conjured.Best("water", ns.UnitLevel("player"), function(entry) return ns.ItemCount(entry.item) > 0 end)
end

-- The same, but one the key can reach: not with its first stack in the trade.
local function inReach()
  return ns.Conjured.Best("water", ns.UnitLevel("player"), function(entry)
    local first = ns.FirstStack(entry.item)
    return first ~= nil and not first.locked
  end)
end

-- The best water that can still be conjured with what is left.
local function conjurable()
  return ns.Conjured.Best("water", ns.UnitLevel("player"), function(entry)
    return ns.SpellKnown(entry.spell) and not Mana.Lacks(entry.spell)
  end)
end

-- What to do about mana before this spell, or nil when there is enough.
-- Without a spell (nothing due): the next portal is what it has to last for.
function Mana.Step(spell)
  if not on() or ns.Demo:Active() then return nil end
  local due = spell ~= nil
  local portal = ns.Portals:First()
  spell = spell or portal and portal.spell
  local lacks = Mana.Lacks(spell)
  -- Never broken off for a cast: eight minutes until the next one.
  if Mana.Evoking() then return "evoking" end
  if due and not lacks then
    if Mana.Drinking() and Mana.Hold(spell) then return "drinking", Mana.Water() end
    return nil
  end
  -- Evocation gives more in less time: first whenever it is ready, also when
  -- it comes back during a drink.
  if lacks and evocationReady() then return "evocation" end
  if Mana.Drinking() then
    if lacks or not Mana.Full() then return "drinking", Mana.Water() end
    -- Enough of it: on to the stock when there is any to make, or just get up.
    if Mana.OwnWater() or Mana.Stockpile() then return nil end
    return "full", Mana.Water()
  end
  if not lacks then return nil end
  local water = inReach()
  if water then return "drink", water end
  if Mana.Water() then return "traded", Mana.Water() end
  local make = conjurable()
  if make then return "conjure", make end
  return "wait"
end

-- Nothing due and mana to spare: fill up the water you keep for yourself.
function Mana.OwnWater()
  if not on() or ns.Demo:Active() or not ns.Session:IsOpen() then return nil end
  local keep = tonumber(ns.db.profile.keepWater) or 0
  if keep <= 0 or not ns.Supplies:On() then return nil end
  local best = ns.Conjured.Best("water", ns.UnitLevel("player"), function(entry) return ns.SpellKnown(entry.spell) end)
  if not best or ns.ItemCount(best.item) >= keep then return nil end
  local portal = ns.Portals:First()
  if Mana.Lacks(best.spell) or portal and Mana.Lacks(portal.spell) then return nil end
  return best
end

-- Stock to sell, whenever nobody waits: the best water and food you can make,
-- up to what you set, with two bag slots left free.
local FREE_SLOTS = 2

local function freeSlots()
  local read = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
  local total = 0
  for bag = 0, 4 do
    local ok, free, family = pcall(read or function() end, bag)
    if ok and type(free) == "number" and not ns.IsSecret(free) and (family or 0) == 0 then total = total + free end
  end
  return total
end

local function quietNow()
  if ns.Trade:Current() then return false end
  for _, customer in ipairs(ns.Customers:All()) do
    if not customer.demo and (customer.unit or customer.paid > 0) and customer.status ~= "ported"
      and not ns.Free.Pal(customer.key) then return false end
  end
  return true
end

function Mana.Stockpile()
  if ns.Demo:Active() or not ns.Session:IsOpen() or not ns.Supplies:On() or not quietNow() then return nil end
  local portal = ns.Portals:First()
  if portal and Mana.Lacks(portal.spell) then return nil end
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local want = tonumber(kind == "water" and ns.db.profile.stockWater or ns.db.profile.stockFood) or 0
    if want > 0 and ns.Supplies:Sells(kind) then
      local best = ns.Conjured.Best(kind, ns.UnitLevel("player"), function(entry) return ns.SpellKnown(entry.spell) end)
      local have = best and ns.Stock.Count(best) or 0
      if best and have < want * ns.Conjured.STACK and not Mana.Lacks(best.spell)
        and (freeSlots() > FREE_SLOTS or ns.ItemCount(best.item) % ns.Conjured.STACK ~= 0) then
        return best, math.floor(have / ns.Conjured.STACK), want
      end
    end
  end
  return nil
end

function Mana.Macro(water)
  return water and "/use item:" .. water.item or nil
end

function Mana.EvocationSpell()
  return EVOCATION
end

-- The wheel is drawn again only when the answer changes, not on every tick.
function Mana:Check()
  if not ns.db then return end
  local drinking = Mana.Drinking()
  sip(drinking)
  -- Full comes without any event, so it is looked for while you drink.
  if drinking then self:Later() end
  local need = ns.CastButton and ns.CastButton.DueSpell and ns.CastButton.DueSpell()
  local step, water = Mana.Step(need)
  local own = not step and not need and (Mana.OwnWater() or Mana.Stockpile())
  local hold = step == "drinking" and need and Mana.Hold(need)
  local now = tostring(need) .. tostring(step) .. tostring(water and water.item) .. tostring(own and own.item)
    .. (hold and math.ceil(hold) or "")
  if now == last then return end
  last = now
  if step and ns.Trace and tostring(step) .. tostring(need) ~= traced then
    traced = tostring(step) .. tostring(need)
    ns.Trace.Add("MANA", step, need or "-")
  end
  ns.Changed()
end

local queued = false
function Mana:Soon()
  if queued then return end
  queued = true
  C_Timer.After(0.1, function()
    queued = false
    self:Check()
  end)
end

local looking = false
function Mana:Later()
  if looking then return end
  looking = true
  C_Timer.After(0.5, function()
    looking = false
    self:Check()
  end)
end

function Mana:OnPower(_, unit, kind)
  if ns.IsSecret(unit) or unit ~= "player" then return end
  if ns.IsSecret(kind) or kind == nil or kind == "MANA" then powerChanged() end
  self:Soon()
end

function Mana:OnUnit(_, unit)
  if ns.IsSecret(unit) or unit ~= "player" then return end
  self:Soon()
end

local function ofPlayer(unit, spell)
  return not ns.IsSecret(unit) and unit == "player" and not ns.IsSecret(spell) and spell or nil
end

function Mana:OnEnable()
  self:RegisterEvent("UNIT_POWER_UPDATE", "OnPower")
  self:RegisterEvent("UNIT_AURA", "OnUnit")
  self:RegisterEvent("SPELL_UPDATE_USABLE", "Soon")
  self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spell)
    spell = ofPlayer(unit, spell)
    if spell == EVOCATION then evokedAt = GetTime() end
    for _, drink in ipairs(DRINKS) do
      if spell == drink then
        drankAt = GetTime()
        ns.Stock.Drank()
      end
    end
    for _, entry in ipairs(ns.Conjured.RANKS.water) do if spell == entry.spell then ns.Stock.Made() end end
    self:Soon()
  end)
  self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START", function(_, unit, _, spell)
    if ofPlayer(unit, spell) == EVOCATION then evoking, evokedAt = true, GetTime() end
    self:Soon()
  end)
  self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP", function(_, unit)
    if not ns.IsSecret(unit) and unit == "player" then evoking = false end
    self:Soon()
  end)
  pcall(self.RegisterEvent, self, "PLAYER_STARTED_MOVING", function()
    drankAt = nil
    self:Soon()
  end)
end
