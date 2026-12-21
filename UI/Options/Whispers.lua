local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Settings = UI.Settings
local Kit = UI.OptionsKit

local Whispers = {}
Kit.Whispers = Whispers

local LIST_WIDTH = 236
local LIST_HEIGHT = ns.Hub.BODY_HEIGHT - Kit.TOP - 16
local LIST_INSET = 6
local ROW_WIDTH = LIST_WIDTH - LIST_INSET * 2 - 6
local ROW_HEIGHT = 26
local GROUP_HEIGHT = 26
local EDITOR_GAP = 16
local EDITOR_X = Kit.EDGE + LIST_WIDTH + EDITOR_GAP
local EDITOR_WIDTH = Kit.WIDTH - Kit.EDGE - EDITOR_X
local TEXT_HEIGHT = 120
local PREVIEW_HEIGHT = 120
local PREVIEW_LINES = 5
local RESET_WIDTH = 190
local BUTTON_HEIGHT = 30
local MESSAGE_MAX = 1000
local SCROLL_STEP = ROW_HEIGHT * 2

local selected = Settings.MESSAGES[1][1].key
local rows = {}
local editor = {}

local function entryFor(key)
  for _, group in ipairs(Settings.MESSAGES) do
    for _, entry in ipairs(group) do
      if entry.key == key then return entry end
    end
  end
end

local function showRows()
  for _, row in ipairs(rows) do
    local state, color = Settings.MessageState(row.key)
    local picked = row.key == selected
    row.state:SetText(state)
    UI.Color(row.state, color)
    row.bg:SetColor(C.raised, picked and 1 or 0)
    UI.Color(row.label, picked and C.text or C.soft)
  end
end

local function showLive()
  showRows()
  editor.preview:SetText(Settings.MessagePreview(selected))
  editor.reset:SetShown(ns.Messages:IsCustom(selected))
end

local function showEditor()
  local entry = entryFor(selected)
  local needed = ns.Messages:Needed(selected)
  editor.title:SetText(entry.text)
  editor.hint:SetText(entry.hint)
  editor.switch.line:SetText(needed and L["Send this whisper, customers rely on it"] or L["Send this whisper"])
  editor.switch.Set(ns.Messages:IsOn(selected))
  if not editor.box:HasFocus() then editor.box:SetText(ns.Messages:Text(selected)) end
  editor.fills:SetText(Settings.MessageFills(selected))
  showLive()
end

local function pick(key)
  editor.box:ClearFocus()
  selected = key
  showEditor()
end

