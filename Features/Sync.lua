local _, ns = ...

local L = ns.L
local Version = ns.Version

local Sync = ns.addon:NewModule("Sync", "AceEvent-3.0", "AceTimer-3.0", "AceComm-3.0", "AceSerializer-3.0")
ns.Sync = Sync

local PREFIX = "PortalShopV2"
local PROTOCOL = 1
local SESSION = string.format("%08x", math.random(0, 0x7fffffff))
local PEER_TTL = 600
local HEARTBEAT = 300
local HELLO_GAP = 10
local JOIN_DELAY = 2
local SETTLE_DELAY = 15
local CHANNELS_WAIT = 5
local CHANNELS_MAX = 90
local RANK_MOD = 2147483647
local REPORT_LIMIT = 5
local REPORT_WINDOW = 60
local CHANNEL_NAME_ARG = 4
local CHANNEL_BASE_ARG = 9
local GONE_WAIT = 30
local JOIN_NOTICES = { YOU_JOINED = true, YOU_CHANGED = true }
local ROUTINE_NOTICES = { YOU_JOINED = true, YOU_CHANGED = true, YOU_LEFT = true }
local HIDDEN_EVENTS = {
  "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER",
  "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE",
}

local peers = {}
local answered = {}
local wanted = false
local channelsWaited, joinTimer = 0, nil
local greeted = false
local helloAt = -HELLO_GAP
local helloCity
local announced = false
local reportCounts = {}
local whispered = {}
local goneAt = {}

local function city()
  return ns.Portals:Here()
end

function Sync:Owns(channel)
  if type(channel) ~= "string" then return false end
  local name = string.gsub(string.lower(channel), "^%d+%.%s*", "")
  return name == string.lower(ns.SYNC_CHANNEL)
end

function Sync:FromOwnChannel(...)
  return self:Owns(ns.Text((select(CHANNEL_BASE_ARG, ...)))) or self:Owns(ns.Text((select(CHANNEL_NAME_ARG, ...))))
end

local function sentPart(key)
  whispered[key] = GetTime()
end

local function send(distribution, target, priority, kind, ...)
  if ns.AddonMessagesHeld() then return false end
  local text = Sync:Serialize(kind, PROTOCOL, SESSION, ...)
  if distribution == "WHISPER" then
    local key = ns.Key(target)
    sentPart(key)
    Sync:SendCommMessage(PREFIX, text, distribution, target, priority, sentPart, key)
  else
    Sync:SendCommMessage(PREFIX, text, distribution, target, priority)
  end
  return true
end

local function notFound(message)
  message = ns.Text(message)
  local pattern = ns.SystemPattern("ERR_CHAT_PLAYER_NOT_FOUND_S")
  local name = message and pattern and string.match(message, pattern)
  if not name then return nil end
  local key = ns.Key(name)
  local at = whispered[key]
  if at and GetTime() - at <= GONE_WAIT then return key, name end
  return nil
end

local function channelId()
  return wanted and ns.ChannelId(ns.SYNC_CHANNEL) or nil
end

Sync.Send = send
Sync.ChannelId = channelId
Sync.PEER_TTL = PEER_TTL

local function hello(distribution, target, open, priority)
  local faction, layer, network = ns.Faction(), ns.Layer.Current(), ns.Reports.On()
  send(distribution, target, priority or "NORMAL", "hello", ns.AddonVersion(), city(), open == true, faction, layer,
    network)
end

local function helloChannel()
  local id = channelId()
  if not id then return end
  local open = ns.Session:IsOpen()
  greeted, helloAt, helloCity = true, GetTime(), city()
  hello("CHANNEL", id, open, open and "NORMAL" or "ALERT")
end

local function sweep()
  local now = GetTime()
  for key, at in pairs(whispered) do
    if now - at > GONE_WAIT then whispered[key] = nil end
  end
  for key, at in pairs(goneAt) do
    if now - at > GONE_WAIT then goneAt[key] = nil end
  end
  for key, peer in pairs(peers) do
    if now - peer.at > PEER_TTL then peers[key] = nil end
  end
