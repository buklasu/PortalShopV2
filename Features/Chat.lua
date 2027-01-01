local _, ns = ...

local L = ns.L
local Chat = ns.addon:NewModule("Chat", "AceEvent-3.0")
ns.Chat = Chat

local Customers, Parser = ns.Customers, ns.Parser

local AD_CONTEXT = 900
local BUSY_REPEAT = 1
local INVITE_WAIT = 2
local ORDER_ANSWER = 10

local function reply(customer, template, window)
  ns.Messages:Reply(customer, template, window)
end

local function log(where, sender, message, result)
  ns.Log.Add(where, sender, message, result)
end

function Chat.OutcomeText(outcome, customer)
  return outcome .. (customer.dest and (" " .. customer.dest) or "")
end

local function offeredCities(parsed, customer)
  local pickup = customer and customer.pickup
  local wanted = {}
  for _, key in ipairs(parsed.list) do
    local open = pickup and ns.Pickup:Reaches(customer, key) or (not pickup and ns.Pickup:Sells(key))
    if open then wanted[#wanted + 1] = key end
  end
  return wanted
end

local function stillUnclear(customer)
  if not customer.reasked then
    customer.reasked = true
    reply(customer, "which", 10)
  elseif not customer.unclear then
    customer.unclear = true
    ns.Notify(string.format(L["%s: city unclear. Click the city in the row."], customer.name), "warn", 20)
    ns.PlayAlert()
  end
  return "unclear"
end

local function resolve(customer, parsed, wanted)
  if #wanted == 1 or (#wanted > 1 and parsed.correction) then
    customer.dest = wanted[#wanted]
    customer.asked, customer.unclear = nil, nil
    return "set"
  end
  if #wanted > 1 then
    customer.dest = nil
    customer.asked = true
    reply(customer, "which", 10)
    return "asked"
  end
  if parsed.dest then
    -- They want to come to where you are: you can only port away from here.
    reply(customer, parsed.dest == ns.Portals:Here() and "elsewhere" or "unknown", 30)
    return "refused"
  end
  if customer.asked and not customer.dest then return stillUnclear(customer) end
  return "none"
end

local function confirm(customer, before)
  if ns.Counter.IsGrouped(customer.key) and not Customers:HasPaid(customer) and ns.Counter.Quote(customer) then return end
  if not Customers:HasPaid(customer) then
    if not ns.Messages:Together(customer) then reply(customer, "confirm", 1) end
  elseif before == nil and customer.paid > 0 and (ns.Messages:IsOn("thanks") or ns.Portals:IsOpen(customer.dest)) then
    ns.Group:Thank(customer)
  else
    reply(customer, "confirmPaid", 1)
    ns.Group:ThankTip(customer)
  end
end

function Chat.FromElsewhere(parsed)
  local place, origin = ns.Pickup:Place(parsed)
  return place ~= nil and not ns.Pickup:Ready(origin)
end

local function greeting(customer, held)
  if held and ns.Pickup:OnTrip() then return customer.dest and "away" or "awayAsk" end
  if customer.dest and ns.Pickup:Unplaced(customer) then return "pickupHome" end
  if customer.pickup then return customer.dest and "pickupQuote" or "pickupAsk" end
  if customer.dest then return held and "quoteHeld" or "quote" end
  return held and "askHeld" or "ask"
end

function Chat.Welcome(customer, outcome)
  if not ns.Portals:CanPort() then
    reply(customer, "noRunes", 60)
    Customers:Drop(customer)
    return
  end
  if ns.Group:MustPayFirst(customer) then
    ns.Group:AskPayFirst(customer)
    return
  end
  local template = greeting(customer, Customers:Held(customer))
  if customer.dest and (template == "quote") and ns.Counter.Quote(customer) then
    -- Told once it is known whether they can be invited.
  elseif customer.dest then
    reply(customer, template, 30)
  elseif outcome == "none" then
    customer.asked = true
    if template ~= "ask" or not ns.Counter.AskCity(customer) then reply(customer, template, 30) end
  end
  ns.Group:Invite(customer)
end

local function wantsPortal(parsed, customer, wanted)
  local thanks = parsed.thanks and not parsed.dest
  if customer ~= nil and customer.asked == true and not thanks then return true end
  local advertised = GetTime() - ns.Ads:LastPostedAt() < AD_CONTEXT
  return ns.Intent.Whisper(parsed, customer ~= nil, advertised, #wanted)
end

local function followUp(customer, outcome, before)
  local status = customer.status
  local autoInvite = ns.db.profile.autoInvite
  if autoInvite and ns.Flow.Is(status, "answers") then
    Chat.Welcome(customer, outcome)
    return
  end
  if autoInvite and status == "invited" then ns.Group:Invite(customer) end
  if customer.dest and customer.dest ~= before then confirm(customer, before) end
end

-- Someone dealing with you who only says "1 stack": water, or food when that
-- is all they have ordered. The whisper that follows names it.
local function readStacks(parsed, customer, key)
  if parsed.supply or not parsed.bareStacks or not (customer or parsed.dest) then return end
  local order = ns.Supplies:Find(key)
  local food = order and (order.food or 0) > 0 and (order.water or 0) == 0
  parsed.supply = { [food and "food" or "water"] = parsed.bareStacks }
end

local function supplyOnly(parsed)
  return parsed.supply ~= nil and not parsed.portal and not parsed.invite and parsed.dest == nil
end

local function addOrder(msg, parsed, template)
  if not ns.Supplies:On() then return nil end
  -- WalkUp already read this whisper into the order ("2 more water").
  local order = msg.ordered and ns.Supplies:Find(msg.key)
    or ns.Supplies:Add(msg.sender, "whisper", msg.class, parsed.supply)
  if order and not msg.ordered and Customers:Find(msg.key) and ns.WalkUp then ns.WalkUp.Note(order, msg.text) end
  local customer = Customers:Find(msg.key)
  if msg.ordered and order then
    -- Answered there already; only a new city can still change the sum.
    if customer and not ns.WalkUp.HandOn(msg.key) then ns.Messages:Together(customer) end
    return order
  end
  if order and template then
    if not (customer and ns.Messages:Together(customer)) then reply(order, template, 10) end
  end
  return order
end

local function supplyWhisper(customer, parsed, msg)
  if not ns.Supplies:On() then
    log("whisper", msg.sender, msg.text, L["ignored: food and water are off"])
    return
  end
  local kept, off = ns.Supplies:Keep(parsed.supply)
  if not kept then
    log("whisper", msg.sender, msg.text, ns.Supplies.OffText(off))
    return
  end
  local talk = not customer and ns.WalkUp ~= nil
  local order = addOrder(msg, parsed, customer and "supplyAdded" or not talk and "supplyQuote" or nil)
  if order and talk then
    order.said, order.class = msg.text, order.class or msg.class
    ns.WalkUp.Talk(order, msg.text)
  end
  local result = order and L["food and water order"] or L["ignored: too many food and water orders"]
  log("whisper", msg.sender, msg.text, result)
  ns.Changed()
end

local function answersOrder(customer, parsed, msg)
  if customer or parsed.supply or parsed.portal or parsed.dest then return false end
  return (parsed.invite or parsed.affirm) and ns.Supplies:Find(msg.key) ~= nil
end

local function orderAnswer(msg)
  reply(ns.Supplies:Find(msg.key), "supplyQuote", ORDER_ANSWER)
  log("whisper", msg.sender, msg.text, L["food and water order"])
end

local function fetched(customer, parsed, place, origin)
  if place then return ns.Pickup:Ready(origin) end
  if customer and (customer.unit or customer.pickup) then return false end
  return ns.Pickup:ToHere(parsed) and ns.Pickup:Any()
end

-- People asked in chat, got invited, but were in another group and dropped.
-- If they whisper you soon after ("how much?"), that counts as their request.
local BUSY_MEMORY = 600
local busyMemory = {}

function Chat.RememberBusy(customer)
  busyMemory[customer.key] = { dest = customer.dest, at = GetTime() }
end

function Chat.ForgetBusy(key)
  busyMemory[key] = nil
end

local function cameBack(key)
  local seen = busyMemory[key]
  if not seen then return nil end
  busyMemory[key] = nil
  if GetTime() - seen.at > BUSY_MEMORY then return nil end
  return seen
end

-- "Can I buy it too?" from someone who saw your ad or a customer of yours.
local WANTS_IT = { "can i buy", "can i get one", "can i get it", "can i have one", "could i get one", "could i buy", "i want one", "i want it too",
  "i want to buy", "one for me", "^%s*me too", "^%s*me 2%s*$" }

function Chat.WantsIt(text)
  local lower = string.lower(text or "")
  local _, words = string.gsub(lower, "%S+", "")
  if words > 7 then return false end
  for _, pattern in ipairs(WANTS_IT) do
    if string.find(lower, pattern) then return true end
  end
  return false
end

local function portalWhisper(customer, parsed, msg)
  local place, origin = ns.Pickup:Place(parsed)
  local pickup = fetched(customer, parsed, place, origin)
  local wanted = offeredCities(parsed, pickup and { pickup = true, origin = origin } or customer)
  local back = not customer and cameBack(msg.key)
  if not customer and not back and Chat.WantsIt(msg.text) and not ns.Sellers.Has(msg.key) and not ns.Rivals.Muted(msg.key) then
    customer = Customers:Add(msg.sender, "whisper", msg.class)
    customer.asked, customer.fromInvite, customer.replied = true, true, true
    reply(customer, "mineAsk", 60)
    log("whisper", msg.sender, msg.text, L["wants one too, asked if they want a portal"])
    ns.Changed()
    return
  end
  if not back and not wantsPortal(parsed, customer, wanted) then
    log("whisper", msg.sender, msg.text, L["ignored: no request"])
    return
  end
  local fresh = customer == nil
  customer = customer or Customers:Add(msg.sender, "whisper", msg.class)
  if back and back.dest and #wanted == 0 then customer.dest = back.dest end
  if pickup then ns.Pickup:Mark(customer, place, origin) end
  customer.replied = true
  ns.Counter.Bid(customer, msg.text)
  if fresh then customer.party = Chat.PartySize(msg.text) end
  local before = customer.dest
  local outcome
  if Chat.FromElsewhere(parsed) then
    reply(customer, "elsewhere", 30)
    outcome = "refused"
    log("whisper", msg.sender, msg.text, L["refused: starts in another city"])
  else
    outcome = resolve(customer, parsed, wanted)
    log("whisper", msg.sender, msg.text, Chat.OutcomeText(outcome, customer))
  end
  -- Both in one message: the goods first, so one whisper has the whole sum.
  local both = parsed.supply and outcome ~= "refused" and customer.dest and ns.Supplies:On() and ns.Counter.Plain(msg.key)
  if both then addOrder(msg, parsed) end
  if outcome == "refused" then
    if fresh then Customers:Drop(customer) end
  else
    followUp(customer, outcome, before)
  end
  if both then
    ns.Messages:Together(customer)
  elseif parsed.supply then
    addOrder(msg, parsed, outcome == "refused" and "supplyQuote" or "supplyAdded")
  elseif outcome == "set" then
    ns.Messages:Together(customer)
  end
  ns.Changed()
end

local function summonWhisper(customer, msg)
  log("whisper", msg.sender, msg.text, string.format(L["ignored: %s"], L["summons"]))
  if customer and customer.source ~= "invite" then return end
  ns.Sellers.Seen(msg)
  if customer and customer.paid == 0 and not customer.unit then
    Customers:Drop(customer, L["sells summons, dropped"])
    ns.Changed()
  end
end

local REFUSE = { "^%s*no%s*$", "^%s*nah", "^%s*nope", "^%s*no thanks", "^%s*no ty", "^%s*no thx", "^%s*nvm",
  "^%s*not now" }
local PARTY = { "(%d+) of us", "we are (%d+)", "we're (%d+)", "were (%d+)", "(%d+) people", "(%d+) ppl",
  "(%d+) players", "(%d+) persons", "group of (%d+)", "party of (%d+)", "for (%d+)%f[%s%p%z]", "(%d+) ports", "(%d+) portals" }
local PARTY_MAX = 40

local function refuses(text)
  local lower = string.lower(text)
  for _, pattern in ipairs(REFUSE) do
    if string.find(lower, pattern) then return true end
  end
  return false
end

function Chat.PartySize(text)
  local lower = " " .. Parser.WithoutTimes(string.lower(text)) .. " "
  for _, pattern in ipairs(PARTY) do
    local count = tonumber(string.match(lower, pattern))
    if count and count >= 2 and count <= PARTY_MAX then return count end
  end
  return nil
end

-- A group asks: everyone joins and pays, or one pays the deal for all.
local function groupAsk(customer, msg)
  local party = Chat.PartySize(msg.text)
  if not party or party == customer.party then return end
  customer.party = party
  if ns.Counter.Plain(customer.key) and customer.dest and not ns.Group:Has(customer.key) then
    ns.Counter.Quote(customer)
  elseif ns.Counter.Plain(customer.key) then
    ns.Counter.Say(customer.name, "partyPrice", { count = tostring(party),
      sum = ns.Money.Text(Customers:Price(customer) * party) })
    customer.toldParty = party
  else
    reply(customer, "groupDeal", 5)
  end
  log("whisper", msg.sender, msg.text, string.format(L["group of %d, deal %s"], party,
    ns.Money.Text(Customers:Deal(customer))))
  ns.Notify(string.format(L["%s is a group of %d. All: %s, one pays for everyone: %s."], customer.name, party,
    ns.Money.Text(Customers:Price(customer) * party), ns.Money.Text(Customers:Deal(customer))), "info", 15)
end

-- Someone new who wants it for nothing: told once that it is not free, and
-- not invited. Asking again without "free" is a normal request.
local function wantsItFree(msg)
  if Customers:Find(msg.key) or ns.Supplies:Find(msg.key) or msg.class == "MAGE" then return false end
  local parsed = Parser.Parse(msg.text)
  if not (parsed.portal or parsed.dest or parsed.supply) or ns.Leads.IgnoredBy(msg.text) then return false end
  if parsed.free and ns.Counter.Refused(msg.key) then
    log("whisper", msg.sender, msg.text, L["said no before, left alone"])
    return true
  end
  local told = ns.Leads.TellNotFree(parsed, msg, "whisper")
  if told then ns.Counter.ToldPrice(msg.key, parsed.supply) end
  return told
end

-- "1 stack of each": of water and of food.
local function ofEach(msg)
  local text = string.lower(msg.text)
  local from, to, count = string.find(text, "(%d*)%s*stacks?%s+of%s+each")
  if not from then from, to, count = string.find(text, "(%d*)%s*stacks?%s+each%f[%A]") end
  if not from or ns.Supplies:Find(msg.key) then return msg end
  local parsed = Parser.Parse(msg.text)
  if parsed.supply or parsed.sellHard then return msg end
  count = count ~= "" and count or "1"
  local copy = {}
  for key, value in pairs(msg) do copy[key] = value end
  copy.text = string.sub(msg.text, 1, from - 1) .. count .. " water and " .. count .. " food" .. string.sub(msg.text, to + 1)
  return copy
end

-- "im in org now": they made it, whatever was said a moment ago.
local function isHere(text)
  text = string.lower(text or "")
  if string.find(text, "%f[%a]i?'?a?m back%f[%A]") then return true end
  return string.find(text, "%f[%a]org") ~= nil or string.find(text, "%f[%a]here%f[%A]") ~= nil or string.find(text, "%f[%a]og%f[%A]") ~= nil
end

-- "Need some water, not a port": the word port is no request there.
local function goodsNotPortal(text)
  local rest, count = string.gsub(string.lower(text), "%f[%a]not?%s+a?n?%s*port[al]*s?%f[%A]", " ")
  if count == 0 then return nil end
  local parsed = Parser.Parse(rest)
  return parsed.supply and not parsed.dest and parsed or nil
end

function Chat:OnWhisper(msg)
  if ns.Session:IsOpen() and ns.Help.After(msg) then return end
  msg = ofEach(msg)
  if ns.Group.Far(msg.key) and not Customers:Find(msg.key) and not isHere(msg.text) then
    log("whisper", msg.sender, msg.text, L["in another city, told a moment ago"])
    return
  end
  if ns.Counter:Listen(msg) then return end
  if not msg.guild and ns.Rivals:Heard(msg, "whisper") then return end
  if ns.Help:Answer(msg) then return end
  if wantsItFree(msg) then return end
  if ns.WalkUp and (ns.WalkUp:OnWhisper(msg) or ns.WalkUp:ChangeOrder(msg) or ns.WalkUp:Generic(msg)) then return end
  local parsed = goodsNotPortal(msg.text) or Parser.Parse(msg.text)
  local portals = ns.Portals:Any()
  if not portals and not parsed.supply then return end
  local customer = Customers:Find(msg.key)
  if not customer and msg.class == "MAGE" then
    log("whisper", msg.sender, msg.text, L["ignored: sender is a mage"])
    return
  end
  readStacks(parsed, customer, msg.key)
  local ignored = not customer and ns.Leads.IgnoredBy(msg.text)
  if ignored then
    log("whisper", msg.sender, msg.text, ignored)
    return
  end
  -- "Im doing lockpick, not portals": no request at all.
  if not customer and not parsed.dest and not parsed.supply and not parsed.buyStrong
    and string.find(string.lower(msg.text), "%f[%a]not?%s+a?n?%s*port[al]*s?%f[%A]") and not string.find(msg.text, "?", 1, true) then
    log("whisper", msg.sender, msg.text, L["says it is not about a portal"])
    return
  end
  if parsed.summon then return summonWhisper(customer, msg) end
  if customer and customer.fromInvite and not customer.unit and customer.status == "lead" and refuses(msg.text) then
    log("whisper", msg.sender, msg.text, L["no portal wanted"])
    Customers:Drop(customer)
    ns.Changed()
    return
  end
  if customer then
    ns.Pickup:Heard(customer)
    groupAsk(customer, msg)
    -- Paid, or was in another group, and not with you yet: whatever they
    -- write ("inv", "try again", "I paid"), they get your invite again.
    if not ns.Group:Has(customer.key) and (Customers:HasPaid(customer)
      or customer.status == "busy" and not ns.Counter.IsGrouped(customer.key)) then
      if ns.Group:Invite(customer, true) then log("whisper", msg.sender, msg.text, L["invited again"]) end
    end
  end
  -- They invited you and only want food or water: no portal customer at all.
  if customer and customer.fromInvite and not customer.dest and customer.paid <= 0 and parsed.supply and supplyOnly(parsed)
    and not parsed.portal then
    Customers:Drop(customer)
    customer = nil
  end
  if answersOrder(customer, parsed, msg) then return orderAnswer(msg) end
  -- You are talking to them yourself: "no only water" answers you, it is not
  -- a new order. One that names an amount still is.
  if parsed.supply and not customer and supplyOnly(parsed) and ns.WalkUp and ns.WalkUp.HandOn(msg.key)
    and not ns.WalkUp.Counted(msg.text) then
    log("whisper", msg.sender, msg.text, L["ignored: you are talking to them yourself"])
    return
  end
  if parsed.supply and (supplyOnly(parsed) or not portals) then
    supplyWhisper(customer, parsed, msg)
  else
    portalWhisper(customer, parsed, msg)
  end
end

function Chat:OnCustomerChat(customer, msg, where)
  local parsed = Parser.Parse(msg.text)
  local wanted = offeredCities(parsed, customer)
  local awaiting = customer.asked == true and not customer.dest
  if where ~= "chat" then readStacks(parsed, customer, msg.key) end
  local supply = where ~= "chat" and parsed.supply ~= nil
  if #wanted == 0 and not (awaiting and parsed.dest) then
    if supply and addOrder(msg, parsed, "supplyAdded") then
      log(where, msg.sender, msg.text, L["food and water order"])
      ns.Changed()
    end
    return
  end
  local before = customer.dest
  local outcome = resolve(customer, parsed, wanted)
  log(where, msg.sender, msg.text, Chat.OutcomeText(outcome, customer))
  local order = supply and addOrder(msg, parsed)
  if customer.dest and customer.dest ~= before then confirm(customer, before) end
  if order and not msg.ordered and not ns.Messages:Together(customer) then reply(order, "supplyAdded", 10) end
  ns.Changed()
end

function Chat:OnGroup(msg)
  -- A water buyer who wants a portal too: the same as in a whisper.
  if not Customers:Find(msg.key) and ns.Supplies:Find(msg.key) and Parser.Parse(msg.text).dest then
    return self:OnWhisper(msg)
  end
  if ns.Counter:Listen(msg) then return end
  if Customers:Find(msg.key) and ns.Rivals:Heard(msg, "group") then return end
  if ns.Help:Answer(msg) then return end
  if ns.WalkUp and ns.WalkUp:OnGroupChat(msg) then return end
  local customer = Customers:Find(msg.key)
  if not customer then return end
  ns.Pickup:Heard(customer)
  self:OnCustomerChat(customer, msg, "group")
end

local function answerInvite(sender, class)
  if not ns.Session:IsOpen() or not ns.Portals:Any() then return end
  local key = ns.Key(sender)
  if ns.Rescue:OnBreak() and not Customers:Find(key) and not ns.Supplies:Find(key) then return ns.Rescue.Away(sender) end
  if ns.Rivals.Muted(key) or (ns.Rivals.Is(key, class) and not Customers:Find(key)) then
    log("invite", sender, "", ns.Sellers.Has(key) and string.format(L["ignored: %s"], L["seller ad"])
      or L["ignored: sender is a mage"])
    return
  end
  if ns.Group:IsBlocked(key) then return ns.Group:TellBlocked(sender, key) end
  if not ns.Portals:CanPort() then return end
  local known = Customers:Find(key)
  if not known and ns.Supplies:Find(key) then return ns.Help.TellOwnParty(sender, false) end
  local customer = known or Customers:Add(sender, "invite")
  if customer.unit then return end
  if not Customers:HasPaid(customer) and (customer.dest or ns.Help.CityOf(key)) then
    customer.dest = customer.dest or ns.Help.CityOf(key)
    return ns.Help.TellOwnParty(sender, true)
  end
  if ns.Group:MustPayFirst(customer) then return ns.Group:AskPayFirst(customer) end
  if ns.db.profile.askBeforeInvite ~= false and not known then
    customer.asked, customer.fromInvite = true, true
    reply(customer, "mineAsk", 60)
    log("invite", sender, "", L["invited you, asked if they want a portal"])
    ns.Changed()
    return
  end
  local held = Customers:Held(customer)
  local template = held and "mineHeld" or "mine"
  if held and ns.Pickup:OnTrip() then template = customer.dest and "away" or "awayAsk" end
  reply(customer, template, 60)
  ns.Group:Invite(customer)
  ns.Changed()
end

local INVITER_GUID = 6

function Chat:PARTY_INVITE_REQUEST(_, sender, ...)
  local class = ns.ClassOf((select(INVITER_GUID, ...)))
  if not ns.Session:IsOpen() or not ns.db.profile.declineInvites or not ns.Portals:Any() then return end
  sender = ns.Text(sender)
  if not sender or ns.Tavern.Owns(ns.Key(sender)) or not ns.Test.AllowsName(sender) then return end
  ns.DeclineInvite()
  C_Timer.After(INVITE_WAIT, function()
    if ns.Session:IsOpen() and ns.Help.InvitesAfterWrong(sender, class) then return end
    answerInvite(sender, class)
  end)
end

local BUSY = ns.SystemPattern("ERR_ALREADY_IN_GROUP_S")
local DECLINED = ns.SystemPattern("ERR_DECLINE_GROUP_S")
local SYSTEM = {
  { pattern = BUSY, outcome = "busy" },
  { pattern = DECLINED, outcome = "declined" },
  { pattern = ns.SystemPattern("ERR_BAD_PLAYER_NAME_S"), outcome = "declined" },
}

local function inviteFailed(customer, outcome)
  if outcome == "busy" then
    ns.Group:Busy(customer)
  elseif customer.paid > 0 then
    Customers:SetStatus(customer, "left")
  else
    -- That was a no. Asking again is a new request, like anyone else's.
    ns.Group.Forget(customer.key)
    Customers:Drop(customer, L["declined the invite"])
  end
  ns.Changed()
end

-- An invite the game says nothing about (no "You have invited", no "already in
-- a group") went nowhere, mostly because their own join request is waiting.
local INVITE_ANSWER = 3
local answered = {}
local INVITED = ns.SystemPattern and ns.SystemPattern("ERR_INVITE_PLAYER_S")

function Chat.WatchInvite(customer)
  local key, at = customer.key, GetTime()
  answered[key] = nil
  C_Timer.After(INVITE_ANSWER, function()
    if answered[key] and answered[key] >= at then return end
    if ns.Group:Has(key) or customer.status ~= "invited" or Customers:Find(key) ~= customer then return end
    log("group", customer.name, "", L["invite got no answer from the game"])
    ns.Notify(string.format(L["Your invite to %s went nowhere. If they asked to join, accept their request."],
      customer.name), "warn", 12)
  end)
end

function Chat:CHAT_MSG_SYSTEM(_, message)
  message = ns.Text(message)
  if not message then return end
  local invited = INVITED and string.match(message, INVITED)
  if invited then answered[ns.Key(invited)] = GetTime() end
  local declined = DECLINED and string.match(message, DECLINED)
  if declined then ns.Supplies.Declined(ns.Key(declined)) end
  local joining = Chat.JoinLine(message)
  if joining then
    Chat.JoinRequest(joining)
    return
  end
  if ns.Session:IsOpen() and string.find(string.lower(message), "join", 1, true) then
    log("debug", "", message, L["system line with join"])
  end
  local busy = BUSY and string.match(message, BUSY)
  if busy and ns.Supplies:Find(ns.Key(busy)) and not Customers:Find(ns.Key(busy)) then
    if ns.Counter.Plain(ns.Key(busy)) then return ns.Counter.Busy(ns.Supplies:Find(ns.Key(busy)).name) end
    ns.Help.TellOwnParty(ns.Supplies:Find(ns.Key(busy)).name, false)
    return
  end
  for _, rule in ipairs(SYSTEM) do
    local name = rule.pattern and string.match(message, rule.pattern)
    local customer = name and Customers:Find(ns.Key(name))
    if customer and customer.status == "invited" then
      inviteFailed(customer, rule.outcome)
      return
    end
  end
end

local function hideRepeatBusy(_, _, message)
  message = ns.Text(message)
  local name = message and BUSY and string.match(message, BUSY)
  local customer = name and Customers:Find(ns.Key(name))
  return customer ~= nil and customer.busySince ~= nil and GetTime() - customer.busySince > BUSY_REPEAT
end

-- Someone asks to join your group ("X requests to join your group"). A paid
-- customer, or one who already told you where to, gets your invite at once;
-- someone new is asked first, like someone who invited you. Your own invite is
-- sent instead of answering their request: inviting is what the addon may do.
local REQUEST_GAP = 10
local requestedAt = {}

local suggestedBy = {}

local function pendingRequests()
  local list = {}
  local info = C_PartyInfo
  if not info or not info.GetNextPendingInviteConfirmation or not info.GetInviteConfirmationInfo then return list end
  local ok, guid = pcall(info.GetNextPendingInviteConfirmation)
  if not ok or not guid or ns.IsSecret(guid) then return list end
  local okInfo, _, name = pcall(info.GetInviteConfirmationInfo, guid)
  name = okInfo and ns.Text(name) or nil
  if name then
    list[#list + 1] = name
    local okBy, _, by = pcall(info.GetInviteReferralInfo or function() end, guid)
    suggestedBy[ns.Key(name)] = okBy and ns.Text(by) or nil
  end
  return list
end

function Chat.JoinRequest(sender)
  if not ns.Session:IsOpen() or not ns.Portals:Any() or not ns.Test.AllowsName(sender) then return end
  local key = ns.Key(sender)
  if key == ns.playerKey then return end
  local now = GetTime()
  if requestedAt[key] and now - requestedAt[key] < REQUEST_GAP then return end
  requestedAt[key] = now
  if ns.Group:IsBlocked(key) then return ns.Group:TellBlocked(sender, key) end
  if ns.Group:Has(key) then return end
  if ns.Rescue:OnBreak() and not Customers:Find(key) and not ns.Supplies:Find(key) then return ns.Rescue.Away(sender) end
  if suggestedBy[key] and ns.Help.Suggested(sender, suggestedBy[key]) then return end
  local customer = Customers:Find(key)
  if customer and (Customers:HasPaid(customer) or customer.dest or customer.status ~= "lead" or not customer.fromInvite) then
    -- While their request waits, an invite from you goes nowhere: the
    -- request itself has to be accepted, and that click is yours.
    log("invite", sender, "", L["asked to join: accept their request"])
    if not customer.dest then
      customer.asked = true
      reply(customer, Customers:HasPaid(customer) and "askPaid" or "ask", 30)
    end
    ns.Notify(string.format(L["%s asks to join your group. Click Accept on the request."], sender), "good", 15)
    ns.Changed()
    return
  end
  if customer or ns.Rivals.Muted(key) or ns.Sellers.Has(key) then return end
  if not ns.Portals:CanPort() then return end
  customer = Customers:Add(sender, "invite")
  if ns.Group:MustPayFirst(customer) then return ns.Group:AskPayFirst(customer) end
  customer.asked, customer.fromInvite = true, true
  reply(customer, "mineAsk", 60)
  log("invite", sender, "", L["asked to join, asked if they want a portal"])
  ns.Notify(string.format(L["%s asks to join. They were asked if they want a portal."], sender), "info", 10)
  ns.Changed()
end

function Chat:GROUP_INVITE_CONFIRMATION()
  for _, name in ipairs(pendingRequests()) do Chat.JoinRequest(name) end
end

-- Asked again every few seconds: not every client sends the event.
function Chat.PollRequests()
  if not ns.Session:IsOpen() then return end
  for _, name in ipairs(pendingRequests()) do Chat.JoinRequest(name) end
end

-- A join request as a chat line, in the words this client uses.
local JOIN_LINES = {
  "^(.-) has requested to join", "^(.-) requests to join", "^(.-) wants to join", "^(.-) would like to join",
  "^(.-) asks to join", "^(.-) has asked to join",
}

-- Names can have a space ("Virve Rosti"); a link and "X's friend" in front are dropped.
function Chat.JoinLine(message)
  local text = string.gsub(message, "|H[^|]*|h%[?([^%]|]*)%]?|h", "%1")
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|r", "")
  for _, pattern in ipairs(JOIN_LINES) do
    local name = string.match(text, pattern)
    if name and name ~= "" then
      name = string.match(name, "'s friend (.+)$") or name
      name = string.match(name, "^%s*(.-)%s*$")
      if name ~= "" and #name <= 40 then return name end
    end
  end
  return nil
end

-- What this client shows for group requests goes in the log, so the next
-- missed one can be read there.
local function notePopup(which, text, ...)
  if not ns.Session:IsOpen() or type(which) ~= "string" then return end
  local upper = string.upper(which)
  if not (string.find(upper, "INVITE") or string.find(upper, "JOIN") or string.find(upper, "GROUP")
    or string.find(upper, "PARTY")) then return end
  if upper == "PARTY_INVITE" then return end
  local shown = ns.Text(text)
  log("debug", which, shown or "", L["group popup seen"])
  for _, name in ipairs(pendingRequests()) do Chat.JoinRequest(name) end
  local name = shown and Chat.JoinLine(shown)
  if name then Chat.JoinRequest(name) end
end

function Chat:OnEnable()
  self:RegisterEvent("CHAT_MSG_SYSTEM")
  self:RegisterEvent("PARTY_INVITE_REQUEST")
  pcall(self.RegisterEvent, self, "GROUP_INVITE_CONFIRMATION")
  if StaticPopup_Show then hooksecurefunc("StaticPopup_Show", notePopup) end
  ns.AddChatFilter("CHAT_MSG_SYSTEM", hideRepeatBusy)
end