local function listRow(child, entry, y)
  local button = CreateFrame("Button", "PortalShopV2WhisperRow" .. #rows + 1, child)
  button:SetSize(ROW_WIDTH, ROW_HEIGHT)
  button:SetPoint("TOPLEFT", 0, -y)
  local row = { key = entry.key, bg = UI.Box(button) }
  row.label = UI.Label(button, 14, C.soft)
  row.label:SetPoint("LEFT", 10, 0)
  row.label:SetText(entry.text)
  row.state = UI.Label(button, 12, C.dim, nil, "RIGHT")
  row.state:SetPoint("RIGHT", -10, 0)
  button:SetScript("OnClick", function() pick(entry.key) end)
  rows[#rows + 1] = row
end

local function buildList(page)
  local well = CreateFrame("Frame", nil, page)
  well:SetSize(LIST_WIDTH, LIST_HEIGHT)
  well:SetPoint("TOPLEFT", Kit.EDGE, -Kit.TOP)
  UI.Box(well):SetColor(C.surface)
  local scroll = CreateFrame("ScrollFrame", nil, well)
  scroll:SetPoint("TOPLEFT", LIST_INSET, -LIST_INSET)
  scroll:SetPoint("BOTTOMRIGHT", -LIST_INSET, LIST_INSET)
  UI.Scroll(scroll, SCROLL_STEP)
  local child = CreateFrame("Frame", nil, scroll)
  local y = 0
  for _, group in ipairs(Settings.MESSAGES) do
    local heading = UI.Title(child, 11, C.accent)
    heading:SetPoint("TOPLEFT", 10, -(y + 9))
    heading:SetText(UI.Upper(group.title))
    y = y + GROUP_HEIGHT
    for _, entry in ipairs(group) do
      listRow(child, entry, y)
      y = y + ROW_HEIGHT
    end
  end
  child:SetSize(ROW_WIDTH, y)
  scroll:SetScrollChild(child)
  UI.ScrollThumb(scroll, 0)
end

local function header(col)
  editor.title = UI.Title(col.parent, 16, C.text)
  editor.title:SetPoint("TOPLEFT", col.x, -col:Take(26))
  editor.hint = col:Caption("", C.dim, EDITOR_WIDTH)
  col:Take(38)
  editor.switch = UI.Switch(col.parent, EDITOR_WIDTH + 12, Kit.SWITCH_HEIGHT, L["Send this whisper"])
  editor.switch:SetPoint("TOPLEFT", col.x - 6, -col.y)
  editor.switch:SetScript("OnClick", function() Settings.TurnMessage(selected, not ns.Messages:IsOn(selected)) end)
  col:Take(Kit.SWITCH_HEIGHT + 12)
end

local function textScripts(box, ring)
  box:HookScript("OnEditFocusGained", function() ring:SetColor(C.accent, 0.8) end)
  box:HookScript("OnEditFocusLost", function(self)
    ring:SetColor(C.accent, 0)
    Settings.SetMessage(selected, self:GetText())
    self:SetText(ns.Messages:Text(selected))
    Settings.Changed()
  end)
  box:SetScript("OnTextChanged", function(self, typed)
    UI.FitFont(self)
    if not typed then return end
    Settings.SetMessage(selected, self:GetText())
    showLive()
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
end

local function textBox(col)
  col:Caption(L["Text"], C.text)
  local note = UI.Label(col.parent, 13, C.dim, nil, "RIGHT")
  note:SetPoint("TOPRIGHT", -Kit.EDGE, -col:Take(20))
  note:SetText(L["One wording per line. A random one is sent."])
  local well = CreateFrame("Button", nil, col.parent)
  well:SetSize(EDITOR_WIDTH, TEXT_HEIGHT)
  well:SetPoint("TOPLEFT", col.x, -col:Take(TEXT_HEIGHT + 8))
  local ring = UI.Box(well, "BACKGROUND", -2, -1)
  ring:SetColor(C.accent, 0)
  UI.Box(well, "BACKGROUND", -1):SetColor(C.surface)
  local scroll = CreateFrame("ScrollFrame", nil, well)
  scroll:SetPoint("TOPLEFT", 10, -8)
  scroll:SetPoint("BOTTOMRIGHT", -10, 8)
  UI.Scroll(scroll, SCROLL_STEP)
  local box = CreateFrame("EditBox", "PortalShopV2WhisperText", scroll)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetMaxLetters(MESSAGE_MAX)
  box:SetFontObject("ChatFontNormal")
  UI.Readable(box, UI.BODY_FONT, 14)
  UI.Color(box, C.text)
  box:SetWidth(EDITOR_WIDTH - 20)
  scroll:SetScrollChild(box)
  UI.FollowCursor(box, scroll)
  well:SetScript("OnClick", function() box:SetFocus() end)
  textScripts(box, ring)
  editor.box = box
end

local function preview(col)
  editor.fills = col:Caption("", C.dim, EDITOR_WIDTH)
  col:Take(28)
  local box = CreateFrame("Frame", nil, col.parent)
  box:SetSize(EDITOR_WIDTH, PREVIEW_HEIGHT)
  box:SetPoint("TOPLEFT", col.x, -col:Take(PREVIEW_HEIGHT + 12))
  UI.Box(box):SetColor(C.surface)
  local title = UI.Label(box, 13, C.dim)
  title:SetPoint("TOPLEFT", 12, -10)
  title:SetText(L["They get"])
  editor.preview = UI.Wrapped(UI.Label(box, 14, C.text), EDITOR_WIDTH - 24)
  editor.preview:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  if editor.preview.SetMaxLines then editor.preview:SetMaxLines(PREVIEW_LINES) end
end

local function resetButton(col)
  local button = UI.Button(col.parent, L["Use the built-in text"], RESET_WIDTH, BUTTON_HEIGHT, C.surface, C.soft)
  button:SetPoint("TOPLEFT", col.x, -col:Take(BUTTON_HEIGHT))
  button:SetScript("OnClick", function()
    editor.box:ClearFocus()
    Settings.ResetMessage(selected)
  end)
  editor.reset = button
end

function Whispers.Build(page)
  buildList(page)
  local col = Kit.Column(page, EDITOR_X, Kit.TOP)
  header(col)
  textBox(col)
  preview(col)
  resetButton(col)
  Kit.OnRefresh(showEditor)
  page:HookScript("OnHide", function() editor.box:ClearFocus() end)
  return math.max(Kit.TOP + LIST_HEIGHT, col.y)
end
