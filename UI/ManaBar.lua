local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

-- Your mana under the wheel: how much, how many percent, and two marks: what a
-- portal takes and what a stack of water takes. The game draws the fill and the
-- numbers itself, because it does not tell an addon how much there is.

local ManaBar = ns.addon:NewModule("ManaBar", "AceEvent-3.0")
ns.ManaBar = ManaBar

local BAR = 24
local LABELS = 14
ManaBar.HEIGHT = BAR + LABELS + 4

local FILL = { 0.16, 0.42, 0.85 }
local LOW = { 0.75, 0.24, 0.2 }
local PORTAL, STACK = { 1, 1, 1 }, { 0.98, 0.79, 0.3 }
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ICON = BAR + LABELS + 2
local SIDE = ICON + 8        -- Evocation, right of the bar
local NEAR = 44              -- labels closer than this go into one

local box, bar, number, percent, portalMark, stackMark, evoke

-- Evocation: in colour when it is ready, grey with the time left when it is not.
local function showEvocation()
  local left = ns.Mana.EvocationLeft()
  evoke:SetShown(left ~= nil)
  if not left then return end
  local ready = left <= 0
  evoke.art:SetTexture(ns.SpellIcon(ns.Mana.EvocationSpell()))
  evoke.art:SetDesaturated(not ready)
  evoke.art:SetAlpha(ready and 1 or 0.45)
  UI.Paint(evoke.edge, ready and C.good or C.edge)
  left = math.ceil(left)
  evoke.time:SetText(ready and "" or left >= 60 and string.format("%d:%02d", math.floor(left / 60), left % 60)
    or tostring(left))
end

local function buildEvocation()
  evoke = CreateFrame("Frame", nil, box)
  evoke:SetSize(ICON, ICON)
  evoke:SetPoint("TOPRIGHT")
  evoke:EnableMouse(true)
  evoke.edge = evoke:CreateTexture(nil, "BACKGROUND")
  evoke.edge:SetAllPoints()
  evoke.art = evoke:CreateTexture(nil, "ARTWORK")
  evoke.art:SetPoint("TOPLEFT", 2, -2)
  evoke.art:SetPoint("BOTTOMRIGHT", -2, 2)
  evoke.time = UI.Title(evoke, 15, C.text, "CENTER")
  evoke.time:SetPoint("CENTER")
  evoke.time:SetShadowOffset(1, -1)
  UI.Tooltip(evoke, L["Evocation"], L["Green edge: ready. Grey: the time until you can use it again."])
  local wait = 0
  evoke:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - elapsed
    if wait > 0 then return end
    wait = 0.25
    showEvocation()
  end)
  showEvocation()
end

function ManaBar.Shown()
  return ns.db.profile.manaBar ~= false and UnitPower ~= nil and UnitPowerMax ~= nil
end

-- A bar nobody sees whose end is the place for the mark: that works even where
-- the cost is kept from addons too.
local function newMark(color, text)
  local mark = CreateFrame("StatusBar", nil, bar)
  mark:SetAllPoints(bar)
  mark:SetStatusBarTexture(WHITE)
  mark:SetStatusBarColor(1, 1, 1, 0)
  mark:SetFrameLevel(bar:GetFrameLevel() + 2)
  mark.line = mark:CreateTexture(nil, "OVERLAY")
  mark.line:SetSize(2, BAR + 4)
  mark.line:SetPoint("TOP", mark:GetStatusBarTexture(), "TOPRIGHT", 0, 0)
  UI.Paint(mark.line, color)
  mark.label = UI.Title(mark, 11, color, "CENTER")
  mark.label:SetPoint("TOP", mark.line, "BOTTOM", 0, -1)
  mark.label:SetText(UI.Upper(text))
  return mark
end

