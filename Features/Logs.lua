local _, ns = ...

local L = ns.L
local Logs = {}
ns.Logs = Logs

-- Everything that was said and done is kept until you clear it yourself.

local BIG = 30 * 1024 * 1024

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

-- Your click only, never by itself. Customers, sales and blocks stay.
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
    ns.Print(string.format(L["Your Taxi Portal logs are %s. Loading may get slower. You can clear them in Options, nothing is deleted by itself."],
      Logs.Text(bytes)))
  end
end
