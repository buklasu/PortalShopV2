local _, ns = ...

local L = ns.L
local Counter = ns.addon:NewModule("Counter", "AceEvent-3.0", "AceTimer-3.0")
ns.Counter = Counter

-- How the shop talks to people: what they get asked, what they are told when
-- they are in another group or on another layer, and the small questions in
-- between. Free guild members keep their own (Polish) talk in WalkUp.

local CHAT_LIMIT = 255
local NOTE_FOR = 1800
local GROUPED_FOR = 600
local BOUGHT_FOR = 900
local INVITE_ANSWER = 1.6
local SAME_TEXT = 20
local BACK_AFTER = 60
local LAYER_PART = " Don't see me?"

local notes, pending, said = {}, {}, {}

local function note(key)
  local n = notes[key]
  if not n or GetTime() - n.at > NOTE_FOR then
    n = {}
    notes[key] = n
  end
  n.at = GetTime()
  return n
end

local function recent(at, seconds)
  return at ~= nil and GetTime() - at < seconds
end

local function money(copper)
  return ns.Money.Text(copper)
end

local function each()
  return ns.db.profile.supplyPrice
end

-- Sold to at the normal price, in English.
function Counter.Plain(key)
  return key ~= nil and not ns.TipsOnly() and not ns.Free.Is(key) and not ns.Free.Polish(key) and (each() or 0) > 0
end
local plain = Counter.Plain

local function cityName(key)
  local portal = key and ns.PortalByKey(key)
  return portal and portal.name or ""
end

-- Words ---------------------------------------------------------------------------

local function stacks(count, kind)
  if count == 1 then return L[kind == "water" and "1 stack of water" or "1 stack of food"] end
  return string.format(L[kind == "water" and "%d stacks of water" or "%d stacks of food"], count)
end