end

local function beat()
  sweep()
  helloChannel()
end

local function othersIn()
  local list = { GetChannelList() }
  for i = 2, #list, 3 do
    local name = ns.Text(list[i])
    if name and not Sync:Owns(name) then return true end
  end
  return false
end

local function join()
  if wanted or joinTimer then return end
  local early = not ns.ChannelId(ns.SYNC_CHANNEL) and not othersIn()
  if early and channelsWaited < CHANNELS_MAX then
    channelsWaited = channelsWaited + CHANNELS_WAIT
    joinTimer = Sync:ScheduleTimer(function()
      joinTimer = nil
      join()
    end, CHANNELS_WAIT)
    return
  end
  wanted = true
  if not channelId() and not ns.JoinHiddenChannel(ns.SYNC_CHANNEL) then
    wanted = false
    return
  end
  Sync:ScheduleTimer(helloChannel, JOIN_DELAY)
  Sync:ScheduleRepeatingTimer(beat, HEARTBEAT)
  ns.Relay:Start()
end

function Sync:Apply()
  join()
end

function Sync:OnOpenChanged()
  self:Apply()
  if greeted then helloChannel() end
end

local function noteVersion(theirs)
  local mine = ns.AddonVersion()
  if announced or not Version.Newer(theirs, mine) then return end
  announced = true
  local text = L["PortalShop %s is out, you have %s. Get it from CurseForge."]
  ns.Print(string.format(text, Version.Label(theirs), Version.Label(mine)))
end

local function sameSide(peer)
  return peer.faction == nil or peer.faction == ns.Faction()
end

local function openHere(peer, where)
  return peer ~= nil and peer.open and where ~= nil and peer.city == where and sameSide(peer)
end

local function answerGreeting(sender, key, version)
  if answered[key] or not Version.Newer(ns.AddonVersion(), version) then return end
  answered[key] = true
  hello("WHISPER", sender, ns.Session:IsOpen())
end

local function onHello(sender, key, distribution, version, where, open, faction, layer, network)
  noteVersion(version)
  ns.Trust.Heard(key, sender, faction, layer, network)
  if distribution ~= "CHANNEL" then
    answerGreeting(sender, key, version)
    return
  end
  if type(where) ~= "string" then where = nil end
  if open == true and where then ns.Trust.SawShop(key, sender) end
  local fresh = open == true and where == city() and not openHere(peers[key], where)
  peers[key] = {
    name = sender, city = where, open = open == true, at = GetTime(), faction = ns.Trust.Faction(key),
    layer = ns.Trust.Layer(key), version = version, network = network ~= false,
  }
  if fresh and GetTime() - helloAt > HELLO_GAP then helloChannel() end
end

local function reportsAllowed(key)
  local now = GetTime()
  local count = reportCounts[key]
  if not count or now - count.since > REPORT_WINDOW then
    count = { since = now, messages = 0 }
    reportCounts[key] = count
  end
  count.messages = count.messages + 1
  return count.messages <= REPORT_LIMIT
end

local function onReports(sender, key, kind, list, distribution)
  if not reportsAllowed(key) then return end
  if kind == "reports" then
    ns.Reports:Receive(key, sender, list, distribution == "WHISPER")
  else
    ns.Reports:Withdraw(key, list, sender)
  end
end

