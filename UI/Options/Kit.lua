local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Settings = UI.Settings

local Kit = {}
UI.OptionsKit = Kit

Kit.WIDTH = ns.Hub.BODY_WIDTH
Kit.PAD = 24
Kit.GAP = 32
Kit.EDGE = 14
Kit.COLUMN = (Kit.WIDTH - Kit.PAD * 2 - Kit.GAP) / 2
Kit.LEFT = Kit.PAD
Kit.RIGHT = Kit.PAD + Kit.COLUMN + Kit.GAP
Kit.TOP = 8
Kit.FIELD_HEIGHT = 30
Kit.SWITCH_HEIGHT = 30
Kit.SECTION_GAP = 12
Kit.EXTRAS = {}

local HEADING_HEIGHT = 24
local CARD_INSET = Kit.PAD - Kit.EDGE
local CARD_TOP = 8
local CARD_BOTTOM = 6
local PICKER_PAD = 14
local PICKER_WIDTH = Kit.COLUMN + 28
local PICKER_NOTE_TOP = 44
local PICKER_LIST_TOP = 84

local refreshers = {}
local pickers = {}

function Kit.Profile()
  return ns.db.profile
end

function Kit.OnRefresh(show)
  refreshers[#refreshers + 1] = show
  return show
end

function Kit.RefreshAll()
  for _, show in ipairs(refreshers) do show() end
end

function Kit.Field(parent, x, y, width, read, write, color)
  local box = UI.Field(parent, width, Kit.FIELD_HEIGHT, color)
  box:SetPoint("TOPLEFT", x, -y)
  local function show()
    box:SetText(read())
    box:SetCursorPosition(0)
  end
  local function commit()
    write(box:GetText())
    show()
    Settings.Changed()
  end
  box:SetScript("OnEnterPressed", function(self)
    commit()
    self:ClearFocus()
  end)
  box:HookScript("OnEditFocusLost", commit)
  box:SetScript("OnEscapePressed", function(self)
    show()
    self:ClearFocus()
  end)
  Kit.OnRefresh(function() if not box:HasFocus() then show() end end)
  return box
end

-- The portal key, picked by pressing it: keyboard, extra mouse button or
-- gamepad (Steam Deck). A gamepad button that stands in for Shift, Ctrl or Alt
-- counts as that modifier and is not taken on its own.
local LISTEN_DELAY = 0.3
local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
  LMETA = true, RMETA = true, UNKNOWN = true }
local EMULATES = { "GamePadEmulateShift", "GamePadEmulateCtrl", "GamePadEmulateAlt" }
local MOUSE_KEYS = { MiddleButton = "BUTTON3" }
for i = 4, 12 do MOUSE_KEYS["Button" .. i] = "BUTTON" .. i end

local function emulatesModifier(pad)
  if not GetCVar then return false end
  for _, name in ipairs(EMULATES) do
    local ok, value = pcall(GetCVar, name)
    if ok and value == pad then return true end
  end
  return false
end

local function withModifiers(key)
  return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
    .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

function Kit.KeyField(parent, x, y, width, read, write)
  local button = UI.Button(parent, "", width, Kit.FIELD_HEIGHT, C.surface, C.text)
  button:SetPoint("TOPLEFT", x, -y)
  button:RegisterForClicks("AnyUp")
  local listening = false
  local function show()
    local key = read()
    button.label:SetText(listening and L["Press..."] or key ~= "" and UI.KeyText(key) or L["None"])
    UI.Color(button.label, listening and C.accent or key ~= "" and C.text or C.dim)
  end
  local function stop()
    listening = false
    button:EnableKeyboard(false)
    if button.EnableGamePadButton then button:EnableGamePadButton(false) end
    show()
  end
  local function take(key)
    write(key)
    stop()
    Settings.Changed()
  end
  local function start()
    if InCombatLockdown() then
      ns.Notify(L["Not in a fight. Pick the key afterwards."], "warn", 5)
      return
    end
    listening = true
    show()
    -- A moment later, so the button that clicked here is not the one taken.
    C_Timer.After(LISTEN_DELAY, function()
      if not listening or not button:IsVisible() or InCombatLockdown() then return stop() end
      button:EnableKeyboard(true)
      if button.EnableGamePadButton then button:EnableGamePadButton(true) end
    end)
  end
  button:EnableKeyboard(false)
  button:SetScript("OnKeyDown", function(_, key)
    if not listening or MODIFIER_KEYS[key] then return end
    if key == "ESCAPE" then return stop() end
    take(withModifiers(key))
  end)
  if button.EnableGamePadButton then
    button:SetScript("OnGamePadButtonDown", function(_, pad)
      if not listening or emulatesModifier(pad) or string.find(pad, "STICK%u") then return end
      take(withModifiers(pad))
    end)
    -- After the script: giving it one turns this on.
    button:EnableGamePadButton(false)
  end
  button:SetScript("OnClick", function(_, mouse)
    if listening then
      if MOUSE_KEYS[mouse] then take(withModifiers(MOUSE_KEYS[mouse])) else stop() end
    elseif mouse == "RightButton" then
      take("")
    elseif mouse == "LeftButton" then
      start()
    end
  end)
  button:HookScript("OnHide", function() if listening then stop() end end)
  -- Setup closes its text boxes this way.
  button.ClearFocus = function() if listening then stop() end end
  UI.Tooltip(button, L["Portal key"], L["Click, then press a key or a gamepad button. Right-click removes it. While the shop is open that key only works for Taxi Portal."])
  Kit.OnRefresh(show)
  show()
  return button
