local _, ns = ...

local UI = ns.UI
local C = UI.C
local Settings = UI.Settings
local Kit = UI.OptionsKit

local TavernPage = {}
Kit.Tavern = TavernPage

local COLUMN = Kit.COLUMN
local SMALL = 120

local function set()
  return Kit.Profile().tavern
end

local function row(col, text, read, write, color)
  local label = UI.Label(col.parent, 14, C.text)
  label:SetPoint("TOPLEFT", col.x, -(col.y + 8))
  label:SetText(text)
  Kit.Field(col.parent, col.x + COLUMN - SMALL, col.y + 1, SMALL, read, write, color)
  col:Take(Kit.FIELD_HEIGHT + 6)
end

local function moneyRow(col, text, key)
  row(col, text, function() return ns.Money.Text(set()[key]) end, function(typed)
    local copper = ns.Money.Parse(typed)
    if copper and copper > 0 then set()[key] = copper end
  end, C.gold)
end

local function levelRow(col, text, key)
  row(col, text, function() return tostring(set()[key]) end, function(typed)
    local level = tonumber(typed)
    if level and level >= 1 and level <= 60 then set()[key] = math.floor(level) end
  end)
end

local function tips(col)
  moneyRow(col, "First offer", "offer")
  moneyRow(col, "Highest tip", "max")
  levelRow(col, "Level from", "levelMin")
  levelRow(col, "Level to", "levelMax")
end

local function rules(col)
  for _, text in ipairs({
    "Every message and invite goes out only when you click.",
    "TELL THE REST ends all other talks with one click.",
    "Whoever helped you before comes first in their town.",
    "The gold is always typed in and traded by you.",
  }) do
    col:Caption(text, nil, COLUMN)
    col:Take(22)
  end
end

local function messages(col)
  col:Caption("{tip} is the first offer, {max} the highest, {price} the agreed one, {paid} what you gave, {town} their town. An empty box brings back the ready text.", nil, COLUMN)
  col:Take(38)
  for _, entry in ipairs(ns.Tavern.TEMPLATES) do
    col:Caption(entry.name, C.soft)
    col:Take(18)
    Kit.Field(col.parent, col.x, col.y, COLUMN, function() return ns.Tavern:Template(entry.key) end, function(typed)
      if ns.Templates.IsBlank(typed) or typed == entry.text then typed = nil end
      set().text[entry.key] = typed
    end)
    col:Take(Kit.FIELD_HEIGHT + 10)
  end
end

function TavernPage.Build(page)
  local left = Kit.Column(page, Kit.LEFT, Kit.TOP)
  left:Card("Tip and level", tips)
  left:Card("Safeguards", rules)
  local right = Kit.Column(page, Kit.RIGHT, Kit.TOP)
  right:Card("Ready messages", messages)
end
