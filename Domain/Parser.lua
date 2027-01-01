local _, ns = ...

local Parser = {}
ns.Parser = Parser

local function set(list)
  local out = {}
  for i = 1, #list do out[list[i]] = true end
  return out
end

local PORTAL = set({ "port", "ports", "portal", "portals", "porting", "teleport", "tele", "tp", "portalu", "portale",
  "portalik", "teleportu", "teleporta", "przerzut", "przerzuc", "przerzucisz", "teleportuj" })
local PORTAL_TYPO = set({ "prot", "prots", "potr", "poart", "prt", "portt", "poort", "pport", "portl", "portla",
  "protal", "protals", "potal", "portel", "portale", "portin", "portn" })
local MAGE = set({ "mage", "mages" })
local SPEC = set({ "frost", "fire", "arcane", "aoe", "dps", "boost", "boosting", "tank" })
local BUY_STRONG = set({ "wtb", "lf", "need", "looking", "buying", "buy" })
local BUY_WEAK = set({ "any", "anyone", "anybody", "someone", "can", "could", "pls", "plz", "please", "pay", "paying",
  "tip", "tipping", "want", "get" })
local ASK = set({ "any", "anyone", "anybody", "any1", "someone", "somebody", "can", "could", "want", "able" })
local TIP = set({ "tip", "tipping", "pay", "paying" })
local SELL_HARD = set({ "wts", "selling", "sell", "sells", "offering", "service", "services", "customers", "lfw" })
local SELL_SOFT = set({ "available", "cheap", "free", "pst", "whisper", "w", "pm", "taxi", "open", "bank", "standing",
  "tips", "making", "opening", "fee", "fees", "appreciated", "welcome", "reagent", "reagents", "instant",
  "msg" })
local SUMMON = set({ "summon", "summons", "summoning", "summoner", "summoners" })
local COIN = set({ "s", "g", "silver", "gold" })
local INVITE = set({ "inv", "invite", "invites" })
local AFFIRM = set({ "yes", "y", "ye", "yea", "yeah", "yep", "yup", "ok", "okay", "k", "sure", "pls", "plz", "please" })
local POLITE = set({ "pls", "plz", "please", "plx", "plox", "plez" })
local GROUP = set({ "lfm", "lfg", "tank", "tanks", "heal", "heals", "healer", "healers", "dps", "recruiting", "group",
  "grp", "raid", "guild", "carry", "boost", "boosting", "farm", "farming", "aoe", "run", "runs", "spot" })
local DUNGEON = set({ "rfc", "wc", "vc", "deadmines", "sfk", "bfd", "stocks", "stockade", "stockades", "gnomer",
  "gnomeregan", "rfk", "sm", "gy", "cath", "cathedral", "lib", "library", "armory", "rfd", "ulda", "uldaman", "zf",
  "mara", "maraudon", "st", "sunken", "brd", "lbrs", "ubrs", "dme", "dmw", "dmn", "strat", "stratholme", "scholo",
  "scholomance", "ony", "onyxia", "mc", "bwl", "zg", "aq", "aq20", "aq40", "naxx", "kara", "ramps", "dungeon",
  "dungeons", "instance" })
local CHATTER = set({ "is", "was", "were", "are", "am", "lol", "lmao", "haha", "hahaha", "xd", "why", "how", "where",
  "when", "what", "whats", "know", "does", "did", "my", "cheaper", "than", "wrong", "yesterday", "tomorrow", "tonight",
  "later", "brb", "omw", "heading", "going", "imagine" })
local TOPIC = set({ "trainer", "trainers", "train", "training", "learn", "learned", "spell", "spells", "bugged",
  "broken", "zep", "zeppelin", "zeppelins", "boat", "flight", "tome", "rune", "runes", "reagent", "reagents",
  "lockpick", "lockpicks", "lockpicking", "lockpicker", "lockbox", "lockboxes", "box", "boxes", "rogue", "rogues",
  "enchant", "enchants", "enchanter", "enchanters", "enchanting", "ench", "chant", "chanter", "chanters" })
