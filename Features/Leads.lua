local _, ns = ...

local L = ns.L
local Leads = {}
ns.Leads = Leads

local Customers, Parser, Intent = ns.Customers, ns.Parser, ns.Intent

local OFFER_GAP = 1800
local SUPPLY_PREFIX = "supply:"

local offeredAt = {}

local function reply(customer, template, window)
  ns.Messages:Reply(customer, template, window)
end

local function log(sender, message, result)
  ns.Log.Add("chat", sender, message, result)
end

local function isMage(msg)
  return msg.class == "MAGE"
end

local function routeOf(parsed, msg)
  local place, origin = ns.Pickup:Place(parsed)
  local here = place == nil and not msg.nearby and ns.Pickup:ToHere(parsed) and ns.Pickup:Any()
  return { place = place, origin = origin, pickup = place ~= nil or here }
end

local function reachable(parsed, route)
  if route.pickup then return ns.Portals:Known(parsed.dest) ~= nil and parsed.dest ~= parsed.origin end
  return ns.Pickup:Sells(parsed.dest)
end

function Leads.IgnoreList()
  local list = {}
  for line in string.gmatch(ns.db.profile.ignoreWords or "", "[^\n]+") do
    local phrase = string.match(line, "^%s*(.-)%s*$")
    if phrase ~= "" then list[#list + 1] = phrase end
  end
  return list
end

function Leads.IgnoredBy(text)
  local phrase = Parser.Mentions(text, Leads.IgnoreList())
  return phrase and string.format(L["ignored: has \"%s\""], phrase) or nil
end

local function skipReason(parsed, msg, route)
  if isMage(msg) then return L["ignored: sender is a mage"] end
  local ignored = Leads.IgnoredBy(msg.text)
  if ignored then return ignored end
  local place = route.place
  if place and not ns.Pickup:Ready(route.origin) then return string.format(L["ignored: starts in %s"], place) end
  if parsed.dest and not reachable(parsed, route) then return L["ignored: city not offered"] end
  return nil
end

local function offerTemplate(customer)
  if customer.dest and ns.Pickup:Unplaced(customer) then return "pickupHomeOffer" end
  if customer.pickup then return customer.dest and "pickupOffer" or "pickupOfferAny" end
  return customer.dest and "offer" or "offerAny"
end

local function approach(customer, key, nearby, sure)
  local profile = ns.db.profile
  local now = GetTime()
  if profile.inviteChat and (sure or nearby) and ns.Portals:CanPort() then
    ns.Chat.Welcome(customer, customer.dest and "set" or "none")
    return L["invited"]
  end
  if ns.Portals:Paused() or ns.Pickup:OnTrip() then
    customer.offerWaits, customer.nearby, customer.sure = true, nearby, sure
    if ns.Pickup:OnTrip() then return L["listed, offer waits: you are on a pickup"] end
    return L["listed, offer waits: a portal is open"]
  end
  local due = not offeredAt[key] or now - offeredAt[key] > OFFER_GAP
  local template = offerTemplate(customer)
  local offers = profile.autoOffer and not profile.quiet and ns.Messages:IsOn(template)
  if offers and ns.Portals:CanPort() and due then
    offeredAt[key] = now
    customer.offered = true
    reply(customer, template, OFFER_GAP)
    return L["offer sent"]
  end
  return L["listed"]
end

local function inStock(order)
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if order[kind] and ns.Stock.Count(ns.Conjure.Promise(order, kind)) > 0 then return true end
  end
  return false
end

local function take(request)
  local key, sender, message = request.key, request.sender, request.message
  if not ns.Session:IsOpen() or Customers:Find(key) or ns.Group.Far(key) then return end
  local customer = Customers:Add(sender, "channel", request.class)
  customer.said, customer.saidIn = message, request.where
  if request.pickup then ns.Pickup:Mark(customer, request.place, request.origin) end
  customer.dest = request.dest or customer.dest
  ns.Counter.Bid(customer, message)
  local order
  if request.supply and ns.Supplies:On() then order = ns.Supplies:Add(sender, "channel", request.class, request.supply) end
  if order and customer.dest and not request.pickup and ns.Counter.Plain(key) and ns.db.profile.autoOffer then
    -- The price first; the invite once they answer.
    order.said, order.offered, customer.offered = message, true, true
    ns.WalkUp.Note(order, message)
    ns.Counter.Both(customer, { offer = true, text = message })
    log(sender, message, ns.Chat.OutcomeText(L["offer sent"], customer))
    ns.Changed()
    return
  end
  log(sender, message, ns.Chat.OutcomeText(approach(customer, key, request.nearby, request.sure), customer))
  if order and ns.WalkUp and inStock(order) and not order.offered then
    order.said, order.offered = message, true
    pcall(ns.WalkUp.Talk, order, message, true)
  end
  ns.Changed()
end

local function offerSupply(order, key)
  local profile = ns.db.profile
  if not inStock(order) then return L["listed, none in your bags"] end
  local id, now = SUPPLY_PREFIX .. key, GetTime()
  local offers = profile.autoOffer and not profile.quiet and ns.Messages:IsOn("supplyOffer")
  if not offers or (offeredAt[id] and now - offeredAt[id] <= OFFER_GAP) then
    return L["listed"]
  end
  offeredAt[id] = now
  order.offered = true
  if ns.WalkUp then ns.WalkUp.Talk(order, order.said, true) else reply(order, "supplyOffer", OFFER_GAP) end
  return L["offer sent"]
end

local function takeSupply(request)
  local key, sender, message = request.key, request.sender, request.message
  if not ns.Session:IsOpen() or not ns.Supplies:On() or ns.Supplies:Find(key) then return end
  local order = ns.Supplies:Add(sender, "channel", request.class, request.supply)
  if not order then return end
  order.said, order.saidIn = message, request.where
  log(sender, message, offerSupply(order, key))
  ns.Changed()
end

local function supplyRequest(parsed, msg)
  local ignored = Leads.IgnoredBy(msg.text)
  local kept, off = ns.Supplies:Keep(parsed.supply)
  if isMage(msg) then
    log(msg.sender, msg.text, L["ignored: sender is a mage"])
  elseif ignored then
    log(msg.sender, msg.text, ignored)
  elseif not ns.Supplies:On() then
    log(msg.sender, msg.text, L["ignored: food and water are off"])
  elseif not kept then
    log(msg.sender, msg.text, ns.Supplies.OffText(off))
  elseif not ns.Supplies:Find(msg.key) then
    takeSupply({
      message = msg.text, sender = msg.sender, key = msg.key, supply = parsed.supply, class = msg.class,
      where = msg.where,
    })
  end
end

local function portalRequest(parsed, msg, sure)
  local route = routeOf(parsed, msg)
  local skip = skipReason(parsed, msg, route)
  if skip then
    log(msg.sender, msg.text, skip)
    return
  end
  local named = parsed.origin ~= nil or parsed.town ~= nil
  take({
    message = msg.text, sender = msg.sender, key = msg.key, dest = parsed.dest, class = msg.class,
    nearby = msg.nearby or (named and not route.place), supply = parsed.supply, pickup = route.pickup,
    place = route.place, origin = route.origin, sure = sure, where = msg.where,
  })
end

-- They ask for it free: only told the price, never listed or invited.
-- False when it is free for them after all.
function Leads.TellNotFree(parsed, msg, where)
  if not parsed.free or ns.TipsOnly() or ns.Free.Is(msg.key) or ns.Sellers.Has(msg.key) then return false end
  local portal = ns.Portals:Any() and (parsed.portal or parsed.dest) or not parsed.supply
  if not portal and not ns.Supplies:On() then return false end
  if ns.Session:IsOpen() and (where == "whisper" or ns.db.profile.autoOffer) then
    reply({ name = msg.sender, key = msg.key, paid = 0, dest = parsed.dest },
      portal and "notFree" or "notFreeSupply", where == "whisper" and 60 or OFFER_GAP)
  end
  ns.Log.Add(where, msg.sender, msg.text, L["not invited: wants it free, told the price"])
  return true
end

function Leads:SendWaiting()
  if not ns.Session:IsOpen() or ns.Portals:Paused() or ns.Pickup:OnTrip() then return end
  for _, customer in ipairs(Customers:All()) do
    if customer.offerWaits and customer.status == "lead" and not customer.demo then
      customer.offerWaits = nil
      if customer.pickup and not ns.Pickup:Can(customer) then
        Customers:Drop(customer, L["no way to pick them up, dropped"])
      else
        local outcome = approach(customer, customer.key, customer.nearby, customer.sure)
        log(customer.name, "", ns.Chat.OutcomeText(outcome, customer))
      end
      ns.Changed()
    end
  end
end

function Leads:OnPublic(msg)
  if ns.Rescue:OnBreak() and not ns.Customers:Find(msg.key) then return end
  local portals = ns.Portals:Any()
  local known = portals and Customers:Find(msg.key)
  if known then
    if known.status ~= "unpaid" then
      if known.status ~= "lead" then ns.Chat:OnCustomerChat(known, msg, "chat") end
      return
    end
    -- Left without buying: that was a no. Asking again is a new request.
    Customers:Drop(known)
  end
  if not ns.db.profile.readChannels or msg.watched == false then return end
  if ns.Rivals.IsAd(msg.text) then
    ns.Sellers.Seen(msg)
    log(msg.sender, msg.text, string.format(L["ignored: %s"], L["seller ad"]))
    return
  end
  if ns.Shelf.Kept(msg.key) and #msg.text <= 24 and string.find(string.lower(msg.text), "%f[%a]inv") then
    return ns.Chat:OnWhisper(msg)
  end
  local parsed = Parser.Parse(msg.text)
  local kind, reason, sure = Intent.Portal(parsed, ns.Sellers.Names())
  if kind == Intent.SELL then ns.Sellers.Seen(msg) end
  local buysPortal = portals and kind == Intent.BUY
  -- "tb" from someone who asked a while ago: still about that portal.
  if portals and parsed.dest and not parsed.sellHard and (parsed.words or 9) <= 3 and ns.Shelf.Kept(msg.key) then
    buysPortal, sure = true, true
  end
  if parsed.free and not isMage(msg) and not Leads.IgnoredBy(msg.text)
    and (buysPortal or Intent.Supply(parsed) == Intent.SUPPLY) and Leads.TellNotFree(parsed, msg, "chat") then
    return
  end
  if buysPortal and not parsed.dest and ns.Counter.NoPortal(msg.text) then
    log(msg.sender, msg.text, L["ignored: city not offered"])
    return
  end
  if buysPortal then
    portalRequest(parsed, msg, sure)
  elseif Intent.Supply(parsed) == Intent.SUPPLY then
    supplyRequest(parsed, msg)
  elseif portals and (parsed.portal or (parsed.mage and kind ~= Intent.GROUP)) then
    log(msg.sender, msg.text, string.format(L["ignored: %s"], reason))
  end
end
