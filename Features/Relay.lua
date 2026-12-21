local _, ns = ...

local Version = ns.Version

local Relay = ns.addon:NewModule("Relay", "AceTimer-3.0")
ns.Relay = Relay

local NET_VERSION = "4.6.0"
local ANSWER_GAP = 600
local SWEEP_EVERY = 300
local ASK_DELAY = 10
local ASK_GAP = 600
local ASK_TTL = 60
local ANSWER_FIRST = 0.5
local ANSWER_STEP = 2
local CHANNEL_PULL = "*channel"
local EVERYONE = "*"
local BRIDGE_FIRST = 60
local BRIDGE_EVERY = 300
local BRIDGE_TARGETS = 3
local BRIDGE_SPACING = 30
local BRIDGE_GAP = 1800
local BRIDGE_SALT = "bridge:"
local BOOK_SECONDS = 7 * 86400
local HOUR = 3600
local PULL_WAIT = 120
local PASS_LIMIT = 5
local PASS_WINDOW = 60
local GOSSIP_MAX = 10
local GOSSIP_FRESH = 86400
local NAME_MAX = 64
local FUTURE_SLACK = 3600

local pending = {}
local pulledAt = {}
local wantAnswered = {}
local passCounts = {}
local asks = {}
local askedAt = -ASK_GAP
local askAnswered = false
local started = false

local function atLeast(version, floor)
  if type(version) ~= "string" then return false end
  local parsed = Version.Parse(version)
  return parsed == nil or parsed >= Version.Parse(floor)
end

local function networked(peer, now)
  return now - peer.at <= ns.Sync.PEER_TTL and ns.Sync.SameSide(peer) and atLeast(peer.version, NET_VERSION)
    and peer.network ~= false
end

local function askChannel()
  local id, now = ns.Sync.ChannelId(), GetTime()
  if not id or not ns.Reports.On() or now - askedAt < ASK_GAP then return end
  if ns.Sync.Send("CHANNEL", id, "NORMAL", "want", ns.db.global.pulled[CHANNEL_PULL] or 0) then
    askedAt, askAnswered = now, false
  end
end

local function answerDelay(askerKey)
  local Sync, now = ns.Sync, GetTime()
  local mine, ahead = Sync.Rank(askerKey, ns.playerKey or ""), 0
  for key, peer in pairs(Sync.Peers()) do
    if key ~= askerKey and networked(peer, now) and Sync.Rank(askerKey, key) < mine then ahead = ahead + 1 end
  end
  return ANSWER_FIRST + ahead * ANSWER_STEP
end

local function answerAsk(askerKey)
  local ask, id = asks[askerKey], ns.Sync.ChannelId()
  if not ask or ask.answered or not id or not ns.Reports.On() then return end
  ask.answered = true
  wantAnswered[askerKey] = GetTime()
  local items, tombs, upto = ns.Reports.Relay(ask.since)
  ns.Sync.Send("CHANNEL", id, "BULK", "relay", upto, items, tombs, ask.name)
end

