local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Stats = ns.Stats
local Kit = UI.EarningsKit
local INK = Kit.INK
local Place = UI.Place

local SaleList = {}
Kit.SaleList = SaleList

local SIDE_W = Kit.SIDE_W
local SIDE_X = Kit.WIDTH - Kit.PAD - SIDE_W
local LEGEND_ROW = 22
local ROW_H = 38
local HEAD_H = 34
local PILL_W, PILL_H = 74, 20
local PILL_ALPHA, PILL_LIT = 0.14, 0.32
local SHARE_GAP = 2
local DASH = "\226\128\147"

local pieces = {}

local function buildRow(child, onToggle)
  local row = CreateFrame("Button", nil, child)
  row:SetSize(SIDE_W + 12, ROW_H)
  row.bg = UI.Box(row)
  row.bg:SetColor(C.surface, 0)
  row:SetScript("OnEnter", function(self) if not self.picked then self.bg:SetColor(C.surface, 1) end end)
  row:SetScript("OnLeave", function(self) if not self.picked then self.bg:SetColor(C.surface, 0) end end)
  row.time = UI.Label(row, 14, C.dim)
  row.time:SetPoint("LEFT", 10, 0)
  row.icon = UI.Icon(row, 22)
  row.icon:SetPoint("LEFT", 58, 0)
  row.city = UI.Label(row, 15, C.text)
  row.city:SetPoint("LEFT", row.icon, "RIGHT", 10, 0)
  row.city:SetWidth(150)
  row.gold = UI.Title(row, 15, C.text, "RIGHT")
  row.gold:SetPoint("RIGHT", -10, 0)
  row.tip = UI.Label(row, 12, C.dim, nil, "RIGHT")
  row.tip:SetPoint("TOPRIGHT", row.gold, "BOTTOMRIGHT", 0, -1)
  row:SetScript("OnClick", function(self) onToggle(self.index) end)
  return row
end

local function paintPill(head, lit)
  head.pill.bg:SetColor(C.accent, lit and PILL_LIT or PILL_ALPHA)
end

local function buildHead(child, onReceipt)
  local head = CreateFrame("Button", nil, child)
  head:SetSize(SIDE_W + 12, HEAD_H)
  local rule = head:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("BOTTOMLEFT", 10, 0)
  rule:SetPoint("BOTTOMRIGHT", -10, 0)
  rule:SetHeight(1)
  UI.Paint(rule, C.edge)
  head.span = UI.Title(head, 13, C.text)
  head.span:SetPoint("LEFT", 10, 0)
  head.gold = UI.Label(head, 12, C.dim)
  head.gold:SetPoint("LEFT", head.span, "RIGHT", 8, 0)
  head.pill = CreateFrame("Frame", nil, head)
  head.pill:SetSize(PILL_W, PILL_H)
  head.pill:SetPoint("RIGHT", -10, 0)
  head.pill.bg = UI.Box(head.pill)
  local label = UI.Title(head.pill, 11, C.accent, "CENTER")
  label:SetPoint("CENTER", 0, 0)
  label:SetText(UI.Upper(L["Receipt"]))
  paintPill(head, false)
  head:SetScript("OnEnter", function(self)
    paintPill(self, true)
    Kit.DayChart.Highlight(self.band)
  end)
  head:SetScript("OnLeave", function(self)
    paintPill(self, false)
    Kit.DayChart.Highlight(nil)
  end)
  head:SetScript("OnClick", function(self) onReceipt(self.shift) end)
  return head
end

local function buildLegendLine(side)
  local line = CreateFrame("Frame", nil, side)
  line:SetSize(SIDE_W, 18)
  line.swatch = line:CreateTexture(nil, "ARTWORK")
  line.swatch:SetSize(10, 10)
  line.swatch:SetPoint("LEFT", 0, 0)
  line.name = UI.Label(line, 14, C.soft)
  line.name:SetPoint("LEFT", 18, 0)
  line.share = UI.Label(line, 14, C.dim, nil, "RIGHT")
  line.share:SetPoint("RIGHT", 0, 0)
  line.share:SetWidth(40)
  line.count = UI.Title(line, 14, C.text, "RIGHT")
  line.count:SetPoint("RIGHT", line.share, "LEFT", -6, 0)
  return line
end

function SaleList.Build(detail, onToggle, onReceipt)
  local side = CreateFrame("Frame", nil, detail)
  Place(side, detail, SIDE_X, 0, SIDE_W, Kit.DETAIL_H)
  pieces.side = side
  local title = UI.Title(side, 11, C.accent)
  Place(title, side, 0, 24)
  title:SetText(UI.Upper(L["Where they went"]))
  pieces.segments = UI.Pool(function()
    local segment = CreateFrame("Frame", nil, side)
    segment.shape = UI.Box(segment, "ARTWORK")
    return segment
  end)
  pieces.legend = UI.Pool(function() return buildLegendLine(side) end)
  pieces.listTitle = UI.Title(side, 11, C.accent)
  local scroll = CreateFrame("ScrollFrame", nil, side)
  UI.Scroll(scroll, ROW_H * 2)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(SIDE_W + 12, ROW_H)
  scroll:SetScrollChild(child)
  UI.ScrollThumb(scroll)
  pieces.scroll, pieces.scrollChild = scroll, child
  pieces.rows = UI.Pool(function() return buildRow(child, onToggle) end)
  pieces.heads = UI.Pool(function() return buildHead(child, onReceipt) end)
