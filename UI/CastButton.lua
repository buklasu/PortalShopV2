local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Customers, Templates = ns.Customers, ns.Templates

local CastButton = ns.addon:NewModule("CastButton", "AceEvent-3.0")
ns.CastButton = CastButton

local RING_SIZE = 104
local RING_LEFT = 0
CastButton.ROUND = 104      -- the wheel, and the radar opposite it
local TRACK_ALPHA = 0.08
local DOTS_ALPHA = 0.3
local SPIN_TIME = 24
local GLOW_SIZE = 136
local GLOW_ALPHA = 0.35
local CAST_EVENTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
  "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_SUCCEEDED" }
local ICON_SIZE = 60
local CAST_NAME = "PortalShopV2CastButton"
local MARK_NAME = "PortalShopV2MarkButton"
local MARK_MACRO = "/tm [@player] "
local USE_SCROLL = "/use [@%s] item:%d"
local HELD_RETRY = 0.2
local PORTAL_STANDS = 60

local KEEP_KEYS = { PRINTSCREEN = true, BUTTON1 = true, BUTTON2 = true }
local PLAIN_KEYS = {
  "SPACE", "ENTER", "ESCAPE", "UP", "DOWN", "LEFT", "RIGHT", "MOUSEWHEELUP", "MOUSEWHEELDOWN",
  "TAB", "BACKSPACE", "DELETE", "INSERT", "HOME", "END", "PAGEUP", "PAGEDOWN", "MINUS", "EQUALS",
  "LSHIFT", "RSHIFT", "LCTRL", "RCTRL", "LALT", "RALT", "CAPSLOCK",
}
for code = string.byte("A"), string.byte("Z") do PLAIN_KEYS[#PLAIN_KEYS + 1] = string.char(code) end
for digit = 0, 9 do
  PLAIN_KEYS[#PLAIN_KEYS + 1] = tostring(digit)
  PLAIN_KEYS[#PLAIN_KEYS + 1] = "NUMPAD" .. digit
end
for f = 1, 12 do PLAIN_KEYS[#PLAIN_KEYS + 1] = "F" .. f end

local owner, button, markButton, ring
local keyOurs
local ringTint, castSpell, casting, castKind, lastCast
local byHand = false
local paidSeen = setmetatable({}, { __mode = "k" })
local restKind
local appliedCast, armedMark, castMarks, castPickup
local heldKeys, retryQueued

local function markMacro()
  return MARK_MACRO .. ns.db.profile.markIcon
end

local function pickupTarget()
  if ns.Demo:Active() or Customers:Dealing() then return nil end
  local away = Customers:Away()
  if not away then return nil end
  local way, hop = ns.Pickup:Way(away.origin)
  if not way or (hop and not ns.SpellName(hop.teleport)) then return nil end
  return away, way, hop
end

local function pickupLine(away, way, hop)
  if way == "teleport" then return "/cast " .. ns.SpellName(hop.teleport) end
  return string.format(USE_SCROLL, away.unit, ns.LIMINAL_SCROLL)
end

local function homeStep()
  if ns.Demo:Active() or not ns.Pickup:GoingHome() then return nil end
  local home = ns.Pickup:Home()
  if home and ns.Portals:IsOpen(home) then return "portal" end
  local portal = ns.Pickup:HomeTeleport()
  if portal and ns.Pickup:CanTeleport() then return "teleport", portal end
  return "stuck", portal
end

-- Food or water still to conjure. With forTrade, only for the player you are
-- trading right now: that comes before a portal.
local function conjureNeed(forTrade)
  if ns.Demo:Active() or not ns.Supplies:On() then return nil end
  local needs = ns.Conjure.Needs()
  if #needs == 0 then return nil end
  local trade = ns.Trade:Current()
  local partner = trade and trade.name and ns.Key(trade.name)
  if partner then
    for _, need in ipairs(needs) do
      for _, name in ipairs(need.names) do
        if ns.Key(name) == partner then return need, true end
      end
    end
  end
  if forTrade then return nil end
  return needs[1], false
end

-- The spell the key is for right now, before mana is looked at.
local function dueSpell()
  -- A paid portal is quick and people wait for it: before any water.
  local portal = Customers:Next()
  if portal then return not ns.Demo:Active() and portal.spell or nil end
  local urgent = conjureNeed(true)
  if urgent then return urgent.entry.spell end
  if pickupTarget() or homeStep() then return nil, true end
  local need = conjureNeed(false)
  return need and need.entry.spell or nil
end
CastButton.DueSpell = dueSpell

-- Mana first: Evocation, a drink, or your own water when there is time for it.
local function manaStep()
  local spell, busy = dueSpell()
  if busy then return nil end
  local step, entry = ns.Mana.Step(spell)
  if step then return step, entry end
  if spell or ns.Group:NeedsMark() then return nil end
  if ns.Rescue:Step() then return nil end
  local own = ns.Mana.OwnWater()
  if own then return "own", own end
  local stock = ns.Mana.Stockpile()
  if stock then return "stock", stock end
  return nil
end

local function manaAction(step, entry)
  if step == "evocation" then return "spell", ns.Mana.EvocationSpell(), nil, false end
  if step == "drink" then return "macro", nil, ns.Mana.Macro(entry), false end
  if step == "conjure" or step == "own" or step == "stock" then return "spell", entry.spell, nil, false end
  return nil, nil, nil, false
end

local function castAction()
  local step, entry = manaStep()
  if step then return manaAction(step, entry) end
  local portal = Customers:Next()
  local urgent = not portal and conjureNeed(true)
  if urgent then return "spell", urgent.entry.spell, nil, false end
  local spell = portal and not ns.Demo:Active() and portal.spellName or nil
  local away, way, hop
  if not portal then away, way, hop = pickupTarget() end
  if way == "scroll" and not ns.IsResting() then away = nil end
  local step
  if not portal and not away then
    local home
    step, home = homeStep()
    if step == "teleport" then spell = ns.SpellName(home.teleport) end
  end
  if not portal and not away and not step then
    local need = conjureNeed(false)
    if need then return "spell", need.entry.spell, nil, false end
    -- Going for someone after a portal opened by mistake: only when there is nothing else to do.
    local go, to = ns.Rescue:Step()
    local name = go and ns.SpellName(to.teleport)
    if name and not ns.Group:NeedsMark() then return "spell", name, nil, false end
  end
  local use = away and pickupLine(away, way, hop) or nil
  local marks = ns.Group:NeedsMark()
  if not marks and not use then return spell and "spell" or nil, spell, nil, false end
  local lines = {}
  if marks then lines[#lines + 1] = markMacro() end
  if spell then lines[#lines + 1] = "/cast " .. spell end
  if use then lines[#lines + 1] = use end
  return "macro", nil, table.concat(lines, "\n"), marks, away and away.key
end

local function applyCast()
  local kind, spell, macro, marks, away = castAction()
  local wanted = tostring(kind) .. "|" .. tostring(spell) .. "|" .. tostring(macro)
  if wanted == appliedCast then
    castPickup = away
    return
  end
  ns.Secure.Run("cast", function()
    button:SetAttribute("type", kind)
    button:SetAttribute("spell", spell)
    button:SetAttribute("macrotext", macro)
    appliedCast, castMarks, castPickup = wanted, marks, away
  end)
end

local function pressed()
  local away = castPickup and Customers:Find(castPickup)
  if away then ns.Pickup:Attempt(away) end
end

local function clicked()
  pressed()
  if castMarks then ns.Group:MarkSent() end
  ns.Changed()
end

local function markKeys()
  local castKey = ns.db.profile.castKey
  local keys, seen = {}, {}
  local function add(key)
    if type(key) == "string" and key ~= "" and not KEEP_KEYS[key] and key ~= castKey and not seen[key] then
      seen[key] = true
      keys[#keys + 1] = key
    end
  end
  for _, key in ipairs(PLAIN_KEYS) do add(key) end
  for i = 1, GetNumBindings() do
    local _, _, first, second = GetBinding(i)
    add(first)
    add(second)
  end
  return keys
end

local function keyHeld(key)
  if not IsKeyDown then return false end
  local ok, down = pcall(IsKeyDown, string.match(key, "[^-]+$") or key)
  return ok and not ns.IsSecret(down) and down == true
end

local function bindMark(key)
  SetOverrideBindingClick(markButton, true, key, MARK_NAME, "LeftButton")
end

local bindReleased

local function retryHeld()
  if retryQueued then return end
  retryQueued = true
  C_Timer.After(HELD_RETRY, function()
    retryQueued = false
    bindReleased()
  end)
end

bindReleased = function()
  if not heldKeys then return end
  ns.Secure.Run("markHeld", function()
    if not heldKeys then return end
    local still = {}
    for _, key in ipairs(heldKeys) do
      if keyHeld(key) then still[#still + 1] = key else bindMark(key) end
    end
    heldKeys = #still > 0 and still or nil
    if heldKeys then retryHeld() end
  end)
end

local function applyMarkKeys()
  if not markButton then return end
  local wanted = ns.Group:NeedsMark() and ns.db.profile.markIcon or nil
  if wanted == armedMark then return end
  ns.Secure.Run("mark", function()
    ClearOverrideBindings(markButton)
    markButton:SetAttribute("macrotext", wanted and (MARK_MACRO .. wanted) or nil)
    local held = {}
    if wanted then
      for _, key in ipairs(markKeys()) do
        if keyHeld(key) then held[#held + 1] = key else bindMark(key) end
      end
    end
    heldKeys = #held > 0 and held or nil
    armedMark = wanted
    if heldKeys then retryHeld() end
  end)
end

local function buildMarkButton()
  local mark = CreateFrame("Button", MARK_NAME, UIParent, "SecureActionButtonTemplate")
  mark:SetSize(1, 1)
  mark:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
  mark:EnableMouse(false)
  mark:SetAttribute("type", "macro")
  mark:RegisterForClicks("AnyDown", "AnyUp")
  mark:HookScript("PostClick", function(_, _, down)
    if down then return end
    ns.Group:MarkSent()
    applyMarkKeys()
    ns.Changed()
  end)
  return mark
end

-- The key is the shop's only while the shop is open. Closed, it is your own
-- again: whatever you have on it in the game (in a fight: once it is over).
-- A gamepad button is shared: with the wheel dark it does what you have on it.
local function keyIsOurs()
  if not (ns.Session:IsOpen() or ns.Demo:Active()) then return false end
  return ringTint ~= nil and not byHand or not string.find(ns.db.profile.castKey, "PAD", 1, true)
    or string.find(ns.db.profile.castKey, "NUMPAD", 1, true) ~= nil
end

function CastButton:ApplyKey()
  if not owner then return end
  ns.Secure.Run("castKey", function()
    ClearOverrideBindings(owner)
    keyOurs = keyIsOurs()
    local key = ns.db.profile.castKey
    if key ~= "" and owner:IsShown() and keyIsOurs() then
      SetOverrideBindingClick(owner, true, key, CAST_NAME, "LeftButton")
    end
  end)
end

local function paintRing()
  local active = ringTint ~= nil
  ring.glow:SetShown(active)
  ring.arc:SetShown(active and not casting)
  if not active then return end
  UI.Tint(ring.glow, ringTint, GLOW_ALPHA)
  UI.Tint(ring.arc, ringTint)
end

local function castTimes(spell)
  if not spell or not UnitCastingInfo then return nil end
  local name, _, _, started, ends = UnitCastingInfo("player")
  if ns.IsSecret(name) or name ~= spell or type(started) ~= "number" or type(ends) ~= "number" then return nil end
  if ends <= started then return nil end
  return started / 1000, (ends - started) / 1000
end

local function castShare(spell)
  local started, length = castTimes(spell)
  if not started then return nil end
  return math.max(0, math.min(1, (GetTime() - started) / length))
end

local function stopSwipe()
  if ring.swipe then ring.swipe:SetCooldown(0, 0) end
end

local function showCast()
  local started, length = castTimes(castSpell)
  local now = started ~= nil
  if not now then
    stopSwipe()
  elseif ring.swipe then
    ring.swipe:SetReverse(true)
    ring.swipe:SetSwipeColor(ringTint[1], ringTint[2], ringTint[3], 1)
    ring.swipe:SetCooldown(started, length)
  end
  if now then
    lastCast = started + length
    ns.Gate.Work(castKind or "portal", ringTint, started, length)
  else
    ns.Gate.Work(nil)
  end
  if now ~= casting then
    casting = now
    button.kind:SetText(UI.Upper(now and L["Casting"] or restKind or L["Next portal"]))
  end
  paintRing()
end

-- The way the cast ended, only for the picture: a flash, or a red jolt.
local function onCastEvent(_, event, unit)
  if ns.IsSecret(unit) or unit ~= "player" then return end
  -- A portal, a teleport or water you make yourself, from your own bars.
  if event == "UNIT_SPELLCAST_START" then CastButton:Refresh() end
  if not castSpell then return end
  -- The game says stop before or after this, so the cast is remembered a moment.
  local ours = lastCast and GetTime() <= lastCast + 0.5
  if ours and event == "UNIT_SPELLCAST_SUCCEEDED" then
    lastCast = nil
    ns.Gate.Done(ringTint)
  elseif ours and event == "UNIT_SPELLCAST_INTERRUPTED" then
    lastCast = nil
    ns.Gate.Broke()
  end
  if event ~= "UNIT_SPELLCAST_SUCCEEDED" then showCast() end
  if byHand and not casting then CastButton:Refresh() end
end

local function spin(texture)
  local group = texture:CreateAnimationGroup()
  local turn = group:CreateAnimation("Rotation")
  turn:SetDegrees(-360)
  turn:SetDuration(SPIN_TIME)
  group:SetLooping("REPEAT")
  group:Play()
end

local function ringTexture(file, layer, sublevel)
  local texture = ring:CreateTexture(nil, layer, nil, sublevel)
  texture:SetTexture(file)
  texture:SetAllPoints()
  return texture
end

local function newSwipe()
  local swipe = CreateFrame("Cooldown", nil, ring, "CooldownFrameTemplate")
  if not swipe.SetSwipeTexture then return nil end
  swipe:SetAllPoints()
  swipe:SetSwipeTexture(UI.RING)
  swipe:SetDrawEdge(false)
  swipe:SetDrawBling(false)
  swipe:SetHideCountdownNumbers(true)
  swipe:SetReverse(true)
  swipe.noCooldownCount = true
  return swipe
end

local function buildRing()
  ring = CreateFrame("Frame", nil, button)
  ring:SetSize(RING_SIZE, RING_SIZE)
  ring:SetPoint("LEFT", RING_LEFT, 0)
  ring.glow = UI.Glow(button, GLOW_SIZE, GLOW_SIZE)
  ring.glow:SetPoint("CENTER", ring, "CENTER", 0, 0)
  ring.dots = ringTexture(UI.DOTS, "BORDER")
  ring.metal = UI.MetalRing(button, ring, RING_SIZE) or nil
  UI.Tint(ring.dots, C.white, ring.metal and 0 or DOTS_ALPHA)
  spin(ring.dots)
  UI.Tint(ringTexture(UI.RING, "BORDER", 1), C.white, TRACK_ALPHA)
  ring.arc = ringTexture(UI.RING, "ARTWORK")
  ring.swipe = newSwipe()
  for _, event in ipairs(CAST_EVENTS) do
    if ring.RegisterUnitEvent then ring:RegisterUnitEvent(event, "player") else ring:RegisterEvent(event) end
  end
  ring:SetScript("OnEvent", onCastEvent)
end

function CastButton:Build(parent, width, height)
  owner = parent
  if ns.small then
    RING_SIZE, GLOW_SIZE, ICON_SIZE = 78, 102, 47
    CastButton.ROUND = 80
  end
  button = CreateFrame("Button", CAST_NAME, parent, "SecureActionButtonTemplate")
  -- The radar has the right end: a click there is not a click on the wheel.
  button:SetSize(width - CastButton.ROUND, height)
  button:RegisterForClicks("AnyUp", "AnyDown")
  button:HookScript("PostClick", function(self, _, down)
    if self:GetAttribute("type") ~= "macro" then return end
    if down then pressed() else clicked() end
  end)
  buildRing()
  button.icon = ns.Gate.Build(button, ring, RING_SIZE, ICON_SIZE, ring.metal)
  -- The words stand in the middle, between the two rounds.
  local small = ns.small
  local room = width - CastButton.ROUND * 2 - (small and 8 or 12)
  local words = CreateFrame("Frame", nil, button)
  words:SetSize(room, height)
  words:SetPoint("LEFT", CastButton.ROUND + (small and 4 or 6), 0)
  button.room = room
  button.kind = UI.Title(words, 11, C.dim, "CENTER")
  button.title = UI.Title(words, small and 21 or 24, C.text, "CENTER")
  button.title:SetPoint("TOP", button.kind, "BOTTOM", 0, small and -1 or -2)
  button.sub = UI.Label(words, small and 14 or 13, C.soft, nil, "CENTER")
  button.sub:SetPoint("TOP", button.title, "BOTTOM", 0, small and -2 or -3)
  button.sub:SetWidth(room)
  if not small then
    button.sub:SetWordWrap(true)
    if button.sub.SetMaxLines then button.sub:SetMaxLines(2) end
  end
  local over = button:CreateTexture(nil, "HIGHLIGHT")
  over:SetAllPoints()
  UI.Paint(over, C.white, 0.03)
  markButton = buildMarkButton()
  return button
end

local function paidLine(portal)
  local names = {}
  for _, customer in ipairs(Customers:WithStatus("paid", portal.key)) do
    names[#names + 1] = Templates.FirstName(customer.name)
  end
  if ns.TipsOnly() then
    if #names == 1 then return string.format(L["%s is ready"], names[1]) end
    if #names == 2 then return string.format(L["%s and %s are ready"], names[1], names[2]) end
    if #names > 2 then return string.format(L["%s, %s and %d more are ready"], names[1], names[2], #names - 2) end
    return ""
  end
  if #names == 1 then return string.format(L["%s has paid"], names[1]) end
  if #names == 2 then return string.format(L["%s and %s have paid"], names[1], names[2]) end
  if #names > 2 then return string.format(L["%s, %s and %d more have paid"], names[1], names[2], #names - 2) end
  return ""
end

local function awayNote(away)
  if away.origin and away.origin == ns.Portals:Here() then return L["You are there, they have to come to you"] end
  local _, hop = ns.Pickup:Way(away.origin)
  return hop and L["No Rune of Teleportation"] or L["No Scroll of Liminal Passage in your bags"]
end

local function idleLine()
  local away = Customers:Away()
  if away then
    return string.format(L["%s waits in %s"], Templates.FirstName(away.name), away.zone or L["another zone"]),
      awayNote(away)
  end
  local owing = Customers:WithStatus("joined")[1]
  if owing and Customers:Owed(owing) > 0 then
    return L["Waiting for payment"],
      string.format(L["%s owes %s"], Templates.FirstName(owing.name), UI.Coins(Customers:Owed(owing)))
  end
  local invited = Customers:WithStatus("invited")[1]
  if invited then return string.format(L["Waiting for %s"], Templates.FirstName(invited.name)), L["Invite sent"] end
  if not ns.Session:IsOpen() and not ns.Demo:Active() then
    return L["Shop is closed"], L["Open it to answer requests"]
  end
  if not ns.Portals:Any() then return L["Food and water only"], L["You know no portal spell yet"] end
  local standing = ns.Portals:LastOpen()
  local portal = standing and ns.PortalByKey(standing)
  if portal then return L["Nothing to do"], string.format(L["Your %s portal still stands"], portal.name), portal end
  if ns.TipsOnly() then return L["Nothing to do"], L["Lights up once someone joins"] end
  return L["Nothing to do"], L["Lights up once someone pays"]
end

-- gate: "shut" or "slit" when there is nothing to press, otherwise the icon shows.
-- As big as it fits between the wheel and the radar.
-- Right after the game starts the font is not read in yet and every text counts
-- as short: so it looks again whether the end is cut off.
local function cutOff(label)
  if label.IsTruncated and label:IsTruncated() then return true end
  if label.CanWordWrap and label:CanWordWrap() then return false end
  return (label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or 0) > button.room + 0.5
end

local function shrink(label, font, text, size, least)
  repeat
    label:SetFont(font, size, "")
    label:SetText(text)
    label:SetWidth(button.room)
    size = size - 1
  until size < least or not cutOff(label)
end

local function fitTitle(text)
  if text == button.said and button.room == button.saidRoom and not cutOff(button.title) then return end
  button.said, button.saidRoom = text, button.room
  shrink(button.title, UI.TITLE_FONT, text, ns.small and 21 or 24, 12)
  -- Still too long: a few points less, or "Crystal Water" says it as well.
  if cutOff(button.title) and string.find(text, "^Conjured ") then
    shrink(button.title, UI.TITLE_FONT, string.gsub(text, "^Conjured ", ""), ns.small and 21 or 24, 13)
  end
end

local function fitSub(text)
  if text == button.subSaid and (ns.small and button.sub:CanWordWrap() or not cutOff(button.sub)) then return end
  button.subSaid = text
  local font, size = button.sub:GetFont()
  button.subSize = button.subSize or size
  if not ns.small then return shrink(button.sub, font, text, button.subSize, 10) end
  -- The small window: one line, and only what is too long for it takes two.
  button.sub:SetWordWrap(false)
  shrink(button.sub, font, text, button.subSize, 10)
  if cutOff(button.sub) then
    button.sub:SetWordWrap(true)
    if button.sub.SetMaxLines then button.sub:SetMaxLines(2) end
    button.sub:SetFont(font, 10, "")
    button.sub:SetText(text)
  end
end

function CastButton.FitTitle()
  if not button then return end
  if button.said then fitTitle(button.said) end
  if button.subSaid then fitSub(button.subSaid) end
end

local function look(icon, title, sub, tint, kind, gate)
  local faded = tint == nil
  castSpell, casting, castKind = nil, nil, nil
  ns.Gate.faded = faded
  ns.Gate.Standing(nil)
  ns.Gate.Work(nil)
  ns.Gate.Water(nil)
  ns.Gate.Show(gate or "open", tint)
  -- Behind the closing blades the last city stays, not some other one.
  if gate ~= "slit" or not button.icon:GetTexture() then button.icon:SetTexture(icon or UI.UNKNOWN_ICON) end
  button.icon:SetDesaturated(faded)
  fitTitle(title)
  fitSub(sub or "")
  button.kind:SetText(UI.Upper(kind or ""))
  restKind = kind
  UI.Color(button.kind, faded and C.faint or tint)
  ringTint = tint
  stopSwipe()
  paintRing()
  UI.Color(button.title, faded and C.soft or C.text)
  UI.Color(button.sub, faded and C.dim or C.soft)
end

local function showPortal(portal)
  look(ns.CityIcon(portal), portal.name, paidLine(portal), UI.TINTS[portal.key] or C.accent, L["Next portal"])
  castSpell, castKind = not ns.Demo:Active() and portal.spellName or nil, "portal"
  if castSpell then showCast() end
  -- A coin drops in once for everyone whose gold has just come.
  local fresh = false
  for _, customer in ipairs(Customers:WithStatus("paid", portal.key)) do
    if customer.paid > 0 and not paidSeen[customer] then paidSeen[customer], fresh = true, true end
  end
  if fresh then ns.Gate.Coin() end
end

local function showPickup(customer, way, hop)
  local where = customer.zone or L["another zone"]
  local title = string.format(L["Pick up %s"], Templates.FirstName(customer.name))
  if way == "teleport" then
    look(ns.SpellIcon(hop.teleport), title, string.format(L["Teleport to %s"], hop.name),
      UI.TINTS[hop.key] or C.accent, L["Pickup"])
    return
  end
  if not ns.IsResting() then
    look(ns.ItemIcon(ns.LIMINAL_SCROLL), title, L["Rest in an inn or a city first"], nil, L["Pickup"])
    return
  end
  local sub = string.format(L["%s, %d scrolls left"], where, ns.Pickup:Scrolls())
  if customer.restAsked then sub = string.format(L["%s, asked to go into the inn"], where) end
  look(ns.ItemIcon(ns.LIMINAL_SCROLL), title, sub, C.accent, L["Pickup"])
end

local function showHome(step, portal)
  local name = ns.Pickup:HomeName()
  if not name then
    look(nil, L["Go back to a city"], L["Ads and invites wait until then"], nil, L["Way home"])
  elseif step == "portal" then
    local open = ns.PortalByKey(ns.Pickup:Home())
    look(ns.CityIcon(open), L["Step into your portal"], string.format(L["It takes you home to %s"], name),
      UI.TINTS[open.key] or C.accent, L["Way home"])
  elseif step == "teleport" then
    look(ns.SpellIcon(portal.teleport), L["Teleport home"], string.format(L["Back to %s"], name),
      UI.TINTS[portal.key] or C.accent, L["Way home"])
  else
    look(portal and ns.SpellIcon(portal.teleport), string.format(L["Go back to %s"], name),
      portal and L["No Rune of Teleportation"] or L["You know no teleport there"], nil, L["Way home"])
  end
end

local function showRescue(step, portal)
  local victim = ns.Rescue:Victim()
  local sub = step == "go" and string.format(L["%s waits there"], Templates.FirstName(victim.name)) or L["Then click Resume"]
  look(ns.SpellIcon(portal.teleport), string.format(L["Teleport to %s"], portal.name), sub, UI.TINTS[portal.key] or C.accent,
    step == "go" and L["Pick up"] or L["Way home"])
  castSpell = ns.SpellName(portal.teleport)
  if castSpell then showCast() end
end

local function firstNames(names)
  local list = {}
  for i, name in ipairs(names) do list[i] = Templates.FirstName(name) end
  return table.concat(list, ", ")
end

local function showConjure(need, forTrade)
  local stacks = math.ceil(need.missing / ns.Conjured.STACK)
  local missing = stacks == 1 and L["1 stack missing"] or string.format(L["%d stacks missing"], stacks)
  local sub
  if forTrade then
    sub = string.format(L["%s is trading you, %s"], firstNames(need.names), missing)
  else
    sub = string.format(L["For %s, %s"], firstNames(need.names), missing)
  end
  local tint = need.entry.kind == "water" and C.accent or C.gold
  look(ns.Stock.Icon(need.entry), ns.small and ns.Stock.Short(need.entry) or ns.Stock.Name(need.entry), sub, tint, L["Conjure"])
  castSpell, castKind = ns.SpellName(need.entry.spell), need.entry.kind == "food" and "food" or "water"
  if castSpell then showCast() end
end

local WATER_TINT = { 0.35, 0.65, 1 }
local EVOKING = 8

-- The mana to wait for: what the due spell takes, or your next portal.
local function manaGoal()
  local portal = ns.Portals:First()
  local spell = dueSpell() or portal and portal.spell
  return spell and ns.Mana.Cost(spell) or nil
end

local evokedSince
local function evokeStart()
  local now = GetTime()
  if not evokedSince or now - evokedSince > EVOKING + 2 then evokedSince = now end
  return evokedSince
end

-- How long it still pays to sit, and for what.
local function drinkingLine()
  local due = dueSpell()
  local left, stacks = nil, nil
  if due then left, stacks = ns.Mana.Hold(due) end
  if not left then return L["Move when you have enough"] end
  if stacks == 1 then return string.format(L["%d s more, then 1 stack"], math.ceil(left)) end
  return string.format(L["%d s more, then %d stacks"], math.ceil(left), stacks)
end

local function showMana(step, entry)
  local kind = L["Mana"]
  if step == "evocation" or step == "evoking" then
    local spell = ns.Mana.EvocationSpell()
    look(ns.SpellIcon(spell), ns.SpellName(spell) or L["Evocation"],
      step == "evoking" and L["Mana is coming back, stand still"] or L["Out of mana: press it and stand still"], WATER_TINT, kind)
    if step == "evoking" then ns.Gate.Work("evoke", WATER_TINT, evokeStart(), EVOKING) else ns.Gate.Water("mana", manaGoal()) end
  elseif step == "drink" then
    look(ns.Stock.Icon(entry), L["Drink"], string.format(L["Out of mana: %s, %d left"], ns.Stock.Short(entry),
      ns.Stock.Count(entry)), WATER_TINT, kind)
    ns.Gate.Water("mana", manaGoal())
  elseif step == "traded" then
    look(ns.Stock.Icon(entry), L["Water is in the trade"], L["Close the trade and you can drink"], nil, kind)
    ns.Gate.Water("mana", manaGoal())
  elseif step == "drinking" then
    look(entry and ns.Stock.Icon(entry) or ns.SpellIcon(ns.Mana.EvocationSpell()), L["Drinking"],
      drinkingLine(), WATER_TINT, kind)
    ns.Gate.Water("drink", nil, ns.Mana.DrinkLeft())
  elseif step == "full" then
    look(entry and ns.Stock.Icon(entry) or ns.SpellIcon(ns.Mana.EvocationSpell()), L["Mana is full"],
      L["Stop drinking, just move"], WATER_TINT, kind)
  elseif step == "conjure" then
    look(ns.Stock.Icon(entry), ns.Stock.Name(entry), L["Out of mana: make water to drink"], WATER_TINT, kind)
    castSpell, castKind = ns.SpellName(entry.spell), "water"
    if castSpell then showCast() end
  elseif step == "own" then
    look(ns.Stock.Icon(entry), ns.small and ns.Stock.Short(entry) or ns.Stock.Name(entry), L["For yourself, so you never run dry"], WATER_TINT, L["Your water"])
    castSpell, castKind = ns.SpellName(entry.spell), "water"
    if castSpell then showCast() end
  elseif step == "stock" then
    local _, have, want = ns.Mana.Stockpile()
    look(ns.Stock.Icon(entry), ns.small and ns.Stock.Short(entry) or ns.Stock.Name(entry),
      string.format(L["Stock: %d of %d stacks"], have or 0, want or 0), entry.kind == "water" and WATER_TINT or C.gold, L["Fill up"])
    castSpell, castKind = ns.SpellName(entry.spell), entry.kind == "food" and "food" or "water"
    if castSpell then showCast() end
  else
    local spell = dueSpell()
    look(spell and ns.SpellIcon(spell), L["Out of mana"], L["No water left, wait a moment"], nil, kind)
    ns.Gate.Water("mana", manaGoal())
  end
end

local function showMark()
  look(UI.RAID_MARK .. ns.db.profile.markIcon, L["Mark yourself"], L["Your next key press marks you"], C.gold,
    L["Mark"])
end

-- What you cast yourself, not from this key: the wheel shows that too.
local function handCast(due)
  if ns.Demo:Active() or not UnitCastingInfo then return nil end
  local name = UnitCastingInfo("player")
  if ns.IsSecret(name) or type(name) ~= "string" or name == due then return nil end
  for _, portal in ipairs(ns.PORTALS) do
    if name == ns.SpellName(portal.spell) then return { name = name, portal = portal, spell = portal.spell } end
    if name == ns.SpellName(portal.teleport) then
      return { name = name, portal = portal, spell = portal.teleport, own = true }
    end
  end
  for _, kind in ipairs({ "water", "food" }) do
    local entry = ns.Conjured.Best(kind, ns.UnitLevel("player"), function(one) return ns.SpellKnown(one.spell) end)
    if entry and name == ns.SpellName(entry.spell) then return { name = name, entry = entry } end
  end
  return nil
end

local function showHand(hand)
  if hand.portal then
    look(ns.CityIcon(hand.portal), hand.portal.name, hand.own and L["For yourself"] or L["You open it yourself"],
      UI.TINTS[hand.portal.key] or C.accent, L["Casting"])
    castKind = "portal"
  else
    local food = hand.entry.kind == "food"
    look(ns.Stock.Icon(hand.entry), ns.small and ns.Stock.Short(hand.entry) or ns.Stock.Name(hand.entry),
      L["You make it yourself"], food and C.gold or WATER_TINT, L["Casting"])
    castKind = food and "food" or "water"
  end
  castSpell = hand.name
  showCast()
end

local function showIdle()
  local first = ns.Portals:First()
  local eating, foodLeft = ns.Mana.Eating()
  if eating then
    local dish = ns.Conjured.Best("food", ns.UnitLevel("player")) or { spell = 0 }
    look(ns.Stock.Icon(dish), L["Eating"],
      L["Move when you have enough"], nil, L["Food"])
    button.icon:SetDesaturated(false)
    ns.Gate.faded = false
    ns.Gate.Eating(true, foodLeft)
    return
  end
  local title, sub, standing = idleLine()
  local shut = not ns.Session:IsOpen() and not ns.Demo:Active()
  look(ns.CityIcon(first), title, sub, nil, L["Next portal"], shut and "shut" or "slit")
  -- The ring counts down how long the portal behind you still stands.
  local left = standing and ns.Portals:Left(standing.key)
  if left and ring.swipe then
    local color = UI.TINTS[standing.key] or C.accent
    ns.Gate.Standing(left)
    ring.swipe:SetReverse(false)
    ring.swipe:SetSwipeColor(color[1], color[2], color[3], 0.8)
    ring.swipe:SetCooldown(GetTime() - (PORTAL_STANDS - left), PORTAL_STANDS)
  end
end

function CastButton:Refresh()
  if not button then return end
  -- With your teleports under them the words begin at the top.
  local crowded = ns.Teleports.Width() > 0
  button.kind:SetPoint("TOP", 0, crowded and (ns.small and -1 or -4) or ns.small and -14 or -20)
  local portal = Customers:Next()
  local urgent = not portal and conjureNeed(true)
  local away, way, hop
  if not portal then away, way, hop = pickupTarget() end
  local step, home
  if not portal and not away then step, home = homeStep() end
  local need = not portal and not away and not step and conjureNeed(false) or nil
  local rescue, rescueTo
  if not portal and not away and not step and not need and not ns.Group:NeedsMark() then rescue, rescueTo = ns.Rescue:Step() end
  ns.Gate.Eating(false)
  local mana, entry = manaStep()
  local _, due = castAction()
  local hand = handCast(type(due) == "number" and ns.SpellName(due) or due)
  byHand = hand ~= nil
  if hand then
    showHand(hand)
  elseif mana then
    showMana(mana, entry)
  elseif urgent then
    showConjure(urgent, true)
  elseif portal then
    showPortal(portal)
  elseif rescue then
    showRescue(rescue, rescueTo)
  elseif away then
    showPickup(away, way, hop)
  elseif step then
    showHome(step, home)
  elseif need then
    showConjure(need, false)
  elseif ns.Group:NeedsMark() then
    showMark()
  else
    showIdle()
  end
  applyCast()
  if keyOurs ~= keyIsOurs() then self:ApplyKey() end
end

function CastButton:Ring()
  if casting then return castShare(castSpell) or 1, true end
  return ringTint and 1 or 0, false
end

function CastButton:OnEnable()
  for _, later in ipairs({ 0.5, 2, 6 }) do C_Timer.After(later, CastButton.FitTitle) end
  self:RegisterMessage(ns.CHANGED, function()
    applyMarkKeys()
    -- Demo has no message of its own.
    if owner and keyOurs ~= keyIsOurs() then self:ApplyKey() end
  end)
  self:RegisterMessage(ns.OPEN_CHANGED, function() self:ApplyKey() end)
end
