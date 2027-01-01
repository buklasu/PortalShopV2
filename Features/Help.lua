local _, ns = ...

local L = ns.L
local Help = ns.addon:NewModule("Help", "AceEvent-3.0", "AceTimer-3.0")
ns.Help = Help

-- The questions a crowd asks while you work: where you stand, "lower price?",
-- and what to say to someone who walked into the wrong of two open portals.

local TICK = 0.5
local REMEMBER = 900         -- after this long a "wtf" is about something else
local ASK_AGAIN = 60
local WATCH = 90

local dealt = {}             -- who was a portal customer lately, invited or not
local went = {}              -- who got a portal: where they paid for, where they ended up

-- Where you stand -----------------------------------------------------------------

local DEFAULT_SPOTS = {
  orgrimmar = L["near the bank, between the cactus and the campfire"],
}

-- The same for Polish friends.
local POLISH_SPOTS = {
  orgrimmar = "koło banku, na głównej drodze między kaktusem a ogniskiem",
}

function Help.City()
  return ns.Portals:Here() or string.lower(ns.Portals:Where() or "")
end

function Help.Spot()
  local spots = ns.db.profile.spots or {}
  local own = spots[Help.City()]
  if own ~= nil then return own end
  return DEFAULT_SPOTS[Help.City()] or ""
end

function Help.PolishSpot()
  local own = (ns.db.profile.spots or {})[Help.City()]
  return own or POLISH_SPOTS[Help.City()] or ""
end

function Help.SetSpot(text)
  ns.db.profile.spots = ns.db.profile.spots or {}
  text = string.gsub(text or "", "^%s*(.-)%s*$", "%1")
  ns.db.profile.spots[Help.City()] = text ~= DEFAULT_SPOTS[Help.City()] and text or nil
end

-- Reading ---------------------------------------------------------------------------

local WHERE = {
  "where are you", "where are u", "where r u", "where r you", "where you at", "where u at", "where u%f[%A]", "where you%s*$",
  "where ru%f[%A]", "where is the mage", "where do i go", "where do i find", "where do we meet", "where to find", "where to meet",
  "%f[%a]wya%f[%A]", "your location", "ur location", "^%s*location%s*%?*%s*$", "can'?t find you", "cant find u", "can'?t see you",
  "cant see u", "don'?t see you", "dont see u", "where exactly", "where in org", "where in uc", "where in tb",
  "gdzie jeste", "gdzie stoisz", "gdzie ty%f[%A]", "nie widz. ci", "nie moge cie znale",
}
local WRONG = {
  "wrong portal", "wrong port%f[%A]", "wrong city", "wrong one", "wrong place", "wrong way", "wrong town", "wrong click", "missclick", "misclick",
  "not the right portal", "took the wrong", "clicked the wrong", "went to the wrong", "different city", "this is not",
  "this isn'?t", "not where i", "this is thunder", "this is tb", "this is uc%f[%A]", "this is undercity", "this is org", "im in tb", "im in uc%f[%A]",
  "im in thunder", "im in undercity", "opened the wrong", "wrong portal", "zly portal", "zły portal", "nie ten portal", "nie to miasto", "zle miasto", "złe miasto",
}
local UPSET = { "%f[%a]wtf%f[%A]", "what the f", "what the hell", "%f[%a]wth%f[%A]", "%f[%a]omg%f[%A]", "%f[%a]bruh%f[%A]", "co jest", "co to k", "^%s*%?%?+%s*$" }
local GEMS = { "mana gem", "mana ruby", "mana citrine", "mana agate", "mana jade", "mana stone" }
local LOWER = {
  "cheaper", "lower price", "any discount", "discount%?", "too expensive", "too much", "that'?s a lot", "expensive", "can you do %d+", "can u do %d+", "do it for %d+",
  "only have %d+", "only got %d+", "i have %d+ ?s", "i got %d+ ?s", "%d+ ?s ok", "%d+ ?s%?", "%d+ silver ok", "%d+ silver%?", "how about %d+", "^%s*%d+%s*%?%s*$", "taniej", "za drogo", "dasz za %d+",
}

