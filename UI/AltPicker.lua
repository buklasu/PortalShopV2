local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

-- "Alt of...": whose other character is the player in the open conversation.
local AltPicker = {}
ns.AltPicker = AltPicker

local ROWS = 7
local frame, who, first
local found = {}

local function fill()
  local wanted = frame.field:GetText() or ""
  wipe(found)
  for _, name in ipairs(ns.Alts.Owners()) do
    local score = ns.Similar.Score(wanted, name)
    if score then found[#found + 1] = { name = name, score = score } end
  end
  table.sort(found, function(a, b)
    if a.score ~= b.score then return a.score < b.score end
    return string.lower(a.name) < string.lower(b.name)
  end)
  first = math.max(1, math.min(first, #found - ROWS + 1))
  for i, row in ipairs(frame.rows) do
    local one = found[first + i - 1]
    row:SetShown(one ~= nil)
    if one then
      row.name = one.name
      row.label:SetText(one.name)
    end
  end
  frame.up:SetShown(first > 1)
  frame.down:SetShown(first + ROWS - 1 < #found)
  frame.none:SetShown(#found == 0)
  frame:SetHeight(94 + ROWS * (ns.small and 34 or 28) + (#found > ROWS and 38 or 8))
  frame.hint:SetShown(wanted == "")
end

local function page(step)
  first = first + step * ROWS
  fill()
end

local function build(parent)
  local small = ns.small
  local width, line = small and 300 or 250, small and 34 or 28
  frame = CreateFrame("Frame", "PortalShopV2AltPicker", parent)
  frame:SetFrameStrata("DIALOG")
  frame:SetSize(width, 96 + ROWS * line + 34)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  UI.Window(frame)
  frame.title = UI.Title(frame, 15, C.text)
  frame.title:SetPoint("TOPLEFT", 16, -16)
  frame.title:SetWidth(width - 50)
  UI.Close(frame, function() frame:Hide() end):SetPoint("TOPRIGHT", -8, -8)
  frame.field = UI.Field(frame, width - 32, 30)
  frame.field:SetPoint("TOPLEFT", 16, -44)
  frame.hint = UI.Label(frame.field, 13, C.dim)
  frame.hint:SetPoint("LEFT", 10, 0)
  frame.field:SetScript("OnTextChanged", function() first = 1 fill() end)
  frame.field:SetScript("OnEscapePressed", function() frame:Hide() end)
  frame.field:SetScript("OnEnterPressed", frame.field.ClearFocus)
  ns.Voice.Watch(frame.field, function(phase)
    frame.hint:SetText(phase == "listen" and L["Listening..."] or phase == "work" and L["Writing it down..."] or L["Search a friend"])
  end)
  frame.hint:SetText(L["Search a friend"])
  frame.rows = {}
  for i = 1, ROWS do
    local row = UI.Button(frame, "", width - 32, line - 3, C.surface, C.text)
    row:SetPoint("TOPLEFT", 16, -84 - (i - 1) * line)
    row:SetScript("OnClick", function()
      frame:Hide()
      ns.Alts.Link(who, row.name)
    end)
    frame.rows[i] = row
  end
  frame.none = UI.Label(frame, 13, C.dim)
  frame.none:SetPoint("TOPLEFT", 18, -92)
  frame.none:SetText(L["No such friend."])
  frame.up = UI.Button(frame, L["Previous"], 90, 26, C.raised, C.soft)
  frame.up:SetPoint("BOTTOMLEFT", 16, 14)
  frame.up:SetScript("OnClick", function() page(-1) end)
  frame.down = UI.Button(frame, L["More"], 90, 26, C.raised, C.soft)
  frame.down:SetPoint("BOTTOMRIGHT", -16, 14)
  frame.down:SetScript("OnClick", function() page(1) end)
  frame:EnableMouseWheel(true)
  frame:SetScript("OnMouseWheel", function(_, delta) first = first - delta fill() end)
end

function AltPicker.Open(parent, name)
  if not frame then build(parent) end
  if frame:IsShown() and who == name then return frame:Hide() end
  who, first = name, 1
  frame:ClearAllPoints()
  -- The small window's panel is at the bottom of the screen: over it there.
  if ns.small then
    frame:SetPoint("BOTTOM", parent, "TOP", 0, 6)
  else
    frame:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -14, -164)
  end
  frame.title:SetText(string.format(L["%s is an alt of"], name))
  frame:Show()
  frame.field:SetText("")
  fill()
end

function AltPicker.Close()
  if frame then frame:Hide() end
end
