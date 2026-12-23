local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

local Floaters = ns.addon:NewModule("Floaters", "AceEvent-3.0", "AceTimer-3.0")
ns.Floaters = Floaters

local LIFE = 3
local RISE = 64
local FADE_IN = 0.15
local FADE_OUT = 0.9
local LIMIT = 4
local WIDTH, HEIGHT = 260, 76
local AMOUNT_SIZE = 34
local NAME_SIZE = 15
local LABEL_SIZE = 10
local ICON = 14
local ICON_GAP = 5
local LIFT = 10
local SPREAD = { 0, -72, 72, -36, 36 }
local FALLBACK_Y = 160

local active, spare = {}, {}
local turn = 0

local function outlined(parent, size, justify)
  local text = UI.Title(parent, size, C.text, justify)
  text:SetFont(UI.TITLE_FONT, size, "OUTLINE")
  return text
end

local function money(copper)
  return ns.Money.Text(ns.Money.FloorSilver(copper))
end

local function classColor(class)
  local color = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
  if not color then return C.text end
  return { color.r, color.g, color.b }
end

local function cityIcon(key)
  local portal = key and ns.Portals:Get(key)
  return portal and ns.SpellIcon(portal.spell) or nil
end

local function build()
  local float = CreateFrame("Frame", nil, UIParent)
  float:SetSize(WIDTH, HEIGHT)
  float:SetFrameStrata("HIGH")
  UI.Lift(float, 400)
  float:EnableMouse(false)
  float.amount = outlined(float, AMOUNT_SIZE, "CENTER")
  float.amount:SetPoint("TOP", 0, 0)
  float.line = CreateFrame("Frame", nil, float)
  float.line:SetSize(WIDTH, NAME_SIZE + 4)
  float.line:SetPoint("TOP", float.amount, "BOTTOM", 0, -2)
  float.icon = UI.Icon(float.line, ICON)
  float.name = outlined(float.line, NAME_SIZE)
  float.label = outlined(float, LABEL_SIZE, "CENTER")
  float.label:SetPoint("TOP", float.line, "BOTTOM", 0, -1)
  local motion = float:CreateAnimationGroup()
  local rise = motion:CreateAnimation("Translation")
  rise:SetOffset(0, RISE)
  rise:SetDuration(LIFE)
  rise:SetSmoothing("OUT")
  local appear = motion:CreateAnimation("Alpha")
  appear:SetFromAlpha(0)
  appear:SetToAlpha(1)
  appear:SetDuration(FADE_IN)
  local vanish = motion:CreateAnimation("Alpha")
  vanish:SetFromAlpha(1)
  vanish:SetToAlpha(0)
  vanish:SetStartDelay(LIFE - FADE_OUT)
  vanish:SetDuration(FADE_OUT)
  float.motion = motion
  float:Hide()
  return float
end

local function release(float)
  for i = #active, 1, -1 do
    if active[i] == float then table.remove(active, i) end
  end
  if float.timer then Floaters:CancelTimer(float.timer) end
  float.timer = nil
  float.motion:Stop()
  float:Hide()
  spare[#spare + 1] = float
end

local function anchor(float)
  turn = turn % #SPREAD + 1
  float:ClearAllPoints()
  local window = ns.MainWindow:Frame()
  if window and window:IsShown() then
    float:SetPoint("BOTTOM", window, "TOP", SPREAD[turn], LIFT)
  else
    float:SetPoint("CENTER", UIParent, "CENTER", SPREAD[turn], FALLBACK_Y)
  end
end

local function layoutLine(float, hasIcon)
  local width = float.name:GetStringWidth() or 0
  local room = hasIcon and ICON + ICON_GAP or 0
  float.icon:SetShown(hasIcon)
  float.icon:ClearAllPoints()
  float.icon:SetPoint("LEFT", float.line, "CENTER", -(width + room) / 2, 0)
  float.name:ClearAllPoints()
  float.name:SetPoint("LEFT", float.line, "CENTER", -(width + room) / 2 + room, 0)
end

function Floaters:Show(spec)
  if ns.db.profile.floaters == false then return nil end
  if #active >= LIMIT then release(active[1]) end
  local float = table.remove(spare) or build()
  float.amount:SetText(spec.amount)
  UI.Color(float.amount, spec.color)
  float.name:SetText(spec.name)
  UI.Color(float.name, spec.nameColor or C.text)
  float.icon:SetTexture(spec.icon)
  layoutLine(float, spec.icon ~= nil)
  float.label:SetText(UI.Upper(spec.label or ""))
  UI.Color(float.label, spec.color)
  anchor(float)
  float:Show()
  float.motion:Stop()
  float.motion:Play()
  active[#active + 1] = float
  float.timer = self:ScheduleTimer(function() release(float) end, LIFE)
  return float
end

function Floaters:Active()
  return active
end

function Floaters:Sold(_, customer, tip)
  if (customer.paid or 0) <= 0 then return end
  local label = L["Paid"]
  if ns.TipsOnly() then
    label = L["Tip"]
  elseif (tip or 0) > 0 then
    label = string.format(L["Paid, %s tip"], money(tip))
  end
  self:Show({
    amount = "+" .. money(customer.paid), color = C.good, label = label,
    name = customer.name, nameColor = classColor(customer.class), icon = cityIcon(customer.dest),
  })
end

function Floaters:Returned(_, customer, visit)
  self:Show({
    amount = string.format(L["%s visit"], UI.Ordinal(visit)), color = C.accent, label = L["Regular"],
    name = customer.name, nameColor = classColor(customer.class), icon = cityIcon(customer.dest),
  })
end

function Floaters:Caught(_, customer, portal, owed)
  self:Show({
    amount = (owed or 0) > 0 and "-" .. money(owed) or L["Unpaid"], color = C.bad,
    label = L["Took the portal, blocked"],
    name = customer.name, nameColor = classColor(customer.class), icon = portal and ns.SpellIcon(portal.spell),
  })
end

function Floaters:OnEnable()
  self:RegisterMessage(ns.SOLD, "Sold")
  self:RegisterMessage(ns.RETURNED, "Returned")
  self:RegisterMessage(ns.CAUGHT, "Caught")
end
