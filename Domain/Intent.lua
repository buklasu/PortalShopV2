local _, ns = ...

local L = ns.L
local Intent = {}
ns.Intent = Intent

Intent.BUY = "buy"
Intent.SUPPLY = "supply"
Intent.SELL = "sell"
Intent.GROUP = "group"
Intent.ASKS = "asks"
Intent.OTHER = "other"

local SHORT = 3
local BARE = 2
local SUPPLY_WORDS = 10
local SHORT_SUPPLY = 5
local ASKER_REACH = 2
local NAME_MIN = 3

local POINTS = {
  port = 4, mage = 2, city = 3, route = 1, buy = 3, ask = 1, polite = 2, tip = 1, question = 2, me = 1, invite = 1,
  short = 1,
}
Intent.SURE = 7
Intent.LIKELY = 5
local CHATTER_COST = 3
local CHATTER_MAX = 2
local LONG_WORDS, LONG_COST = 10, 1
local LONGER_WORDS, LONGER_COST = 14, 3

local function set(list)
  local out = {}
  for i = 1, #list do out[list[i]] = true end
  return out
end

local ASKER = set({ "any", "anyone", "anybody", "any1", "someone", "who", "whos" })
local SELLING = set({ "selling", "sell", "sells" })

local function asksSeller(p)
  if p.asksSeller ~= nil then return p.asksSeller end
  local askerAt
  p.asksSeller = false
  for i, word in ipairs(p.tokens or {}) do
    if ASKER[word] then askerAt = i end
    if SELLING[word] and askerAt and i - askerAt <= ASKER_REACH then p.asksSeller = true end
  end
  return p.asksSeller
end

local function sells(p) return p.sellHard and not asksSeller(p) end
local function buys(p) return p.buyStrong or p.priceAsk or asksSeller(p) end
local function place(p) return p.dest or p.town end
local function named(p) return place(p) or p.origin end
local function marked(p)
  return buys(p) or p.ask or p.polite or p.tip or p.question or p.me or p.invite
end

local VETO = {
  { Intent.OTHER, L["no portal word"], function(p) return not (p.portal or p.mage or named(p)) end },
  { Intent.SELL, L["seller ad"], function(p) return sells(p) or p.hook end },
  { Intent.GROUP, L["group search"], function(p) return p.group or p.dungeon end },
  { Intent.OTHER, L["summons"], function(p) return p.summon end },
  { Intent.SELL, L["seller ad"], function(p) return p.dests > 1 and (p.price or p.sellSoft) end },
  { Intent.OTHER, L["food and water"], function(p) return p.supply and not p.portal and not place(p) end },
  { Intent.SELL, L["seller ad"], function(p) return p.sellSoft and not buys(p) end },
  { Intent.OTHER, L["something else"], function(p) return p.topic end },
  { Intent.OTHER, L["thanks"], function(p) return p.thanks and not buys(p) end },
  { Intent.OTHER, L["several cities"], function(p) return p.dests > 1 end },
  { Intent.OTHER, L["no portal word"], function(p)
    return not (p.portal or p.mage or ((buys(p) or p.invite) and place(p)))
  end },
  { Intent.OTHER, L["no buy words"], function(p) return not marked(p) and not place(p) and p.words > BARE end },
}

local function score(p)
  local points = 0
  local function add(on, name) if on then points = points + POINTS[name] end end
  add(p.portal, "port")
  add(p.mage, "mage")
  add(named(p), "city")
  add(p.mage and place(p), "route")
  add(buys(p), "buy")
  add(p.ask, "ask")
  add(p.polite, "polite")
  add(p.tip, "tip")
  add(p.question, "question")
  add(p.me, "me")
  add(p.invite, "invite")
  add(p.words <= SHORT, "short")
  points = points - math.min(p.chatter or 0, CHATTER_MAX) * CHATTER_COST
  if p.words > LONGER_WORDS then
    points = points - LONGER_COST
  elseif p.words > LONG_WORDS then
    points = points - LONG_COST
  end
  return points
end

local function sellerNamed(parsed, sellers)
  if not sellers then return nil end
  for _, word in ipairs(parsed.tokens or {}) do
    if #word >= NAME_MIN and sellers[word] then return sellers[word] end
  end
  return nil
end

function Intent.Portal(parsed, sellers)
  for _, rule in ipairs(VETO) do
    if rule[3](parsed) then return rule[1], rule[2], false end
  end
  local points = score(parsed)
  if points < Intent.LIKELY then
    return Intent.OTHER, string.format(L["unclear, %d of %d points"], points, Intent.LIKELY), false
  end
  local seller = sellerNamed(parsed, sellers)
  if seller then return Intent.ASKS, string.format(L["asks %s"], seller), false end
  local sure = points >= Intent.SURE and (marked(parsed) or place(parsed) ~= nil)
    and (parsed.portal or place(parsed) ~= nil)
  return Intent.BUY, string.format(L["%d points"], points), sure
end

local SUPPLY = {
  { Intent.OTHER, L["no food or water"], function(p) return not p.supply end },
  { Intent.GROUP, L["group search"], function(p) return p.supply.lfg end },
  { Intent.SELL, L["seller ad"], sells },
  { Intent.OTHER, L["too long"], function(p) return p.words > SUPPLY_WORDS end },
  { Intent.SUPPLY, L["buy words"], buys },
  { Intent.SELL, L["seller ad"], function(p) return p.sellSoft end },
  { Intent.SUPPLY, L["asks for it"], function(p) return p.buyWeak and (p.mage or p.words <= SHORT_SUPPLY) end },
}

function Intent.Supply(parsed)
  for _, rule in ipairs(SUPPLY) do
    if rule[3](parsed) then return rule[1], rule[2] end
  end
  return Intent.OTHER, L["no buy words"]
end

function Intent.Whisper(parsed, known, advertised, offered)
  if not known and sells(parsed) then return false end
  if not known and parsed.topic and not parsed.portal then return false end
  if parsed.thanks and not buys(parsed) and not parsed.dest then return false end
  if parsed.portal or (offered or 0) > 0 then return true end
  local short = parsed.words <= SHORT
  if parsed.dest and short then return true end
  if known and (parsed.invite or parsed.dest or (parsed.affirm and short)) then return true end
  if advertised and (parsed.dest or (parsed.invite and short)) then return true end
  return false
end
