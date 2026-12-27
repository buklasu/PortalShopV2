local _, ns = ...

local L = ns.L
local C = ns.UI.C

local Voice = ns.addon:NewModule("Voice", "AceEvent-3.0")
ns.Voice = Voice

-- Dictation with "My Steam Deck Gets Me" (hold R4 and speak): that app listens
-- and types, and its addon sends to the game's chat. With the microphone lit in
-- Conversations the same R4 writes to the customer who is open there instead.
-- The app types into whatever text box has the focus, so ours takes it the
-- moment R4 is held, and gives it back when the message is gone.
-- Nothing of theirs is changed: without the light it all works as before.

local THEIRS = "MySteamDeckGetsMe"
local LISTEN = "WowVoiceCTRLSHIFTF10"     -- their hidden button: R4 is held

local key, name                -- who the microphone writes to
local phase                    -- listen, work, ready, count or fix
local deadline = 0
local saidTo                   -- who was open when you began to speak
local driver = CreateFrame("Frame")

function Voice.Available()
  return ns.AddonLoaded(THEIRS) or _G[LISTEN] ~= nil
end

function Voice.Key()
  return key
end

local byField = false          -- lit by clicking into the field and speaking

local function talkButton()
  return type(WowVoiceSetup) == "table" and WowVoiceSetup.button or "R4"
end

function Voice.Button()
  return talkButton()
end

local function field()
  return ns.TalkPanel.Field()
end

local function hasText()
  local box = field()
  return box ~= nil and not ns.Templates.IsBlank(box:GetText() or "")
end

local function paint()
  ns.TalkPanel.PaintVoice()
end

-- The line under the name while the light is on.
function Voice.Status()
  if not key then return nil end
  local who = ns.Templates.FirstName(name)
  if phase == "listen" then return L["Listening..."], C.bad end
  if phase == "work" then return L["Writing it down..."], C.gold end
  if phase == "count" then
    return string.format(L["Sending in %.1f s   X send   B erase, hold: all"], math.max(0, deadline - GetTime())), C.gold
  end
  if phase == "fix" then return string.format(L["Hold %s and say the last word again   X send"], talkButton()), C.gold end
  if phase == "ready" then return ns.small and L["X send   B erase, hold: all   Y fix"] or L["X send   B erase   Y fix"], C.good end
  return string.format(L["Speak to %s"], who), C.gold
end

local function enter(new)
  phase = new
  driver:SetShown(new == "count")
  paint()
end

local function letGo()
  local box = field()
  if box then box:ClearFocus() end
end

function Voice.Phase()
  return key and phase or nil
end

function Voice.Off()
  if not key then return end
  byField = false
  key, name = nil, nil
  enter(nil)
  letGo()
  -- What you said and did not send stays in the box.
  ns.TalkPanel.VoiceOff(hasText())
end

function Voice.On(newKey, newName)
  if not Voice.Available() or not newKey then return end
  key, name = newKey, newName
  Voice.Listen()
  enter(hasText() and "ready" or nil)
end

-- Another conversation was opened: the light goes with you.
function Voice.Follow(newKey, newName)
  if not key or newKey == key then return end
  if not newKey then return Voice.Off() end
  key, name, phase = newKey, newName, nil
end

-- The box holds another customer's text now.
function Voice.Loaded()
  if key then enter(hasText() and "ready" or nil) end
end

-- Gone out, by hand or by voice.
function Voice.Sent()
  if key then enter(nil) end
end

local function drop()
  ns.TalkPanel.DropDraft()
end

local function send()
  if hasText() then ns.TalkPanel.SendTyped() else drop() end
end

