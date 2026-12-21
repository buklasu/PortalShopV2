local _, ns = ...

local L = ns.L
local UI = ns.UI
local Stats = ns.Stats
local Place = UI.Place

local Receipt = ns.addon:NewModule("Receipt", "AceEvent-3.0")
ns.Receipt = Receipt

local NAME = "PortalShopV2Receipt"
local WIDTH = 300
local PAD = 22
local INNER = WIDTH - PAD * 2
local LINE = 22
local COUNT_X = 154
local RULE_GAP = 12
local TOTAL_HEIGHT = 36
local CREDIT_HEIGHT = 34
local LOGO_WIDTH, LOGO_HEIGHT = 96, 24
local BUTTON_WIDTH, BUTTON_HEIGHT = 110, 28
local TOOTH_WIDTH, TOOTH_HEIGHT = 12, 6
local DASH_WIDTH = 8
local SHADOW_SPREAD, SHADOW_ALPHA, SHADOW_DROP = 28, 0.55, 10
local COIN = 12
local TOTAL_COIN = 14
local PER_HOUR_MIN = 600
local HOUR = 3600
local PAPER = { 0.95, 0.94, 0.91 }
local INK = { 0.09, 0.09, 0.1 }
local INK_SOFT = { 0.42, 0.41, 0.38 }
local RULE_ALPHA = 0.35
local DEFAULT_POINT = { "CENTER", UIParent, "CENTER", 0, 40 }

local frame, heading, when, total, totalLabel, credit, close
local lines, rules

local function add(bucket, gold)
  bucket.count = bucket.count + 1
  bucket.gold = bucket.gold + gold
end

local function cityBucket(sum, key)
  if not sum.cities[key] then
    sum.cities[key] = { key = key, count = 0, gold = 0 }
    sum.order[#sum.order + 1] = sum.cities[key]
  end
  return sum.cities[key]
end

local function topTipper(sum, tips)
  for name, amount in pairs(tips) do
    if not sum.topTip or amount > sum.topTip or (amount == sum.topTip and name < sum.tipper) then
      sum.tipper, sum.topTip = name, amount
    end
  end
end

function Receipt.Summary(sales)
  local sum = {
    cities = {}, order = {}, pickups = { count = 0, gold = 0 }, supplies = { count = 0, gold = 0 },
    total = 0, tips = 0, new = 0, back = 0,
  }
  local tips = {}
  for _, sale in ipairs(sales) do
    local gold, tip = sale.gold or 0, sale.tip or 0
    sum.total, sum.tips = sum.total + gold, sum.tips + tip
    if Stats.IsSupply(sale) then
      add(sum.supplies, gold)
    elseif sale.pickup then
      add(sum.pickups, gold)
    else
      add(cityBucket(sum, sale.city or ""), gold)
    end
    if sale.visit then
      if sale.visit > 1 then sum.back = sum.back + 1 else sum.new = sum.new + 1 end
    end
    if sale.name and tip > 0 then tips[sale.name] = (tips[sale.name] or 0) + tip end
  end
  table.sort(sum.order, function(a, b) return a.count > b.count or (a.count == b.count and a.key < b.key) end)
  topTipper(sum, tips)
  return sum
end

local function span(seconds)
  seconds = math.max(0, math.floor(seconds))
  return string.format(L["%dh %02dm"], math.floor(seconds / HOUR), math.floor(seconds % HOUR / 60))
end

local function buildLine()
  local line = CreateFrame("Frame", nil, frame)
  line:SetSize(INNER, LINE)
  line.label = UI.Label(line, 13, INK)
  line.label:SetPoint("LEFT")
  line.count = UI.Label(line, 13, INK_SOFT)
  line.count:SetPoint("LEFT", COUNT_X, 0)
  line.value = UI.Title(line, 14, INK, "RIGHT")
  line.value:SetPoint("RIGHT")
  return line
end

local function buildRule()
  local rule = frame:CreateTexture(nil, "ARTWORK")
  rule:SetTexture(UI.DASH, "REPEAT", "CLAMP")
  rule:SetTexCoord(0, INNER / DASH_WIDTH, 0, 1)
  rule:SetHeight(1)
  UI.Tint(rule, INK, RULE_ALPHA)
  return rule
end

local function buildCredit()
  credit = CreateFrame("Frame", nil, frame)
  credit:SetSize(INNER, CREDIT_HEIGHT)
  local logo = credit:CreateTexture(nil, "ARTWORK")
  logo:SetTexture(UI.LOGO)
  logo:SetSize(LOGO_WIDTH, LOGO_HEIGHT)
  logo:SetVertexColor(INK[1], INK[2], INK[3])
  logo:SetPoint("CENTER", 24, 0)
  local made = UI.Label(credit, 11, INK_SOFT)
  made:SetPoint("RIGHT", logo, "LEFT", -8, 0)
  made:SetText(UI.Upper(L["Made by"]))
end

local function buildTeeth()
  local teeth = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
  teeth:SetTexture(UI.TEETH, "REPEAT", "CLAMP")
  teeth:SetTexCoord(0, WIDTH / TOOTH_WIDTH, 0, 1)
  teeth:SetPoint("TOPLEFT", frame, "BOTTOMLEFT")
  teeth:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT")
  teeth:SetHeight(TOOTH_HEIGHT)
  UI.Tint(teeth, PAPER)
end

local function build()
  frame = CreateFrame("Frame", NAME, UIParent)
  frame:SetSize(WIDTH, 200)
  frame:SetPoint(unpack(DEFAULT_POINT))
  frame:SetFrameStrata("DIALOG")
  frame:SetToplevel(true)
  UI.Movable(frame)
  UI.Closable(NAME)
  UI.Shadow(frame, SHADOW_SPREAD, SHADOW_ALPHA, SHADOW_DROP)
  UI.Box(frame, "BACKGROUND", -7):SetColor(PAPER)
  buildTeeth()
  heading = UI.Title(frame, 20, INK, "CENTER")
  frame.heading = heading
  heading:SetWidth(INNER)
  when = UI.Label(frame, 12, INK_SOFT, nil, "CENTER")
  when:SetWidth(INNER)
  totalLabel = UI.Title(frame, 13, INK)
  totalLabel:SetText(UI.Upper(L["Total"]))
  total = UI.Title(frame, 26, INK, "RIGHT")
  lines = UI.Pool(buildLine)
  rules = UI.Pool(buildRule)
  buildCredit()
  close = UI.Button(frame, UI.Upper(L["Close"]), BUTTON_WIDTH, BUTTON_HEIGHT, INK, PAPER)
  close:SetScript("OnClick", function() frame:Hide() end)
  frame:Hide()
end

local layout = {}

local function line(label, count, value, soft)
  local item = lines.Get()
  Place(item, frame, PAD, layout.y)
  item.label:SetText(UI.Upper(label))
  item.count:SetText(count or "")
  item.value:SetText(value or "")
  UI.Color(item.label, soft and INK_SOFT or INK)
  UI.Color(item.value, soft and INK_SOFT or INK)
  layout.y = layout.y + LINE
end

local function rule()
  local item = rules.Get()
  layout.y = layout.y + RULE_GAP / 2
  item:ClearAllPoints()
  item:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -layout.y)
  item:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, -layout.y)
  layout.y = layout.y + RULE_GAP
