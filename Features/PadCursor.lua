local _, ns = ...

-- ConsolePort's cursor stays on a button of the shop for as long as the window
-- is open, and any A then presses it. Here it rests: a few seconds without the
-- D-pad and it is gone, A is the game's again, and the D-pad brings it back.
-- It never rests in a trade, with a question of the game open, or while you write.

local PadCursor = ns.addon:NewModule("PadCursor", "AceEvent-3.0")
ns.PadCursor = PadCursor

local REST = 4
local CHECK = 0.25
local PADS = { "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT" }
local OURS = { PortalShopV2Frame = true, PortalShopV2Talk = true, PortalShopV2Tavern = true, PortalShopV2Test = true }
local WAKER = "PortalShopV2PadWaker"

local waker
local resting = false
local movedAt = 0

local function cursor()
  local it = ConsolePortCursor
  return type(it) == "table" and it.GetCurrentNode and it.Enable and it or nil
end

local function wanted()
  return ns.db.profile.steamDeck == true and ns.db.profile.cursorRests ~= false
end

local function onOurs(it)
  local ok, node = pcall(it.GetCurrentNode, it)
  if not ok or type(node) ~= "table" then return false end
  local frame = node
  while type(frame) == "table" do
    local name = frame.GetName and frame:GetName()
    if name and OURS[name] then return true end
    frame = frame.GetParent and frame:GetParent()
  end
  return false
end

local function busy()
  if TradeFrame and TradeFrame:IsShown() then return true end
  if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then return true end
  for i = 1, STATICPOPUP_NUMDIALOGS or 4 do
    local popup = _G["StaticPopup" .. i]
    if popup and popup:IsShown() then return true end
  end
  return false
end

local function free()
  resting = false
  if waker and not InCombatLockdown() then ClearOverrideBindings(waker) end
end

local function rest(it)
  if InCombatLockdown() then return end
  resting = true
  pcall(it.Hide, it)
  for _, key in ipairs(PADS) do SetOverrideBindingClick(waker, true, key, WAKER, "LeftButton") end
  if ns.Trace then pcall(ns.Trace.Add, "CURSOR", "rests") end
end

-- Back where it was. Whoever needs it on a button calls this first.
function PadCursor.Wake()
  movedAt = GetTime()
  if not resting then return end
  free()
  local it = cursor()
  if it and not InCombatLockdown() then pcall(it.Enable, it) end
  if ns.Trace then pcall(ns.Trace.Add, "CURSOR", "back") end
end

function PadCursor.Resting()
  return resting
end

local function check()
  local it = cursor()
  if not it or InCombatLockdown() then return end
  local shown = it:IsShown()
  if resting then
    -- ConsolePort brought it back itself, or there is nothing left to steer.
    local window = PortalShopV2Frame
    if shown or not wanted() or not (window and window:IsVisible()) then free() end
    movedAt = GetTime()
    return
  end
  if not wanted() or not shown or busy() or not onOurs(it) then
    movedAt = GetTime()
    return
  end
  if GetTime() - movedAt >= REST then rest(it) end
end

function PadCursor:OnEnable()
  waker = CreateFrame("Button", WAKER, UIParent)
  waker:SetSize(1, 1)
  waker:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -20, 20)
  waker:RegisterForClicks("AnyDown")
  waker:SetScript("OnClick", PadCursor.Wake)
  self:RegisterEvent("PLAYER_REGEN_DISABLED", free)
  local wait, hooked = 0, false
  waker:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - elapsed
    if wait > 0 then return end
    wait = CHECK
    local it = cursor()
    if it and not hooked then
      hooked = true
      if it.Input then hooksecurefunc(it, "Input", function() movedAt = GetTime() end) end
    end
    check()
  end)
end
