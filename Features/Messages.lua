local _, ns = ...

local L = ns.L
local Messages = ns.addon:NewModule("Messages", "AceTimer-3.0")
ns.Messages = Messages

local DEFAULT_WINDOW = 15
local WHISPER_GAP = 1.2

local WHISPERS = {
  quote = {
    L["Sure! {city} is {price}. Inviting you - trade me and I open it."],
    L["{city} for {price}, invite is on the way. Trade me and it opens."],
  },
  ask = {
    L["Sure! Portals are {price}. Inviting you - where to? {cities}"],
    L["Portals are {price}, invite is on the way. Where to? {cities}"],
  },
  quoteHeld = { L["{city} is {price}. A portal is open right now, I'll invite you once it closes."] },
  askHeld = { L["Portals are {price}. A portal is open right now, I'll invite you once it closes. Where to? {cities}"] },
  mineHeld = {
    L["I'll invite you instead, so I can port everyone. A portal is open right now, you're next once it closes. It's {price}."],
  },
  askPaid = { L["Got your {paid}, thanks! Where to? {cities}"] },
  unknown = { L["Sorry, I can't do that one. I have: {cities}"] },
  offer = { L["Hi! I can open a portal from {where} to {city} for {price}. Whisper me 'inv' and I'll invite you."] },
  offerAny = { L["Hi! Mage in {where} - portals to {cities} for {price}. Whisper me the city and I'll invite you."] },
  which = { L["Which one - {options}?"] },
  confirm = { L["{city} it is! Trade me {price} and I open it."] },
  confirmPaid = { L["{city} it is."] },
  mine = { L["I'll invite you instead, so I can port everyone. It's {price}."] },
  mineAsk = {
    L["Hi! I sell portals, {price} per person. Want one? Where to? {cities} If you're a group, each of you joins me and pays {price}."],
  },
  groupDeal = {
    L["{party} of you: each joins my group and pays {price}, {partyTotal} in all. If one of you pays for everyone, {partyDeal}."],
  },
  elsewhere = { L["I'm in {where} and can only port from here: {cities}"] },
  short = { L["Got {paid}, the portal is {price} - {missing} more please."] },
  shortTrade = { L["You put in {paid}, the portal is {price}. Add {missing} more please."] },
  thanksTip = { L["Got it, and thanks for the {tip} tip! {city} is next."] },
  tipNote = { L["Thanks for the {tip} tip!"] },
  busy = { L["You're in a group. Leave it and I'll invite you again."] },
  busyAsk = { L["You're in a group. Leave it and whisper me, I'll invite you right away."] },
  thanks = {
    L["Thanks! Your portal to {city} opens in a moment."],
    L["Thanks! {city} is coming right up."],
  },
  thanksOpen = { L["Thanks! {city} is open, just click it."] },
  tipThanks = { L["Thanks a lot for the tip!"] },
  open = {
    L["Portal to {city} is open. Safe travels!"],
    L["{city} is open - have a good trip!"],
  },
  noRunes = { L["Sorry, I'm out of runes right now."] },
  payFirst = { L["It's {price}. Please trade me first, then I'll invite you."] },
  wrongCity = { L["You're in {zone} and I'm in {where}, so I can't port you from here. Please leave the group."] },
  comeHere = { L["I'm in {where}. Come over to me there and I'll port you."] },
  pickup = {
    L["You're in {zone}, so I'll come to you. Go into the inn and stay there. With the pickup it's {price}, trade me once I'm there."],
  },
  pickupOffer = {
    L["Hi! I can pick you up in {zone} and port you to {city} for {price}. Whisper me 'inv', then wait in the inn."],
  },
  pickupOfferAny = {
    L["Hi! I can pick you up in {zone} and port you to {cities} for {price}. Whisper me the city, then wait in the inn."],
  },
  pickupQuote = {
    L["Sure! I'll pick you up in {zone}: {city} for {price}. Inviting you - wait in the inn and trade me once I'm there."],
  },
  pickupAsk = {
    L["Sure! I'll pick you up in {zone}, it's {price}. Inviting you - where to? {cities} Wait in the inn."],
  },
  pickupHome = { L["Sure! I'm in {where} myself, so I'll come and get you. With the pickup it's {price}. Inviting you."] },
  pickupHomeOffer = {
    L["Hi! I'm in {where} myself and can come and get you. With the pickup it's {price}. Whisper me 'inv' and I'll invite you."],
  },
  pickupComing = { L["On my way to you now. Stay in the inn!"] },
  away = { L["I'm picking someone up right now. {city} is {price}, I'll invite you once I'm back in {home}."] },
  awayAsk = {
    L["I'm picking someone up right now. Portals are {price}, I'll invite you once I'm back in {home}. Where to? {cities}"],
  },
  pickupRest = {
    L["I can't reach you yet, the scroll needs you resting. Go into the inn in {zone} and tell me when you're in."],
  },
  supplyQuote = {
    L["Sure! {goods} is {supplyTotal}. Trade me and it goes right in."],
    L["{goods} for {supplyTotal}, just trade me and I put it in."],
  },
  supplyAdded = { L["I add {goods} for {supplyTotal} too. It goes into the same trade."] },
  supplyOffer = { L["Hi! I have {goods} for {supplyTotal}. Trade me and it goes right in."] },
  supplyAsk = { L["Hi! Conjured {kinds} is {supplyPrice} per stack of 20. How many stacks do you want?"] },
  caught = { L["You took my portal to {city} without paying. Trade me {price} and you're cleared."] },
  reported = {
    L["You took a portal without paying and were reported. No portals for you until {until}. Pay {mage} to be cleared."],
  },
  cleared = { L["Thanks, we're square. You're no longer blocked."] },
  blocked = { L["Sorry, TaxiPortal can no longer offer you its services. Take care!"] },
  supplyThanks = { L["Thanks! Enjoy your {goods}."] },
}

