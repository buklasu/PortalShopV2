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

local function loose(entry)
  local list = {}
  for _, stack in ipairs(ns.BagStacks(entry.item)) do
    if not stack.locked and not run.used[stack.bag .. ":" .. stack.slot] then list[#list + 1] = stack end
  end
  table.sort(list, function(a, b) return a.count < b.count end)
  return list
end

-- A stack of exactly this many, else the smallest bigger one to split. With
-- none big enough, two small ones to put together first.
local function stackFor(entry, chunk)
  local list = loose(entry)
  for _, stack in ipairs(list) do
    if stack.count >= chunk then return stack end
  end
  if #list > 1 then return list[#list], list[#list - 1] end
  return nil
end

-- Pieces of this item still free to sell: in the bags, less what is already
-- in the trade and what you keep for yourself.
local function free(entry)
  local placed = 0
  for _, slot in pairs(run.placed) do
    if slot.item == entry.item then placed = placed + slot.count end
  end
  return ns.ItemCount(entry.item) - placed - ns.Stock.Reserve(entry)
end

local function pick(kind, level, floor, chunk)
  local found, second
  local entry = ns.Conjured.Best(kind, level, function(candidate)
    found, second = nil, nil
    if candidate.level >= floor and free(candidate) >= chunk then found, second = stackFor(candidate, chunk) end
    return found ~= nil
  end)
  return entry, found, second
end

local function place(entry, stack, second, slot, need)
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
      local entry, stack, second = pick(kind, level, ns.Supplies.Floor(kind, level), chunk)
      if entry then return place(entry, stack, second, free, chunk) end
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

function Dispense:TRADE_SHOW()
  self:Begin(START_DELAY)
end

function Dispense:OrderChanged(order)
  local trade, current = partner()
  if trade and current == order then self:Begin(STEP) end
end

function Dispense:BAG_UPDATE_DELAYED()
  if not run or not run.waiting or run.timer then return end
  run.waiting = false
  self:Next(STEP)
end

function Dispense:OnEnable()
  self:RegisterEvent("TRADE_SHOW")
  self:RegisterEvent("BAG_UPDATE_DELAYED")
  self:RegisterEvent("TRADE_CLOSED", "Stop")
  self:RegisterEvent("TRADE_REQUEST_CANCEL", "Stop")
end
