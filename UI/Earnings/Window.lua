local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Stats = ns.Stats
local Kit = UI.EarningsKit
local Place = UI.Place

local Earnings = ns.addon:NewModule("Earnings", "AceEvent-3.0")
ns.Earnings = Earnings

local NAME = "PortalShopV2Earnings"
local PAD = Kit.PAD
local SUMMARY_Y = 4
local SUMMARY_X = { 0, 210, 340, 490 }
local STAT_GAP = 120
local HOUR = Stats.HOUR
local HERO_SIZE = 44
local HERO_COIN = 22
local HERO_Y = 38
local SHOP_OPEN_MIN = 60
local PER_HOUR_MIN = 600
local RESET_WIDTH = 130
local DAY_RECEIPT_W, DAY_RECEIPT_H = 120, 26

local frame
local view = {}
local pieces = {}

local function days()
  local demo = ns.Demo:Figures()
  return demo and demo.days or ns.db.global.stats.days
end

local function span(seconds)
  seconds = math.floor(seconds or 0)
  return string.format(L["%dh %02dm"], math.floor(seconds / HOUR), math.floor(seconds % HOUR / 60))
end

local function isLive(entry)
  return entry.today == true and ns.Session:IsOpen() and not ns.Demo:Active()
end

local function month()
  return Stats.Month(days(), view.year, view.month, ns.Database.DayKey())
end

local function setMonth(year, monthIndex)
  view.year, view.month = year, monthIndex
  view.sale = nil
  view.picked = Stats.DefaultPick(month())
end

local function moveMonth(step)
  setMonth(Stats.MonthOf(Stats.MonthIndex(view.year, view.month) + step))
  Earnings:Refresh()
end

local function pick(key)
  view.picked, view.sale = key, nil
  Earnings:Refresh()
end

local function toggleSale(index)
  view.sale = view.sale ~= index and index or nil
  Earnings:Refresh()
end

local function arrow(glyph, step, label)
  local button = UI.Ghost(frame, 32)
  button.glyph = UI.Title(button, 20, C.soft, "CENTER")
  button.glyph:SetPoint("CENTER", 0, 1)
  button.glyph:SetText(glyph)
  button:SetScript("OnClick", function() moveMonth(step) end)
  UI.Tooltip(button, label)
  return button
end

local function buildHeader()
  pieces.next = arrow("\226\128\186", 1, L["Next month"])
  pieces.next:SetPoint("TOPRIGHT", -PAD + 8, -8)
  pieces.month = UI.Title(frame, 16, C.text, "CENTER")
  pieces.month:SetWidth(132)
  pieces.month:SetPoint("RIGHT", pieces.next, "LEFT", -2, 0)
  pieces.prev = arrow("\226\128\185", -1, L["Previous month"])
  pieces.prev:SetPoint("RIGHT", pieces.month, "LEFT", -2, 0)
end

local function figure(parent, x, y, labelSize, valueSize)
  local label = UI.Title(parent, labelSize, C.dim)
  Place(label, parent, x, y)
  local value = UI.Title(parent, valueSize, C.text)
  Place(value, parent, x, y + labelSize + 5)
  return { label = label, value = value }
end

local function setFigure(item, label, value)
  item.label:SetShown(label ~= nil)
  item.value:SetShown(label ~= nil)
  if not label then return end
  item.label:SetText(UI.Upper(label))
  item.value:SetText(value)
end

local function buildSummary()
  pieces.summary = {}
  for i = 1, 4 do
    pieces.summary[i] = figure(frame, PAD + SUMMARY_X[i], SUMMARY_Y, 11, 22)
  end
end

local function buildMoney(parent)
  local money = {}
  for i, texture in ipairs(UI.COIN_TEXTURES) do
    local number = UI.Title(parent, HERO_SIZE, C.white)
    local coin = parent:CreateTexture(nil, "ARTWORK")
    coin:SetTexture(texture)
    coin:SetSize(HERO_COIN, HERO_COIN)
    coin:SetPoint("LEFT", number, "RIGHT", 6, -2)
    money[i] = { number = number, coin = coin }
  end
  return money
end

local function setMoney(money, parent, copper)
  local values = { ns.Money.Split(copper) }
  if values[1] + values[2] + values[3] == 0 then values[3] = -1 end
  local left = PAD
  for i, part in ipairs(money) do
    local value = values[i]
    local shown = value ~= 0
    part.number:SetShown(shown)
    part.coin:SetShown(shown)
    if shown then
      part.number:SetText(math.max(0, value))
      Place(part.number, parent, left, HERO_Y)
      left = left + Kit.Width(part.number) + 6 + HERO_COIN + 18
    end
  end
end

local function hideMoney(money)
  for _, part in ipairs(money) do
    part.number:Hide()
    part.coin:Hide()
  end
end

local function chip(parent)
  local box = CreateFrame("Frame", nil, parent)
  box:SetSize(92, 22)
  UI.Box(box):SetColor(Kit.INK.live)
  local dot = UI.Dot(box, 6, nil, C.good)
  dot:SetPoint("LEFT", 10, 0)
  local label = UI.Title(box, 11, C.good)
  label:SetPoint("LEFT", dot, "RIGHT", 6, 0)
  label:SetText(UI.Upper(L["Shop open"]))
  return box
