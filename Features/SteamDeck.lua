local _, ns = ...

local SteamDeck = ns.addon:NewModule("SteamDeck", "AceEvent-3.0")
ns.SteamDeck = SteamDeck

-- Steam Deck Mode (off by default). When a confirm window with "OK" pops up
-- during or right after a trade, it is moved so its OK button sits under the
-- cursor, and the gamepad A button (PAD1) clicks it while it is shown. Every
-- OK is still your own press; nothing is clicked for you.

local AFTER_TRADE = 8
local PAD_KEY = "PAD1"

local owner = CreateFrame("Frame", "PortalShopV2SteamDeckOwner", UIParent)
local tradeAt = 0
local bound

local function on()
  return ns.db and ns.db.profile.steamDeck
end

local function trading()
  return (TradeFrame and TradeFrame:IsShown()) or GetTime() - tradeAt < AFTER_TRADE
end

local function note(...)
  if ns.Trace then pcall(ns.Trace.Add, "DECK", ...) end
end

local function release()
  if bound and not InCombatLockdown() then ClearOverrideBindings(owner) end
  bound = nil
end

local function okButton(popup)
  local button = popup.button1 or (popup.GetName and popup:GetName() and _G[popup:GetName() .. "Button1"])
  if button and button.IsShown and button:IsShown() then return button end
  return nil
end

local function underCursor(popup, button)
  local scale = UIParent:GetEffectiveScale()
  local x, y = GetCursorPosition()
  x, y = x / scale, y / scale
  local bx, by = button:GetCenter()
  local px, py = popup:GetCenter()
  if not (bx and px) then return end
  popup:ClearAllPoints()
  popup:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x + (px - bx), y + (py - by))
end

local function bindPad(button)
  if InCombatLockdown() or not button:GetName() then return end
  SetOverrideBindingClick(owner, true, PAD_KEY, button:GetName(), "LeftButton")
  bound = button
end

local function onPopup(which, ...)
  if not on() then return end
  local popup = StaticPopup_FindVisible and StaticPopup_FindVisible(which)
  note("popup", which, trading() and "trade" or "-")
  -- After a trade, and for a join request: their request needs your Accept.
  if not popup or not (trading() or which == "GROUP_INVITE_CONFIRMATION") then return end
  local button = okButton(popup)
  if not button then return end
  local ok, err = pcall(underCursor, popup, button)
  if not ok then note("move-error", err) end
  pcall(bindPad, button)
  popup:HookScript("OnHide", function() if bound == button then release() end end)
end

function SteamDeck:OnEnable()
  self:RegisterEvent("TRADE_SHOW", function() tradeAt = GetTime() end)
  self:RegisterEvent("TRADE_ACCEPT_UPDATE", function() tradeAt = GetTime() end)
  self:RegisterEvent("TRADE_CLOSED", function() tradeAt = GetTime() end)
  self:RegisterEvent("PLAYER_REGEN_DISABLED", release)
  if StaticPopup_Show then hooksecurefunc("StaticPopup_Show", function(which, ...) pcall(onPopup, which, ...) end) end
end