local function goodsLong(order)
  if order.extra and next(order.extra) then
    return ns.WalkUp.Goods(order.water or 0, order.food or 0, order.extra)
  end
  local parts = {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if (order[kind] or 0) > 0 then parts[#parts + 1] = stacks(order[kind], kind) end
  end
  return table.concat(parts, L[" and "])
end

local function goodsShort(order)
  local parts = {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if (order[kind] or 0) > 0 then
      parts[#parts + 1] = string.format(L[kind == "water" and "%d water" or "%d food"], order[kind])
    end
  end
  return table.concat(parts, L[" and "])
end

local function kindsOf(order)
  local water, food = (order.water or 0) > 0, (order.food or 0) > 0
  if water and food then return L["water and food"] end
  return food and L["food"] or L["water"]
end

local function upper(text)
  return (string.gsub(text, "^%l", string.upper))
end

local function base(key)
  local customer = ns.Customers:Find(key)
  local order = ns.Supplies:Find(key)
  local filled = {
    stackPrice = money(each()), where = ns.Portals:Where(), spot = ns.Help.Spot(),
    price = money(customer and ns.Customers:Price(customer) or ns.db.profile.price),
    city = cityName(customer and customer.dest), cities = ns.Portals:Cities(),
  }
  if order then
    filled.goods, filled.short, filled.kinds = goodsLong(order), goodsShort(order), kindsOf(order)
    filled.goodsPrice = money(ns.Supplies:Value(order))
    filled.total = filled.goodsPrice
    if customer and customer.dest then
      filled.total = money(ns.Supplies:Value(order) + math.max(0, ns.Customers:Owed(customer)))
    end
  end
  return filled
end

-- The map pin goes where the text has {pin}; with no pin to give, the place in words.
local function withPin(text)
  local from, to = string.find(text, "{pin}", 1, true)
  if not from then return text end
  local link = ns.Help.Link()
  if link then return string.sub(text, 1, from - 1) .. link .. string.sub(text, to + 1) end
  local before = string.gsub(string.sub(text, 1, from - 1), "[:%s]+$", "")
  local after = string.sub(text, to + 1)
  local spot = ns.Help.Spot()
  if spot == "" then
    local where = ns.Portals:Where()
    if string.find(text, where, 1, true) then return before .. "." .. after end
    return before .. string.format(L[". I'm in %s."], where) .. after
  end
  if string.find(text, spot, 1, true) then return before .. "." .. after end
  return before .. string.format(L[". I'm in %s, %s."], ns.Portals:Where(), spot) .. after
end

local function fill(key, template, more)
  local filled = base(key)
  for name, value in pairs(more or {}) do filled[name] = value end
  return ns.Messages:Raw(template, filled)
end

local function send(name, text, again)
  if not text or text == "" then return false end
  local key = ns.Key(name)
  local last = said[key]
  if not again and last and last.text == text and GetTime() - last.at < SAME_TEXT then return false end
  said[key] = { text = text, at = GetTime() }
  text = withPin(text)
  local cut = #text > CHAT_LIMIT and string.find(text, LAYER_PART, 1, true)
  if cut then
    ns.Messages:Whisper(name, string.sub(text, 1, cut - 1))
    text = string.sub(text, cut + 1)
  end
  ns.Messages:Whisper(name, ns.Templates.Cut(text, CHAT_LIMIT))
  return true
end

function Counter.Say(name, template, more, again)
  return send(name, fill(ns.Key(name), template, more), again)
end
local say = Counter.Say

local function log(msg, result)
  ns.Log.Add(msg.source == "group" and "group" or "whisper", msg.sender, msg.text, result)
end

-- Another group --------------------------------------------------------------------

function Counter.IsGrouped(key)
  local n = key and notes[key]
  if not n or not recent(n.grouped, GROUPED_FOR) then return false end
  if ns.Group:Has(key) then
    n.grouped, n.stuck, n.again = nil, nil, nil
    return false
  end
  return true
end
local isGrouped = Counter.IsGrouped

local function tradingWith(key)
  local trade = ns.Trade:Current()
  return trade ~= nil and trade.name ~= nil and ns.Key(trade.name) == key
end

-- The words depend on whether your invite works: wait for the game's answer.
local function whenKnown(key, tell)
  local waiting = pending[key]
  if waiting then Counter:CancelTimer(waiting.timer) end
  pending[key] = nil
  if ns.Group:Has(key) or tradingWith(key) then return tell(false) end
  if isGrouped(key) then return tell(true) end
  local entry = { tell = tell }
  entry.timer = Counter:ScheduleTimer(function()
    if pending[key] ~= entry then return end
    pending[key] = nil
    tell(isGrouped(key))
  end, INVITE_ANSWER)
  pending[key] = entry
end

-- They wrote again after being in another group: maybe free now, the invite tells.
function Counter.Ungroup(key)
  local n = notes[key]
  if n and not ns.Supplies:Find(key) then n.grouped, n.stuck = nil, nil end
end

local function stillGrouped(name)
  local key = ns.Key(name)
  local customer, order = ns.Customers:Find(key), ns.Supplies:Find(key)
  local goods = order and not (customer and customer.dest)
  say(name, goods and "stillGrouped" or "stillGroupedPortal")
end

-- Your invite failed: they are in another group. Told once per order.
function Counter.Busy(name)
  local key = ns.Key(name)
  local n = note(key)
  n.grouped = GetTime()
  local waiting = pending[key]
  if waiting then
    Counter:CancelTimer(waiting.timer)
    pending[key], n.again = nil, nil
    waiting.tell(true)
    n.told = GetTime()
    return
  end
  if n.again then
    n.again = nil
    stillGrouped(name)
    return
  end
  if recent(n.told, GROUPED_FOR) then return end
  n.told = GetTime()
  local customer, order = ns.Customers:Find(key), ns.Supplies:Find(key)
  if customer and customer.dest then
    say(name, "groupedPortal")
  elseif order and order.agreed then
    say(name, "groupedGoods")
  elseif customer then
    say(name, "groupedAsk")
  end
end

-- "pls portal": what it costs and where to, once it is known if they can be invited.
function Counter.AskCity(customer)
  if not plain(customer.key) or customer.pickup or customer.dest or ns.Customers:HasPaid(customer) then return false end
  if ns.Help.CityOf(customer.key) then return false end
  whenKnown(customer.key, function(grouped)
    if ns.Customers:Find(customer.key) ~= customer then return end
    if grouped then return say(customer.name, "groupedAsk") end
    note(customer.key).quoted = GetTime()
    if not customer.dest then ns.Messages:Reply(customer, "ask", 30) end
  end)
  return true
end

-- Orders of food and water ---------------------------------------------------------

local function counts(order)
  return order.water or 0, order.food or 0
end

local function unsure(order)
  local sure = order.sure or {}
  return (order.water or 0) > 0 and not sure.water, (order.food or 0) > 0 and not sure.food
end

function Counter.Clear(order)
  local water, food = unsure(order)
  return not water and not food and ns.Supplies:Stacks(order) > 0 and not order.split
end

local PRICE_ASK = { "how much", "price", "cost", "ile za", "po ile" }

local function has(text, list)
  for _, pattern in ipairs(list) do
    if string.find(text, pattern) then return true end
  end
  return false
end

local function lowered(text)
  text = string.gsub(string.lower(ns.Polish.Ascii(text or "")), "\226\128\153", "'")
  return text
end

local HAGGLE = { "cheaper", "discount", "lower price", "for less", "can u do %d+", "can you do %d+", "could you do %d+", "could u do %d+",
  "do it for %d+", "how about %d+", "ill pay %d+", "i'll pay %d+", "i pay %d+", "give you %d+", "give u %d+", "%d+ ?[gs] for", "%d+ ?[gs] ok",
  "^%s*%d+ ?[gs]%s*%?", "taniej", "dasz za" }

-- "1g 20s", "50s", "50 silver", "2 gold", in copper.
local function goldIn(text)
  local total = 0
  for amount, unit in string.gmatch(text, "(%d+)%s*([gs])%f[%A]") do
    total = total + tonumber(amount) * (unit == "g" and 10000 or 100)
  end
  for amount in string.gmatch(text, "(%d+)%s*silver") do total = total + tonumber(amount) * 100 end
  for amount in string.gmatch(text, "(%d+)%s*gold") do total = total + tonumber(amount) * 10000 end
  return total
end

-- What is still missing, or nil once it is all known.
local function question(order, opts)
  local water, food = counts(order)
  local first = not order.talked
  local key = order.key
  if order.askMore then
    if order.askMore == "any" then return fill(key, "askMoreAny") end
    return fill(key, "askMore", { kind = order.askMore == "water" and L["water"] or L["food"] })
  end
  if water == 0 and food == 0 then
    if order.total then return fill(key, "askKindTotal", { count = tostring(order.total) }) end
    return fill(key, "askGoodsBoth", { kinds = L["Water and food"], hello = L["Hi!"] .. " " })
  end
  if order.split then
    order.split = nil
    return fill(key, "askEach")
  end
  local askWater, askFood = unsure(order)
  if not askWater and not askFood then return nil end
  local hello = opts.offer and L["Hi!"] .. " " or has(lowered(opts.text), PRICE_ASK) and "" or L["Sure!"] .. " "
  if askWater and askFood then
    return first and fill(key, "askGoodsBoth", { hello = hello }) or fill(key, "askEach")
  end
  local kind = askWater and "water" or "food"
  local name = kind == "water" and L["water"] or L["food"]
  if (order[kind == "water" and "food" or "water"] or 0) > 0 then return fill(key, "askToo", { kind = name }) end
  if not first then return fill(key, "askOne", { kind = name }) end
  if opts.offer then return fill(key, "askOffer", { kind = upper(name) }) end
  if hello == "" then return fill(key, "askPrice") end
  return fill(key, "askFirst")
end

local function signature(order)
  return table.concat({ ns.Supplies.Items(order, "water"), ns.Supplies.Items(order, "food"),
    order.later and "+" or "" }, ":")
end

-- They want exactly this: invited, told the sum and how to get it.
local function confirm(order, opts)
  local key, name = order.key, order.name
  local n = note(key)
  local before, agreed = order.confirmed, order.agreed
  local mark = signature(order)
  if agreed and before and before.mark == mark and not opts.again then return end
  local fewer = agreed and before and ((before.water > 0 and (order.water or 0) == 0)
    or (before.food > 0 and (order.food or 0) == 0))
  local more = agreed and before and ((before.water == 0 and (order.water or 0) > 0)
    or (before.food == 0 and (order.food or 0) > 0))
  order.agreed, order.phase = true, nil
  order.confirmed = { mark = mark, water = order.water or 0, food = order.food or 0 }
  ns.Supplies:Invite(order)
  local inside = ns.Group:Has(key)
  local lead = L["Sure,"]
  if fewer then lead = L["Ok, just"] elseif agreed and not more then lead = L["Ok,"] end
  whenKnown(key, function(grouped)
    if grouped then
      n.told = GetTime()
      return say(name, "groupedGoods")
    end
    if order.later then return say(name, "firstPart") end
    if ns.Conjure.Missing(order) >= ns.Conjured.STACK * 2 and not tradingWith(key) then
      order.making = true
      return say(name, Counter.PortalsWait(key) and "shortCrowd" or "shortStock", { wait = ns.Conjure.Wait(order) })
    end
    local tail = ""
    if recent(n.bought, BOUGHT_FOR) and not agreed then
      tail = " " .. L["Trade me again."]
    elseif not inside and not tradingWith(key) and not agreed then
      tail = " " .. L["Come to me and trade me."]
    end
    say(name, recent(n.bought, BOUGHT_FOR) and not agreed and "sureAgain" or "sureGoods", { lead = lead, tail = tail })
  end)
end

local function offerText(order)
  local water, food = counts(order)
  local count = water + food
  local kinds = upper(kindsOf(order))
  local total = money(ns.Supplies:Value(order))
  if count == 1 then return fill(order.key, "offerOne", { kinds = kinds }) end
  local amount = water > 0 and food > 0 and goodsShort(order) or string.format(L["%d stacks"], count)
  return fill(order.key, "offerGoods", { kinds = kinds, amount = amount, total = total,
    be = L["are"], bePrice = water > 0 and food > 0 and L["are"] or L["is"] })
end

-- "water?" with gold for the portal already in the trade: all of it is one sum.
function Counter.InTrade(customer, order)
  if not customer or customer.paid > 0 or not tradingWith(order.key) or ns.Trade:Decided() then return false end
  local gold, portal = ns.TradeMoney() or 0, ns.Customers:Owed(customer)
  if portal <= 0 or gold < portal and not customer.dest and not customer.wantsBoth then return false end
  customer.wantsBoth = true
  order.sure = order.sure or {}
  if not Counter.Clear(order) then
    order.talked = true
    local count = math.floor(math.max(0, gold - portal) / each() + 0.0001)
    local covers = ""
    if gold >= portal then
      covers = " " .. (count == 0 and string.format(L["Your %s is the portal."], money(gold))
        or string.format(L["Your %s covers the portal and %s."], money(gold), count == 1 and L["1 stack"] or string.format(L["%d stacks"], count)))
        .. " " .. string.format(L["With %s it's %s."], count == 0 and L["1 stack"] or string.format(L["%d stacks"], count + 1),
          money(portal + (count + 1) * each()))
    end
    say(order.name, "tradeWater", { kind = upper(kindsOf(order)), portal = money(portal), covers = covers })
    return true
  end
  local total = portal + ns.Supplies:Value(order)
  local told = signature(order) .. ":" .. total
  if customer.toldTrade == told then return true end
  customer.toldTrade = told
  if customer.dest then
    customer.toldBoth = customer.dest .. ":" .. signature(order) .. ":" .. tostring(ns.Customers:HasPaid(customer))
    customer.bothWas = { dest = customer.dest, goods = signature(order) }
  end
  order.talked, order.agreed, order.phase = true, true, nil
  order.confirmed = { mark = signature(order), water = order.water or 0, food = order.food or 0 }
  say(order.name, "tradeBoth", { total = money(total),
    tail = gold < total and " " .. string.format(L["Add %s more."], money(total - gold)) or "" })
  return true
end

-- The next thing to say to someone with an order.
function Counter.Reply(order, opts)
  opts = opts or {}
  local customer = ns.Customers:Find(order.key)
  if not opts.offer and Counter.InTrade(customer, order) then return end
  if customer and ns.PortalByKey(customer.dest) then
    if Counter.Both(customer, opts) then return end
  end
  if not opts.offer and Counter.About(order, opts.text) then return end
  local ask = question(order, opts)
  if ask then
    order.talked = true
    send(order.name, ask)
    return
  end
  order.talked = true
  -- "ill pay 1g for 3 water and 3 food": the price first, then a yes.
  local gold = not order.agreed and has(lowered(opts.text), HAGGLE) and goldIn(lowered(opts.text)) or 0
  if gold > 0 and gold < ns.Supplies:Value(order) then
    order.phase = "offer"
    say(order.name, "noDiscount")
    return
  end
  if order.check then
    order.check, order.phase = nil, "check"
    say(order.name, "checkGoods")
    return
  end
  if opts.offer then
    order.phase = "offer"
    send(order.name, offerText(order))
    return
  end
  confirm(order, opts)
end

-- Portal, alone or with goods ------------------------------------------------------

local function moreFriends(customer)
  return (customer.party or 1) > 1
end

local function portalText(customer, grouped)
  if moreFriends(customer) and customer.toldParty ~= customer.party then
    customer.toldParty = customer.party
    local count = customer.party
    local sum = money(ns.Customers:Price(customer) * count)
    say(customer.name, "partyPrice", { count = tostring(count), sum = sum })
    if grouped then say(customer.name, "groupedShort") end
    return
  end
  if grouped then
    local n = note(customer.key)
    local again = recent(n.told, GROUPED_FOR)
    n.told = GetTime()
    if again then return say(customer.name, "stillGroupedPortal") end
    return say(customer.name, customer.source == "channel" and not customer.replied and "groupedPortalHi" or "groupedPortal")
  end
  local bid = customer.bid
  customer.bid = nil
  if bid and bid < ns.Customers:Price(customer) then return say(customer.name, "portalFixed") end
  ns.Messages:Reply(customer, "quote", 30)
end

-- "TB 40s ok?": less than it costs, so the answer does not start with "Sure!".
-- "in 30s" is a time.
function Counter.Bid(customer, text)
  local gold = goldIn((string.gsub(lowered(text), "%f[%a]in %d+ ?s%f[%A]", "")))
  customer.bid = gold > 0 and gold or nil
end

-- "uc pls": the price, once it is known whether they can be invited.
function Counter.Quote(customer)
  if not plain(customer.key) or customer.pickup or not ns.PortalByKey(customer.dest) then return false end
  note(customer.key).quoted = GetTime()
  if Counter.Both(customer, {}) then return true end
  whenKnown(customer.key, function(grouped)
    if ns.Customers:Find(customer.key) == customer then portalText(customer, grouped) end
  end)
  return true
end

local function askBoth(customer, order, opts)
  local askWater, askFood = unsure(order)
  order.askKind = askWater and askFood and "both" or askWater and "water" or "food"
  local kinds = askWater and askFood and L["water and food"] or askWater and L["water"] or L["food"]
  if ns.Customers:HasPaid(customer) then
    say(customer.name, "paidMore", { kinds = kinds, be = askWater and askFood and L["are"] or L["is"] })
    return
  end
  say(customer.name, askWater and askFood and "bothAskEach" or "bothAsk", {
    lead = opts.offer and L["Hi! Portal"] or L["Sure, portal"], kinds = kinds,
    be = askWater and askFood and L["are"] or L["is"],
  })
end

local function letIn(customer)
  if ns.Group:Has(customer.key) or not ns.db.profile.autoInvite or isGrouped(customer.key) then return end
  if ns.Flow.Is(customer.status, "answers") then ns.Group:Invite(customer) end
end

-- One sum for the portal and the goods. True when it said, or had said, all there is.
function Counter.Both(customer, opts)
  opts = opts or {}
  local key = customer.key
  if not plain(key) or customer.pickup or customer.status == "payfirst" then return false end
  local order = ns.Supplies:Find(key)
  if not order or not ns.PortalByKey(customer.dest) or ns.Supplies:Stacks(order) == 0 then return false end
  if moreFriends(customer) then return false end
  if not opts.offer and Counter.InTrade(customer, order) then return true end
  order.sure = order.sure or {}
  if not Counter.Clear(order) then
    if order.split then
      order.split = nil
      say(customer.name, "askEach")
    elseif order.agreed or customer.toldBoth then
      send(customer.name, question(order, opts))
    else
      askBoth(customer, order, opts)
    end
    if not opts.offer then letIn(customer) end
    return true
  end
  local paid = ns.Customers:HasPaid(customer)
  local mark = customer.dest .. ":" .. signature(order) .. ":" .. tostring(paid)
  if customer.toldBoth == mark then
    if not opts.offer then letIn(customer) end
    return true
  end
  local before = customer.bothWas
  customer.toldBoth = mark
  customer.bothWas = { dest = customer.dest, goods = signature(order) }
  if opts.offer then
    order.phase = "offer"
    say(customer.name, "bothOffer")
    return true
  end
  order.agreed, order.phase, order.askKind = true, nil, nil
  order.confirmed = { mark = signature(order), water = order.water or 0, food = order.food or 0 }
  if paid then
    say(customer.name, "goodsBeforePortal")
    return true
  end
  letIn(customer)
  local inside = ns.Group:Has(key)
  whenKnown(key, function(grouped)
    if ns.Customers:Find(key) ~= customer then return end
    if grouped then
      note(key).told = GetTime()
      return say(customer.name, "bothGrouped")
    end
    if before and before.dest ~= customer.dest and before.goods == signature(order) then
      return say(customer.name, "bothCity")
    end
    say(customer.name, "bothSure", { lead = before and L["Ok,"] or L["Sure,"],
      tail = not inside and not before and " " .. L["Come to me and trade me."] or "" })
  end)
  return true
end

-- What the water or food is -------------------------------------------------------

local WHAT = { "what water", "what food", "which water", "which food", "what kind", "what type", "what lvl", "what level",
  "which level", "which lvl", "is it %d+", "is that %d+", "is it lvl", "is it level", "best water", "best food" }
local THEIRS = { "i'?m lvl (%d+)", "i'?m level (%d+)", "i am lvl (%d+)", "i am level (%d+)", "im a? ?(%d+) ", "i'm a? ?(%d+) ",
  "my level is (%d+)", "my lvl is (%d+)", "at lvl (%d+)", "at level (%d+)", "for lvl (%d+)", "for level (%d+)",
  "lvl (%d+) here", "level (%d+) here" }

-- True when they asked what they would get and were told.
function Counter.About(order, text)
  text = lowered(text)
  if text == "" then return false end
  local kind = (order.food or 0) > 0 and (order.water or 0) == 0 and "food" or "water"
  if string.find(text, "food") and (order.food or 0) > 0 then kind = "food" end
  local best = ns.Stock.Offer(kind)
  if not best then return false end
  local own
  for _, pattern in ipairs(THEIRS) do own = own or tonumber(string.match(text .. " ", pattern)) end
  if own and own >= 1 and own <= 60 and string.find(text, "?", 1, true) then
    order.levels = order.levels or {}
    order.levels[kind] = own
    if own < best.level then
      order.talked = true
      say(order.name, "lowerLevel", { level = tostring(best.level), kind = kind == "water" and L["water"] or L["food"] })
      return true
    end
  end
  local asked = tonumber(string.match(text, "%f[%d](%d5)%f[%D]"))
  local asks = has(text, WHAT) or asked ~= nil and string.find(text, "?", 1, true) ~= nil
    or own ~= nil and string.find(text, "?", 1, true) ~= nil
  if not asks or string.find(text, "portal", 1, true) then return false end
  if asked then
    -- Any level they name is what they get.
    best = ns.Stock.Offer(kind, asked) or best
    order.levels = order.levels or {}
    order.levels[kind] = best.level == asked and asked or nil
    order.level = nil
  end
  -- "A stack of 55 waters": the amount is said already.
  if has(text, { "%f[%a]an? stack", "%f[%a]one stack", "%d+%s*x?%s*stacks?" }) and (order[kind] or 0) > 0 then
    order.sure = order.sure or {}
    order.sure[kind] = true
  end
  local lead = L["It's"]
  if asked then lead = asked <= best.level and L["Yes, it's"] or L["The best I can make is"] end
  local tail = L["How many do you want?"]
  if order.agreed then
    tail = ""
  elseif Counter.Clear(order) then
    order.phase = "offer"
    tail = string.format(L["Want %s for %s?"], goodsLong(order), money(ns.Supplies:Value(order)))
  end
  order.talked = true
  if asked and asked == best.level then
    say(order.name, "levelYes", { level = tostring(asked), kind = kind == "water" and L["water"] or L["food"], tail = tail })
    return true
  end
  say(order.name, "aboutGoods", { lead = lead, item = ns.Stock.Name(best), level = tostring(best.level), tail = tail })
  return true
end

-- Reading what they write ----------------------------------------------------------

local BOT = { "are you a bot", "are u a bot", "r u a bot", "you a bot", "u a bot", "is this a bot", "^%s*bot%s*%?*%s*$",
  "lol bot", "^bot%f[%A]", "are you bot", "r u bot", "are u bot", "automated%?", "are you real", "jestes botem", "to bot%?" }
local RUDE = { "scammer", "%f[%a]scam%f[%A]", "ripoff", "rip off", "rip%-off", "trash mage", "thief", "fuck you", "fuck off",
  "fuck u", "f u%s*$", "idiot", "moron", "asshole", "piece of shit", "retard", "oszust", "zlodziej", "spierdalaj" }
local SUMMON = { "summon me", "summ me", "summon us", "can u sum", "can you sum", "could you sum", "summ to", "summon to", "summon pls",
  "need a? ?summ" }
local NO_PORTAL = { "silvermoon", "%f[%a]smc%f[%A]", "dalaran", "%f[%a]dala%f[%A]", "shattrath", "%f[%a]shatt?%f[%A]", "shatrath",
  "theramore", "stonard", "gadgetzan", "booty bay", "stormwind", "ironforge", "darnassus", "exodar", "everlook", "dark portal", "outland" }
local LEFT = { "%f[%a]left%f[%A]", "i'?m out%f[%A]", "out from group", "out of group", "out of party", "out of the group",
  "no group now", "not in a? ?group", "not in a? ?party", "not in grp", "i'?m solo", "disband", "i'?m free now", "no party now",
  "wyszedlem", "^%s*out%s*!*$", "^%s*im free%s*$", "dropped group", "dropped party", "quit group", "ok done$", "^%s*done%s*$" }
local NOT_LEFT = { "left to", "how many", "any left", "%d+ left", "left%?", "have left", "time left", "cant", "can't", "leaving" }
local STUCK = { "can'?t leave", "cannot leave", "cant rn leave", "don'?t want to leave", "wont leave", "won'?t leave", "not leaving",
  "staying in", "stay in my", "dungeon group", "in a dungeon", "in dungeon", "in dung", "with friends", "with my friend",
  "with my guild", "need my group", "nie moge wyjsc", "nie wyjde" }
local JOIN_MINE = { "join my", "join our", "join us", "join me", "inv yourself", "come to my group", "come to my party", "dolacz do" }
local UNSEEN = { "can'?t see", "cannot see", "not see", "don'?t see", "dont see", "no see", "can'?t find", "cannot find", "cant find",
  "no one here", "nobody here", "noone here", "no1 here", "not here", "not there", "which layer", "what layer", "wrong layer",
  "different layer", "diff layer", "other layer", "layer%?", "im here", "i'm here", "i am here", "im at the", "nie widze" }
local COME = { "come to me", "come here", "come to us", "can u come", "can you come", "could you come", "u come%?", "deliver",
  "podejdz", "przyjdz" }
local HOW_TRADE = { "how do i trade", "how to trade", "how trade", "how do we trade", "can i trade", "can i just trade", "can i just come",
  "can i come", "do i come", "should i come", "trade where", "where trade", "how do i buy", "how do i get it" }
local WAIT = { "^%s*brb", "%f[%a]sec%f[%A]", "%f[%a]secs%f[%A]", "%f[%a]min%f[%A]", "%f[%a]mins%f[%A]", "one moment", "a moment",
  "hold on", "gimme a", "give me a", "hang on", "%f[%a]wait%f[%A]", "chwila", "chwile", "moment%s*$" }
local PRICEY = { "pricey", "pricy", "expensive", "expansive", "too? much", "bit much", "%f[%a]steep%f[%A]", "crazy", "too? high", "that'?s a ?lot", "thats a ?lot", "a ?lot of money", "a ?lot money", "a ?lot of gold", "a ?lot for me", "cant afford", "can'?t afford", "za drogo", "overpriced" }
local NOPE = { "nvm", "never ?mind", "got it already", "already got", "already have", "got one", "got some", "got now", "got it now", "nwm", "change of plan", "changed? .-plan", "change to plan", "plans? changed", "not any ?more",
  "no longer", "got a port", "got port", "got portal", "got a mage", "already ported", "someone else", "dont want", "don't want", "all good", "^%s*i?'?m good", "changed? city", "no thx", "no thanks",
  "no ty", "no thank", "^%s*no%s*$", "^%s*nah", "^%s*nope", "don'?t need", "no need", "next time", "not now", "changed my mind",
  "forget it", "found one", "found some", "^%s*nie%s*$", "juz mam", "nie trzeba", "cancel" }
local ONLY_HAVE = { "only have", "only got", "just have", "got only", "have only", "all i have", "all i got", "all ive got", "i have %d+ ?[gs]",
  "i got %d+ ?[gs]", "no more gold", "mam tylko" }
local HOW_LONG = { "how long", "how much longer", "%f[%a]eta%f[%A]", "u there", "you there", "hurry", "when is mine", "am i next", "my turn",
  "still waiting", "ile jeszcze", "dlugo" }
local AGREE = { "^%s*yes", "^%s*ye[ahps]*%f[%A]", "^%s*yup", "^%s*yep", "^%s*sure", "^%s*ok", "^%s*k+%f[%A]", "^%s*y%s*$", "^%s*pls", "^%s*plz",
  "please", "^%s*inv", "^%s*deal", "coming", "%f[%a]omw%f[%A]", "on my way", "%f[%a]otw%f[%A]", "want it", "take it", "i want", "ill take",
  "i'll take", "^%s*ya%f[%A]", "^%s*perfect", "^%s*bet%f[%A]", "^%s*tak", "^%s*dawaj", "sounds good", "%f[%a]correct", "^%s*right" }
-- Said with an order alone, before any city: these name the portal.
local JUST_PORTAL = { "just an? port", "only an? port", "just port", "only port", "just the port", "only the port", "portal only",
  "only wanted an? port", "only wanted port", "just wanted an? port", "just wanted port", "only wanted the port", "just wanted the port",
  "only want port", "just want port", "only need port", "just need port", "wanted only an? port", "wanted only port", "want only an? port",
  "want only port", "only asked for an? port", "only asked for port", "chcialem tylko portal", "chce tylko portal",
  "port only", "just want an? port", "only want an? port", "just need an? port", "only need an? port", "tylko portal", "sam portal" }
-- "Should I look for someone else?" still waits for you.
local STILL_HERE = { "should i", "or do i", "can you make", "can u make", "can you do it", "can u do it" }
local PORTAL_ONLY = { "just port", "only port", "just the port", "only the port", "no water", "no food", "without water", "without food",
  "skip the water", "skip water", "just uc", "just tb", "just org" }
local GOODS_ONLY = { "no port", "not an? port", "not port", "not the port", "without port", "dont need port", "don'?t need port", "dont want port", "only water", "just water", "only food",
  "just food", "just needed? water", "only needed? water", "just wante?d? water", "only wante?d? water", "just needed? food", "only needed? food", "just the water", "only the water", "just the food" }
local INVITE = { "^%s*inv", "^%s*re ?inv", "inv me", "invite me", "inv pls", "inv plz", "inv again", "invite pls", "invite again", "try again",
  "inv now", "^%s*invite", "zapros", "party me", "^%s*pt%s*$", "add me" }
local THANKS = { thx = true, thanks = true, ty = true, tysm = true, tyvm = true, thank = true, cheers = true, gg = true, dzieki = true,
  dziekuje = true, you = true, bro = true, man = true, mate = true, brother = true, so = true, much = true, very = true, u = true,
  dude = true, a = true, lot = true, king = true, legend = true, buddy = true, friend = true, sir = true, ["<3"] = true, tx = true }
local THANK_WORD = { thx = true, thanks = true, ty = true, tysm = true, tyvm = true, thank = true, cheers = true, dzieki = true, dziekuje = true, tx = true }

-- "Have a good one" is no order for one.
local GOODBYE = { "^%s*np%f[%A]", "no problem", "no worries", "funny", "^%s*a?ha[ha]+", "^%s*lo+l", "^%s*lmao", "have a good", "have a nice", "have a great", "good one", "nice one", "great one", "take care", "good luck", "love y?o?u",
  "^%s*cya", "^%s*bye", "see y?o?u", "safe travels", "happy selling" }

local function onlyThanks(text)
  local any = false
  for word in string.gmatch(text, "%a+") do
    if not THANKS[word] then return false end
    if THANK_WORD[word] then any = true end
  end
  return any
end

function Counter.NoPortal(text)
  return has(lowered(text), NO_PORTAL)
end

function Counter.AsksSummon(text)
  return has(lowered(text), SUMMON)
end

-- Forgetting -----------------------------------------------------------------------

local function dropPortal(customer)
  if customer.paid > 0 then return false end
  ns.Customers:Drop(customer, L["wants no portal, dropped"])
  return true
end

local function forget(key, why)
  local customer, order = ns.Customers:Find(key), ns.Supplies:Find(key)
  if order then ns.Supplies:Drop(order) end
  if customer and customer.paid <= 0 then ns.Customers:Drop(customer, why) end
  ns.Help.ForgetCity(key)
  ns.Shelf.Forget(key)
  ns.Chat.ForgetBusy(key)
  local n = note(key)
  n.want, n.again = nil, nil
  if pending[key] then Counter:CancelTimer(pending[key].timer) end
  pending[key] = nil
  ns.Changed()
end

-- Invited again: they left the other group, or say "inv".
local function inviteAgain(msg, silent)
  local key = msg.key
  local n = note(key)
  if ns.Group:Has(key) then return true end
  n.grouped, n.stuck, n.told = nil, nil, nil
  n.again = not silent or nil
  local customer, order = ns.Customers:Find(key), ns.Supplies:Find(key)
  local city = ns.Help.CityOf(key)
  local kept = ns.Shelf.Kept(key)
  local back = false
  if not customer and (city or kept) then
    customer = ns.Customers:Add(msg.sender, "whisper", msg.class)
    customer.dest = city or kept.dest
    back = customer.dest ~= nil and plain(key) and (not kept or GetTime() - kept.at > BACK_AFTER)
    ns.Shelf.Forget(key)
  end
  if customer then
    customer.replied, customer.busySince = true, nil
    ns.Group.Forget(key)
    if back then
      n.again, n.quoted = nil, GetTime()
      whenKnown(key, function(grouped)
        if grouped then return stillGrouped(msg.sender) end
        note(key).quoted = GetTime()
        say(msg.sender, "stillCity")
      end)
    end
    return ns.Group:Invite(customer, true) or true
  end
  if order then
    order.agreed, order.declined = true, nil
    ns.Supplies.Forget(key)
    return ns.Supplies:Invite(order) or true
  end
  n.again = nil
  return false
end

-- The answers ----------------------------------------------------------------------

local function hears(msg, result)
  log(msg, result)
  ns.Changed()
  return true
end

local function unseen(msg, customer, order)
  local key, n = msg.key, note(msg.key)
  if ns.Group:Has(key) then return say(msg.sender, "layerSoon") end
  if isGrouped(key) or customer and customer.status == "busy" then
    return say(msg.sender, n.stuck and "layerStuck" or "layerLeave")
  end
  inviteAgain(msg, true)
  return say(msg.sender, "whereAmI")
end

local function stuck(msg, customer, order)
  local n = note(msg.key)
  n.stuck, n.grouped = true, GetTime()
  if order and customer and customer.paid <= 0 and customer.dest then
    dropPortal(customer)
    order.agreed = true
    ns.Help.ForgetCity(msg.key)
    return say(msg.sender, "stuckGoodsOnly")
  end
  if order then return say(msg.sender, "stuckGoods") end
  if customer and customer.paid <= 0 then dropPortal(customer) end
  return say(msg.sender, "stuckPortal")
end

local function before(customer)
  local count = 0
  for _, other in ipairs(ns.Customers:All()) do
    if other ~= customer and not other.demo and other.status == "paid" and other.since < customer.since then count = count + 1 end
  end
  return count
end

local function howLong(msg, customer)
  if not customer or not ns.Customers:HasPaid(customer) then return false end
  if customer.status == "ported" then return say(msg.sender, "portalWaits") end
  local count = before(customer)
  if count == 0 then return say(msg.sender, "youAreNext") end
  return say(msg.sender, count == 1 and "oneBefore" or "someBefore", { count = tostring(count) })
end

-- "only got 60s": what that buys.
local function afford(msg, customer, order, gold)
  local trade = tradingWith(msg.key) and ns.Trade:Current() or nil
  if gold <= 0 and trade then gold = ns.TradeMoney() or trade.offered or 0 end
  if customer and customer.dest then
    -- With gold in the trade it is your Accept or Cancel that answers.
    if trade then return true end
    if not order then return false end
  end
  if not order or gold <= 0 then return false end
  local water, food = counts(order)
  local count = math.floor(gold / each() + 0.0001)
  if count >= water + food then return false end
  if count <= 0 then return say(msg.sender, "noDiscount") end
  order.phase, order.option = "option", count
  if water > 0 and food > 0 then
    if count == 1 then return say(msg.sender, "affordOne", { gold = money(gold) }) end
    return say(msg.sender, "affordBoth", { gold = money(gold), count = tostring(count),
      half = tostring(math.ceil(count / 2)), rest = tostring(math.floor(count / 2)) })
  end
  return say(msg.sender, "affordLess", { amount = count == 1 and L["1 stack"] or string.format(L["%d stacks"], count),
    sum = money(count * each()) })
end

-- The answer to what afford() asked.
local function takeOption(msg, order, text, said_)
  local count = order.option
  if not count then return false end
  local water, food = counts(order)
  local both = water > 0 and food > 0
  local now
  if said_ and (said_.water or said_.food) then
    now = { said_.water or 0, said_.food or 0 }
  elseif said_ and (said_.both or said_.each or said_.waterAny and said_.foodAny) then
    now = { math.ceil(count / 2), math.floor(count / 2) }
  elseif said_ and said_.waterAny then
    now = { count, 0 }
  elseif said_ and said_.foodAny then
    now = { 0, count }
  elseif not both and has(text, AGREE) then
    now = water > 0 and { count, 0 } or { 0, count }
  end
  if not now then return false end
  order.option, order.phase = nil, nil
  ns.WalkUp.Store(order, now[1], now[2])
  order.sure = { water = now[1] > 0 or nil, food = now[2] > 0 or nil }
  confirm(order, {})
  return true
end

local function first(msg, text, parsed)
  if has(text, BOT) then
    local n = note(msg.key)
    if not recent(n.bot, NOTE_FOR) then say(msg.sender, "bot") end
    n.bot = GetTime()
    return hears(msg, L["asked if you are a bot"])
  end
  if has(text, RUDE) then
    local n = note(msg.key)
    if not recent(n.rude, NOTE_FOR) then say(msg.sender, "rude") end
    n.rude = GetTime()
    ns.Notify(string.format("%s: %s", msg.sender, msg.text), "warn", 12)
    return hears(msg, L["is angry"])
  end
  if msg.source ~= "whisper" or parsed.sellHard then return false end
  local missing = Counter.NoPortal(text)
  if parsed.dest and not missing then return false end
  if Counter.AsksSummon(text) then
    say(msg.sender, "noSummon")
    return hears(msg, L["asked for a summon"])
  end
  if missing and (parsed.portal or parsed.words <= 3) and ns.Faction() == "Horde" and ns.Portals:Any() then
    say(msg.sender, "noPortal")
    return hears(msg, L["there is no portal there"])
  end
  return false
end

-- True when the message is answered here and nothing else should read it.
function Counter:Listen(msg)
  if not ns.Session:IsOpen() or msg.guild or not plain(msg.key) then return false end
  if ns.Rescue:Listen(msg) then return true end
  if ns.WalkUp.HandOn(msg.key) then return false end
  local text = lowered(msg.text)
  local parsed = ns.Parser.Parse(msg.text)
  if first(msg, text, parsed) then return true end
  local key = msg.key
  local customer, order = ns.Customers:Find(key), ns.Supplies:Find(key)
  local n = notes[key]
  local wrong = ns.Help.Went(key) ~= nil and ns.Help.SaysWrong(msg.text, true)
  if wrong then return false end
  local lately = n and recent(n.at, NOTE_FOR) and (n.bought or n.grouped or n.want or n.quoted) ~= nil
  if not customer and not order and not lately then return false end
  local read = ns.WalkUp.Read(msg.text)
  local names = read ~= nil and (read.kinds > 0 or read.number ~= nil)
  local asksNew = parsed.dest ~= nil or parsed.supply ~= nil or names
  local paid = customer ~= nil and customer.paid > 0 and ns.Customers:HasPaid(customer)
  if onlyThanks(text) or not parsed.supply and not parsed.dest and not parsed.portal
    and not has(text, { "%?", "%d", "inv", "port", "wait" }) and has(text, GOODBYE) then return hears(msg, L["says thanks"]) end
  if has(text, HOW_LONG) and howLong(msg, customer) then return hears(msg, L["asked how long"]) end
  if has(text, LEFT) and not has(text, NOT_LEFT) and not ns.Group:Has(key) then
    n = note(key)
    n.grouped, n.stuck, n.told = nil, nil, nil
    if not asksNew and inviteAgain(msg, true) then return hears(msg, L["left the other group, invited"]) end
  end
  if has(text, STUCK) and not paid then
    stuck(msg, customer, order)
    return hears(msg, L["cannot leave the other group"])
  end
  if has(text, JOIN_MINE) and not ns.Group:Has(key) then
    note(key).grouped = GetTime()
    say(msg.sender, order and not (customer and customer.dest) and "joinMineGoods" or "joinMinePortal")
    return hears(msg, L["has their own group"])
  end
  if ns.Help.OwnGroup(msg.text) and not ns.Group:Has(key) then
    note(key).grouped = GetTime()
    if customer and customer.dest then
      say(msg.sender, order and Counter.Clear(order) and "bothGrouped" or "groupedPortal")
    else
      say(msg.sender, order and order.agreed and "groupedGoods" or "groupedAny")
    end
    return hears(msg, L["has their own group"])
  end
  if has(text, UNSEEN) and not names then
    unseen(msg, customer, order)
    return hears(msg, L["cannot see you"])
  end
  if has(text, COME) and not has(text, HOW_TRADE) and not paid then
    say(msg.sender, "comeToMe")
    return hears(msg, L["wants you to come over"])
  end
  if has(text, HOW_TRADE) and not names then
    say(msg.sender, isGrouped(key) and order and "groupedGoods" or "howTrade")
    return hears(msg, L["asked how to trade"])
  end
  if has(text, WAIT) and not has(text, PRICEY) and not names and not parsed.dest and not has(text, HOW_LONG) then
    say(msg.sender, "noRush")
    return hears(msg, L["asked for a moment"])
  end
  if paid then return false end
  -- Money.
  local gold = goldIn(text)
  if has(text, ONLY_HAVE) and afford(msg, customer, order, gold) then return hears(msg, L["has less gold"]) end
  if order and order.option and takeOption(msg, order, text, read) then return hears(msg, L["food and water order"]) end
  if has(text, HAGGLE) and not string.find(text, "crazy", 1, true) and (order or customer) then
    if tradingWith(key) and ns.Trade:Haggling(key) then return hears(msg, L["asked for a lower price"]) end
    if order and not (customer and customer.dest) then
      -- "30s for 20 water?": that is the price, so yes.
      if gold == each() then
        say(msg.sender, "priceRight")
        return hears(msg, L["asked if that is the price"])
      end
      say(msg.sender, (order.level or order.levels and next(order.levels)) and "samePriceLevel" or "noDiscount")
      return hears(msg, L["asked for a lower price"])
    end
  end
  if has(text, PRICEY) and not tradingWith(key) and not (string.find(text, "crazy", 1, true) and goldIn(text) == 0 and not string.find(text, "price", 1, true)) then
    say(msg.sender, "tooPricey")
    forget(key, L["too expensive, dropped"])
    note(key).refused = GetTime()
    return hears(msg, L["too expensive for them"])
  end
  -- "Just a portal" to gold taken for water: no water, and the portal goes on
  -- as if they had asked for it first.
  if order and not (customer and customer.dest) and has(text, JUST_PORTAL) and not has(text, GOODS_ONLY) then
    ns.Supplies:Empty(order)
    ns.WalkUp.Portal(key)
    ns.Log.Add("trade", msg.sender, "", L["wants the portal only"])
    return false
  end
  -- "Some water, not a port" to someone who was asked where to.
  if customer and not customer.dest and parsed.supply and has(text, GOODS_ONLY) and dropPortal(customer) then
    return false
  end
  -- Asked for a portal, and then "just needed water": that was all they wanted.
  if customer and customer.dest and not order and parsed.supply and not parsed.dest and has(text, GOODS_ONLY) and dropPortal(customer) then
    ns.Help.ForgetCity(key)
    return false
  end
  -- One of the two is enough after all.
  if customer and order and customer.dest and (has(text, PORTAL_ONLY) and not has(text, GOODS_ONLY)) then
    ns.Supplies:Empty(order)
    customer.toldBoth, customer.bothWas = nil, nil
    say(msg.sender, "justPortal")
    return hears(msg, L["wants the portal only"])
  end
  if customer and order and customer.dest and has(text, GOODS_ONLY) and not (read and (read.waterNo or read.foodNo)) then
    if dropPortal(customer) then
      ns.Help.ForgetCity(key)
      order.agreed, order.confirmed = true, { mark = "", water = 1, food = 1 }
      if read and read.waterAny and not read.foodAny then
        ns.WalkUp.Store(order, order.water or 1, 0)
      elseif read and read.foodAny and not read.waterAny then
        ns.WalkUp.Store(order, 0, order.food or 1)
      end
      if Counter.Clear(order) then
        confirm(order, { again = true })
      else
        Counter.Reply(order, { text = msg.text })
      end
      return hears(msg, L["wants no portal"])
    end
  end
  if order and order.phase == "check" and has(text, { "^%s*no", "^%s*nah" }) and not names then
    order.phase, order.sure = nil, {}
    say(msg.sender, "askEach")
    return hears(msg, L["food and water order"])
  end
  if has(text, NOPE) and not has(text, STILL_HERE) and not names and not parsed.dest and not tradingWith(key) then
    forget(key, L["wants nothing any more, dropped"])
    return hears(msg, L["wants nothing any more"])
  end
  if order and not customer and Counter.About(order, msg.text) then return hears(msg, L["asked what it is"]) end
  -- Yes to the price they were told.
  if order and order.phase and not names and has(text, AGREE) then
    order.phase = nil
    if customer and customer.dest then
      customer.replied, customer.toldBoth = true, nil
      Counter.Both(customer, {})
    else
      confirm(order, {})
    end
    return hears(msg, L["food and water order"])
  end
  if has(text, INVITE) and not asksNew then
    if order and not order.agreed and not (customer and customer.dest) then
      if Counter.Clear(order) then confirm(order, {}) else Counter.Reply(order, { text = msg.text }) end
      return hears(msg, L["food and water order"])
    end
    if ns.Group:Has(key) then return hears(msg, L["already in your group"]) end
    if (order or customer and customer.dest or ns.Shelf.Kept(key)) and inviteAgain(msg) then return hears(msg, L["invited again"]) end
  end
  if order and order.agreed and not asksNew and has(text, AGREE) then return hears(msg, L["on the way"]) end
  -- "yes, 2" to someone who had asked for it free, or "1 more" after buying.
  if not order and not customer and n and read and read.kinds == 0 and (read.number or read.yes or read.more)
    and not parsed.dest and not parsed.portal then
    local kind = recent(n.want and n.wantAt, GROUPED_FOR) and n.want or recent(n.bought, BOUGHT_FOR) and (read.number or read.more)
      and ns.Supplies.LastKind(key) or nil
    if kind then
      order = ns.Supplies:Add(msg.sender, "whisper", msg.class, { [kind] = read.number or 1 })
      if not order then return false end
      order.said, n.want = msg.text, nil
      order.sure = { [kind] = (read.number ~= nil or read.more) or nil }
      Counter.Reply(order, { text = msg.text })
      return hears(msg, L["food and water order"])
    end
  end
  return false
end

-- They asked for it free and were told the price: "yes, 2" is an order.
function Counter.ToldPrice(key, supply)
  if not supply then return end
  local n = note(key)
  n.want, n.wantAt = (supply.food and not supply.water) and "food" or "water", GetTime()
end

function Counter.MarkGrouped(key)
  note(key).grouped = GetTime()
end

function Counter.JoinedMine(name, portal)
  note(ns.Key(name)).grouped = GetTime()
  local customer = ns.Customers:Find(ns.Key(name))
  if portal and customer and customer.dest then return say(name, "groupedPortal") end
  say(name, portal and "joinMinePortal" or "joinMineGoods")
end

-- In the trade ---------------------------------------------------------------------

-- What a short payment gets told. Always the whole order.
function Counter.ShortText(name, offered, owed)
  local key = ns.Key(name)
  local customer, order = ns.Customers:Find(key), ns.Supplies:Find(key)
  local more = { amount = money(offered), owed = money(owed), missing = money(owed - offered) }
  if customer and customer.dest then
    local portal = math.max(0, ns.Customers:Owed(customer))
    if portal > 0 and owed > portal then
      if order then more.kinds = kindsOf(order) else more.kinds = L["water"] end
      return fill(key, offered == portal and "onlyPortal" or "shortBoth", more)
    end
    if portal > 0 then return fill(key, "shortPortal", more) end
  end
  if customer and not order then return fill(key, "shortPortal", more) end
  return fill(key, "shortGoods", more)
end

function Counter.TellShort(name, offered, owed)
  send(name, Counter.ShortText(name, offered, owed), true)
end

local function namedGoods(got)
  return ns.Messages:NamedGoods(got)
end

-- After a trade: thanks for what they really got. With a portal still to
-- come, that too. Returns true when it says something about the portal.
function Counter.Thanks(name, got, tip, customer)
  local key = ns.Key(name)
  note(key).bought = GetTime()
  local more = { named = namedGoods(got), tip = money(tip or 0) }
  local city = customer and ns.Customers:HasPaid(customer) and ns.PortalByKey(customer.dest)
  if city then
    more.city = city.name
    ns.Help.Others(customer)
    more.there = customer.there or ""
    local open = ns.Portals:IsOpen(customer.dest)
    local template = open and "thanksGoodsOpen" or customer.there and "thanksGoodsWait" or "thanksGoodsNext"
    if open then customer.toldClick = true end
    say(name, template, more, true)
    if (tip or 0) > 0 then customer.tipThanked = true end
    return true
  end
  say(name, (tip or 0) > 0 and "thanksGoodsTip" or "thanksGoods", more, true)
  return false
end

-- Trading you for more than there is: they hear that the rest is being made, and
-- the trade stays open. Only when it takes long and someone else wants to pay for
-- a portal, or had ordered before them, which cannot go on while this window is open,
-- are they asked to close it.
local QUICK = 45
function Counter.NotYet(order)
  if not Counter.Plain(order.key) or order.toldLater or ns.Conjure.Missing(order) <= 0 then return end
  local more = { short = goodsShort(order), wait = ns.Conjure.Wait(order) }
  if (Counter.PortalsWait(order.key) or ns.Conjure.Ahead(order)) and ns.Conjure.Seconds(order) > QUICK then
    order.toldLater, order.making = true, true
    say(order.name, "notYet", more, true)
  elseif not order.toldMaking then
    order.toldMaking = true
    say(order.name, "making", more, true)
  end
end

-- Paid for more than you gave: it is not a tip, the rest is still to come.
function Counter.StillDue(name, order)
  if goodsShort(order) == "" then return end
  say(name, "stillDue", { short = goodsShort(order) }, true)
end

-- They said it is too much not long ago: talk about free water is no request.
function Counter.Refused(key)
  local n = notes[key]
  return n ~= nil and recent(n.refused, 600)
end

function Counter.Bought(key)
  note(key).bought = GetTime()
end

-- Friends one person paid for ------------------------------------------------------

local PLACES_FOR = 300
local places = {}

function Counter.PaidFor(customer)
  local size = customer.party or 1
  local price = ns.db.profile.price
  if size < 2 or price <= 0 then return end
  local count = math.min(size, math.floor(customer.paid / price)) - 1
  if count > 0 then
    places[customer.key] = { name = customer.name, left = count, dest = customer.dest, at = GetTime() }
  end
end

-- Someone took the portal unpaid: maybe one of the friends another customer paid for.
function Counter.IsFriend(customer, city)
  for key, entry in pairs(places) do
    if GetTime() - entry.at > PLACES_FOR then
      places[key] = nil
    elseif key ~= customer.key and entry.left > 0 and (entry.dest == nil or entry.dest == city) then
      entry.left = entry.left - 1
      return entry.name
    end
  end
  return nil
end

-- Reminders ------------------------------------------------------------------------

-- They just came into your group: what to do next, unless they read it a moment ago.
local JUST_TOLD = 12
function Counter.CameIn(customer)
  local key = customer.key
  if not plain(key) or not customer.dest or customer.pickup or customer.with or ns.WalkUp.HandOn(key) then return end
  if tradingWith(key) or recent(note(key).quoted, JUST_TOLD) then return end
  local trade = ns.Trade:Current()
  if trade and trade.name then return end
  local order = ns.Supplies:Find(key)
  local owed = ns.Customers:Owed(customer) + (order and ns.Supplies:Value(order) or 0)
  say(customer.name, "cameIn", { owed = money(owed) })
end

-- Someone else is in your trade window: those who wait hear about it once, and
-- the first of them again when it is over.
local TRADE_LASTS = 5
local tradeWith, tradeSince

local function line_(now)
  local list = {}
  for _, customer in ipairs(ns.Customers:All()) do
    if not customer.demo and customer.unit and customer.status == "joined" and customer.dest and plain(customer.key)
      and not customer.pickup and not customer.with and not tradingWith(customer.key) and not ns.WalkUp.HandOn(customer.key)
      and not ns.Customers:HasPaid(customer) and ns.CanSee(customer.unit) then
      list[#list + 1] = customer
    end
  end
  table.sort(list, function(a, b) return (a.since or now) < (b.since or now) end)
  return list
end

local function queue(now)
  local trade = ns.Trade:Current()
  local who = trade and trade.name and ns.Key(trade.name) or nil
  if who ~= tradeWith then tradeWith, tradeSince = who, now end
  local list = line_(now)
  if who then
    if now - tradeSince < TRADE_LASTS then return end
    for i, customer in ipairs(list) do
      if not customer.toldMoment then
        customer.toldMoment = true
        say(customer.name, i == 1 and "momentNext" or "momentFew")
      end
    end
    return
  end
  local first = list[1]
  if first and first.toldMoment and not first.toldReady then
    first.toldReady, first.toldTrade = true, true
    -- "Trade me 50s" has only just gone out: that is the same thing.
    if recent(first.askedTrade, 15) then return end
    local order = ns.Supplies:Find(first.key)
    say(first.name, "readyNow", { owed = money(ns.Customers:Owed(first) + (order and ns.Supplies:Value(order) or 0)) })
  end
end

-- Someone stands by you and has not paid for their portal yet.
function Counter.PortalsWait(key)
  for _, customer in ipairs(ns.Customers:All()) do
    if not customer.demo and customer.key ~= key and customer.unit and customer.status == "joined" and customer.dest
      and not customer.pickup and not ns.Customers:HasPaid(customer) and ns.CanSee(customer.unit) then return true end
  end
  return false
end

local NO_TRADE_AFTER, NOT_IN_AFTER = 30, 30
local TICK = 2

local function remind(customer, now)
  if customer.demo or not customer.unit or not plain(customer.key) or customer.pickup then return end
  if ns.WalkUp.HandOn(customer.key) then return end
  local waited = now - (customer.since or now)
  local trade = ns.Trade:Current()
  if trade and trade.name and customer.status == "joined" then return end
  if customer.status == "joined" and customer.dest and not customer.toldTrade and waited >= NO_TRADE_AFTER
    and not ns.Customers:HasPaid(customer) and not tradingWith(customer.key) and not customer.with and not customer.withAsked
    and ns.CanSee(customer.unit) then
    customer.toldTrade, customer.askedTrade = true, now
    local order = ns.Supplies:Find(customer.key)
    local owed = ns.Customers:Owed(customer) + (order and ns.Supplies:Value(order) or 0)
    say(customer.name, "tradeMe", { owed = money(owed) })
  elseif customer.status == "ported" and not customer.toldClick and waited >= NOT_IN_AFTER
    and (ns.Portals:Left(customer.dest) or 0) > 5 and ns.CanSee(customer.unit) then
    customer.toldClick = true
    say(customer.name, "clickIt")
  end
end

local wasIn = {}

-- Left your group without buying: they changed their mind, nothing is said.
local function resigned(now)
  for _, order in ipairs({ unpack(ns.Supplies:All()) }) do
    if not order.demo and (order.paid or 0) <= 0 and not ns.Customers:Find(order.key) then
      if ns.Group:Has(order.key) then
        wasIn[order.key] = now
      elseif wasIn[order.key] and now - wasIn[order.key] > 6 and not tradingWith(order.key) then
        wasIn[order.key] = nil
        ns.Log.Add("group", order.name, "", L["left without buying, order dropped"])
        ns.Supplies:Remove(order)
      end
    end
  end
end

function Counter:Tick()
  if not ns.Session:IsOpen() or ns.Demo:Active() then return end
  local now = GetTime()
  for _, customer in ipairs(ns.Customers:All()) do remind(customer, now) end
  queue(now)
  resigned(now)
  -- Somebody came for a portal while the water for this trade is still being made.
  local trade = ns.Trade:Current()
  local buyer = trade and trade.name and ns.Supplies:Find(ns.Key(trade.name))
  if buyer and ns.Dispense:Short() then Counter.NotYet(buyer) end
end

function Counter:OnOpenChanged(_, open)
  if open then return end
  for _, entry in pairs(pending) do self:CancelTimer(entry.timer) end
  pending = {}
end

function Counter:OnEnable()
  self:ScheduleRepeatingTimer("Tick", TICK)
  self:RegisterMessage(ns.OPEN_CHANGED, "OnOpenChanged")
  -- Blocked by mistake before friends and cancelled trades were understood.
  if not ns.db.global.pardoned1 then
    ns.db.global.pardoned1 = true
    if ns.db.global.blocked["absurd ditties"] then ns.Group:Unblock("Absurd Ditties") end
  end
end