end

local function openReceipt(shift)
  ns.Receipt:Show(shift.from, shift.to, { days = days() })
end

local function openDayReceipt()
  local entry = view.entry
  if not entry then return end
  local first, last = Stats.DayRange(entry.data, isLive(entry), time())
  ns.Receipt:Show(first, last, { days = days(), open = entry.data.open, title = L["Day receipt"] })
end

local function buildDetail()
  local detail = CreateFrame("Frame", nil, frame)
  Place(detail, frame, 0, Kit.DETAIL_Y, Kit.WIDTH, Kit.DETAIL_H)
  local bg = detail:CreateTexture(nil, "BACKGROUND", nil, -6)
  bg:SetAllPoints()
  UI.Paint(bg, Kit.INK.panel)
  local rule = detail:CreateTexture(nil, "BACKGROUND", nil, -5)
  rule:SetPoint("TOPLEFT")
  rule:SetPoint("TOPRIGHT")
  rule:SetHeight(1)
  UI.Paint(rule, C.edge)
  pieces.detail = detail
  pieces.date = UI.Title(detail, 16, C.text)
  Place(pieces.date, detail, PAD, 14)
  pieces.live = chip(detail)
  pieces.live:SetPoint("LEFT", pieces.date, "RIGHT", 12, 0)
  pieces.dayReceipt = UI.Button(detail, UI.Upper(L["Day receipt"]), DAY_RECEIPT_W, DAY_RECEIPT_H, C.raised,
    C.accent)
  Place(pieces.dayReceipt, detail, PAD + Kit.DAY_W - DAY_RECEIPT_W, 10)
  pieces.dayReceipt:SetScript("OnClick", openDayReceipt)
  pieces.hero = buildMoney(detail)
  pieces.delta = UI.Label(detail, 15, C.dim)
  Place(pieces.delta, detail, PAD, 88)
  pieces.stats = {}
  for i = 1, 4 do pieces.stats[i] = figure(detail, PAD + (i - 1) * STAT_GAP, 112, 11, 19) end
  pieces.dayTitle = UI.Title(detail, 11, C.accent)
  Place(pieces.dayTitle, detail, PAD, Kit.DAY_Y - 18)
  pieces.dayTitle:SetText(UI.Upper(L["Through the day"]))
  pieces.note = UI.Wrapped(UI.Label(detail, 15, C.dim), Kit.DAY_W)
  Kit.DayChart.Build(detail, toggleSale)
  Kit.SaleList.Build(detail, toggleSale, openReceipt)
end

local function build(page)
  frame = CreateFrame("Frame", NAME, page)
  frame:SetAllPoints()
  buildHeader()
  buildSummary()
  Kit.MonthChart.Build(frame, pick)
  buildDetail()
end

local function refreshHeader()
  local index = Stats.MonthIndex(view.year, view.month)
  local year, current = Stats.DateParts(time())
  local canBack = index > Stats.FirstMonth(days(), time())
  local canForward = index < Stats.MonthIndex(year, current)
  pieces.month:SetText(UI.Upper(Kit.MonthName(view.month)) .. " " .. view.year)
  pieces.prev:SetEnabled(canBack)
  pieces.next:SetEnabled(canForward)
  UI.Color(pieces.prev.glyph, canBack and C.soft or C.edge)
  UI.Color(pieces.next.glyph, canForward and C.soft or C.edge)
end

local function portalCount(count, pickups)
  if not pickups or pickups == 0 then return tostring(count) end
  return count .. UI.Colored(" " .. string.format(L["%d picked up"], pickups), C.dim)
end

local function refreshSummary(totals)
  local earned = string.format(L["Earned in %s"], Kit.MonthName(view.month))
  setFigure(pieces.summary[1], earned, UI.Coins(totals.gold, 14))
  setFigure(pieces.summary[2], L["Portals"], portalCount(totals.portals, totals.pickups))
  setFigure(pieces.summary[3], L["Average day"], UI.Coins(totals.average, 14))
  setFigure(pieces.summary[4], L["Days open"],
    totals.open .. UI.Colored(" " .. string.format(L["of %d"], totals.elapsed), C.dim))
end

local function deltaLine(gold, list, entry)
  local average = Stats.AverageWithout(list, entry)
  if not average then return L["Your first day in this month"], C.dim end
  local diff = ns.Money.RoundSilver(gold - average)
  local line = diff >= 0 and string.format(L["%s more than your average day"], UI.Coins(diff, 12))
    or string.format(L["%s less than your average day"], UI.Coins(-diff, 12))
  if Stats.Best(list) == entry then line = line .. L[", best day this month"] end
  return line, diff >= 0 and C.good or C.dim
end

