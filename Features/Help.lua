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
  orgrimmar = L["near the bank, on the main road between the cactus and the campfire"],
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
  "this isn'?t", "not where i", "zly portal", "zły portal", "nie ten portal", "nie to miasto", "zle miasto", "złe miasto",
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

-- Your spot on their map, one click. After the words, so they know it anyway.
function Help.Pin(name)
  local key = ns.Key(name)
  if pinned[key] and GetTime() - pinned[key] < PIN_AGAIN then return end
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
  if Help.Grouped(key) then return end
  grouped[key] = GetTime()
  ns.Messages:Reply(ns.Customers:Find(key) or { key = key, name = name, paid = 0 },
    portal and "ownPartyPortal" or "ownParty", PIN_AGAIN)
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

function Help.Owed(key)
  local entry = key and owedList()[key]
  if not entry then return nil end
  if time() - entry.at > OWED_FOR then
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

-- Wrong portal ------------------------------------------------------------------------

local function remember(customer)
  if customer.demo or not customer.dest then return nil end
  local entry = went[customer.key]
  if not entry or entry.dest ~= customer.dest or GetTime() - entry.at > WATCH then
    entry = { name = customer.name, key = customer.key, dest = customer.dest, at = GetTime() }
    went[customer.key] = entry
  end
  return entry
end

local function wrongPlace(entry, customer, there)
  entry.there = there
  local portal, meant = ns.PortalByKey(there), ns.PortalByKey(entry.dest)
  ns.Log.Add("portal", entry.name, portal.name, string.format(L["clicked the portal to %s, paid for %s"], portal.name, meant.name))
  ns.Notify(string.format(L["%s clicked the wrong portal: %s instead of %s."], entry.name, portal.name, meant.name), "info", 10)
  if customer and customer.status == "paid" then
    -- Gone through the other one: nothing left to open for them.
    if ns.db.profile.autoKick then ns.Group:QueueKick(customer.name) end
    ns.Customers:Drop(customer, L["took the other portal"])
  end
  ns.Changed()
end

-- Someone who paid turns up in another of your cities than the one they paid for.
function Help:Look()
  self:TwoPortals()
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

local function target(msg)
  local customer = ns.Customers:Find(msg.key)
  return customer or { key = msg.key, name = msg.sender, paid = 0 }
end

-- True when the message is dealt with and nothing else should read it.
function Help:Answer(msg)
  local entry = Help.Went(msg.key)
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
    ns.Messages:Reply(target(msg), "wrongPortalMaybe", 300)
    ns.Log.Add("whisper", msg.sender, msg.text, L["wrong portal, explained"])
    return true
  end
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
    local customer = ns.Customers:Find(msg.key)
    Help.TellOwnParty(msg.sender, parsed.dest ~= nil or customer ~= nil and customer.dest ~= nil)
    ns.Log.Add("whisper", msg.sender, msg.text, L["has their own group"])
    return not other()
  end
  if Help.AsksWhere(msg.text) then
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
  self:ScheduleRepeatingTimer("Look", TICK)
end
