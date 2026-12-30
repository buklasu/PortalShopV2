local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

local Hub = ns.addon:NewModule("Hub", "AceEvent-3.0")
ns.Hub = Hub

local NAME = "PortalShopV2Hub"
local SIDE = 200
local INSET = 10
local HEAD = 74
local FOOT = 54
Hub.BODY_WIDTH = 860
Hub.BODY_HEIGHT = 602
local WIDTH = SIDE + INSET * 2 + Hub.BODY_WIDTH
local HEIGHT = HEAD + Hub.BODY_HEIGHT + FOOT
local NAV_TOP = 84
local NAV_HEIGHT = 30
local NAV_WIDTH = SIDE - 16
local NAV_ICON = 16
local ICON_SIZE = 18
local ICON_GAP = 4
local ICONS_MAX = 6
local DONE_WIDTH = 90
local TICK = 1
local MINUTE, HOUR = 60, 3600
local DEFAULT_POINT = { "CENTER", UIParent, "CENTER", 0, 40 }

local GROUPS = {
  { title = L["Selling"], keys = { "shop", "whispers", "ads", "supplies", "chat", "trade", "tavern" } },
  { title = L["Window"], keys = { "look", "deck" } },
  { title = L["Records"], keys = { "earnings", "log", "blocked" } },
}

local frame, side, body, foot, title, subtitle
local specs, built, navs, icons = {}, {}, {}, {}
local current = "shop"

function Hub:AddPage(spec)
  specs[spec.key] = spec
end

local function paintNav(nav)
  local on = nav.key == current
  nav.bg:SetColor(C.surface, on and 1 or nav.hover and 0.6 or 0)
  nav.bar:SetShown(on)
  local color = on and C.text or nav.hover and C.soft or C.dim
  UI.Color(nav.label, color)
  UI.Tint(nav.icon, color)
end

