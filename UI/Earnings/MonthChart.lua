local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Stats = ns.Stats
local Kit = UI.EarningsKit
local INK = Kit.INK
local Place = UI.Place

local MonthChart = {}
Kit.MonthChart = MonthChart

local GUTTER = 44
local PLOT_W = Kit.WIDTH - Kit.PAD * 2 - GUTTER
local CHART_H = Kit.CHART_H
local BAR_TOP = 26
local BAR_BASE = CHART_H - 30
local BAR_SHARE = 0.6
local BAR_NARROW, BAR_WIDE = 6, 24
local BAR_MIN = 6
local CAP = 2
local DASH = 6
local DASH_GAP = 4
local MAX_DAYS = 31
local HOVER_BRIGHTEN = 1.3

local pieces = {}

local function showTip(entry, column, barHeight)
  local tip = pieces.tip
  tip.title:SetText(Kit.ShortDate(entry.stamp))
  local gold = Stats.GoldOf(entry)
  if gold > 0 then
    local count = string.format(L["%d portals"], entry.data.count or 0)
    tip.value:SetText(UI.Coins(gold, 13) .. UI.Colored("   " .. count, C.dim))
  else
    tip.value:SetText(UI.Colored(L["Closed"], C.dim))
  end
  tip:SetSize(math.max(Kit.Width(tip.title), Kit.Width(tip.value)) + 24, 50)
  tip:ClearAllPoints()
  tip:SetPoint("BOTTOM", column, "BOTTOM", 0, CHART_H - BAR_BASE + barHeight + 10)
  tip:Show()
end

local function buildColumn(onPick)
  local column = CreateFrame("Button", nil, pieces.chart)
  column:SetHeight(CHART_H)
  column.bar = CreateFrame("Frame", nil, column)
  column.bar:SetPoint("BOTTOM", column, "BOTTOM", 0, CHART_H - BAR_BASE)
  column.fill = UI.Box(column.bar, "ARTWORK")
  column.cap = column.bar:CreateTexture(nil, "OVERLAY")
  column.cap:SetPoint("TOPLEFT")
  column.cap:SetPoint("TOPRIGHT")
  column.cap:SetHeight(CAP)
  local marks = CreateFrame("Frame", nil, column)
  marks:SetAllPoints()
  column.closed = marks:CreateTexture(nil, "ARTWORK")
  column.closed:SetSize(8, 2)
  column.closed:SetPoint("BOTTOM", column, "BOTTOM", 0, CHART_H - BAR_BASE)
  UI.Paint(column.closed, INK.closed)
  column.number = UI.Title(marks, 13, C.dim, "CENTER")
  column.number:SetPoint("TOP", column, "TOP", 0, -(BAR_BASE + 9))
  column:SetScript("OnEnter", function(self)
    if not self.entry or self.entry.future then return end
    self.fill:SetColor(self.hoverColor)
    showTip(self.entry, self, self.barHeight)
  end)
  column:SetScript("OnLeave", function(self)
    if self.baseColor then self.fill:SetColor(self.baseColor) end
    pieces.tip:Hide()
  end)
  column:SetScript("OnClick", function(self)
    if self.entry and not self.entry.future then onPick(self.entry.key) end
  end)
  return column
end

local function buildAverage(chart)
  local average = CreateFrame("Frame", nil, chart)
  average:SetFrameLevel(chart:GetFrameLevel() + 5)
  average:SetSize(10, 18)
  average.bg = average:CreateTexture(nil, "BACKGROUND")
  average.bg:SetAllPoints()
  UI.Paint(average.bg, C.ground)
  average.text = UI.Label(average, 13, C.soft)
  average.text:SetPoint("RIGHT", 0, 0)
  return average
end

