local _, ns = ...

local L = ns.L
local WalkUp = ns.addon:NewModule("WalkUp", "AceEvent-3.0", "AceTimer-3.0")
ns.WalkUp = WalkUp

-- Someone trades you without asking first. Their gold is turned into stacks
-- and they are asked, in a whisper, what they want; their answer becomes an
-- order that Dispense puts into the open trade. You still click Accept.

local START_DELAY = 0.3
local SETTLE = 1.5
local SILENT_ASK = 6

local WATER = {
  water = true, waters = true, watter = true, watters = true, wather = true, watr = true, wtr = true,
  wate = true, wter = true, warer = true, wattr = true, watta = true, waterr = true, wateer = true,
  wtaer = true, watre = true, waer = true, woter = true, wotah = true, wata = true, aqua = true, agua = true,
  drink = true, drinks = true, drinkies = true, drinky = true, dring = true, drnk = true, drinkz = true,
  mana = true, manna = true, mna = true, h2o = true, beverage = true, beverages = true, hydration = true,
  refill = true, refills = true,
  woda = true, wody = true, wode = true, wodka = true, wodki = true, wodke = true, picie = true, picia = true,
  pic = true, napoj = true, napoje = true, napojow = true, popic = true, mane = true,
}
local FOOD = {
  food = true, foods = true, foood = true, fooood = true, fod = true, fud = true, foodz = true, foodd = true,
  fodd = true, foos = true, bread = true, breads = true, bred = true, breadd = true, muffin = true,
  muffins = true, muffs = true, roll = true, rolls = true, cinnamon = true, cinnamons = true,
  cinammon = true, cinamon = true, sourdough = true, pumpernickel = true, rye = true, eat = true,
  eats = true, eating = true, nom = true, noms = true, grub = true, meal = true, meals = true,
  biscuit = true, biscuits = true,
  jedzenie = true, jedzenia = true, jedzonko = true, jedzonka = true, zarcie = true, zarcia = true,
  zarelko = true, zarlo = true, zarla = true, chleb = true, chleba = true, chlebek = true, bulka = true,
  bulki = true, bulke = true, jesc = true, papu = true, zryc = true, }
local BOTH = {
  both = true, mix = true, mixed = true, mixd = true, half = true, halves = true, halfhalf = true,
  combo = true, obie = true, oba = true, obu = true, ioio = true, }
local YES = {
  yes = true, y = true, ye = true, yea = true, yeah = true, yeh = true, yep = true, yup = true, ya = true,
  yah = true, yas = true, yess = true, yesss = true, ok = true, okay = true, okey = true, okk = true,
  k = true, kk = true, sure = true, all = true, alright = true, aight = true, deal = true, perfect = true, np = true, absolutely = true,
  definitely = true, affirmative = true, bet = true,
  tak = true, jasne = true, pewnie = true, dawaj = true, spoko = true, git = true, okej = true,
}
local NO = {
  no = true, nah = true, nope = true, na = true, nop = true, noo = true, nvm = true, nevermind = true,
  tip = true, tips = true, nothing = true, cancel = true, skip = true, nty = true,
  nothx = true, notx = true, nothanks = true, naw = true,
  nie = true, niee = true, dzieki = true, starczy = true, wystarczy = true,
}
local NEGATE = {
  no = true, without = true, dont = true, ["not"] = true, nah = true, nope = true, nor = true, except = true,
  minus = true, skip = true, nie = true, bez = true,
}
local ONLY = { only = true, just = true, tylko = true }
local GENERIC = {
  conjured = true, conjures = true, conj = true, conjs = true, conjure = true, conjr = true, conjurd = true,
  consumable = true, consumables = true, consumes = true, refreshment = true, refreshments = true,
  refreshmentss = true, table = true, snack = true, snacks = true, supplies = true, supply = true,
  provisions = true, rations = true, regen = true, sustain = true, daj = true, dej = true, sprzedasz = true,
  zrob = true, zrobisz = true, }
local MORE = {
  wiecej = true, jeszcze = true, dorzuc = true,
  more = true, moar = true, mor = true, moore = true, another = true, again = true, extra = true, additional = true,
  others = true, plus = true, same = true, refill = true, restock = true, ["re"] = true, mo = true, mroe = true,
  moer = true, mre = true,
}
local WORD_NUMBERS = {
  one = 1, two = 2, three = 3, four = 4, five = 5, six = 6, single = 1, couple = 2, pair = 2,
  ['1st'] = 1, jeden = 1, jedna = 1, jedno = 1, dwa = 2, dwie = 2, trzy = 3, cztery = 4, piec = 5, szesc = 6,  
}

local state

local function on()
  local profile = ns.db.profile
  return profile.walkUp ~= false and ns.Supplies:On() and ns.Session:IsOpen() and not ns.Demo:Active()
end

local function money(copper)
  return ns.Money.Text(copper)
end

local function whisper(text)
  if state and text then ns.Messages:Whisper(state.name, ns.Templates.ChatLine(text, {})) end
end

local function current()
  local trade = ns.Trade:Current()
  if not state or not trade or not trade.name or ns.Key(trade.name) ~= state.key then return nil end
  return trade
end

local function offered()
  local amount = ns.TradeMoney()
  local trade = current()
  return amount or (trade and trade.offered) or 0
end

-- The player the text being written is for (Polish for the guild).
local speaking

local function polish()
  return speaking ~= nil and ns.Free.Polish(speaking)
end

local function phrase(key, filled)
  return ns.Messages:Line(key, filled or {}, speaking)
end

local function stacksWord(count)
  if polish() then return ns.Polish.Stacks(count) end
  return count == 1 and L["one stack"] or string.format(L["%d stacks"], count)
end