local function has(text, list)
  for _, pattern in ipairs(list) do
    if string.find(text, pattern) then return true end
  end
  return false
end

local function lowered(text)
  return (string.gsub(string.lower(text or ""), "\226\128\153", "'"))
end

function Help.AsksWhere(text)
  return has(lowered(text), WHERE)
end

function Help.SaysWrong(text, upset)
  text = lowered(text)
  return has(text, WRONG) or (upset == true and has(text, UPSET))
end

function Help.WantsLower(text)
  return has(lowered(text), LOWER)
end

local function target(msg)
  local customer = ns.Customers:Find(msg.key)
  return customer or { key = msg.key, name = msg.sender, paid = 0 }
end

-- The city they named, kept when the invite failed. It changes when they name another.
local CITY_FOR = 900
local cities = {}
local KNOWN = { ask = "quote", askHeld = "quoteHeld", which = "quote", askPaid = "thanks", mineAsk = "quote" }

function Help.KeepCity(customer)
  cities[customer.key] = { dest = customer.dest, at = GetTime() }
end

function Help.ForgetCity(key)
  cities[key] = nil
end

function Help.CityOf(key)
  local kept = key and cities[key]
  return kept and GetTime() - kept.at < CITY_FOR and kept.dest or nil
end

-- About to ask "where to?" someone who already said it: use that instead.
function Help.NoNeedToAsk(customer, template)
  if not KNOWN[template] or customer.dest or ns.Customers:Find(customer.key) ~= customer then return template end
  local dest = Help.CityOf(customer.key)
  if not dest or not ns.PortalByKey(dest) then return template end
  customer.dest, customer.asked, customer.unclear = dest, nil, nil
  ns.Log.Add("group", customer.name, "", string.format(L["still %s, as they said before"], ns.PortalByKey(dest).name))
  return KNOWN[template]
end

-- Friends: who suggested whom, who pays for whom ---------------------------------------

local LEADER = {
  "give me lead", "give lead", "pass lead", "gimme lead", "me leader", "me lead%f[%A]", "make me lead", "need lead", "can i have lead", "can i get lead",
  "lead pls", "leader pls", "lead plz", "promote me", "daj lider", "daj mi lider", "daj leada", "daj lead", "lidera",
}
local FOR_ALL = {
  "pay for us", "pay for both", "pay for all", "pay for my friend", "pay for him", "pay for her", "paying for", "i pay for", "for me and my",
  "for the both", "me and my friend", "me and a friend", "my friend too", "place za", "zaplace za", "zapłacę za", "za nas dwoch", "za kolege", "za kolegę",
}
local FRIEND = { "my friend", "my buddy", "my mate", "my gf", "my bf", "my brother", "kolega", "kolege", "kolegę", "kumpel", "kumpla", "ziomek" }
local YES = { "^%s*yes", "^%s*y%s*$", "^%s*ye[psa]?h?%f[%A]", "^%s*yup", "^%s*ya%f[%A]", "^%s*si%s*$", "^%s*tak", "^%s*no tak", "^%s*jo%s*$" }

local function payerWithPlace(except)
  for _, customer in ipairs(ns.Customers:All()) do
    if customer ~= except and not customer.demo and ns.Customers:Spare(customer) > 0 then return customer end
  end
  return nil
end

-- The game shows you "X suggests Y": X is with you, so Y is their friend.
function Help.Suggested(sender, by)
  local payer = ns.Customers:Find(ns.Key(by))
  if not payer or not ns.Group:Has(payer.key) then return false end
  local friend = ns.Customers:Find(ns.Key(sender)) or ns.Customers:Add(sender, "invite")
  friend.with, friend.dest = payer.name, friend.dest or payer.dest
  payer.party = math.max(payer.party or 1, 2)
  ns.Log.Add("invite", sender, "", string.format(L["suggested by %s"], payer.name))
  ns.Notify(string.format(L["%s suggests %s. Click Accept on the request."], payer.name, sender), "good", 15)
  ns.Customers:GivePlace(payer, friend)
  ns.Changed()
  return true
end

