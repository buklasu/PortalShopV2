local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

local Broker = ns.addon:NewModule("Broker", "AceEvent-3.0")
ns.Broker = Broker

local ICONS = {
  Horde = "Interface\\Icons\\Spell_Arcane_PortalOrgrimmar",
  Alliance = "Interface\\Icons\\Spell_Arcane_PortalStormwind",
}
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
  self:SetText("PortalShop V2", 1, 1, 1)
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
    icon = ICONS[UnitFactionGroup("player")] or ICONS.Horde,
    OnClick = click,
    OnTooltipShow = tooltip,
  })
  icon:Register(ns.NAME, feed, ns.db.profile.minimap)
  iconHidden = ns.db.profile.minimap.hide == true
  self:RegisterMessage(ns.CHANGED, "Refresh")
end
