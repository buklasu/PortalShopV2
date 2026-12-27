local _, ns = ...

local Tavern = ns.addon:NewModule("Tavern", "AceEvent-3.0", "AceTimer-3.0")
ns.Tavern = Tavern

-- Inn Finder: find a player in another city, agree on a tip, get into one party
-- and travel to them with a Scroll of Liminal. Lives apart from the shop: it
-- works with the shop closed, and the shop leaves these players alone.
-- Nothing is ever whispered, invited, used or paid without a click.

Tavern.CHANGED = "PORTALSHOPV2_TAVERN"

local DAY = 86400
local KEEP_HELPED = 30 * DAY
local LIVE_FOR = 3600        -- after this long without a word the shop answers them again
local AFTER_FOR = 300        -- a finished one still belongs here this long
local SEARCH_GAP = 5         -- the server drops a /who that comes sooner
local SLOW_GAP = 10          -- and wants longer after it dropped one
local SEARCH_WAIT = 8
local CLICK_ERROR = 1.5      -- an error this soon after the click is the scroll's
local TRAVEL_WAIT = 90
local JUMP = 60              -- yards within a second: nobody walks that fast
local MAX_LINES = 200
local CLOCK = "%H:%M"

-- Every town with an innkeeper the Horde can use, and the innkeeper's spot on
-- the zone map, in percent. No capitals: a mage has portals for those.
Tavern.TOWNS = {
  { key = "bootybay", name = "Booty Bay", zone = "Stranglethorn Vale", area = 33, inn = { 27.0, 77.3 } },
  { key = "gromgol", name = "Grom'gol", zone = "Stranglethorn Vale", area = 33, inn = { 31.5, 29.8 } },
  { key = "gadgetzan", name = "Gadgetzan", zone = "Tanaris", area = 440, inn = { 52.5, 27.9 } },
  { key = "everlook", name = "Everlook", zone = "Winterspring", area = 618, inn = { 61.3, 38.8 } },
  { key = "lightshope", name = "Light's Hope Chapel", zone = "Eastern Plaguelands", area = 139, inn = { 71.8, 48.5 } },
  { key = "cenarionhold", name = "Cenarion Hold", zone = "Silithus", area = 1377, inn = { 51.9, 39.2 } },
  { key = "kargath", name = "Kargath", zone = "Badlands", area = 3, inn = { 2.9, 45.8 } },
  { key = "stonard", name = "Stonard", zone = "Swamp of Sorrows", area = 8, inn = { 45.2, 56.6 } },
  { key = "revantusk", name = "Revantusk Village", zone = "The Hinterlands", area = 47, inn = { 78.1, 81.4 } },
  { key = "hammerfall", name = "Hammerfall", zone = "Arathi Highlands", area = 45, inn = { 73.8, 32.6 } },
  { key = "tarrenmill", name = "Tarren Mill", zone = "Hillsbrad Foothills", area = 267, inn = { 62.8, 19.0 } },
  { key = "sepulcher", name = "The Sepulcher", zone = "Silverpine Forest", area = 130, inn = { 43.2, 41.3 } },
  { key = "brill", name = "Brill", zone = "Tirisfal Glades", area = 85, inn = { 61.7, 52.0 } },
  { key = "mojache", name = "Camp Mojache", zone = "Feralas", area = 357, inn = { 74.8, 45.2 } },
  { key = "shadowprey", name = "Shadowprey Village", zone = "Desolace", area = 405, inn = { 24.1, 68.2 } },
  { key = "freewind", name = "Freewind Post", zone = "Thousand Needles", area = 400, inn = { 46.1, 51.5 } },
  { key = "sunrock", name = "Sun Rock Retreat", zone = "Stonetalon Mountains", area = 406, inn = { 47.5, 62.1 } },
  { key = "splintertree", name = "Splintertree Post", zone = "Ashenvale", area = 331, inn = { 73.9, 60.7 } },
  { key = "crossroads", name = "The Crossroads", zone = "The Barrens", area = 17, inn = { 52.0, 29.9 } },
  { key = "ratchet", name = "Ratchet", zone = "The Barrens", area = 17, inn = { 62.0, 39.4 } },
  { key = "taurajo", name = "Camp Taurajo", zone = "The Barrens", area = 17, inn = { 45.6, 59.0 } },
  { key = "razorhill", name = "Razor Hill", zone = "Durotar", area = 14, inn = { 51.5, 41.6 } },
  { key = "bloodhoof", name = "Bloodhoof Village", zone = "Mulgore", area = 215, inn = { 45.9, 64.2 } },
  -- New in this version of the game: no area number known, so by name.
  { key = "powderfuse", name = "Powderfuse Port", zone = "Riverglades", area = "riverglades", inn = { 78.8, 54.0 } },
  { key = "rogmar", name = "Rog'mar", zone = "Riverglades", area = "riverglades", inn = { 58.0, 45.1 } },
  { key = "mourningsrest", name = "Mourning's Rest", zone = "Mount Hyjal", area = "hyjal", inn = { 12.8, 52.4 } },
  { key = "shendralas", name = "Shen'dralas", zone = "Shen'dralas", area = "shendralas", inn = { 42.8, 70.5 } },
  { key = "valanaar", name = "Valanaar", zone = "Zephras Isle", area = "zephras", inn = { 43.0, 43.2 } },
  { key = "shendar", name = "Shen'dar Village", zone = "Zephras Isle", area = "zephras", inn = { 62.2, 72.6 } },
  { key = "dalaran", name = "Dalaran", zone = "Alterac Mountains", area = 36, inn = { 11.7, 66.3 } },
  -- Offered only when typed, never searched on their own.
  { key = "orgrimmar", name = "Orgrimmar", zone = "Orgrimmar", area = 1637, inn = { 54.1, 68.4 }, capital = true },
  { key = "undercity", name = "Undercity", zone = "Undercity", area = 1497, inn = { 67.7, 37.9 }, capital = true },
  { key = "thunderbluff", name = "Thunder Bluff", zone = "Thunder Bluff", area = 1638, inn = { 45.8, 64.7 },
    capital = true },
}

-- Other things people type for them, besides the town and its zone.
local ALSO = {
  bootybay = { "bb", "stv", "booty" }, gromgol = { "gg", "stv", "grom gol" }, gadgetzan = { "gadget", "gz" },
  everlook = { "ever", "ws" }, lightshope = { "lhc", "epl", "chapel", "kaplica", "light hope", "plaguelands" },
  cenarionhold = { "ch", "cenarion" }, kargath = { "karg" }, stonard = { "sos", "swamp" },
  revantusk = { "hinterlands" }, hammerfall = { "arathi" }, tarrenmill = { "tm", "tarren", "mill" },
  sepulcher = { "silverpine", "sepulchre" }, brill = { "tirisfal", "undercity", "uc" }, mojache = { "mojache" },
  shadowprey = { "shadow prey" }, freewind = { "1k needles", "needles", "free wind" }, sunrock = { "sun rock" },
  splintertree = { "splinter", "splinter tree" }, crossroads = { "xr", "xroads", "crossroads", "cross roads" },
  taurajo = { "taurajo" }, razorhill = { "rh", "orgrimmar", "ogr" }, bloodhoof = { "thunder bluff", "tb" },
  powderfuse = { "powder", "pfp", "port" }, rogmar = { "rog", "river" }, mourningsrest = { "hyjal", "mourning" },
  shendralas = { "dralas" }, valanaar = { "zephras" }, shendar = { "zephras" }, dalaran = { "dala", "alterac" },
  orgrimmar = { "org", "ogr", "orgi", "ogrimar" }, undercity = { "uc" }, thunderbluff = { "tb" },
}