-- A new one turns up while someone in your group has a paid place left.
function Help.AskWith()
  for _, customer in ipairs(ns.Customers:All()) do
    if not customer.demo and not customer.with and not customer.withAsked and customer.paid <= 0
      and (customer.status == "lead" or customer.status == "invited" or customer.status == "joined") then
      local payer = payerWithPlace(customer)
      if not payer then return end
      customer.withAsked, customer.there = GetTime(), ns.Templates.FirstName(payer.name)
      ns.Messages:Reply(customer, "withWho", 300)
    end
  end
end

local function friends(msg)
  local text = lowered(msg.text)
  local customer = ns.Customers:Find(msg.key)
  if has(text, LEADER) then
    if customer and customer.party == nil then customer.party = 2 end
    ns.Messages:Reply(target(msg), "noLeader", ASK_AGAIN)
    ns.Log.Add("whisper", msg.sender, msg.text, L["asked for the leader, told no"])
    return true
  end
  if not customer then
    -- The friend was told to whisper "inv": let him in and ask who he is with.
    local payer = payerWithPlace(nil)
    local first = payer and lowered(ns.Templates.FirstName(payer.name))
    local named = first and #first > 2 and string.find(text, first, 1, true) ~= nil
    if not payer or not (named or string.find(text, "%f[%a]inv") or string.find(text, "zapro", 1, true)) then return false end
    if ns.Parser.Parse(msg.text).dest or ns.Group:IsBlocked(msg.key) then return false end
    customer = ns.Customers:Add(msg.sender, "whisper", msg.class)
    customer.dest = payer.dest
    ns.Log.Add("whisper", msg.sender, msg.text, string.format(L["maybe with %s"], payer.name))
    if named then ns.Customers:GivePlace(payer, customer) end
    if not ns.Group:Has(msg.key) then ns.Group:Invite(customer, true) end
    ns.Changed()
    return true
  end
  if customer.paid <= 0 and not customer.with then
    local payer = payerWithPlace(customer)
    local first = payer and lowered(ns.Templates.FirstName(payer.name))
    local named = first and #first > 2 and string.find(text, first, 1, true) ~= nil
    if payer and (named or customer.withAsked and has(text, YES)) then
      ns.Log.Add("whisper", msg.sender, msg.text, string.format(L["with %s"], payer.name))
      return ns.Customers:GivePlace(payer, customer)
    end
  end
  if has(text, FOR_ALL) then
    customer.party = math.max(customer.party or 1, 2)
    if not ns.Customers:HasPaid(customer) then ns.Messages:Reply(customer, "payAll", ASK_AGAIN) end
    ns.Log.Add("whisper", msg.sender, msg.text, L["pays for friends too"])
    ns.Changed()
    return customer.dest ~= nil and ns.Group:Has(customer.key)
  end
  if has(text, FRIEND) then customer.party = math.max(customer.party or 1, 2) end
  return false
end

-- Their own group, or yours: you never go to theirs ----------------------------------

local OWN_GROUP = {
  "can'?t inv", "can'?t invite you", "cannot inv", "join my", "join our", "come to my group", "come to my party",
  "i'?m in a group", "i'?m in a party", "im in group", "im in party", "in a group already", "already in a group",
  "already in group", "already in a party", "have a group", "have a party", "have party", "have group", "got a group", "got a party",
  "mam party", "mam grup", "mam ju. party", "jestem w party", "jestem w grupie", "w grupie jestem", "mam swoj",
  "dolacz do", "dołącz do", "wbij do", "wbijaj do",
}

function Help.OwnGroup(text)
  return has(lowered(text), OWN_GROUP)
end

local pinned, grouped = {}, {}
local PIN_AGAIN = 600

-- Said to be in a group of their own: no more invites for food and water.
function Help.Grouped(key)
  if ns.Counter.IsGrouped(key) then return true end
  if ns.Counter.Plain(key) then return false end
  return grouped[key] ~= nil and GetTime() - grouped[key] < PIN_AGAIN
end