local function toEnd()
  local box = field()
  box:SetCursorPosition(#(box:GetText() or ""))
end

local function hold()
  local box = field()
  if not key or not box or not box:IsVisible() then return end
  if not box:HasFocus() then box:SetFocus() end
  saidTo = key
  -- A word is picked: what you say now comes in its place.
  local picked = ns.TalkPanel.Picked()
  if picked then
    picked.spoken = true
    ns.TalkPanel.Mark()
  elseif phase ~= "fix" then
    toEnd()
  end
  -- Theirs would say "to Party" now.
  if WowVoiceIndicator then WowVoiceIndicator:Hide() end
  if phase == "fix" then return end
  enter("listen")
end

local function idle()
  if phase == "fix" then return end
  if hasText() then return enter("ready") end
  letGo()
  enter(nil)
end

-- True when the last thing you said was a word in the middle of the text.
local function fixedWord()
  local picked = ns.TalkPanel.Picked()
  if not picked or not picked.spoken then return false end
  ns.TalkPanel.Tidy()
  return true
end

-- What the app tells its addon, by keys that type nothing. They come here while
-- our box has the focus.
local SIGNALS = {
  F5 = function()
    if not hasText() then return end
    -- You were only putting a word right: it goes when you say so.
    if fixedWord() then return enter("ready") end
    local db = type(WowVoiceDB) == "table" and WowVoiceDB or {}
    -- You went to someone else while speaking: then it never goes by itself.
    if db.mode == "wait" or byField or key ~= saidTo then return enter("ready") end
    deadline = GetTime() + (tonumber(db.countdown) or 2)
    enter("count")
  end,
  F6 = function()
    if fixedWord() then return enter("ready") end
    if key == saidTo and phase ~= "fix" and phase ~= "ready" then send() end
  end,
  F7 = function() if hasText() then enter("fix") end end,
  F8 = function()
    local text = field():GetText() or ""
    local from = string.find(text, "%S+%s*$")
    if from then field():HighlightText(from - 1, #text) end
  end,
  F9 = toEnd,
  F10 = hold,
  F11 = function() if phase ~= "fix" then enter("work") end end,
  F12 = idle,
}

-- The field of Conversations. You need not light the microphone: click into the
-- field and speak. Then nothing goes out by itself, X sends.
local function onSignal(pressed)
  if not key then
    if pressed == "F10" then
      byField = true
      ns.TalkPanel.VoiceHere()
    end
    if not key then
      byField = false
      if pressed == "F5" or pressed == "F6" then ns.Words.FixBox(field(), ns.TalkPanel.With()) end
      return
    end
  end
  local act = SIGNALS[pressed]
  if not act then return end
  -- What was written down wrong is put right first. A word picked in the middle
  -- goes the other way round: its place in the text must not move before.
  local done = pressed == "F5" or pressed == "F6"
  local picked = ns.TalkPanel.Picked()
  local middle = picked and picked.spoken
  if done and not middle then ns.Words.FixBox(field(), name) end
  act()
  if done and middle then ns.Words.FixBox(field(), name) end
end

-- Any other field of the shop: click into it, hold R4 and speak. What was there
-- is replaced. tell gets "listen", "work" or nil.
function Voice.Watch(box, tell, came)
  ns.Ear.Hang(box, function(pressed)
    if pressed == "F10" then
      box:HighlightText()
      if WowVoiceIndicator then WowVoiceIndicator:Hide() end
      return tell("listen")
    end
    if pressed == "F11" then return tell("work") end
    tell(nil)
    if pressed ~= "F5" and pressed ~= "F6" and pressed ~= "F9" then return end
    -- The words are in: raw to whoever teaches, put right for all others.
    if came then came() else ns.Words.FixBox(box) end
  end)
  box:HookScript("OnEditFocusGained", function() tell(nil) end)
  box:HookScript("OnEditFocusLost", function() tell(nil) end)
end

local HOLD_B = 0.5
local held

-- A sends too once you have spoken, as in their own box, but never in a trade:
-- there it is Trade and Accept. True when the button was for the box.
function Voice.Pad(button)
  local trade = TradeFrame and TradeFrame:IsShown()
  if button == "PAD3" or button == "PAD1" and not trade and key and (phase == "ready" or phase == "count" or phase == "fix") then
    send()
    return true
  elseif button == "PAD2" then
    if phase == "count" then enter("ready") end
    if not hasText() then
      drop()
      return true
    end
    local mine = {}
    held = mine
    C_Timer.After(HOLD_B, function()
      if held ~= mine then return end
      held = nil
      drop()
    end)
    return true
  end
  return false
end

-- A short B takes the picked word or one character away, a long one all of it.
function Voice.PadUp(button)
  if button ~= "PAD2" then return button == "PAD3" end
  if held then
    held = nil
    ns.TalkPanel.Erase()
    if key then enter(hasText() and "ready" or nil) end
  end
  return true
end

-- Their button may get its script again (that drops hooks), so this looks each time.
local function followTheirs()
  local button = _G[LISTEN]
  if not button then return end
  local script = button:GetScript("OnClick")
  if button.portalShopSeen == script then return end
  button.portalShopSeen = script
  button:HookScript("OnClick", function() if key then hold() end end)
end

-- A channel picked on their wheel: you want the game's chat again.
local wheelSeen, channelWas
local function followWheel()
  if wheelSeen or not WowVoiceRing then return end
  wheelSeen = true
  local function channel() return type(WowVoiceDB) == "table" and WowVoiceDB.channel or nil end
  WowVoiceRing:HookScript("OnShow", function() channelWas = channel() end)
  WowVoiceRing:HookScript("OnHide", function() if key and channel() ~= channelWas then Voice.Off() end end)
end

local ready
function Voice.Listen()
  followTheirs()
  followWheel()
  local box = field()
  if ready or not box then return end
  ready = true
  ns.Ear.Hang(box, onSignal)
end

local waited = 0
driver:Hide()
driver:SetScript("OnUpdate", function(_, elapsed)
  waited = waited + elapsed
  if waited < 0.1 then return end
  waited = 0
  paint()
end)

-- A click anywhere but in the shop: you are back in the game, and so is R4.
function Voice:GLOBAL_MOUSE_DOWN()
  local box = field()
  if not (key or box and box:HasFocus()) or (TradeFrame and TradeFrame:IsShown()) then return end
  for _, frame in ipairs({ ns.TalkPanel:Frame() or false, ns.MainWindow:Frame() or false }) do
    if frame and frame:IsVisible() and frame:IsMouseOver() then return end
  end
  if key then Voice.Off() else letGo() end
end

function Voice:OnEnable()
  pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
end
