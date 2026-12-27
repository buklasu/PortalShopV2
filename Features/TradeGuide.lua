local _, ns = ...

local TradeGuide = ns.addon:NewModule("TradeGuide", "AceEvent-3.0")
ns.TradeGuide = TradeGuide

-- Shows where to click in a trade: Trade twice, then Accept. With "Trade in one
-- spot" the trade window also comes to the place where the game puts Accept,
-- so all three clicks happen without moving the mouse; it goes back after the
-- second one. The Accept window is Blizzard's and closed to addons: its place is
-- worked out, never read, and only you ever click it.

local COUNTDOWN = 3.1
local SETTLE = 0.2
local CALM = 1.0             -- they changed something this lately: look first
local ACCEPT_WIDTH, ACCEPT_HEIGHT = 112, 20
local MARGIN = 8               -- the frame around it, both sides together
local LEFT_OF_MIDDLE = 68      -- the button from the middle of the screen
local DIALOG_HEIGHT = 184      -- with the long warning about gold in it
local FROM_TOP = 135
local PULSE = 0.55
local COLOR = { 0.55, 0.77, 1 }
local READY = { 0.43, 0.9, 0.6 }

local glow
local round, presses = 0, 0
local confirmAt = -100
local home                    -- where the trade window was before it was moved

local function profile()
  return ns.db.profile
end

local function note(...)
  if ns.Trace then pcall(ns.Trace.Add, "GUIDE", ...) end
end

-- The glow -----------------------------------------------------------------------

local function build()
  glow = CreateFrame("Frame", nil, UIParent)
  glow:SetFrameStrata("TOOLTIP")
  glow.portalShopAccept = true
  glow:EnableMouse(false)
  glow.sides = {}
  for i = 1, 4 do glow.sides[i] = glow:CreateTexture(nil, "OVERLAY") end
  local top, bottom, left, right = unpack(glow.sides)
  top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT") top:SetHeight(3)
  bottom:SetPoint("BOTTOMLEFT") bottom:SetPoint("BOTTOMRIGHT") bottom:SetHeight(3)
  left:SetPoint("TOPLEFT") left:SetPoint("BOTTOMLEFT") left:SetWidth(3)
  right:SetPoint("TOPRIGHT") right:SetPoint("BOTTOMRIGHT") right:SetWidth(3)
  local time = 0
  glow:SetScript("OnUpdate", function(self, elapsed)
    time = time + elapsed
    self:SetAlpha(0.45 + 0.55 * math.abs(math.sin(time * math.pi / PULSE)))
  end)
  glow:Hide()
end

local function light(color)
  if not glow then build() end
  for _, side in ipairs(glow.sides) do side:SetColorTexture(color[1], color[2], color[3], 1) end
  glow:ClearAllPoints()
  glow:Show()
end

local function dark()
  if glow then glow:Hide() end
end

-- Where Accept is ----------------------------------------------------------------

-- The game centres that window, or (older layout) hangs it from the top. Which
-- one it is shows from where the mouse was when you pressed Accept.
local function spots()
  local width, height = ns.SteamDeck.Width(), UIParent:GetHeight()
  return {
    center = { width / 2 - LEFT_OF_MIDDLE, height / 2 - DIALOG_HEIGHT / 2 + 27 },
    top = { width / 2 - LEFT_OF_MIDDLE, height - FROM_TOP - DIALOG_HEIGHT + 27 },
  }
end

local function mouse()
  local x, y = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  return x / scale - ns.SteamDeck.Aside(), y / scale
end

-- "X has changed their trade offer" adds two lines to that window, and its
-- buttons go down. The Trade button wears a warning sign then.
local CHANGED_DOWN = 16.4
local changedAfter = false     -- they changed it while the window was up

local function sign(region)
  if not region or not region.IsShown or not region:IsShown() then return false end
  local name = ""
  for _, read in ipairs({ "GetAtlas", "GetTexture", "GetDebugName", "GetText" }) do
    local ok, value = pcall(function() return region[read] and region[read](region) end)
    if ok and value and not (ns.IsSecret and ns.IsSecret(value)) then name = name .. " " .. string.lower(tostring(value)) end
  end
  return string.find(name, "warn", 1, true) ~= nil or string.find(name, "alert", 1, true) ~= nil
    or string.find(name, "caution", 1, true) ~= nil or string.find(name, "|t", 1, true) ~= nil
    or string.find(name, "|a", 1, true) ~= nil, name
