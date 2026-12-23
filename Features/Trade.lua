local _, ns = ...

local L = ns.L
local Trade = ns.addon:NewModule("Trade", "AceEvent-3.0", "AceTimer-3.0")
ns.Trade = Trade

local Customers = ns.Customers

local KEEP_AFTER_CLOSE = 2
local MONEY_SETTLE = 0.5

local current
local owedFor, touched
local NO_GOLD_AFTER = 5
local offer, offerAt = 0, -100

local function thankForTip(customer)
  if ns.db.profile.paidSound then ns.PlayCoins() end
  if customer.dest then
    ns.Messages:Reply(customer, "tipThanks", 30)
    return
  end
  customer.asked = true
  ns.Messages:Reply(customer, "askPaid", 30)
end

local function settlePayment(customer, wasPaid)
  if ns.TipsOnly() then return thankForTip(customer) end
  if not Customers:HasPaid(customer) then
    ns.Messages:Reply(customer, "short", 5)
    return
  end
  if ns.db.profile.paidSound and not wasPaid then ns.PlayCoins() end
  if not customer.dest then
    customer.asked = true
    ns.Messages:Reply(customer, "askPaid", 30)
  end
end

local function credit(name, amount)
  if not name or amount <= 0 then return end
  local key = ns.Key(name)
  local customer = Customers:Find(key)
  if not customer then
    -- Paid before joining (walked up, or asked to join after): kept as a paid
    -- customer, asked where to and invited.
    if not ns.Portals:Any() or not ns.Session:IsOpen() then return end
    if not ns.Group:Has(key) and ns.Supplies:Find(key) then return end
    customer = Customers:Add(name, "trade")
  end
  local wasPaid = Customers:HasPaid(customer)
  customer.paid = customer.paid + amount
  -- You accepted the trade: what they gave is the price you agreed to.
  if not ns.TipsOnly() and not Customers:HasPaid(customer) and ns.db.profile.acceptIsDeal ~= false then
    customer.agreedPrice = customer.paid
    ns.Log.Add("trade", customer.name, "", string.format(L["you accepted %s, that is their price"],
      ns.Money.Text(customer.paid)))
    ns.Messages:Reply(customer, "dealOnce", 300)
  end
  ns.Log.Add("trade", customer.name, "", string.format(L["paid %s"], ns.Money.Text(amount)))
  ns.Session:Earn(amount)
  settlePayment(customer, wasPaid)
  ns.Group:UpdateRoster()
  local paid = Customers:HasPaid(customer)
  if not customer.unit and paid then ns.Group:Invite(customer) end
  if not wasPaid and customer.dest and paid and not ns.TipsOnly() then ns.Group:Thank(customer) end
  if wasPaid and customer.dest then ns.Group:ThankTip(customer) end
end

local function readGoods()
  local goods = { water = 0, food = 0, items = {} }
  for slot = 1, ns.TRADE_SLOTS do
    local item, count = ns.TradeItem(slot)
    local kind = ns.Conjured.KindOf(item)
    if kind then
      goods[kind] = goods[kind] + count
      goods.items[kind] = item
    end
  end
  return goods
end

function Trade:Read()
  if not current or current.closed then return end
  local offered, given = ns.TradeMoney()
  current.offered = offered or current.offered
  current.best = math.max(current.best or 0, current.offered or 0)
  current.given = given or current.given
  if not current.frozen then current.goods = readGoods() end
  ns.Changed()
end

function Trade:TRADE_ACCEPT_UPDATE(_, mine)
  if not current or current.closed then return end
  current.frozen = false
  self:Read()
  current.frozen = ns.Number(mine) == 1
end

-- During the trade: a customer who put in too little hears it before you
-- accept, so you can settle it then.
local SHORT_SETTLE = 1.5
local shortTimer