local function stacksText(count, kind)
  if count == 1 then return L[kind == "water" and "a stack of water" or "a stack of food"] end
  return string.format(L[kind == "water" and "%d stacks of water" or "%d stacks of food"], count)
end

local HALF_STACK = ns.Conjured.STACK / 2

local function kindText(count, kind, extra)
  extra = extra or 0
  if extra == HALF_STACK then
    if count <= 0 then return L[kind == "water" and "half a stack of water" or "half a stack of food"] end
    return string.format(L[kind == "water" and "%d.5 stacks of water" or "%d.5 stacks of food"], count)
  end
  if count <= 0 then return string.format(L[kind == "water" and "%d water" or "%d food"], extra) end
  local text = stacksText(count, kind)
  if extra > 0 then text = string.format(L["%s plus %d more"], text, extra) end
  return text
end

local function goodsText(water, food, extra)
  if polish() then return ns.Polish.Goods(water, food, extra) end
  extra = extra or {}
  local hasWater = water > 0 or (extra.water or 0) > 0
  local hasFood = food > 0 or (extra.food or 0) > 0
  local w = hasWater and kindText(water, "water", extra.water) or nil
  local f = hasFood and kindText(food, "food", extra.food) or nil
  if w and f then return w .. " " .. L["and"] .. " " .. f end
  return w or f or ""
end

WalkUp.Goods = goodsText

local HALF = ns.Conjured.STACK / 2

-- Whole stacks and a half their gold buys, at most a full trade.
local function fromGold(amount, price)
  -- Whole and half stacks only, never 13 pieces.
  local per = price / 2
  local items = math.min(ns.TRADE_SLOTS * ns.Conjured.STACK, math.floor(amount / per + 0.0001) * HALF)
  local stacks = math.floor(items / ns.Conjured.STACK)
  local extra = items % ns.Conjured.STACK
  return stacks, extra, amount - ns.Conjured.Value(stacks * ns.Conjured.STACK + extra, price), per
end

-- Their gold, nothing counted: it becomes that much of what they want (water
-- when they did not say), put in at once. They can still say food or a mix.
local function spendGold(kind, amount, price, order)
  local stacks, extra, rest, per = fromGold(amount, price)
  if stacks == 0 and extra == 0 then return false end
  local halves = stacks * 2 + extra / HALF
  local halfWater, halfFood = halves, 0
  if kind == "both" then
    halfWater, halfFood = math.ceil(halves / 2), math.floor(halves / 2)
  elseif kind == "food" then
    halfWater, halfFood = 0, halves
  end
  local water, food = math.floor(halfWater / 2), math.floor(halfFood / 2)
  extra = { water = halfWater % 2 * HALF, food = halfFood % 2 * HALF }
  if order then order.water, order.food, order.extra = nil, nil, nil end
  order = ns.Supplies:Add(state.name, "whisper", nil,
    { water = halfWater > 0 and water or nil, food = halfFood > 0 and food or nil, level = state.level })
  if not order then return false end
  if extra.water == 0 then extra.water = nil end
  if extra.food == 0 then extra.food = nil end
  order.extra = next(extra) and extra or nil
  order.sure = order.sure or {}
  order.sure.water, order.sure.food = halfWater > 0 or nil, halfFood > 0 or nil
  order.guess = true
  ns.Dispense:OrderChanged(order)
  state.wants, state.auto, state.checked = "order", true, amount
  local text = phrase("wuAuto", { amount = money(amount), goods = goodsText(water, food, order.extra) })
  local add = rest > 0 and halves < ns.TRADE_SLOTS * 2 and phrase("wuHalf", { more = money(per - rest) })
  local apart = ns.Portals:Any() and phrase("wuApart", { price = money(ns.db.profile.price) })
  if text and add then text = text .. " " .. add end
  if text and apart then text = text .. " " .. apart end
  whisper(text)
  ns.Log.Add("trade", state.name, "", string.format(L["walk-up trade: %s"], goodsText(water, food, order.extra)))
  ns.Changed()
  return true
end

-- They want the portal and nothing else: this trade is no longer about water.
function WalkUp.Portal(key)
  if not state or state.key ~= key then return end
  if state.timer then WalkUp:CancelTimer(state.timer) end
  state.timer, state.wants, state.auto = nil, "portal", nil
end

function WalkUp:Stop()
  if state and state.timer then self:CancelTimer(state.timer) end
  state = nil
end

local function schedule(self, method, delay)
  if state.timer then self:CancelTimer(state.timer) end
  state.timer = self:ScheduleTimer(method, delay)
end

-- What their gold buys, said once per amount.
function WalkUp:Quote()
  if not state then return end
  state.timer = nil
  if state.wants or not on() or not current() then return end
  local amount, price = offered(), ns.Supplies:Price(state.key)
  if amount <= 0 or amount == state.quoted then return end
  state.quoted = amount
  speaking = state.key
  if price <= 0 then
    state.stacks = ns.TRADE_SLOTS
    whisper(phrase("wuFree"))
    return
  end
  local stacks, extra, _, per = fromGold(amount, price)
  state.stacks, state.extra = stacks, extra
  -- They asked for a portal while the trade was open: the gold is for that.
  local customer = ns.Customers:Find(state.key)
  if customer and not ns.Customers:HasPaid(customer) and amount % ns.db.profile.price == 0 then
    return WalkUp.Portal(state.key)
  end
  -- The price of a portal, or of a few, and not a word: ask, do not guess
  -- water. Gold that is a round number of stacks too is water.
  local portals = ns.db.profile.price > 0 and amount / ns.db.profile.price or 0
  -- 40s: nearly a portal, and no round number of stacks either.
  local nearly = portals < 1 and amount > price and amount % (price / 2) ~= 0
  if (nearly or portals > 1 and portals <= 4 and portals % 1 == 0 and amount % price ~= 0) and ns.Portals:Any() then
    local text = phrase("wuEither", { amount = money(amount), price = money(ns.db.profile.price), stackPrice = money(price) })
    if text then return whisper(text) end
  end
  if amount == ns.db.profile.price and ns.Portals:Any() then
    local text = phrase("wuPortal", { amount = money(amount), options = ns.Portals:Choices() })
    if text then return whisper(text) end
  end
  if (stacks > 0 or extra > 0) and spendGold(state.kind or "water", amount, price) then return end
  local filled = {
    amount = money(amount), stackPrice = money(price), missing = money(price - amount), stacks = stacksWord(stacks),
    extra = tostring(extra), count = tostring(stacks), half = tostring(math.ceil(stacks / 2)),
    rest = tostring(math.floor(stacks / 2)),
  }
  if stacks == 0 then
    whisper(phrase("wuShort", filled))
    return
  end
  local text
  if extra > 0 then
    text = phrase("wuExtra", filled)
  elseif stacks == 1 then
    text = phrase("wuOne", filled)
  else
    text = phrase("wuMany", filled)
  end
  local rest = amount - ns.Conjured.Value(stacks * ns.Conjured.STACK + extra, price)
  local tip = rest >= per and phrase("wuTip", { tip = money(rest) })
  if text and tip then text = text .. " " .. tip end
  whisper(text)
