local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Kit = UI.OptionsKit

-- The card "My words" on the Steam Deck page: type a word, press Teach and say
-- it three times with R4 held.
local ROWS = 5
local LINE = 38

local field, teach, say, hint, state, mic, note
local rows = {}
local word, heard              -- the one being taught, what came out so far
local first = 1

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
end

local function steps()
  local out = {}
  for i = 1, ns.Words.TIMES do
    out[i] = heard[i] and UI.Colored(string.format("%d. \"%s\"", i, heard[i]), C.text)
      or UI.Colored(string.format("%d. ...", i), i == #heard + 1 and C.gold or C.faint)
  end
  return table.concat(out, "    ")
end

local function paint(phase)
  local on = word ~= nil
  field:SetShown(not on)
  say:SetShown(on)
  teach.label:SetText(UI.Upper(on and L["Cancel"] or L["Teach"]))
  if not on then return end
  local ear = phase == "listen" and { L["Listening..."], C.bad } or phase == "work" and { L["Writing it down..."], C.gold }
    or { string.format(L["Hold R4 and say \"%s\""], word), C.gold }
  hint:SetText(ear[1])
  UI.Color(hint, ear[2])
  UI.Tint(mic, ear[2])
  state:SetText(steps())
end

local function finish()
  local new = ns.Words.Learn(word, heard)
  local text = new > 0 and string.format(L["Learned: %s"], word) or string.format(L["\"%s\" comes out right already."], word)
  word, heard = nil, nil
  say:ClearFocus()
  say:SetText("")
  field:SetText("")
  paint()
  state:SetText(UI.Colored(text, C.good))
  refresh()
end

local function start()
  if word then
    word, heard = nil, nil
    say:ClearFocus()
    say:SetText("")
    state:SetText("")
    return paint()
  end
  local text = string.gsub(field:GetText() or "", "^%s*(.-)%s*$", "%1")
  if #text < 2 then return field:SetFocus() end
  word, heard = text, {}
  field:ClearFocus()
  paint()
  say:SetText("")
  say:SetFocus()
end

local function came()
  local text = string.gsub(say:GetText() or "", "^[%s%p]*(.-)[%s%p]*$", "%1")
  if not word or text == "" then return end
  heard[#heard + 1] = text
  say:SetText("")
  if #heard >= ns.Words.TIMES then return finish() end
  paint()
end

local function buildRow(inner, i)
  local row = CreateFrame("Frame", nil, inner.parent)
  row:SetSize(Kit.COLUMN, LINE)
  row:SetPoint("TOPLEFT", inner.x, -inner:Take(LINE))
  row.name = UI.Title(row, 14, C.text)
  row.name:SetPoint("TOPLEFT", 0, -3)
  row.heard = UI.Label(row, 12, C.dim)
  row.heard:SetPoint("TOPLEFT", 0, -20)
  row.heard:SetWidth(Kit.COLUMN - 34)
  local away = UI.Close(row, function()
    ns.Words.Forget(row.word)
    refresh()
  end)
  away:SetPoint("RIGHT", 0, 0)
  row:EnableMouseWheel(true)
  row:SetScript("OnMouseWheel", function(_, delta) first = first - delta refresh() end)
  rows[i] = row
end

function Kit.Words(inner)
  local text = inner:Caption(L["Dictation writes something else than you say? Type the word, press Teach and say it 3 times."], nil, Kit.COLUMN)
  inner:Take(40)
  field = UI.Field(inner.parent, Kit.COLUMN - 98, 32)
  field:SetPoint("TOPLEFT", inner.x, -inner.y)
  local empty = UI.Label(field, 14, C.dim)
  empty:SetPoint("LEFT", 10, 0)
  empty:SetText(L["A word, for example Frost"])
  field:SetScript("OnTextChanged", function(self) empty:SetShown((self:GetText() or "") == "") end)
  field:SetScript("OnEnterPressed", start)
  field:SetScript("OnEscapePressed", field.ClearFocus)
  say = UI.Field(inner.parent, Kit.COLUMN - 98, 32)
  say:SetPoint("TOPLEFT", inner.x, -inner.y)
  say:SetTextColor(0, 0, 0, 0)
  if say.SetBlinkSpeed then say:SetBlinkSpeed(0) end
  say:SetTextInsets(4000, 0, 0, 0)
  mic = say:CreateTexture(nil, "OVERLAY")
  mic:SetTexture(UI.MIC)
  mic:SetSize(16, 16)
  mic:SetPoint("LEFT", 10, 0)
  hint = UI.Label(say, 14, C.gold)
  hint:SetPoint("LEFT", 34, 0)
  say:SetScript("OnEscapePressed", start)
  teach = UI.Button(inner.parent, UI.Upper(L["Teach"]), 88, 30, C.accent, C.ground)
  teach:SetPoint("TOPLEFT", inner.x + Kit.COLUMN - 88, -inner.y - 1)
  teach:SetScript("OnClick", start)
  inner:Take(42)
  state = UI.Label(inner.parent, 13, C.soft)
  state:SetPoint("TOPLEFT", inner.x, -inner:Take(26))
  note = UI.Label(inner.parent, 13, C.dim)
  note:SetPoint("TOPLEFT", inner.x, -inner.y - 4)
  note:SetText(L["Nothing learned yet."])
  for i = 1, ROWS do buildRow(inner, i) end
  ns.Voice.Watch(say, paint, came)
  Kit.WordsParts = { field = field, say = say, teach = teach }
  paint()
  Kit.OnRefresh(refresh)
  return text
end