end

local Column = {}
Column.__index = Column

function Kit.Column(parent, x, y)
  return setmetatable({ parent = parent, x = x, y = y }, Column)
end

function Column:Take(height)
  local y = self.y
  self.y = self.y + height
  return y
end

function Column:Caption(text, color, width)
  local line = UI.Label(self.parent, 13, color or C.dim)
  line:SetPoint("TOPLEFT", self.x, -self.y)
  line:SetText(text)
  if width then UI.Wrapped(line, width) end
  return line
end

function Column:Heading(text)
  local line = UI.Title(self.parent, 12, C.accent)
  line:SetPoint("TOPLEFT", self.x, -(self:Take(HEADING_HEIGHT) + 2))
  line:SetText(UI.Upper(text))
end

function Column:Switch(entry)
  local button = UI.Switch(self.parent, Kit.COLUMN + 12, Kit.SWITCH_HEIGHT, entry.text, entry.hint)
  button:SetPoint("TOPLEFT", self.x - 6, -self:Take(Kit.SWITCH_HEIGHT))
  Kit.OnRefresh(function() button.Set(Settings.IsOn(entry)) end)
  button:SetScript("OnClick", function() Settings.Turn(entry, not Settings.IsOn(entry)) end)
  local extra = entry.key and Kit.EXTRAS[entry.key]
  if extra then extra(button) end
end

local function pickerRow(picker, spec, index)
  local row = { button = UI.Switch(picker, PICKER_WIDTH - PICKER_PAD * 2 + 12, Kit.SWITCH_HEIGHT, "", nil,
    spec.row .. index) }
  row.button:SetScript("OnClick", function()
    spec.turn(row.item, not row.item.on)
    Settings.Changed()
  end)
  UI.Tooltip(row.button, function() return not row.item.here and row.item.name or nil end,
    L["Not available where you are. Your pick still counts once it is."])
  return row
end

local function buildPicker(spec, button, parent)
  local picker = CreateFrame("Frame", spec.frame, parent)
  picker:SetFrameStrata("DIALOG")
  picker:EnableMouse(true)
  UI.Window(picker)
  if spec.place then spec.place(picker, button) else picker:SetPoint("TOPLEFT", button, "BOTTOMLEFT", -8, -4) end
  UI.Header(picker, spec.title, function() picker:Hide() end, { size = 16 })
  local note = UI.Label(picker, 13, C.dim)
  note:SetPoint("TOPLEFT", PICKER_PAD, -PICKER_NOTE_TOP)
  UI.Wrapped(note, PICKER_WIDTH - PICKER_PAD * 2)
  note:SetText(spec.note)
  picker.empty = UI.Label(picker, 13, C.soft)
  picker.empty:SetPoint("TOPLEFT", PICKER_PAD, -(PICKER_LIST_TOP + 4))
  picker.empty:SetText(L["You are in no channel right now."])
  parent:HookScript("OnHide", function() picker:Hide() end)
  picker:Hide()
  return picker
end