Tavern.TEMPLATES = {
  { key = "ask", name = "First question", text = "Hi! Are you near the innkeeper in {town}? Could you stand next to the innkeeper for a "
    .. "sec? I'll invite you and use Scroll of Liminal on you to get there. {tip} tip :)" },
  { key = "inviteMe", name = "They are in another group", text = "You're already in a group, so I can't invite you. "
    .. "Could you invite me for a sec?" },
  { key = "counter", name = "Your highest tip", text = "I can pay {max} maximum if you want :)" },
  { key = "thanks", name = "After the trade, sent by itself", text = "Here's your {paid}, thanks for the help! :)" },
  { key = "bye", name = "Ending a talk without a teleport", text = "I already found someone, thanks a lot anyway! "
    .. "Sorry for bothering, have a good one :)" },
}

local WHO_CAP = 49           -- as many as the game tells about in one answer
local CLASSES = {
  { class = "MAGE", word = "Mage", label = "mages" },
  { class = "WARLOCK", word = "Warlock", label = "warlocks" },
  { class = "PRIEST", word = "Priest", label = "priests" },
  { class = "DRUID", word = "Druid", label = "druids" },
  { class = "SHAMAN", word = "Shaman", label = "shamans" },
  { class = "HUNTER", word = "Hunter", label = "hunters" },
  { class = "ROGUE", word = "Rogue", label = "rogues" },
  { class = "WARRIOR", word = "Warrior", label = "warriors" },
  { class = "PALADIN", word = "Paladin", label = "paladins" },
}
local FRESH = 900            -- someone found this long ago has likely moved on
local LIVE = { waiting = true, haggle = true, agreed = true, group = true, ported = true }
local CLASS_RANK = { MAGE = 1, WARLOCK = 2 }

local people = {}
local units = {}
local echoes = {}
local search                 -- the /who that is out
local searchAt, step = -100, 1
local gap = SEARCH_GAP
local fromPick = false
local lastLook             -- the place searched last, for the refresh button
local more = {}              -- closer looks a crowded zone needs
local note, noteAt
local attempt, portedAt
local clickedAt = -100
local trade

local function options()
  return ns.db.profile.tavern
end

local function store()
  local global = ns.db.global
  global.tavern = global.tavern or {}
  global.tavern.people = global.tavern.people or {}
  return global.tavern
end

local function trace(...)
  if ns.Trace then pcall(ns.Trace.Add, "TAVERN", ...) end
end

local function changed()
  ns.addon:SendMessage(Tavern.CHANGED)
end

local function say(text)
  note, noteAt = text, GetTime()
  if text then trace("note", text) end
  changed()
end
Tavern.Say = say

function Tavern:Note()
  if note and GetTime() - noteAt > 8 then note = nil end
  return note
end