end

-- Nothing in the trade and not a word: ask them.
function WalkUp:Ask()
  if not state then return end
  state.timer = nil
  if state.wants or state.quoted or state.asked or not on() or not current() then return end
  if offered() > 0 then return self:Quote() end
  state.asked = true
  local price = ns.Supplies:Price(state and state.key)
  speaking = state.key
  whisper(phrase("wuAsk", { stackPrice = money(price) }))
end

local STACKS = { stack = true, stacks = true, stax = true, stak = true, staks = true, stacki = true, stackow = true }
local LEVELS = { [15] = true, [25] = true, [35] = true, [45] = true, [55] = true }
local MOST = 40

local LEVEL_WORD = { lvl = true, lv = true, level = true, lev = true, l = true }

local function count(word, after)
  if not word or word == "" then return nil end
  -- "10 stacks" are ten, "40 water" is two.
  local many = tonumber(string.match(word, "^(%d+)$") or "")
  if many and after and STACKS[after] and many >= 1 and many <= MOST then return many end
  local value = tonumber(word) or tonumber(string.match(word, "^x(%d+)$") or string.match(word, "^(%d+)x$"))
  if not value then return WORD_NUMBERS[word] end
  if value <= ns.TRADE_SLOTS then return value end
  return math.ceil(value / ns.Conjured.STACK)
end

local function kindOf(word)
  if WATER[word] then return "water" end
  if FOOD[word] then return "food" end
  return nil
end

