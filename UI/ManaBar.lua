local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

-- Your mana under the wheel: how much, how many percent, and two marks: what a
-- portal takes and what a stack of water takes. The game draws the fill and the
-- numbers itself, because it does not tell an addon how much there is.

local ManaBar = ns.addon:NewModule("ManaBar", "AceEvent-3.0")
ns.ManaBar = ManaBar

local BAR = 28               -- the bronze tube, its glass is a little lower
local LABELS = 16
ManaBar.HEIGHT = BAR + LABELS + 2
local EDGE = 4               -- from the outside of the tube to the glass
local CAP = 11               -- the ends of the tube, never stretched
local MEDIA = ns.MEDIA .. "media\\"

local FILL = { 0.16, 0.42, 0.85 }
local LOW = { 0.75, 0.24, 0.2 }
local PORTAL, STACK = { 1, 1, 1 }, { 0.98, 0.79, 0.3 }
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ICON = BAR + LABELS - 2
local SIDE = ICON + 8        -- Evocation, right of the bar
local NEAR = 44              -- labels closer than this go into one

local box, bar, number, percent, portalMark, stackMark, evoke, flow, shine

-- Evocation: in colour when it is ready, grey with the time left when it is not.
local function showEvocation()
  local left = ns.Mana.EvocationLeft()
  evoke:SetShown(left ~= nil)
  if not left then return end
  local ready = left <= 0
  evoke.art:SetTexture(ns.SpellIcon(ns.Mana.EvocationSpell()))
  evoke.art:SetDesaturated(not ready)
  evoke.art:SetAlpha(ready and 1 or 0.45)
  UI.Tint(evoke.edge, ready and C.good or C.edge)
  left = math.ceil(left)
  evoke.time:SetText(ready and "" or left >= 60 and string.format("%d:%02d", math.floor(left / 60), left % 60)
    or tostring(left))
end

local function buildEvocation()
  evoke = CreateFrame("Frame", nil, box)
  evoke:SetSize(ICON, ICON)
  evoke:SetPoint("TOPRIGHT")
  evoke:EnableMouse(true)
  evoke.art = UI.CircleIcon(evoke, ICON * 0.66)
  evoke.art:SetPoint("CENTER")
  evoke.edge = evoke:CreateTexture(nil, "ARTWORK", nil, 2)
  evoke.edge:SetTexture(UI.RING)
  evoke.edge:SetSize(ICON * 0.9, ICON * 0.9)
  evoke.edge:SetPoint("CENTER")
  local metal = evoke:CreateTexture(nil, "ARTWORK", nil, 3)
  metal:SetTexture(MEDIA .. "bronzering")
  metal:SetSize(ICON * 1.4, ICON * 1.4)
  metal:SetPoint("CENTER")
  evoke.time = UI.Title(evoke, 14, C.text, "CENTER")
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
local function newMark(color, text, picture)
  local mark = CreateFrame("StatusBar", nil, bar)
  mark:SetAllPoints(bar)
  mark:SetStatusBarTexture(WHITE)
  mark:SetStatusBarColor(1, 1, 1, 0)
  mark:SetFrameLevel(bar:GetFrameLevel() + 6)
  local place = mark:GetStatusBarTexture()
  local shade = mark:CreateTexture(nil, "ARTWORK")
  shade:SetPoint("TOP", place, "TOPRIGHT", 0, 0)
  shade:SetPoint("BOTTOM", place, "BOTTOMRIGHT", 0, 0)
  shade:SetWidth(4)
  UI.Paint(shade, { 0, 0, 0 }, 0.45)
  mark.line = mark:CreateTexture(nil, "OVERLAY")
  mark.line:SetPoint("TOP", place, "TOPRIGHT", 0, 0)
  mark.line:SetPoint("BOTTOM", place, "BOTTOMRIGHT", 0, 0)
  mark.line:SetWidth(2)
  UI.Paint(mark.line, color)
  -- A red stone on the edge of the tube, and what it is for under it.
  mark.gem = mark:CreateTexture(nil, "OVERLAY", nil, 1)
  mark.gem:SetTexture(MEDIA .. "rule")
  mark.gem:SetTexCoord(0.475, 0.525, 0.12, 0.88)
  mark.gem:SetSize(9, 9)
  mark.gem:SetPoint("CENTER", place, "TOPRIGHT", 0, 2)
  mark.picture = mark:CreateTexture(nil, "OVERLAY", nil, 2)
  mark.picture:SetTexture(MEDIA .. "tabs")
  mark.picture:SetTexCoord(picture / 8, (picture + 1) / 8, 0, 1)
  mark.picture:SetSize(ns.small and 15 or 17, ns.small and 15 or 17)
  mark.picture:SetPoint("TOP", place, "BOTTOMRIGHT", 0, -1)
  mark.label = UI.Title(mark, ns.small and 10 or 11, color)
  mark.label:SetText(UI.Upper(text))
  mark.color = color
  return mark
