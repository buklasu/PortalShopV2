local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Place = UI.Place

local WhatsNew = ns.addon:NewModule("WhatsNew", "AceEvent-3.0", "AceTimer-3.0")
ns.WhatsNew = WhatsNew

local NAME = "PortalShopV2WhatsNew"
local WIDTH = 760
local PAD = 24
local INNER = WIDTH - PAD * 2
local SIDE = 168
local GAP = 20
local PANE_X = PAD + SIDE + GAP
local PANE_WIDTH = WIDTH - PANE_X - PAD
local TOP = 76
local BODY_HEIGHT = 400
local ROW_HEIGHT = 40
local PANE_HEAD = 50
local LIST_WIDTH = PANE_WIDTH - 12
local MARK = 6
local TEXT_X = 18
local TEXT_WIDTH = LIST_WIDTH - TEXT_X
local DETAIL_GAP = 3
local ITEM_GAP = 16
local CHIP_WIDTH, CHIP_HEIGHT = 34, 16
local THUMB_GAP = 6
local SCROLL_STEP = 40
local SWITCH_HEIGHT = 26
local FOOT_HEIGHT = 34
local BUTTON_WIDTH, BUTTON_HEIGHT = 96, 30
local FOOT_TOP = TOP + BODY_HEIGHT + 14
local HEIGHT = FOOT_TOP + SWITCH_HEIGHT + 8 + FOOT_HEIGHT + PAD - 4
local HOVER_ALPHA = 0.5
local SHOW_DELAY = 4
local MAX_SHOWN = 10
local DEFAULT_POINT = { "CENTER", UIParent, "CENTER", 0, 80 }

local frame, subtitle, switch, scroll, child, refreshThumb, pane
local rows, items
local fresh = {}
local selected
local pending

local function current()
  return ns.Version.Label(ns.AddonVersion())
end

local function released(entry)
  return ns.Version.Parse(entry.version) ~= nil
end

function WhatsNew.Log(version)
  local list = {}
  for _, entry in ipairs(ns.Changelog or {}) do
    local fits = not version or released(entry) and not ns.Version.Newer(entry.version, version)
    if fits and #list < MAX_SHOWN then list[#list + 1] = entry end
  end
  return list
end