function ManaBar.Build(parent, width)
  box = CreateFrame("Frame", nil, parent)
  box:SetSize(width, ManaBar.HEIGHT)
  box:EnableMouse(true)
  local back = UI.Box(box, "BACKGROUND")
  for _, part in ipairs(back.parts) do
    part:ClearAllPoints()
    part:SetPoint("TOPLEFT")
    part:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -SIDE, -BAR)
  end
  back:SetColor(C.surface)
  bar = CreateFrame("StatusBar", nil, box)
  bar:SetPoint("TOPLEFT")
  bar:SetSize(width - SIDE, BAR)
  bar:SetStatusBarTexture(WHITE)
  bar:SetStatusBarColor(FILL[1], FILL[2], FILL[3], 1)
  local over = CreateFrame("Frame", nil, bar)
  over:SetAllPoints(bar)
  over:SetFrameLevel(bar:GetFrameLevel() + 4)
  number = UI.Title(over, 16, C.text)
  number:SetPoint("RIGHT", -62, 0)
  number:SetShadowOffset(1, -1)
  percent = UI.Title(over, 16, C.text, "RIGHT")
  percent:SetPoint("RIGHT", -8, 0)
  percent:SetShadowOffset(1, -1)
  UI.MetalBar(bar, width - SIDE, BAR)
  portalMark = newMark(PORTAL, L["Portal"])
  stackMark = newMark(STACK, L["Stack"])
  buildEvocation()
  UI.Tooltip(box, L["Your mana"],
    L["White line: enough for a portal. Gold line: enough for a stack of your best water. Red: not enough for a portal."])
  return box
end

function ManaBar.Frame()
  return box
end

-- One cast makes 10 water or 20 food.
local function casts(entry)
  return entry.kind == "food" and 1 or 2
end

local function setMark(mark, cost, max)
  mark:SetShown(cost ~= nil)
  if cost == nil then return end
  mark:SetMinMaxValues(0, max)
  mark:SetValue(cost)
end

local function plain(value)
  return not ns.IsSecret(value) and type(value) == "number" and value or nil
end

function ManaBar:Marks()
  if not box then return end
  local max = UnitPowerMax("player", 0)
  local portal = ns.Portals:First()
  local cost = portal and ns.Mana.Cost(portal.spell) or nil
  local water = ns.Supplies:On() and ns.Conjured.Best("water", ns.UnitLevel("player"),
    function(entry) return ns.SpellKnown(entry.spell) end) or nil
  local stack = water and ns.Mana.Cost(water.spell) or nil
  if plain(stack) then stack = stack * casts(water) end
  setMark(portalMark, cost, max)
  setMark(stackMark, stack, max)
  -- Too close to read side by side: one goes left of its line, one right.
  local close = plain(max) and plain(cost) and plain(stack) and max > 0
    and math.abs(stack - cost) / max * bar:GetWidth() < NEAR
  local portalFirst = close and cost <= stack
  for _, mark in ipairs({ portalMark, stackMark }) do
    mark.label:ClearAllPoints()
    if not close then
      mark.label:SetPoint("TOP", mark.line, "BOTTOM", 0, -1)
    elseif (mark == portalMark) == portalFirst then
      mark.label:SetPoint("TOPRIGHT", mark.line, "BOTTOMRIGHT", 0, -1)
    else
      mark.label:SetPoint("TOPLEFT", mark.line, "BOTTOMLEFT", 0, -1)
    end
  end
end

function ManaBar:Refresh()
  if not box or not box:IsVisible() then return end
  local now, max = UnitPower("player", 0), UnitPowerMax("player", 0)
  bar:SetMinMaxValues(0, max)
  bar:SetValue(now)
  number:SetFormattedText("%d", now)
  local ok, share = pcall(UnitPowerPercent or function() end, "player", 0, false,
    CurveConstants and CurveConstants.ScaleTo100)
  if (not ok or share == nil) and plain(now) and plain(max) and max > 0 then share = now / max * 100 end
  if share ~= nil then percent:SetFormattedText("%.0f%%", share) else percent:SetText("") end
  local portal = ns.Portals:First()
  local tint = portal and ns.Mana.Lacks(portal.spell) and LOW or FILL
  bar:SetStatusBarColor(tint[1], tint[2], tint[3], 1)
  if not evoke:IsShown() then showEvocation() end
end

function ManaBar:OnPower(_, unit)
  if ns.IsSecret(unit) or unit ~= "player" then return end
  self:Refresh()
end

function ManaBar:OnEnable()
  self:RegisterEvent("UNIT_POWER_UPDATE", "OnPower")
  pcall(self.RegisterEvent, self, "UNIT_POWER_FREQUENT", "OnPower")
  self:RegisterEvent("UNIT_MAXPOWER", function() self:Refresh() self:Marks() end)
  self:RegisterMessage(ns.PORTALS_CHANGED, "Marks")
  self:RegisterMessage(ns.SETTINGS_CHANGED, "Marks")
end