end

local function buildTube(width)
  local tube = CreateFrame("Frame", nil, box)
  tube:SetPoint("TOPLEFT")
  tube:SetSize(width, BAR)
  tube:SetFrameLevel(bar:GetFrameLevel() + 3)
  local glass = tube:CreateTexture(nil, "BACKGROUND")
  glass:SetTexture(MEDIA .. "glass")
  glass:SetAllPoints(bar)
  local function piece(from, to)
    local texture = tube:CreateTexture(nil, "ARTWORK")
    texture:SetTexture(MEDIA .. "tube")
    texture:SetTexCoord(from, to, 0, 1)
    return texture
  end
  local left, middle, right = piece(0, 0.1), piece(0.1, 0.9), piece(0.9, 1)
  left:SetPoint("TOPLEFT")
  left:SetSize(CAP, BAR)
  right:SetPoint("TOPRIGHT")
  right:SetSize(CAP, BAR)
  middle:SetPoint("TOPLEFT", CAP, 0)
  middle:SetPoint("BOTTOMRIGHT", -CAP, 0)
end

-- The mana moves a little in its tube, and its end glows.
local function buildFlow()
  local fill = bar:GetStatusBarTexture()
  flow = bar:CreateTexture(nil, "ARTWORK", nil, 3)
  flow:SetTexture(MEDIA .. "flow")
  flow:SetAllPoints(fill)
  flow:SetBlendMode("ADD")
  flow:SetTexCoord(0, 0.5, 0, 1)
  UI.Tint(flow, { 0.55, 0.8, 1 }, 0.4)
  shine = bar:CreateTexture(nil, "ARTWORK", nil, 4)
  shine:SetTexture(UI.GLOW)
  shine:SetBlendMode("ADD")
  shine:SetSize(12, BAR * 1.4)
  shine:SetPoint("CENTER", fill, "RIGHT", -4, 0)
  UI.Tint(shine, { 0.6, 0.85, 1 }, 0.9)
  local at = 0
  bar:SetScript("OnUpdate", function(_, elapsed)
    if ns.db.profile.gateMotion == false then return end
    at = (at + elapsed * 0.045) % 0.5
    flow:SetTexCoord(0.5 - at, 1 - at, 0, 1)
  end)
end

function ManaBar.Build(parent, width)
  box = CreateFrame("Frame", nil, parent)
  box:SetSize(width, ManaBar.HEIGHT)
  box:EnableMouse(true)
  bar = CreateFrame("StatusBar", nil, box)
  bar:SetPoint("TOPLEFT", EDGE, -EDGE)
  bar:SetSize(width - SIDE - EDGE * 2, BAR - EDGE * 2)
  bar:SetStatusBarTexture(WHITE)
  bar:SetStatusBarColor(FILL[1], FILL[2], FILL[3], 1)
  local well = bar:CreateTexture(nil, "BACKGROUND")
  well:SetAllPoints()
  UI.Paint(well, { 0.03, 0.035, 0.06 })
  buildFlow()
  buildTube(width - SIDE)
  local over = CreateFrame("Frame", nil, bar)
  over:SetAllPoints(bar)
  over:SetFrameLevel(bar:GetFrameLevel() + 7)
  number = UI.Title(over, 15, C.text)
  number:SetPoint("RIGHT", -58, 0)
  number:SetShadowOffset(1, -1)
  percent = UI.Title(over, 15, C.text, "RIGHT")
  percent:SetPoint("RIGHT", -7, 0)
  percent:SetShadowOffset(1, -1)
  portalMark = newMark(PORTAL, L["Portal"], 1)
  stackMark = newMark(STACK, L["Stack"], 2)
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
    if close and (mark == portalMark) == portalFirst then
      mark.label:SetPoint("RIGHT", mark.picture, "LEFT", ns.small and 0 or -2, 0)
    else
      mark.label:SetPoint("LEFT", mark.picture, "RIGHT", 2, 0)
    end
  end
  stackMark.spell = water and water.spell
end

-- In colour when there is enough for it, grey and dull when there is not.
local function lightMark(mark, spell)
  local lacks = spell and ns.Mana.Lacks(spell)
  mark.picture:SetDesaturated(lacks == true)
  mark.picture:SetAlpha(lacks and 0.55 or 1)
  UI.Color(mark.label, lacks and C.faint or mark.color)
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
  flow:SetAlpha(portal and tint == LOW and 0.2 or 0.4)
  lightMark(portalMark, portal and portal.spell)
  lightMark(stackMark, stackMark.spell)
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
