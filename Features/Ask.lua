local _, ns = ...

local L = ns.L
local Ask = {}
ns.Ask = Ask

-- You decided something yourself in a trade, or the shop thinks something is
-- off: nothing goes out then. The whisper waits here for your yes or no.

local function list()
  local global = ns.db.global
  global.asks = global.asks or {}
  return global.asks
end

function Ask.Add(name, text)
  if not name or not text or text == "" then return end
  local asks = list()
  for _, ask in ipairs(asks) do
    if ask.name == name and ask.text == text then return end
  end
  asks[#asks + 1] = { name = name, text = text, at = time() }
  ns.Log.Add("ask", name, "", L["waits for your yes or no"])
  ns.Changed()
end

function Ask.Line(name, template, filled)
  Ask.Add(name, ns.Messages:Line(template, filled or {}, ns.Key(name)))
end

function Ask.Count()
  return #list()
end

function Ask.First()
  return list()[1]
end

function Ask.Answer(yes)
  local ask = table.remove(list(), 1)
  if not ask then return end
  -- Your own click, so it goes out with the shop closed too.
  if yes then ns.SendWhisper(ask.text, ask.name) end
  ns.Log.Add("ask", ask.name, "", yes and L["you sent it"] or L["you said no, not sent"])
  ns.Changed()
end
