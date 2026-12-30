local _, ns = ...

local Trace = ns.addon:NewModule("Trace", "AceEvent-3.0")
ns.Trace = Trace

-- A second-by-second record of everything the shop did and saw, kept in the
-- saved variables (written on /reload or logout) so it can be read afterwards.

local CLOCK = "%H:%M:%S"

local function lines()
  local global = ns.db and ns.db.global
  if not global then return nil end
  global.trace = global.trace or {}
  return global.trace
end

local function text(value)
  if value == nil then return "nil" end
  if ns.IsSecret(value) then return "<secret>" end
  if type(value) == "table" then return "<table>" end
  return tostring(value)
end

function Trace.Add(kind, ...)
  if ns.db and ns.db.profile.trace == false then return end
  local list = lines()
  if not list then return end
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = text((select(i, ...))) end
  list[#list + 1] = date(CLOCK) .. string.format(".%03d", math.floor((GetTime() % 1) * 1000)) .. " " .. kind .. " "
    .. table.concat(parts, " | ")
end

local function add(...)
  pcall(Trace.Add, ...)
end

local function wrap(name, kind)
  local original = ns[name]
  if type(original) ~= "function" then return end
  ns[name] = function(...)
    local results = { original(...) }
    add(kind, ...)
    return unpack(results)
  end
end

local function groupLine()
  local raid = IsInRaid() and "raid" or IsInGroup() and "party" or "solo"
  local count = IsInGroup() and GetNumGroupMembers() or 1
  return raid, count, ns.IsLeader() and "leader" or "not-leader"
end

function Trace:OnEnable()
  C_Timer.After(10, function()
    local ok, problem = pcall(ns.Logs.Prune, time())
    if not ok then add("PRUNE-ERROR", problem) end
    pcall(ns.Logs.Look)
  end)
  wrap("Invite", "INVITE")
  wrap("Uninvite", "KICK")
  wrap("MakeRaid", "MAKE-RAID")
  wrap("MakeParty", "MAKE-PARTY")
  wrap("SendChannel", "AD-CHANNEL")
  wrap("Yell", "AD-YELL")
  wrap("PutInTrade", "TRADE-PUT")
  wrap("PutPartInTrade", "TRADE-PUT-PART")
  wrap("TakeFromTrade", "TRADE-TAKE")
  wrap("DeclineInvite", "DECLINE-INVITE")
  local send = ns.SendWhisper
  ns.SendWhisper = function(message, to)
    local ok = send(message, to)
    add("WHISPER-OUT", to, message, ok and "sent" or "failed")
    return ok
  end
  local notify = ns.Notify
  ns.Notify = function(message, ...)
    add("NOTICE", message)
    return notify(message, ...)
  end
  local log = ns.Log.Add
  ns.Log.Add = function(where, sender, message, result)
    add("LOG", where, sender, message, result)
    return log(where, sender, message, result)
  end
  local setStatus = ns.Customers.SetStatus
  ns.Customers.SetStatus = function(self, customer, status)
    if customer and customer.status ~= status then add("STATUS", customer.name, customer.status, "->", status) end
    return setStatus(self, customer, status)
  end
  local open = ns.Session.SetOpen
  ns.Session.SetOpen = function(self, wanted)
    add("SHOP", wanted and "open" or "close")
    return open(self, wanted)
  end

  self:RegisterEvent("GROUP_ROSTER_UPDATE", function() add("GROUP", groupLine()) end)
  self:RegisterEvent("PARTY_INVITE_REQUEST", function(_, sender) add("INVITED-BY", sender) end)
  pcall(self.RegisterEvent, self, "GROUP_INVITE_CONFIRMATION", function() add("JOIN-REQUEST-EVENT") end)
  self:RegisterEvent("CHAT_MSG_SYSTEM", function(_, message) add("SYSTEM", message) end)
  self:RegisterEvent("UI_ERROR_MESSAGE", function(_, ...) add("UI-ERROR", ...) end)
  self:RegisterEvent("CHAT_MSG_WHISPER", function(_, message, sender) add("WHISPER-IN", sender, message) end)
  self:RegisterEvent("CHAT_MSG_PARTY", function(_, message, sender) add("PARTY", sender, message) end)
  self:RegisterEvent("CHAT_MSG_PARTY_LEADER", function(_, message, sender) add("PARTY", sender, message) end)
  self:RegisterEvent("CHAT_MSG_RAID", function(_, message, sender) add("RAID", sender, message) end)
  self:RegisterEvent("TRADE_SHOW", function() add("TRADE-SHOW", ns.UnitFullName("NPC")) end)
  self:RegisterEvent("TRADE_CLOSED", function() add("TRADE-CLOSED") end)
  self:RegisterEvent("TRADE_REQUEST_CANCEL", function() add("TRADE-CANCEL") end)
  self:RegisterEvent("TRADE_MONEY_CHANGED", function() add("TRADE-MONEY", ns.TradeMoney()) end)
  self:RegisterEvent("TRADE_ACCEPT_UPDATE", function(_, mine, theirs) add("TRADE-ACCEPT", "me", mine, "them", theirs) end)
  self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spell)
    if unit == "player" then add("CAST", spell, ns.SpellName(spell)) end
  end)
  self:RegisterEvent("ZONE_CHANGED_NEW_AREA", function() add("ZONE", ns.Zone and ns.Zone()) end)
  add("START", "reload", date("%Y-%m-%d"), groupLine())
end