function MonthChart.Build(frame, onPick)
  local chart = CreateFrame("Frame", nil, frame)
  Place(chart, frame, Kit.PAD, Kit.CHART_Y, Kit.WIDTH - Kit.PAD * 2, CHART_H)
  pieces.chart = chart
  pieces.grid = UI.Pool(function() return chart:CreateTexture(nil, "BACKGROUND", nil, 1) end)
  pieces.gridLabels = UI.Pool(function() return UI.Label(chart, 13, C.dim, nil, "RIGHT") end)
  pieces.dashes = UI.Pool(function()
    local dash = chart:CreateTexture(nil, "BORDER")
    UI.Paint(dash, INK.dash)
    return dash
  end)
  pieces.plot = CreateFrame("Frame", nil, chart)
  Place(pieces.plot, chart, GUTTER, 0, PLOT_W, CHART_H)
  pieces.columns = {}
  for i = 1, MAX_DAYS do pieces.columns[i] = buildColumn(onPick) end
  pieces.average = buildAverage(chart)
  pieces.tip = Kit.TooltipBox(chart, 13, 16, -26)
end

local function columnColors(entry, picked)
  if picked then return INK.barPicked, INK.barPicked, INK.capPicked end
  local base = entry.today and INK.barToday or INK.bar
  return base, UI.Shade(base, HOVER_BRIGHTEN), entry.today and INK.capToday or INK.cap
end

local function dayNumberColor(entry, picked)
  if entry.future then return INK.closed end
  if picked then return C.accent end
  if entry.today then return C.text end
  if entry.wday == 1 or entry.wday == 7 then return C.soft end
  return C.dim
end

local function showColumn(column, entry, x, slot, barWidth, scale, picked)
  local gold = Stats.GoldOf(entry)
  local height = gold > 0 and math.max(BAR_MIN, math.floor(gold * scale + 0.5)) or 0
  column:ClearAllPoints()
  column:SetPoint("TOPLEFT", pieces.plot, "TOPLEFT", x, 0)
  column:SetWidth(slot)
  column.barHeight, column.picked = height, picked
  column.bar:SetSize(barWidth, math.max(1, height))
  column.bar:SetShown(height > 0)
  local cap
  column.baseColor, column.hoverColor, cap = columnColors(entry, picked)
  column.fill:SetColor(column.baseColor)
  UI.Paint(column.cap, cap)
  column.cap:SetShown(height > CAP)
  column.closed:SetShown(not entry.future and gold == 0)
  column.number:SetText(entry.day)
  UI.Color(column.number, dayNumberColor(entry, picked))
  column:SetEnabled(not entry.future)
  column:Show()
end

local function drawAverage(average, yOf)
  pieces.dashes.Reset()
  pieces.average:SetShown(average > 0)
  if average <= 0 then return end
  local at = math.floor(yOf(average) + 0.5)
  local x = 0
  while x < PLOT_W do
    Place(pieces.dashes.Get(), pieces.chart, GUTTER + x, at, math.min(DASH, PLOT_W - x), 1)
    x = x + DASH + DASH_GAP
  end
  pieces.average.text:SetText(string.format(L["Average %s"], UI.Coins(average, 10)))
  pieces.average:SetWidth(Kit.Width(pieces.average.text) + 8)
  pieces.average:ClearAllPoints()
  pieces.average:SetPoint("BOTTOMRIGHT", pieces.chart, "TOPRIGHT", 0, -(at - 3))
end

function MonthChart.Refresh(list, average, pickedKey)
  local best = Stats.Best(list)
  local step, top = Stats.Scale(best and Stats.GoldOf(best) or 0)
  local scale = (BAR_BASE - BAR_TOP) / top
  local function yOf(value) return BAR_BASE - value * scale end
  pieces.grid.Reset()
  pieces.gridLabels.Reset()
  Kit.DrawGrid(pieces.grid, pieces.gridLabels, pieces.chart, GUTTER, GUTTER + PLOT_W, top, step, yOf, GUTTER - 10)
  local slot = PLOT_W / #list
  local barWidth = math.max(BAR_NARROW, math.min(BAR_WIDE, math.floor(slot * BAR_SHARE)))
  for i, column in ipairs(pieces.columns) do
    local entry = list[i]
    column.entry = entry
    if entry then
      showColumn(column, entry, (i - 1) * slot, slot, barWidth, scale, entry.key == pickedKey)
    else
      column:Hide()
    end
  end
  drawAverage(average, yOf)
end
