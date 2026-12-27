local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Settings = UI.Settings
local Kit = UI.OptionsKit

local Setup = ns.addon:NewModule("Setup", "AceEvent-3.0")
ns.Setup = Setup

local NAME = "PortalShopV2Setup"
local PAD = 24
local WIDTH = Kit.COLUMN + PAD * 2
local HEIGHT = 330
local PAGE_TOP = 76
local BUTTON_WIDTH = 110
local BUTTON_HEIGHT = 30
local FIELD_WIDTH = 120
local DEFAULT_POINT = { "CENTER", UIParent, "CENTER", 0, 60 }

local profile = Kit.Profile

local function find(list, key)
  for _, entry in ipairs(list) do
    if entry.key == key then return entry end
  end
end

local function money(key)
  return function() return ns.Money.Text(profile()[key]) end
end

local STEPS = {
  {
    title = L["Your price"],
    text = L["What people pay you for a portal. Or keep it free and let them tip what they like."],
    switches = { find(Settings.CUSTOMERS, "tipsOnly") },
    fields = { { L["Price"], money("price"), Settings.SetPrice, C.gold } },
  },
  {
    title = L["Your portal key"],
    text = L["Once someone has paid, this key opens their portal. Click the field and press a key or a gamepad button, or leave it empty and click the button in the window."],
    fields = { { L["Portal key"], function() return profile().castKey end, Settings.SetKey, key = true } },
  },
  {
    title = L["Food and water"],
    text = L["Sell conjured food and water by the stack. People whisper or ask in chat, then trade you for it."],
    switches = { find(Settings.SUPPLIES, "supplies") },
    fields = { { L["Price per stack of 20"], money("supplyPrice"), Settings.SetSupplyPrice, C.gold } },
  },
  {
    title = L["Pickups"],
    text = L["Go get people in other cities with a Scroll of Liminal Passage, or with your own Teleport. You port them from there."],
    switches = { find(Settings.GROUP, "pickUp") },
    fields = { { L["Pickup price"], money("pickupPrice"), Settings.SetPickupPrice, C.gold } },
  },
  {
    title = L["Mark yourself"],
    text = L["A mark over your head helps customers find you in a crowd. Your next key press sets it once you have a group."],
    switches = { find(Settings.GROUP, "markSelf") },
  },
  {
    title = L["All set"],
    text = L["Open the shop and Taxi Portal answers whispers and invites. Everything else is in the options. /pshop2 setup brings these steps back."],
  },
}

local frame, counter, back, forward
local pages, boxes = {}, {}
local current = 1

local function switchRow(col, entry)
  local button = UI.Switch(col.parent, Kit.COLUMN + 12, Kit.SWITCH_HEIGHT, entry.text, entry.hint)
  button:SetPoint("TOPLEFT", col.x - 6, -col:Take(Kit.SWITCH_HEIGHT))
  button:SetScript("OnClick", function() Settings.Turn(entry, not Settings.IsOn(entry)) end)
  Kit.OnRefresh(function() button.Set(Settings.IsOn(entry)) end)
end

local function fieldRow(col, spec)
  local label = UI.Label(col.parent, 14, C.text)
  label:SetPoint("TOPLEFT", col.x, -(col.y + 8))
  label:SetText(spec[1])
  local box = (spec.key and Kit.KeyField or Kit.Field)(col.parent, col.x + Kit.COLUMN - FIELD_WIDTH, col.y + 1, FIELD_WIDTH, spec[2], spec[3], spec[4])
  boxes[#boxes + 1] = box
  col:Take(Kit.FIELD_HEIGHT + 8)
end

local function buildPage(step)
  local page = CreateFrame("Frame", nil, frame)
  page:SetPoint("TOPLEFT", 0, -PAGE_TOP)
  page:SetSize(WIDTH, HEIGHT - PAGE_TOP)
  local heading = UI.Title(page, 20, C.text)
  heading:SetPoint("TOPLEFT", PAD, 0)
  heading:SetText(UI.Upper(step.title))
  local text = UI.Wrapped(UI.Label(page, 14, C.soft), Kit.COLUMN)
  text:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -8)
  text:SetText(step.text)
  local controls = CreateFrame("Frame", nil, page)
  controls:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -16)
  controls:SetSize(Kit.COLUMN, 1)
  local col = Kit.Column(controls, 0, 0)
  for _, entry in ipairs(step.switches or {}) do switchRow(col, entry) end
  for _, spec in ipairs(step.fields or {}) do fieldRow(col, spec) end
  return page
end

local function commitFields()
  for _, box in ipairs(boxes) do box:ClearFocus() end
end

local function showStep(index)
  commitFields()
  current = math.max(1, math.min(#STEPS, index))
  for i, page in ipairs(pages) do page:SetShown(i == current) end
  counter:SetText(UI.Upper(string.format(L["Step %d of %d"], current, #STEPS)))
  back:SetShown(current > 1)
  forward.label:SetText(current == #STEPS and L["Open shop"] or L["Next"])
  Kit.RefreshAll()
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
  UI.Header(frame, L["Set up Taxi Portal"], function() frame:Hide() end, { left = PAD })
  counter = UI.Title(frame, 11, C.dim)
  counter:SetPoint("TOPLEFT", PAD, -44)
  for i, step in ipairs(STEPS) do pages[i] = buildPage(step) end
  back = UI.Button(frame, L["Back"], BUTTON_WIDTH, BUTTON_HEIGHT, C.surface, C.soft)
  back:SetPoint("BOTTOMLEFT", PAD, PAD - 6)
  back:SetScript("OnClick", function() Setup:Back() end)
  forward = UI.Button(frame, L["Next"], BUTTON_WIDTH, BUTTON_HEIGHT, C.accent, C.ground)
  forward:SetPoint("BOTTOMRIGHT", -PAD, PAD - 6)
  forward:SetScript("OnClick", function() Setup:Next() end)
  frame:SetScript("OnHide", commitFields)
  frame:Hide()
end

function Setup:Show()
  if not frame then build() end
  frame:Show()
  showStep(1)
end

function Setup:IsShown()
  return frame ~= nil and frame:IsShown()
end

function Setup:Step()
  return current
end

function Setup:Back()
  showStep(current - 1)
end

function Setup:Next()
  if current < #STEPS then
    showStep(current + 1)
    return
  end
  frame:Hide()
  ns.Session:SetOpen(true)
end

function Setup:OnSettingsChanged()
  if self:IsShown() then Kit.RefreshAll() end
end

function Setup:OnEnable()
  self:RegisterMessage(ns.SETTINGS_CHANGED, "OnSettingsChanged")
  if ns.Database.fresh then self:Show() end
end