local function pinLink()
  if not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then return nil end
  local map = ns.Number(C_Map.GetBestMapForUnit("player"))
  if not map or C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(map) then return nil end
  local spot = C_Map.GetPlayerMapPosition(map, "player")
  if not spot then return nil end
  local x, y = spot:GetXY()
  x, y = ns.Number(x), ns.Number(y)
  if not x or not y or x <= 0 or y <= 0 then return nil end
  return string.format("|cffffff00|Hworldmap:%d:%d:%d|h[%s]|h|r", map, math.floor(x * 10000 + 0.5),
    math.floor(y * 10000 + 0.5), MAP_PIN_HYPERLINK or "Map Pin Location")
end

function Help.Link()
  local ok, link = pcall(pinLink)
  return ok and link or nil
end

-- Your spot on their map, one click. After the words, so they know it anyway.
function Help.Pin(name, again)
  local key = ns.Key(name)
  if not again and pinned[key] and GetTime() - pinned[key] < PIN_AGAIN then return end
  local ok, link = pcall(pinLink)
  local text = ok and link and ns.Messages:Line("mapPin", { pin = "@PIN@" }, key)
  if not text then return end
  pinned[key] = GetTime()
  local from, to = string.find(text, "@PIN@", 1, true)
  if from then text = string.sub(text, 1, from - 1) .. link .. string.sub(text, to + 1) end
  ns.Messages:Whisper(name, text)
end

-- They are in another group and it is about food and water, or about a portal.
function Help.TellOwnParty(name, portal)
  local key = ns.Key(name)
  if ns.Counter.Plain(key) then
    if Help.Grouped(key) then return end
    ns.Counter.JoinedMine(name, portal)
    ns.Log.Add("invite", name, "", L["in their own group, told where you are"])
    return
  end
  if Help.Grouped(key) then return end
  grouped[key] = GetTime()
  local known = ns.Customers:Find(key)
  if known and portal and not known.dest then known.dest = Help.CityOf(key) end
  ns.Messages:Reply(known or { key = key, name = name, paid = 0 },
    portal and (known and known.dest and "ownPartyCity" or "ownPartyPortal") or "ownParty", PIN_AGAIN)
  Help.Pin(name)
  ns.Log.Add("invite", name, "", L["in their own group, told where you are"])
end

-- Paid and still owed a portal --------------------------------------------------------

local OWED_FOR = 1800
local PAID = {
  "i paid", "i payed", "already paid", "allready", "already payed", "paid you", "paid u", "payed you", "payed u", "gave you", "gave u",
  "didn'?t? use", "didn'?t? get", "didn'?t? take", "didn'?t? click", "missed the port", "missed port", "missed it",
  "zaplaci", "zapłaci", "nie zdazyl", "nie zdąży", "nie wszedlem", "nie wszedłem", "nie wzialem", "nie wziąłem",
}
local UNPAID_WORDS = { "haven'?t paid", "not paid", "will pay", "i'?ll pay", "can i pay", "nie zaplaci", "nie zapłaci" }

local function owedList()
  ns.db.global.owed = ns.db.global.owed or {}
  return ns.db.global.owed
end

-- They paid and nobody saw them arrive.
function Help.Owe(customer)
  if customer.demo or (customer.paid or 0) <= 0 or not customer.dest then return end
  owedList()[customer.key] = { at = time(), dest = customer.dest, paid = customer.paid }
end

-- The city was only worked out from the portal: for ten minutes anyone who
-- comes back for one gets it without paying again.
local GUESS_FOR = 600

function Help.OweGuess(customer, sure)
  if customer.demo then return end
  owedList()[customer.key] = { at = time(), dest = customer.dest, paid = customer.paid, guess = true, sure = sure }
end

function Help.Owed(key)
  local entry = key and owedList()[key]
  if not entry then return nil end
  if time() - entry.at > (entry.guess and GUESS_FOR or OWED_FOR) then
    owedList()[key] = nil
    return nil
  end
  return entry
end

function Help.Settled(key)
  owedList()[key] = nil
end

local function saysPaid(text)
  text = lowered(text)
  return has(text, PAID) and not has(text, UNPAID_WORDS)
end

