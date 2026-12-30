local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

local Broker = ns.addon:NewModule("Broker", "AceEvent-3.0")
ns.Broker = Broker

-- BukLasu's face, drawn once for every size: a big picture squeezed into a
-- small circle turns to noise, so the one nearest to its real size is shown.
local FACES = { 16, 32, 64, 128, 256 }
local FACE = ns.MEDIA .. "media\\face"
local TOOLTIP_TEXT = { 0.95, 0.95, 0.95 }
local TOOLTIP_HINT = { 0.8, 0.8, 0.8 }
local TOOLTIP_FAINT = { 0.56, 0.56, 0.56 }

local icon = LibStub("LibDBIcon-1.0")
local feed
local iconHidden

local function addLine(tooltip, text, color)
  tooltip:AddLine(text, color[1], color[2], color[3])
end

local function status()
  if ns.Session:IsOpen() then return UI.Colored(L["Open"], C.good) end
  return UI.Colored(L["Closed"], C.dim)
end

function Broker:Text()
  local day = ns.Database.Today()
  return status() .. "  " .. ns.Money.Text(ns.Money.FloorSilver(day.gold))
end

local function tooltip(self)
  local day = ns.Database.Today()
  self:SetText("Taxi Portal", 1, 1, 1)
  addLine(self, status(), TOOLTIP_TEXT)
  addLine(self, string.format(L["Today %s from %d portals"], UI.Coins(day.gold), day.count), TOOLTIP_TEXT)
  local mages = ns.Sync:PeersHere()
  if mages > 0 then
    addLine(self, string.format(L["Other PortalShop mages here: %d"], mages), TOOLTIP_TEXT)
  end
  self:AddLine(" ")
  addLine(self, L["Click to show or hide the window"], TOOLTIP_HINT)
  addLine(self, L["Right-click for earnings"], TOOLTIP_HINT)
  addLine(self, "Shift-click for Inn Finder", TOOLTIP_HINT)
  addLine(self, L["Drag to move this button"], TOOLTIP_FAINT)
  addLine(self, string.format(L["Version %s"], ns.AddonVersion() .. " " .. ns.BUILD), TOOLTIP_FAINT)
end

local function click(_, mouse)
  if mouse == "MiddleButton" or IsShiftKeyDown() then
    ns.TavernPanel:Toggle()
  elseif mouse == "RightButton" then
    ns.Earnings:Toggle()
  else
    ns.MainWindow:Toggle()
  end
end

-- How many pixels of the screen the picture covers, whatever the resolution,
-- the interface scale or the addon that holds the button.
local function facePixels()
  local button = icon:GetMinimapButton(ns.NAME)
  local picture = button and button.icon
  if not picture or not GetPhysicalScreenSize then return nil end
  local _, tall = GetPhysicalScreenSize()
  local width, scale = picture:GetWidth(), button:GetEffectiveScale()
  if not tall or not width or not scale or width <= 0 then return nil end
  return width * scale * tall / 768
end

function Broker:FitIcon()
  local ok, pixels = pcall(facePixels)
  pixels = ok and pixels or FACES[2]
  local best = FACES[#FACES]
  for i = #FACES, 1, -1 do
    if FACES[i] >= pixels then best = FACES[i] end
  end
  local path = FACE .. best
  if feed.icon ~= path then feed.icon = path end
end

function Broker:Refresh()
  local text = self:Text()
  if feed.text ~= text then feed.text = text end
  local hide = ns.db.profile.minimap.hide == true
  if hide == iconHidden then return end
  iconHidden = hide
  if hide then icon:Hide(ns.NAME) else icon:Show(ns.NAME) end
end

function Broker:ToggleIcon()
  local settings = ns.db.profile.minimap
  settings.hide = not settings.hide
  self:Refresh()
  UI.Settings.Changed()
  ns.Print(settings.hide and L["Minimap button hidden. /pshop2 minimap brings it back."] or L["Minimap button shown."])
end

function Broker:OnEnable()
  feed = LibStub("LibDataBroker-1.1"):NewDataObject(ns.NAME, {
    type = "data source",
    label = ns.NAME,
    text = self:Text(),
    icon = FACE .. FACES[2],
    OnClick = click,
    OnTooltipShow = tooltip,
  })
  icon:Register(ns.NAME, feed, ns.db.profile.minimap)
  iconHidden = ns.db.profile.minimap.hide == true
  self:RegisterMessage(ns.CHANGED, "Refresh")
  -- Other addons move the button into their own frame a moment after login.
  for _, after in ipairs({ 1, 5, 15 }) do C_Timer.After(after, function() self:FitIcon() end) end
  pcall(self.RegisterEvent, self, "UI_SCALE_CHANGED", "FitIcon")
  pcall(self.RegisterEvent, self, "DISPLAY_SIZE_CHANGED", "FitIcon")
end
