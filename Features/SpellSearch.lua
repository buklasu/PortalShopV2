local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

-- Dictating into the search of the game's spellbook: there it can only be a
-- spell of yours, so what was heard is held against your own spells and nothing
-- else. The likeliest goes into the search, the next ones wait under it.

local SpellSearch = ns.addon:NewModule("SpellSearch", "AceEvent-3.0")
ns.SpellSearch = SpellSearch

local MOST = 5
local SURE = 0.42
local LOOKS_EVERY = 0.25
local BOOKS = { "spellbook", "playerspells", "classtalent" }

local names, icons = {}, {}
local known = false
local hooked = {}
local panel

local function add(name, icon)
  name = ns.Text(name)
  if not name or name == "" or icons[name] ~= nil then return end
  names[#names + 1] = name
  icons[name] = icon or false
end

local function readBook()
  names, icons = {}, {}
  local book = C_SpellBook
  local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
  if book and book.GetNumSpellBookSkillLines and bank ~= nil then
    for i = 1, ns.Number(book.GetNumSpellBookSkillLines()) or 0 do
      local line = book.GetSpellBookSkillLineInfo(i)
      for slot = line and line.itemIndexOffset + 1 or 1, line and line.itemIndexOffset + line.numSpellBookItems or 0 do
        local ok, name = pcall(book.GetSpellBookItemName, slot, bank)
        local okIcon, icon = pcall(book.GetSpellBookItemTexture, slot, bank)
        if ok then add(name, okIcon and icon) end
      end
    end
  elseif GetNumSpellTabs and GetSpellBookItemName then
    for i = 1, GetNumSpellTabs() do
      local _, _, offset, count = GetSpellTabInfo(i)
      for slot = offset + 1, offset + count do
        local ok, name = pcall(GetSpellBookItemName, slot, "spell")
        add(ok and name, GetSpellBookItemTexture and GetSpellBookItemTexture(slot, "spell"))
      end
    end
  end
  known = #names > 0
end

function SpellSearch.Names()
  if not known then pcall(readBook) end
  return names
end

local function put(box, name)
  box:SetText(name)
  if box.SetCursorPosition then box:SetCursorPosition(#name) end
end

local function hide()
  if panel then panel:Hide() end
end

local function build()
  panel = CreateFrame("Frame", "PortalShopV2Spells", UIParent)
  panel:SetFrameStrata("TOOLTIP")
  panel:SetWidth(230)
  panel:EnableMouse(true)
  UI.Window(panel)
  panel.title = UI.Title(panel, 11, C.dim)
  panel.title:SetPoint("TOPLEFT", 14, -12)
  panel.title:SetText(UI.Upper(L["Your spells"]))
  panel.rows = {}
  for i = 1, MOST do
    local row = CreateFrame("Button", nil, panel)
    row:SetSize(206, 28)
    row:SetPoint("TOPLEFT", 12, -28 - (i - 1) * 29)
    row.bg = UI.Box(row)
    UI.Hover(row, row.bg, C.surface, UI.Lighten(C.surface, 0.1))
    row.icon = UI.Icon(row, 22)
    row.icon:SetPoint("LEFT", 3, 0)
    row.label = UI.Title(row, 14, C.text)
    row.label:SetPoint("LEFT", 32, 0)
    row:SetScript("OnClick", function()
      put(panel.box, row.name)
      hide()
    end)
    panel.rows[i] = row
  end
end

local function offer(box, found)
  if #found < 2 then return hide() end
  if not panel then build() end
  panel.box = box
  for i, row in ipairs(panel.rows) do
    local one = found[i]
    row:SetShown(one ~= nil)
    if one then
      row.name = one.name
      row.label:SetText(one.name)
      UI.Color(row.label, i == 1 and C.gold or C.text)
      row.icon:SetTexture(icons[one.name] or UI.UNKNOWN_ICON)
    end
  end
  panel:SetHeight(40 + #found * 29)
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -6)
  panel:Show()
end

-- What was said is in the box: which spell is it?
function SpellSearch.Heard(box)
  local text = box:GetText() or ""
  if text == "" then return end
  local found = ns.Similar.Rank(ns.Words.Fix(text), SpellSearch.Names(), MOST)
  local best = found[1]
  if ns.Trace then pcall(ns.Trace.Add, "SPELL", text, best and best.name or "-") end
  if not best then return end
  if best.off <= SURE then put(box, best.name) end
  offer(box, found)
end

local function ofBook(frame)
  for _ = 1, 8 do
    if type(frame) ~= "table" or not frame.GetName then return false end
    local name = frame:GetName()
    if name then
      name = string.lower(name)
      for _, part in ipairs(BOOKS) do if string.find(name, part, 1, true) then return true end end
    end
    frame = frame.GetParent and frame:GetParent()
  end
  return false
end

local function hook(box)
  hooked[box] = true
  box:HookScript("OnKeyDown", function(self, pressed)
    if not (IsShiftKeyDown() and IsControlKeyDown()) or InCombatLockdown() then return end
    if pressed == "F10" then
      -- Said again: in place of the last one.
      self:HighlightText()
      hide()
    elseif pressed == "F5" or pressed == "F6" or pressed == "F9" then
      SpellSearch.Heard(self)
    end
  end)
  box:HookScript("OnHide", hide)
end

function SpellSearch:OnEnable()
  self:RegisterEvent("SPELLS_CHANGED", function() known = false end)
  if not ns.Voice.Available() or not GetCurrentKeyBoardFocus then return end
  local wait = 0
  SpellSearch.watch = CreateFrame("Frame")
  SpellSearch.watch:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - elapsed
    if wait > 0 then return end
    wait = LOOKS_EVERY
    local box = GetCurrentKeyBoardFocus()
    if box and not hooked[box] and ofBook(box) then hook(box) end
  end)
end
