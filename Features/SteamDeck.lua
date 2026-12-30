local _, ns = ...

local SteamDeck = ns.addon:NewModule("SteamDeck", "AceEvent-3.0")
ns.SteamDeck = SteamDeck

-- Steam Deck Mode (off by default), so a trade is three presses of A with no
-- steering: the cursor goes to Trade by itself (the second press on it ends the
-- game's countdown), then the game's own pointer comes up for Accept. That
-- last window is Blizzard's and closed to addons, so nothing here touches it:
-- the pointer is only switched on, in the middle of the screen, and the whole
-- interface moves over a little so that Accept is there too.
-- Other confirm windows during a trade are moved under the cursor and A clicks
-- them. Every press is your own; nothing is clicked for you.

local AFTER_TRADE = 8
local PAD_KEY = "PAD1"

local owner = CreateFrame("Frame", "PortalShopV2SteamDeckOwner", UIParent)
local tradeAt = 0
local bound

local loud = false            -- a trade is on, so clicks are worth a line

-- Any trade, whoever began it, with the shop open or closed.
local function on()
  return ns.db and ns.db.profile.steamDeck
end

local function trading()
  return (TradeFrame and TradeFrame:IsShown()) or GetTime() - tradeAt < AFTER_TRADE
end

local function note(...)
  if ns.Trace then pcall(ns.Trace.Add, "DECK", ...) end
end

local startAt = 0

-- One line for the last trade: seconds since it opened, and what happened.
local function log(...)
  note(...)
  if not (ns.db and ns.db.global) or ns.db.profile.trace == false then return end
  local list = ns.db.global.deckLog or {}
  ns.db.global.deckLog = list
  local parts = {}
  for i = 1, select("#", ...) do
    local value = (select(i, ...))
    if ns.IsSecret and ns.IsSecret(value) then value = "<secret>" end
    parts[i] = tostring(value)
  end
  list[#list + 1] = string.format("+%.1f ", GetTime() - startAt) .. table.concat(parts, " | ")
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
local pointingNow, backToTrade

local function onPopup(which, ...)
  if not on() then return end
  -- Join requests are the shop's business only.
  if which == JOIN and not loud and not ns.Session:IsOpen() then return end
  local popup = StaticPopup_FindVisible and StaticPopup_FindVisible(which)
  note("popup", which, trading() and "trade" or "-")
  -- After a trade, and for a join request: their request needs your Accept.
  if not popup or not (trading() or which == JOIN) then return end
  -- A trade is three presses of A and nothing gets in between: someone asking
  -- to join waits until it is over (see TradeClosed).
  if which == JOIN and TradeFrame and TradeFrame:IsShown() then
    -- ConsolePort goes to any new window by itself: back to Trade.
    if not pointingNow() then
      C_Timer.After(0.1, function() backToTrade() end)
      C_Timer.After(0.4, function() backToTrade() end)
    end
    return note("popup-waits", which)
  end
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
local CVARS = { CursorCenteredYPos = false, CursorStickyCentering = false, CursorFreelookCentering = false, GamePadCursorLeftClick = PAD_KEY, GamePadCursorCentering = "0", GamePadCursorAutoDisableSticks = "0",
  -- ConsolePort turns this off, and then A does nothing while the pointer is centred.
  GamePadCursorCenteredEmulation = "1" }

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

-- A is Jump the rest of the time. While a customer's trade is open, a press that
-- hits nothing does nothing. ConsolePort's cursor and the pointer come first.
local quiet = CreateFrame("Button", "PortalShopV2SteamDeckQuiet", UIParent)
local QUIET_AFTER = 0.6

local JUMP_KEY = "PADDRIGHT"

local function holdJump(free)
  if InCombatLockdown() then return end
  if not free then SetOverrideBindingClick(quiet, false, PAD_KEY, quiet:GetName(), "LeftButton") end
  SetOverrideBindingClick(quiet, false, JUMP_KEY, quiet:GetName(), "LeftButton")
end

-- With the Accept window up, Steam moves the pointer from the centre onto Accept
-- with the right of the D-pad (Steam's own binding, no addon can). The spell on
-- it stays quiet until the trade is over.
local function holdPad(free)
  if free then ClearOverrideBindings(quiet) end
  holdJump(free)
  if not InCombatLockdown() then SetOverrideBindingClick(quiet, true, JUMP_KEY, quiet:GetName(), "LeftButton") end
end

local function freeJump()
  if not InCombatLockdown() then ClearOverrideBindings(quiet) end
end

-- The Accept window is gone and the trade goes on: the D-pad moves ConsolePort's
-- cursor again, and still casts nothing.
local function easePad()
  freeJump()
  holdJump()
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
    ns.PadCursor.Wake()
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

function pointingNow()
  return pointing
end

function backToTrade()
  if pointing or accepted or presses > 0 or not (TradeFrame and TradeFrame:IsShown()) then return end
  toTrade(true)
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

-- An addon cannot move the pointer. It comes back where you left it, and that is
-- Accept unless you used the trackpad since. When it is not, the game's centred
-- cursor helps: it has a height of its own (CursorCenteredYPos), and Accept is
-- just left of the middle. A short push of the stick to the left is all that is
-- left to do then.
local CENTER_TIME = 0.1
local TRIES = 40
-- After the trackpad the game does not centre until a button of the pad is
-- pressed: it is asked again and again, slower after a while, for as long as the
-- window is there. Your own hand on the trackpad ends it.
local QUICK_TRIES, SLOW = 5, 0.4
local BY_HAND = 25

-- The Accept window hangs from the middle of the interface, with Accept left of
-- it, and the pointer can only be put in the middle of the screen. So the middle
-- of the interface goes to the right by that much until the window is gone: the
-- interface gets wider on the right side only, and what hangs on its left (the
-- shop, the conversations, the trade) does not move at all.
local ASIDE = 68
local before                  -- where the interface was
local wider = false           -- made wider, not moved as a whole
local asideTill = 0

-- What other addons hang on its middle or right side goes back by as much, so
-- that stands still too, and so do the game's own named below.
local held = {}

local function theirs(frame)
  local name = frame:GetName()
  if not name then return true end
  if string.find(name, "^PortalShopV2SteamDeck") then return false end
  return not (issecurevariable and issecurevariable(name))
end

-- The game's own that you see jump: put back to the same place a second later.
local GAMES = { "Minimap", "MinimapCluster", "MicroButtonAndBagsBar", "BuffBarCooldownViewer", "PlayerFrame", "PartyFrame",
  "CompactPartyFrame", "TargetFrame", "FocusFrame", "BuffFrame", "DebuffFrame", "UIErrorsFrame" }

-- Everything on the screen that may hang on the interface, also what sits a few
-- frames deep: EllesmereUI keeps the player's own frame inside two invisible
-- ones. The game's own windows are not looked into.
local DEEP = 4
local function walk(found, parent, depth)
  for _, frame in ipairs({ parent:GetChildren() }) do
    pcall(function()
      if frame.IsForbidden and frame:IsForbidden() or not frame:IsShown() then return end
      found[#found + 1] = frame
      if depth < DEEP and theirs(frame) and not frame.portalShopAccept then walk(found, frame, depth + 1) end
    end)
  end
  return found
end

local function holdOne(frame, screen, sure)
  if frame.IsForbidden and frame:IsForbidden() then return end
  if frame.portalShopAccept or not frame:IsShown() or not (sure or theirs(frame)) then return end
  local ratio = screen / frame:GetEffectiveScale()
  for i = 1, frame:GetNumPoints() do
    local point, to, at, x, y = frame:GetPoint(i)
    if point and to == UIParent then
      local share = string.find(at, "LEFT", 1, true) and 0 or string.find(at, "RIGHT", 1, true) and 2 or 1
      if share > 0 then held[#held + 1] = { frame, point, at, x, y, x - ASIDE * share * ratio } end
    end
  end
end

-- ConsolePort's bars write every place they are given into their settings: these
-- are moved behind their back, and put back the same way.
local function place(frame, ...)
  local name = frame:GetName()
  if name and string.find(name, "^ConsolePort") then return UIParent.SetPoint(frame, ...) end
  return frame:SetPoint(...)
end

-- For the log: what jumped all the same.
local places = {}

local function remember()
  places = {}
  pcall(function()
    local list = {}
    for _, frame in ipairs(walk({}, UIParent, 1)) do
      local ok, top = pcall(function()
        if frame:GetParent() == UIParent then return true end
        for i = 1, frame:GetNumPoints() do if select(2, frame:GetPoint(i)) == UIParent then return true end end
        return false
      end)
      if ok and top then list[#list + 1] = frame end
    end
    for _, name in ipairs(GAMES) do list[#list + 1] = _G[name] end
    for _, frame in ipairs(list) do
      pcall(function()
        if frame:IsForbidden() or not frame:IsVisible() or frame.portalShopAccept then return end
        local left, width = frame:GetLeft(), frame:GetWidth()
        if left and width > 30 then places[frame] = left * frame:GetEffectiveScale() end
      end)
    end
  end)
end

local function whatJumped()
  local names = {}
  for frame, left in pairs(places) do
    pcall(function()
      local by = (frame:GetLeft() * frame:GetEffectiveScale() - left) / UIParent:GetEffectiveScale()
      if math.abs(by) > 3 then
        local point, to, at = frame:GetPoint(1)
        names[#names + 1] = nameOf(frame) .. " " .. math.floor(by + 0.5) .. " " .. tostring(point) .. ">" .. nameOf(to) .. ":" .. tostring(at)
          .. (frame:IsProtected() and " protected" or "")
      end
    end)
  end
  places = {}
  for i = 1, #names, 6 do log("jumped", table.concat(names, "; ", i, math.min(i + 5, #names))) end
end

local function holdOthers()
  held = {}
  if not wider then return end
  local screen, failed = UIParent:GetEffectiveScale(), 0
  for _, frame in ipairs(walk({}, UIParent, 1)) do
    if not pcall(holdOne, frame, screen) then failed = failed + 1 end
  end
  for _, name in ipairs(GAMES) do
    if _G[name] and not pcall(holdOne, _G[name], screen, true) then failed = failed + 1 end
  end
  local done = 0
  for _, one in ipairs(held) do
    one.done = pcall(place, one[1], one[2], UIParent, one[3], one[6], one[5])
    if one.done then done = done + 1 end
  end
  log("still", done .. " of " .. #held, "unread " .. failed)
end

local function letOthersGo()
  for _, one in ipairs(held) do
    if one.done then
      pcall(function()
        for i = 1, one[1]:GetNumPoints() do
          local point, to, _, x = one[1]:GetPoint(i)
          -- Moved by its own addon since: that place is the right one.
          if point == one[2] and to == UIParent and math.abs(x - one[6]) < 0.5 then
            place(one[1], point, UIParent, one[3], one[4], one[5])
            return
          end
        end
      end)
    end
  end
  held = {}
end

local function putBack()
  if not before or InCombatLockdown() then return end
  local points = before
  before, wider, asideTill = nil, false, GetTime() + 0.3
  UIParent:ClearAllPoints()
  for _, point in ipairs(points) do UIParent:SetPoint(unpack(point, 1, 5)) end
  letOthersGo()
end

-- As wide as it is outside a trade, and how far its middle is off.
function SteamDeck.Width()
  return UIParent:GetWidth() - (wider and ASIDE * 2 or 0)
end

function SteamDeck.Middle()
  return wider and ASIDE or 0
end

local function moveAside()
  if before or not ns.db.profile.acceptUnder or InCombatLockdown() then return end
  local points = {}
  for i = 1, UIParent:GetNumPoints() do points[i] = { UIParent:GetPoint(i) } end
  if #points == 0 then return log("aside", "no points") end
  before = points
  remember()
  local left, right = false, false
  for _, point in ipairs(points) do
    left = left or string.find(point[1], "LEFT", 1, true) ~= nil
    right = right or string.find(point[1], "RIGHT", 1, true) ~= nil
  end
  -- Switched off in the settings: the whole interface goes, as it used to.
  wider = left and right and ns.db.profile.acceptStill ~= false
  UIParent:ClearAllPoints()
  for _, point in ipairs(points) do
    local by = not wider and ASIDE or string.find(point[1], "RIGHT", 1, true) and ASIDE * 2 or 0
    UIParent:SetPoint(point[1], point[2], point[3], (point[4] or 0) + by, point[5] or 0)
  end
  holdOthers()
  ns.TradeGuide.Follow()
  if wider then C_Timer.After(0.1, function() if before then whatJumped() end end) end
  log("aside", wider and "wider" or "moved", #points .. " points", "left " .. math.floor((UIParent:GetLeft() or 0) + 0.5))
end

-- How far the interface stands from its place, for reading the mouse. A moment
-- longer than it lasts: the last click is read right after.
function SteamDeck.Aside()
  return (before or GetTime() < asideTill) and ASIDE or 0
end
local HALF_WIDTH, HALF_HEIGHT = 54, 9

local function onAccept()
  local ok, x, y = pcall(ns.TradeGuide.Spot)
  if not ok or not x then return true end
  if before then x = x + ASIDE end
  local px, py = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  px, py = (px or 0) / scale, (py or 0) / scale
  return math.abs(px - x) <= HALF_WIDTH and math.abs(py - y) <= HALF_HEIGHT, x, y
end

local function centre(y)
  if SetGamePadCursorControl then pcall(SetGamePadCursorControl, false) end
  pcall(SetCVar, "CursorCenteredYPos", string.format("%.3f", y / UIParent:GetHeight()))
  -- Without this one the game puts the pointer back where it was before.
  pcall(SetCVar, "CursorStickyCentering", "1")
  pcall(SetCVar, "CursorFreelookCentering", "1")
  pcall(SetCVar, "GamePadCursorCentering", "1")
  if SetGamePadFreeLook then pcall(SetGamePadFreeLook, true) end
end

local function letGo()
  if SetGamePadFreeLook then pcall(SetGamePadFreeLook, false) end
  if SetGamePadCursorControl then pcall(SetGamePadCursorControl, true) end
end

-- Ways to make A a click on Accept. The one that worked last is first; an A
-- that did nothing brings the next.
--   free: nothing of ours on A.   stay: the pointer stays the centred one.
local WAYS = {
  { name = "free", free = true },
  { name = "centred", stay = true },
  { name = "quiet" },
}
local NO_CLICK_AFTER = 0.35
local aim                      -- puts the pointer on Accept again
local clickedAt = 0

local function way()
  return WAYS[ns.db.global.acceptWay or 1] or WAYS[1]
end

local function nextWay()
  ns.db.global.acceptWay = (ns.db.global.acceptWay or 1) % #WAYS + 1
  log("next-way", way().name)
end

-- Sees A without taking it.
local ears = CreateFrame("Frame", "PortalShopV2SteamDeckEars", UIParent)
if ears.SetPropagateKeyboardInput then pcall(ears.SetPropagateKeyboardInput, ears, true) end
if ears.EnableGamePadButton then ears:EnableGamePadButton(false) end

local function hear(isOn)
  if ears.EnableGamePadButton and not InCombatLockdown() then pcall(ears.EnableGamePadButton, ears, isOn) end
end

local function pressedA(_, key)
  if key ~= PAD_KEY or not pointing then return end
  local mine, at = round, GetTime()
  local there = onAccept()
  log("A", way().name, pointer(), there and "on accept" or "beside",
    "control " .. tostring(select(2, pcall(function() return IsGamePadCursorControlEnabled() end))))
  C_Timer.After(NO_CLICK_AFTER, function()
    if mine ~= round or not pointing or accepted or not aim then return end
    if clickedAt < at - 0.1 then
      nextWay()
      aim()
    elseif not onAccept() then
      aim()
    else
      log("clicked, no accept")
    end
  end)
end
pcall(ears.SetScript, ears, "OnGamePadButtonDown", pressedA)
SteamDeck.PressedA = pressedA

local function pointerOn()
  if pointing or not on() or InCombatLockdown() then return end
  pointing = true
  freeClicker()
  local addon = port()
  if addon and addon.SetCursorObstructor then pcall(addon.SetCursorObstructor, addon, blocker, true) end
  takeCVars()
  local mine = round
  local function still() return pointing and mine == round end
  holdPad()
  C_Timer.After(HELD, function()
    if not still() then return end
    -- Again: ConsolePort puts its own back once its cursor is gone.
    holdPad(way().free)
    hear(true)
    letGo()
    local ok, control = pcall(function() return IsGamePadCursorControlEnabled() end)
    local read, key = pcall(GetCVar, "GamePadCursorLeftClick")
    log("pointer-on", pointer(), "control " .. tostring(ok and control), "A key " .. tostring(read and key),
      "way " .. way().name, "emulation " .. tostring(select(2, pcall(GetCVar, "GamePadCursorCenteredEmulation"))))
    moveAside()
    local try
    local lastX, lastY
    local function byHand()
      local scale = UIParent:GetEffectiveScale()
      local px, py = GetCursorPosition()
      px, py = (px or 0) / scale, (py or 0) / scale
      local moved = lastX and (math.abs(px - lastX) > BY_HAND or math.abs(py - lastY) > BY_HAND)
        and math.abs(px - SteamDeck.Width() / 2) > 3
      lastX, lastY = px, py
      return moved
    end
    -- Not in the middle at the first go now and then, mostly after the trackpad.
    function try(left)
      if not still() then return end
      -- A is still down on something: moving the pointer now would drag it along
      -- (the trade window went down the screen that way).
      if IsMouseButtonDown and IsMouseButtonDown("LeftButton") then
        C_Timer.After(0.05, function() try(left) end)
        return
      end
      local there, x, y = onAccept()
      if there or not y then return ns.TradeGuide:Ready(there and y ~= nil) end
      if left == 0 then return end
      centre(y)
      C_Timer.After(CENTER_TIME, function()
        if not still() then return end
        if not way().stay then
          letGo()
          pcall(SetCVar, "GamePadCursorCentering", "0")
        end
        C_Timer.After(0.05, function()
          if not still() then return end
          local slow = TRIES - left >= QUICK_TRIES
          if not slow then log("centred", pointer(), "accept " .. math.floor(x) .. "," .. math.floor(y)) end
          if byHand() then
            log("by hand", pointer())
            return
          end
          if not before then return try(0) end
          if slow and not onAccept() then C_Timer.After(SLOW, function() try(left - 1) end) else try(left - 1) end
        end)
      end)
    end
    aim = function()
      holdPad(way().free)
      if way().stay then
        local _, _, y = onAccept()
        if y then
          centre(y)
          C_Timer.After(CENTER_TIME, function() if still() then ns.TradeGuide:Ready(onAccept()) end end)
        end
        return
      end
      letGo()
      pcall(SetCVar, "GamePadCursorCentering", "0")
      try(TRIES)
    end
    C_Timer.After(0.03, function() try(TRIES) end)
  end)
end

local function pointerOff()
  putBack()
  ns.TradeGuide:Ready(false)
  if not pointing then return end
  pointing, aim = false, nil
  hear(false)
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
  holdJump()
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
  holdPad()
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
  if loud then easePad() end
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
  if accepted and pointing then log("worked", way().name) end
  if accepted then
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
  local mine = round
  C_Timer.After(QUIET_AFTER, function() if mine == round then freeJump() end end)
  C_Timer.After(0.3, function()
    if not (TradeFrame and TradeFrame:IsShown()) then onPopup(JOIN) end
  end)
end

-- A real click reached the game during a trade: proof that A works as one.
function SteamDeck:Click(_, button)
  if not on() or not loud then return end
  log("click", button, pointer(), pointing and "pointer up" or "pointer down")
  if button == "LeftButton" then clickedAt = GetTime() end
  if not pointing or button ~= "LeftButton" then return end
  -- Cancel is as far right of the middle as Accept is left of it, and the game
  -- says nothing when it is pressed.
  local ok, x, y = pcall(ns.TradeGuide.Spot)
  if not ok or not x then return end
  local px, py = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  px, py = px / scale - SteamDeck.Aside(), py / scale
  if math.abs(px - x - ASIDE * 2) > 60 or math.abs(py - y) > 12 then return end
  local mine = round
  C_Timer.After(0.3, function()
    if mine ~= round or not pointing or accepted then return end
    log("cancel")
    ns.TradeGuide:Again()
    self:ConfirmGone()
  end)
end

-- For a screenshot from the Deck: what the last trade did, in chat.
function SteamDeck.Report()
  ns.Print("Steam Deck Mode " .. (ns.db.profile.steamDeck and "on" or "OFF") .. ", ConsolePort " .. (port() and "found" or "not found")
    .. ", key " .. tostring(ns.db.profile.castKey))
  local ok, x = pcall(ns.TradeGuide.Spot)
  local _, tall = GetPhysicalScreenSize()
  if ok and x and tall then
    local pixels = (x - UIParent:GetWidth() / 2) * tall / UIParent:GetHeight()
    ns.Print("Steam, D-pad right: move the mouse by X " .. math.floor(pixels + 0.5) .. ", Y 0")
  end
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
    freeJump()
    pointerOff()
  end)
  if StaticPopup_Show then hooksecurefunc("StaticPopup_Show", function(which, ...) pcall(onPopup, which, ...) end) end
end
