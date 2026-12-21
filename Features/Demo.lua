local _, ns = ...

local L = ns.L
local Demo = {}
ns.Demo = Demo

local Customers = ns.Customers

local DAY_SECONDS = 86400
local NOTICE_SECONDS = 3600
local HISTORY_DAYS = 44
local CLOSED_DAYS = { [6] = true, [13] = true, [27] = true, [34] = true }
local CITY_WEIGHTS = { 0.54, 0.31, 0.15 }
local TIPS = { { 0.08, 1000 }, { 0.16, 500 }, { 0.18, 6000 } }
local TODAY_SALES = 23
local TODAY_OPEN = 185 * 60
local SLOT = 300
local SPLIT_AFTER = 3 * 3600
local RATE = 31200
local AD_IN = 46

local CAST = {
  { name = "Mira Dawnfield", status = "paid", share = 1 },
  { name = "Torek Ashmane", status = "paid", share = 1.25 },
  { name = "Bexa Quill", status = "joined", share = 0.5 },
  { name = "Odran Vale", status = "joined", share = 0 },
  { name = "Sefi Marrow", status = "invited", share = 0 },
  { name = "Lun Faroe", status = "lead", share = 0, offered = true, other = true },
}

local SUPPLY_EVERY = 6
local DEMO_WATER = 8079
local ORDER = { name = "Wren Sipwell", class = "DRUID", supply = { water = 2, food = 1 } }

local figures

local function random(seed)
  local state = seed
  return function()
    state = (state * 16807) % 2147483647
    return state / 2147483647
  end
end

local function pickCity(cities, roll)
  local reach = 0
  for i, key in ipairs(cities) do
    reach = reach + (CITY_WEIGHTS[i] or 0.1)
    if roll < reach then return key end
  end
  return cities[#cities]
end

local function pickTip(roll)
  for _, tip in ipairs(TIPS) do
    if roll < tip[1] then return tip[2] end
  end
  return 0
end

local function openHours(ago, stamp, roll, now)
  local parts = date("*t", stamp)
  local busy = parts.wday == 1 or parts.wday == 6 or parts.wday == 7
  local midnight = stamp - parts.hour * 3600 - parts.min * 60 - parts.sec
  local start = midnight + math.floor((15.5 + roll() * 3.5) * 12) * SLOT
  local length = math.floor((1.6 + roll() * (busy and 3.4 or 2.4)) * 12) * SLOT
  local count = math.max(4, math.floor(length / 3600 * (busy and 8.5 or 6) * (0.75 + roll() * 0.5) + 0.5))
  if ago == 0 then return now - TODAY_OPEN, TODAY_OPEN, TODAY_SALES end
  return start, length, count
end

local function demoSale(index, cities, roll)
  if index % SUPPLY_EVERY ~= 0 then return { city = pickCity(cities, roll()), gold = ns.db.profile.price } end
  local stacks = index % (SUPPLY_EVERY * 2) == 0 and 2 or 1
  return {
    kind = ns.Stats.SUPPLY, water = ns.Conjured.Items(stacks), item = DEMO_WATER,
    gold = stacks * ns.db.profile.supplyPrice,
  }
end

local function demoShifts(start, length)
  if length < SPLIT_AFTER then return { { from = start, to = start + length } } end
  local middle = start + math.floor(length / 2 / SLOT) * SLOT
  return { { from = start, to = middle }, { from = middle + 1, to = start + length } }
end

local function demoDay(ago, cities, now)
  local stamp = now - ago * DAY_SECONDS
  local roll = random(ago * 7919 + 17)
  local start, length, count = openHours(ago, stamp, roll, now)
  local times = {}
  for i = 1, count do times[i] = start + 120 + math.floor(roll() * (length - 240)) end
  table.sort(times)
  local day = { gold = 0, count = 0, tips = 0, open = length, first = start, last = start + length, sales = {} }
  day.shifts = demoShifts(start, length)
  for i, at in ipairs(times) do
    local tip = pickTip(roll())
    local sale = demoSale(i, cities, roll)
    sale.at, sale.tip, sale.gold = at, tip, sale.gold + tip
    day.sales[i] = sale
    day.count = day.count + (sale.kind and 0 or 1)
    day.gold = day.gold + sale.gold
    day.tips = day.tips + tip
  end
  return ns.Database.DayKey(stamp), day
end

local function history()
  local cities, days, now = {}, {}, time()
  for _, portal in ipairs(ns.Portals:Offered()) do cities[#cities + 1] = portal.key end
  for ago = HISTORY_DAYS, 0, -1 do
    if not CLOSED_DAYS[ago] then
      local key, day = demoDay(ago, cities, now)
      days[key] = day
    end
  end
  return days
end

local function clear()
  local queue = Customers:All()
  for i = #queue, 1, -1 do
    if queue[i].demo then Customers:Drop(queue[i]) end
  end
  local order = ns.Supplies:Find(ns.Key(ORDER.name))
  if order and order.demo then ns.Supplies:Drop(order) end
  figures = nil
  ns.Notify(nil)
end

local function stage()
  local first = ns.Portals:First()
  local second = ns.Portals:Offered()[2] or first
  local price = ns.db.profile.price
  local days = history()
  local today = days[ns.Database.DayKey()]
  figures = { days = days, gold = today.gold, count = today.count, rate = RATE, adIn = AD_IN }
  for _, role in ipairs(CAST) do
    local customer = Customers:Add(role.name, "demo")
    customer.demo = true
    customer.dest = (role.other and second or first).key
    customer.paid = math.floor(price * role.share)
    customer.offered = role.offered
    Customers:SetStatus(customer, role.status)
  end
  local order = ns.Supplies:Add(ORDER.name, "demo", ORDER.class, ORDER.supply)
  if order then order.demo = true end
  local half = ns.Money.Text(price / 2)
  local offer = string.format(L["%s offers %s"], "Bexa Quill", half)
  ns.Notify(string.format(L["%s - %s short."], offer, half), "bad", NOTICE_SECONDS)
end

function Demo:Active()
  return figures ~= nil
end

function Demo:Figures()
  return figures
end

function Demo:Toggle()
  if figures then
    clear()
    ns.Print(L["Demo off."])
  elseif not ns.Portals:Any() then
    ns.Print(L["The demo needs a character that knows a portal spell."])
  else
    stage()
    ns.Print(L["Demo on. Nothing is sent and the button casts nothing. /pshop2 demo again to end it."])
  end
  ns.Changed()
end
