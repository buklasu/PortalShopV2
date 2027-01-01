local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

-- The trade strip in the main window: shown only while a trade is open. Who
-- you trade with, the water and food already in the window, and buttons to put
-- one more stack in or take one out. Every click is yours.

local TradeBox = {}
ns.TradeBox = TradeBox

local HEADER = 24
local TILE_HEIGHT = 58
local ICON = 40
local GAP = 8
local PAD = 10
local BUTTON_HEIGHT = 22
local MINUS_WIDTH = 26
local BADGE = 16
local BORDER = 1
TradeBox.HEIGHT = PAD + HEADER + TILE_HEIGHT + PAD

local box
local tiles = {}

local function trade()
  return ns.Trade and ns.Trade:Current()
end

local function inTrade()
  local found = { water = 0, food = 0 }
  local last = {}
  local items = {}
  for slot = 1, ns.TRADE_SLOTS do
    local item, count = ns.TradeItem(slot)
    local kind = item and ns.Conjured.KindOf(item)
    if kind then
      found[kind] = found[kind] + count
      last[kind] = slot
      items[item] = (items[item] or 0) + count
    end
  end
  return found, last, items
end

local function freeSlot()
  for slot = 1, ns.TRADE_SLOTS do
    if not ns.TradeItem(slot) then return slot end
  end
  return nil
end

local function entryFor(kind)
  local current = trade()
  return ns.Stock.Best(kind, current and current.level) or ns.Stock.Best(kind)
end

local function biggestStack(item)
  local best
  for _, stack in ipairs(ns.BagStacks(item)) do
    if not stack.locked and (not best or stack.count > best.count) then best = stack end
  end
  return best
end

function TradeBox.Add(kind)
  if not trade() then return end
  local entry = entryFor(kind)
  if not entry then
    ns.Notify(kind == "water" and L["No water in your bags."] or L["No food in your bags."], "warn", 4)
    return
  end
  local _, _, items = inTrade()
  local left = ns.ItemCount(entry.item) - (items[entry.item] or 0) - ns.Stock.Reserve(entry)
  -- Whole and half stacks only, and never the ones you keep for yourself.
  local half = ns.Conjured.STACK / 2
  local need = left >= ns.Conjured.STACK and ns.Conjured.STACK or left >= half and half or 0
  local slot = freeSlot()
  local stack = biggestStack(entry.item)
  local _, keep = ns.Stock.Kept(kind)
  if need <= 0 and stack and keep > 0 then
    ns.Notify(string.format(kind == "water" and L["%d water stays with you. Make more before you give another stack."]
      or L["%d food stays with you. Make more before you give another stack."], keep), "warn", 8)
    return
  end
  if need <= 0 or not stack then
    ns.Notify(kind == "water" and L["No water in your bags."] or L["No food in your bags."], "warn", 4)
    return
  end
  if not slot then
    ns.Notify(L["The trade window is full."], "warn", 4)
    return
  end
  if keep > 0 and kind == "water" then
    ns.Dispense:Put(entry, need)
  elseif need < stack.count then
    ns.PutPartInTrade(stack.bag, stack.slot, slot, entry.item, need)
  else
    ns.PutInTrade(stack.bag, stack.slot, slot, entry.item)
  end
end

function TradeBox.Remove(kind)
  if not trade() then return end
  local _, last = inTrade()
  if last[kind] then ns.TakeFromTrade(last[kind]) end
end

local function smallButton(parent, width, text, onClick)
  local button = UI.Button(parent, text, width, BUTTON_HEIGHT, C.surface, C.text)
  button.label:SetFont(button.label:GetFont(), 12, "")
  button:SetScript("OnClick", onClick)
  return button
end

