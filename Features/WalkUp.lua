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
}
local FOOD = {
  food = true, foods = true, foood = true, fooood = true, fod = true, fud = true, foodz = true, foodd = true,
  fodd = true, foos = true, bread = true, breads = true, bred = true, breadd = true, muffin = true,
  muffins = true, muffs = true, roll = true, rolls = true, cinnamon = true, cinnamons = true,
  cinammon = true, cinamon = true, sourdough = true, pumpernickel = true, rye = true, eat = true,
  eats = true, eating = true, nom = true, noms = true, grub = true, meal = true, meals = true,
  biscuit = true, biscuits = true, }
local BOTH = {
  both = true, mix = true, mixed = true, mixd = true, half = true, halves = true, halfhalf = true,
  combo = true, }
local YES = {
  yes = true, y = true, ye = true, yea = true, yeah = true, yeh = true, yep = true, yup = true, ya = true,
  yah = true, yas = true, yess = true, yesss = true, ok = true, okay = true, okey = true, okk = true,
  k = true, kk = true, sure = true, all = true, alright = true, aight = true, deal = true, perfect = true, np = true, absolutely = true,
  definitely = true, affirmative = true, bet = true,
}
local NO = {
  no = true, nah = true, nope = true, na = true, nop = true, noo = true, nvm = true, nevermind = true,
  tip = true, tips = true, nothing = true, cancel = true, skip = true, nty = true,
  nothx = true, notx = true, nothanks = true, naw = true,
}
local NEGATE = {
  no = true, without = true, dont = true, ["not"] = true, nah = true, nope = true, nor = true, except = true,
  minus = true, skip = true,
}
local GENERIC = {
  conjured = true, conjures = true, conj = true, conjs = true, conjure = true, conjr = true, conjurd = true,
  consumable = true, consumables = true, consumes = true, refreshment = true, refreshments = true,
  refreshmentss = true, table = true, snack = true, snacks = true, supplies = true, supply = true,
  provisions = true, rations = true, regen = true, sustain = true, }
