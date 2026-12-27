local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Kit = UI.OptionsKit

-- "My words" on the Steam Deck page. The word is spelled with the letters under
-- the field (a Deck has no keyboard), taken from your target or pasted. Then
-- you say it three times. Under it everything learned, to change or delete.
local ROWS = 5
local LINE = 40
local KEYS = { "qwertyuiop", "asdfghjkl'", "zxcvbnm" }
local KEY_GAP = 3

local empty
local field, plate, teach, state, hint, note, count, pad, up, down
local rows = {}
local word, heard              -- the one being taught, what came out so far
local editing                  -- the learned word whose spelling is changed
local first = 1

local function trim(text)
  return (string.gsub(text or "", "^%s*(.-)%s*$", "%1"))
end

local function refresh()
  local list = ns.Words.List()
  first = math.max(1, math.min(first, #list - ROWS + 1))
  for i, row in ipairs(rows) do
    local entry = list[first + i - 1]
    row:SetShown(entry ~= nil)
    if entry then
      row.word = entry.word
      row.name:SetText(entry.word)
      row.heard:SetText(string.format(L["heard as: %s"], table.concat(entry.heard, ", ")))
    end
  end
  note:SetShown(#list == 0)
  count:SetText(#list > 0 and string.format("%d", #list) or "")
  up:SetShown(first > 1)
  down:SetShown(first + ROWS - 1 < #list)
end

local function steps()
  local out = {}
  for i = 1, ns.Words.TIMES do
    out[i] = heard[i] and UI.Colored(string.format("%d. \"%s\"", i, heard[i]), C.text)
      or UI.Colored(string.format("%d. ...", i), i == #heard + 1 and C.gold or C.faint)
  end
  return table.concat(out, "    ")
end

local function paint(key)
  local on = word ~= nil
  ns.Ear.Paint(plate, key)
  pad:SetShown(not on)
  teach.label:SetText(UI.Upper(on and L["Cancel"] or editing and L["Save"] or L["Teach"]))
  if on then
    hint:SetText(string.format(L["Hold %s, say \"%s\", let go. %d more."], ns.Voice.Button(), word, ns.Words.TIMES - #heard))
    state:SetText(steps())
  end
  hint:SetShown(on)
  empty:SetShown(not on and (field:GetText() or "") == "")
end

local function said(text, color)
  state:SetText(UI.Colored(text, color or C.good))
end

local function stop()
  word, heard, editing = nil, nil, nil
  field:SetText("")
  field:ClearFocus()
  paint()
  refresh()
end

local function start()
  if word then
    stop()
    return state:SetText("")
  end
  local text = trim(field:GetText())
  if #text < 2 then
    field:SetFocus()
    return said(L["Spell the word first."], C.gold)
  end
  if editing then
    ns.Words.Rename(editing, text)
    stop()
    return said(string.format(L["Saved: %s"], text))
  end
  word, heard = text, {}
  field:SetText("")
  field:SetFocus()
  paint()
end

-- What the app wrote. While you spell, it is only a start for the letters.
local function came()
  if not word then return end
  local text = string.gsub(field:GetText() or "", "^[%s%p]*(.-)[%s%p]*$", "%1")
  if text == "" then return end
  heard[#heard + 1] = text
  field:SetText("")
  if #heard < ns.Words.TIMES then return paint() end
  local done, new = word, ns.Words.Learn(word, heard)
  stop()
  said(new > 0 and string.format(L["Learned: %s"], done) or string.format(L["\"%s\" comes out right already."], done))
end

local function onKey(key)
  if key == "F10" then
    field:HighlightText()
    if WowVoiceIndicator then WowVoiceIndicator:Hide() end
  end
  paint(key)
  if key == "F5" or key == "F6" or key == "F9" then came() end
end

local function write(text)
  field:SetText(text)
  field:SetFocus()
  field:SetCursorPosition(#text)
end

-- The first letter of every word is a big one, as in names.
local function letter(char)
  local text = field:GetText() or ""
  write(text .. ((text == "" or string.find(text, "[%s']$")) and string.upper(char) or char))
end

local function key(text, width, action, color)
  local button = UI.Button(pad, text, width, 28, C.surface, color or C.text)
  button:SetScript("OnClick", action)
  return button
end

local function buildPad(inner)
  local wide = math.floor((Kit.COLUMN - KEY_GAP * 9) / 10)
  pad = CreateFrame("Frame", nil, inner.parent)
  pad:SetSize(Kit.COLUMN, 4 * 31)
  pad:SetPoint("TOPLEFT", inner.x, -inner.y)
  for r, line in ipairs(KEYS) do
    for i = 1, #line do
      local char = string.sub(line, i, i)
      key(string.upper(char), wide, function() letter(char) end)
        :SetPoint("TOPLEFT", (i - 1) * (wide + KEY_GAP), -(r - 1) * 31)
    end
  end
  local x = #KEYS[3] * (wide + KEY_GAP)
  key("<", wide * 3 + KEY_GAP * 2, function()
    local text = field:GetText() or ""
    -- A letter of another alphabet is more than one byte.
    write((string.gsub(text, "[%z\1-\127\194-\244][\128-\191]*$", "")))
  end, C.gold):SetPoint("TOPLEFT", x, -62)
  local third = math.floor((Kit.COLUMN - KEY_GAP * 2) / 3)
  key(L["Space"], third, function() write((field:GetText() or "") .. " ") end):SetPoint("TOPLEFT", 0, -93)
  key(L["My target"], third, function()
    local name = ns.UnitFullName("target")
    if name then write(name) else said(L["You have no target."], C.gold) end
  end, C.gold):SetPoint("TOPLEFT", third + KEY_GAP, -93)
  key(L["Paste"], third, function()
    local name = ns.Clip.Text()
    if name then write(name) else said(L["Nothing is copied."], C.gold) end
  end, C.gold):SetPoint("TOPLEFT", (third + KEY_GAP) * 2, -93)
end

local function buildRow(parent, x, y, i)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(Kit.COLUMN, LINE)
  row:SetPoint("TOPLEFT", x, -y)
  row.name = UI.Title(row, 15, C.text)
  row.name:SetPoint("TOPLEFT", 0, -3)
  row.name:SetWidth(Kit.COLUMN - 150)
  row.heard = UI.Label(row, 12, C.dim)
  row.heard:SetPoint("TOPLEFT", 0, -21)
  row.heard:SetWidth(Kit.COLUMN - 150)
  local delete = UI.Button(row, L["Delete"], 68, 26, C.surface, C.bad)
  delete:SetPoint("RIGHT", 0, 0)
  delete:SetScript("OnClick", function()
    local gone = row.word
    ns.Words.Forget(gone)
    stop()
    said(string.format(L["Deleted: %s"], gone), C.gold)
  end)
  local change = UI.Button(row, L["Edit"], 60, 26, C.surface, C.gold)
  change:SetPoint("RIGHT", delete, "LEFT", -5, 0)
  change:SetScript("OnClick", function()
    stop()
    editing = row.word
    write(row.word)
    paint()
    said(string.format(L["Change \"%s\" and press Save."], row.word), C.gold)
  end)
  row:EnableMouseWheel(true)
  row:SetScript("OnMouseWheel", function(_, delta) first = first - delta refresh() end)
  rows[i] = row
end

function Kit.Words(inner)
  inner:Caption(L["Dictation writes something else than you say? Spell the word, press Teach and say it 3 times."], nil, Kit.COLUMN)
  inner:Take(40)
  field = UI.Field(inner.parent, Kit.COLUMN - 98, 32)
  field:SetPoint("TOPLEFT", inner.x, -inner.y)
  empty = UI.Label(field, 14, C.dim)
  empty:SetPoint("LEFT", 10, 0)
  empty:SetText(L["A word, for example Frost"])
  hint = UI.Label(field, 14, C.gold)
  hint:SetPoint("LEFT", 10, 0)
  hint:Hide()
  field:SetScript("OnTextChanged", function(self)
    local text = self:GetText() or ""
    empty:SetShown(text == "" and word == nil)
    hint:SetAlpha(text == "" and 1 or 0)
  end)
  field:SetScript("OnEnterPressed", start)
  field:SetScript("OnEscapePressed", function() stop() state:SetText("") end)
  field:HookScript("OnEditFocusLost", function() paint() end)
  teach = UI.Button(inner.parent, UI.Upper(L["Teach"]), 88, 30, C.accent, C.ground)
  teach:SetPoint("TOPLEFT", inner.x + Kit.COLUMN - 88, -inner.y - 1)
  teach:SetScript("OnClick", start)
  inner:Take(40)
  plate = ns.Ear.Plate(inner.parent)
  plate:SetPoint("TOPLEFT", inner.x, -inner.y)
  plate:SetScript("OnClick", function() field:SetFocus() end)
  state = UI.Label(inner.parent, 13, C.soft)
  state:SetPoint("LEFT", plate, "RIGHT", 10, 0)
  inner:Take(30)
  buildPad(inner)
  inner:Take(4 * 31 + 8)
  local head = UI.Title(inner.parent, 12, C.accent)
  head:SetPoint("TOPLEFT", inner.x, -inner.y - 4)
  head:SetText(UI.Upper(L["Learned words"]))
  count = UI.Label(inner.parent, 12, C.dim)
  count:SetPoint("LEFT", head, "RIGHT", 8, 0)
  down = UI.Button(inner.parent, L["More"], 60, 20, C.surface, C.soft)
  down:SetPoint("TOPLEFT", inner.x + Kit.COLUMN - 60, -inner.y)
  down:SetScript("OnClick", function() first = first + ROWS refresh() end)
  up = UI.Button(inner.parent, L["Previous"], 74, 20, C.surface, C.soft)
  up:SetPoint("RIGHT", down, "LEFT", -5, 0)
  up:SetScript("OnClick", function() first = first - ROWS refresh() end)
  inner:Take(26)
  note = UI.Label(inner.parent, 13, C.dim)
  note:SetPoint("TOPLEFT", inner.x, -inner.y - 4)
  note:SetText(L["Nothing learned yet."])
  for i = 1, ROWS do buildRow(inner.parent, inner.x, inner:Take(LINE), i) end
  ns.Ear.Hang(field, onKey)
  Kit.WordsParts = { field = field, teach = teach, rows = rows, letter = letter }
  paint()
  Kit.OnRefresh(refresh)
end
