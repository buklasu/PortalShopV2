local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Stats = ns.Stats
local Kit = UI.EarningsKit
local INK = Kit.INK
local Place = UI.Place

local DayChart = {}
Kit.DayChart = DayChart

local HOUR = Stats.HOUR
local DAY_W = Kit.DAY_W
local DAY_H = Kit.DAY_H
local DAY_LEFT = 44
local DAY_RIGHT = DAY_W - 10
local DAY_TOP = 10
local DAY_BASE = DAY_H - 38
local BAND_ALPHA = 0.035
local BAND_LIT = 0.12

local pieces = {}

local function pin(dot, x, y)
  dot:ClearAllPoints()
  dot:SetPoint("CENTER", pieces.chart, "TOPLEFT", x, -y)
end

local function showMark(mark)
  pieces.markRing:SetShown(mark ~= nil)
  pieces.markDot:SetShown(mark ~= nil)
  pieces.mark:SetShown(mark ~= nil)
  if not mark then return end
  pin(pieces.markRing, mark.x, mark.y)
  pin(pieces.markDot, mark.x, mark.y)
  local sale = mark.sale
  local who = sale.name and sale.name .. ", " or ""
  local line = date("%H:%M", sale.at) .. "  " .. who .. Kit.SaleName(sale) .. "  " .. UI.Coins(sale.gold or 0, 11)
  if (sale.tip or 0) > 0 then
    line = line .. UI.Colored(" " .. string.format(L["with %s tip"], UI.Coins(sale.tip, 11)), C.dim)
  end
  pieces.mark.title:SetText(line)
  pieces.mark.value:SetText(UI.Coins(mark.total, 13) .. UI.Colored(" " .. L["so far"], C.dim))
  local boxWidth = math.max(Kit.Width(pieces.mark.title), Kit.Width(pieces.mark.value)) + 24
  pieces.mark:SetSize(boxWidth, 46)
  local left = math.max(0, math.min(DAY_W - boxWidth, mark.x - boxWidth / 2))
  Place(pieces.mark, pieces.chart, left, math.max(-34, mark.y - 60))
end

local function nearestMark(chart)
  local marks = chart.marks
  if not marks or #marks == 0 then return nil end
  local scale = chart:GetEffectiveScale() or 1
  local cursor = GetCursorPosition()
  local left = chart:GetLeft()
  if not cursor or not left then return nil end
  local at = cursor / scale - left
  local best, distance
  for i, mark in ipairs(marks) do
    local gap = math.abs(mark.x - at)
    if not distance or gap < distance then best, distance = i, gap end
  end
  return best
end

local function hover(chart)
  local index = nearestMark(chart)
  if index == chart.hovered then return end
  chart.hovered = index
  local mark = index and chart.marks[index]
  pieces.cross:SetShown(mark ~= nil)
  if mark then Place(pieces.cross, chart, mark.x, DAY_TOP, 1, DAY_BASE - DAY_TOP) end
  showMark(mark)
end

local function watchMouse(chart, onToggle)
  chart:EnableMouse(true)
  chart:SetScript("OnEnter", function(self)
    self.hovered = nil
    self:SetScript("OnUpdate", hover)
  end)
  chart:SetScript("OnLeave", function(self)
    self:SetScript("OnUpdate", nil)
    self.hovered = nil
    pieces.cross:Hide()
    showMark(self.selected and self.marks and self.marks[self.selected])
  end)
  chart:SetScript("OnMouseUp", function(self)
    local index = nearestMark(self)
    if index then onToggle(index) end
  end)
end

function DayChart.Build(detail, onToggle)
  local chart = CreateFrame("Frame", nil, detail)
  Place(chart, detail, Kit.PAD, Kit.DAY_Y, DAY_W, DAY_H)
  pieces.chart = chart
  watchMouse(chart, onToggle)
  pieces.cross = chart:CreateTexture(nil, "ARTWORK", nil, -1)
  UI.Paint(pieces.cross, INK.dash)
  pieces.cross:Hide()
  pieces.bands = UI.Pool(function() return chart:CreateTexture(nil, "BACKGROUND", nil, 0) end)
  pieces.grid = UI.Pool(function() return chart:CreateTexture(nil, "BACKGROUND", nil, 1) end)
  pieces.labels = UI.Pool(function() return UI.Label(chart, 12, C.dim) end)
  pieces.area = UI.Pool(function()
    local area = chart:CreateTexture(nil, "BORDER")
    UI.Paint(area, C.gold, 0.1)
    return area
  end)
  pieces.line = UI.Pool(function()
    local line = chart:CreateTexture(nil, "ARTWORK")
    UI.Paint(line, C.gold)
    return line
  end)
  pieces.rug = UI.Pool(function() return chart:CreateTexture(nil, "ARTWORK") end)
  pieces.endRing = UI.Dot(chart, 16, "OVERLAY", INK.panel)
  pieces.endDot = UI.Dot(chart, 12, "OVERLAY", C.gold)
  pieces.markRing = UI.Dot(chart, 16, "OVERLAY", INK.panel)
  pieces.markDot = UI.Dot(chart, 12, "OVERLAY", C.accent)
  pieces.endDot:SetDrawLayer("OVERLAY", 2)
  pieces.markDot:SetDrawLayer("OVERLAY", 2)
  pieces.mark = Kit.TooltipBox(chart, 13, 15, -25)
  pieces.mark:SetFrameLevel(chart:GetFrameLevel() + 5)
  pieces.mark:EnableMouse(false)