function Trade:CheckShort()
  shortTimer = nil
  local trade = current
  if not trade or trade.closed or not trade.name or ns.TipsOnly() then return end
  local customer = Customers:Find(ns.Key(trade.name))
  if not customer or Customers:HasPaid(customer) then return end
  local offered = ns.TradeMoney() or trade.offered or 0
  if offered <= 0 or offered == trade.warnedAt then return end
  local goods = Trade.Items(trade.goods) > 0 and Trade.Value(trade.goods, customer.key) or 0
  local price = Customers:Price(customer) + goods
  if customer.paid + offered >= price then return end
  trade.warnedAt = offered
  local view = setmetatable({ paid = customer.paid + offered, needed = goods > 0 and price or nil },
    { __index = customer })
  ns.Messages:Reply(view, goods > 0 and "shortTogether" or "shortTrade", 2)
end

function Trade:MoneyChanged()
  touched()
  self:Read()
  if shortTimer then self:CancelTimer(shortTimer) end
  shortTimer = self:ScheduleTimer("CheckShort", SHORT_SETTLE)
end

function Trade:Current()
  if not current or current.closed then return nil end
  return current
end

function Trade.Items(goods)
  return goods and (goods.water + goods.food) or 0
end

function Trade.Value(goods, key)
  return ns.Conjured.Value(Trade.Items(goods), ns.Supplies:Price(key))
end

function Trade:TRADE_SHOW()
  local name = ns.UnitFullName("NPC")
  if not name and TradeFrameRecipientNameText then name = ns.Text(TradeFrameRecipientNameText:GetText()) end
  current = { name = name, offered = 0, given = 0, before = GetMoney(), level = ns.UnitLevel("NPC") }
  self:Read()
  local trade = current
  self:ScheduleTimer(function() self:AskGold(trade) end, NO_GOLD_AFTER)
  ns.Changed()
end

