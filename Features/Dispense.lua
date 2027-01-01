local _, ns = ...

local L = ns.L
local Dispense = ns.addon:NewModule("Dispense", "AceEvent-3.0", "AceTimer-3.0")
ns.Dispense = Dispense

local START_DELAY = 0.5
local STEP = 0.3
local MAX_STEPS = 24
local NOTICE_SECONDS = 20

local run

local function readSlots()
  local given, free = { water = 0, food = 0 }, nil
  for slot = 1, ns.TRADE_SLOTS do
    local item, count = ns.TradeItem(slot)
    local placed = run.placed[slot]
    if not item and placed then item, count = placed.item, placed.count end
    local kind = ns.Conjured.KindOf(item)
    if kind then given[kind] = given[kind] + count end
    if not item and not free then free = slot end
  end
  return given, free
end

-- The first stack in the bags is the one you drink from, so it never goes into
-- the trade: with it locked there the key for a drink does nothing.
local function yours(entry)
  if entry.kind ~= "water" or ns.Stock.Reserve(entry) <= 0 then return nil end
  local first = ns.FirstStack(entry.item)
  return first and not first.locked and first or nil
end

local function loose(entry)
  local list, mine = {}, yours(entry)
  for _, stack in ipairs(ns.BagStacks(entry.item)) do
    if not stack.locked and not (run and run.used[stack.bag .. ":" .. stack.slot])
      and not (mine and mine.bag == stack.bag and mine.slot == stack.slot) then list[#list + 1] = stack end
  end
  table.sort(list, function(a, b) return a.count < b.count end)
  return list
end

-- A stack of exactly this many, else the smallest bigger one to split. With
-- none big enough, two small ones to put together first, and then what the stack
-- you drink from can spare.
local function stackFor(entry, chunk)
  local list = loose(entry)
  for _, stack in ipairs(list) do
    if stack.count >= chunk then return stack end
  end
  if #list > 1 then return list[#list], list[#list - 1] end
  local mine, big = yours(entry), list[#list]
  local spare = mine and math.min(mine.count - ns.Stock.Reserve(entry), chunk - (big and big.count or 0)) or 0
  if spare > 0 then return mine, nil, { count = spare, onto = big } end
  return nil
end

-- Pieces of this item still free to sell: in the bags, less what is already
-- in the trade and what you keep for yourself.
local function free(entry)
  local placed = 0
  for _, slot in pairs(run.placed) do
    if slot.item == entry.item then placed = placed + slot.count end
  end
  local trade = ns.Trade:Current()
  return ns.ItemCount(entry.item) - placed - ns.Stock.Reserve(entry)
    - ns.Conjure.Held(entry, trade and trade.name and ns.Key(trade.name))
end

local function pick(kind, level, floor, chunk)
  local found, second, part
  local entry = ns.Conjured.Best(kind, level, function(candidate)
    found, second, part = nil, nil, nil
    if candidate.level >= floor and free(candidate) >= chunk then found, second, part = stackFor(candidate, chunk) end
    return found ~= nil
  end)
  return entry, found, second, part
end

local function place(entry, stack, second, slot, need, part)
  if part then
    if part.onto then ns.MoveOnto(stack, part.count, part.onto, entry.item) else ns.SplitInBags(stack, part.count, entry.item) end
    return "busy"
  end
  if second then
    ns.JoinStacks(second, stack, entry.item)
    return "busy"
  end
  if need < stack.count then
    -- A half gets its own place in the bags first, then it goes in whole.
    if ns.SplitInBags(stack, need, entry.item) then return "busy" end
    if not ns.PutPartInTrade(stack.bag, stack.slot, slot, entry.item, need) then return "busy" end
    run.used[stack.bag .. ":" .. stack.slot] = true
    run.placed[slot] = { item = entry.item, count = need }
    return "placed"
  end
  if not ns.PutInTrade(stack.bag, stack.slot, slot, entry.item) then return "busy" end
  run.used[stack.bag .. ":" .. stack.slot] = true
  run.placed[slot] = { item = entry.item, count = stack.count }
  return "placed"
end

local function putOne(order)
  local given, free = readSlots()
  local missing
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local need = ns.Supplies.Items(order, kind) - given[kind]
    if need > 0 then
      if not free then return "full" end
      local level = ns.Conjure.LevelOf(order, kind)
      local chunk = math.min(need, ns.Conjured.STACK)
      local entry, stack, second, part = pick(kind, level, ns.Supplies.Floor(kind, level), chunk)
      if entry then return place(entry, stack, second, free, chunk, part) end
      missing = missing or kind
    end
  end
  return missing and "missing" or "done", missing
end

local function fits(entry, order)
  local level = ns.Conjure.LevelOf(order, entry.kind)
  return entry.level <= level and entry.level >= ns.Supplies.Floor(entry.kind, level)
end

local function surplus(order)
  local kept = { water = 0, food = 0 }
  for slot = 1, ns.TRADE_SLOTS do
    local item, count = ns.TradeItem(slot)
    local entry = ns.Conjured.ByItem(item)
    if entry then
      if not fits(entry, order) or kept[entry.kind] >= ns.Supplies.Items(order, entry.kind) then
        return slot
      end
      kept[entry.kind] = kept[entry.kind] + count
    end
  end
  return nil
end

local function warnMissing(trade, order, kind)
  local entry = ns.Stock.Wanted(kind, ns.Conjure.LevelOf(order, kind))
  if not entry or run.warned then return end
  run.warned = true
  local who = trade.level and string.format(L["%s (%d)"], trade.name, trade.level) or trade.name
  local text = L["%s needs %s. Click it at the top of the window to conjure it."]
  ns.Notify(string.format(text, who, ns.Stock.Name(entry)), "warn", NOTICE_SECONDS)
  ns.PlayAlert()
end

local function partner()
  local trade = ns.Trade:Current()
  local order = trade and trade.name and ns.Supplies:Find(ns.Key(trade.name))
  return trade, order
end

function Dispense:Stop()
  if run and run.timer then self:CancelTimer(run.timer) end
  run = nil
end

-- They pay for food or water you have none of, but can conjure: that comes first,
-- or you would press Accept on an empty trade.
function Dispense:Short()
  if not run or not run.waiting or not run.short then return false end
  local _, order = partner()
  return order ~= nil
end

-- Still putting food or water into the trade: every stack undoes an accept, so
-- a press of Trade before it is done would be lost.
function Dispense:Filling()
  if self:Short() or ns.WalkUp:Deciding() then return true end
  if not run or not run.timer then return false end
  local _, order = partner()
  return order ~= nil
end

function Dispense:Next(delay)
  run.timer = self:ScheduleTimer("Step", delay)
end

function Dispense:Step()
  if not run then return end
  run.timer = nil
  local trade, order = partner()
  if not order or run.steps >= MAX_STEPS then return self:Stop() end
  run.steps = run.steps + 1
  if InCombatLockdown() then return self:Next(STEP) end
  local wrong = surplus(order)
  if wrong then
    run.placed[wrong] = nil
    ns.TakeFromTrade(wrong)
    return self:Next(STEP)
  end
  local result, missing = putOne(order)
  if result == "placed" or result == "busy" then return self:Next(STEP) end
  if result == "missing" then
    run.waiting = true
    run.short = ns.Stock.Wanted(missing, ns.Conjure.LevelOf(order, missing)) ~= nil
    warnMissing(trade, order, missing)
    ns.Counter.NotYet(order)
    return
  end
  self:Stop()
end

function Dispense:Begin(delay)
  self:Stop()
  if not ns.Supplies:On() or not ns.db.profile.supplyFill then return end
  run = { steps = 0, used = {}, placed = {} }
  self:Next(delay)
end

-- What you put in yourself, with a click in the bags or anywhere else, leaves
-- you your own water too: the stack too many comes out again, and as much of it
-- as can go, a whole or a half stack, goes back in.
local GUARD_DELAY = 0.25
local GUARD_TRIES = 12
local TELL_KEEP = 300        -- said once, not at every trade
local guard, toldKeep

local function inTrade(item)
  local sum, last, size, empty = 0, nil, 0, nil
  for slot = 1, ns.TRADE_SLOTS do
    local found, count = ns.TradeItem(slot)
    if found == item then sum, last, size = sum + count, slot, count end
    if not found and not count and not empty then empty = slot end
  end
  return sum, last, size, empty
end

local function piece(room)
  if room >= ns.Conjured.STACK then return ns.Conjured.STACK end
  return room >= ns.Conjured.STACK / 2 and ns.Conjured.STACK / 2 or 0
end

-- True while there is more to do.
local function guardKind(kind)
  local entry, keep = ns.Stock.Kept(kind)
  if not entry then return false end
  local sum, last, size, empty = inTrade(entry.item)
  local room = ns.ItemCount(entry.item) - keep - sum
  if room < 0 then
    guard.back[kind] = piece(room + size)
    if not guard.told and (not toldKeep or GetTime() - toldKeep > TELL_KEEP) then
      guard.told, toldKeep = true, GetTime()
      ns.Notify(string.format(kind == "water" and L["%d water stays with you. Make more before you give another stack."]
        or L["%d food stays with you. Make more before you give another stack."], keep), "warn", 8)
    end
    ns.TakeFromTrade(last)
    return true
  end
  local want = guard.back[kind]
  if not want then return false end
  if want <= 0 or room < want or not empty then
    guard.back[kind] = nil
    return false
  end
  local best, second, part = stackFor(entry, want)
  if not best then return true end
  if second or part then
    if second then
      ns.JoinStacks(second, best, entry.item)
    elseif part.onto then
      ns.MoveOnto(best, part.count, part.onto, entry.item)
    else
      ns.SplitInBags(best, part.count, entry.item)
    end
    return true
  end
  if best.count > want then
    if not ns.SplitInBags(best, want, entry.item) then guard.back[kind] = nil end
    return guard.back[kind] ~= nil
  end
  if ns.PutInTrade(best.bag, best.slot, empty, entry.item) then guard.back[kind] = nil end
  return true
end

-- One more stack by hand, from the window: the same way, so the stack you drink
-- from stays out of it.
function Dispense:Put(entry, count)
  if guard then return end
  guard = { tries = 0, back = { [entry.kind] = count } }
  guardKind(entry.kind)
  guard.timer = self:ScheduleTimer("Guard", GUARD_DELAY)
end

function Dispense:Guard()
  if not guard then return end
  guard.timer = nil
  guard.tries = guard.tries + 1
  if not ns.Trade:Current() or InCombatLockdown() or guard.tries > GUARD_TRIES then
    guard = nil
    return
  end
  -- The addon's own filling keeps yours by itself.
  local busy = run and run.timer ~= nil
  if not busy then
    for _, kind in ipairs(ns.Conjured.KINDS) do
      if guardKind(kind) then
        busy = true
        break
      end
    end
  end
  if busy then
    guard.timer = self:ScheduleTimer("Guard", GUARD_DELAY)
  else
    guard = nil
  end
end

function Dispense:TRADE_PLAYER_ITEM_CHANGED()
  if guard or not ns.Supplies:On() or ns.Demo:Active() then return end
  guard = { tries = 0, back = {} }
  guard.timer = self:ScheduleTimer("Guard", GUARD_DELAY)
end

function Dispense:TRADE_SHOW()
  self:Begin(START_DELAY)
end

function Dispense:OrderChanged(order)
  local trade, current = partner()
  if trade and current == order then self:Begin(STEP) end
end

function Dispense:BAG_UPDATE_DELAYED()
  if not run or not run.waiting or run.timer then return end
  -- A new stack came: a fresh count of tries, or a long order stops half full.
  run.waiting, run.steps = false, 0
  self:Next(STEP)
end

function Dispense:OnEnable()
  self:RegisterEvent("TRADE_SHOW")
  self:RegisterEvent("BAG_UPDATE_DELAYED")
  self:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
  self:RegisterEvent("TRADE_CLOSED", "Stop")
  self:RegisterEvent("TRADE_REQUEST_CANCEL", "Stop")
end
