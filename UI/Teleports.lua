local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

-- Your own way around: a small round button for every city you can teleport to,
-- by the wheel. A click casts it, that is all; the shop has nothing to do with it.

local Teleports = ns.addon:NewModule("Teleports", "AceEvent-3.0")
ns.Teleports = Teleports

local MOST = 4
local GAP = 7
local AROUND = 1.68          -- how much bigger than the button its bronze ring is drawn
local NAME = "PortalShopV2Teleport"

local holder, size
local buttons = {}

local function known()
  local list, seen = {}, {}
  if ns.db.profile.teleports == false then return list end
  for _, portal in ipairs(ns.PORTALS) do
    if #list < MOST and not seen[portal.key] and ns.SpellKnown(portal.teleport) then
      seen[portal.key] = true
      list[#list + 1] = portal
    end
  end
  return list
end

local function newButton(index)
  local button = CreateFrame("Button", NAME .. index, holder, "SecureActionButtonTemplate")
  button:SetSize(size, size)
  button:RegisterForClicks("AnyUp", "AnyDown")
  button.icon = UI.CircleIcon(button, size)
  button.icon:SetPoint("CENTER")
  if UI.Classic() then
    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetTexture(ns.MEDIA .. "media\\bronzering")
    ring:SetSize(size * AROUND, size * AROUND)
    ring:SetPoint("CENTER")
  end
  local over = button:CreateTexture(nil, "HIGHLIGHT")
  over:SetTexture(UI.ROUND)
  over:SetAllPoints()
  UI.Tint(over, C.white, 0.2)
  UI.Tooltip(button, function(self) return self.title end, L["Teleports you there. Only yourself."])
  return button
end

local function layout()
  if not holder then return end
  local list = known()
  for i, portal in ipairs(list) do
    local button = buttons[i] or newButton(i)
    buttons[i] = button
    button.portal = portal
    button.title = string.format(L["Teleport to %s"], portal.name)
    button.icon:SetTexture(ns.SpellIcon(portal.teleport))
    button:SetAttribute("type", "spell")
    button:SetAttribute("spell", ns.SpellName(portal.teleport))
    button:ClearAllPoints()
    button:SetPoint("LEFT", (i - 1) * (size + GAP), 0)
    button:Show()
  end
  for i = #list + 1, #buttons do buttons[i]:Hide() end
  holder:SetSize(math.max(1, #list * (size + GAP) - GAP), size)
end

function Teleports.Refresh()
  ns.Secure.Run("teleports", layout)
end

-- How much room they take, for the words next to them.
function Teleports.Width()
  local count = #known()
  return count > 0 and count * ((size or 0) + GAP) or 0
end

function Teleports.Build(parent, buttonSize)
  size = buttonSize
  holder = CreateFrame("Frame", nil, parent)
  holder:SetFrameLevel(parent:GetFrameLevel() + 8)
  holder:SetSize(1, size)
  Teleports.Refresh()
  return holder
end

function Teleports:OnEnable()
  self:RegisterEvent("SPELLS_CHANGED", "Refresh")
  self:RegisterMessage(ns.PORTALS_CHANGED, "Refresh")
end
