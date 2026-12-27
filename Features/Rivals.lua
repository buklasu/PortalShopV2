local _, ns = ...

-- Two kinds of people the shop must not talk to like customers: another mage who
-- sells portals (his ads and his own shop's whispers read like orders), and
-- someone who complains about this addon. The second gets one short sorry, and
-- then nothing more until he asks for something himself.

local L = ns.L
local Rivals = {}
ns.Rivals = Rivals

local MUTE_TIME = 3600

local AD = { "^%W*inviting you", "just a mage", "whatever you need", "whisper me the city", "/w me the city" }
-- Two of these in one line, and nothing asked.
local HINTS = { "%d+%s*s%a*%s+portals", "portals?%s+%d+%s*s", "%d+%s*s%a*%s+a%s+stack", "meet me", "come to me",
  "inviting", "tips? welcome", "/w me", "whisper me" }
local COMPLAINT = {
  "fix%s+%a+%s+.*addon", "%f[%a]you?r%s+.*addon", "%f[%a]ur%s+.*addon", "shit%a*%s+addon", "%f[%a]bots?%f[%A]", "%f[%a]botting%f[%A]",
  "stop%s+spam", "stop%s+whisper", "stop%s+messag", "stop%s+writing", "leave%s+me%s+alone", "%f[%a]stfu%f[%A]",
  "shut%s+up", "fuck%s+off", "f%W+%a*%s+off",
}

-- Told to be quiet, whatever else is in it.
local LEAVE_ME = { "stop", "alone", "stfu", "shut%s+up", "fuck", "%f[%a]off%f[%A]", "spam" }

local mutedAt = {}

local function hits(text, list)
  local count = 0
  for _, pattern in ipairs(list) do
    if string.find(text, pattern) then count = count + 1 end
  end
  return count
end

function Rivals.IsAd(text)
  text = string.lower(text or "")
  if hits(text, AD) > 0 then return true end
  if string.find(text, "?", 1, true) then return false end
  local parsed = ns.Parser.Parse(text)
  if parsed.buyStrong or parsed.priceAsk then return false end
  return hits(text, HINTS) >= 2
end

function Rivals.IsComplaint(text)
  return hits(string.lower(text or ""), COMPLAINT) > 0
end

function Rivals.Muted(key)
  local at = mutedAt[key]
  if at and GetTime() - at < MUTE_TIME then return true end
  mutedAt[key] = nil
  return false
end

local function friendly(key)
  return ns.Free.IsFriend(key) or ns.Free.InGuild(key) or ns.Test.IsTester(key)
end

-- A mage by class, or somebody whose ad was seen.
function Rivals.Is(key, class)
  if ns.Sellers.Has(key) then return true end
  return class == "MAGE" and not friendly(key)
end

local function forget(key, why)
  local customer = ns.Customers:Find(key)
  if customer and not customer.unit then ns.Customers:Drop(customer, why) end
  local order = ns.Supplies:Find(key)
  if order then ns.Supplies:Drop(order) end
  ns.Changed()
end

-- You are writing with them by hand: only a clear order is the shop's business.
-- A word about bots, or about a portal addon, is talk.
local function chatting(msg, customer)
  if customer or ns.Supplies:Find(msg.key) or not ns.Talk.ByHand(msg.key) then return false end
  if string.find(string.lower(msg.text), "add%-?%s?on") or Rivals.IsComplaint(msg.text) then return true end
  local parsed = ns.Parser.Parse(msg.text)
  return not (parsed.dest or parsed.supply or parsed.invite or parsed.buyStrong)
end

-- True when the line is dealt with and nobody else should answer it.
function Rivals:Heard(msg, where)
  local customer = ns.Customers:Find(msg.key)
  if customer and ns.Customers:HasPaid(customer) then return false end
  if chatting(msg, customer) then
    ns.Log.Add(where, msg.sender, msg.text, L["you are talking with them yourself"])
    return true
  end
  if Rivals.IsComplaint(msg.text) then
    if not Rivals.Muted(msg.key) then
      ns.Messages:Reply({ name = msg.sender, key = msg.key, paid = 0 }, "addonSorry", MUTE_TIME)
      mutedAt[msg.key] = GetTime()
    end
    -- "Your addon is buggy, I need some water": sorry, and the order still counts.
    local parsed = ns.Parser.Parse(msg.text)
    if (parsed.supply or parsed.dest) and hits(string.lower(msg.text), LEAVE_ME) == 0 then
      mutedAt[msg.key] = nil
      ns.Log.Add(where, msg.sender, msg.text, L["complains about the addon and orders"])
      return false
    end
    ns.Log.Add(where, msg.sender, msg.text, L["complains about the addon: one sorry, then quiet"])
    forget(msg.key, L["complains about the addon, dropped"])
    return true
  end
  if not friendly(msg.key) and Rivals.IsAd(msg.text) then
    ns.Sellers.Seen(msg)
    ns.Log.Add(where, msg.sender, msg.text, string.format(L["ignored: %s"], L["seller ad"]))
    forget(msg.key, L["sells portals too, dropped"])
    return true
  end
  if Rivals.Muted(msg.key) then
    local parsed = ns.Parser.Parse(msg.text)
    if parsed.dest or parsed.portal or parsed.supply or parsed.invite then
      mutedAt[msg.key] = nil
      return false
    end
    ns.Log.Add(where, msg.sender, msg.text, L["quiet: complained about the addon"])
    return true
  end
  return false
end