local function buildNav(key, y, index)
  local nav = CreateFrame("Button", "PortalShopV2Nav" .. index, side)
  nav:SetSize(NAV_WIDTH, NAV_HEIGHT)
  nav:SetPoint("TOPLEFT", 8, -y)
  nav.key = key
  nav.bg = UI.Box(nav)
  nav.bar = nav:CreateTexture(nil, "ARTWORK")
  nav.bar:SetSize(3, NAV_HEIGHT)
  nav.bar:SetPoint("LEFT", 0, 0)
  UI.Paint(nav.bar, C.accent)
  nav.icon = UI.Glyph(nav, key, NAV_ICON)
  nav.icon:SetPoint("LEFT", 12, 0)
  nav.label = UI.Title(nav, 14, C.soft)
  nav.label:SetPoint("LEFT", nav.icon, "RIGHT", 9, 0)
  nav.label:SetText(specs[key].name)
  nav.count = UI.Label(nav, 12, C.dim, nil, "RIGHT")
  nav.count:SetPoint("RIGHT", -10, 0)
  nav:HookScript("OnEnter", function()
    nav.hover = true
    paintNav(nav)
  end)
  nav:HookScript("OnLeave", function()
    nav.hover = false
    paintNav(nav)
  end)
  nav:SetScript("OnClick", function() Hub:Select(key) end)
  navs[#navs + 1] = nav
  paintNav(nav)
end

local function buildNavs()
  local y, index = NAV_TOP, 0
  for _, group in ipairs(GROUPS) do
    local label = UI.Title(side, 10, C.faint)
    label:SetPoint("TOPLEFT", 18, -(y + 12))
    label:SetText(UI.Upper(group.title))
    y = y + 30
    for _, key in ipairs(group.keys) do
      if specs[key] then
        index = index + 1
        buildNav(key, y, index)
        y = y + NAV_HEIGHT + 2
      end
    end
    y = y + 6
  end
end

local function buildBrand()
  local name = UI.Title(side, 21, UI.HeadColor())
  name:SetPoint("TOPLEFT", 16, -18)
  name:SetText("TAXI PORTAL")
  for i = 1, ICONS_MAX do
    local icon = UI.Icon(side, ICON_SIZE)
    icon:SetPoint("TOPLEFT", 16 + (i - 1) * (ICON_SIZE + ICON_GAP), -48)
    icons[i] = icon
  end
  side.portals = UI.Label(side, 12, C.dim)
  local rule = side:CreateTexture(nil, "BORDER")
  rule:SetPoint("TOPLEFT", 0, -NAV_TOP + 2)
  rule:SetPoint("TOPRIGHT", 0, -NAV_TOP + 2)
  rule:SetHeight(1)
  UI.Paint(rule, C.line)
end

local function versionText()
  if ns.IsDevBuild() then return L["Development build"] end
  return string.format(L["Version %s"], ns.AddonVersion() .. " " .. ns.BUILD)
end

local function buildSideFoot()
  local card = CreateFrame("Frame", nil, side)
  card:SetSize(SIDE - 24, 38)
  card:SetPoint("BOTTOMLEFT", 12, 64)
  UI.Card(card)
  side.dot = UI.Dot(card, 7)
  side.dot:SetPoint("LEFT", 11, 0)
  side.open = UI.Title(card, 14, C.text)
  side.open:SetPoint("LEFT", side.dot, "RIGHT", 7, 0)
  side.time = UI.Label(card, 12, C.dim)
  side.time:SetPoint("LEFT", side.open, "RIGHT", 6, 0)
  side.toggle = UI.Toggle(card, function() ns.Session:SetOpen(not ns.Session:IsOpen()) end)
  side.toggle:SetPoint("RIGHT", -9, 0)
  UI.Tooltip(side.toggle, L["Shop"],
    L["Open: whispers and chat requests are answered and invited. Closed: nothing is sent."])
  local credit = UI.Credit(side, nil, string.format(L["Made by the team behind Streambliss: %s"], UI.WEBSITE))
  credit:SetPoint("BOTTOMLEFT", 16, 32)
  local version = UI.Label(side, 12, C.faint)
  version:SetPoint("BOTTOMLEFT", 16, 14)
  version:SetText(versionText())
end

local function openTime()
  local seconds = ns.Session:OpenFor()
  if not seconds then return "" end
  if seconds < HOUR then return string.format(L["%d min"], math.floor(seconds / MINUTE)) end
  return string.format(L["%d h %d min"], math.floor(seconds / HOUR), math.floor(seconds % HOUR / MINUTE))
end

local function refreshOpen()
  local open = ns.Session:IsOpen() or ns.Demo:Active()
  side.toggle.Set(open)
  UI.Tint(side.dot, open and C.good or C.faint)
  side.open:SetText(open and L["Shop open"] or L["Shop closed"])
  side.time:SetText(open and openTime() or "")
end

local function refreshBrand()
  local offered = ns.Portals:Offered()
  local shown = math.min(#offered, ICONS_MAX)
  for i, icon in ipairs(icons) do
    local portal = offered[i]
    icon:SetShown(i <= shown)
    if portal and i <= shown then icon:SetTexture(ns.CityIcon(portal) or UI.UNKNOWN_ICON) end
  end
  side.portals:ClearAllPoints()
  side.portals:SetPoint("TOPLEFT", 16 + shown * (ICON_SIZE + ICON_GAP) + (shown > 0 and 2 or 0), -50)
  side.portals:SetText(string.format(L["%d portals"], #offered))
end

local function refreshSide()
  refreshOpen()
  refreshBrand()
  for _, nav in ipairs(navs) do
    local count = specs[nav.key].count
    nav.count:SetText(count and count() or "")
    paintNav(nav)
  end
end

local function holderFor(key)
  if built[key] then return built[key] end
  local spec = specs[key]
  local holder = { page = CreateFrame("Frame", nil, body), foot = CreateFrame("Frame", nil, foot) }
  holder.page:SetAllPoints()
  holder.foot:SetPoint("TOPLEFT")
  holder.foot:SetPoint("BOTTOMRIGHT", -(DONE_WIDTH + 24), 0)
  local x = spec.footer and spec.footer(holder.foot) or 14
  if spec.note then
    local note = UI.Label(holder.foot, 13, C.faint)
    note:SetPoint("LEFT", x, 0)
    note:SetText(spec.note)
  end
  spec.build(holder.page)
  built[key] = holder
  return holder
end

function Hub:Select(key)
  if not specs[key] or not frame then return end
  current = key
  local shown = holderFor(key)
  for _, holder in pairs(built) do
    holder.page:SetShown(holder == shown)
    holder.foot:SetShown(holder == shown)
  end
  local spec = specs[key]
  title:SetText(UI.Upper(spec.name))
  subtitle:SetText(spec.subtitle or "")
  refreshSide()
  if spec.show then spec.show() end
end

local function savePosition(self)
  local left, top = self:GetLeft(), self:GetTop()
  if left and top then ns.db.profile.hubPosition = { left, top } end
end

local function buildMain()
  title = UI.Title(frame, 24, C.text)
  title:SetPoint("TOPLEFT", SIDE + INSET + 14, -20)
  subtitle = UI.Label(frame, 13, C.dim)
  subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
  local close = UI.Close(frame, function() frame:Hide() end)
  close:SetPoint("TOPRIGHT", -10, -10)
  body = CreateFrame("Frame", nil, frame)
  body:SetSize(Hub.BODY_WIDTH, Hub.BODY_HEIGHT)
  body:SetPoint("TOPLEFT", SIDE + INSET, -HEAD)
  foot = CreateFrame("Frame", nil, frame)
  foot:SetSize(Hub.BODY_WIDTH, FOOT)
  foot:SetPoint("BOTTOMLEFT", SIDE + INSET, 0)
  local done = UI.Button(foot, L["Done"], DONE_WIDTH, 30, C.accent, C.ground)
  done:SetPoint("RIGHT", -14, 0)
  done:SetScript("OnClick", function() frame:Hide() end)
end

local function build()
  frame = CreateFrame("Frame", NAME, UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  UI.Lift(frame, 300)
  UI.Movable(frame, savePosition)
  local position = ns.db.profile.hubPosition
  if position then
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position[1], position[2])
  else
    frame:SetPoint(unpack(DEFAULT_POINT))
  end
  UI.Window(frame)
  UI.Closable(NAME)
  side = CreateFrame("Frame", nil, frame)
  side:SetPoint("TOPLEFT")
  side:SetPoint("BOTTOMLEFT")
  side:SetWidth(SIDE)
  local rule = frame:CreateTexture(nil, "BORDER")
  rule:SetPoint("TOPLEFT", SIDE, 0)
  rule:SetPoint("BOTTOMLEFT", SIDE, 0)
  rule:SetWidth(1)
  UI.Paint(rule, C.line)
  buildBrand()
  buildNavs()
  buildSideFoot()
  buildMain()
  for _, group in ipairs(GROUPS) do
    for _, key in ipairs(group.keys) do
      if specs[key] then holderFor(key) end
    end
  end
  local elapsed = 0
  frame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < TICK then return end
    elapsed = 0
    refreshOpen()
  end)
  frame:Hide()
end

function Hub:Show(key)
  if not frame then build() end
  frame:Show()
  self:Select(key or current)
end

function Hub:Toggle(key)
  if frame and frame:IsShown() and (key == nil or key == current) then
    frame:Hide()
    return
  end
  self:Show(key)
end

function Hub:IsShown()
  return frame ~= nil and frame:IsShown()
end

function Hub:Current()
  return self:IsShown() and current or nil
end

function Hub:Refresh()
  if not self:IsShown() then return end
  refreshSide()
  local spec = specs[current]
  if spec.refresh then spec.refresh() end
end

function Hub:OnEnable()
  self:RegisterMessage(ns.CHANGED, "Refresh")
  self:RegisterMessage(ns.PORTALS_CHANGED, "Refresh")
end
