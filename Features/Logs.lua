local _, ns = ...

local L = ns.L
local Logs = {}
ns.Logs = Logs

-- What was said and done is kept for two days; older than that goes at login. Blocks,
-- customers and earnings are not logs and stay.

local BIG = 30 * 1024 * 1024
local KEEP_DAYS = 2
local DAY = 86400

local function sizeOf(value, deep)
  local kind = type(value)
  if kind == "string" then return #value + 4 end
  if kind ~= "table" then return 8 end
  if deep > 8 then return 0 end
  local total = 4
  for key, inner in pairs(value) do total = total + sizeOf(key, deep) + 6 + sizeOf(inner, deep + 1) end
  return total
end

local PARTS = { "trace", "log", "deckLog", "talk", "talkOld" }

function Logs.Bytes()
  local total = 0
  for _, part in ipairs(PARTS) do total = total + sizeOf(ns.db.global[part] or {}, 0) end
  return total
end

function Logs.Text(bytes)
  bytes = bytes or Logs.Bytes()
  return string.format("%.1f MB", bytes / 1024 / 1024)
end

-- A list of lines of which only some carry a day: everything before the first
-- marked line of a kept day goes. No such line: nothing is known, nothing goes.
local function cutLines(part, pattern, firstDay)
  local list = ns.db.global[part]
  if type(list) ~= "table" then return end
  for i, line in ipairs(list) do
    local day = type(line) == "string" and string.match(line, pattern)
    if day and day >= firstDay then
      if i == 1 then return end
      local kept = {}
      for k = i, #list do kept[#kept + 1] = list[k] end
      ns.db.global[part] = kept
      return
    end
  end
end

local function cutTalks(part, cutoff)
  local talks = ns.db.global[part]
  if type(talks) ~= "table" then return end
  for key, talk in pairs(talks) do
    if not talk.pinned then
      local kept = {}
      for _, line in ipairs(talk.lines or {}) do
        if (line.t or 0) >= cutoff then kept[#kept + 1] = line end
      end
      if #kept > 0 then talk.lines = kept else talks[key] = nil end
    end
  end
end

local function cutLog(cutoff)
  local kept = {}
  for _, entry in ipairs(ns.db.global.log or {}) do
    if (entry.stamp or 0) >= cutoff then kept[#kept + 1] = entry end
  end
  ns.db.global.log = kept
end

-- Once at login. A conversation you pinned yourself stays whole.
function Logs.Prune(now)
  local cutoff = now - KEEP_DAYS * DAY
  local firstDay = date("%Y-%m-%d", cutoff)
  cutLines("trace", "START reload | (%d%d%d%d%-%d%d%-%d%d)", firstDay)
  cutLines("deckLog", "^DAY (%d%d%d%d%-%d%d%-%d%d)$", firstDay)
  cutLog(cutoff)
  cutTalks("talk", cutoff)
  cutTalks("talkOld", cutoff)
  -- The trade notes carry no day of their own: mark where today starts.
  local deck, today = ns.db.global.deckLog, "DAY " .. date("%Y-%m-%d", now)
  if type(deck) == "table" and #deck > 0 then
    local marked = false
    for i = #deck, 1, -1 do
      if string.find(deck[i], "^DAY ") then marked = deck[i] == today break end
    end
    if not marked then deck[#deck + 1] = today end
  end
  if ns.Talk.onChange then ns.Talk.onChange() end
end

-- All of it at once, by your click. Customers, sales and blocks stay.
function Logs.Clear()
  for _, part in ipairs(PARTS) do ns.db.global[part] = {} end
  if ns.Talk.onChange then ns.Talk.onChange() end
  ns.Changed()
end

-- Told once each time it has grown past the mark; nothing is deleted.
function Logs.Look()
  local bytes = Logs.Bytes()
  if bytes < BIG then
    ns.db.global.logsTold = nil
  elseif not ns.db.global.logsTold then
    ns.db.global.logsTold = true
    ns.Print(string.format(L["Your Taxi Portal logs are %s. Loading may get slower. You can clear them in Options."],
      Logs.Text(bytes)))
  end
end