local TIP_WHISPERS = {
  quote = {
    L["Sure! Inviting you to {city}, it's free - tips welcome."],
    L["{city} is on me, invite is on the way. Tips welcome!"],
  },
  confirm = { L["{city} it is! Tips are welcome."] },
  pickup = {
    L["You're in {zone}, so I'll come to you. Go into the inn and stay there. It's free, tips welcome."],
  },
  pickupQuote = {
    L["Sure! I'll pick you up in {zone} and port you to {city}, free - tips welcome. Inviting you, wait in the inn."],
  },
  supplyAdded = { L["I add {goods} too. It goes into the same trade."] },
  supplyAsk = { L["Hi! Conjured {kinds} is free, tips welcome. How many stacks of 20 do you want?"] },
  mineAsk = { L["Hi! I port for free, tips welcome. Want one? Where to? {cities} If you're a group, each of you joins me."] },
  groupDeal = { L["{party} of you: each joins my group and I port you all, tips welcome."] },
}

local TELEPORTS = {
  pickup = {
    L["You're in {zone}, so I'll teleport over to you. Stay there. With the pickup it's {price}, trade me once I'm there."],
  },
  pickupOffer = {
    L["Hi! I can teleport to {zone} and port you to {city} for {price}. Whisper me 'inv' and wait for me there."],
  },
  pickupOfferAny = {
    L["Hi! I can teleport to {zone} and port you to {cities} for {price}. Whisper me the city and wait for me there."],
  },
  pickupQuote = {
    L["Sure! I'll teleport to {zone}: {city} for {price}. Inviting you - stay there and trade me once I've arrived."],
  },
  pickupAsk = { L["Sure! I'll teleport to {zone}, it's {price}. Inviting you - where to? {cities}"] },
  pickupComing = { L["Teleporting to you now. Find me on your map and come over!"] },
}

local TIP_TELEPORTS = {
  pickup = { L["You're in {zone}, so I'll teleport over to you. Stay there. It's free, tips welcome."] },
  pickupQuote = {
    L["Sure! I'll teleport to {zone} and port you to {city}, free - tips welcome. Inviting you, stay there."],
  },
}

local SPARE = {
  quote = true, mine = true, confirm = true, confirmPaid = true, thanks = true, thanksOpen = true, open = true,
  tipThanks = true,
  short = true, supplyAdded = true, supplyThanks = true, wrongCity = true, comeHere = true, pickup = true,
  pickupComing = true, caught = true, reported = true, cleared = true, blocked = true,
}