-- Give them what they paid for: a paid customer again, invited when needed.
local function giveBack(msg, entry)
  local customer = ns.Customers:Find(msg.key) or ns.Customers:Add(msg.sender, "whisper")
  customer.paid = math.max(customer.paid or 0, entry.paid)
  customer.agreedPrice = customer.paid
  customer.dest = customer.dest or entry.dest
  Help.Settled(msg.key)
  ns.Messages:Reply(customer, "paidRight", 30)
  ns.Log.Add("whisper", msg.sender, msg.text, L["paid before, gets the portal"])
  if ns.Group:Has(msg.key) then ns.Group:UpdateRoster() else ns.Group:Invite(customer) end
  ns.Changed()
end

local ARRIVED = { "already there", "already arrived", "already in uc", "already in und", "already in tb", "already in thu",
  "%f[%a]i'?m there", "i arrived", "%f[%a]made it", "got there", "already used", "used the portal", "took the portal" }
local NOT_ARRIVED = { "not there", "never", "didn'?t", "wrong", "cant", "can't", "how ", "%?" }

-- Paid and through: they say so, or come back within ten minutes because the
-- portal they were taken to have used was not theirs. True when dealt with.
function Help.After(msg)
  local customer, entry = ns.Customers:Find(msg.key), Help.Owed(msg.key)
  local paid = customer and (customer.paid or 0) > 0 and ns.Customers:HasPaid(customer) and not customer.pickup
  if not paid and not entry then return false end
  local text = lowered(msg.text)
  if has(text, ARRIVED) and not has(text, NOT_ARRIVED) and not (customer and customer.unit and ns.CanSee(customer.unit)) then
    if paid then
      customer.dest = customer.dest or ns.Portals:LastOpen()
      ns.Session:RecordSale(customer)
      if customer.unit and ns.db.profile.autoKick then ns.Group:QueueKick(customer.name) end
      ns.Customers:Drop(customer, L["done"])
    end
    Help.Settled(msg.key)
    if not ns.WalkUp.HandOn(msg.key) then
      ns.Messages:Reply({ key = msg.key, name = msg.sender, paid = 0 }, "arrived", 300)
    end
    ns.Log.Add("whisper", msg.sender, msg.text, L["says they arrived"])
    ns.Changed()
    return true
  end
  if customer or not entry or not entry.guess or Help.SaysWrong(msg.text) then return false end
  local parsed = ns.Parser.Parse(msg.text)
  if parsed.sellHard or not (saysPaid(msg.text) or parsed.portal or parsed.dest or parsed.invite) then return false end
  customer = ns.Customers:Add(msg.sender, "whisper", msg.class)
  customer.paid, customer.agreedPrice, customer.replied = entry.paid, entry.paid, true
  customer.dest = ns.Portals:Get(parsed.dest) and parsed.dests == 1 and parsed.dest or nil
  customer.asked = customer.dest == nil or nil
  Help.Settled(msg.key)
  ns.Messages:Reply(customer, customer.dest and "paidRight" or "paidWhere", 30)
  ns.Log.Add("whisper", msg.sender, msg.text, L["paid before, gets the portal"])
  if ns.Group:Has(msg.key) then ns.Group:UpdateRoster() else ns.Group:Invite(customer, true) end
  ns.Changed()
  return true
end

-- Wrong portal ------------------------------------------------------------------------

local function remember(customer)
  if customer.demo or not customer.dest then return nil end
  local entry = went[customer.key]
  if not entry or entry.dest ~= customer.dest or GetTime() - entry.at > WATCH then
    entry = { name = customer.name, key = customer.key, dest = customer.dest, at = GetTime() }
    went[customer.key] = entry
  end
  entry.paid = math.max(entry.paid or 0, customer.paid or 0)
  return entry
end

-- Portals you opened that nobody had paid for: a mistake of yours.
local mistakes = {}

function Help:OnPortalOpened(_, key)
  mistakes[key] = nil
  local paidOther = false
  for _, customer in ipairs(ns.Customers:All()) do
    if not customer.demo and customer.unit and customer.dest == key then return end
    if not customer.demo and customer.unit and customer.status == "paid" and customer.dest then paidOther = true end
  end
  if paidOther then mistakes[key] = GetTime() end