local function fillPicker(picker, spec, rows)
  local y = PICKER_LIST_TOP
  local items = spec.items()
  for i, item in ipairs(items) do
    local row = rows[i] or pickerRow(picker, spec, i)
    rows[i] = row
    row.item = item
    row.button:ClearAllPoints()
    row.button:SetPoint("TOPLEFT", PICKER_PAD - 6, -y)
    row.button.line:SetText(item.label)
    row.button.Set(item.on, not item.here)
    row.button:Show()
    y = y + Kit.SWITCH_HEIGHT
  end
  for i = #items + 1, #rows do rows[i].button:Hide() end
  picker.empty:SetShown(#items == 0)
  if #items == 0 then y = y + 24 end
  picker:SetSize(PICKER_WIDTH, y + PICKER_PAD)
end

function Column:Picker(spec)
  local parent = self.parent
  local button = CreateFrame("Button", spec.frame .. "Button", parent)
  button:SetSize(Kit.COLUMN + 12, Kit.SWITCH_HEIGHT)
  button:SetPoint("TOPLEFT", self.x - 6, -self:Take(Kit.SWITCH_HEIGHT))
  button.bg = UI.Box(button)
  UI.Hover(button, button.bg, C.surface, C.surface, 0, 1)
  local line = UI.Label(button, 14, C.text)
  line:SetPoint("TOPLEFT", 6, -8)
  line:SetText(spec.text)
  local summary = UI.Label(button, 14, C.accent, nil, "RIGHT")
  summary:SetPoint("TOPRIGHT", -10, -8)
  summary:SetWidth(Kit.COLUMN - 70)
  local picker, rows = nil, {}
  local function show()
    summary:SetText(spec.summary() .. "  >")
    if picker and picker:IsShown() then fillPicker(picker, spec, rows) end
  end
  button:SetScript("OnClick", function()
    picker = picker or buildPicker(spec, button, parent)
    picker:SetShown(not picker:IsShown())
    show()
  end)
  UI.Tooltip(button, spec.title, spec.hint)
  pickers[#pickers + 1] = Kit.OnRefresh(show)
end

function Kit.ChannelsChanged()
  for _, show in ipairs(pickers) do show() end
end

function Column:Card(title, fill)
  local card = CreateFrame("Frame", nil, self.parent)
  card:SetPoint("TOPLEFT", self.x - CARD_INSET, -self.y)
  card:SetWidth(Kit.COLUMN + CARD_INSET * 2)
  UI.Card(card)
  local inner = Kit.Column(card, CARD_INSET, CARD_TOP)
  inner:Heading(title)
  fill(inner)
  local height = inner.y + CARD_BOTTOM
  card:SetHeight(height)
  self:Take(height + Kit.SECTION_GAP)
  return card
end

function Column:Section(title, entries)
  return self:Card(title, function(inner)
    for _, entry in ipairs(entries) do
      if entry.build then entry.build(inner) else inner:Switch(entry) end
    end
  end)
end

-- How big the logs are, and the only way they are ever cleared: two clicks.
local SURE_FOR = 5
local DETAILS = {
  key = "trace", text = L["Detailed log"],
  hint = L["Every step the shop takes, second by second, for finding out what went wrong. It is what grows the most. Off: conversations, trades and the shop's own log are still kept."],
}

function Kit.Logs(column)
  column:Card(L["Conversations and logs"], function(inner)
    local line = inner:Caption("", C.text)
    inner:Take(24)
    local button = UI.Button(inner.parent, L["Clear the logs"], 170, 30, C.surface, C.text)
    button:SetPoint("TOPLEFT", inner.x, -inner:Take(34))
    local note = inner:Caption("", C.dim, Kit.COLUMN)
    note:SetText(L["Only the last 2 days are kept. Older ones go by themselves when you log in."])
    inner:Take(36)
    inner:Switch(DETAILS)
    local armedAt
    local function show()
      line:SetText(string.format(L["Size now: %s"], ns.Logs.Text()))
      local armed = armedAt and GetTime() - armedAt < SURE_FOR
      button.label:SetText(armed and L["Sure? Click again"] or L["Clear the logs"])
      UI.Color(button.label, armed and C.bad or C.text)
    end
    button:SetScript("OnClick", function()
      if armedAt and GetTime() - armedAt < SURE_FOR then
        armedAt = nil
        ns.Logs.Clear()
        return show()
      end
      armedAt = GetTime()
      show()
      C_Timer.After(SURE_FOR + 0.1, show)
    end)
    Kit.OnRefresh(show)
  end)
end
