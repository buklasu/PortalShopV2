local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

local LogWindow = {}
ns.LogWindow = LogWindow

local INSET = 14
local SCROLL_STEP = 40
local SELECT_WIDTH = 100

local box, empty
local content = ""

local function header()
  return string.format(L["Taxi Portal %s, %s, in %s"], ns.AddonVersion(), date("%Y-%m-%d"), ns.Portals:Where())
end

local function build(page)
  local well = CreateFrame("Frame", "PortalShopV2Log", page)
  well:SetPoint("TOPLEFT", INSET, -8)
  well:SetPoint("BOTTOMRIGHT", -INSET, 8)
  UI.Card(well, C.field, C.line)
  local scroll = CreateFrame("ScrollFrame", nil, well)
  scroll:SetPoint("TOPLEFT", 12, -10)
  scroll:SetPoint("BOTTOMRIGHT", -12, 10)
  UI.Scroll(scroll, SCROLL_STEP)
  box = CreateFrame("EditBox", "PortalShopV2LogText", scroll)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetMaxLetters(0)
  box:SetFontObject("ChatFontNormal")
  UI.Readable(box, UI.BODY_FONT, 13)
  UI.Color(box, C.soft)
  box:SetWidth(ns.Hub.BODY_WIDTH - INSET * 2 - 24)
  scroll:SetScrollChild(box)
  UI.FollowCursor(box, scroll)
  UI.ReadOnly(box, function() return content end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  empty = UI.Label(well, 14, C.dim)
  empty:SetPoint("TOPLEFT", 14, -14)
  empty:SetText(L["Nothing logged yet."])
  page:HookScript("OnHide", function() box:ClearFocus() end)
end

local function show()
  local any = #ns.Log.Entries() > 0
  content = any and ns.Log.Text(header()) or ""
  box:SetText(content)
  empty:SetShown(not any)
end

local function selectAll()
  if content == "" then return end
  box:SetFocus()
  box:HighlightText()
end

local function buildFooter(holder)
  local button = UI.Button(holder, L["Select all"], SELECT_WIDTH, 30, C.surface, C.text)
  button:SetPoint("LEFT", INSET, 0)
  button:SetScript("OnClick", selectAll)
  return INSET + SELECT_WIDTH + 12
end

ns.Hub:AddPage({
  key = "log", name = L["Log"], subtitle = L["Every request Taxi Portal saw and what it did with it."],
  note = L["Press Ctrl+C to copy what is selected."], build = build, show = show, footer = buildFooter,
})

function LogWindow:Show()
  ns.Hub:Show("log")
end
