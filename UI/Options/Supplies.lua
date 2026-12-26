local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Settings = UI.Settings
local Kit = UI.OptionsKit

local Supplies = {}
Kit.Supplies = Supplies

local COLUMN = Kit.COLUMN
local PRICE_WIDTH = 120
local RANK_ROW = 26
local RANK_ICON = 20
local LEVEL_WIDTH = 60
local COUNT_WIDTH = 50
local FILLERS = { "ConjureBot", "WaterDispenser", "WaterDispenserRevisited", "HazeWaterBoy", "ButtonsForever" }

local profile = Kit.Profile

function Supplies.OtherFiller()
  for _, name in ipairs(FILLERS) do
    if ns.AddonLoaded(name) then return name end
  end
  return nil
end

local function priceRow(col)
  local label = UI.Label(col.parent, 14, C.text)
  label:SetPoint("TOPLEFT", col.x, -(col.y + 8))
  label:SetText(L["Price per stack of 20"])
  Kit.Field(col.parent, col.x + COLUMN - PRICE_WIDTH, col.y + 1, PRICE_WIDTH,
    function() return ns.Money.Text(profile().supplyPrice) end, Settings.SetSupplyPrice, C.gold)
  col:Take(Kit.FIELD_HEIGHT + 4)
end

local function fillerNote(col)
  local note = col:Caption("", C.gold, COLUMN)
  col:Take(40)
  Kit.OnRefresh(function()
    local other = Supplies.OtherFiller()
    local text = L["%s fills trades too. Turn one of them off so nothing goes in twice."]
    note:SetText(other and string.format(text, other) or "")
  end)
end

local STOCK_WIDTH = 50

local function stockRow(key, text)
  return function(col)
    local label = UI.Label(col.parent, 14, C.text)
    label:SetPoint("TOPLEFT", col.x, -(col.y + 8))
    label:SetText(text)
    Kit.Field(col.parent, col.x + COLUMN - STOCK_WIDTH, col.y + 1, STOCK_WIDTH,
      function() return tostring(profile()[key] or 0) end,
      function(value) profile()[key] = math.max(0, math.min(60, math.floor(tonumber(value) or profile()[key] or 0))) end)
    col:Take(Kit.FIELD_HEIGHT + 4)
  end
end

local ENTRIES = { { build = priceRow }, { build = stockRow("stockWater", L["Water ready to sell, stacks"]) },
  { build = stockRow("stockFood", L["Food ready to sell, stacks"]) } }
for _, entry in ipairs(Settings.SUPPLIES) do ENTRIES[#ENTRIES + 1] = entry end
ENTRIES[#ENTRIES + 1] = { build = fillerNote }

local function rankRow(parent, x, y)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(COLUMN, RANK_ROW)
  row:SetPoint("TOPLEFT", x, -y)
  row.icon = UI.Icon(row, RANK_ICON)
  row.icon:SetPoint("LEFT", 0, 0)
  row.name = UI.Label(row, 14, C.text)
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
  row.name:SetWidth(COLUMN - RANK_ICON - LEVEL_WIDTH - COUNT_WIDTH - 8)
  row.count = UI.Title(row, 14, C.text, "RIGHT")
  row.count:SetPoint("RIGHT", 0, 0)
  row.count:SetWidth(COUNT_WIDTH)
  row.level = UI.Label(row, 13, C.dim, nil, "RIGHT")
  row.level:SetPoint("RIGHT", row.count, "LEFT", 0, 0)
  row.level:SetWidth(LEVEL_WIDTH)
  return row
end

local function showRanks(rows, empty)
  local known = ns.Stock.Known()
  for i, row in ipairs(rows) do
    local entry = known[i]
    row:SetShown(entry ~= nil)
    if entry then
      local count = ns.Stock.Count(entry)
      row.icon:SetTexture(ns.Stock.Icon(entry) or UI.UNKNOWN_ICON)
      row.name:SetText(ns.Stock.Name(entry))
      row.level:SetText(string.format(L["level %d+"], entry.level))
      row.count:SetText(count)
      UI.Color(row.count, count > 0 and C.text or C.faint)
    end
  end
  empty:SetShown(#known == 0)
end

local function ranks(col)
  col:Caption(L["What you can conjure or carry. Buyers get the best they can use at their level, or the level they name."], nil, COLUMN)
  col:Take(40)
  local empty = col:Caption(L["You know no conjure spell on this character."], C.soft, COLUMN)
  local rows = {}
  local total = #ns.Conjured.RANKS.water + #ns.Conjured.RANKS.food
  for i = 1, total do rows[i] = rankRow(col.parent, col.x, col:Take(RANK_ROW)) end
  Kit.OnRefresh(function() showRanks(rows, empty) end)
end

function Supplies.Build(page)
  local left = Kit.Column(page, Kit.LEFT, Kit.TOP)
  left:Section(L["Food & water"], ENTRIES)
  left:Section(L["Mana"], Settings.MANA)
  local right = Kit.Column(page, Kit.RIGHT, Kit.TOP)
  right:Card(L["In your bags"], ranks)
  Kit.Logs(right)
end