end

local function myFault(entry, there)
  return there ~= nil and mistakes[there] ~= nil and not ns.Portals:IsOpen(entry.dest)
end

local function wrongPlace(entry, customer, there)
  entry.there = there
  local portal, meant = ns.PortalByKey(there), ns.PortalByKey(entry.dest)
  ns.Log.Add("portal", entry.name, portal.name, string.format(L["clicked the portal to %s, paid for %s"], portal.name, meant.name))
  if myFault(entry, there) then
    entry.mine, entry.told = true, true
    if customer then ns.Customers:Drop(customer, L["took the portal you opened by mistake"]) end
    ns.Rescue.Wrong(entry, there, entry.paid)
    return
  end
  ns.Notify(string.format(L["%s clicked the wrong portal: %s instead of %s."], entry.name, portal.name, meant.name), "info", 10)
  if ns.Counter.Plain(entry.key) and not entry.told then
    entry.told = true
    ns.Counter.Say(entry.name, "wrongTold", { there = portal.name, city = meant.name })
  end
  if customer and customer.status == "paid" then
    -- Gone through the other one: nothing left to open for them.
    if ns.db.profile.autoKick then ns.Group:QueueKick(customer.name) end
    ns.Customers:Drop(customer, L["took the other portal"])
  end
  ns.Changed()
end

local NO_COME = { "come get", "come for me", "come to me", "pick me up", "port me back", "get me back", "bring me back", "take me back",
  "can u come", "can you come", "u come", "wroc po", "przyjdz" }
local REFUND = { "gold back", "money back", "refund", "give me my", "oddaj", "zwrot" }
local COMING = { "tp back", "teleport back", "port back", "coming back", "come back", "be back", "brb", "on my way", "hearth", "way back", "running back", "fly back",
  "flying back" }
local BACK = { "im back", "i'm back", "back in org", "am back", "again", "one more time", "wrocilem", "jestem z powrotem" }

-- Back on their own: once more, and free this once.
local function onceMore(entry, name, class)
  local customer = ns.Customers:Find(entry.key) or ns.Customers:Add(name, "whisper", class)
  entry.again = true
  went[entry.key] = nil
  customer.dest, customer.agreedPrice, customer.paid, customer.tipThanked = entry.dest, 0, 0, true
  customer.replied, customer.onceMore, customer.asked = true, entry, nil
  ns.Counter.Say(name, "wrongAgain", { city = ns.PortalByKey(entry.dest).name })
  if ns.Group:Has(entry.key) then ns.Group:UpdateRoster() else ns.Group:Invite(customer, true) end
  ns.Changed()
end

-- They invite you after the wrong portal: that is about the one they paid for.
function Help.InvitesAfterWrong(name, class)
  local entry = Help.Went(ns.Key(name))
  if not entry or not entry.told or entry.mine or entry.again or entry.arrived or not ns.Portals:Get(entry.dest) then return false end
  onceMore(entry, name, class)
  ns.Log.Add("invite", name, "", L["back after the wrong portal, free this time"])
  return true
end

-- Joined, but still in the other city: the free one waits for them.
function Help.NotBackYet(customer)
  local entry = customer.onceMore
  if not entry then return end
  entry.again = nil
  went[entry.key] = entry
end

-- What they write after the wrong portal. True when that is dealt with.
local function afterWrong(msg, entry)
  if entry.mine or not entry.told then return false end
  local text = lowered(msg.text)
  local customer = ns.Customers:Find(msg.key)
  if customer and ns.Customers:HasPaid(customer) and customer.paid > 0 then return false end
  local parsed = ns.Parser.Parse(msg.text)
  local function note(result)
    ns.Log.Add("whisper", msg.sender, msg.text, result)
    return true
  end
  if has(text, NO_COME) then
    ns.Counter.Say(msg.sender, "wrongNoCome")
    return note(L["wrong portal: wants you to come"])
  end
  if has(text, REFUND) then
    ns.Counter.Say(msg.sender, "wrongNoRefund")
    return note(L["wrong portal: wants the gold back"])
  end
  -- "Im back, i clicked the TB portal": the city they went to by mistake is no
  -- new wish.
  local back = has(text, BACK)
  local asks = parsed.dest == entry.dest or back and (parsed.dest == nil or parsed.dest == entry.there)
    or parsed.invite and parsed.dest == nil
  if asks and not entry.again and (back or not Help.SaysWrong(msg.text)) and ns.Portals:Get(entry.dest) then
    onceMore(entry, msg.sender, msg.class)
    return note(L["back after the wrong portal, free this time"])
  end
  if not entry.again and has(text, COMING) then return note(L["on the way back after the wrong portal"]) end
  return false
