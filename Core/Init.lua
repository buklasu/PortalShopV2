local ADDON, ns = ...

local PortalShop = LibStub("AceAddon-3.0"):NewAddon(ADDON, "AceEvent-3.0", "AceTimer-3.0")

ns.addon = PortalShop
ns.NAME = ADDON
ns.BUILD = "test"   -- a release writes its own number here, see auto-release.yml
ns.L = LibStub("AceLocale-3.0"):GetLocale(ADDON)
ns.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\"
ns.RUNE_ITEM = 17032
ns.LIMINAL_SCROLL = 213548
ns.TELEPORT_RUNE = 17031
ns.TRADE_SLOTS = 6
ns.FOREVER = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT

ns.CHANGED = "PORTALSHOPV2_CHANGED"
ns.PORTALS_CHANGED = "PORTALSHOPV2_PORTALS_CHANGED"
ns.PORTAL_OPENED = "PORTALSHOPV2_PORTAL_OPENED"
ns.OPEN_CHANGED = "PORTALSHOPV2_OPEN_CHANGED"
ns.INPUT = "PORTALSHOPV2_INPUT"
ns.SETTINGS_CHANGED = "PORTALSHOPV2_SETTINGS_CHANGED"
ns.LAYER_CHANGED = "PORTALSHOPV2_LAYER_CHANGED"
ns.SOLD = "PORTALSHOPV2_SOLD"
ns.RETURNED = "PORTALSHOPV2_RETURNED"
ns.CAUGHT = "PORTALSHOPV2_CAUGHT"
ns.SYNC_CHANNEL = "PortalShopV2Sync"

function PortalShop:OnInitialize()
  ns.db = ns.Database.Open()
  ns.UI.Dress()
end

function PortalShop:OnEnable()
  local own = ns.UnitFullName("player")
  ns.playerKey = own and ns.Key(own) or ""
  ns.playerName = own or ""
  local version = ns.IsDevBuild() and ns.L["development build"] or ns.AddonVersion() .. " " .. ns.BUILD
  ns.Print(string.format(ns.L["%s loaded. Type /pshop2 to open the window."], version))
end
