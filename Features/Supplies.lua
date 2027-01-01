local _, ns = ...

local L = ns.L
local Supplies = ns.addon:NewModule("Supplies", "AceTimer-3.0")
ns.Supplies = Supplies

local MAX_ORDERS = 40
local HALF = 10
local TICK_EVERY = 5
local EXPIRY = { whisper = 600, channel = 180 }
local DEFAULT_EXPIRY = 600
local SELLS = { water = "sellWater", food = "sellFood" }

local orders, byKey = {}, {}
local INVITE_GAP = 20
local PARTY_SIZE = 5
local RAID_SIZE = 40
local invitedAt = {}

local function inStock(order)
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if order[kind] and ns.Stock.Count(ns.Conjure.Promise(order, kind)) > 0 then return true end
  end
  return false
end

local function hasRoom()
  if IsInGroup() and not ns.IsLeader() then return false end
  local size = IsInGroup() and GetNumGroupMembers() or 1
  if IsInRaid() then return size < RAID_SIZE end
  if size < PARTY_SIZE then return true end
  if ns.db.profile.autoRaid and IsInGroup() then ns.MakeRaid() end
  return false
end

local function notInvited(order, why)
  if order.notInvited == why then return false end
  order.notInvited = why
  ns.Log.Add("invite", order.name, "", string.format(L["food and water buyer not invited: %s"], why))
  return false
end

function Supplies:Invite(order)
  if ns.db.profile.inviteSupply == false or order.demo or ns.Demo:Active() then return false end
  -- First the price and a yes, then the invite.
  if not order.agreed then return false end
  if ns.Group:Has(order.key) or order.declined or order.hidden then return false end
  if not ns.Session:IsOpen() then return notInvited(order, L["shop is closed"]) end
  if ns.Help.Grouped(order.key) then return notInvited(order, L["in their own group"]) end
  if ns.Customers:Find(order.key) then return notInvited(order, L["already a portal customer"]) end
  if not inStock(order) or order.making and ns.Conjure.Missing(order) >= ns.Conjured.STACK then
    return notInvited(order, L["none in your bags yet"])
  end
  local trade = ns.Trade:Current()
  if trade and trade.name and ns.Key(trade.name) == order.key then return false end
  local now = GetTime()
  if invitedAt[order.key] and now - invitedAt[order.key] < INVITE_GAP then return false end
  if not hasRoom() then
    return notInvited(order, IsInGroup() and not ns.IsLeader() and L["you are not the leader"] or L["group is full"])
  end
  invitedAt[order.key] = now
  order.invited = true
  order.tries = (order.tries or 0) + 1
  ns.Invite(order.name)
  ns.Log.Add("invite", order.name, "", L["invited for food and water"])
  return true
end

-- They left the other group: the next invite goes out at once.
function Supplies.Forget(key)
  invitedAt[key] = nil
  local order = byKey[key]
  if order then order.notInvited, order.tries = nil, 0 end
end

-- They said no to the invite: no more of them, unless they write again.
function Supplies.Declined(key)
  local order = key and byKey[key]
  if order then order.declined, order.hidden = true, true end
end

local function kickBuyer(order)
  if not order.invited or not ns.db.profile.autoKick then return end
  if ns.Customers:Find(order.key) or not ns.Group:Has(order.key) then return end
  ns.Group:QueueKick(order.name)
end

function Supplies:Sells(kind)
  return ns.db.profile[SELLS[kind]] ~= false
end

function Supplies:On()
  return ns.db.profile.supplies == true and (self:Sells("water") or self:Sells("food"))
end

function Supplies:Keep(supply)
  if not supply then return nil end
  local kept, any, off = {}, false, nil
  for key, value in pairs(supply) do kept[key] = value end
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if kept[kind] and not self:Sells(kind) then kept[kind], off = nil, kind end
    if kept[kind] then any = true end
  end
  if any or not off then return kept end
  return nil, off
end

function Supplies.OffText(kind)
  return kind == "water" and L["ignored: water is off"] or L["ignored: food is off"]
end

function Supplies:All()
  return orders
end

function Supplies.InTrade(key)
  local trade = ns.Trade:Current()
  return trade ~= nil and trade.name ~= nil and ns.Key(trade.name) == key
end