local function dayFigures(entry, gold)
  local data = entry.data
  local figures = { { L["Portals"], portalCount(data.count or 0, data.pickups) } }
  local open = data.open or 0
  if open >= SHOP_OPEN_MIN then
    figures[#figures + 1] = { isLive(entry) and L["Open so far"] or L["Shop open"], span(open) }
  end
  if open >= PER_HOUR_MIN then
    figures[#figures + 1] = { L["Per hour"], UI.Coins(ns.Money.RoundSilver(gold / open * HOUR), 12) }
  end
  if data.tips then figures[#figures + 1] = { L["Tips"], data.tips > 0 and UI.Coins(data.tips, 12) or L["None"] } end
  return figures
end

local function refreshStats(entry, list)
  local gold = Stats.GoldOf(entry)
  setMoney(pieces.hero, pieces.detail, gold)
  local line, color = deltaLine(gold, list, entry)
  pieces.delta:SetText(line)
  UI.Color(pieces.delta, color)
  local figures = dayFigures(entry, gold)
  for i = 1, 4 do
    local item = figures[i]
    setFigure(pieces.stats[i], item and item[1], item and item[2])
  end
end

local function showNote(text, y)
  pieces.note:ClearAllPoints()
  pieces.note:SetShown(text ~= nil)
  if not text then return end
  pieces.note:SetPoint("TOPLEFT", pieces.detail, "TOPLEFT", PAD, -y)
  pieces.note:SetText(text)
end

local function noteFor(entry, sold, detailed)
  if not sold then
    return entry.today and L["Nothing sold yet today."] or L["Shop closed. No portals sold that day."], 48
  end
  if not detailed then
    return L["This day only has its total. Each portal is kept from PortalShop 1.2 on."], Kit.DAY_Y - 14
  end
  return nil
end

local function refreshDetail(list)
  local entry = Stats.Find(list, view.picked)
  pieces.date:SetText(UI.Upper((entry.today and L["Today, "] or "") .. Kit.LongDate(entry.stamp)))
  pieces.live:SetShown(isLive(entry))
  local sold = Stats.GoldOf(entry) > 0
  local detailed = sold and entry.data.sales ~= nil and #entry.data.sales > 0
  view.entry = detailed and entry or nil
  pieces.dayReceipt:SetShown(detailed)
  pieces.delta:SetShown(sold)
  pieces.dayTitle:SetShown(detailed)
  Kit.SaleList.SetShown(detailed)
  Kit.DayChart.SetShown(detailed)
  if sold then
    refreshStats(entry, list)
  else
    hideMoney(pieces.hero)
    for i = 1, 4 do setFigure(pieces.stats[i], nil) end
  end
  showNote(noteFor(entry, sold, detailed))
  if detailed then
    local shifts = Stats.Shifts(entry.data, days(), ns.Session:Running(), time())
    Kit.DayChart.Refresh(entry, view.sale, isLive(entry), shifts)
    Kit.SaleList.Refresh(entry, view.sale, shifts)
  else
    Kit.DayChart.Clear()
  end
end

local function refreshFooter()
  local all = Stats.AllTime(days())
  local total, count = all.gold, all.count
  if not ns.Demo:Active() then
    local stats = ns.db.global.stats
    total, count = stats.total, stats.count
  end
  local gold = UI.Colored(UI.Coins(total, 12), C.text)
  pieces.allTime:SetText(string.format(L["All time %s from %d portals"], gold, count))
  pieces.bestEver:SetShown(all.bestKey ~= nil)
  if all.bestKey then
    local best = UI.Colored(UI.Coins(all.best, 12), C.text)
    local day = Kit.ShortDate(Stats.KeyStamp(all.bestKey))
    pieces.bestEver:SetText(string.format(L["Best day ever %s on %s"], best, day))
  end
end

function Earnings:Refresh()
  if not frame or ns.Hub:Current() ~= "earnings" then return end
  local list = month()
  local totals = Stats.MonthTotals(list)
  refreshHeader()
  refreshSummary(totals)
  Kit.MonthChart.Refresh(list, totals.average, view.picked)
  refreshDetail(list)
  refreshFooter()
end

function Earnings:Toggle()
  ns.Hub:Toggle("earnings")
end

local function showPage()
  setMonth(Stats.DateParts(time()))
  Earnings:Refresh()
end

local function buildFooter(holder)
  local button = UI.ShiftButton(holder, L["Reset earnings"], RESET_WIDTH, C.bad,
    L["Shift-click Reset earnings to clear all earnings."], UI.Settings.ResetEarnings)
  button:SetPoint("LEFT", PAD, 0)
  UI.Tooltip(button, L["Reset earnings"], L["Shift-click to clear all earnings."])
  pieces.allTime = UI.Label(holder, 13, C.dim)
  pieces.allTime:SetPoint("LEFT", button, "RIGHT", 14, 0)
  pieces.bestEver = UI.Label(holder, 13, C.dim)
  pieces.bestEver:SetPoint("LEFT", pieces.allTime, "RIGHT", 24, 0)
  pieces.bestEver:SetPoint("RIGHT", holder, "RIGHT", -8, 0)
end

ns.Hub:AddPage({
  key = "earnings", name = L["Earnings"], subtitle = L["What your portals brought in, day by day."],
  build = build, show = showPage, footer = buildFooter,
})

function Earnings:OnEnable()
  self:RegisterMessage(ns.CHANGED, "Refresh")
end