end

-- Someone who paid turns up in another of your cities than the one they paid for.
function Help:Look()
  self:TwoPortals()
  Help.AskWith()
  local units
  local function unitOf(key)
    if not units then
      units = {}
      for _, unit in ipairs(ns.GroupUnits()) do
        local name = ns.UnitFullName(unit)
        if name then units[ns.Key(name)] = unit end
      end
    end
    return units[key]
  end
  for _, customer in ipairs(ns.Customers:All()) do
    dealt[customer.key] = GetTime()
    if (customer.status == "paid" or customer.status == "ported") and not customer.pickup then remember(customer) end
  end
  local now, here = GetTime(), ns.Portals:Here()
  for key, entry in pairs(went) do
    if now - entry.at > REMEMBER then
      went[key] = nil
    elseif here and not entry.there and not entry.arrived and now - entry.at < WATCH then
      local unit = unitOf(key)
      local _, name = nil, nil
      if unit then _, name = ns.CityOf(unit) end
      local there = name and ns.CityKey(name)
      if there and there ~= here then
        if there == entry.dest then
          entry.arrived = true
        elseif ns.Portals:IsOpen(there) then
          wrongPlace(entry, ns.Customers:Find(key), there)
        end
      end
    end
  end
end

function Help.Went(key)
  local entry = key and went[key]
  if not entry or GetTime() - entry.at > REMEMBER then return nil end
  return entry
end

-- Two portals at once -------------------------------------------------------------------