local function buildTile(kind, index)
  local tile = CreateFrame("Frame", nil, box)
  local width = (box:GetWidth() - PAD * 2 - GAP) / 2
  tile:SetSize(width, TILE_HEIGHT)
  tile:SetPoint("TOPLEFT", PAD + (index - 1) * (width + GAP), -(PAD + HEADER))
  tile.bg = UI.Box(tile)
  tile.bg:SetColor(C.white, 0.04)

  local icon = CreateFrame("Button", nil, tile)
  icon:SetSize(ICON, ICON)
  icon:SetPoint("LEFT", 8, 0)
  icon.frame = UI.Box(icon)
  icon.frame:SetColor(C.white, 0.18)
  icon.art = icon:CreateTexture(nil, "ARTWORK")
  icon.art:SetPoint("TOPLEFT", BORDER, -BORDER)
  icon.art:SetPoint("BOTTOMRIGHT", -BORDER, BORDER)
  icon.art:SetTexCoord(unpack(UI.ICON_CROP))
  icon.glow = icon:CreateTexture(nil, "OVERLAY")
  icon.glow:SetAllPoints(icon.art)
  icon.glow:SetColorTexture(1, 1, 1, 0.12)
  icon.glow:Hide()
  icon:SetScript("OnEnter", function() icon.glow:Show() end)
  icon:SetScript("OnLeave", function() icon.glow:Hide() end)
  icon:SetScript("OnClick", function() TradeBox.Add(kind) end)
  UI.Tooltip(icon, function() return tile.itemName end, L["Click: one more stack into the trade."])

  local badge = CreateFrame("Frame", nil, icon)
  badge:SetSize(BADGE, BADGE)
  badge:SetPoint("BOTTOMRIGHT", 5, -5)
  badge:SetFrameLevel(icon:GetFrameLevel() + 2)
  badge.bg = UI.Box(badge)
  badge.bg:SetColor(C.accent, 1)
  badge.text = UI.Title(badge, 11, C.surface)
  badge.text:SetPoint("CENTER", 0, 0)

  local name = UI.Title(tile, 13, C.text)
  name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, 1)
  local sub = UI.Label(tile, 11, C.dim)
  sub:SetPoint("LEFT", name, "RIGHT", 6, 0)
  sub:SetWordWrap(false)

  local plus = smallButton(tile, 0, "+ " .. L["stack"], function() TradeBox.Add(kind) end)
  plus:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 10, 0)
  plus:SetPoint("RIGHT", tile, "RIGHT", -(8 + MINUS_WIDTH + 4), 0)
  local minus = smallButton(tile, MINUS_WIDTH, "-", function() TradeBox.Remove(kind) end)
  minus:SetPoint("LEFT", plus, "RIGHT", 4, 0)
  UI.Tooltip(minus, L["Take one stack out"])

  tile.icon, tile.badge, tile.name, tile.sub, tile.kind = icon, badge, name, sub, kind
  return tile
end

function TradeBox.Build(parent, width)
  box = CreateFrame("Frame", nil, parent)
  box:SetSize(width, TradeBox.HEIGHT)
  box.bg = UI.Box(box)
  box.bg:SetColor(C.accent, 0.06)
  box.edge = box:CreateTexture(nil, "BORDER")
  box.edge:SetPoint("TOPLEFT")
  box.edge:SetPoint("BOTTOMLEFT")
  box.edge:SetWidth(3)
  box.edge:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
  box.title = UI.Title(box, 13, C.text)
  box.title:SetPoint("TOPLEFT", PAD + 2, -(PAD - 2))
  box.note = UI.Label(box, 12, C.dim, nil, "RIGHT")
  box.note:SetPoint("TOPRIGHT", -PAD, -(PAD - 2))
  tiles.water = buildTile("water", 1)
  tiles.food = buildTile("food", 2)
  box:Hide()
  return box
end

local function noteFor(current)
  local key = current.name and ns.Key(current.name)
  local _, class = UnitClass("NPC")
  local name = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or ""
  local free = key and (ns.Free.Is(key) or (ns.FriendSupply and ns.FriendSupply.Covers(key)))
  if free then return name ~= "" and (name .. " · " .. L["free"]) or L["free"] end
  return name
end

-- True while it is shown.
function TradeBox.Refresh()
  if not box then return false end
  local current = trade()
  if not current then
    box:Hide()
    return false
  end
  box:Show()
  box.title:SetText(string.format(L["Trade: %s"], ns.Text(current.name) or "?"))
  box.note:SetText(noteFor(current))
  local found = inTrade()
  for kind, tile in pairs(tiles) do
    local entry = entryFor(kind) or ns.Conjured.Best(kind)
    tile.itemName = entry and ns.Stock.Name(entry) or ""
    tile.icon.art:SetTexture(entry and ns.Stock.Icon(entry) or 134400)
    tile.icon.art:SetDesaturated(not entry or ns.Stock.Count(entry) <= 0)
    local stacks = math.ceil(found[kind] / ns.Conjured.STACK)
    tile.badge:SetShown(stacks > 0)
    tile.badge.text:SetText(stacks)
    tile.name:SetText(kind == "water" and L["Water"] or L["Food"])
    local bags = entry and ns.Stock.Count(entry) or 0
    tile.sub:SetText(string.format(L["%d left"], bags))
  end
  return true
end
