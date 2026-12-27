local _, ns = ...

local L = ns.L

-- A name copied inside the shop, to paste in a field of the shop. The game lets
-- no addon write to the system's clipboard, so on a keyboard the copied name is
-- also there to take with Ctrl+C from the search field.
local Clip = {}
ns.Clip = Clip

local copied
local listeners = {}

function Clip.Copy(text)
  copied = text
  ns.Notify(string.format(L["Copied: %s"], text), "info")
  for _, listener in ipairs(listeners) do listener(text) end
end

function Clip.Text()
  return copied
end

function Clip.OnCopy(listener)
  listeners[#listeners + 1] = listener
end