local function addLine(person, who, text)
  local lines = person.lines
  lines[#lines + 1] = { at = date(CLOCK), who = who, text = text }
  while #lines > MAX_LINES do table.remove(lines, 1) end
  person.last = time()
  trace(who, person.name, text)
end

local function setStatus(person, status)
  if person.status == status then return end
  trace("status", person.name, person.status, "->", status)
  person.status = status
end

function Tavern:Get(key)
  return key and people[key] or nil
end

function Tavern:Unit(key)
  return key and units[key] or nil
end

local function shopHas(key)
  return ns.Customers:Find(key) ~= nil or ns.Supplies:Find(key) ~= nil
end

-- A player the shop's own answers must leave alone.
function Tavern.Owns(key)
  local person = key and people[key]
  if not person or not person.last or shopHas(key) then return false end
  if person.closedAt and time() - person.closedAt < AFTER_FOR then return true end
  if LIVE[person.status] then return units[key] ~= nil or time() - person.last < LIVE_FOR end
  return person.status ~= "new" and time() - person.last < AFTER_FOR
end

-- A talk goes on until you end it, however long that takes.
local function running(person)
  return LIVE[person.status] == true
end

function Tavern:Busy()
  local count = 0
  for _, person in pairs(people) do
    if running(person) then count = count + 1 end
  end
  return count
end

function Tavern:Unread()
  for _, person in pairs(people) do
    if person.unread then return true end
  end
  return false
end

function Tavern:ReadBy(person)
  if person.unread then
    person.unread = nil
    changed()
  end
end

local function stage(person)
  if running(person) then return 1 end
  return person.status == "new" and 2 or 3
end

-- Only live talks on top, the latest message first. Then new people: mages,
-- warlocks, the rest. Talks that ended go to the bottom.
function Tavern:List(filter)
  local list = {}
  local wanted = self:Town()
  for _, person in pairs(people) do
    local status, keep = person.status, true
    if filter == "agreed" then
      keep = status == "agreed" or status == "group" or status == "ported" or status == "paid"
    elseif filter == "waiting" then
      keep = status == "waiting" or status == "haggle"
    end
    if status == "done" then keep = false end
    if status == "new" and (wanted and person.area ~= wanted.area or ns.Group:IsBlocked(person.key)) then keep = false end
    if keep then list[#list + 1] = person end
  end
  table.sort(list, function(a, b)
    local first, second = stage(a), stage(b)
    if first ~= second then return first < second end
    if first ~= 2 then
      if (a.last or 0) ~= (b.last or 0) then return (a.last or 0) > (b.last or 0) end
      return a.key < b.key
    end
    local here, there = Tavern:IsThere(a), Tavern:IsThere(b)
    if here ~= there then return here end
    if (a.helped == true) ~= (b.helped == true) then return a.helped == true end
    local one, two = CLASS_RANK[a.class] or 3, CLASS_RANK[b.class] or 3
    if one ~= two then return one < two end
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
    return a.key < b.key
  end)
  return list
end

-- Money and today's count ----------------------------------------------------

function Tavern:Day()
  local saved, key = store(), ns.Database.DayKey()
  if not saved.day or saved.day.key ~= key then saved.day = { key = key, ports = 0, gold = 0 } end
  return saved.day
end

function Tavern:Offer()
  return options().offer
end

function Tavern:Max()
  return math.max(options().max, options().offer)
end

function Tavern:Template(key)
  local own = options().text[key]
  if own and not ns.Templates.IsBlank(own) then return own end
  for _, entry in ipairs(Tavern.TEMPLATES) do
    if entry.key == key then return entry.text end
  end
end

local function fill(key, person, paid)
  local values = { tip = ns.Money.Text(Tavern:Offer()), max = ns.Money.Text(Tavern:Max()),
    price = ns.Money.Text(person.price or Tavern:Offer()), town = Tavern.PlaceOf(person),
    paid = ns.Money.Text(paid or person.price or Tavern:Offer()) }
  return (string.gsub(Tavern:Template(key), "{(%a+)}", values))
end

-- Towns and the search --------------------------------------------------------

function Tavern.TownByKey(key)
  for _, town in ipairs(Tavern.TOWNS) do
    if town.key == key then return town end
  end
end

function Tavern.ZoneName(town)
  if type(town.area) ~= "number" then return town.zone end
  local read = C_Map and C_Map.GetAreaInfo
  local ok, name = pcall(read or function() end, town.area)
  return ok and ns.Text(name) or town.zone
end

-- The one town picked, or nothing for all of them.
function Tavern:Town()
  return Tavern.TownByKey(options().town)
end

function Tavern:Pick(key)
  options().town = key
  step, more, note, lastLook = 1, {}, nil, nil
  changed()
end

-- What to call where they are: the town when it is the only one there.
function Tavern.PlaceOf(person)
  local town = Tavern.TownByKey(person.town)
  if town then return town.name end
  local found
  for _, entry in ipairs(Tavern.TOWNS) do
    if entry.area == person.area then
      if found then return Tavern.ZoneName(entry) end
      found = entry
    end
  end
  return found and found.name or person.zone or "town"
end

-- Typed names are compared by their sound, so "czapel" is Chapel and "kargat"
-- is Kargath.
local PLAIN = { ["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ł"] = "l", ["ń"] = "n", ["ó"] = "u", ["ś"] = "s", ["ź"] = "z",
  ["ż"] = "z" }
local SOUNDS = { { "cz", "1" }, { "tch", "1" }, { "ch", "1" }, { "sz", "2" }, { "sh", "2" }, { "ph", "f" },
  { "dż", "j" }, { "x", "ks" }, { "[cq]", "k" }, { "w", "v" }, { "oo", "u" }, { "[yj]", "i" }, { "h", "" }, { "[^%w]", "" } }

local function sound(text)
  text = string.lower(text)
  for from, to in pairs(PLAIN) do text = string.gsub(text, from, to) end
  for _, rule in ipairs(SOUNDS) do text = string.gsub(text, rule[1], rule[2]) end
  return (string.gsub(text, "(%w)%1+", "%1"))
end

-- Fewest wrong letters between what was typed and the start of a name.
local function mistakes(typed, name)
  local row = {}
  for j = 0, #name do row[j] = j end
  for i = 1, #typed do
    local corner = row[0]
    row[0] = i
    for j = 1, #name do
      local above = row[j]
      local cost = string.byte(typed, i) == string.byte(name, j) and 0 or 1
      row[j] = math.min(above + 1, row[j - 1] + 1, corner + cost)
      corner = above
    end
  end
  local best = row[#name]
  for j = math.max(0, #typed - 2), #name do best = math.min(best, row[j]) end
  return best
end

local function scoreOf(typed, name)
  if name == "" then return nil end
  if name == typed then return 0 end
  if string.sub(name, 1, #typed) == typed then return 1 end
  if #typed >= 3 and string.find(name, typed, 1, true) then return 2 end
  if #typed < 4 or #name < 4 then return nil end
  local wrong = mistakes(typed, name)
  local allowed = #typed >= 8 and 3 or #typed >= 6 and 2 or 1
  return wrong <= allowed and 2 + wrong or nil
end

-- The towns a typed name could mean, the likeliest first.
function Tavern.Match(text)
  local typed = sound(text or "")
  local found = {}
  if typed == "" then return found end
  for index, town in ipairs(Tavern.TOWNS) do
    local best
    local function try(name, extra)
      local score = scoreOf(typed, sound(name))
      if score and (not best or score + extra < best) then best = score + extra end
    end
    try(town.name, 0)
    for word in string.gmatch(town.name, "[%a']+") do
      if #word > 3 then try(word, 0.1) end
    end
    for _, name in ipairs(ALSO[town.key] or {}) do try(name, 0.2) end
    try(town.zone, 0.3)
    for word in string.gmatch(town.zone, "[%a']+") do
      if #word > 3 then try(word, 0.4) end
    end
    if best and town.capital then best = best - 0.25 end
    if best then found[#found + 1] = { town = town, score = best, index = index } end
  end
  table.sort(found, function(a, b)
    if a.score ~= b.score then return a.score < b.score end
    return a.index < b.index
  end)
  local list = {}
  for _, entry in ipairs(found) do list[#list + 1] = entry.town end
  return list
end

local INSIDE = { ["the salty sailor tavern"] = "bootybay", ["gallows' end tavern"] = "brill" }

-- /who tells the very place ("Booty Bay"), so it shows who is in the town.
function Tavern.TownAt(place, area)
  if not place then return nil end
  place = string.lower(place)
  if INSIDE[place] then return INSIDE[place] end
  for _, town in ipairs(Tavern.TOWNS) do
    if (not area or town.area == area) and town.name ~= town.zone
      and string.find(place, string.lower(town.name), 1, true) then return town.key end
  end
end

-- In the town you want (any town, when all of them are wanted).
function Tavern:IsThere(person)
  local picked = self:Town()
  if not person.at then return false end
  return picked == nil or person.at == picked.key
end

-- Off the list. A talk is kept for when they are found again.
local function drop(person)
  if #person.lines == 0 then
    people[person.key] = nil
  else
    person.status = "done"
  end
end

-- Closed before, found again now: free to be asked again, as often as you like.
local function renew(person)
  person.price, person.want, person.offered, person.bye, person.asked = nil, nil, nil, nil, nil
  person.paid, person.ported, person.grouped, person.unread = nil, nil, nil, nil
  person.status = "new"
end

function Tavern:CountThere()
  local count = 0
  for _, person in pairs(people) do
    if person.status == "new" and self:IsThere(person) then count = count + 1 end
  end
  return count
end

function Tavern:CountIn(town)
  local count = 0
  for _, person in pairs(people) do
    if person.status == "new" and person.at == town.key then count = count + 1 end
  end
  return count
end

local function targets()
  local town = Tavern:Town()
  if town then return { town } end
  local list, seen = {}, {}
  for _, entry in ipairs(Tavern.TOWNS) do
    -- Town by town once that is known to work, else zone by zone.
    local id = store().textWho and entry.key or entry.area
    if not entry.capital and not seen[id] then
      seen[id] = true
      list[#list + 1] = entry
    end
  end
  return list
end

local function upcoming()
  if more[1] then return more[1] end
  local list = targets()
  if step > #list then step = 1 end
  local town = list[step]
  return { town = town, byTown = store().textWho and town.name ~= town.zone or nil }
end

local function describe(entry)
  local place = Tavern.PlaceOf({ area = entry.town.area, town = entry.byTown and entry.town.key or options().town })
  return entry.who and (place .. ", " .. entry.who.label) or place
end

function Tavern:NextSearch()
  return describe(upcoming())
end

function Tavern:Query(entry)
  local set = options()
  -- z-"Gadgetzan" finds nobody; the bare word is tried once instead.
  local parts = { entry.byTown and entry.town.name or string.format('z-"%s"', Tavern.ZoneName(entry.town)) }
  if entry.who then
    local names = LOCALIZED_CLASS_NAMES_MALE
    parts[#parts + 1] = string.format('c-"%s"', names and names[entry.who.class] or entry.who.word)
  end
  parts[#parts + 1] = string.format("%d-%d", set.levelMin, set.levelMax)
  return table.concat(parts, " ")
end

-- The game shows its own window (Looking For Group) for every /who answer.
-- While ours is out, nobody but us hears the answer; and should the window
-- come up all the same, it is closed again, unless you had it open yourself.
local PANELS = { "left", "center", "right", "doublewide", "fullscreen" }

local function topOf(frame)
  for _ = 1, 20 do
    local ok, parent = pcall(frame.GetParent, frame)
    if not ok or not parent or parent == UIParent then return frame end
    frame = parent
  end
  return frame
end

local function isShown(frame)
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and shown == true
end

local function openPanels()
  local list = {}
  for _, place in ipairs(PANELS) do
    local ok, frame = pcall(GetUIPanel or function() end, place)
    if ok and type(frame) == "table" then list[frame] = true end
  end
  return list
end

local function hushWho()
  local own = LibStub("AceEvent-3.0").frame
  local hushed = { frames = {}, tops = {}, before = openPanels() }
  local found = { pcall(GetFramesRegisteredForEvent or function() end, "WHO_LIST_UPDATE") }
  for i = 2, #found do
    local frame = found[i]
    if type(frame) == "table" and frame ~= own and pcall(frame.UnregisterEvent, frame, "WHO_LIST_UPDATE") then
      hushed.frames[#hushed.frames + 1] = frame
      local top = topOf(frame)
      if not isShown(top) then hushed.tops[top] = true end
      local ok, name = pcall(top.GetName, top)
      trace("who-hush", ok and name)
    end
  end
  pcall(C_FriendList.SetWhoToUi, true)
  return hushed
end

local function closeWho(hushed)
  if InCombatLockdown() then return end
  local function close(frame)
    if not isShown(frame) then return end
    local ok, name = pcall(frame.GetName, frame)
    trace("who-window", ok and name)
    pcall(HideUIPanel, frame)
    if isShown(frame) then pcall(frame.Hide, frame) end
  end
  for frame in pairs(openPanels()) do
    if not hushed.before[frame] then close(frame) end
  end
  for frame in pairs(hushed.tops) do close(frame) end
end

-- Given back a moment later: the answer is still going round right now.
local function unhushWho(hushed)
  C_Timer.After(0, function() closeWho(hushed) end)
  C_Timer.After(0.3, function()
    closeWho(hushed)
    pcall(C_FriendList.SetWhoToUi, false)
    for _, frame in ipairs(hushed.frames) do pcall(frame.RegisterEvent, frame, "WHO_LIST_UPDATE") end
  end)
end

function Tavern:Searching()
  return search ~= nil
end

-- Seconds until the game takes the next search.
function Tavern:Wait()
  return math.max(0, math.ceil(gap - (GetTime() - searchAt)))
end

-- The same place once more: who left goes from the list, who came is added.
function Tavern:Again()
  self:Search(lastLook)
end

function Tavern:LastLook()
  return lastLook and describe(lastLook) or nil
end

-- From a click on a suggestion. The game has turned such searches down before:
-- tried once more, and left to the SEARCH button for good if it does it again.
function Tavern:SearchPicked()
  if store().pickBlocked then return say("Now click SEARCH: " .. self:NextSearch() .. ".") end
  fromPick = true
  self:Search()
  fromPick = false
end

function Tavern:Search(again)
  if search then return end
  if not C_FriendList or not C_FriendList.SendWho then return say("This version of the game gives addons no /who search.") end
  local wait = self:Wait()
  if wait > 0 then
    return say(string.format("The game takes the next search in %d s. Then click SEARCH: %s.", wait, self:NextSearch()))
  end
  local entry = again or upcoming()
  local query = self:Query(entry)
  searchAt = GetTime()
  search = { entry = entry, again = again ~= nil, fromPick = fromPick, hushed = hushWho() }
  local mine = search
  trace("who", query)
  local ok, problem = pcall(C_FriendList.SendWho, query, Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Unknown)
  if not ok then
    unhushWho(mine.hushed)
    search = nil
    trace("who-error", problem)
    return say("The game refused the search. Try again.")
  end
  self:ScheduleTimer(function()
    if search ~= mine then return end
    unhushWho(mine.hushed)
    search, gap, searchAt = nil, SLOW_GAP, GetTime()
    trace("who-silent")
    say(string.format("No answer from the game, too soon after the last search. Try in %d s.", SLOW_GAP))
  end, SEARCH_WAIT)
  changed()
end

local function whoRow(index)
  local ok, info = pcall(C_FriendList.GetWhoInfo, index)
  if not ok or type(info) ~= "table" then return nil end
  local name = ns.Text(info.fullName)
  if not name then return nil end
  if info.area == "Unknown" or info.area == UNKNOWN then info.area = nil end
  return { name = name, level = ns.Number(info.level), class = ns.Text(info.filename), className = ns.Text(info.classStr),
    zone = ns.Text(info.area) }
end

-- What to ask next. A crowded zone does not fit into one answer: it is asked
-- class by class until everyone is on the list (on the tour of all inns only
-- for mages and warlocks). Whether the game finds a town by its bare name is
-- tried once and remembered.
local function byClass(entry)
  for i, who in ipairs(CLASSES) do
    if i <= 2 or Tavern:Town() then more[#more + 1] = { town = entry.town, who = who } end
  end
end

local function advance(entry, total, inTown)
  if more[1] == entry then table.remove(more, 1) else step = step + 1 end
  if entry.who then return end
  if entry.byTown then
    if inTown > 0 then
      store().textWho = true
      more = {}
    elseif store().textWho == nil then
      store().textWho = false
      byClass(entry)
    elseif Tavern:Town() then
      more = { { town = entry.town } }
    end
  elseif total >= WHO_CAP then
    if store().textWho == nil and Tavern:Town() and entry.town.name ~= entry.town.zone then
      more = { { town = entry.town, byTown = true } }
    else
      more = {}
      byClass(entry)
    end
  end
end

-- Would this search have shown them, had they still been there? An answer cut
-- short, or one with nobody at all, says nothing about who left.
local function covers(entry, total, person)
  if total == 0 or total >= WHO_CAP or person.area ~= entry.town.area then return false end
  if entry.byTown then return person.at == entry.town.key end
  return not entry.who or person.class == entry.who.class
end

function Tavern:WHO_LIST_UPDATE()
  if not search then return end
  local entry, again = search.entry, search.again
  local ok, total = pcall(C_FriendList.GetNumWhoResults)
  total = ok and ns.Number(total) or 0
  local rows, areas = {}, {}
  for i = 1, total do
    local row = whoRow(i)
    rows[#rows + 1] = row
    if row and row.zone then areas[row.zone] = (areas[row.zone] or 0) + 1 end
  end
  unhushWho(search.hushed)
  search, gap = nil, SEARCH_GAP
  for area, count in pairs(areas) do trace("who-area", area, count) end
  local inTown = 0
  if entry.byTown then
    -- The bare word also finds names and guilds: only the town counts.
    local list = {}
    for _, row in ipairs(rows) do
      if Tavern.TownAt(row.zone, entry.town.area) == entry.town.key then list[#list + 1] = row end
    end
    rows, inTown = list, #list
    if inTown == 0 then total = 0 end
  end
  local present = {}
  for _, row in ipairs(rows) do present[ns.Key(row.name)] = true end
  for key, person in pairs(people) do
    local left = not present[key] and covers(entry, total, person)
    if person.status == "new" then
      if left or not person.helped and GetTime() - (person.seenAt or 0) > FRESH then drop(person) end
    elseif left and running(person) and not units[key] and person.zone then
      addLine(person, "event", "left " .. Tavern.PlaceOf(person))
      person.at, person.zone = nil, nil
    end
  end
  local picked = self:Town()
  local found, skipped = 0, 0
  for _, row in ipairs(rows) do
    local key = ns.Key(row.name)
    if key ~= ns.playerKey then
      local known = people[key]
      if known and known.status ~= "new" then
        known.level = row.level or known.level
        known.zone = row.zone or known.zone
        known.at = Tavern.TownAt(row.zone, entry.town.area)
        if known.status == "done" then
          renew(known)
          known.class, known.className, known.area = row.class, row.className, entry.town.area
          known.town, known.seenAt = known.at or picked and picked.key, GetTime()
          found = found + 1
        else
          skipped = skipped + 1
        end
      elseif not ns.Group:IsBlocked(key) then
        if not known then found = found + 1 end
        local at = Tavern.TownAt(row.zone, entry.town.area)
        local lines = known and known.lines or {}
        people[key] = { key = key, name = row.name, helped = known and known.helped, last = known and known.last,
          closedAt = known and known.closedAt, level = row.level, class = row.class, className = row.className,
          zone = row.zone, area = entry.town.area, at = at, town = at or picked and picked.key, status = "new", lines = lines,
          seenAt = GetTime() }
      end
    end
  end
  trace("who-result", total, "new", found, "known", skipped)
  if not entry.who and (not entry.byTown or inTown > 0) then
    lastLook = { town = entry.town, byTown = entry.byTown }
  end
  if again then step, more = 1, {} end
  advance(entry, total, inTown)
  local text = string.format("%s: %s.", describe(entry), found > 0 and (found .. " new") or "nobody new")
  if skipped > 0 then text = text .. string.format(" Talking already: %d.", skipped) end
  local following = self:NextSearch()
  if again then
    text = string.format("Refreshed: %s. Now: %d, new: %d.", describe(entry), #rows, found)
  end
  if more[1] then
    text = text .. string.format(" Crowded: %d more SEARCH clicks show everyone. Next: %s.", #more,
      more[1].who and more[1].who.label or following)
  elseif not again and following ~= describe(entry) then
    text = text .. " Next click: " .. following .. "."
  end
  say(text)
end

-- Talking ---------------------------------------------------------------------

local function echoId(key, text)
  return key .. "\n" .. text
end

local function whisper(person, text, who)
  -- A double click is one message.
  local sent = echoes[echoId(person.key, text)]
  if sent and GetTime() - sent < 2 then return true end
  echoes[echoId(person.key, text)] = GetTime()
  addLine(person, who, text)
  local ok = (ns.RawWhisper or ns.SendWhisper)(text, person.name)
  if ok == false then addLine(person, "event", "the game did not send the message") end
  return ok
end

local function begin(person)
  local picked = Tavern:Town()
  if picked and picked.area == person.area and not person.at then person.town = picked.key end
  store().people[person.key] = person
end

function Tavern:Send(person, text)
  if not person or not text or ns.Templates.IsBlank(text) then return end
  if shopHas(person.key) then return say("They are a shop customer now. Write to them in Conversations.") end
  if person.status == "new" and person.helped then
    -- A word with someone who brought you here is no new deal.
    person.closedAt = time()
  elseif person.status == "new" then
    begin(person)
    person.price = self:Offer()
    setStatus(person, "waiting")
  end
  whisper(person, text, "me")
  Tavern.Offered(person, text)
  changed()
end

-- Every button works at any time. The first one pressed for someone new opens
-- the talk; false when they cannot be written to now.
function Tavern:Open(person)
  if shopHas(person.key) then
    say("They are a shop customer now. Write to them in Conversations.")
    return false
  end
  if person.status == "new" then
    begin(person)
    setStatus(person, "waiting")
  end
  person.price = person.price or self:Offer()
  return true
end

-- Already together, or done with: a message changes nothing about that.
local function settled(person)
  return units[person.key] ~= nil or person.status == "ported" or person.status == "paid"
end

function Tavern:Ask(person)
  if not person or not self:Open(person) then return end
  if not settled(person) then setStatus(person, "waiting") end
  person.asked = true
  whisper(person, fill("ask", person), "auto")
  changed()
end

-- Only tells them the most you pay; it is agreed on once they say yes.
function Tavern:Raise(person)
  if not person or not self:Open(person) then return end
  person.offered = self:Max()
  whisper(person, fill("counter", person), "auto")
  changed()
end

local YES = { "sure", "ok", "okay", "okey", "oki", "k", "kk", "yes", "y", "ye", "yea", "yeah", "yep", "yup", "deal",
  "fine", "alright", "np", "tak", "spoko", "dobra", "jasne", "da", "inv", "invite" }
local NO = { "no", "nope", "nah", "nie", "stop", "don't", "dont", "won't", "wont" }
-- Not a refusal: they cannot right now, and may be asked again.
local LATER = { "sorry", "sry", "busy", "can't", "cant", "cannot", "not", "left", "flying", "flight", "flightpath", "fp",
  "dungeon", "raid", "later" }

local function hasWord(text, words)
  for _, word in ipairs(words) do
    if string.find(text, "%f[%a]" .. word .. "%f[^%a']") then return true end
  end
  return false
end

local function amountIn(text)
  local copper, found = 0, false
  local gold = string.match(text, "(%d+[%.,]?%d*)%s*g%f[%A]") or string.match(text, "(%d+[%.,]?%d*)%s*gold")
  if gold then
    copper, found = (tonumber((string.gsub(gold, ",", "."))) or 0) * 10000, true
  end
  local silver = string.match(text, "(%d+)%s*s%f[%A]") or string.match(text, "(%d+)%s*silv")
  if silver then copper, found = copper + tonumber(silver) * 100, true end
  if not found then
    local bare = string.match(text, "^%s*(%d+)%s*%??%s*$")
    if bare then copper, found = tonumber(bare) * 100, true end
  end
  return found and copper > 0 and math.floor(copper + 0.5) or nil
end

-- What an answer says: yes, no, an amount, or nothing clear.
function Tavern.Read(text)
  text = " " .. string.lower(text or "") .. " "
  text = string.gsub(text, "\226\128\153", "'")
  local fine
  for _, phrase in ipairs({ "why not", "no problem", "no prob", "no worries" }) do
    local count
    text, count = string.gsub(text, phrase, " ")
    if count > 0 then fine = true end
  end
  local yes, no, later = fine or hasWord(text, YES), hasWord(text, NO), hasWord(text, LATER)
  if string.find(text, "not sure", 1, true) then yes, later = false, true end
  if yes and (no or later) then yes, no, later = false, false, false end
  return { yes = yes, no = no, later = later and not no, amount = amountIn(text) }
end

local SMALLEST = 500         -- "1 s" and "2" are a second and a two, not a price

-- The price as the talk goes: what they ask for within your limit is taken, a
-- yes takes what you offered last. TRADE puts in exactly this.
local function bargain(person, said)
  local amount = said.amount
  if amount and amount >= SMALLEST then
    if amount > math.max(Tavern:Max(), person.offered or 0) then
      person.want = amount
      return "haggle"
    end
    person.price, person.want, person.offered = amount, nil, nil
    trace("price", person.name, amount)
    return "agreed"
  end
  if not said.yes or person.want and not person.offered then return nil end
  person.price = person.offered or person.price or Tavern:Offer()
  person.want, person.offered = nil, nil
  trace("price", person.name, person.price)
  return "agreed"
end

local function answer(person, text)
  local said = Tavern.Read(text)
  local status = person.status
  -- "np" to the goodbye does not open the talk again.
  if status == "done" and not person.paid and not person.bye then
    -- Closed, and now they write after all: the talk is open again.
    setStatus(person, "waiting")
    status = "waiting"
  end
  if status == "paid" or status == "done" or status == "new" then return end
  local outcome = bargain(person, said)
  if status == "group" or status == "ported" then return end
  if outcome then
    setStatus(person, outcome)
  elseif said.no then
    if status ~= "no" then say(person.name .. " said no.") end
    setStatus(person, "no")
  elseif said.later then
    if status ~= "failed" then say(person.name .. " cannot right now.") end
    setStatus(person, "failed")
  end
end

-- An amount you write yourself is an offer too.
local function offered(person, text)
  local amount = Tavern.Read(text).amount
  if amount and amount >= SMALLEST then person.offered = amount end
end

Tavern.Offered = offered

local function heard(text, sender)
  text, sender = ns.Text(text), ns.Text(sender)
  if not text or not sender then return end
  local key = ns.Key(sender)
  if not Tavern.Owns(key) then return end
  local person = people[key]
  addLine(person, "them", text)
  answer(person, text)
  person.unread = person.status ~= "done" and person.status ~= "new" or nil
  changed()
end

function Tavern:CHAT_MSG_WHISPER(_, text, sender)
  heard(text, sender)
end

function Tavern:OnGroupChat(_, text, sender)
  heard(text, sender)
end

-- What you typed to them in the game's own chat.
function Tavern:CHAT_MSG_WHISPER_INFORM(_, text, to)
  text, to = ns.Text(text), ns.Text(to)
  if not text or not to then return end
  local key = ns.Key(to)
  local sent = echoes[echoId(key, text)]
  if sent and GetTime() - sent < 60 then return end
  if not Tavern.Owns(key) then return end
  addLine(people[key], "me", text)
  offered(people[key], text)
  changed()
end

local SYSTEM = {
  { pattern = ns.SystemPattern("ERR_CHAT_PLAYER_NOT_FOUND_S"), text = "is offline now", status = "failed" },
  { pattern = ns.SystemPattern("ERR_ALREADY_IN_GROUP_S"), text = "is in another group", grouped = true },
  { pattern = ns.SystemPattern("ERR_DECLINE_GROUP_S"), text = "declined the invite" },
}

function Tavern:CHAT_MSG_SYSTEM(_, message)
  message = ns.Text(message)
  if not message then return end
  for _, rule in ipairs(SYSTEM) do
    local name = rule.pattern and string.match(message, rule.pattern)
    local key = name and ns.Key(name)
    if key and Tavern.Owns(key) then
      addLine(people[key], "event", rule.text)
      if rule.grouped then people[key].grouped = true end
      if rule.status then setStatus(people[key], rule.status) end
      return changed()
    end
  end
end

-- The party -------------------------------------------------------------------

function Tavern:Roster()
  local before = units
  units = {}
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.UnitFullName(unit)
    local key = name and ns.Key(name)
    if key and people[key] then units[key] = unit end
  end
  if next(units) ~= nil then self:Watch() end
  for key, person in pairs(people) do
    local status = person.status
    if units[key] and not before[key] and not shopHas(key)
      and (status == "waiting" or status == "haggle" or status == "agreed" or status == "no" or status == "failed") then
      person.price = person.price or self:Offer()
      person.grouped = nil
      addLine(person, "event", "joined the group")
      person.joinedAt = GetTime()
      setStatus(person, "group")
    elseif not units[key] and status == "group" then
      addLine(person, "event", "left the group")
      setStatus(person, "agreed")
    end
  end
  changed()
end

function Tavern:Invite(person)
  if not person or not self:Open(person) then return end
  if units[person.key] then return say(person.name .. " is in your group already.") end
  if person.grouped then
    -- The game says they are in a group: only they can bring the two together.
    person.grouped = nil
    whisper(person, fill("inviteMe", person), "auto")
    return changed()
  end
  if IsInGroup() and not ns.IsLeader() then
    return say("You are not the group leader, so you cannot invite. Leave the group or ask them for an invite.")
  end
  addLine(person, "event", "invite sent")
  ns.Invite(person.name)
  changed()
end

local function leave()
  local go = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
  if go then pcall(go) end
end

-- Only the two of us: leave. More people (customers): just this one goes.
function Tavern:Finish(person)
  if not person then return end
  if person.status == "new" then
    -- Not asked yet: just off the list, until the next search finds them.
    drop(person)
    return changed()
  end
  if units[person.key] then
    if #ns.GroupUnits() <= 1 then
      leave()
      addLine(person, "event", "you left the group")
    elseif ns.IsLeader() then
      ns.Uninvite(person.name)
      addLine(person, "event", "removed from the group")
    else
      say("There are others in the group and you are not the leader. Leave it yourself if you want to.")
    end
  end
  if attempt and attempt.key == person.key then attempt = nil end
  person.unread = nil
  -- Someone still in play is told; who said no or helped already is not.
  local status = person.status
  if (status == "waiting" or status == "haggle" or status == "agreed" or status == "group")
    and not (person.helped and not person.asked) then
    person.bye = true
    whisper(person, fill("bye", person), "auto")
  end
  person.closedAt = time()
  -- Who brought you here stays on the list: you may want to come back at once.
  if person.helped then renew(person) else setStatus(person, "done") end
  changed()
end

-- Everyone still in play who is not with you.
local function others()
  local list = {}
  for _, person in pairs(people) do
    if running(person) and not units[person.key] and person.status ~= "ported" and not shopHas(person.key) then
      list[#list + 1] = person
    end
  end
  table.sort(list, function(a, b) return a.key < b.key end)
  return list
end

function Tavern:Others()
  return #others()
end

-- One click tells all of them you found someone and closes their talks. The
-- whispers go out one after another, so the game does not take them for spam.
function Tavern:EndOthers()
  local list = others()
  for i, person in ipairs(list) do
    person.bye, person.unread, person.closedAt = true, nil, time()
    setStatus(person, "done")
    self:ScheduleTimer(function()
      whisper(person, fill("bye", person), "auto")
      changed()
    end, (i - 1) * 0.8 + 0.01)
  end
  if #list > 0 then say(string.format("Told %d others that you found someone.", #list)) end
  changed()
end

local function world(map, x, y)
  if not CreateVector2D or not C_Map.GetWorldPosFromMapPos then return nil end
  local ok, instance, spot = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
  if not ok or type(spot) ~= "table" or not spot.GetXY then return nil end
  local wx, wy = spot:GetXY()
  if not ns.Number(wx) or not ns.Number(wy) then return nil end
  return wx, wy, instance
end

-- Yards from someone in the party to the nearest innkeeper of the zone they
-- are in, and that zone. Nothing when the game does not tell where they are.
function Tavern:FromInn(person)
  local unit = person and units[person.key]
  if not unit then return nil end
  local map, zone = ns.CityOf(unit)
  if not map or not C_Map.GetPlayerMapPosition then return nil, zone end
  local ok, spot = pcall(C_Map.GetPlayerMapPosition, map, unit)
  if not ok or type(spot) ~= "table" or not spot.GetXY then return nil, zone end
  local x, y = spot:GetXY()
  if not ns.Number(x) or not ns.Number(y) or (x == 0 and y == 0) then return nil, zone end
  local px, py = world(map, x, y)
  local near
  for _, town in ipairs(Tavern.TOWNS) do
    if px and (zone == town.zone or zone == "The " .. town.zone or zone == Tavern.ZoneName(town)) then
      local ix, iy = world(map, town.inn[1] / 100, town.inn[2] / 100)
      local yards = ix and math.sqrt((px - ix) ^ 2 + (py - iy) ^ 2)
      if yards and (not near or yards < near) then near = yards end
    end
  end
  return near, zone
end

-- The scroll --------------------------------------------------------------------

function Tavern:Scrolls()
  return ns.ItemCount(ns.LIMINAL_SCROLL)
end

function Tavern:Macro(person)
  local unit = person and units[person.key]
  if not unit or self:Scrolls() < 1 or not ns.IsResting() then return nil end
  return string.format("/use [@%s] item:%d", unit, ns.LIMINAL_SCROLL)
end

-- The shop's pick-up trips must not take this scroll for one of theirs.
function Tavern.Casting()
  return attempt ~= nil or (portedAt ~= nil and GetTime() - portedAt < 5)
end

function Tavern:ScrollClicked(person)
  -- Pressing and letting go are two clicks to the game, but one to you.
  local again = GetTime() - clickedAt < 0.6
  clickedAt = GetTime()
  if again or not person then return end
  if not units[person.key] then return say("The scroll needs them in your group first. Click INVITE.") end
  if self:Scrolls() < 1 then return say("No Scroll of Liminal Passage in your bags.") end
  if not ns.IsResting() then return say("Rest first yourself: go into an inn or a city.") end
  if attempt and (attempt.cast or GetTime() - attempt.at < 1) then return end
  attempt = { key = person.key, at = GetTime() }
  trace("scroll-click", person.name, units[person.key])
  self:Watch()
  changed()
end

local function scrollFailed(text)
  local person = attempt and people[attempt.key]
  attempt = nil
  if not person then return end
  addLine(person, "event", "the scroll failed" .. (text and (": " .. text) or "") .. ", nothing to pay")
  changed()
end

-- While someone from here is in your group, once a second: where you are and
-- how many scrolls you have. A scroll gone and a jump over the map is the
-- teleport, whichever button used the scroll.
local seen
local jumpAt = -1000

local function look()
  local before = seen
  seen = { city = ns.CityOf("player"), spot = ns.Position("player"), count = Tavern:Scrolls() }
  if not before then return false end
  seen.city, seen.spot = seen.city or before.city, seen.spot or before.spot
  local from, to = before.spot, seen.spot
  if before.city and seen.city ~= before.city then
    jumpAt = GetTime()
  elseif from and to and (to.map ~= from.map or math.sqrt((to.x - from.x) ^ 2 + (to.y - from.y) ^ 2) > JUMP) then
    jumpAt = GetTime()
  end
  return seen.count < before.count
end

-- The one in your group a scroll without our button must have been for.
local function partner()
  local found
  for key in pairs(units) do
    if people[key].status ~= "new" and not shopHas(key) then
      if found then return nil end
      found = key
    end
  end
  return found
end

local function adopt()
  if attempt then return end
  local key = partner()
  if key then
    attempt = { key = key, at = GetTime() }
    trace("scroll-seen", people[key].name)
  end
end

function Tavern:Travel()
  if not attempt and next(units) == nil then
    if self.watch then self:CancelTimer(self.watch) end
    self.watch, seen = nil, nil
    return
  end
  if look() then
    adopt()
    if attempt then attempt.used = true end
  end
  if not attempt then return end
  if attempt.used and jumpAt >= attempt.at - 3 then
    local person = people[attempt.key]
    attempt, portedAt = nil, GetTime()
    if person then
      addLine(person, "event", "teleported")
      person.ported, person.helped = true, true
      setStatus(person, person.paid and "paid" or "ported")
      self:Day().ports = self:Day().ports + 1
    end
    return changed()
  end
  if GetTime() - (attempt.done or attempt.at) > TRAVEL_WAIT then scrollFailed("it did not take you there") end
end

function Tavern:Watch()
  if self.watch then return end
  look()
  self.watch = self:ScheduleRepeatingTimer("Travel", 1)
end

local function mine(unit)
  return not ns.IsSecret(unit) and unit == "player"
end

local function isScroll(spell)
  return not ns.IsSecret(spell) and spell == ns.Pickup.SPELL
end

function Tavern:UNIT_SPELLCAST_START(_, unit, cast, spell)
  if mine(unit) and isScroll(spell) then adopt() end
  if not attempt or attempt.cast or not mine(unit) then return end
  if not isScroll(spell) and GetTime() - attempt.at > CLICK_ERROR then return end
  attempt.cast = ns.Text(cast) or true
  trace("scroll-cast", ns.Number(spell))
  changed()
end

local function sameCast(cast)
  cast = ns.Text(cast)
  return attempt.cast == true or cast == nil or cast == attempt.cast
end

function Tavern:UNIT_SPELLCAST_SUCCEEDED(_, unit, cast, spell)
  if not attempt or not mine(unit) then return end
  if not isScroll(spell) and not (attempt.cast and sameCast(cast)) then return end
  attempt.used, attempt.done = true, GetTime()
  trace("scroll-done", ns.Number(spell))
end

function Tavern:CastBroken(_, unit, cast)
  if not attempt or attempt.done or not attempt.cast or not mine(unit) or not sameCast(cast) then return end
  scrollFailed("interrupted, stand still")
end

function Tavern:UI_ERROR_MESSAGE(_, _, message)
  message = ns.Text(message)
  for _, person in pairs(people) do
    if person.paying and GetTime() - person.paying < 2 and message and string.find(message, "Trade target", 1, true) then
      person.paying = nil
      say(person.name .. " is too far away to trade. Walk up to them and click TRADE again.")
    end
  end
  if not attempt then return end
  if attempt.done then
    -- The cast goes through even at someone who is not resting, and then fails.
    if GetTime() - attempt.done < 0.5 then scrollFailed("they are not in an inn or a city yet") end
    return
  end
  if attempt.cast or GetTime() - attempt.at > CLICK_ERROR then return end
  if message and string.find(message, "not in your party", 1, true) then
    message = "the game needs a few seconds after they join, click SCROLL again"
  end
  scrollFailed(message)
end

-- Paying ------------------------------------------------------------------------

local function given()
  local _, amount = ns.TradeMoney()
  return amount or 0
end

-- Only the game's own window may put gold into a trade: an addon that tries is
-- turned down with a "blocked action" box. So you type it, and this says how
-- much and whether it is right.
function Tavern:PutMoney(person)
  if not trade or trade.closed or trade.key ~= person.key then return end
  local amount, put = person.price or self:Offer(), given()
  local text = ns.Money.Text
  if put == amount then return say(text(amount) .. " is in, just as agreed. Click Trade.") end
  if put > 0 then return say(string.format("You put in %s, agreed was %s.", text(put), text(amount))) end
  say(string.format("Type %s into the trade window, then click Trade.", text(amount)))
end

-- Any time you like: TRADE opens the trade and tells the agreed sum.
function Tavern:Pay(person)
  if not person then return end
  if person.status ~= "new" or trade and trade.key == person.key then
    if not self:Open(person) then return end
  end
  if trade and not trade.closed then
    if trade.key == person.key then return self:PutMoney(person) end
    return say("The open trade is with someone else, not with " .. person.name .. ".")
  end
  local unit = units[person.key]
  local target = ns.UnitFullName("target")
  if not unit and target and ns.Key(target) == person.key then unit = "target" end
  if not unit then
    return say(person.name .. " is not in your group. Target them or open the trade yourself, then click TRADE.")
  end
  if not self:Open(person) then return end
  person.paying = GetTime()
  if InitiateTrade then pcall(InitiateTrade, unit) end
  say("Opening the trade. If it does not open, step closer and click again.")
end

function Tavern:TRADE_SHOW()
  local name = ns.UnitFullName("NPC")
  if not name and TradeFrameRecipientNameText then name = ns.Text(TradeFrameRecipientNameText:GetText()) end
  trade = name and { key = ns.Key(name), given = 0 } or nil
  local person = trade and people[trade.key]
  if not person or not person.paying or GetTime() - person.paying > 20 then return end
  person.paying = nil
  self:ScheduleTimer(function() self:PutMoney(person) end, 0.5)
end

function Tavern:TradeMoney()
  if not trade or trade.closed then return end
  trade.given = given()
  local person = people[trade.key]
  if person and person.status ~= "new" and trade.given > 0 then self:PutMoney(person) end
end

function Tavern:TRADE_ACCEPT_UPDATE(_, ours, theirs)
  if not trade or trade.closed then return end
  trade.given = given()
  if ns.Number(ours) == 1 or ns.Number(theirs) == 1 then trade.accepted = trade.given end
end

function Tavern:TradeClosed()
  local old = trade
  if not old then return end
  old.closed = true
  self:ScheduleTimer(function() if trade == old then trade = nil end end, 3)
end

function Tavern:UI_INFO_MESSAGE(_, ...)
  if not trade or trade.finished then return end
  local complete = false
  for i = 1, select("#", ...) do
    local value = select(i, ...)
    if not ns.IsSecret(value) and value ~= nil and value == ERR_TRADE_COMPLETE then complete = true end
  end
  if not complete then return end
  trade.finished = true
  local person, paid = people[trade.key], trade.accepted or trade.given
  if not person or paid <= 0 or person.status == "new" then return end
  self:Day().gold = self:Day().gold + paid
  addLine(person, "event", "trade done: you gave " .. ns.Money.Text(paid))
  person.paid = true
  setStatus(person, "paid")
  whisper(person, fill("thanks", person, paid), "auto")
  changed()
end

function Tavern:Forbidden(_, addon, action)
  -- A search the game did not take from an addon: no use waiting for it.
  if addon == ns.NAME and search and GetTime() - searchAt < 0.5 then
    trace("who-blocked", ns.Text(action))
    if search.fromPick then store().pickBlocked = true end
    unhushWho(search.hushed)
    search, searchAt = nil, -100
    return say("The game did not let that search through. Click SEARCH.")
  end
end

function Tavern:OnEnable()
  local saved = store().people
  for key, person in pairs(saved) do
    if time() - (person.last or 0) > (person.helped and KEEP_HELPED or DAY) then
      saved[key] = nil
    else
      people[key] = person
      if person.status == "new" and not (person.helped and time() - person.last < LIVE_FOR) then person.status = "done" end
    end
    local last = person.lines[#person.lines]
    if person.status == "no" and last and last.who == "them" and Tavern.Read(last.text).later then person.status = "failed" end
  end
  self:RegisterEvent("WHO_LIST_UPDATE")
  self:RegisterEvent("CHAT_MSG_WHISPER")
  self:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
  self:RegisterEvent("CHAT_MSG_PARTY", "OnGroupChat")
  self:RegisterEvent("CHAT_MSG_PARTY_LEADER", "OnGroupChat")
  self:RegisterEvent("CHAT_MSG_RAID", "OnGroupChat")
  self:RegisterEvent("CHAT_MSG_RAID_LEADER", "OnGroupChat")
  self:RegisterEvent("CHAT_MSG_SYSTEM")
  self:RegisterEvent("GROUP_ROSTER_UPDATE", "Roster")
  self:RegisterEvent("PLAYER_ENTERING_WORLD", "Roster")
  self:RegisterEvent("PLAYER_UPDATE_RESTING", changed)
  self:RegisterEvent("BAG_UPDATE_DELAYED", changed)
  self:RegisterEvent("UNIT_SPELLCAST_START")
  self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
  self:RegisterEvent("UNIT_SPELLCAST_FAILED", "CastBroken")
  self:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED", "CastBroken")
  self:RegisterEvent("UI_ERROR_MESSAGE")
  self:RegisterEvent("UI_INFO_MESSAGE")
  self:RegisterEvent("TRADE_SHOW")
  self:RegisterEvent("PLAYER_TRADE_MONEY", "TradeMoney")
  self:RegisterEvent("TRADE_ACCEPT_UPDATE")
  self:RegisterEvent("TRADE_CLOSED", "TradeClosed")
  self:RegisterEvent("TRADE_REQUEST_CANCEL", "TradeClosed")
  self:RegisterEvent("ADDON_ACTION_FORBIDDEN", "Forbidden")
  self:RegisterEvent("ADDON_ACTION_BLOCKED", "Forbidden")
  self:Roster()
end