function Sync:OnCommReceived(_, text, distribution, sender)
  sender = ns.Text(sender)
  if not sender or type(text) ~= "string" then return end
  local ok, kind, protocol, session, a, b, c, d, e, f = self:Deserialize(text)
  if not ok or type(protocol) ~= "number" or type(session) ~= "string" or session == SESSION then return end
  if distribution == "CHANNEL" and not wanted then return end
  local key = ns.Key(sender)
  if key == ns.playerKey then return end
  goneAt[key] = nil
  ns.Trust.Back(key)
  if distribution == "GUILD" then ns.Trust.SawGuild(key, sender) end
  if kind == "hello" then
    onHello(sender, key, distribution, a, b, c, d, e, f)
  elseif not ns.Reports.On() then
    return
  elseif kind == "reports" or kind == "unreport" then
    onReports(sender, key, kind, a, distribution)
  elseif kind == "want" and distribution == "WHISPER" then
    ns.Relay:OnWant(sender, key, a, b, c, d)
  elseif kind == "want" and distribution == "CHANNEL" then
    ns.Relay:OnChannelWant(sender, key, a)
  elseif kind == "relay" and distribution == "WHISPER" then
    ns.Relay:OnRelay(sender, key, a, b, c, d)
  elseif kind == "relay" and distribution == "CHANNEL" then
    ns.Relay:OnChannelRelay(sender, key, a, b, c, d)
  end
end

local function broadcast(kind, list)
  local sent, id = false, channelId()
  if id and send("CHANNEL", id, "BULK", kind, list) then sent = true end
  if ns.InGuild() and send("GUILD", nil, "BULK", kind, list) then sent = true end
  return sent
end

function Sync:SendReports(list)
  return broadcast("reports", list)
end

function Sync:WithdrawReports(keys)
  return broadcast("unreport", keys)
end

function Sync:PeersHere()
  local here = city()
  if not here or not wanted then return 0 end
  local now, count = GetTime(), 0
  for _, peer in pairs(peers) do
    if now - peer.at <= PEER_TTL and openHere(peer, here) then count = count + 1 end
  end
  return count
end

local function rank(salt, mageKey)
  local text, hash = salt .. "\n" .. mageKey, 5381
  for i = 1, #text do hash = (hash * 33 + string.byte(text, i)) % RANK_MOD end
  return hash
end

Sync.Rank = rank
Sync.SameSide = sameSide

function Sync.Peers()
  return peers
end

function Sync:OnPortalsChanged()
  if greeted and city() ~= helloCity then helloChannel() end
end

function Sync:NetworkChanged()
  if greeted then helloChannel() end
  if ns.InGuild() then hello("GUILD", nil, ns.Session:IsOpen()) end
  if not ns.Reports.On() then return end
  ns.Group:EnforceReports()
  ns.Relay:AskSoon()
end

function Sync:OnLayerChanged()
  if greeted then helloChannel() end
  ns.Relay:AskSoon()
end

function Sync:CHAT_MSG_CHANNEL_NOTICE(_, ...)
  if wanted and JOIN_NOTICES[(...)] and self:FromOwnChannel(...) then ns.HideChannel(ns.SYNC_CHANNEL) end
end

function Sync:Settle()
  self:Apply()
  if ns.InGuild() then hello("GUILD", nil, ns.Session:IsOpen()) end
end

function Sync:CHAT_MSG_SYSTEM(_, message)
  local key, name = notFound(message)
  if not key or goneAt[key] then return end
  goneAt[key] = GetTime()
  peers[key] = nil
  ns.Relay:Gone(key)
  ns.Trust.Gone(key, name)
end

local function hideOwnChannel(_, event, ...)
  if event == "CHAT_MSG_CHANNEL_NOTICE" and not ROUTINE_NOTICES[(...)] then return false end
  return Sync:FromOwnChannel(...)
end

local function hideNotFound(_, _, message)
  return notFound(message) ~= nil
end

function Sync:OnEnable()
  self:RegisterComm(PREFIX)
  self:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
  self:RegisterEvent("CHAT_MSG_SYSTEM")
  self:RegisterMessage(ns.OPEN_CHANGED, "OnOpenChanged")
  self:RegisterMessage(ns.PORTALS_CHANGED, "OnPortalsChanged")
  self:RegisterMessage(ns.LAYER_CHANGED, "OnLayerChanged")
  for _, event in ipairs(HIDDEN_EVENTS) do ns.AddChatFilter(event, hideOwnChannel) end
  ns.AddChatFilter("CHAT_MSG_SYSTEM", hideNotFound)
  self:ScheduleTimer("Settle", SETTLE_DELAY)
end
