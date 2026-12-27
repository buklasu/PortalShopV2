local _, ns = ...

local L = ns.L
local Talk = ns.addon:NewModule("Talk", "AceEvent-3.0")
ns.Talk = Talk

-- Every conversation with a customer, one per player: what they said (whisper,
-- party, say, the chat line that started it), what the addon sent, what you
-- sent, and what happened (joined, paid, portal open). Kept across reloads.

local ECHO_SECONDS = 10
local CLOCK = "%H:%M"
local QUIET_WHERE = { whisper = true, debug = true }

local echoes = {}
local manual = false
local lastSent = {}
local DOUBLE_SECONDS = 3

-- Name with or without the realm: the server's echo may carry it.
local function echoId(name, text)
  local key = string.lower(ns.Key(name or ""))
  return ((string.match(key, "^([^%-]+)")) or key) .. "\n" .. (text or "")
end

-- What you sent, coming back from the server. Swear words come back as "!@#$",
-- as long as they were: still the same message.
local function echoOf(to, text)
  local echo = echoes[echoId(to, text)]
  if echo then return echo end
  local head = echoId(to, "")
  for id, one in pairs(echoes) do
    if #id == #head + #text and string.sub(id, 1, #head) == head then
      local same, masked = true, false
      for i = 1, #text do
        local a, b = string.sub(text, i, i), string.sub(id, #head + i, #head + i)
        if a ~= b then
          masked = true
          if not string.find(a, "[!@#%$%%%^&%*]") then
            same = false
            break
          end
        end
      end
      if same and masked then return one end
    end
  end
  return nil
end

local function store()
  local global = ns.db.global
  global.talk = global.talk or {}
  return global.talk
end

function Talk.Get(key)
  return key and store()[key] or nil
end

function Talk.Has(key)
  return Talk.Get(key) ~= nil
end

function Talk.All()
  local list = {}
  for _, talk in pairs(store()) do list[#list + 1] = talk end
  table.sort(list, function(a, b)
    if (a.pinned == true) ~= (b.pinned == true) then return a.pinned == true end
    return (a.last or 0) > (b.last or 0)
  end)
  return list
end

local function open(name)
  local key = ns.Key(name)
  local talks = store()
  local talk = talks[key]
  if not talk then
    talk = { key = key, name = name, lines = {}, unread = 0, last = time() }
    talks[key] = talk
  end
  return talk
end

local function changed()
  if Talk.onChange then Talk.onChange() end
end

-- What a conversation was about, kept after the deal is over: portal, food
-- and water, or both. Older talks are read once for it.
local WATER_WORDS = { "water", "food", "stack", "mana", "drink", "bread", "conjured", "вод", "еда", "еды" }
local PORTAL_WORDS = { "portal", "port", "invited ", "joined", "took the portal", "undercity", "orgrimmar",
  "thunder", "stormwind", "ironforge", "darnassus", "uc", "org", "tb", "порт" }

local function mentions(text, words)
  text = " " .. string.lower(text or "") .. " "
  for _, word in ipairs(words) do
    if #word <= 3 then
      if string.find(text, "[^%a]" .. word .. "[^%a]") then return true end
    elseif string.find(text, word, 1, true) then
      return true
    end
  end
  return false
end

local function tagLine(talk, line)
  if mentions(line.text, WATER_WORDS) then talk.water = true end
  if mentions(line.text, PORTAL_WORDS) then talk.portal = true end
end

-- who: "them", "auto", "me" or "event"; via: "whisper", "party", "say", "chat".
function Talk.Add(name, who, text, via)
  if not name or name == "" or not text or text == "" then return end
  local talk = open(name)
  local lines = talk.lines
  local line = { at = date(CLOCK), who = who, text = text, via = via, stamp = GetTime(), t = time() }
  -- The chat line that started it is logged a moment after the answer went
  -- out: it goes in before that answer.
  local at = #lines + 1
  if who == "them" and via == "chat" then
    while at > 1 and lines[at - 1].who ~= "them" and lines[at - 1].stamp
      and line.stamp - lines[at - 1].stamp < 2 do
      at = at - 1
    end
  end
  table.insert(lines, at, line)
  if talk.tagged then tagLine(talk, line) end
  if ns.Customers:Find(talk.key) then talk.portal = true end
  if ns.Supplies:Find(talk.key) then talk.water = true end
  talk.last = time()
  if who ~= "them" then talk.client = true end
  if who == "them" then
    talk.unread = (talk.unread or 0) + 1
    talk.waiting = true
  elseif who == "auto" or who == "me" then
    talk.waiting = false
  end
  changed()
end

function Talk.Tags(talk)
  if not talk.tagged then
    talk.tagged = true
    for _, line in ipairs(talk.lines) do tagLine(talk, line) end
  end
  if ns.Customers:Find(talk.key) then talk.portal = true end
  if ns.Supplies:Find(talk.key) then talk.water = true end
  return talk.portal == true, talk.water == true
end

function Talk.Read(key)
  local talk = Talk.Get(key)
  if talk and talk.unread ~= 0 then
    talk.unread = 0
    changed()
  end
end

function Talk.Unread()
  local total = 0
  for _, talk in pairs(store()) do total = total + (talk.unread or 0) end
  return total
end

-- Cleared from the list, not gone: all of it stays in the history.

local function archive()
  local global = ns.db.global
  global.talkOld = global.talkOld or {}
  return global.talkOld
end

local function shelve(key)
  local talk = store()[key]
  if not talk then return end
  local old = archive()[key] or { key = key, name = talk.name, lines = {} }
  for _, line in ipairs(talk.lines) do old.lines[#old.lines + 1] = line end
  old.last = talk.last or time()
  archive()[key] = old
  store()[key] = nil
end

function Talk.Forget(key)
  shelve(key)
  changed()
end

function Talk.Clear()
  local keys = {}
  for key in pairs(store()) do keys[#keys + 1] = key end
  for _, key in ipairs(keys) do shelve(key) end
  changed()
end

-- Everyone you ever talked to here, newest first, cleared ones too.
function Talk.Everyone()
  local list, seen = {}, {}
  for _, from in ipairs({ store(), archive() }) do
    for key, talk in pairs(from) do
      if not seen[key] then
        seen[key] = true
        list[#list + 1] = { key = key, name = talk.name, last = talk.last or 0, lines = talk.lines, old = from ~= store() }
      end
    end
  end
  table.sort(list, function(a, b) return a.last > b.last end)
  return list
end

-- Everything known about one player: the cleared part first, then the list's.
function Talk.History(key)
  local lines = {}
  local old, now = archive()[key], Talk.Get(key)
  for _, line in ipairs(old and old.lines or {}) do lines[#lines + 1] = line end
  for _, line in ipairs(now and now.lines or {}) do lines[#lines + 1] = line end
  if #lines > 0 then return lines end
  -- Cleared before it was kept: what the log still has.
  for _, entry in ipairs(ns.Log.Entries()) do
    if entry.from and ns.Key(entry.from) == key then
      local at = string.sub(entry.at or "", 1, 5)
      if entry.where ~= "portal" and entry.text and entry.text ~= "" then
        lines[#lines + 1] = { at = at, t = entry.stamp, who = "them", text = entry.text }
      end
      if entry.result and entry.result ~= "" and not string.find(entry.result, "^ignored") and entry.result ~= "none" then
        lines[#lines + 1] = { at = at, t = entry.stamp, who = "event", text = entry.result }
      end
    end
  end
  return lines
end

function Talk.Pin(key, on)
  local talk = Talk.Get(key)
  if talk then talk.pinned = on or nil changed() end
end

function Talk.MarkUnread(key)
  local talk = Talk.Get(key)
  if talk then talk.unread = math.max(1, talk.unread or 0) talk.keepUnread = true changed() end
end

-- Is this player someone the shop deals with (their whispers can leave the chat)?
function Talk.IsClient(key)
  if ns.Customers:Find(key) or ns.Supplies:Find(key) then return true end
  local talk = Talk.Get(key)
  return talk ~= nil and talk.client == true and time() - (talk.last or 0) < 1800
end

-- A whisper you send from the panel: shown at once, sent once.
function Talk.Send(name, text)
  if not name or not text or ns.Templates.IsBlank(text) then return false end
  local id, now = echoId(name, text), GetTime()
  if lastSent[id] and now - lastSent[id] < DOUBLE_SECONDS then return false end
  lastSent[id] = now
  manual = true
  local ok = pcall(ns.SendWhisper, text, name)
  manual = false
  return ok
end

-- Every whisper the addon sends passes here.
local sendWhisper = ns.SendWhisper
ns.RawWhisper = sendWhisper
function ns.SendWhisper(text, to)
  local who = manual and "me" or "auto"
  if to and text then
    -- Shown and remembered before it goes out, so the server's echo is known.
    pcall(function()
      echoes[echoId(to, text)] = { at = GetTime(), who = who }
      Talk.Add(to, who, text, "whisper")
      local talk = Talk.Get(ns.Key(to))
      if manual and talk then talk.panelAt = time() end
    end)
    if manual and ns.Freeload then pcall(ns.Freeload.TalkedOver, to) end
    if manual and ns.WalkUp and ns.WalkUp.Mine then pcall(ns.WalkUp.Mine, to, text) end
  end
  return sendWhisper(text, to)
end

-- What happened, from the log: joined, paid, portal open, blocked...
local addLog = ns.Log.Add
local function noteLog(where, sender, message, result)
  if not sender or sender == "" or QUIET_WHERE[where] or sender == L["you"] then return end
  local key = ns.Key(sender)
  if where == "chat" then
    if not message or message == "" or string.find(result or "", "^ignored") then return end
    Talk.Add(sender, "them", message, "chat")
  elseif where == "group" and message and message ~= "" and not Talk.Has(key) then
    return
  end
  if not result or result == "" then return end
  if Talk.Has(key) then
    Talk.Add(sender, "event", result)
  elseif archive()[key] then
    local lines = archive()[key].lines
    lines[#lines + 1] = { at = date(CLOCK), who = "event", text = result, t = time() }
    archive()[key].last = time()
  end
end

function ns.Log.Add(where, sender, message, result)
  addLog(where, sender, message, result)
  local ok, problem = pcall(noteLog, where, sender, message, result)
  if not ok and ns.Trace then ns.Trace.Add("PANEL-ERROR", problem) end
end

-- You wrote to them from the panel lately: the talk stays in the panel,
-- shop open or not.
local ACTIVE_SECONDS = 1800

-- Answers go where you last wrote from: the panel or the chat box.
function Talk.Active(key)
  local talk = Talk.Get(key)
  if not talk or not talk.panelAt or time() - talk.panelAt >= ACTIVE_SECONDS then return false end
  return not talk.chatAt or talk.panelAt >= talk.chatAt
end

-- You two are talking right now, written by your own hand.
function Talk.ByHand(key, seconds)
  local talk = Talk.Get(key)
  return talk ~= nil and talk.panelAt ~= nil and time() - talk.panelAt < (seconds or 600)
end

local function incoming(text, sender, via)
  text, sender = ns.Text(text), ns.Text(sender)
  if not text or not sender then return end
  local key = ns.Key(sender)
  if key == ns.playerKey then return end
  if ns.Tavern.Owns(key) then return end
  if Talk.Has(key) and (via == "whisper" or Talk.Active(key)) then
    Talk.Add(sender, "them", text, via)
    return
  end
  if not ns.Session:IsOpen() or not ns.Test.Allows(key) then return end
  if via ~= "whisper" and not Talk.IsClient(key) then return end
  Talk.Add(sender, "them", text, via)
end

function Talk:CHAT_MSG_WHISPER(_, text, sender)
  incoming(text, sender, "whisper")
end

function Talk:OnGroupChat(_, text, sender)
  incoming(text, sender, "party")
end

function Talk:CHAT_MSG_SAY(_, text, sender)
  incoming(text, sender, "say")
end

-- What you typed yourself in the chat box to someone in a conversation.
function Talk:CHAT_MSG_WHISPER_INFORM(_, text, to)
  text, to = ns.Text(text), ns.Text(to)
  if not text or not to or ns.Tavern.Owns(ns.Key(to)) then return end
  local echo = echoOf(to, text)
  if echo and GetTime() - echo.at < ECHO_SECONDS * 6 then return end
  local talk = Talk.Get(ns.Key(to))
  if talk then
    Talk.Add(to, "me", text, "whisper")
    talk.chatAt = time()
  end
  if ns.WalkUp and ns.WalkUp.Mine then pcall(ns.WalkUp.Mine, to, text) end
end

-- The main chat stays clear of the shop's own talk.
local function hideIncoming(_, _, text, sender)
  if ns.db.profile.talkHideChat == false then return false end
  sender = ns.Text(sender)
  if not sender then return false end
  local key = ns.Key(sender)
  if ns.Tavern.Owns(key) then return false end
  local talk = Talk.Get(key)
  if talk and talk.chatAt and (not talk.panelAt or talk.chatAt > talk.panelAt)
    and time() - talk.chatAt < ACTIVE_SECONDS then
    return false
  end
  if Talk.Active(key) then return true end
  return ns.Session:IsOpen() and Talk.IsClient(key)
end

local function hideOutgoing(_, _, text, to)
  if ns.db.profile.talkHideChat == false then return false end
  text, to = ns.Text(text), ns.Text(to)
  if not text or not to then return false end
  local echo = echoOf(to, text)
  return echo ~= nil and GetTime() - echo.at < ECHO_SECONDS * 6
end

function Talk:OnEnable()
  self:RegisterEvent("CHAT_MSG_WHISPER")
  self:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
  self:RegisterEvent("CHAT_MSG_SAY")
  self:RegisterEvent("CHAT_MSG_PARTY", "OnGroupChat")
  self:RegisterEvent("CHAT_MSG_PARTY_LEADER", "OnGroupChat")
  self:RegisterEvent("CHAT_MSG_RAID", "OnGroupChat")
  self:RegisterEvent("CHAT_MSG_RAID_LEADER", "OnGroupChat")
  ns.AddChatFilter("CHAT_MSG_WHISPER", hideIncoming)
  ns.AddChatFilter("CHAT_MSG_WHISPER_INFORM", hideOutgoing)
end
