local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Stats = ns.Stats

local Kit = {}
UI.EarningsKit = Kit

Kit.WIDTH = ns.Hub.BODY_WIDTH
Kit.HEIGHT = ns.Hub.BODY_HEIGHT
Kit.PAD = 14
Kit.CHART_Y = 50
Kit.CHART_H = 176
Kit.DETAIL_Y = Kit.CHART_Y + Kit.CHART_H + 6
Kit.DETAIL_H = Kit.HEIGHT - Kit.DETAIL_Y
Kit.DAY_Y = 176
Kit.DAY_H = Kit.DETAIL_H - Kit.DAY_Y - 16
Kit.SIDE_W = 300
Kit.DAY_W = Kit.WIDTH - Kit.PAD * 2 - Kit.SIDE_W - 24

Kit.INK = {
  bar = { 0.23, 0.35, 0.47 },
  barToday = { 0.31, 0.46, 0.62 },
  barPicked = C.accent,
  cap = C.accent,
  capToday = { 0.75, 0.87, 1 },
  capPicked = { 0.9, 0.95, 1 },
  grid = { 0.11, 0.12, 0.15 },
  base = { 0.2, 0.21, 0.26 },
  dash = { 0.36, 0.38, 0.44 },
  panel = { 0.045, 0.05, 0.07 },
  tip = { 0.14, 0.15, 0.19 },
  rug = { 0.29, 0.31, 0.36 },
  picked = { 0.11, 0.15, 0.2 },
  live = { 0.07, 0.19, 0.12 },
  closed = { 0.23, 0.24, 0.29 },
}

local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
  "November", "December" }

function Kit.Width(text)
  return text:GetStringWidth() or 0
end

function Kit.Weekday(wday) return L[WEEKDAYS[wday]] end
function Kit.MonthName(month) return L[MONTHS[month]] end

function Kit.LongDate(stamp)
  local _, month, day, wday = Stats.DateParts(stamp)
  return string.format(L["%s %d %s"], Kit.Weekday(wday), day, Kit.MonthName(month))
end

function Kit.ShortDate(stamp)
  local _, month, day, wday = Stats.DateParts(stamp)
  local weekday, monthName = Kit.Weekday(wday), Kit.MonthName(month)
  return string.format(L["%s %d %s"], string.sub(weekday, 1, 3), day, string.sub(monthName, 1, 3))
end

local COUNT = { water = L["%d water"], food = L["%d food"] }

function Kit.CityName(key)
  if key == Stats.SUPPLY then return L["Food & water"] end
  local portal = ns.PortalByKey(key)
  return portal and portal.name or L["No city"]
end

function Kit.SaleName(sale)
  if not Stats.IsSupply(sale) then return Kit.CityName(sale.city) end
  local parts = {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if (sale[kind] or 0) > 0 then parts[#parts + 1] = string.format(COUNT[kind], sale[kind]) end
  end
  return #parts > 0 and table.concat(parts, " + ") or L["Food & water"]
end

function Kit.SaleWho(sale)
  return sale.name or Kit.SaleName(sale)
end

function Kit.SaleIcon(sale)
  if Stats.IsSupply(sale) then return ns.ItemIcon(sale.item) or UI.UNKNOWN_ICON end
  local portal = ns.PortalByKey(sale.city)
  return portal and ns.SpellIcon(portal.spell) or UI.UNKNOWN_ICON
end

local function axisCoins(copper)
  if copper <= 0 then return "0" end
  return UI.Coins(copper, 10)
end

function Kit.DrawGrid(grid, labels, parent, left, right, top, step, yOf, labelRight)
  local value = 0
  while value <= top do
    local line = grid.Get()
    UI.Place(line, parent, left, yOf(value), right - left, 1)
    UI.Paint(line, value == 0 and Kit.INK.base or Kit.INK.grid)
    local label = labels.Get()
    label:SetJustifyH("RIGHT")
    label:SetWidth(labelRight)
    label:ClearAllPoints()
    label:SetPoint("RIGHT", parent, "TOPLEFT", labelRight, -yOf(value))
    label:SetText(axisCoins(value))
    value = value + step
  end
end

function Kit.TooltipBox(parent, titleSize, valueSize, valueY)
  local box = CreateFrame("Frame", nil, parent)
  box:SetFrameStrata("TOOLTIP")
  box.bg = UI.Box(box)
  box.bg:SetColor(Kit.INK.tip)
  box.title = UI.Label(box, titleSize, C.soft)
  box.title:SetPoint("TOPLEFT", 12, -8)
  box.value = UI.Title(box, valueSize, C.text)
  box.value:SetPoint("TOPLEFT", 12, valueY)
  box:Hide()
  return box
end