local ADS_ONE = {
  L["WTS Portal from {where} to {city} - {price}. Whisper me \"inv\" for an instant invite."],
  L["WTS Mage portal from {where} to {city} for {price}. /w me \"inv\", the invite is instant."],
  L["WTS Portal {where} > {city}, {price}. Whisper me \"inv\" and I'll invite you right away."],
}

local ADS_MANY = {
  L["WTS Portals from {where} to {cities} - {price} each. Whisper me the city for an instant invite."],
  L["WTS Mage portals from {where} to {cities}, {price} each. /w me the city, the invite is instant."],
  L["WTS Portals out of {where}: {cities}, {price} each. Whisper me the city and I'll invite you right away."],
}

local GOODS = {
  water = { L["a stack of water"], L["%d stacks of water"] },
  food = { L["a stack of food"], L["%d stacks of food"] },
}

local AD_SUPPLIES = L["Also selling {supplies}, {supplyPrice} a stack."]
local AD_PICKUP = L["Somewhere else? I pick you up from any inn for {pickupPrice}."]
local AD_TELEPORT = L["In {reach}? I teleport over and pick you up for {pickupPrice}."]
local AD_LIMIT = 255

local ADS_SUPPLIES_ONLY = {
  L["WTS {supplies}, {supplyPrice} a stack. Whisper me and trade me, lower levels too."],
  L["WTS Conjured {supplies}, {supplyPrice} per stack of 20. /w me and trade me."],
}

local PRICED_ADS = {
  one = ADS_ONE, many = ADS_MANY, suppliesOnly = ADS_SUPPLIES_ONLY, supplies = AD_SUPPLIES, pickup = AD_PICKUP,
  teleport = AD_TELEPORT,
}

local TIP_ADS = {
  one = {
    L["Free portal from {where} to {city}, tips welcome. Whisper me \"inv\" for an instant invite."],
    L["Mage portal from {where} to {city} for free, tips welcome. /w me \"inv\", the invite is instant."],
    L["Free portal {where} > {city}, tip what you like. Whisper me \"inv\" and I'll invite you right away."],
  },
  many = {
    L["Free portals from {where} to {cities}, tips welcome. Whisper me the city for an instant invite."],
    L["Mage portals from {where} to {cities} for free, tips welcome. /w me the city, the invite is instant."],
    L["Free portals out of {where}: {cities}, tip what you like. Whisper me the city and I'll invite you."],
  },
  suppliesOnly = {
    L["Free {supplies}, tips welcome. Whisper me and trade me, lower levels too."],
    L["Conjured {supplies} for free, tip what you like. /w me and trade me."],
  },
  supplies = L["Free {supplies} too."],
  pickup = L["Somewhere else? I pick you up from any inn too."],
  teleport = L["In {reach}? I teleport over and pick you up too."],
}

local function money(copper, russian)
  if russian then return ns.Russian.Money(copper) end
  return ns.Money.Text(copper)
end

local function priceText(copper, russian)
  if ns.TipsOnly() then return russian and ns.Russian.FREE or L["free, tips welcome"] end
  return money(copper, russian)
end

local repliedAt = {}
local russianKeys = {}
local outbox = {}
local pumping = false

local function sold(kind)
  return ns.Supplies:Sells(kind) and ns.Stock.Offer(kind) or nil
end

local function supplies()
  local water, food = sold("water"), sold("food")
  if water and food and water.level == food.level then
    return string.format(L["level %d water and food"], water.level)
  end
  if water and food then return string.format(L["level %d water and level %d food"], water.level, food.level) end
  if water then return string.format(L["level %d water"], water.level) end
  if food then return string.format(L["level %d food"], food.level) end
  if not ns.Supplies:Sells("food") then return L["water"] end
  if not ns.Supplies:Sells("water") then return L["food"] end
  return L["water and food"]
end