-- The other cities with a portal open now, for the {there} of a whisper.
function Help.Others(customer)
  customer.there = nil
  if not customer.dest then return false end
  local names = {}
  for _, key in ipairs(ns.Portals:OpenKeys()) do
    local portal = key ~= customer.dest and ns.PortalByKey(key)
    if portal then names[#names + 1] = portal.name end
  end
  if #names == 0 then return false end
  table.sort(names)
  customer.there = table.concat(names, L[" and "])
  return true
end

local announced

-- Once for every pair, to the whole group.
function Help:TwoPortals()
  local keys = ns.Portals:OpenKeys()
  if #keys < 2 then
    announced = nil
    return
  end
  table.sort(keys)
  local id = table.concat(keys, ",")
  if id == announced then return end
  announced = id
  if not ns.db.profile.warnTwoPortals or not ns.Session:IsOpen() or ns.Messages:Quiet() then return end
  local names = {}
  for i, key in ipairs(keys) do names[i] = ns.PortalByKey(key).name end
  local text = ns.Messages:Line("twoPortals", { cities = table.concat(names, L[" and "]) })
  if text then ns.SendGroup(text) end
end

-- Answers -------------------------------------------------------------------------------

-- True when the message is dealt with and nothing else should read it.
function Help:Answer(msg)
  local entry = Help.Went(msg.key)
  if entry and ns.Counter.Plain(msg.key) then
    if afterWrong(msg, entry) then return true end
    if not entry.told and not entry.arrived and Help.SaysWrong(msg.text, entry.there ~= nil or GetTime() - entry.at < 120) then
      -- Not seen where they went. If you had opened one nobody paid for, that was it.
      for there in pairs(mistakes) do
        if there ~= entry.dest and GetTime() - mistakes[there] < REMEMBER and myFault(entry, there) then
          entry.there, entry.mine, entry.told = there, true, true
          local customer = ns.Customers:Find(msg.key)
          if customer then ns.Customers:Drop(customer, L["took the portal you opened by mistake"]) end
          ns.Rescue.Wrong(entry, there, entry.paid)
          return ns.Rescue:Listen(msg)
        end
      end
      entry.told = true
      ns.Counter.Say(msg.sender, "wrongUnseen")
      ns.Log.Add("whisper", msg.sender, msg.text, L["wrong portal, explained"])
      return true
    end
  end
  if entry and Help.SaysWrong(msg.text, entry.there ~= nil or GetTime() - entry.at < 120) then
    -- Told once; whatever follows is between you and them.
    if entry.told then
      ns.Notify(string.format(L["%s writes about the wrong portal again."], entry.name), "warn", 12)
      return true
    end
    entry.told = true
    local view = { key = entry.key, name = entry.name, dest = entry.dest, paid = 0 }
    local there = entry.there and ns.PortalByKey(entry.there)
    view.there = there and there.name or nil
    ns.Messages:Reply(view, there and "wrongPortal" or "wrongPortalMaybe", 300)
    ns.Log.Add("whisper", msg.sender, msg.text, L["wrong portal, explained"])
    return true
  end
  if not entry and string.find(lowered(msg.text), "wrong port", 1, true) then
    if ns.Counter.Plain(msg.key) then
      ns.Counter.Say(msg.sender, "wrongUnseen")
      ns.Log.Add("whisper", msg.sender, msg.text, L["wrong portal, explained"])
      return true
    end
    ns.Messages:Reply(target(msg), "wrongPortalMaybe", 300)
    ns.Log.Add("whisper", msg.sender, msg.text, L["wrong portal, explained"])
    return true
  end
  if friends(msg) then return true end
  local owed = saysPaid(msg.text) and Help.Owed(msg.key)
  if owed then
    giveBack(msg, owed)
    return true
  end
  if has(lowered(msg.text), GEMS) then
    ns.Messages:Reply(target(msg), "noGems", 300)
    ns.Log.Add("whisper", msg.sender, msg.text, L["asked for mana gems"])
    return true
  end
  local parsed
  local function other()
    parsed = parsed or ns.Parser.Parse(msg.text)
    return parsed.dest ~= nil or parsed.supply ~= nil or #(parsed.list or {}) > 0
  end
  if Help.OwnGroup(msg.text) then
    other()
    if ns.Counter.Plain(msg.key) and other() then
      -- What they ask for is answered next, with this in it.
      ns.Counter.MarkGrouped(msg.key)
      return false
    end
    local customer = ns.Customers:Find(msg.key)
    Help.TellOwnParty(msg.sender, parsed.dest ~= nil or customer ~= nil and customer.dest ~= nil)
    ns.Log.Add("whisper", msg.sender, msg.text, L["has their own group"])
    return not other()
  end
  if Help.AsksWhere(msg.text) then
    if ns.Counter.Plain(msg.key) then
      ns.Counter.Say(msg.sender, "whereAmI")
      ns.Log.Add("whisper", msg.sender, msg.text, L["asked where you are"])
      return not other()
    end
    local spot = Help.Spot()
    ns.Messages:Reply(target(msg), spot ~= "" and "whereSpot" or "whereCity", ASK_AGAIN)
    Help.Pin(msg.sender)
    ns.Log.Add("whisper", msg.sender, msg.text, L["asked where you are"])
    return not other()
  end
  local lately = dealt[msg.key] and GetTime() - dealt[msg.key] < REMEMBER
  local dealing = ns.Customers:Find(msg.key) or lately and target(msg)
  if dealing and not ns.TipsOnly() and not ns.Free.Is(msg.key) and not ns.Customers:HasPaid(dealing) and Help.WantsLower(msg.text) then
    if not ns.Trade:Haggling(msg.key) then ns.Messages:Reply(dealing, "samePrice", ASK_AGAIN) end
    ns.Log.Add("whisper", msg.sender, msg.text, L["asked for a lower price"])
    return not other()
  end
  return false
end

function Help:OnEnable()
  self:RegisterMessage(ns.PORTAL_OPENED, "OnPortalOpened")
  self:ScheduleRepeatingTimer("Look", TICK)
end