-- "water", "food", "both", "2 water 1 food", "water x3", "a stack of food", "yes", "no thanks".
local function read(text)
  if ns.Parser.WantsEnchant(text) then return nil end
  local words = {}
  local plain = ns.Parser.WithoutTimes(ns.Parser.Stacks(ns.Polish.Ascii(text)))
  -- "120 for 50": the second number is the price they offer.
  plain = string.gsub(plain, "(%d[%d%s]*%a*%s*)for%s+%d+%s*[%?%!%.]*%s*$", "%1")
  -- Money and hearts are no amounts: "ill pay 1g for 2 water", "<3".
  plain = string.gsub(plain, "[<:;]+3+", " ")
  plain = string.gsub(plain, "%f[%w]%d+%s*[gs]%f[%A]", " ")
  plain = string.gsub(plain, "%f[%w]%d+%s*silver", " ")
  plain = string.gsub(plain, "%f[%w]%d+%s*gold", " ")
  -- "wait a sec", "a lot": no amount in it.
  for _, after in ipairs({ "sec", "min", "moment", "bit", "while", "lot", "second" }) do
    plain = string.gsub(plain, "%f[%a]a " .. after, " ")
  end
  for word in string.gmatch(plain, "[%w]+") do words[#words + 1] = word end
  local said = { kinds = 0 }
  -- "2 water 1 food" puts the number first, "water 2 food 1" after: the first
  -- kind word decides which way every number is read.
  local after = false
  for at, word in ipairs(words) do
    if kindOf(word) then
      -- "water 55 plx": the level, no amount.
      local level = LEVELS[tonumber(words[at + 1] or "") or 0] and tonumber(words[at + 1]) >= 35 and not STACKS[words[at + 2] or ""]
      after = not level and not count(words[at - 1] or "") and count(words[at + 1] or "") ~= nil
      break
    end
  end
  local pending, negateAt
  local i = 1
  while i <= #words do
    local word = words[i]
    -- "no, only water" wants water: the "no" belongs to something else.
    if ONLY[word] and words[i - 1] ~= "not" then negateAt, said.only = nil, true end
    local kind = kindOf(word)
    if kind and negateAt and i - negateAt <= 2 then
      said[kind .. "No"], negateAt = true, nil
    elseif kind then
      local amount
      if after then
        amount = count(words[i + 1])
        if amount then i = i + 1 end
      else
        amount = pending
      end
      if amount then said[kind] = (said[kind] or 0) + amount else said[kind .. "Any"] = true end
      said.kinds, pending = said.kinds + 1, nil
    elseif LEVEL_WORD[word] then
      i = i + 1
    elseif string.match(word, "^%d+lv?l?$") or string.match(word, "^lv?l?%d+$")
      or LEVELS[tonumber(word) or 0] and not STACKS[words[i + 1] or ""] and (kindOf(words[i + 1] or "")
        or kindOf(words[i - 1] or "") or kindOf(words[i + 2] or "")) then
      pending = nil
    elseif word == "full" or word == "fill" then
      local after = words[i + 1] or ""
      if not STACKS[after] and after ~= "bag" and after ~= "bags" then said.full = true end
    elseif word == "a" or word == "an" then
      pending = pending or 1
    elseif count(word, words[i + 1]) then
      if pending then said.loose = pending end
      pending = count(word, words[i + 1])
    elseif word == "each" then
      said.each = true
    elseif BOTH[word] then
      said.both = true
    elseif YES[word] then
      said.yes = true
    elseif GENERIC[word] then
      said.generic = true
    elseif MORE[word] then
      said.more = true
    end
    if NO[word] then said.no = true end
    if NEGATE[word] then negateAt = i end
    i = i + 1
  end
  said.number = pending or said.loose
  if said.kinds == 0 and pending and said.loose then said.pair = { said.loose, pending } end
  if said.kinds == 0 and not said.number and not said.both and not said.yes and not said.no and not said.generic
    and not said.more and not said.full then
    return nil
  end
  return said
end

WalkUp.Read = read

-- Did they say how much? "water" no, "2 water", "60 water", "x3" yes.
function WalkUp.Counted(text)
  local said = read(text or "")
  return said ~= nil and (said.number ~= nil or said.water ~= nil or said.food ~= nil)
end

local function split(total)
  return math.ceil(total / 2), math.floor(total / 2)
end

local function decide(said)
  local budget = state.stacks and state.stacks > 0 and state.stacks or 1
  local water, food = said.water or 0, said.food or 0
  if said.kinds == 0 and said.number and said.each then
    water, food = said.number, said.number
  elseif said.kinds == 0 and said.number and said.both then
    water, food = split(math.max(2, said.number))
  elseif said.kinds == 0 then
    if said.both then
      water, food = split(math.max(2, budget))
    elseif state.kind == "food" then
      food = budget
    else
      water = budget
    end
  elseif said.waterAny and said.foodAny then
    water, food = split(math.max(2, budget))
  elseif said.waterAny then
    water = math.max(1, budget - food)
  elseif said.foodAny then
    food = math.max(1, budget - water)
  end
  while water + food > ns.TRADE_SLOTS do
    if food > water then food = food - 1 else water = water - 1 end
  end
  return water, food
end

local function short(order)
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local needed = ns.Conjured.Items(order[kind])
    if needed > 0 and ns.Stock.Count(ns.Conjure.Promise(order, kind)) < needed then return true end
  end
  return false
end

local function confirm(order, water, food)
  speaking = order.key
  local goods = goodsText(water, food, order.extra)
  local total, amount = ns.Supplies:Value(order), offered()
  local filled = { goods = goods, total = money(total), missing = money(math.max(0, total - amount)) }
  local text = phrase((total <= 0 or amount >= total) and "wuReady" or "wuAddMore", filled)
  local wait = short(order) and phrase("conjureWait")
  if text and wait then text = text .. " " .. wait end
  whisper(text)
end

-- A new count for an order that already exists: "x3", "make it 2", "2 water 1 food".
-- Only what they name changes; a bare number changes the one kind they ordered.
function WalkUp.Change(order, said, msg)
  local water, food = order.water or 0, order.food or 0
  if said.kinds == 0 then
    if not said.number or said.both or said.each then return false end
    if water > 0 and food > 0 then return false end
    local amount = math.min(ns.TRADE_SLOTS, said.number)
    if said.more then
      if food > 0 then food = food + amount else water = water + amount end
    elseif food > 0 then
      food = amount
    else
      water = amount
    end
  else
    if said.water then water = said.water elseif said.waterAny and water == 0 then water = 1 end
    if said.food then food = said.food elseif said.foodAny and food == 0 then food = 1 end
  end
  while water + food > ns.TRADE_SLOTS do
    if food > water then food = food - 1 else water = water - 1 end
  end
  if water + food == 0 then return false end
  if water == (order.water or 0) and food == (order.food or 0) then return "same" end
  order.water, order.food, order.extra = nil, nil, nil
  local updated = ns.Supplies:Add(order.name, "whisper", msg and msg.class,
    { water = water > 0 and water or nil, food = food > 0 and food or nil })
  if not updated then return false end
  ns.Log.Add("whisper", order.name, msg and msg.text or "",
    string.format(L["order changed: %s"], goodsText(water, food)))
  ns.Changed()
  return true
end

-- The conversation outside a trade. It goes on until it is known what they
-- want (water, food or both) and how many stacks of each; then the order is
-- confirmed. order.sure holds the kinds whose count they gave themselves.
local OTHER = { water = "food", food = "water" }

local function stacks(count, kind)
  return count == 1 and L[kind == "water" and "a stack of water" or "a stack of food"]
    or string.format(L[kind == "water" and "%d stacks of water" or "%d stacks of food"], count)
end

local function kindName(kind)
  if polish() then return ns.Polish.Kind(kind) end
  return kind == "water" and L["water"] or L["food"]
end

local function hello(order)
  local water, food = (order.water or 0) > 0, (order.food or 0) > 0
  local key = (water and not food) and "helloWater" or (food and not water) and "helloFood" or "helloBoth"
  return phrase(key, { stackPrice = money(ns.Supplies:Price(order.key)) })
end

local function counts(order)
  return order.water or 0, order.food or 0
end

local function store(order, water, food)
  local wantWater, wantFood = water, food
  while water + food > ns.TRADE_SLOTS do
    if food > water then food = food - 1 else water = water - 1 end
  end
  order.water, order.food, order.extra = nil, nil, nil
  -- More than one trade holds: the rest comes in a second one.
  order.later = (wantWater > water or wantFood > food) and { water = wantWater - water, food = wantFood - food } or nil
  ns.Supplies:Add(order.name, "whisper", order.class,
    { water = water > 0 and water or nil, food = food > 0 and food or nil })
  ns.Changed()
end
WalkUp.Store = store

-- What they said, put into the order. Returns false when it told nothing new.
local function apply(order, said)
  local sure = order.sure
  local water, food = counts(order)
  local now = { water = water, food = food }
  local named = {}
  if said.pair and water > 0 and food > 0 then
    -- "2 and 1": in the order they were asked, water first. Asked if right.
    now.water, now.food = math.min(MOST, said.pair[1]), math.min(MOST, said.pair[2])
    sure.water, sure.food, order.check, order.askKind = true, true, true, nil
    store(order, now.water, now.food)
    return true
  end
  if said.full then
    local both = said.both or said.waterAny and said.foodAny or said.kinds == 0 and water > 0 and food > 0
    if both then
      now.water, now.food, sure.water, sure.food = 3, 3, true, true
    elseif said.foodAny or said.kinds == 0 and food > 0 then
      now.water, now.food, sure.food = 0, ns.TRADE_SLOTS, true
    elseif said.waterAny or water > 0 then
      now.water, now.food, sure.water = ns.TRADE_SLOTS, 0, true
    else
      order.total = ns.TRADE_SLOTS
    end
    order.askKind = nil
    store(order, now.water, now.food)
    return true
  end
  if said.both and said.number and said.kinds == 0 then
    now.water, now.food = math.ceil(said.number / 2), math.floor(said.number / 2)
    sure.water, sure.food, order.askKind = true, now.food > 0 or nil, nil
    store(order, now.water, now.food)
    return true
  end
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if said[kind .. "No"] then
      now[kind], sure[kind], named[kind] = 0, nil, true
    elseif said[kind] then
      local amount = said.more and sure[kind] and now[kind] + said[kind] or said[kind]
      now[kind], sure[kind], named[kind] = math.min(MOST, amount), true, true
    elseif said[kind .. "Any"] then
      named[kind] = true
      if said.more and now[kind] > 0 and not said.number then order.askMore = kind end
      if now[kind] == 0 then
        now[kind] = order.total or 1
        sure[kind] = order.total ~= nil or nil
        order.total = nil
      end
    end
  end
  if said.only and ns.Counter.Plain(order.key) then
    if (said.water or said.waterAny) and not (said.food or said.foodAny) then now.food, sure.food, named.food = 0, nil, true end
    if (said.food or said.foodAny) and not (said.water or said.waterAny) then now.water, sure.water, named.water = 0, nil, true end
  end
  local other = order.askedOther
  if other and not named[other] then
    if said.yes and said.kinds == 0 and not said.number then
      now[other], named[other] = 1, true
    elseif said.no and now[other] == 0 then
      order.askedOther = nil
    end
  end
  if said.both and now.water == 0 then now.water, named.water = 1, true end
  if said.both and now.food == 0 then now.food, named.food = 1, true end
  if said.more and not said.number and said.kinds == 0 then
    local active = now.water > 0 and now.food == 0 and "water" or now.food > 0 and now.water == 0 and "food" or nil
    order.askMore = active or "any"
  end
  if said.number and said.kinds == 0 and order.askKind and order.askKind ~= "both" and not said.each and not said.more then
    local kind = order.askKind
    now[kind], sure[kind] = math.min(MOST, said.number), true
    order.askKind, said.number = nil, nil
  end
  if said.number and (said.more or order.askMore) and said.kinds == 0 then
    local amount = math.min(MOST, said.number)
    local kind = order.askMore ~= "any" and order.askMore
      or (now.food > 0 and now.water == 0 and "food") or "water"
    now[kind], sure[kind] = (sure[kind] and now[kind] or 0) + amount, true
    order.askMore = nil
    said.number = nil
  end
  if said.number then
    local amount = math.min(MOST, said.number)
    local open, active = {}, {}
    for _, kind in ipairs(ns.Conjured.KINDS) do
      if now[kind] > 0 and not (said[kind] or said[kind .. "No"]) then
        active[#active + 1] = kind
        if not sure[kind] then open[#open + 1] = kind end
      end
    end
    if said.each and #active > 0 then
      for _, kind in ipairs(active) do now[kind], sure[kind] = amount, true end
    elseif #open == 1 or (#open == 0 and #active == 1) then
      local kind = open[1] or active[1]
      now[kind], sure[kind] = amount, true
    elseif #active == 0 then
      order.total = amount
    else
      order.split = amount
    end
  end
  if said.yes or said.no then order.askedOther = order.askedOther and nil end
  store(order, now.water, now.food)
  return true
end

-- The next thing to ask, or nil once everything is known.
local function question(order)
  local water, food = counts(order)
  local sure = order.sure
  if order.askMore then
    if order.askMore == "any" then return phrase("askMoreAny") end
    return phrase("askMore", { kind = kindName(order.askMore) })
  end
  if water == 0 and food == 0 then
    if order.total then
      return phrase("askKindTotal", { count = tostring(order.total) })
    end
    return phrase("askWhat")
  end
  if order.split then
    local total = order.split
    order.split = nil
    return phrase("askSplit", { count = tostring(total), half = tostring(math.ceil(total / 2)),
      rest = tostring(math.floor(total / 2)) })
  end
  local unsureWater, unsureFood = water > 0 and not sure.water, food > 0 and not sure.food
  if unsureWater and unsureFood then
    return phrase("askBoth")
  end
  local kind = unsureWater and "water" or unsureFood and "food" or nil
  if not kind then return nil end
  local other = OTHER[kind]
  if not order.talked and (order[other] or 0) == 0 then
    order.askedOther = other
    return phrase("askOneOther", { kind = kindName(kind), other = kindName(other) })
  end
  return phrase("askOne", { kind = kindName(kind) })
end

local function say(order, text)
  if text then ns.Messages:Whisper(order.name, ns.Templates.ChatLine(text, {})) end
end

local function answer(order, offer, text)
  if ns.Counter.Plain(order.key) then return ns.Counter.Reply(order, { offer = offer, text = text }) end
  speaking = order.key
  local ask = question(order)
  local first = not order.talked
  order.talked = true
  if ask then
    local greet = first and hello(order)
    say(order, greet and (greet .. " " .. ask) or ask)
    return
  end
  if not offer then
    order.agreed = true
    ns.Supplies:Invite(order)
  end
  local customer = ns.Customers:Find(order.key)
  if customer and ns.Messages:Together(customer) then return end
  local water, food = counts(order)
  local goods = goodsText(water, food, order.extra)
  local total = ns.Supplies:Value(order)
  say(order, phrase(offer and "orderOffer" or "orderSure", { goods = goods, total = money(total) }))
end

-- First contact: their own words decide what is still to ask. offer is for
-- someone found in public chat, who did not whisper you.
-- Their first words, put into the order: which counts they gave themselves.
function WalkUp.Note(order, text)
  order.sure = order.sure or {}
  local said = read(text or "")
  if not said then return end
  -- Nothing to add to yet: "1 more" is one.
  said.more = nil
  if ns.Counter.Plain(order.key) and (said.full or said.both and said.number or said.kinds > 0) then
    local water, food = counts(order)
    if said.waterAny and water == 0 or said.water then order.water = math.max(1, water) end
    if said.foodAny and food == 0 or said.food then order.food = math.max(1, food) end
    if said.full or said.water or said.food or said.waterNo or said.foodNo or said.both and said.number then
      apply(order, said)
      return
    end
  end
  local water, food = counts(order)
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if said[kind] then order.sure[kind] = true end
  end
  if said.number and not said.water and not said.food then
    local active = (water > 0 and 1 or 0) + (food > 0 and 1 or 0)
    if active == 1 then
      order.sure[water > 0 and "water" or "food"] = true
      if ns.Counter.Plain(order.key) then
        store(order, water > 0 and said.number or 0, food > 0 and said.number or 0)
      end
    end
    if active == 0 then order.total = math.min(ns.TRADE_SLOTS, said.number) end
  end
  if said.waterNo and water > 0 or said.foodNo and food > 0 then
    store(order, said.waterNo and 0 or water, said.foodNo and 0 or food)
  end
end

function WalkUp.Talk(order, text, offer)
  if not order then return end
  WalkUp.Note(order, text)
  answer(order, offer, text)
end

-- A whisper from someone with an order, outside a trade.
-- You wrote to them yourself (panel or chat box) in the last 30 minutes.
local HAND_SECONDS = 1800
local function handOn(key)
  local talk = ns.Talk and ns.Talk.Get and ns.Talk.Get(key)
  if not talk then return false end
  local last = math.max(talk.panelAt or 0, talk.chatAt or 0)
  return last > 0 and time() - last < HAND_SECONDS
end

WalkUp.HandOn = handOn

local function orderLine(order)
  return (order.water or order.food) and goodsText(order.water or 0, order.food or 0) or L["not decided yet"]
end

function WalkUp:ChangeOrder(msg)
  if state and msg.key == state.key then return false end
  if not ns.Supplies:On() then return false end
  local order = ns.Supplies:Find(msg.key)
  if not order then return false end
  local said = read(msg.text)
  if not said then return false end
  local customer = ns.Customers:Find(msg.key)
  local parsed = ns.Parser.Parse(msg.text)
  local portal = customer ~= nil or parsed.dest ~= nil
  -- Talk about a portal only: the portal side answers it.
  local bare = said.kinds == 0 and said.number and not parsed.dest and not parsed.portal and not ns.Chat.PartySize(msg.text)
  local open = ns.Counter.Plain(msg.key) and bare and ((order.water or 0) == 0 or (order.food or 0) == 0 or said.each or said.pair)
  if portal and said.kinds == 0 and not order.askKind and not open then return false end
  if parsed.supply and (parsed.supply.level or parsed.supply.levels) and said.kinds == 0 then return false end
  order.sure = order.sure or {}
  order.class = order.class or msg.class
  apply(order, said)
  msg.ordered = true
  ns.Log.Add("whisper", msg.sender, msg.text, string.format(L["order changed: %s"], orderLine(order)))
  -- You took over the talk: the order follows it, but you do the answering.
  if handOn(msg.key) then return not portal end
  answer(order, nil, msg.text)
  return not portal
end

-- What you yourself write to someone with an order, from the panel or the
-- chat box: amounts you name go into the order, and a question you ask
-- ("how much water?") makes their next bare number count for that kind.
local EXPLAINS = { "ad+o+n", "%f[%a]bot%f[%A]", "%f[%a]bug", "thought", "tough%s+y?o?u", "my bad", "you gave", "%f[%a]u gave",
  "%d%d%d%d", "%f[%a]ppl", "people", "take%s+time", "takes%s+time", "moment", "%f[%a]busy" }
local function explains(text)
  local lower = string.lower(text)
  for _, pattern in ipairs(EXPLAINS) do if string.find(lower, pattern) then return true end end
  return false
end

local ASKING = { how = true, many = true, much = true, ile = true }
function WalkUp.Mine(to, text)
  if not to or not text or not ns.Supplies:On() then return end
  local order = ns.Supplies:Find(ns.Key(to))
  if not order then return end
  -- "You gave 40 so my addon thought you need water": that explains, orders nothing.
  if explains(text) then return end
  local said = read(text)
  if not said then return end
  local asking = string.find(text, "%?") ~= nil
  for word in string.gmatch(string.lower(text), "[%w]+") do
    if ASKING[word] then asking = true end
  end
  order.sure = order.sure or {}
  if asking and not said.water and not said.food then
    order.askKind = (said.foodAny and not said.waterAny) and "food" or "water"
    return
  end
  if said.water or said.food or said.waterNo or said.foodNo then
    local now = { water = order.water or 0, food = order.food or 0 }
    for _, kind in ipairs(ns.Conjured.KINDS) do
      if said[kind] then now[kind], order.sure[kind] = math.min(ns.TRADE_SLOTS, said[kind]), true end
      if said[kind .. "No"] then now[kind], order.sure[kind] = 0, nil end
    end
    order.askKind = nil
    store(order, now.water, now.food)
    ns.Log.Add("whisper", to, text, string.format(L["order changed: %s"], orderLine(order)))
  end
end

-- Party or raid chat: the same talk, answered by whisper. An order of what
-- they bought last time when they only say "more".
function WalkUp:OnGroupChat(msg)
  if not ns.Supplies:On() or not ns.Session:IsOpen() or msg.class == "MAGE" then return false end
  local said = read(msg.text)
  if not said then return false end
  if state and msg.key == state.key and current() then return self:OnWhisper(msg) end
  if ns.Supplies:Find(msg.key) then return self:ChangeOrder(msg) end
  if ns.Parser.Parse(msg.text).dest then return false end
  local supply = {}
  if said.water or said.waterAny then supply.water = said.water or 1 end
  if said.food or said.foodAny then supply.food = said.food or 1 end
  if not supply.water and not supply.food then
    local last = ns.Supplies.LastKind(msg.key)
    if said.more and last then
      supply[last] = said.number or 1
    elseif not said.generic then
      return false
    end
  end
  local order = ns.Supplies:Add(msg.sender, "whisper", msg.class, supply)
  if not order then return false end
  order.said, order.class = msg.text, order.class or msg.class
  ns.Log.Add("group", msg.sender, msg.text, L["food and water order"])
  WalkUp.Talk(order, msg.text)
  ns.Changed()
  return true
end

-- /say from someone standing by you, already in a deal with you: an order, a
-- trade, or bought before ("2 more").
function WalkUp:OnNearby(msg)
  if not ns.Supplies:On() or not ns.Session:IsOpen() then return false end
  local dealing = (state and state.key == msg.key) or ns.Supplies:Find(msg.key) or ns.Supplies.LastKind(msg.key)
    or ns.Customers:Find(msg.key) or ns.Supplies.InTrade(msg.key)
  if not dealing then return false end
  return self:OnGroupChat(msg)
end

-- "hi, got any conjured stuff?": food or water, but not which.
function WalkUp:Generic(msg)
  if ns.Customers:Find(msg.key) or ns.Supplies:Find(msg.key) or not ns.Supplies:On() then return false end
  if msg.class == "MAGE" then return false end
  local said = read(msg.text)
  if not said or not said.generic or said.kinds > 0 then return false end
  if ns.Parser.Parse(msg.text).dest then return false end
  local order = ns.Supplies:Add(msg.sender, "whisper", msg.class, {})
  if not order then return false end
  order.said = msg.text
  ns.Log.Add("whisper", msg.sender, msg.text, L["food and water order"])
  WalkUp.Talk(order, msg.text)
  ns.Changed()
  return true
end

-- From Chat: true when the whisper was the answer to our question.
function WalkUp:OnWhisper(msg)
  if not state or msg.key ~= state.key or not on() or not current() then return false end
  speaking = state.key
  local said = read(msg.text)
  if not said then return false end
  if said.kinds == 0 and ns.Parser.Parse(msg.text).dest then return false end
  local existing = ns.Supplies:Find(state.key)
  if existing and state.auto and not said.number and not said.water and not said.food
    and (said.foodAny or said.both or said.waterAny) then
    local total = (existing.water or 0) + (existing.food or 0)
    local kind = (said.both or (said.foodAny and said.waterAny)) and "both" or said.foodAny and "food" or "water"
    if spendGold(kind, offered(), ns.Supplies:Price(state.key), existing) then return true end
  end
  if existing and said.more and not said.number and said.kinds == 0 then
    state.addMore = true
    local kind = (existing.food or 0) > 0 and (existing.water or 0) == 0 and "food" or "water"
    whisper(phrase("askMore", { kind = kindName(kind) }))
    return true
  end
  if state.addMore and said.number and said.kinds == 0 then said.more, state.addMore = true, nil end
  if existing and state.more and (said.yes or said.kinds > 0 or said.both) and not said.number
    and not said.water and not said.food then
    local more = state.more
    state.more = nil
    local water, food = existing.water or 0, existing.food or 0
    if said.both or (said.waterAny and said.foodAny) then
      water, food = water + math.ceil(more / 2), food + math.floor(more / 2)
    elseif said.foodAny then
      food = food + more
    else
      water = water + more
    end
    local extra = existing.extra
    existing.water, existing.food = nil, nil
    ns.Supplies:Add(existing.name, "whisper", msg.class,
      { water = water > 0 and water or nil, food = food > 0 and food or nil })
    existing.extra = extra
    ns.Dispense:OrderChanged(existing)
    state.wants, state.checked = "order", offered()
    confirm(existing, water, food)
    ns.Log.Add("trade", msg.sender, msg.text, string.format(L["order changed: %s"], goodsText(water, food, extra)))
    ns.Changed()
    return true
  end
  if existing and state.more and said.no then
    state.more = nil
    if offered() > ns.Supplies:Value(existing) then whisper(phrase("noThanksTip")) end
    return true
  end
  -- A bare "yes" to what is going in already changes nothing.
  if existing and said.yes and said.kinds == 0 and not said.number and not said.both and not said.more then
    return true
  end
  if existing and WalkUp.Change(existing, said, msg) then
    state.wants = "order"
    confirm(existing, existing.water or 0, existing.food or 0)
    return true
  end
  if said.kinds == 0 and said.number and not said.both and not said.each then
    state.stacks = math.min(ns.TRADE_SLOTS, said.number)
    whisper(phrase("gotStacks", { stacks = stacksWord(state.stacks) }))
    return true
  end
  if said.no and said.kinds == 0 and not said.yes then
    state.wants = "none"
    if offered() > 0 then whisper(phrase("noThanksTip")) end
    ns.Log.Add("trade", msg.sender, msg.text, L["walk-up trade: no food or water"])
    return true
  end
  local water, food = decide(said)
  if water + food == 0 then return false end
  local order = ns.Supplies:Find(state.key)
  if order then order.water, order.food, order.extra = nil, nil, nil end
  order = ns.Supplies:Add(state.name, "whisper", msg.class,
    { water = water > 0 and water or nil, food = food > 0 and food or nil, level = state.level })
  if not order then return false end
  local counted = said.water or said.food or said.number
  if not counted and (state.extra or 0) > 0 then
    local kind = (food > water) and "food" or "water"
    order.extra = { [kind] = state.extra }
    ns.Dispense:OrderChanged(order)
  end
  state.wants = "order"
  if state.timer then self:CancelTimer(state.timer) end
  state.timer = nil
  confirm(order, water, food)
  ns.Log.Add("trade", msg.sender, msg.text, string.format(L["walk-up trade: %s"], goodsText(water, food, order.extra)))
  ns.Changed()
  return true
end

-- Not a word, only gold: what their class can use. No mana, no water.
local DRY = { WARRIOR = true, ROGUE = true }

local function kindFor()
  local ok, _, class = pcall(UnitClass, "NPC")
  if ok and ns.Text(class) and DRY[class] and ns.Supplies:Sells("food") then return "food" end
  return ns.Supplies:Sells("water") and "water" or "food"
end

function WalkUp:Start()
  local trade = ns.Trade:Current()
  if not trade or not trade.name or not on() then return end
  local key = ns.Key(trade.name)
  if ns.Tavern.Owns(key) then return end
  if ns.Customers:Find(key) or ns.Group:IsBlocked(key) or not ns.Test.Allows(key) then return end
  if ns.Shelf.Trading(key) then
    ns.Changed()
    return
  end
  if ns.Supplies:Find(key) then
    -- They ordered before trading: only their gold is watched.
    state = { name = trade.name, key = key, level = trade.level, wants = "order" }
    if offered() > 0 then schedule(self, "Recheck", SETTLE) end
    return
  end
  state = { name = trade.name, key = key, level = trade.level, kind = kindFor() }
  if offered() > 0 then
    schedule(self, "Quote", SETTLE)
  else
    schedule(self, "Ask", SILENT_ASK)
  end
end

function WalkUp:TRADE_SHOW()
  self:Stop()
  self:ScheduleTimer("Start", START_DELAY)
end

function WalkUp:TRADE_MONEY_CHANGED()
  if not state then return end
  if state.wants == "order" then
    schedule(self, "Recheck", SETTLE)
  elseif not state.wants then
    schedule(self, "Quote", SETTLE)
  end
end

-- Their gold against their order, once it settles: too little, or enough for
-- more stacks (then they are asked which).
function WalkUp:Recheck()
  if not state then return end
  state.timer = nil
  if not on() or not current() then return end
  speaking = state.key
  local order = ns.Supplies:Find(state.key)
  local price = ns.Supplies:Price(state and state.key)
  if not order or price <= 0 then return end
  local amount = offered()
  if amount <= 0 or amount == state.checked then return end
  state.checked = amount
  -- Water was only a guess, and now it is a portal customer with the price of one.
  local customer = ns.Customers:Find(state.key)
  if state.auto and customer and not ns.Customers:HasPaid(customer) and amount == ns.Customers:Owed(customer) then
    ns.Supplies:Empty(order)
    return WalkUp.Portal(state.key)
  end
  local sure = order.sure or {}
  local counted = (order.water and sure.water) or (order.food and sure.food)
  if state.auto or not counted then
    local hasWater, hasFood = ns.Supplies.Items(order, "water") > 0, ns.Supplies.Items(order, "food") > 0
    local kind = hasWater and hasFood and "both" or hasFood and "food" or "water"
    if spendGold(kind, amount, price, order) then return end
  end
  local value = ns.Supplies:Value(order)
  local goods = goodsText(order.water or 0, order.food or 0, order.extra)
  if amount < value then
    if value - amount <= ns.SMALL_CHANGE then return end
    if ns.Counter.Plain(state.key) then
      ns.Counter.TellShort(state.name, amount, value)
      ns.Trade:Nag()
      return
    end
    whisper(phrase("orderShort", { goods = goods, total = money(value), missing = money(value - amount) }))
    return
  end
  local room = ns.TRADE_SLOTS - ns.Supplies:Stacks(order)
  local more = math.min(room, math.floor((amount - value) / price))
  if more <= 0 then return end
  -- More orders than water: no more of it for anyone.
  if ns.Conjure.Rush() then
    whisper(phrase("noMore", { amount = money(amount), goods = goods, total = money(value) }))
    return
  end
  state.more = more
  whisper(phrase("tradeMore", { amount = money(amount), stacks = stacksWord(more) }))
end

-- They put gold in without a word and it is about to become food or water.
function WalkUp:Deciding()
  return state ~= nil and not state.wants and state.timer ~= nil and state.quoted == nil and offered() > 0
    and current() ~= nil
end

function WalkUp:Active(key)
  return state ~= nil and state.key == key
end

function WalkUp:OnEnable()
  self:RegisterEvent("TRADE_SHOW")
  self:RegisterEvent("TRADE_MONEY_CHANGED")
  self:RegisterEvent("TRADE_CLOSED", "Stop")
  self:RegisterEvent("TRADE_REQUEST_CANCEL", "Stop")
end