local ASK_PHRASES = {
  { " how much ", { how = true, is = true }, "price" },
  { " whats the price ", { whats = true }, "price" },
  { " what is the price ", { what = true, is = true }, "price" },
  { " price for ", {}, "price" },
  { " is there ", { is = true }, "ask" },
  { " are there ", { are = true }, "ask" },
  { " is anyone ", { is = true }, "ask" },
  { " is any ", { is = true }, "ask" },
  { " who is ", { is = true }, "ask" },
  { " my friend", { my = true } },
  { " my friends", { my = true } },
  { " my buddy", { my = true } },
  { " my mate", { my = true } },
  { " my wife", { my = true } },
  { " my gf", { my = true } },
  { " my bf", { my = true } },
  { " my bro", { my = true } },
  { " my alt", { my = true } },
}
local SELLER_HOOKS = {
  "need%s+an?%s+port%a*%s*%?", "need%s+port%a*%s*%?", "^%W*ports?%s+anyone", "^%W*portals?%s+anyone",
  "any[o1b][a-z]*%s+needs?%s+an?%s+port", "who%s+needs?%s+an?%s+port", "who%s+needs?%s+port",
}
local INVITE_TYPO = "^i[nm]+[vb]+[itevs]*$"
local LEAD_IN = set({ "to", "2" })
local ORIGIN = set({ "from", "in", "at" })
local NEGATE = set({ "not", "dont", "except", "without" })
local BRIDGE = set({ "to", "2", "want", "need", "going", "the", "for" })
local CORRECT = set({ "instead", "actually", "sorry", "nvm", "rather", "change", "changed", "wait", "meant" })
local NO_GUESS = set({ "under", "storm", "silver", "thunder" })
local WATER = set({ "wata", "wotah", "water", "waters", "watter", "watters", "wather", "watr", "wtr", "wate", "wter", "warer", "wattr",
  "watta", "waterr", "wateer", "wtaer", "watre", "woter", "wotah", "agua", "drink", "drinks", "drinkies", "dring", "drnk",
  "mana", "manna", "h2o", "woda", "wody", "wode", "wodka", "wodki", "wodke", "wodyy", "picie", "picia", "pic",
  "napoj", "napoje", "napojow", "popic", "mane", "liquid", "liquids", "beverage", "beverages", "refreshments" })
local FOOD = set({ "food", "foods", "foood", "fooood", "fod", "fud", "foodz", "bread", "breads", "bred", "muffin",
  "muffins", "cinnamon", "cinammon", "cinamon", "sourdough", "pumpernickel", "rye", "jedzenie", "jedzenia", "jedzonko",
  "jedzonka", "zarcie", "zarcia", "zarelko", "zarlo", "zarla", "chleb", "chleba", "chlebek", "bulka", "bulki", "bulke",
  "jesc", "papu", "zryc" })
local WATER_NAME = { crystal = 55, sparkling = 45, mineral = 35, spring = 25, purified = 15 }
local FOOD_NAME = { cinnamon = 55, sourdough = 35, pumpernickel = 25, rye = 15 }
local ROLL = set({ "roll", "rolls" })
local SWEET_ROLL = 45
local NOT_SUPPLY = set({ "breathing", "breath", "walking", "walk", "elemental", "elementals", "ele", "elixir", "potion",
  "pot", "totem", "shield", "flask", "essence", "globe" })
local THANKS = set({ "ty", "thx", "thanks", "thank", "tyvm", "thnx", "thanx", "tyty" })
local LFG = set({ "tank", "heal", "heals", "healer", "healers", "dps", "lfm", "lfg", "group", "grp", "raid", "guild" })
local LEVEL_WORD = set({ "lvl", "lv", "level", "l" })
local TOP = set({ "top", "best", "highest", "max" })
local STACK_WORD = set({ "stack", "stacks", "stax" })
local BEFORE_KIND = set({ "mage", "mages", "conjured", "conj", "conjure", "magic" })
local RANK_LEVEL = { [15] = true, [25] = true, [35] = true, [45] = true, [55] = true }
local JOINED = {
  { " thunder bluff ", " thunderbluff " },
  { " thunder to bluff ", " thunderbluff " },
  { " under city ", " undercity " },
  { " storm wind ", " stormwind " },
  { " iron forge ", " ironforge " },
  { " silver moon ", " silvermoon " },
}