end

local function offerChanged()
  local button = TradeFrameTradeButton
  if not button then return false end
  local ok, found = pcall(function()
    if sign(button) then return true end
    for _, region in ipairs({ button:GetRegions() }) do if sign(region) then return true end end
    for _, child in ipairs({ button:GetChildren() }) do
      if sign(child) then return true end
      for _, region in ipairs({ child:GetRegions() }) do if sign(region) then return true end end
    end
    for key, value in pairs(button) do
      if type(key) == "string" and type(value) == "table" and value.IsShown and value:IsShown() then
        key = string.lower(key)
        if string.find(key, "warn", 1, true) or string.find(key, "alert", 1, true) then return true end
      end
    end
    return false
  end)
  return ok and found or changedAfter
end

-- For the log: what the button wears, in case the sign goes by another name.
local function describe()
  local seen = {}
  pcall(function()
    for _, region in ipairs({ TradeFrameTradeButton:GetRegions() }) do
      local _, name = sign(region)
      if name and name ~= "" then seen[#seen + 1] = name end
    end
  end)
  return table.concat(seen, ";")
end

-- How high your clicks on Accept were. One is often off, the middle one of many
-- is right on the button.
local CLICKS = 15

local function clicks()
  local list = ns.db.global.acceptClicks
  if list then return list end
  list = {}
  for _, line in ipairs(ns.db.global.trace or {}) do
    local y = type(line) == "string" and string.match(line, "accept%-at | other | %-?%d+ | (%d+)")
    if y then list[#list + 1] = tonumber(y) + 0.5 end
  end
  while #list > CLICKS do table.remove(list, 1) end
  ns.db.global.acceptClicks = list
  return list
end

local function middle(list)
  if #list == 0 then return nil end
  local sorted = {}
  for i, y in ipairs(list) do sorted[i] = y end
  table.sort(sorted)
  local half = math.floor(#sorted / 2)
  return #sorted % 2 == 1 and sorted[half + 1] or (sorted[half] + sorted[half + 1]) / 2
end

-- Two clicks in a row far from the rest: the window is somewhere else now.
local function remember(y)
  local list = clicks()
  local usual = middle(list)
  local before = list[#list]
  if usual and before and math.abs(y - usual) > ACCEPT_HEIGHT and math.abs(before - usual) > ACCEPT_HEIGHT then
    wipe(list)
    list[1] = before
  end
  list[#list + 1] = y
  while #list > CLICKS do table.remove(list, 1) end
end

local function usualSpot()
  local known = ns.db.global.acceptSpot
  if type(known) == "table" then
    -- Your clicks are close to where the game puts it: then exactly there.
    for _, place in pairs(spots()) do
      if math.abs(known[1] - place[1]) <= ACCEPT_WIDTH / 2 + 10 and math.abs(known[2] - place[2]) <= 24 then
        -- Bigger fonts make that window taller, so its buttons are lower: when
        -- enough clicks agree on another height, they are right.
        local usual = middle(clicks())
        if profile().steamDeck and usual and #clicks() >= 4 and math.abs(usual - place[2]) > 6 then return place[1], usual end
        return place[1], place[2]
      end
    end
    -- Side to side the game always centres that window; only its height is
    -- learned from your clicks, which are never right in the middle.
    local x = ns.SteamDeck.Width() / 2 - LEFT_OF_MIDDLE
    if math.abs(known[1] - x) <= ACCEPT_WIDTH / 2 + 10 then return x, middle(clicks()) or known[2] end
    return known[1], known[2]
  end
  local place = spots()[known or "center"]
  return place[1], place[2]
end

-- Exactly as the game lays that window out (Blizzard_SecureTransferUI): in the
-- middle, as high as its texts, Accept 27 from the bottom. The same texts in the
-- same fonts and width are measured here. "Changed their trade offer" alone is
-- three lines on the Deck and pushed Accept from under the pointer.
local WINDOW, GAP, TEXT_WIDTH, ACCEPT_UP = 92, 8, 320, 27
local CLOSE = 12
local rulers = {}

local function tall(font, text)
  local ruler = rulers[font]
  if not ruler then
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetSize(TEXT_WIDTH, 10)
    holder:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", -100, 100)
    ruler = holder:CreateFontString(nil, "ARTWORK", font)
    ruler:SetWidth(TEXT_WIDTH)
    ruler:SetPoint("TOP")
    rulers[font] = ruler
  end
  ruler:SetText(text)
  return ruler:GetStringHeight()
end

local function warned()
  if C_TradeInfo and C_TradeInfo.ShouldShowTradeOfferWarning then return C_TradeInfo.ShouldShowTradeOfferWarning() == true end
  local icon = TradeFrameTradeButton and TradeFrameTradeButton.WarningIcon
  return icon ~= nil and icon:IsShown() == true
end

-- The game's own texts, for a client that does not give them to addons.
local ASK = "Are you sure you want to accept this trade?"
local CHANGED = "%s has changed their trade offer. Please ensure you are receiving the correct items and gold."
local GOLD = "Warning: Be wary of accepting gold from unknown or suspicious sources. If the provider is engaged in Real Money Transactions, you could put your account at risk of closure. Please see the following support article for more information: https://support.blizzard.com/help/article/379634"
local LINE = 13.6             -- one line of them on the Steam Deck, when it cannot be measured

local lastMeasure, trouble
local function size(font, text, lines)
  local ok, high = pcall(function()
    local value = tall(font, text)
    if ns.IsSecret(value) or value < 5 or value > 300 then error("height " .. (ns.IsSecret(value) and "secret" or tostring(value))) end
    return value + 0
  end)
  if ok then return high end
  if trouble ~= tostring(high) then
    trouble = tostring(high)
    note("not measured", font, trouble)
  end
  return lines * LINE
end

local function partner()
  local ok, who = pcall(function()
    local name = GetUnitName and GetUnitName("NPC") or UnitName("NPC")
    if name and not ns.IsSecret(name) then return name end
    local trade = ns.Trade:Current()
    return trade and trade.name
  end)
  return ok and who and not ns.IsSecret(who) and who or "Someone Someone"
end

local function measured()
  if not profile().steamDeck then return nil end
  local changed, gold = warned(), (GetTargetTradeMoney and GetTargetTradeMoney() or 0) > 0
  local high, more = WINDOW + size("GameFontHighlight", TRADE_ACCEPT_CONFIRMATION or ASK, 1), 0
  if changed then more = GAP + size("GameFontRed", string.format(TRADE_WARNING_CHANGED_OFFER or CHANGED, partner()), 3) end
  if gold then high = high + GAP + size("GameFontNormal", TRADE_RMT_WARNING or GOLD, 8) end
  local y = UIParent:GetHeight() / 2 - high / 2 + ACCEPT_UP
  -- Where it was in all the trades that worked, unless the fonts are others now.
  local _, usual = usualSpot()
  if gold and usual and math.abs(usual - CHANGED_DOWN - y) <= CLOSE then y = usual - CHANGED_DOWN end
  local line = math.floor(high) .. "+" .. math.floor(more) .. " accept " .. math.floor(y - more / 2)
    .. (changed and " changed" or "") .. (gold and " gold" or "")
  if line ~= lastMeasure then
    lastMeasure = line
    note("window", line)
  end
  return ns.SteamDeck.Width() / 2 - LEFT_OF_MIDDLE, y - more / 2
end

-- Does that window say "has changed their trade offer" too? The game knows. The
-- signs on the Trade button are only read where it does not say.
local function longer()
  local button = TradeFrameTradeButton
  if C_TradeInfo and C_TradeInfo.ShouldShowTradeOfferWarning or button and button.WarningIcon then
    local ok, changed = pcall(warned)
    if ok and not ns.IsSecret(changed) then return changed end
  end
  return offerChanged()
end

local function spot()
  local ok, exactX, exactY = pcall(measured)
  if ok and exactX then return exactX, exactY end
  if not ok and trouble ~= tostring(exactX) then
    trouble = tostring(exactX)
    note("spot", trouble)
  end
  local x, y = usualSpot()
  if longer() then y = y - CHANGED_DOWN end
  return x, y
end

TradeGuide.Spot = spot

local function learn()
  local x, y = mouse()
  if longer() then y = y + CHANGED_DOWN end
  for name, place in pairs(spots()) do
    if math.abs(x - place[1]) <= ACCEPT_WIDTH / 2 + 6 and math.abs(y - place[2]) <= ACCEPT_HEIGHT / 2 + 14 then
      ns.db.global.acceptSpot = name
      note("accept-at", name, math.floor(x), math.floor(y))
      return
    end
  end
  if math.abs(x - (ns.SteamDeck.Width() / 2 - LEFT_OF_MIDDLE)) > ACCEPT_WIDTH / 2 + 10 then
    note("accept-at", "not there", math.floor(x), math.floor(y))
    return
  end
  remember(y)
  -- Somewhere else: only believed when it is seen twice.
  local last = ns.db.global.acceptSeen
  if last and math.abs(x - last[1]) <= ACCEPT_WIDTH / 2 and math.abs(y - last[2]) <= ACCEPT_HEIGHT then
    ns.db.global.acceptSpot = { x, y }
  end
  ns.db.global.acceptSeen = { x, y }
  note("accept-at", "other", math.floor(x), math.floor(y))
end

-- The trade window ----------------------------------------------------------------

local function sendHome()
  if not home or InCombatLockdown() then return end
  local frame, back = TradeFrame, home
  home = nil
  frame:SetFrameStrata(back.strata)
  frame:ClearAllPoints()
  for _, point in ipairs(back) do frame:SetPoint(unpack(point, 1, 5)) end
  if #back == 0 then frame:SetPoint("CENTER") end
end

local function bringHere()
  if not profile().tradeSpot or profile().steamDeck or InCombatLockdown() then return end
  local frame, button = TradeFrame, TradeFrameTradeButton
  if not frame or not button or not frame:IsVisible() then return end
  local bx, by = button:GetCenter()
  local left, bottom = frame:GetLeft(), frame:GetBottom()
  if not bx or not left then return end
  if not home then
    home = { strata = frame:GetFrameStrata() }
    for i = 1, frame:GetNumPoints() do home[i] = { frame:GetPoint(i) } end
  end
  local x, y = spot()
  local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
  frame:ClearAllPoints()
  frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale - (bx - left), y / scale - (by - bottom))
  -- Above the Accept window, or the second click would land on that one.
  frame:SetFrameStrata("FULLSCREEN_DIALOG")
end

-- Not a copper in it yet from someone who has to pay: the game takes Trade at
-- once then, without asking, and what you put in would go for nothing.
local function nothingYet()
  if profile().steamDeck then return false end
  local ok, short, offered = pcall(ns.Trade.Underpaid, ns.Trade)
  return ok and short == true and (offered or 0) <= 0
end

local function showTrade()
  if nothingYet() then return dark() end
  if not TradeFrameTradeButton or not TradeFrameTradeButton:IsVisible() then return dark() end
  bringHere()
  if not profile().tradeGuide then return end
  light(COLOR)
  glow:SetPoint("TOPLEFT", TradeFrameTradeButton, "TOPLEFT", -5, 5)
  glow:SetPoint("BOTTOMRIGHT", TradeFrameTradeButton, "BOTTOMRIGHT", 5, -5)
end

-- Nothing to give them yet: the wheel first.
local function showWheel()
  local wheel = PortalShopV2CastButton
  if not profile().tradeGuide or not wheel or not wheel:IsVisible() then return end
  light(COLOR)
  glow:SetPoint("TOPLEFT", wheel, "TOPLEFT", -5, 5)
  glow:SetPoint("BOTTOMRIGHT", wheel, "BOTTOMRIGHT", 5, -5)
end

local function showAccept()
  sendHome()
  if not profile().tradeGuide then return end
  local x, y = spot()
  light(READY)
  glow:SetSize(ACCEPT_WIDTH + MARGIN, ACCEPT_HEIGHT + MARGIN)
  glow:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x + ns.SteamDeck.Middle(), y)
end

-- The Accept window has just moved: its frame goes with it.
function TradeGuide.Follow()
  if glow and glow:IsShown() and presses ~= 0 then showAccept() end
end

-- Steam Deck: an A next to Accept once the pointer really is on it. That window
-- cannot show one itself.
local badge
function TradeGuide:Ready(shown)
  if not shown then
    if badge then badge:Hide() end
    return
  end
  if not badge then
    badge = CreateFrame("Frame", nil, UIParent)
    badge:SetFrameStrata("TOOLTIP")
    badge.portalShopAccept = true
    badge:EnableMouse(false)
    badge:SetSize(30, 30)
    -- The same picture ConsolePort puts on the Trade button.
    local ok, icon, atlas = pcall(function()
      return ConsolePort:GetData()("Gamepad/Active"):GetIconForButton("PAD1", 64)
    end)
    if ok and icon then
      local picture = badge:CreateTexture(nil, "ARTWORK")
      picture:SetAllPoints()
      if atlas then picture:SetAtlas(icon) else picture:SetTexture(icon) end
    else
      ns.UI.Dot(badge, 30, "ARTWORK", ns.UI.C.good):SetPoint("CENTER")
      local letter = ns.UI.Title(badge, 20, ns.UI.C.ground, "CENTER")
      letter:SetPoint("CENTER")
      letter:SetText("A")
    end
  end
  local x, y = spot()
  badge:ClearAllPoints()
  badge:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", x + ns.SteamDeck.Middle() - ACCEPT_WIDTH / 2 - 8, y)
  badge:Show()
end

-- What the game says ----------------------------------------------------------------

function TradeGuide:TRADE_SHOW()
  round, presses, home, changedAfter = round + 1, 0, nil, false
  local mine, tries, wheel = round, 0, false
  local function start()
    if mine ~= round or presses ~= 0 then return end
    local short = ns.Dispense and ns.Dispense:Short() or false
    if short ~= wheel then
      wheel = short
      if short then showWheel() else dark() end
    end
    if not short then tries = tries + 1 end
    -- Food and water first: a click before they are in would not count.
    if tries < 60 and ns.Dispense and ns.Dispense:Filling() then return C_Timer.After(0.1, start) end
    showTrade()
  end
  C_Timer.After(SETTLE, start)
end

function TradeGuide:Confirm()
  note("button", longer() and "changed" or "same", offerChanged() and "sign" or "no sign", describe())
  presses, confirmAt = presses + 1, GetTime()
  if presses >= 2 then return showAccept() end
  local mine = round
  C_Timer.After(COUNTDOWN, function() if mine == round and presses == 1 then showAccept() end end)
end

-- They changed the offer, or you pressed Cancel: from the start, and a moment
-- later, so a fast third click does not take a new offer unseen.
function TradeGuide:Again()
  presses = 0
  dark()
  sendHome()
  local mine = round
  C_Timer.After(CALM, function() if mine == round and presses == 0 then showTrade() end end)
end

-- The window also goes when Accept was pressed: that is no new start.
function TradeGuide:Gone()
  -- Not your Accept: mostly a new offer from them, and the window says so.
  if presses ~= -1 then
    changedAfter = true
    self:Again()
  end
end

function TradeGuide:TRADE_ACCEPT_UPDATE(_, mine)
  if mine == 1 then
    -- Only a click on Accept in this very trade. With no gold in it Trade counts
    -- at once and no Accept window comes: that click was on Trade.
    if presses >= 1 and GetTime() - confirmAt < 30 then pcall(learn) end
    presses = -1
    dark()
    sendHome()
  elseif presses == -1 then
    self:Again()
  end
end

-- The gold is in (or out again): Trade lights up only now.
function TradeGuide:TRADE_MONEY_CHANGED()
  if presses ~= 0 then return end
  local mine = round
  C_Timer.After(SETTLE, function()
    if mine ~= round or presses ~= 0 or ns.Dispense and (ns.Dispense:Short() or ns.Dispense:Filling()) then return end
    showTrade()
  end)
end

function TradeGuide:TRADE_CLOSED()
  round, presses = round + 1, 0
  dark()
  sendHome()
end

-- Places learned from clicks on Trade: that window is always in the middle, so
-- anything far to the side was never Accept.
local function forgetWrong()
  local global = ns.db.global
  local middleX = ns.SteamDeck.Width() / 2 - LEFT_OF_MIDDLE
  local function off(place)
    return type(place) == "table" and math.abs((place[1] or 0) - middleX) > ACCEPT_WIDTH / 2 + 10
  end
  if not off(global.acceptSpot) and not off(global.acceptSeen) then return end
  if off(global.acceptSpot) then global.acceptSpot = nil end
  global.acceptSeen = nil
  global.acceptClicks = {}
  note("accept-at", "forgot a wrong place")
end

function TradeGuide:OnEnable()
  self:RegisterEvent("TRADE_SHOW")
  self:RegisterEvent("TRADE_ACCEPT_UPDATE")
  self:RegisterEvent("TRADE_CLOSED")
  self:RegisterEvent("TRADE_MONEY_CHANGED")
  forgetWrong()
  pcall(self.RegisterEvent, self, "SECURE_TRANSFER_CONFIRM_TRADE_ACCEPT", "Confirm")
  pcall(self.RegisterEvent, self, "SECURE_TRANSFER_CANCEL", "Gone")
end