function Supplies:Visible()
  local list, demo = {}, ns.Demo:Active()
  for _, order in ipairs(orders) do
    if (order.demo == true) == demo and not ns.Customers:Find(order.key)
      and (not order.hidden or ns.Supplies.InTrade(order.key) or ns.Group:Has(order.key)) then list[#list + 1] = order end
  end
  return list
end

function Supplies:Find(key)
  return key and byKey[key] or nil
end

local function fill(order, supply)
  local named = supply.levels or {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if supply[kind] then
      order[kind] = math.min(ns.TRADE_SLOTS, supply[kind])
      local level = named[kind] or supply.level
      if level then
        order.levels = order.levels or {}
        order.levels[kind] = level
      end
    end
  end
  if supply.level then order.level = supply.level end
end

-- The level they named themselves.
function Supplies.Named(order, kind)
  return order.levels and order.levels[kind] or order.level
end

-- Their own level, once it can be seen: trading with you or in your group.
local seenLevel = {}

function Supplies.SeenLevel(key)
  if not key then return nil end
  local trade = ns.Trade and ns.Trade:Current()
  if trade and trade.level and trade.name and ns.Key(trade.name) == key then
    seenLevel[key] = trade.level
  elseif not seenLevel[key] and ns.Group:Has(key) then
    for _, unit in ipairs(ns.GroupUnits()) do
      local name = ns.UnitFullName(unit)
      if name and ns.Key(name) == key then seenLevel[key] = ns.UnitLevel(unit) end
    end
  end
  return seenLevel[key]
end

-- What the food and water has to be for: the level they named, or their own.
function Supplies.Level(order, kind)
  return Supplies.Named(order, kind) or Supplies.SeenLevel(order.key)
end

function Supplies.Floor(kind, level)
  local offer = ns.Stock.Offer(kind, level)
  return offer and offer.level or 0
end

function Supplies:Add(name, source, class, supply)
  supply = self:Keep(supply)
  if not supply then return nil end
  local key = ns.Key(name)
  local order = byKey[key]
  local new = order == nil
  if not order then
    if #orders >= MAX_ORDERS then return nil end
    order = { name = name, key = key, source = source, class = class, paid = 0 }
    byKey[key] = order
    orders[#orders + 1] = order
  end
  if source == "whisper" then order.source, order.declined = source, nil end
  fill(order, supply)
  order.since = GetTime()
  ns.Dispense:OrderChanged(order)
  if new or not order.invited then self:Invite(order) end
  return order
end

function Supplies:Drop(order)
  byKey[order.key] = nil
  for i = #orders, 1, -1 do
    if orders[i] == order then table.remove(orders, i) end
  end
end

function Supplies:Remove(order)
  self:Drop(order)
  ns.Changed()
end

-- They want none of it after all, maybe with it already in the open trade:
-- taken out first, then the order goes.
function Supplies:Empty(order)
  order.water, order.food, order.extra, order.later = nil, nil, nil, nil
  ns.Dispense:OrderChanged(order)
  self:ScheduleTimer(function()
    if byKey[order.key] == order and self:Stacks(order) == 0 then self:Remove(order) end
  end, 6)
  ns.Changed()
end

function Supplies:Clear()
  orders, byKey = {}, {}
end

function Supplies:Price(key)
  if ns.TipsOnly() or (key and ns.Free.Is(key)) then return 0 end
  return ns.db.profile.supplyPrice
end

function Supplies:Stacks(order)
  local total = 0
  for _, kind in ipairs(ns.Conjured.KINDS) do total = total + (order[kind] or 0) end
  return total
end

-- Pieces of one kind: whole stacks plus order.extra, the part of a stack that
-- gold beyond a round number of stacks buys.
function Supplies.Items(order, kind)
  local extra = order.extra and order.extra[kind] or 0
  return ns.Conjured.Items(order[kind]) + extra
end

function Supplies:Value(order)
  local items = 0
  for _, kind in ipairs(ns.Conjured.KINDS) do items = items + Supplies.Items(order, kind) end
  return ns.Conjured.Value(items, self:Price(order.key))
end

function Supplies:Deliver(order, given)
  local any = false
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local left = Supplies.Items(order, kind) - (given[kind] or 0)
    -- Only whole and half stacks are sold: a few pieces short is no debt.
    if left >= HALF then
      local rest = left % ns.Conjured.STACK
      order[kind] = math.floor(left / ns.Conjured.STACK)
      order.extra = order.extra or {}
      order.extra[kind] = rest > 0 and rest or nil
      any = true
    else
      order[kind] = nil
      if order.extra then order.extra[kind] = nil end
    end
  end
  if not any then self:Drop(order) end
end

local function delivered(order, goods)
  local got = { key = order.key, name = order.name, paid = 0 }
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local items = goods[kind] or 0
    got[kind] = items > 0 and math.max(1, math.floor(items / ns.Conjured.STACK)) or nil
  end
  return got
end

local lastKind = {}
local paidFor = {}

-- They paid for food or water in full (or got it free) this session.
function Supplies.PaidFor(key)
  return paidFor[key] == true
end

function Supplies.LastKind(key)
  return lastKind[key]
end

-- They paid for more stacks than went into the trade: how much of the gold is
-- for those still to come.
function Supplies:Due(key, goods, over)
  local order = byKey[key]
  if not order or order.later or not ns.Counter.Plain(key) then return 0 end
  local left = 0
  for _, kind in ipairs(ns.Conjured.KINDS) do
    left = left + math.max(0, Supplies.Items(order, kind) - (goods[kind] or 0))
  end
  if left < HALF then return 0 end
  local worth = ns.Conjured.Value(left, self:Price(key))
  if worth <= 0 or over < math.min(worth, self:Price(key)) then return 0 end
  return math.min(worth, over)
end

function Supplies:Sold(name, goods, gold, value, withPortal, quiet, due)
  local key = ns.Key(name)
  if gold > 0 then ns.Session:RecordSupply(gold, value, goods) end
  lastKind[key] = (goods.food or 0) > (goods.water or 0) and "food" or "water"
  local order = byKey[key]
  due = due or not withPortal and self:Due(key, goods, gold - value) or 0
  if order then order.paid = nil end
  -- Shows up in Conversations, so the pill turns to Paid after the trade.
  if gold >= value and (gold > 0 or value == 0) then paidFor[key] = true end
  if not withPortal and gold >= value then
    local text = gold > 0 and string.format(L["paid %s for food and water"], ns.Money.Text(gold))
      or L["got food and water for free"]
    ns.Log.Add("trade", name, "", text)
  end
  local plain = ns.Counter.Plain(key)
  if plain and not withPortal and gold >= value then
    if quiet then ns.Counter.Bought(key) else ns.Counter.Thanks(name, goods, gold - value - due) end
  end
  if order then
    local later = order.later
    order.later = nil
    self:Deliver(order, goods)
    if due > 0 and byKey[key] then
      order.paid = due
      order.talked, order.agreed, order.phase, order.askKind = true, true, nil, nil
      order.sure = { water = (order.water or 0) > 0 or nil, food = (order.food or 0) > 0 or nil }
      order.confirmed = { mark = "", water = order.water or 0, food = order.food or 0 }
      ns.Log.Add("trade", name, "", L["got less than they paid for, the rest is still to come"])
      ns.Counter.StillDue(name, order)
    end
    if not withPortal and gold >= value and not plain then
      ns.Messages:Reply(delivered(order, goods), "supplyThanks", 30)
    end
    if later and gold >= value then
      if not byKey[key] then
        byKey[key] = order
        orders[#orders + 1] = order
      end
      ns.WalkUp.Store(order, (order.water or 0) + later.water, (order.food or 0) + later.food)
      order.since = GetTime()
      order.confirmed = { mark = "", water = order.water or 0, food = order.food or 0 }
    elseif not withPortal and gold >= value and not byKey[key] then
      kickBuyer(order)
    end
  end
  if not withPortal and gold > 0 and gold >= value and ns.db.profile.paidSound then ns.PlayCoins() end
  ns.Changed()
end

function Supplies:Touch(order)
  order.since = GetTime()
end

local function expired(order, on, now, trading)
  if order.demo then return false end
  if not on then return true end
  -- Still waiting in your group for a portal: they will pay for both.
  if ns.Group:Has(order.key) and ns.Customers:Find(order.key) then return false end
  return order.key ~= trading and now - order.since > (EXPIRY[order.source] or DEFAULT_EXPIRY)
end

local function tradingKey()
  local trade = ns.Trade:Current()
  return trade and trade.name and ns.Key(trade.name) or nil
end

local MAX_TRIES = 3

function Supplies:Tick()
  local on, now, trading = self:On(), GetTime(), tradingKey()
  for i = #orders, 1, -1 do
    if expired(orders[i], on, now, trading) then
      kickBuyer(orders[i])
      self:Drop(orders[i])
      ns.Changed()
    end
  end
  -- Not invited yet (nothing in the bags, group full, ...) or not in the group
  -- after an invite: try again, a few times.
  if not on then return end
  for _, order in ipairs(orders) do
    if not order.demo and not order.hidden and order.key ~= trading and not ns.Group:Has(order.key)
      and not order.making and ns.Shelf.Gone(order, now) then
      order.hidden = true
      ns.Changed()
    end
    if order.making and (order.agreed or order.toldLater) and ns.Conjure.Missing(order) <= 0 then
      order.making, order.notInvited = nil, nil
      order.since, order.promised = now, now
      if order.key ~= trading and ns.Counter.Plain(order.key) then ns.Counter.Say(order.name, "goodsReady") end
    end
    local waiting = not ns.Group:Has(order.key) and order.key ~= trading
    if waiting and (order.tries or 0) < MAX_TRIES then
      if not order.invited or now - (invitedAt[order.key] or 0) >= INVITE_GAP * 2 then self:Invite(order) end
    end
  end
end

function Supplies:OnEnable()
  self:ScheduleRepeatingTimer("Tick", TICK_EVERY)
end