-- A line in Conversations for every trade: went through, or not.
local function tradeNote(trade, done)
  if not trade or not trade.name or trade.noted then return end
  trade.noted = true
  if not done then
    ns.Log.Add("trade", trade.name, "", L["trade cancelled, nothing changed hands"])
    return
  end
  local parts = {}
  local money = trade.offered or 0
  if money > 0 then parts[#parts + 1] = string.format(L["got %s"], ns.Money.Text(money)) end
  local goods = trade.goods or {}
  local gave = {}
  if (goods.water or 0) > 0 then gave[#gave + 1] = string.format(L["%d water"], goods.water) end
  if (goods.food or 0) > 0 then gave[#gave + 1] = string.format(L["%d food"], goods.food) end
  if #gave > 0 then parts[#parts + 1] = string.format(L["gave %s"], table.concat(gave, " + ")) end
  if #parts == 0 then parts[1] = L["nothing changed hands"] end
  ns.Log.Add("trade", trade.name, "", string.format(L["trade completed: %s"], table.concat(parts, ", ")))
end

function Trade:Close()
  local trade = current
  if not trade or trade.closed then return end
  trade.closed = true
  self:ScheduleTimer(function()
    if not trade.done then
      pcall(tradeNote, trade, false)
      -- The whole price was in it: they meant to pay, so no block for that.
      local customer = trade.name and Customers:Find(ns.Key(trade.name))
      if customer and customer.paid + (trade.best or 0) >= Customers:Price(customer) then customer.meantToPay = true end
    end
  end, 1.5)
  self:ScheduleTimer(function()
    if current == trade then
      current = nil
      ns.Changed()
    end
  end, KEEP_AFTER_CLOSE)
  ns.Changed()
end

local function saysTradeComplete(...)
  for i = 1, select("#", ...) do
    local value = select(i, ...)
    if not ns.IsSecret(value) and value == ERR_TRADE_COMPLETE then return true end
  end
  return false
end

local function settle(trade, amount)
  if not ns.Test.AllowsName(trade.name) then return end
  if trade.name and amount > 0 and ns.Group:Redeem(trade.name, amount) then return end
  local goods = trade.goods
  if trade.name and ns.Supplies:On() and Trade.Items(goods) > 0 then
    local value = Trade.Value(goods, ns.Key(trade.name))
    local customer = Customers:Find(ns.Key(trade.name))
    local forGoods = customer and math.max(0, math.min(amount, value)) or math.max(0, amount)
    -- Food or water alone for less: your Accept made that the price.
    if not customer and amount > 0 and amount < value and ns.db.profile.acceptIsDeal ~= false then
      local text = ns.Messages:Line("dealOnce", { fullPrice = ns.Money.Text(value) }, ns.Key(trade.name))
      if text then ns.Messages:Whisper(trade.name, text) end
      value = amount
    end
    ns.Supplies:Sold(trade.name, goods, forGoods, value, customer ~= nil)
    amount = amount - forGoods
    if customer and amount <= 0 and not Customers:HasPaid(customer) then ns.Messages:Reply(customer, "short", 5) end
  end
  credit(trade.name, amount)
end

function Trade:UI_INFO_MESSAGE(_, ...)
  local trade = current
  if not trade or trade.done or not saysTradeComplete(...) then return end
  trade.done = true
  pcall(tradeNote, trade, true)
  if trade.offered > 0 then
    settle(trade, trade.offered)
    return
  end
  self:ScheduleTimer(function()
    settle(trade, GetMoney() - trade.before + trade.given)
  end, MONEY_SETTLE)
end

local function goodsLine(trade, customer)
  local parts = {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local entry = ns.Conjured.ByItem(trade.goods.items[kind])
    if entry then parts[#parts + 1] = string.format(L["%d %s"], trade.goods[kind], ns.Stock.Short(entry)) end
  end
  local portal = customer and ns.Portals:Get(customer.dest)
  if portal then parts[#parts + 1] = portal.name end
  local who = trade.level and string.format(L["%s (%d)"], trade.name, trade.level) or trade.name
  return string.format(L["%s gets %s and offers %s"], who, table.concat(parts, " + "), ns.Money.Text(trade.offered))
end

function owedFor(trade, customer)
  local value = Trade.Value(trade.goods, trade.name and ns.Key(trade.name))
  if customer then return ns.Customers:Owed(customer) + value end
  if value > 0 then return value end
  local order = ns.Supplies:Find(ns.Key(trade.name))
  if order then return ns.Supplies:Value(order) end
  return Customers:Price({})
end

-- Goes up every time gold or goods in the trade change.
function Trade.Offer()
  return offer
end

function touched()
  offer, offerAt = offer + 1, GetTime()
end

-- A customer or buyer whose gold in the trade is less than what they owe.
function Trade:Underpaid(gone)
  local trade = current
  if not trade or trade.closed or not trade.name or ns.TipsOnly() then return false end
  local key = ns.Key(trade.name)
  local customer, order = Customers:Find(key), ns.Supplies:Find(key)
  if not customer and not order then return false end
  local owed = owedFor(trade, customer)
  if not customer then owed = owed - (order.paid or 0) end
  -- With the window already gone the game says 0: the last amount seen counts.
  local offered = not gone and ns.TradeMoney() or trade.offered or 0
  if offered >= owed then return false end
  return true, offered, owed
end

local saidNo = {}

-- They haggle with the trade still open: what to answer is decided by your
-- Accept or Cancel, not by the shop.
function Trade:Haggling(key)
  if saidNo[key] and GetTime() - saidNo[key] < 60 then return true end
  return current ~= nil and not current.closed and current.name ~= nil and ns.Key(current.name) == key
    and self:Underpaid() == true
end

-- You pressed Cancel on too little gold: say so, once per amount.
function Trade:Refused()
  local short, offered, owed = self:Underpaid(true)
  if not short or offered <= 0 or current.refused == offered then return end
  current.refused = offered
  local key = ns.Key(current.name)
  saidNo[key] = GetTime()
  local text = ns.Messages:Line("dealNo", { price = ns.Money.Text(owed) }, key)
  if text then ns.Messages:Whisper(current.name, text) end
  ns.Log.Add("trade", current.name, "", string.format(L["you said no to %s"], ns.Money.Text(offered)))
end

-- The trade window goes away by your own hand (Cancel, the cross, Esc or B)
-- or because the game closes it: only the first is a no.
local function byGame()
  local ok, stack = pcall(debugstack or function() return "" end, 2, 30, 30)
  return ok and type(stack) == "string" and string.find(stack, "OnEvent", 1, true) ~= nil
end

local function windowGone()
  if not current or current.closed or current.done or TradeFrame:IsShown() or byGame() then return end
  Trade:Refused()
end

-- Cancel in the small Accept window. It also closes on Accept and when the
-- offer changes, so look a moment later.
function Trade:SmallCancel()
  local trade, seen = current, offer
  if not trade or trade.closed or GetTime() - offerAt < 0.5 then return end
  self:ScheduleTimer(function()
    if trade ~= current or trade.closed or trade.done or trade.frozen or seen ~= offer then return end
    self:Refused()
  end, 0.4)
end

function Trade:ItemChanged()
  touched()
  self:Read()
end

-- Nothing in at all after a while: say what it costs, once per trade.
function Trade:AskGold(trade)
  if trade ~= current or trade.closed or not self:Underpaid() then return end
  if (ns.TradeMoney() or trade.offered or 0) > 0 then return end
  local key = ns.Key(trade.name)
  local customer, order = Customers:Find(key), ns.Supplies:Find(key)
  local owed = owedFor(trade, customer) - (not customer and order and order.paid or 0)
  local text = ns.Messages:Line("noGoldYet", { missing = ns.Money.Text(owed) }, key)
  if text then ns.Messages:Whisper(trade.name, text) end
end

local function tooHigh(trade)
  if not trade.level then return nil end
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local entry = ns.Conjured.ByItem(trade.goods.items[kind])
    if entry and entry.level > trade.level then return entry end
  end
  return nil
end

local function payLine(trade)
  local customer = Customers:Find(ns.Key(trade.name))
  local owed = owedFor(trade, customer)
  local offer = string.format(L["%s offers %s"], trade.name, ns.Money.Text(trade.offered))
  if Trade.Items(trade.goods) > 0 then offer = goodsLine(trade, customer) end
  if trade.offered >= owed then return string.format(L["%s - enough, accept."], offer), "good" end
  return string.format(L["%s - %s short."], offer, ns.Money.Text(owed - trade.offered)), "bad"
end

function Trade:Line()
  local trade = current
  if not trade or trade.closed or not trade.name then return nil end
  local text, tone = payLine(trade)
  local high = tooHigh(trade)
  if not high then return text, tone end
  local warning = string.format(L["%s needs level %d."], ns.Stock.Short(high), high.level)
  return text .. " " .. warning, tone == "good" and "warn" or tone
end

-- "You are already trading" with no trade on screen: a session the game still
-- holds. Cancel it and say so; they can trade again right after.
local STUCK_GAP = 3
local stuckAt = -100

function Trade:UI_ERROR_MESSAGE(_, ...)
  local stuck = ERR_ALREADY_TRADING
  if not stuck then return end
  for i = 1, select("#", ...) do
    local value = select(i, ...)
    if not ns.IsSecret(value) and value == stuck then
      if TradeFrame and TradeFrame:IsShown() then return end
      local now = GetTime()
      if now - stuckAt < STUCK_GAP then return end
      stuckAt = now
      if ClearCursor then pcall(ClearCursor) end
      if CancelTrade then pcall(CancelTrade) end
      if CloseTrade then pcall(CloseTrade) end
      self:Close()
      ns.Log.Add("trade", L["you"], "", L["stuck trade cancelled"])
      ns.Notify(L["A stuck trade was cancelled. Try the trade again."], "info", 8)
      return
    end
  end
end

function Trade:OnEnable()
  self:RegisterEvent("TRADE_SHOW")
  self:RegisterEvent("TRADE_MONEY_CHANGED", "MoneyChanged")
  self:RegisterEvent("TRADE_ACCEPT_UPDATE")
  self:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED", "ItemChanged")
  self:RegisterEvent("TRADE_TARGET_ITEM_CHANGED", "ItemChanged")
  self:RegisterEvent("TRADE_CLOSED", "Close")
  self:RegisterEvent("TRADE_REQUEST_CANCEL", "Close")
  self:RegisterEvent("UI_INFO_MESSAGE")
  pcall(self.RegisterEvent, self, "SECURE_TRANSFER_CANCEL", "SmallCancel")
  if TradeFrame and TradeFrame.HookScript then TradeFrame:HookScript("OnHide", windowGone) end
  self:RegisterEvent("UI_ERROR_MESSAGE")
end
