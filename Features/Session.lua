local _, ns = ...

local L = ns.L
local Session = ns.addon:NewModule("Session", "AceTimer-3.0")
ns.Session = Session

local TRACK_EVERY = 2
local RATE_AFTER = 60
local OPEN_NOTICE_SECONDS = 6
local HOUR = 3600

local open = false
local openTick
local session = { gold = 0, seconds = 0 }

local function touchShift(stamp)
  local shift = session.shift
  if shift then shift.to = math.max(shift.to, stamp) end
end

local function startShift()
  local stamp, day = time(), ns.Database.Today(true)
  local shift = { from = stamp, to = stamp }
  day.shifts = day.shifts or {}
  day.shifts[#day.shifts + 1] = shift
  return shift
end

local function trackOpen()
  touchShift(time())
  if not open or ns.Demo:Active() then
    openTick = nil
    return
  end
  local now, stamp = GetTime(), time()
  local day = ns.Database.Today(true)
  if openTick then day.open = (day.open or 0) + math.max(0, now - openTick) end
  day.first = day.first or stamp
  day.last = stamp
  openTick = now
end

function Session:OnEnable()
  self:ScheduleRepeatingTimer(trackOpen, TRACK_EVERY)
end

function Session:IsOpen()
  return open
end

function Session:OpenFor()
  if not open or not session.openedAt then return nil end
  return GetTime() - session.openedAt
end

function Session:CanOpen()
  if ns.Portals:Any() then return true end
  local conjures = #ns.Stock.Known() > 0
  if conjures and ns.Supplies:On() then return true end
  if conjures then return false, L["You know no portal spell yet. Turn on Food & water to sell water and food."] end
  return false, L["You know no portal spell on this character."]
end

function Session:SetOpen(wanted)
  local can, why = self:CanOpen()
  if wanted and not can then
    ns.Notify(why, "bad")
    return
  end
  trackOpen()
  local now, ended = GetTime(), nil
  if wanted and not session.openedAt then
    session.openedAt = now
    session.shift = startShift()
  elseif not wanted and session.openedAt then
    session.seconds = session.seconds + (now - session.openedAt)
    session.openedAt = nil
    ended, session.shift = session.shift, nil
  end
  open = wanted == true
  trackOpen()
  ns.addon:SendMessage(ns.OPEN_CHANGED, open, ended)
  ns.Notify(open and L["Shop is open. Requests are answered now."] or L["Shop is closed."], "info",
    OPEN_NOTICE_SECONDS)
end

function Session:Shift()
  if session.shift then return { from = session.shift.from, to = time() } end
  return self:LastShift()
end

function Session:LastShift()
  return ns.Stats.LatestShift(ns.db.global.stats.days)
end

function Session:Running()
  return session.shift
end

function Session:Earn(amount)
  if ns.Test.On() then return end
  local day = ns.Database.Today(true)
  ns.db.global.stats.total = ns.db.global.stats.total + amount
  day.gold = day.gold + amount
  session.gold = session.gold + amount
end

function Session:RecordSale(customer)
  if ns.Test.On() then return end
  local stats, day = ns.db.global.stats, ns.Database.Today(true)
  local tip = ns.Customers:Tip(customer)
  local stamp = time()
  touchShift(stamp)
  local visit = ns.Regulars:Record(customer, tip, stamp)
  stats.count = stats.count + 1
  stats.tips = stats.tips + tip
  day.count = day.count + 1
  day.tips = (day.tips or 0) + tip
  day.sales = day.sales or {}
  day.sales[#day.sales + 1] = {
    at = stamp, city = customer.dest, gold = customer.paid, tip = tip, pickup = customer.pickup,
    name = not customer.demo and customer.name or nil, visit = visit,
  }
  if customer.pickup then
    stats.pickups = (stats.pickups or 0) + 1
    day.pickups = (day.pickups or 0) + 1
  end
  if customer.dest then stats.cities[customer.dest] = (stats.cities[customer.dest] or 0) + 1 end
  ns.addon:SendMessage(ns.SOLD, customer, tip, visit)
end

function Session:RecordSupply(gold, value, goods)
  if ns.Test.On() then return end
  local stats, day = ns.db.global.stats, ns.Database.Today(true)
  local tip = math.max(0, gold - value)
  touchShift(time())
  stats.tips = stats.tips + tip
  day.tips = (day.tips or 0) + tip
  day.sales = day.sales or {}
  day.sales[#day.sales + 1] = {
    at = time(), kind = "supply", gold = gold, tip = tip, water = goods.water, food = goods.food,
    item = goods.items.water or goods.items.food,
  }
  self:Earn(gold)
end

function Session:PerHour()
  local seconds = session.seconds + (session.openedAt and (GetTime() - session.openedAt) or 0)
  if seconds < RATE_AFTER then return nil end
  return session.gold / seconds * HOUR
end