local function passOn(news, dropped)
  local id = ns.Sync.ChannelId()
  if not id or (#news == 0 and #dropped == 0) then return end
  ns.Sync.Send("CHANNEL", id, "BULK", "relay", time(), news, dropped, EVERYONE)
end

local function passAllowed(key)
  local now = GetTime()
  local count = passCounts[key]
  if not count or now - count.since > PASS_WINDOW then
    count = { since = now, messages = 0 }
    passCounts[key] = count
  end
  count.messages = count.messages + 1
  return count.messages <= PASS_LIMIT
end

local function isBridge(now)
  local Sync = ns.Sync
  local salt = BRIDGE_SALT .. math.floor(time() / HOUR)
  local mine = Sync.Rank(salt, ns.playerKey or "")
  for key, peer in pairs(Sync.Peers()) do
    if networked(peer, now) and Sync.Rank(salt, key) < mine then return false end
  end
  return true
end

local function rested(key, now)
  return not pending[key] and (not pulledAt[key] or now - pulledAt[key] >= BRIDGE_GAP)
end

local function reachable(key, mage, now, side, peers)
  if key == ns.playerKey or not side or mage.faction ~= side or type(mage.name) ~= "string" or mage.off then
    return false
  end
  if type(mage.heard) ~= "number" or time() - mage.heard > BOOK_SECONDS then return false end
  local peer = peers[key]
  if peer and now - peer.at <= ns.Sync.PEER_TTL then return false end
  return rested(key, now) and not ns.Trust.Banned(key) and not ns.Trust.Away(key)
end

local function targets(now)
  local side, here, peers, best = ns.Faction(), ns.Layer.Current(), ns.Sync.Peers(), {}
  for key, mage in pairs(ns.Trust.Book()) do
    if reachable(key, mage, now, side, peers) and (not here or mage.layer ~= here) then
      local group = mage.layer or key
      local old = best[group]
      if not old or mage.heard > old.heard then
        best[group] = { key = key, name = mage.name, heard = mage.heard, trusted = ns.Trust.Trusted(key) }
      end
    end
  end
  local list = {}
  for _, target in pairs(best) do list[#list + 1] = target end
  table.sort(list, function(a, b)
    if a.trusted ~= b.trusted then return a.trusted end
    if a.heard ~= b.heard then return a.heard > b.heard end
    return a.key < b.key
  end)
  return list
end

local function sample(exceptKey)
  local side, list = ns.Faction(), {}
  if not side then return list end
  for key, mage in pairs(ns.Trust.Book()) do
    local fresh = type(mage.heard) == "number" and time() - mage.heard <= GOSSIP_FRESH
    if key ~= exceptKey and fresh and mage.faction == side and type(mage.name) == "string" and not mage.off
      and not ns.Trust.Banned(key) and not ns.Trust.Away(key) then
      list[#list + 1] = { name = mage.name, faction = mage.faction, layer = mage.layer, at = mage.heard }
    end
  end
  table.sort(list, function(a, b) return a.at > b.at end)
  for i = #list, GOSSIP_MAX + 1, -1 do list[i] = nil end
  return list
end

local function learn(list)
  local side = ns.Faction()
  if type(list) ~= "table" or not side then return end
  local now = time()
  for i = 1, math.min(#list, GOSSIP_MAX) do
    local item = list[i]
    local name = type(item) == "table" and item.name
    local named = type(name) == "string" and #name > 0 and #name <= NAME_MAX and not string.find(name, "|", 1, true)
    local at = named and item.at
    local dated = type(at) == "number" and at <= now + FUTURE_SLACK and now - at <= BOOK_SECONDS
    if dated and item.faction == side then ns.Trust.Told(ns.Key(name), name, item.faction, item.layer, at) end
  end
end

local function pull(key, name)
  if not ns.Reports.On() then return end
  local now = GetTime()
  local since = ns.db.global.pulled[key] or 0
  if ns.Sync.Send("WHISPER", name, "NORMAL", "want", since, ns.Faction(), ns.Layer.Current(), sample(key)) then
    pending[key], pulledAt[key] = now, now
  end
end

local function bridgeRound()
  local now = GetTime()
  if not ns.Sync.ChannelId() or not ns.Reports.On() or not isBridge(now) then return end
  local list = targets(now)
  for i = 1, math.min(#list, BRIDGE_TARGETS) do
    local target = list[i]
    pulledAt[target.key] = now
    Relay:ScheduleTimer(function() pull(target.key, target.name) end, (i - 1) * BRIDGE_SPACING)
  end
end

local function sweep()
  local now = GetTime()
  for key, at in pairs(wantAnswered) do
    if now - at > ANSWER_GAP then wantAnswered[key] = nil end
  end
  for key, ask in pairs(asks) do
    if now - ask.at > ASK_TTL then asks[key] = nil end
  end
  for key, at in pairs(pending) do
    if now - at > PULL_WAIT then pending[key] = nil end
  end
  for key, at in pairs(pulledAt) do
    if now - at > BRIDGE_GAP then pulledAt[key] = nil end
  end
  for key, count in pairs(passCounts) do
    if now - count.since > PASS_WINDOW then passCounts[key] = nil end
  end
end

function Relay:AskSoon()
  if GetTime() - askedAt < ASK_TTL then return end
  askedAt = -ASK_GAP
  self:ScheduleTimer(askChannel, ASK_DELAY)
end

function Relay:Start()
  if started then return end
  started = true
  self:ScheduleRepeatingTimer(sweep, SWEEP_EVERY)
  self:ScheduleTimer(bridgeRound, BRIDGE_FIRST)
  self:ScheduleRepeatingTimer(bridgeRound, BRIDGE_EVERY)
  self:AskSoon()
end

function Relay:OnChannelWant(sender, key, since)
  local now = GetTime()
  local old = asks[key]
  if old and now - old.at < ASK_TTL then return end
  local ask = { at = now, since = type(since) == "number" and since or 0, name = sender }
  asks[key] = ask
  if wantAnswered[key] and now - wantAnswered[key] < ANSWER_GAP then
    ask.answered = true
    return
  end
  self:ScheduleTimer(answerAsk, answerDelay(key), key)
end

local function passed(sender, key, items, tombs)
  local peer = ns.Sync.Peers()[key]
  if not peer or not ns.Sync.SameSide(peer) or not passAllowed(key) then return end
  ns.Reports:ReceiveRelay(key, sender, items, tombs)
end

function Relay:OnChannelRelay(sender, key, upto, items, tombs, forName)
  if forName == EVERYONE then return passed(sender, key, items, tombs) end
  local forKey = type(forName) == "string" and ns.Key(forName) or nil
  local now = GetTime()
  if forKey and forKey == ns.playerKey then
    if now - askedAt > ASK_TTL then return end
    ns.Reports:ReceiveRelay(key, sender, items, tombs)
    if not askAnswered and type(upto) == "number" then ns.db.global.pulled[CHANNEL_PULL] = upto end
    askAnswered = true
    return
  end
  local ask = forKey and asks[forKey]
  if not ask or now - ask.at > ASK_TTL then return end
  ask.answered = true
  ns.Reports:ReceiveRelay(key, sender, items, tombs)
end

function Relay:Gone(key)
  pending[key] = nil
end

function Relay:OnWant(sender, key, since, faction, layer, told)
  local now = GetTime()
  if faction ~= nil then ns.Trust.Heard(key, sender, faction, layer) end
  if wantAnswered[key] and now - wantAnswered[key] < ANSWER_GAP then return end
  wantAnswered[key] = now
  learn(told)
  local items, tombs, upto = ns.Reports.Relay(since)
  ns.Sync.Send("WHISPER", sender, "BULK", "relay", upto, items, tombs, sample(key))
  local side = ns.Faction()
  if side and ns.Trust.Faction(key) == side and rested(key, now) and not ns.Trust.Banned(key) then pull(key, sender) end
end

function Relay:OnRelay(sender, key, upto, items, tombs, told)
  if not pending[key] then return end
  pending[key] = nil
  learn(told)
  local _, news, dropped = ns.Reports:ReceiveRelay(key, sender, items, tombs)
  if type(upto) == "number" then ns.db.global.pulled[key] = upto end
  passOn(news, dropped)
end