end

function DayChart.SetShown(shown)
  pieces.chart:SetShown(shown)
end

function DayChart.Clear()
  pieces.chart.marks = nil
  pieces.shiftBands = nil
  pieces.cross:Hide()
  for _, name in ipairs({ "bands", "grid", "labels", "area", "line", "rug" }) do pieces[name].Reset() end
  for _, name in ipairs({ "endRing", "endDot", "markRing", "markDot", "mark" }) do pieces[name]:Hide() end
end

local function hourLabels(from, to, xOf)
  local every = (to - from) > 5 * HOUR and 2 * HOUR or HOUR
  for stamp = from, to, every do
    local label = pieces.labels.Get()
    label:SetJustifyH("CENTER")
    label:SetWidth(50)
    label:ClearAllPoints()
    label:SetPoint("TOP", pieces.chart, "TOPLEFT", xOf(stamp), -(DAY_BASE + 22))
    label:SetText(date("%H:%M", stamp))
  end
end

local function drawSteps(sales, first, last, selected, xOf, yOf)
  local chart = pieces.chart
  local function horizontal(start, stop, height)
    local left, right = xOf(start), xOf(stop)
    if right - left < 1 then return end
    local y = yOf(height)
    Place(pieces.line.Get(), chart, left, y - 1, right - left + 1, 2)
    if height > 0 then Place(pieces.area.Get(), chart, left, y, right - left, DAY_BASE - y) end
  end
  local running, at = 0, first
  local marks = {}
  for i, sale in ipairs(sales) do
    horizontal(at, sale.at, running)
    local before = running
    running = running + (sale.gold or 0)
    local x = xOf(sale.at)
    Place(pieces.line.Get(), chart, x - 1, yOf(running), 2, yOf(before) - yOf(running) + 1)
    local tick = pieces.rug.Get()
    Place(tick, chart, x - 1, DAY_BASE + 6, 2, 8)
    UI.Paint(tick, selected == i and C.accent or INK.rug)
    marks[i] = { x = x, y = yOf(running), total = running, sale = sale }
    at = sale.at
  end
  horizontal(at, last, running)
  return marks, running
end

function DayChart.Highlight(index)
  for i, band in ipairs(pieces.shiftBands or {}) do
    if i == index then UI.Paint(band, C.accent, BAND_LIT) else UI.Paint(band, C.white, BAND_ALPHA) end
  end
end

local function drawBands(shifts, xOf)
  pieces.shiftBands = {}
  for i, shift in ipairs(shifts) do
    local left = math.max(DAY_LEFT, xOf(shift.from))
    local right = math.min(DAY_RIGHT, xOf(shift.to))
    local band = pieces.bands.Get()
    Place(band, pieces.chart, left, DAY_TOP, math.max(2, right - left), DAY_BASE - DAY_TOP)
    pieces.shiftBands[i] = band
  end
  DayChart.Highlight(nil)
end

function DayChart.Refresh(entry, selected, live, shifts)
  DayChart.Clear()
  local data = entry.data
  local first, last, from, to = Stats.DayRange(data, live, time())
  local step, top = Stats.Scale(Stats.SalesTotal(data.sales))
  local function xOf(stamp)
    return math.floor(DAY_LEFT + (stamp - from) / (to - from) * (DAY_RIGHT - DAY_LEFT) + 0.5)
  end
  local function yOf(value) return DAY_BASE - value / top * (DAY_BASE - DAY_TOP) end
  Kit.DrawGrid(pieces.grid, pieces.labels, pieces.chart, DAY_LEFT, DAY_RIGHT, top, step, yOf, DAY_LEFT - 8)
  hourLabels(from, to, xOf)
  drawBands(shifts or {}, xOf)
  local marks, running = drawSteps(data.sales, first, last, selected, xOf, yOf)
  pin(pieces.endRing, xOf(last), yOf(running))
  pin(pieces.endDot, xOf(last), yOf(running))
  pieces.endRing:Show()
  pieces.endDot:Show()
  pieces.chart.marks = marks
  pieces.chart.selected = selected
  showMark(selected and marks[selected])
end
