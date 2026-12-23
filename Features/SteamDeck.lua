local _, ns = ...

local SteamDeck = ns.addon:NewModule("SteamDeck", "AceEvent-3.0")
ns.SteamDeck = SteamDeck

-- Steam Deck Mode (off by default), so a trade is three presses of A with no
-- steering: the cursor goes to Trade by itself (the second press on it ends the
-- game's countdown), then the game's own pointer comes up for Accept. That
-- last window is Blizzard's and closed to addons, so nothing here touches it:
-- the pointer is only switched on, where you left it the last time.
-- Other confirm windows during a trade are moved under the cursor and A clicks
-- them. Every press is your own; nothing is clicked for you.

local AFTER_TRADE = 8
local PAD_KEY = "PAD1"

local owner = CreateFrame("Frame", "PortalShopV2SteamDeckOwner", UIParent)
local tradeAt = 0
local bound

local function on()
  return ns.db and ns.db.profile.steamDeck
end

local function trading()
  return (TradeFrame and TradeFrame:IsShown()) or GetTime() - tradeAt < AFTER_TRADE
end

local function note(...)
  if ns.Trace then pcall(ns.Trace.Add, "DECK", ...) end
end

local KEEP = 300              -- own list too: the shop's log pushes old lines out
local startAt = 0
local loud = false            -- a trade is on, so clicks are worth a line

-- One line for the last trade: seconds since it opened, and what happened.
local function log(...)
  note(...)
  if not (ns.db and ns.db.global) then return end
  local list = ns.db.global.deckLog or {}
  ns.db.global.deckLog = list
  local parts = {}
  for i = 1, select("#", ...) do
    local value = (select(i, ...))
    if ns.IsSecret and ns.IsSecret(value) then value = "<secret>" end
    parts[i] = tostring(value)
  end
  list[#list + 1] = string.format("+%.1f ", GetTime() - startAt) .. table.concat(parts, " | ")
  while #list > KEEP do table.remove(list, 1) end
end

local function nameOf(frame)
  if not frame then return "nothing" end
  local ok, name = pcall(function() return frame:GetName() end)
  return ok and name or "unnamed"
end

local function pointer()
  local x, y = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  return math.floor((x or 0) / scale) .. "," .. math.floor((y or 0) / scale)
end

-- Where ConsolePort's cursor really stands, not where it was told to go.
local function landed(step)
  local cursor = ConsolePortCursor
  if type(cursor) ~= "table" or not cursor.GetCurrentNode then return log(step, "no ConsolePort cursor") end
  local ok, node = pcall(cursor.GetCurrentNode, cursor)
  local shown = cursor.IsShown and cursor:IsShown()
  log(step, node and node == TradeFrameTradeButton and "ON TRADE" or "NOT ON TRADE", ok and nameOf(node) or "error",
    shown and "cursor shown" or "cursor hidden")
end

local function release()
  if bound and not InCombatLockdown() then ClearOverrideBindings(owner) end
  bound = nil
end

local function okButton(popup)
  local button = popup.button1 or (popup.GetName and popup:GetName() and _G[popup:GetName() .. "Button1"])
  if button and button.IsShown and button:IsShown() then return button end
  return nil
end

local function underCursor(popup, button)
  local scale = UIParent:GetEffectiveScale()
  local x, y = GetCursorPosition()
  x, y = x / scale, y / scale
  local bx, by = button:GetCenter()
  local px, py = popup:GetCenter()
  if not (bx and px) then return end
  popup:ClearAllPoints()
  popup:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x + (px - bx), y + (py - by))
end

local function bindPad(button)
  if InCombatLockdown() or not button:GetName() then return end
  SetOverrideBindingClick(owner, true, PAD_KEY, button:GetName(), "LeftButton")
  bound = button
end

local JOIN = "GROUP_INVITE_CONFIRMATION"

local function onPopup(which, ...)
  if not on() then return end
  local popup = StaticPopup_FindVisible and StaticPopup_FindVisible(which)
  note("popup", which, trading() and "trade" or "-")
  -- After a trade, and for a join request: their request needs your Accept.
  if not popup or not (trading() or which == JOIN) then return end
  -- A trade is three presses of A and nothing gets in between: someone asking
  -- to join waits until it is over (see TradeClosed).
  if which == JOIN and TradeFrame and TradeFrame:IsShown() then return note("popup-waits", which) end
  local button = okButton(popup)
  if not button then return end
  local ok, err = pcall(underCursor, popup, button)
  if not ok then note("move-error", err) end
  pcall(bindPad, button)
  popup:HookScript("OnHide", function() if bound == button then release() end end)
end

-- Trade, Trade, Accept --------------------------------------------------------

local COUNTDOWN = 3.1
local HELD = 0.15            -- the A that pressed Trade has to be let go first
local CVARS = { CursorCenteredYPos = false, GamePadCursorLeftClick = PAD_KEY, GamePadCursorCentering = "0", GamePadCursorAutoDisableSticks = "0" }

local blocker = CreateFrame("Frame", "PortalShopV2SteamDeckBlocker", UIParent)
local clicker = CreateFrame("Frame", "PortalShopV2SteamDeckTrade", UIParent)
local round = 0              -- goes up with every trade, so old timers know
local presses = 0
local pointing = false
local accepted = false       -- your Accept is in: no more jumps to Trade

local function port()
  local addon = ConsolePort
  return type(addon) == "table" and addon.SetCursorNode and addon or nil
end

local function freeClicker()
  if not InCombatLockdown() then ClearOverrideBindings(clicker) end
end

-- ConsolePort's cursor onto the Trade button; without ConsolePort, A is lent
-- to the button itself.
-- Once per offer: after that the cursor is yours, to go to Cancel for example.
local jumped

local function toTrade(first)
  local button = TradeFrameTradeButton
  local offer = round .. ":" .. tostring(ns.Trade and ns.Trade.Offer and ns.Trade.Offer() or 0)
  if not first and jumped == offer then return end
  if not on() or InCombatLockdown() or not button or not button:IsVisible() then return end
  jumped = offer
  local addon = port()
  if addon then
    if addon.AddInterfaceCursorFrame then pcall(addon.AddInterfaceCursorFrame, addon, "TradeFrame") end
    local ok, there = pcall(addon.SetCursorNode, addon, button, nil, true)
    log("to-trade", ok, there)
    if ok and there then
      C_Timer.After(0.1, function() if loud then landed("landed") end end)
      return
    end
  end
  SetOverrideBindingClick(clicker, true, PAD_KEY, button:GetName(), "LeftButton")
  log("to-trade", "own binding")
end

local function saved()
  return ns.db.global
end

local function takeCVars()
  local keep = {}
  for name, value in pairs(CVARS) do
    local ok, now = pcall(GetCVar, name)
    if ok and type(now) == "string" then
      keep[name] = now
      if value then pcall(SetCVar, name, value) end
    end
  end
  saved().deckCVars = keep
end

-- Kept in the saved file too: a reload in the middle must not leave them.
local function giveCVars()
  local keep = saved().deckCVars
  if not keep then return end
  for name, value in pairs(keep) do pcall(SetCVar, name, value) end
  saved().deckCVars = nil
end

-- An addon cannot move the pointer, but the game has a centred cursor with a
-- height of its own (CursorCenteredYPos), and the Accept window is centred. So
-- the pointer is centred at Accept's height first and only then let go. The
-- height is learned from the last click that was accepted.
local ACCEPT_HEIGHT = 0.462
local CENTER_TIME = 0.1
local lastClick

local function heightNow()
  local _, y = GetCursorPosition()
  local all = UIParent:GetHeight() * UIParent:GetEffectiveScale()
  return all > 0 and (y or 0) / all or nil
end

local function centre()
  local height = saved().deckAccept or ACCEPT_HEIGHT
  if SetGamePadCursorControl then pcall(SetGamePadCursorControl, false) end
  pcall(SetCVar, "CursorCenteredYPos", string.format("%.3f", height))
  pcall(SetCVar, "GamePadCursorCentering", "1")
  if SetGamePadFreeLook then pcall(SetGamePadFreeLook, true) end
end

local function pointerOn()
  if pointing or not on() or InCombatLockdown() then return end
  pointing = true
  freeClicker()
  local addon = port()
  if addon and addon.SetCursorObstructor then pcall(addon.SetCursorObstructor, addon, blocker, true) end
  takeCVars()
  lastClick = nil
  local mine = round
  C_Timer.After(HELD - CENTER_TIME, function() if pointing and mine == round then centre() end end)
  C_Timer.After(HELD, function()
    if not pointing or mine ~= round then return end
    pcall(SetCVar, "GamePadCursorCentering", "0")
    if SetGamePadFreeLook then pcall(SetGamePadFreeLook, false) end
    if SetGamePadCursorControl then pcall(SetGamePadCursorControl, true) end
    local ok, control = pcall(function() return IsGamePadCursorControlEnabled() end)
    local read, key = pcall(GetCVar, "GamePadCursorLeftClick")
    log("pointer-on", pointer(), "control " .. tostring(ok and control), "A key " .. tostring(read and key))
  end)
end

local function pointerOff()
  if not pointing then return end
  pointing = false
  log("pointer-off", pointer())
  if SetGamePadCursorControl then pcall(SetGamePadCursorControl, false) end
  if SetGamePadFreeLook then pcall(SetGamePadFreeLook, true) end
  giveCVars()
  local addon = port()
  if addon and addon.SetCursorObstructor then pcall(addon.SetCursorObstructor, addon, blocker, false) end
end

-- The player menu the trade was asked from stays open, keeps A for itself and
-- holds ConsolePort's cursor. Closed, both are free for the trade.
local function closeMenu()
  local menu, secure = ConsolePortUnitMenu, ConsolePortUnit
  if not (menu and menu.IsShown and menu:IsShown()) or InCombatLockdown() then return end
  if secure and secure.SetUnit then log("menu-closed", (pcall(secure.SetUnit, secure))) end
end

function SteamDeck:TradeShow()
  tradeAt = GetTime()
  round, presses, accepted = round + 1, 0, false
  if not on() then return end
  local mine = round
  startAt, loud = GetTime(), true
  local width, height = UIParent:GetSize()
  log("trade-show", date("%H:%M:%S"), math.floor(width or 0) .. "x" .. math.floor(height or 0),
    port() and "ConsolePort" or "no ConsolePort")
  closeMenu()
  -- Twice: the cursor's own first pick comes a moment after the window. Food and
  -- water go in first, or the presses would not count.
  local tries = 0
  local function go(last)
    if mine ~= round or presses > 0 then return end
    if not (ns.Dispense and ns.Dispense:Short()) then tries = tries + 1 end
    if tries < 60 and ns.Dispense and ns.Dispense:Filling() then
      C_Timer.After(0.1, function() go(last) end)
      return
    end
    toTrade(true)
    if not last then C_Timer.After(0.25, function() go(true) end) end
  end
  C_Timer.After(0.15, go)
end

-- The game asks "are you sure" on every press of Trade: the first starts the
-- countdown, the second ends it.
function SteamDeck:Confirm()
  if not on() then return end
  presses = presses + 1
  log("confirm", presses)
  if presses >= 2 then return pointerOn() end
  local mine = round
  C_Timer.After(COUNTDOWN, function() if mine == round and presses == 1 then pointerOn() end end)
end

-- The window is gone without an accept, mostly because they changed something.
function SteamDeck:ConfirmGone()
  if not on() then return end
  log("confirm-gone")
  presses = 0
  pointerOff()
  local mine = round
  C_Timer.After(0.1, function() if mine == round and presses == 0 and not accepted then toTrade(true) end end)
end

-- New gold from them: to Trade right away, once. From then on it stays where
-- you move it.
function SteamDeck:Money()
  if not on() or not loud then return end
  local mine = round
  C_Timer.After(0.1, function()
    if mine ~= round or presses > 0 or pointing or accepted then return end
    if ns.Dispense and ns.Dispense:Filling() then return end
    toTrade()
  end)
end

function SteamDeck:Accepted(_, mine, theirs)
  tradeAt = GetTime()
  if not on() then return end
  log("accept", mine == 1 and "YOU ACCEPTED" or "not yet", theirs == 1 and "they accepted" or "they wait")
  accepted = mine == 1
  if accepted then
    if pointing and lastClick and lastClick > 0.2 and lastClick < 0.8 then saved().deckAccept = lastClick end
    presses = 0
    freeClicker()
    pointerOff()
  elseif not pointing and presses == 0 then
    toTrade()
  end
end

function SteamDeck:TradeClosed()
  tradeAt = GetTime()
  if on() and loud then log("trade-closed") end
  loud = false
  round, presses = round + 1, 0
  pointerOff()
  freeClicker()
  C_Timer.After(0.3, function()
    if not (TradeFrame and TradeFrame:IsShown()) then onPopup(JOIN) end
  end)
end

-- A real click reached the game during a trade: proof that A works as one.
function SteamDeck:Click(_, button)
  if not on() or not loud then return end
  if pointing then lastClick = heightNow() end
  log("click", button, pointer(), pointing and "pointer up" or "pointer down")
end

-- For a screenshot from the Deck: what the last trade did, in chat.
function SteamDeck.Report()
  ns.Print("Steam Deck Mode " .. (on() and "on" or "OFF") .. ", ConsolePort " .. (port() and "found" or "not found")
    .. ", key " .. tostring(ns.db.profile.castKey))
  local lines, shown = ns.db.global.deckLog or {}, {}
  for i = #lines, 1, -1 do
    table.insert(shown, 1, lines[i])
    if #shown >= 24 or string.find(lines[i], " trade-show ", 1, true) then break end
  end
  if #shown == 0 then ns.Print("No trade in Steam Deck Mode yet.") end
  for _, text in ipairs(shown) do ns.Print(text) end
end

function SteamDeck:OnEnable()
  giveCVars()
  self:RegisterEvent("TRADE_SHOW", "TradeShow")
  self:RegisterEvent("TRADE_ACCEPT_UPDATE", "Accepted")
  self:RegisterEvent("TRADE_CLOSED", "TradeClosed")
  self:RegisterEvent("TRADE_MONEY_CHANGED", "Money")
  pcall(self.RegisterEvent, self, "SECURE_TRANSFER_CONFIRM_TRADE_ACCEPT", "Confirm")
  pcall(self.RegisterEvent, self, "SECURE_TRANSFER_CANCEL", "ConfirmGone")
  pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN", "Click")
  self:RegisterEvent("PLAYER_REGEN_DISABLED", function()
    release()
    freeClicker()
    pointerOff()
  end)
  if StaticPopup_Show then hooksecurefunc("StaticPopup_Show", function(which, ...) pcall(onPopup, which, ...) end) end
end