function WhatsNew.Since(seen, version)
  local list = {}
  for _, entry in ipairs(WhatsNew.Log(version)) do
    local unseen
    if seen then unseen = ns.Version.Newer(entry.version, seen) else unseen = #list == 0 end
    if unseen then list[#list + 1] = entry end
  end
  return list
end

local function changesText(count)
  return count == 1 and L["1 change"] or string.format(L["%d changes"], count)
end

local refresh

local function newChip(parent)
  local chip = CreateFrame("Frame", nil, parent)
  chip:SetSize(CHIP_WIDTH, CHIP_HEIGHT)
  chip.bg = chip:CreateTexture(nil, "ARTWORK")
  chip.bg:SetAllPoints()
  UI.Paint(chip.bg, C.accent)
  local text = UI.Title(chip, 10, C.ground, "CENTER")
  text:SetPoint("CENTER", 0, 0)
  text:SetText(L["NEW"])
  return chip
end

local function pick(version)
  selected = version
  scroll:SetVerticalScroll(0)
  refresh()
end

local function paintRow(row)
  local on = row.key == selected
  row.bg:SetColor(C.surface, on and 1 or row.hover and HOVER_ALPHA or 0)
  row.bar:SetShown(on)
  UI.Color(row.version, on and C.text or C.soft)
end

local function buildRow()
  local row = CreateFrame("Button", nil, frame)
  row:SetSize(SIDE, ROW_HEIGHT)
  row.bg = UI.Box(row)
  row.bar = row:CreateTexture(nil, "ARTWORK")
  row.bar:SetPoint("TOPLEFT")
  row.bar:SetPoint("BOTTOMLEFT")
  row.bar:SetWidth(3)
  UI.Paint(row.bar, C.accent)
  row.version = UI.Title(row, 16, C.soft)
  row.version:SetPoint("TOPLEFT", 14, -4)
  row.count = UI.Label(row, 11, C.dim)
  row.count:SetPoint("TOPLEFT", row.version, "BOTTOMLEFT", 0, -1)
  row.chip = newChip(row)
  row.chip:SetPoint("RIGHT", -10, 0)
  row:HookScript("OnEnter", function(self)
    self.hover = true
    paintRow(self)
  end)
  row:HookScript("OnLeave", function(self)
    self.hover = false
    paintRow(self)
  end)
  row:SetScript("OnClick", function(self) pick(self.key) end)
  return row
end

local function buildItem()
  local item = CreateFrame("Frame", nil, child)
  item:SetWidth(LIST_WIDTH)
  item.mark = item:CreateTexture(nil, "ARTWORK")
  item.mark:SetSize(MARK, MARK)
  item.mark:SetPoint("TOPLEFT", 2, -6)
  item.title = UI.Wrapped(UI.Title(item, 15, C.text), TEXT_WIDTH)
  item.title:SetPoint("TOPLEFT", TEXT_X, 0)
  item.text = UI.Wrapped(UI.Label(item, 13, C.dim), TEXT_WIDTH)
  item.text:SetPoint("TOPLEFT", item.title, "BOTTOMLEFT", 0, -DETAIL_GAP)
  return item
end

local function refreshSwitch()
  switch.toggle.Set(ns.db.global.showNews ~= false)
end

local function buildSwitch()
  switch = CreateFrame("Button", nil, frame)
  switch:SetSize(INNER, SWITCH_HEIGHT)
  Place(switch, frame, PAD, FOOT_TOP)
  switch.toggle = UI.Toggle(switch, function()
    ns.db.global.showNews = ns.db.global.showNews == false
    refreshSwitch()
  end)
  switch.toggle:SetPoint("LEFT", 0, 0)
  local label = UI.Label(switch, 13, C.dim)
  label:SetPoint("LEFT", switch.toggle, "RIGHT", 8, 0)
  label:SetText(L["Show this after updates"])
end

local function buildPane()
  pane = {}
  pane.version = UI.Title(frame, 22, C.text)
  Place(pane.version, frame, PANE_X, TOP - 2)
  pane.chip = newChip(frame)
  pane.chip:SetPoint("LEFT", pane.version, "RIGHT", 10, 0)
  pane.count = UI.Title(frame, 11, C.accent)
  Place(pane.count, frame, PANE_X, TOP + 26)
  local rule = frame:CreateTexture(nil, "BORDER")
  rule:SetWidth(1)
  rule:SetPoint("TOPLEFT", PAD + SIDE + GAP / 2, -TOP)
  rule:SetHeight(BODY_HEIGHT)
  UI.Paint(rule, C.line)
  scroll = CreateFrame("ScrollFrame", nil, frame)
  Place(scroll, frame, PANE_X, TOP + PANE_HEAD, LIST_WIDTH, BODY_HEIGHT - PANE_HEAD)
  UI.Scroll(scroll, SCROLL_STEP)
  child = CreateFrame("Frame", nil, scroll)
  child:SetSize(LIST_WIDTH, 1)
  scroll:SetScrollChild(child)
  refreshThumb = UI.ScrollThumb(scroll, THUMB_GAP)
  items = UI.Pool(buildItem)
end

local function build()
  frame = CreateFrame("Frame", NAME, UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint(unpack(DEFAULT_POINT))
  frame:SetFrameStrata("DIALOG")
  frame:SetToplevel(true)
  UI.Movable(frame)
  UI.Window(frame)
  UI.Closable(NAME)
  UI.Header(frame, L["What's new in Taxi Portal"], function() frame:Hide() end,
    { left = PAD, size = 22, top = -26, kicker = L["Changelog"] })
  subtitle = UI.Title(frame, 11, C.dim)
  subtitle:SetPoint("TOPLEFT", PAD, -52)
  rows = UI.Pool(buildRow)
  buildPane()
  buildSwitch()
  local foot = CreateFrame("Frame", nil, frame)
  foot:SetSize(INNER, FOOT_HEIGHT)
  Place(foot, frame, PAD, FOOT_TOP + SWITCH_HEIGHT + 8)
  local credit = UI.Credit(foot)
  credit:SetPoint("LEFT", 0, 0)
  local done = UI.Button(foot, L["Got it"], BUTTON_WIDTH, BUTTON_HEIGHT, C.accent, C.ground)
  done:SetPoint("RIGHT", 0, 0)
  done:SetScript("OnClick", function() frame:Hide() end)
  frame:Hide()
end

local function showRows(log)
  rows.Reset()
  local shown, used = nil, {}
  for i, entry in ipairs(log) do
    local row = rows.Get()
    used[i] = row
    row.key = entry.version
    row.version:SetText(entry.version)
    row.count:SetText(changesText(#entry.items))
    row.chip:SetShown(fresh[entry.version] == true)
    Place(row, frame, PAD, TOP + (i - 1) * ROW_HEIGHT)
    if entry.version == selected then shown = entry end
  end
  shown = shown or log[1]
  selected = shown.version
  for _, row in ipairs(used) do paintRow(row) end
  return shown
end

local function showItems(entry)
  items.Reset()
  local new = fresh[entry.version] == true
  local y = 0
  for _, change in ipairs(entry.items) do
    local item = items.Get()
    local detail = change.text ~= ""
    item.title:SetText(change.title)
    item.text:SetText(change.text)
    item.text:SetShown(detail)
    UI.Paint(item.mark, new and C.accent or C.faint)
    local height = item.title:GetStringHeight() or 16
    if detail then height = height + DETAIL_GAP + (item.text:GetStringHeight() or 14) end
    Place(item, child, 0, y, LIST_WIDTH, height)
    y = y + height + ITEM_GAP
  end
  return y
end

refresh = function()
  local version = current()
  subtitle:SetText(UI.Upper(version and string.format(L["Version %s"], version) or L["Development build"]))
  local entry = showRows(WhatsNew.Log(version))
  pane.version:SetText(entry.version)
  pane.chip:SetShown(fresh[entry.version] == true)
  pane.count:SetText(UI.Upper(changesText(#entry.items)))
  child:SetHeight(math.max(1, showItems(entry)))
  refreshThumb()
  refreshSwitch()
end

local function mark(list)
  wipe(fresh)
  for _, entry in ipairs(list) do fresh[entry.version] = true end
  local first = list[1] or WhatsNew.Log(current())[1]
  selected = first and first.version
end

function WhatsNew:Show(list)
  local version = current()
  if #WhatsNew.Log(version) == 0 then return false end
  mark(list or WhatsNew.Since(ns.db.global.newFrom, version))
  if not frame then build() end
  scroll:SetVerticalScroll(0)
  refresh()
  frame:Show()
  return true
end

function WhatsNew:IsShown()
  return frame ~= nil and frame:IsShown()
end

function WhatsNew:IsNew(version)
  return fresh[version] == true
end

function WhatsNew:Selected()
  return selected
end

function WhatsNew:ShowPending()
  if not pending then return end
  if InCombatLockdown() then
    self:RegisterEvent("PLAYER_REGEN_ENABLED", "ShowPending")
    return
  end
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  local list = pending
  pending = nil
  self:Show(list)
end

function WhatsNew:Check()
  local global = ns.db.global
  local version = current()
  if not version then return end
  local seen = global.seenVersion
  global.seenVersion = version
  if seen and not ns.Version.Newer(version, seen) then return end
  global.newFrom = seen
  if ns.Database.fresh or global.showNews == false then return end
  local list = WhatsNew.Since(seen, version)
  if #list == 0 then return end
  pending = list
  self:ScheduleTimer("ShowPending", SHOW_DELAY)
end

function WhatsNew:OnEnable()
  self:Check()
end
