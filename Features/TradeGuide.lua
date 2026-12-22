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
local ACCEPT_WIDTH, ACCEPT_HEIGHT = 120, 22
local DIALOG_HEIGHT = 104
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
  local width, height = UIParent:GetSize()
  return {
    center = { width / 2 - 68, height / 2 - DIALOG_HEIGHT / 2 + 27 },
    top = { width / 2 - 68, height - FROM_TOP - DIALOG_HEIGHT + 27 },
  }
end

local function mouse()
  local x, y = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  return x / scale, y / scale
end

local function spot()
  local known = ns.db.global.acceptSpot
  if type(known) == "table" then return known[1], known[2] end
  local place = spots()[known or "center"]
  return place[1], place[2]
end

local function learn()
  local x, y = mouse()
  for name, place in pairs(spots()) do
    if math.abs(x - place[1]) <= ACCEPT_WIDTH / 2 + 6 and math.abs(y - place[2]) <= ACCEPT_HEIGHT / 2 + 14 then
      ns.db.global.acceptSpot = name
      note("accept-at", name, math.floor(x), math.floor(y))
      return
    end
  end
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

local function showTrade()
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
  glow:SetSize(ACCEPT_WIDTH + 12, ACCEPT_HEIGHT + 12)
  glow:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
end

-- What the game says ----------------------------------------------------------------

function TradeGuide:TRADE_SHOW()
  round, presses, home = round + 1, 0, nil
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
  if presses ~= -1 then self:Again() end
end

function TradeGuide:TRADE_ACCEPT_UPDATE(_, mine)
  if mine == 1 then
    if GetTime() - confirmAt < 30 then pcall(learn) end
    presses = -1
    dark()
    sendHome()
  elseif presses == -1 then
    self:Again()
  end
end

function TradeGuide:TRADE_CLOSED()
  round, presses = round + 1, 0
  dark()
  sendHome()
end

function TradeGuide:OnEnable()
  self:RegisterEvent("TRADE_SHOW")
  self:RegisterEvent("TRADE_ACCEPT_UPDATE")
  self:RegisterEvent("TRADE_CLOSED")
  pcall(self.RegisterEvent, self, "SECURE_TRANSFER_CONFIRM_TRADE_ACCEPT", "Confirm")
  pcall(self.RegisterEvent, self, "SECURE_TRANSFER_CANCEL", "Gone")
end
