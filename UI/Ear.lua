local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

-- Hears "My Steam Deck Gets Me" wherever you write. That app tells what it does
-- by keys that type nothing (Ctrl+Shift+F5 to F12). They come to the text box
-- that has the focus, or to that addon's hidden buttons. Whoever wants to know
-- hangs a handler on a box here; a box nobody looks after gets the plate
-- "LISTENING" outside its edge.

local Ear = {}
ns.Ear = Ear

local THEIRS = "WowVoiceCTRLSHIFT"
local KEYS = { "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12" }
local TWICE = 0.12
local LOOKS_EVERY = 0.15

local handlers = {}        -- box -> function(key)
local last = {}
local plate
local onFocus

local function trace(...)
  if ns.Trace then pcall(ns.Trace.Add, "VOICE", ...) end
end

function Ear.Focus()
  local ok, box = pcall(GetCurrentKeyBoardFocus or function() end)
  return ok and type(box) == "table" and box or nil
end

local function hear(box, key, via)
  -- The same key by both ways at once.
  if last.box == box and last.key == key and GetTime() - last.at < TWICE then return end
  last.box, last.key, last.at = box, key, GetTime()
  trace(key, via, box.GetName and box:GetName() or "?")
  handlers[box](key)
end

-- handler gets "F10" listening, "F11" writing it down, "F12" nothing came,
-- "F5" and "F6" the words are in, "F9" a word was said again.
function Ear.Hang(box, handler)
  local new = handlers[box] == nil
  handlers[box] = handler
  if not new then return end
  box:HookScript("OnKeyDown", function(self, key)
    if IsShiftKeyDown() and IsControlKeyDown() and string.find(key, "^F%d+$") then hear(self, key, "box") end
  end)
end

function Ear.Hung(box)
  return handlers[box] ~= nil
end

-- What to do with a box that has the focus and nobody looks after.
function Ear.OnFocus(func)
  onFocus = func
end

-- Their buttons may get new scripts, which drops hooks, so this looks again.
local function followTheirs()
  for _, key in ipairs(KEYS) do
    local button = _G[THEIRS .. key]
    local script = button and button:GetScript("OnClick")
    if button and button.portalShopEar ~= script then
      button.portalShopEar = script
      button:HookScript("OnClick", function()
        local box = Ear.Focus()
        if box and handlers[box] then hear(box, key, "button") end
      end)
      button.portalShopEar = button:GetScript("OnClick")
    end
  end
end

local LOOKS = {
  F10 = { "LISTENING", C.bad },
  F11 = { "WRITING...", C.gold },
}

function Ear.Paint(frame, key)
  local look = LOOKS[key]
  frame.bg:SetColor(look and look[2] or C.surface)
  frame.label:SetText(look and L[look[1]] or string.format(L["HOLD %s"], ns.Voice.Button()))
  UI.Color(frame.label, look and C.ground or C.soft)
  UI.Tint(frame.icon, look and C.ground or C.soft)
  frame.listens = key == "F10"
  if not frame.listens then frame:SetAlpha(1) end
end

function Ear.Plate(parent, small)
  local frame = CreateFrame("Button", nil, parent)
  frame:SetSize(small and 134 or 104, small and 26 or 20)
  frame.bg = UI.Box(frame)
  frame.icon = frame:CreateTexture(nil, "OVERLAY")
  frame.icon:SetTexture(UI.MIC)
  frame.icon:SetSize(small and 18 or 14, small and 18 or 14)
  frame.icon:SetPoint("LEFT", 6, 0)
  frame.label = UI.Title(frame, small and 16 or 12, C.soft)
  frame.label:SetPoint("LEFT", frame.icon, "RIGHT", 5, 0)
  frame:SetScript("OnUpdate", function(self)
    if self.listens then self:SetAlpha(0.72 + 0.28 * math.sin(GetTime() * 7)) end
  end)
  Ear.Paint(frame)
  return frame
end

-- The plate for a field of the game: over its right end, never on the text.
function Ear.Show(box, key)
  if not LOOKS[key] then
    if plate then plate:Hide() end
    return
  end
  if not plate then
    plate = Ear.Plate(UIParent, true)
    plate:SetFrameStrata("TOOLTIP")
    plate:SetClampedToScreen(true)
    plate:EnableMouse(false)
  end
  plate:ClearAllPoints()
  plate:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", 4, 5)
  Ear.Paint(plate, key)
  plate:Show()
end

local wait = 0
local watcher = CreateFrame("Frame")
Ear.watcher = watcher
watcher:SetScript("OnUpdate", function(_, elapsed)
  wait = wait - elapsed
  if wait > 0 then return end
  wait = LOOKS_EVERY
  if not ns.db or not ns.Voice.Available() then return end
  followTheirs()
  local box = Ear.Focus()
  if box and box ~= last.focus then
    last.focus = box
    trace("focus", box.GetName and box:GetName() or "?", handlers[box] and "known" or "new")
  elseif not box then
    last.focus = nil
  end
  if box and not handlers[box] and onFocus then onFocus(box) end
end)
