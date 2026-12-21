local _, ns = ...

local L = ns.L
local Supplies = ns.addon:NewModule("Supplies", "AceTimer-3.0")
ns.Supplies = Supplies

local MAX_ORDERS = 10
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

function Supplies:Invite(order)
  if ns.db.profile.inviteSupply == false or order.demo or ns.Demo:Active() then return false end
  if not ns.Session:IsOpen() or ns.Customers:Find(order.key) or ns.Group:Has(order.key) then return false end
  if not inStock(order) then return false end
  local trade = ns.Trade:Current()
  if trade and trade.name and ns.Key(trade.name) == order.key then return false end
  local now = GetTime()
  if invitedAt[order.key] and now - invitedAt[order.key] < INVITE_GAP then return false end
  if not hasRoom() then
    ns.Log.Add("invite", order.name, "", L["food and water buyer not invited: group is full"])
    return false
  end
  invitedAt[order.key] = now
  order.invited = true
  ns.Invite(order.name)
  ns.Log.Add("invite", order.name, "", L["invited for food and water"])
  return true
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

function Supplies:Visible()
  local list, demo = {}, ns.Demo:Active()
  for _, order in ipairs(orders) do
    if (order.demo == true) == demo and not ns.Customers:Find(order.key) then list[#list + 1] = order end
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

function Supplies.Level(order, kind)
  return order.levels and order.levels[kind] or order.level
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
  if source == "whisper" then order.source = source end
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

function Supplies:Clear()
  orders, byKey = {}, {}
end

function Supplies:Price()
  if ns.TipsOnly() then return 0 end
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
  return ns.Conjured.Value(items, self:Price())
end

function Supplies:Deliver(order, given)
  local any = false
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local left = Supplies.Items(order, kind) - (given[kind] or 0)
    if left > 0 then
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

function Supplies:Sold(name, goods, gold, value, withPortal)
  if gold > 0 then ns.Session:RecordSupply(gold, value, goods) end
  local order = byKey[ns.Key(name)]
  if order then
    self:Deliver(order, goods)
    if not withPortal and gold >= value then
      ns.Messages:Reply(delivered(order, goods), "supplyThanks", 30)
      if not byKey[order.key] then kickBuyer(order) end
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
  return order.key ~= trading and now - order.since > (EXPIRY[order.source] or DEFAULT_EXPIRY)
end

local function tradingKey()
  local trade = ns.Trade:Current()
  return trade and trade.name and ns.Key(trade.name) or nil
end

function Supplies:Tick()
  local on, now, trading = self:On(), GetTime(), tradingKey()
  for i = #orders, 1, -1 do
    if expired(orders[i], on, now, trading) then
      kickBuyer(orders[i])
      self:Drop(orders[i])
      ns.Changed()
    end
  end
end

function Supplies:OnEnable()
  self:ScheduleRepeatingTimer("Tick", TICK_EVERY)
end