end

function SaleList.SetShown(shown)
  pieces.side:SetShown(shown)
end

local function drawShares(order, counts, total)
  pieces.segments.Reset()
  local room = SIDE_W - SHARE_GAP * (#order - 1)
  local x = 0
  for i, key in ipairs(order) do
    local share = i == #order and (SIDE_W - x) or math.floor(room * counts[key] / total + 0.5)
    local segment = pieces.segments.Get()
    Place(segment, pieces.side, x, 44, math.max(2, share), 8)
    segment.shape:SetColor(UI.CityColor(key))
    x = x + share + SHARE_GAP
  end
  pieces.legend.Reset()
  local y = 62
  for _, key in ipairs(order) do
    local line = pieces.legend.Get()
    Place(line, pieces.side, 0, y)
    UI.Paint(line.swatch, UI.CityColor(key))
    line.name:SetText(Kit.CityName(key))
    line.count:SetText(counts[key])
    line.share:SetText(math.floor(counts[key] / total * 100 + 0.5) .. "%")
    y = y + LEGEND_ROW
  end
  return y
end

local function showSale(row, sale)
  row.time:SetText(date("%H:%M", sale.at))
  row.icon:SetTexture(Kit.SaleIcon(sale))
  row.city:SetText(Kit.SaleWho(sale))
  row.gold:SetText(UI.Coins(sale.gold or 0, 12))
  local tip = sale.tip or 0
  row.tip:SetShown(tip > 0)
  row.tip:SetText(tip > 0 and string.format(L["%s tip"], UI.Coins(tip, 10)) or "")
  row.gold:ClearAllPoints()
  row.gold:SetPoint("RIGHT", row, "RIGHT", -10, tip > 0 and 7 or 0)
end

local function regulars(sales)
  local count = 0
  for _, sale in ipairs(sales) do
    if ns.Regulars.IsRegular(sale.visit) then count = count + 1 end
  end
  return count
end

local function countText(sales)
  local count = #sales
  if Stats.Portals(sales) == count then return count == 1 and L["1 portal"] or string.format(L["%d portals"], count) end
  return count == 1 and L["1 sale"] or string.format(L["%d sales"], count)
end

function SaleList.Title(sales)
  local base, back = countText(sales), regulars(sales)
  if back == 0 then return base end
  return string.format(L["%s, %d from regulars"], base, back)
end

local function spanText(shift)
  local stop = shift.live and UI.Upper(L["now"]) or date("%H:%M", shift.to)
  return date("%H:%M", shift.from) .. DASH .. stop
end

local function groupOf(sale, shifts)
  for i, shift in ipairs(shifts) do
    if sale.at and sale.at >= shift.from and sale.at <= shift.to then return i end
  end
  return 0
end

local function placeHead(shift, band, y)
  local head = pieces.heads.Get()
  Place(head, pieces.scrollChild, 0, y)
  head.shift, head.band = shift, band
  head:EnableMouse(shift ~= nil)
  head.pill:SetShown(shift ~= nil)
  head.gold:SetText(shift and UI.Coins(shift.gold, 11) or "")
  head.span:SetText(shift and spanText(shift) or UI.Upper(L["No shift saved"]))
  UI.Color(head.span, not shift and C.dim or shift.live and C.good or C.text)
  return HEAD_H
end

local function placeRows(sales, selected, shifts)
  pieces.rows.Reset()
  pieces.heads.Reset()
  local y, group = 0, nil
  for n = #sales, 1, -1 do
    local sale = sales[n]
    if #shifts > 0 and groupOf(sale, shifts) ~= group then
      group = groupOf(sale, shifts)
      y = y + placeHead(shifts[group], group, y)
    end
    local row = pieces.rows.Get()
    row.index = n
    row.picked = selected == n
    Place(row, pieces.scrollChild, 0, y)
    row.bg:SetColor(row.picked and INK.picked or C.surface, row.picked and 1 or 0)
    showSale(row, sale)
    y = y + ROW_H
  end
  pieces.scrollChild:SetHeight(math.max(ROW_H, y))
end

function SaleList.Refresh(entry, selected, shifts)
  local sales = entry.data.sales
  local order, counts = Stats.Cities(sales)
  local y = drawShares(order, counts, #sales) + 16
  Place(pieces.listTitle, pieces.side, 0, y)
  pieces.listTitle:SetText(UI.Upper(SaleList.Title(sales)))
  y = y + 24
  Place(pieces.scroll, pieces.side, -6, y, SIDE_W + 12, Kit.DETAIL_H - y - 14)
  placeRows(sales, selected, shifts or {})
end