local WORD_NUMBERS = {
  one = 1, two = 2, three = 3, four = 4, five = 5, six = 6, single = 1, couple = 2, pair = 2,
  ['1st'] = 1,  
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

local function stacksText(count, kind)
  if count == 1 then return L[kind == "water" and "a stack of water" or "a stack of food"] end
  return string.format(L[kind == "water" and "%d stacks of water" or "%d stacks of food"], count)
end

local function kindText(count, kind, extra)
  extra = extra or 0
  if count <= 0 then return string.format(L[kind == "water" and "%d water" or "%d food"], extra) end
  local text = stacksText(count, kind)
  if extra > 0 then text = string.format(L["%s plus %d more"], text, extra) end
  return text
end

local function goodsText(water, food, extra)
  extra = extra or {}
  local hasWater = water > 0 or (extra.water or 0) > 0
  local hasFood = food > 0 or (extra.food or 0) > 0
  local w = hasWater and kindText(water, "water", extra.water) or nil
  local f = hasFood and kindText(food, "food", extra.food) or nil
  if w and f then return w .. " " .. L["and"] .. " " .. f end
  return w or f or ""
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
  local amount, price = offered(), ns.Supplies:Price()
  if amount <= 0 or amount == state.quoted then return end
  state.quoted = amount
  if price <= 0 then
    state.stacks = ns.TRADE_SLOTS
    whisper(L["Hi, thank you! Would you like water, food or a mix? Just tell me how many stacks of each."])
    return
  end
  local per = price / ns.Conjured.STACK
  local items = math.min(ns.TRADE_SLOTS * ns.Conjured.STACK, math.floor(amount / per + 0.0001))
  local stacks = math.floor(items / ns.Conjured.STACK)
  local extra = stacks > 0 and stacks < ns.TRADE_SLOTS and items % ns.Conjured.STACK or 0
  state.stacks, state.extra = stacks, extra
  if stacks == 0 then
    whisper(string.format(L["Hi! A stack of 20 is %s, so %s is a little short for one. Add %s and tell me: water or food?"],
      money(price), money(amount), money(price - amount)))
    return
  end
  local text
  if extra > 0 then
    local whole = stacks == 1 and L["one stack"] or string.format(L["%d stacks"], stacks)
    text = string.format(L["Hi! %s gets you %s and %d more (%s per stack of 20). Water, food or a mix?"],
      money(amount), whole, extra, money(price))
  elseif stacks == 1 then
    text = string.format(L["Hi! %s gets you one stack of 20. Would you like water or food?"], money(amount))
  else
    text = string.format(L["Hi! %s gets you %d stacks (20 each, %s a stack). Water, food or a mix? For example \"%d water %d food\"."],
      money(amount), stacks, money(price), math.ceil(stacks / 2), math.floor(stacks / 2))
  end
  local rest = amount - ns.Conjured.Value(stacks * ns.Conjured.STACK + extra, price)
  if rest >= per then text = text .. " " .. string.format(L["The extra %s counts as a tip, thank you!"], money(rest)) end
  whisper(text)
end

-- Nothing in the trade and not a word: ask them.
function WalkUp:Ask()
  if not state then return end
  state.timer = nil
  if state.wants or state.quoted or state.asked or not on() or not current() then return end
  if offered() > 0 then return self:Quote() end
  state.asked = true
  local price = ns.Supplies:Price()
  if price <= 0 then
    whisper(L["Hi! Looking for conjured water or food? It's free, tips welcome. How many stacks of each would you like?"])
  else
    whisper(string.format(L["Hi! Looking for conjured water or food? It's %s for a stack of 20. How many stacks of each would you like? For example \"2 water 1 food\"."],
      money(price)))
  end
end

local LEVEL_WORD = { lvl = true, lv = true, level = true, lev = true, l = true }

local function count(word)
  if not word or word == "" then return nil end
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
  local words = {}
  for word in string.gmatch(string.lower(text), "[%w]+") do words[#words + 1] = word end
  local said = { kinds = 0 }
  -- "2 water 1 food" puts the number first, "water 2 food 1" after: the first
  -- kind word decides which way every number is read.
  local after = false
  for at, word in ipairs(words) do
    if kindOf(word) then
      after = not count(words[at - 1] or "") and count(words[at + 1] or "") ~= nil
      break
    end
  end
  local pending, negateAt
  local i = 1
  while i <= #words do
    local word = words[i]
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
    elseif string.match(word, "^%d+lv?l?$") or string.match(word, "^lv?l?%d+$") then
      pending = nil
    elseif word == "a" or word == "an" then
      pending = pending or 1
    elseif count(word) then
      if pending then said.loose = pending end
      pending = count(word)
    elseif word == "each" then
      said.each = true
    elseif BOTH[word] then
      said.both = true
    elseif YES[word] then
      said.yes = true
    elseif GENERIC[word] then
      said.generic = true
    end
    if NO[word] then said.no = true end
    if NEGATE[word] then negateAt = i end
    i = i + 1
  end
  said.number = pending or said.loose
  if said.kinds == 0 and not said.number and not said.both and not said.yes and not said.no and not said.generic then
    return nil
  end
  return said
end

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
    if said.both then water, food = split(math.max(2, budget)) else water = budget end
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
  local price = ns.Supplies:Price()
  local goods = goodsText(water, food, order.extra)
  if price <= 0 then
    whisper(string.format(L["Great, %s coming right up. Accept when you're ready!"], goods))
    return
  end
  local total, amount = ns.Supplies:Value(order), offered()
  local text
  if amount >= total then
    text = string.format(L["Great, %s coming right up. That's %s, accept when you're ready!"], goods, money(total))
  else
    text = string.format(L["Great, %s is %s. Please add %s and accept."], goods, money(total), money(total - amount))
  end
  if short(order) then text = text .. " " .. L["Give me a moment to conjure it."] end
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
    if food > 0 then food = amount else water = amount end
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
  return kind == "water" and L["water"] or L["food"]
end

local function priceLine(order)
  local water, food = (order.water or 0) > 0, (order.food or 0) > 0
  local price = ns.Supplies:Price()
  local what = (water and not food) and L["Water is"] or (food and not water) and L["Food is"] or L["Water and food are"]
  if price <= 0 then return string.format(L["%s free, tips welcome."], what) end
  return string.format(L["%s %s per stack of 20."], what, money(price))
end

local function counts(order)
  return order.water or 0, order.food or 0
end

local function store(order, water, food)
  while water + food > ns.TRADE_SLOTS do
    if food > water then food = food - 1 else water = water - 1 end
  end
  order.water, order.food, order.extra = nil, nil, nil
  ns.Supplies:Add(order.name, "whisper", order.class,
    { water = water > 0 and water or nil, food = food > 0 and food or nil })
  ns.Changed()
end

-- What they said, put into the order. Returns false when it told nothing new.
local function apply(order, said)
  local sure = order.sure
  local water, food = counts(order)
  local now = { water = water, food = food }
  local named = {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if said[kind .. "No"] then
      now[kind], sure[kind], named[kind] = 0, nil, true
    elseif said[kind] then
      now[kind], sure[kind], named[kind] = math.min(ns.TRADE_SLOTS, said[kind]), true, true
    elseif said[kind .. "Any"] then
      named[kind] = true
      if now[kind] == 0 then
        now[kind] = order.total or 1
        sure[kind] = order.total ~= nil or nil
        order.total = nil
      end
    end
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
  if said.number then
    local amount = math.min(ns.TRADE_SLOTS, said.number)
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
  if water == 0 and food == 0 then
    if order.total then
      return string.format(L["%d stacks of water or food?"], order.total)
    end
    return L["Do you want water, food or both, and how many stacks?"]
  end
  if order.split then
    local total = order.split
    order.split = nil
    return string.format(L["How many of the %d are water and how many food? For example \"%d water %d food\"."],
      total, math.ceil(total / 2), math.floor(total / 2))
  end
  local unsureWater, unsureFood = water > 0 and not sure.water, food > 0 and not sure.food
  if unsureWater and unsureFood then
    return L["How many stacks of water and how many of food? For example \"2 water 1 food\"."]
  end
  local kind = unsureWater and "water" or unsureFood and "food" or nil
  if not kind then return nil end
  local other = OTHER[kind]
  if not order.talked and (order[other] or 0) == 0 then
    order.askedOther = other
    return string.format(L["How many stacks of %s? Want %s too?"], kindName(kind), kindName(other))
  end
  return string.format(L["How many stacks of %s?"], kindName(kind))
end

local function say(order, text)
  ns.Messages:Whisper(order.name, ns.Templates.ChatLine(text, {}))
end

local function answer(order, offer)
  local ask = question(order)
  local first = not order.talked
  order.talked = true
  if ask then
    say(order, (first and (L["Hi!"] .. " " .. priceLine(order) .. " ") or "") .. ask)
    return
  end
  local water, food = counts(order)
  local goods = goodsText(water, food)
  local total = ns.Supplies:Stacks(order) * ns.Supplies:Price()
  if offer then
    say(order, string.format(L["Hi! I have %s for %s. Trade me and it goes right in."], goods,
      total > 0 and money(total) or L["free, tips welcome"]))
  elseif total > 0 then
    say(order, string.format(L["Sure, %s. That's %s, trade me and it goes right in."], goods, money(total)))
  else
    say(order, string.format(L["Sure, %s. Trade me and it goes right in."], goods))
  end
end

-- First contact: their own words decide what is still to ask. offer is for
-- someone found in public chat, who did not whisper you.
function WalkUp.Talk(order, text, offer)
  if not order then return end
  order.sure = order.sure or {}
  local said = read(text or "")
  if said then
    local water, food = counts(order)
    for _, kind in ipairs(ns.Conjured.KINDS) do
      if said[kind] then order.sure[kind] = true end
    end
    if said.number and not said.water and not said.food then
      local active = (water > 0 and 1 or 0) + (food > 0 and 1 or 0)
      if active == 1 then order.sure[water > 0 and "water" or "food"] = true end
      if active == 0 then order.total = math.min(ns.TRADE_SLOTS, said.number) end
    end
    if said.waterNo and water > 0 or said.foodNo and food > 0 then
      store(order, said.waterNo and 0 or water, said.foodNo and 0 or food)
    end
  end
  answer(order, offer)
end

-- A whisper from someone with an order, outside a trade.
function WalkUp:ChangeOrder(msg)
  if state and msg.key == state.key then return false end
  if ns.Customers:Find(msg.key) or not ns.Supplies:On() then return false end
  local order = ns.Supplies:Find(msg.key)
  if not order then return false end
  local said = read(msg.text)
  if not said then return false end
  local parsed = ns.Parser.Parse(msg.text)
  if parsed.dest or (parsed.supply and (parsed.supply.level or parsed.supply.levels)) then return false end
  order.sure = order.sure or {}
  order.class = order.class or msg.class
  apply(order, said)
  ns.Log.Add("whisper", msg.sender, msg.text, string.format(L["order changed: %s"],
    (order.water or order.food) and goodsText(order.water or 0, order.food or 0) or L["not decided yet"]))
  answer(order)
  return true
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
  local said = read(msg.text)
  if not said then return false end
  if said.kinds == 0 and ns.Parser.Parse(msg.text).dest then return false end
  local existing = ns.Supplies:Find(state.key)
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
    if offered() > ns.Supplies:Value(existing) then whisper(L["No problem, thank you for the tip!"]) end
    return true
  end
  if existing and WalkUp.Change(existing, said, msg) then
    state.wants = "order"
    confirm(existing, existing.water or 0, existing.food or 0)
    return true
  end
  if said.kinds == 0 and said.number and not said.both and not said.each then
    state.stacks = math.min(ns.TRADE_SLOTS, said.number)
    whisper(string.format(L["Got it, %s. Water, food or a mix?"], state.stacks == 1 and L["one stack"]
      or string.format(L["%d stacks"], state.stacks)))
    return true
  end
  if said.no and said.kinds == 0 and not said.yes then
    state.wants = "none"
    if offered() > 0 then whisper(L["No problem, thank you for the tip!"]) end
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

function WalkUp:Start()
  local trade = ns.Trade:Current()
  if not trade or not trade.name or not on() then return end
  local key = ns.Key(trade.name)
  if ns.Customers:Find(key) or ns.Group:IsBlocked(key) then return end
  if ns.Supplies:Find(key) then
    -- They ordered before trading: only their gold is watched.
    state = { name = trade.name, key = key, level = trade.level, wants = "order" }
    if offered() > 0 then schedule(self, "Recheck", SETTLE) end
    return
  end
  state = { name = trade.name, key = key, level = trade.level }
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
  local order = ns.Supplies:Find(state.key)
  local price = ns.Supplies:Price()
  if not order or price <= 0 then return end
  local amount = offered()
  if amount <= 0 or amount == state.checked then return end
  state.checked = amount
  local value = ns.Supplies:Value(order)
  local goods = goodsText(order.water or 0, order.food or 0, order.extra)
  if amount < value then
    whisper(string.format(L["%s is %s. Please add %s."], goods, money(value), money(value - amount)))
    return
  end
  local room = ns.TRADE_SLOTS - ns.Supplies:Stacks(order)
  local more = math.min(room, math.floor((amount - value) / price))
  if more <= 0 then return end
  state.more = more
  whisper(string.format(L["You put in %s, enough for %s more. Want it? Say water or food."], money(amount),
    more == 1 and L["one stack"] or string.format(L["%d stacks"], more)))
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