local function goodsPart(order, kind, stacks, russian)
  local entry, best = ns.Conjure.Promise(order, kind)
  if russian then return ns.Russian.Goods(kind, stacks, entry and entry.level, best) end
  if not entry then return stacks == 1 and GOODS[kind][1] or string.format(GOODS[kind][2], stacks) end
  local name = ns.Stock.Short(entry)
  local level = string.format(best and L["level %d, best I can make"] or L["level %d"], entry.level)
  if stacks == 1 then return string.format(L["a stack of %s (%s)"], name, level) end
  return string.format(L["%d stacks of %s (%s)"], stacks, name, level)
end

local function goodsText(order, russian)
  local parts = {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local stacks = order[kind]
    if stacks and stacks > 0 then parts[#parts + 1] = goodsPart(order, kind, stacks, russian) end
  end
  return table.concat(parts, russian and ns.Russian.AND or L[" and "])
end

local function addSupply(out, customer, russian)
  local own = customer.water or customer.food
  local order = (not own and ns.Supplies:Find(customer.key)) or customer
  local each = ns.Supplies:Price()
  out.goods = goodsText(order, russian)
  out.supplyPrice = priceText(each, russian)
  out.supplies = supplies()
  out.supplyTotal = priceText(order.extra and ns.Supplies:Value(order) or ns.Supplies:Stacks(order) * each, russian)
  local water, food = (order.water or 0) > 0, (order.food or 0) > 0
  out.kinds = water and food and L["water and food"] or food and L["food"] or L["water"]
  return out
end

local function cityName(key, russian)
  local portal = key and ns.PortalByKey(key)
  if not portal then return nil end
  return russian and ns.Russian.Name(key) or portal.name
end

local function values(customer, russian)
  local price = ns.Customers:Price(customer)
  local reach = ns.Pickup:Menu(customer)
  local where = russian and cityName(ns.Portals:Here(), true) or ns.Portals:Where()
  return addSupply({
    price = priceText(price, russian),
    city = cityName(customer.dest, russian) or "",
    cities = ns.Portals:Cities(reach, russian),
    options = ns.Portals:Choices(reach, russian),
    where = where,
    home = cityName(ns.Pickup:Home(), russian) or ns.Portals:Where(),
    zone = customer.zone or "",
    paid = money(customer.paid, russian),
    missing = money(price - customer.paid, russian),
    mage = customer.mage or "",
    ["until"] = customer.untilText or "",
    party = tostring(customer.party or 1),
    tip = money(customer.paid and ns.Customers:Tip(customer) or 0, russian),
    partyTotal = money(price * (customer.party or 1), russian),
    partyDeal = money(ns.Customers:Deal(customer), russian),
  }, customer, russian)
end

local function custom()
  return ns.db.profile.whisperText
end

local function pick(key, priced, tips)
  return (ns.TipsOnly() and tips[key]) or priced[key]
end

function Messages:Default(key, hops)
  local lines = (hops and pick(key, TELEPORTS, TIP_TELEPORTS)) or pick(key, WHISPERS, TIP_WHISPERS)
  return lines and table.concat(lines, "\n")
end

local function russianDefault(key, hops)
  local texts = ns.Russian
  local lines = (hops and pick(key, texts.TELEPORTS, texts.TIP_TELEPORTS)) or pick(key, texts.WHISPERS, texts.TIP_WHISPERS)
  return lines and table.concat(lines, "\n")
end

function Messages:Text(key, russian, hops)
  return custom()[key] or (russian and russianDefault(key, hops)) or self:Default(key, hops)
end

function Messages:Heard(key, text)
  if ns.Russian.Has(text) then russianKeys[key] = true end
end

function Messages:IsRussian(key)
  return russianKeys[key] == true
end

function Messages:IsCustom(key)
  return custom()[key] ~= nil
end

function Messages:SetText(key, text)
  if not WHISPERS[key] then return end
  text = table.concat(ns.Templates.Lines(text), "\n")
  custom()[key] = (text ~= "" and text ~= self:Default(key)) and text or nil
end

function Messages:Fills(key)
  local names, seen = {}, {}
  for name in string.gmatch(self:Default(key) or "", "{%w+}") do
    if not seen[name] then
      seen[name] = true
      names[#names + 1] = name
    end
  end
  return names
end

function Messages:Preview(key)
  local price = ns.db.profile.price
  local first = ns.Portals:First()
  local sample = {
    dest = first and first.key,
    paid = key == "short" and math.floor(price / 2) or price,
    zone = L["another zone"],
    water = 2,
    pickup = string.find(key, "^pickup") ~= nil,
    mage = L["another mage"],
    untilText = ns.Reports.Until(time()),
  }
  local lines = {}
  for i, line in ipairs(ns.Templates.Lines(self:Text(key))) do
    lines[i] = ns.Templates.ChatLine(line, values(sample))
  end
  return lines
end

local function silenced()
  return ns.db.profile.whisperOff
end

function Messages:Needed(key)
  return WHISPERS[key] ~= nil and not SPARE[key]
end

function Messages:IsOn(key)
  return not silenced()[key]
end

function Messages:Turn(key, on)
  if WHISPERS[key] then silenced()[key] = not on or nil end
end

function Messages:Pump()
  if not ns.Session:IsOpen() then outbox = {} end
  local item = outbox[1]
  if not item then
    pumping = false
    return
  end
  local wait = item.due - GetTime()
  if wait > 0 then
    self:ScheduleTimer("Pump", wait)
    return
  end
  table.remove(outbox, 1)
  ns.SendWhisper(item.text, item.to)
  self:ScheduleTimer("Pump", WHISPER_GAP)
end

function Messages:Quiet()
  return ns.db.profile.quiet == true
end

function Messages:Whisper(to, text)
  if not ns.Session:IsOpen() or self:Quiet() then return end
  outbox[#outbox + 1] = { to = to, text = text, due = GetTime() + ns.db.profile.replyDelay }
  if pumping then return end
  pumping = true
  self:Pump()
end

function Messages:Farewell(name)
  if not name or name == "" or not self:IsOn("blocked") then return end
  local line = ns.Templates.Pick(self:Text("blocked", false, false))
  if line and not ns.Templates.IsBlank(line) then ns.SendWhisper(ns.Templates.ChatLine(line, {}), name) end
end

function Messages:Reply(customer, template, window)
  if not ns.Session:IsOpen() or self:Quiet() or not self:IsOn(template) then return end
  local id = customer.key .. ":" .. template
  local now = GetTime()
  if repliedAt[id] and now - repliedAt[id] < (window or DEFAULT_WINDOW) then return end
  repliedAt[id] = now
  local russian = russianKeys[customer.key] and not self:IsCustom(template)
  local hops = customer.pickup == true and ns.Pickup:Way(customer.origin) == "teleport"
  local line = ns.Templates.Pick(self:Text(template, russian, hops))
  if line then self:Whisper(customer.name, ns.Templates.ChatLine(line, values(customer, russian))) end
end

local function pickupLine(ads)
  if not ns.Pickup:Any() then return nil end
  return ns.Pickup:Scrolls() > 0 and ads.pickup or ads.teleport
end

local function withPickup(template, pickup, filled)
  local longer = template .. " " .. pickup
  if #ns.Templates.Fill(longer, filled) <= AD_LIMIT then return longer end
  return template
end

local function reach()
  local names = {}
  for _, portal in ipairs(ns.Pickup:Teleports()) do names[#names + 1] = portal.name end
  return ns.Templates.List(names, L[" or "])
end

function Messages:Ad(index)
  local profile = ns.db.profile
  local first = ns.Portals:First()
  local filled = {
    price = priceText(profile.price),
    city = first and first.name or "",
    cities = ns.Portals:Cities(),
    where = ns.Portals:Where(),
    supplyPrice = priceText(profile.supplyPrice),
    supplies = supplies(),
    pickupPrice = priceText(profile.pickupPrice),
    reach = reach(),
  }
  local template = profile.adText
  if ns.Templates.IsBlank(template) then
    local ads = ns.TipsOnly() and TIP_ADS or PRICED_ADS
    local count = ns.Portals:Count()
    local lines = count == 0 and ads.suppliesOnly or count == 1 and ads.one or ads.many
    template = lines[index % #lines + 1]
    if count > 0 and profile.supplies and profile.adSupplies then template = template .. " " .. ads.supplies end
    local pickup = count > 0 and profile.adPickup and pickupLine(ads)
    if pickup then template = withPickup(template, pickup, filled) end
  end
  return ns.Templates.ChatLine(template, filled)
end