local ALIAS, WEAK, NEAR = {}, {}, {}
for _, portal in ipairs(ns.PORTALS) do
  for _, word in ipairs(portal.words) do ALIAS[word] = portal.key end
  for _, word in ipairs(portal.weak or {}) do WEAK[word] = portal.key end
  for _, word in ipairs(portal.near or {}) do NEAR[word] = portal.key end
end

local TOWN, TOWN_WEAK = {}, {}
for _, town in ipairs(ns.TOWNS) do
  for _, word in ipairs(town.words) do TOWN[word] = town.key end
  for _, word in ipairs(town.weak or {}) do TOWN_WEAK[word] = town.key end
end

local FULL = {}
for _, portal in ipairs(ns.PORTALS) do
  if portal.words[1] then FULL[#FULL + 1] = { word = portal.words[1], key = portal.key } end
end

local function distance(a, b)
  local previous = {}
  for j = 0, #b do previous[j] = j end
  for i = 1, #a do
    local current = { [0] = i }
    local letter = string.byte(a, i)
    for j = 1, #b do
      local cost = letter == string.byte(b, j) and 0 or 1
      current[j] = math.min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
    end
    previous = current
  end
  return previous[#b]
end

local function guess(word)
  local length = #word
  if length < 5 or NO_GUESS[word] then return nil end
  local found
  for _, full in ipairs(FULL) do
    local target = full.word
    local allowed = #target >= 10 and 2 or 1
    local hit = (length < #target and string.sub(target, 1, length) == word)
      or (math.abs(length - #target) <= allowed and distance(word, target) <= allowed)
    if hit then
      if found and found ~= full.key then return nil end
      found = full.key
    end
  end
  return found
end

-- "unedr", "udner", "thudner": one slip in "under" or "thunder", two swapped
-- letters count as one. Read only where a city belongs, see NEAR.
local SLIPS = { { word = "under", key = "undercity" }, { word = "thunder", key = "thunderbluff" } }

local function slip(word)
  if #word < 4 or #word > 8 or NO_GUESS[word] then return nil end
  for _, item in ipairs(SLIPS) do
    if math.abs(#word - #item.word) <= 1 then
      if distance(word, item.word) <= 1 then return item.key end
      for i = 1, #word - 1 do
        local swapped = string.sub(word, 1, i - 1) .. string.sub(word, i + 1, i + 1) .. string.sub(word, i, i)
          .. string.sub(word, i + 2)
        if swapped == item.word then return item.key end
      end
    end
  end
  return nil
end

-- "ok 2 sec", "5min", "1 moment": a wait, not an amount.
local TIME = set({ "sec", "secs", "second", "seconds", "min", "mins", "minute", "minutes", "minutka", "minutki", "minuty",
  "minut", "hour", "hours", "hr", "hrs", "moment", "moments", "sek", "sekund", "sekundy", "sekunde" })

-- "55water", "2food": the amount or level and the goods are two words.
local GLUED = { "water", "waters", "wate", "wat", "food", "foods", "drink", "drinks", "bread", "rolls", "stack", "stacks", "stak", "staks" }
for i, word in ipairs(GLUED) do GLUED[word] = i end

function Parser.WithoutTimes(text)
  text = string.gsub(text, "%f[%w](%d+)(%a+)%f[%A]", function(number, word)
    if GLUED[string.lower(word)] then return number .. " " .. word end
  end)
  return (string.gsub(text, "%f[%w]%d+%s*(%a+)%f[%A]", function(word)
    if TIME[string.lower(word)] then return " " end
  end))
end

-- "5 stacks of 20", "5x20": five stacks, the 20 is only how big one is. "One more
-- full", "a full trade": as much as goes into one trade.
function Parser.Stacks(text)
  text = string.lower(text)
  text = string.gsub(text, "(%f[%d]%d%s*stacks?)%s+of%s+20%f[%D]", "%1")
  text = string.gsub(text, "%f[%d](%d)%s*x%s*20%f[%D]", "%1 stacks")
  text = string.gsub(text, "%f[%a]a%s+full%s+trade%f[%A]", "6 stacks")
  text = string.gsub(text, "%f[%a]full%s+trade%f[%A]", "6 stacks")
  text = string.gsub(text, "%f[%a]one%s+more%s+full%s*$", "6 stacks")
  text = string.gsub(text, "%f[%a]another%s+full%s*$", "6 stacks")
  return (string.gsub(text, "(stacks)%s+window", "%1"))
end

local function tokens(message)
  local text = ns.Russian.Lower(Parser.Stacks(ns.Polish.Ascii(message)))
  text = string.gsub(" " .. text .. " ", "%s%+%s", " yes ")
  text = string.gsub(text, "'", "")
  text = string.gsub(text, "[<:;]+3+", " ")
  text = string.gsub(text, "[%-=]*>+", " to ")
  text = string.gsub(text, "@", " at ")
  text = string.gsub(text, "\226\128[\147\148]", " to ")
  text = string.gsub(text, "%s*%-+%s*", " to ")
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|r", "")
  text = string.gsub(text, "|h.-|h%[(.-)%]|h", " %1 ")
  text = string.gsub(ns.Russian.Letters(text), "[^%w\128-\255]+", " ")
  text = Parser.WithoutTimes(ns.Russian.Translate(text))
  for _, pair in ipairs(JOINED) do text = string.gsub(text, pair[1], pair[2]) end
  for _, pair in ipairs(ns.TOWN_JOINED) do text = string.gsub(text, pair[1], pair[2]) end
  local words = {}
  for word in string.gmatch(text, "%S+") do words[#words + 1] = word end
  return words, text
end

local function kindOf(word)
  if WATER[word] then return "water" end
  if FOOD[word] then return "food" end
  return nil
end

local function stacksOf(count)
  if count <= ns.TRADE_SLOTS then return count end
  return math.min(ns.TRADE_SLOTS, math.ceil(count / ns.Conjured.STACK))
end

local function levelWord(word, after)
  local level = tonumber(string.match(word, "^(%d+)lv?l?$") or string.match(word, "^lv?l?(%d+)$"))
  if level then return level, 0 end
  if LEVEL_WORD[word] and tonumber(after) then return tonumber(after), 1 end
  if TOP[word] then return ns.Conjured.MAX_LEVEL, 0 end
  return nil
end

local function named(word, after)
  if WATER_NAME[word] and WATER[after] then return "water", WATER_NAME[word], 1 end
  if word == "sweet" and ROLL[after] then return "food", SWEET_ROLL, 1 end
  if FOOD_NAME[word] then return "food", FOOD_NAME[word], 0 end
  return nil
end

local function townAt(words, i)
  local word = words[i]
  if TOWN[word] then return TOWN[word] end
  local weak = TOWN_WEAK[word]
  if weak and (ORIGIN[words[i - 1]] or LEAD_IN[words[i + 1]]) then return weak end
  return nil
end

local function startsKind(words, at)
  return kindOf(words[at]) ~= nil or named(words[at], words[at + 1]) ~= nil
end

local function classify(words, i)
  local word, after = words[i], words[i + 1]
  local namedKind, namedLevel, namedSkip = named(word, after)
  if namedKind then return "kind", namedKind, namedSkip, namedLevel end
  local kind = kindOf(word)
  if kind then return "kind", kind, 0 end
  local level, skip = levelWord(word, after)
  if level then return "level", level, skip end
  local count = tonumber(string.match(word, "^x(%d+)$") or string.match(word, "^(%d+)x$")
    or string.match(word, "^(%d+)stacks?$"))
  if count then return "amount", math.min(count, ns.TRADE_SLOTS), 0 end
  count = tonumber(word)
  if count and RANK_LEVEL[count] and kindOf(after) then return "level", count, 0 end
  -- "55 mage water": the level, not 55 pieces.
  if count and RANK_LEVEL[count] and BEFORE_KIND[after] and kindOf(words[i + 2]) then return "level", count, 1 end
  if count and STACK_WORD[after] then return "amount", math.min(count, ns.TRADE_SLOTS), 1 end
  if count and RANK_LEVEL[count] and kindOf(words[i - 1]) then return "level", count, 0 end
  if count and count <= ns.Conjured.MAX_LEVEL and LEVEL_WORD[after] and not tonumber(words[i + 2]) then
    return "level", count, 1
  end
  if count then return "amount", stacksOf(count), 0 end
  if STACK_WORD[word] then return "amount", 1, 0 end
  return nil
end

local function wanted(words, supply, counted)
  local thanks, buying = false, counted
  for _, word in ipairs(words) do
    if NOT_SUPPLY[word] then return false end
    if THANKS[word] then thanks = true end
    if BUY_STRONG[word] or BUY_WEAK[word] then buying = true end
    if LFG[word] then supply.lfg = true end
  end
  return not thanks or buying
end

local function noteKind(supply, state, kind, at, level)
  supply[kind] = state.pending or supply[kind] or 1
  supply.found, state.pending, state.lastAt, state.lastKind = true, nil, at, kind
  if level then
    supply.levels = supply.levels or {}
    supply.levels[kind] = level
  end
end

-- "150 mana on legs", "mana to chest", "LF enchanter 100 mana": an enchant,
-- not water. "need mana" and "mana water" stay water.
local ENCHANT = set({ "enchant", "enchants", "enchanter", "enchanters", "enchanting", "enchantment", "enchantments",
  "ench", "enchs", "chant", "chants", "chanter", "chanters" })
local ENCHANT_SLOT = set({ "leg", "legs", "chest", "bracer", "bracers", "wrist", "wrists", "glove", "gloves", "boot",
  "boots", "cloak", "cape", "weapon", "wep", "shield", "helm", "head" })
local STAT = set({ "mana", "manna", "mane" })

local function wantsEnchant(words)
  local stat, slot, goods = false, false, false
  for _, word in ipairs(words) do
    if ENCHANT[word] then return true end
    if STAT[word] then stat = true elseif WATER[word] or FOOD[word] then goods = true end
    if ENCHANT_SLOT[word] then slot = true end
  end
  return stat and slot and not goods
end

-- Wants it for nothing: "lf free port", "port for free", "no gold". Not
-- "any mage free?", "feel free" or "not free".
local FREE = set({ "free", "4free", "darmo", "darmowy", "darmowa", "darmowe", "darmowego", "darmowej" })
local FREE_NOT_AFTER = set({ "feel", "not", "isnt", "you", "u", "youre", "ur", "mage", "mages", "anyone", "anybody",
  "someone", "is", "are", "im", "when", "if" })
local BROKE = { " no gold ", " no money ", " cant pay ", " cant afford ", " dont have gold ", " dont have money ",
  " dont have any gold ", " dont have any money ", " am broke ", " im broke " }

local function wantsFree(words, text)
  for _, phrase in ipairs(BROKE) do
    if string.find(text, phrase, 1, true) then return true end
  end
  for i, word in ipairs(words) do
    if FREE[word] then
      local before, after = words[i - 1], words[i + 1]
      if (before == "for" or before == "4") and words[i - 2] ~= "not" then return true end
      if before ~= "for" and before ~= "4" and after ~= "to" and not FREE_NOT_AFTER[before or ""] then return true end
    end
  end
  return false
end

local function readSupply(words)
  if wantsEnchant(words) then return nil end
  local supply, state = {}, { counted = false }
  local i = 1
  while i <= #words do
    local what, value, skip, level = classify(words, i)
    skip = skip or 0
    if what == "kind" then
      noteKind(supply, state, value, i + skip, level)
    elseif what == "level" then
      supply.level = value
      if state.lastAt == i - 1 then state.lastAt = i + skip end
    elseif what == "amount" then
      state.counted = true
      -- "2 water stack": the word adds no amount of its own.
      local bare = state.lastAt == i - 1 and STACK_WORD[words[i]]
      if bare then
        state.lastAt = i
      elseif state.lastAt == i - 1 and not startsKind(words, i + 1 + skip) then
        supply[state.lastKind] = value
      else
        state.pending = value
      end
    end
    i = i + 1 + skip
  end
  if not supply.found or not wanted(words, supply, state.counted) then return nil end
  supply.found = nil
  return supply
end

-- "1 stack + UC": how many stacks, when they did not say of what.
local function bareStacks(words)
  for i, word in ipairs(words) do
    local joined = tonumber(string.match(word, "^(%d+)stacks?$"))
    if joined then return math.min(joined, ns.TRADE_SLOTS) end
    if STACK_WORD[word] then
      local before = words[i - 1] or ""
      local count = tonumber(before) or tonumber(string.match(before, "^x(%d+)$") or string.match(before, "^(%d+)x$"))
      return math.max(1, math.min(count or 1, ns.TRADE_SLOTS))
    end
  end
  return nil
end

local function phrases(result, text)
  local spared = {}
  for _, phrase in ipairs(ASK_PHRASES) do
    if string.find(text, phrase[1], 1, true) then
      if phrase[3] == "price" then result.priceAsk = true elseif phrase[3] == "ask" then result.ask = true end
      for word in pairs(phrase[2]) do spared[word] = true end
    end
  end
  return spared
end

local function hooked(message)
  local lower = string.lower(message)
  for _, pattern in ipairs(SELLER_HOOKS) do
    if string.find(lower, pattern) then return true end
  end
  return false
end

local function thanked(words, i, named)
  local after = words[i + 1]
  return after == "for" or after == "4" or not named
end

local function readSignals(result, words, text, message)
  local spared = phrases(result, text)
  result.question = string.find(message, "?", 1, true) ~= nil or nil
  result.hook = hooked(message) or nil
  local named = result.dest ~= nil or result.town ~= nil
  local chatter = 0
  for i, word in ipairs(words) do
    local contact = word == "dm" and words[i + 1] == "me"
    if MAGE[word] then
      result.mage = true
      -- "Any frost mage 47+?": a mage to play with, not one to buy from.
      local level = tonumber(words[i + 1])
      if (SPEC[words[i - 1]] or level and level >= 10) and not result.portal and not result.supply and not named then
        result.group = true
      end
    end
    if ASK[word] then result.ask = true end
    if TIP[word] then result.tip = true end
    if POLITE[word] then result.polite = true end
    if THANKS[word] and thanked(words, i, named) then result.thanks = true end
    if TOPIC[word] then result.topic = true end
    if word == "me" then result.me = true end
    if GROUP[word] or string.find(word, "^lf%d+m$") then result.group = true end
    if DUNGEON[word] or (word == "dm" and not contact) then result.dungeon = true end
    if contact then result.sellSoft = true end
    if CHATTER[word] and not spared[word] then chatter = chatter + 1 end
    if not INVITE[word] and string.find(word, INVITE_TYPO) then result.invite = true end
  end
  result.chatter = chatter
end

function Parser.Parse(message)
  local words, text = tokens(message)
  local result = { words = #words, tokens = words, dests = 0, list = {}, supply = readSupply(words) }
  if not result.supply and not wantsEnchant(words) then result.bareStacks = bareStacks(words) end
  local seen, cities = {}, {}
  local townIndex, townKey
  for i, word in ipairs(words) do
    if PORTAL[word] or PORTAL_TYPO[word] then result.portal = true end
    if BUY_STRONG[word] then result.buyStrong = true end
    if BUY_WEAK[word] then result.buyWeak = true end
    if SELL_HARD[word] then result.sellHard = true end
    if SELL_SOFT[word] then result.sellSoft = true end
    if INVITE[word] then result.invite = true end
    if SUMMON[word] then result.summon = true end
    if AFFIRM[word] then result.affirm = true end
    if string.find(word, "^%d+[sg]$") or (tonumber(word) and COIN[words[i + 1]]) then result.price = true end
    local key = ALIAS[word]
    if not key and WEAK[word] then
      local before, after = words[i - 1], words[i + 1]
      if #words == 1 or LEAD_IN[before] or PORTAL[before] or POLITE[after] then key = WEAK[word] end
    elseif not key and (NEAR[word] or slip(word)) then
      local before, after = words[i - 1], words[i + 1]
      if #words == 1 or LEAD_IN[before] or PORTAL[before] or POLITE[after] or PORTAL[after]
        or i == 1 and result.supply or Parser.Here and cities[i - 1] and cities[i - 1] == Parser.Here() then
        key = NEAR[word] or slip(word)
      end
    end
    -- "225 and under", "under 225": an amount, not Undercity.
    if word == "under" and (tonumber(words[i + 1]) or (words[i - 1] == "and" or words[i - 1] == "or") and tonumber(words[i - 2])) then key = nil end
    local town = townAt(words, i)
    if town then
      townIndex, townKey = townIndex or i, townKey or town
    else
      cities[i] = key or guess(word)
    end
    if CORRECT[word] then result.correction = true end
  end
  for i = 1, #words do
    if cities[i] then
      local before, earlier = words[i - 1], words[i - 2]
      if NEGATE[before] or (BRIDGE[before] and NEGATE[earlier]) or (before == "of" and earlier == "instead") then
        seen[cities[i]] = true
        cities[i] = nil
      end
    end
  end
  for i = 1, #words do
    local key = cities[i]
    if key then
      local onward = cities[i + 2]
      if ORIGIN[words[i - 1]] or (LEAD_IN[words[i + 1]] and onward and onward ~= key) then
        result.origin = key
        if onward and onward ~= key then result.portal = true end
      end
    end
  end
  -- "Portal OG UD", said in Orgrimmar: from where you both are, to the other.
  if not result.origin and result.portal and Parser.Here then
    for i = 1, #words - 1 do
      if cities[i] and cities[i + 1] and cities[i] ~= cities[i + 1] and cities[i] == Parser.Here() then
        result.origin = cities[i]
        break
      end
    end
  end
  local destAt
  for i = 1, #words do
    local key = cities[i]
    if key and key ~= result.origin and not seen[key] then
      seen[key] = true
      result.dests = result.dests + 1
      destAt = destAt or i
      result.dest = result.dest or key
      result.list[#result.list + 1] = key
    end
  end
  if townIndex and (ORIGIN[words[townIndex - 1]] or not destAt or townIndex < destAt) then
    result.town = townKey
    if LEAD_IN[words[townIndex + 1]] and cities[townIndex + 2] then result.portal = true end
  end
  readSignals(result, words, text, message)
  result.free = wantsFree(words, text) or nil
  -- "can you port me or sell me a scroll?": buys, whatever the "sell" says.
  if string.find(text, " port me ", 1, true) or string.find(text, " sell me ", 1, true) then
    local ad = false
    for _, word in ipairs(words) do ad = ad or word == "wts" or word == "selling" end
    if not ad then result.sellHard, result.sellSoft, result.buyStrong = nil, nil, true end
  end
  if string.find(text, " i can ", 1, true) or string.find(text, " can port you ", 1, true) then
    result.sellSoft = true
    result.buyWeak, result.ask = nil, nil
  end
  return result
end

local KEYWORDS = { PORTAL, MAGE, BUY_STRONG, BUY_WEAK, SELL_HARD, SELL_SOFT, INVITE, SUMMON, AFFIRM, ALIAS, WEAK, NEAR,
  TOWN, TOWN_WEAK, WATER, FOOD, LFG }

function Parser.IsKeyword(word)
  for _, words in ipairs(KEYWORDS) do
    if words[word] then return true end
  end
  return false
end

function Parser.WantsEnchant(text)
  return wantsEnchant((tokens(text)))
end

function Parser.Words(text)
  return (tokens(text))
end

function Parser.Mentions(text, phrases)
  local _, spaced = tokens(text)
  for _, phrase in ipairs(phrases) do
    local _, wanted = tokens(phrase)
    if string.find(wanted, "[%w\128-\255]") and string.find(spaced, wanted, 1, true) then return phrase end
  end
  return nil
end