end

local function coins(copper)
  return UI.Coins(copper, COIN)
end

local function times(count)
  return string.format(L["x%d"], count)
end

local function itemLines(sum)
  for _, city in ipairs(sum.order) do
    line(UI.EarningsKit.CityName(city.key), times(city.count), coins(city.gold))
  end
  if sum.pickups.count > 0 then line(L["Pickups"], times(sum.pickups.count), coins(sum.pickups.gold)) end
  if sum.supplies.count > 0 then line(L["Food & water"], times(sum.supplies.count), coins(sum.supplies.gold)) end
end

local function totalLines(sum, seconds)
  Place(totalLabel, frame, PAD, layout.y + 11)
  Place(total, frame, PAD, layout.y, INNER, TOTAL_HEIGHT - 4)
  total:SetText(UI.Coins(sum.total, TOTAL_COIN))
  layout.y = layout.y + TOTAL_HEIGHT
  if sum.tips > 0 then line(L["Of it tips"], nil, coins(sum.tips), true) end
  if seconds >= PER_HOUR_MIN then line(L["Per hour"], nil, coins(math.floor(sum.total / seconds * HOUR)), true) end
  line(L["Shop open"], nil, span(seconds), true)
end

local function customerLines(sum)
  if sum.new + sum.back == 0 then return end
  rule()
  line(L["New customers"], nil, tostring(sum.new))
  line(L["Came back"], nil, tostring(sum.back))
  if sum.tipper then line(L["Top tip"], nil, sum.tipper .. "  " .. coins(sum.topTip)) end
end

local function refresh(from, to, sales, extra)
  local sum = Receipt.Summary(sales)
  heading:SetText(UI.Upper(extra.title or L["Shift receipt"]))
  lines.Reset()
  rules.Reset()
  layout.y = PAD
  Place(heading, frame, PAD, layout.y)
  layout.y = layout.y + 26
  Place(when, frame, PAD, layout.y)
  when:SetText(UI.Upper(string.format(L["%s, %s to %s"], UI.EarningsKit.ShortDate(from), date("%H:%M", from),
    date("%H:%M", to))))
  layout.y = layout.y + 16
  rule()
  itemLines(sum)
  rule()
  totalLines(sum, extra.open or to - from)
  customerLines(sum)
  rule()
  Place(credit, frame, PAD, layout.y)
  layout.y = layout.y + CREDIT_HEIGHT + 6
  Place(close, frame, (WIDTH - BUTTON_WIDTH) / 2, layout.y)
  frame:SetHeight(layout.y + BUTTON_HEIGHT + PAD)
end

function Receipt:Show(from, to, extra)
  extra = extra or {}
  local sales = Stats.Between(extra.days or ns.db.global.stats.days, from, to)
  if #sales == 0 then return false end
  if not frame then build() end
  refresh(from, to, sales, extra)
  frame:Show()
  return true
end

function Receipt:ShowLatest()
  local shift = ns.Session:Shift()
  if shift and self:Show(shift.from, shift.to) then return end
  ns.Print(L["Nothing sold in your last shift yet."])
end

function Receipt:OnOpenChanged(_, open, ended)
  if open or not ended then return end
  if not ns.db.profile.receipt or ns.Demo:Active() then return end
  self:Show(ended.from, ended.to)
end

function Receipt:OnEnable()
  self:RegisterMessage(ns.OPEN_CHANGED, "OnOpenChanged")
end
