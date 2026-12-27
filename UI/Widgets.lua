local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

local HEADER_TITLE_Y = -15
local CLOSE_INSET = { -8, -9 }
local CLOSE_SIZE = 28
local CLOSE_GLYPH = "\195\151"
local LOGO_WIDTH, LOGO_HEIGHT = 96, 24
local LOGO_ALPHA = 0.8
local TOOLTIP_BODY = { 0.8, 0.8, 0.8 }
local COIN_SIZE = 12
local EDIT_INSET = 10
local CHAT_FACE = "Fonts\\ARIALN.TTF"

UI.CREDIT_HEIGHT = LOGO_HEIGHT

local function coinIcon(texture, size)
  return "|T" .. texture .. ":" .. size .. ":" .. size .. ":2:0|t"
end

local function coinIcons(size)
  local textures = UI.COIN_TEXTURES
  return coinIcon(textures[1], size), coinIcon(textures[2], size), coinIcon(textures[3], size)
end

local GOLD, SILVER, COPPER = coinIcons(COIN_SIZE)
local COIN_ICONS = { g = GOLD, s = SILVER, c = COPPER }

function UI.Coins(copper, size)
  if not size then return ns.Money.Format(copper, GOLD, SILVER, COPPER) end
  return ns.Money.Format(copper, coinIcons(size))
end

function UI.Iconize(text)
  return (string.gsub(text, "(%d+)([gsc])%f[^%a]", function(amount, unit) return amount .. COIN_ICONS[unit] end))
end

function UI.CyrillicFont()
  local face = ChatFontNormal and ChatFontNormal:GetFont()
  return face or CHAT_FACE
end

local function fitFont(region, value)
  local cyrillic = ns.Russian.Has(value)
  if cyrillic == region.cyrillic then return end
  region.cyrillic = cyrillic
  region:PlainSetFont(cyrillic and UI.CyrillicFont() or region.face, region.size, region.flags)
end

local function setFont(self, face, size, flags)
  self.face, self.size, self.flags = face, size, flags
  return self:PlainSetFont(self.cyrillic and UI.CyrillicFont() or face, size, flags)
end

local function setText(self, value)
  fitFont(self, value)
  return self:PlainSetText(value)
end

function UI.Readable(region, face, size, flags)
  region.PlainSetFont, region.PlainSetText = region.SetFont, region.SetText
  region.SetFont, region.SetText = setFont, setText
  region.cyrillic = false
  region:SetFont(face, size, flags or "")
  return region
end

function UI.FitFont(region)
  fitFont(region, region:GetText())
end

function UI.Label(parent, size, color, face, justify)
  local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  UI.Readable(text, face or UI.BODY_FONT, size or 14)
  text:SetJustifyH(justify or "LEFT")
  text:SetWordWrap(false)
  UI.Color(text, color or C.text)
  return text
end

function UI.Title(parent, size, color, justify)
  return UI.Label(parent, size, color or C.text, UI.TITLE_FONT, justify)
end

function UI.Wrapped(label, width)
  label:SetWidth(width)
  label:SetWordWrap(true)
  return label
end

function UI.Place(region, parent, x, y, width, height)
  region:ClearAllPoints()
  region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
  if width then region:SetSize(math.max(1, width), math.max(1, height)) end
end

local CORNERS = {
  { "TOPLEFT", 1, -1, 0, 0.5, 0, 0.5 },
  { "TOPRIGHT", -1, -1, 0.5, 1, 0, 0.5 },
  { "BOTTOMLEFT", 1, 1, 0, 0.5, 0.5, 1 },
  { "BOTTOMRIGHT", -1, 1, 0.5, 1, 0.5, 1 },
}

local Shape = {}
Shape.__index = Shape

function Shape:SetColor(color, alpha)
  for _, texture in ipairs(self.corners) do UI.Tint(texture, color, alpha) end
  for _, texture in ipairs(self.rects) do UI.Paint(texture, color, alpha) end
end

function Shape:SetShown(shown)
  for _, texture in ipairs(self.parts) do texture:SetShown(shown) end
end

local function newShape(parent, layer, sublevel)
  local shape = setmetatable({ parts = {}, corners = {}, rects = {} }, Shape)
  function shape.piece(list, file)
    local texture = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
    if file then texture:SetTexture(file) end
    list[#list + 1] = texture
    shape.parts[#shape.parts + 1] = texture
    return texture
  end
  return shape
end

function UI.Box(parent, layer, sublevel, inset)
  inset = inset or 0
  local shape = newShape(parent, layer, sublevel)
  local fill = shape.piece(shape.rects)
  fill:SetPoint("TOPLEFT", inset, -inset)
  fill:SetPoint("BOTTOMRIGHT", -inset, inset)
  return shape
end

function UI.Round(parent, radius, layer, sublevel, inset)
  inset = inset or 0
  local shape = newShape(parent, layer, sublevel)
  local piece = shape.piece
  for _, spot in ipairs(CORNERS) do
    local corner = piece(shape.corners, UI.ROUND)
    corner:SetSize(radius, radius)
    corner:SetPoint(spot[1], spot[2] * inset, spot[3] * inset)
    corner:SetTexCoord(spot[4], spot[5], spot[6], spot[7])
  end
  local edge = radius + inset
  local top = piece(shape.rects)
  top:SetPoint("TOPLEFT", edge, -inset)
  top:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", -edge, -edge)
  local bottom = piece(shape.rects)
  bottom:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", edge, edge)
  bottom:SetPoint("BOTTOMRIGHT", -edge, inset)
  local middle = piece(shape.rects)
  middle:SetPoint("TOPLEFT", inset, -edge)
  middle:SetPoint("BOTTOMRIGHT", -inset, edge)
  return shape
end

local SHADOW = { 0, 0, 0 }
local SHADOW_CORNERS = {
  { "BOTTOMRIGHT", "TOPLEFT", 0, 0.5, 0, 0.5 },
  { "BOTTOMLEFT", "TOPRIGHT", 0.5, 1, 0, 0.5 },
  { "TOPRIGHT", "BOTTOMLEFT", 0, 0.5, 0.5, 1 },
  { "TOPLEFT", "BOTTOMRIGHT", 0.5, 1, 0.5, 1 },
}
local SHADOW_SIDES = {
  { "BOTTOMLEFT", "TOPLEFT", "BOTTOMRIGHT", "TOPRIGHT", 0.5, 0.5, 0, 0.5, "SetHeight" },
  { "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT", 0.5, 0.5, 0.5, 1, "SetHeight" },
  { "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT", 0, 0.5, 0.5, 0.5, "SetWidth" },
  { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", 0.5, 1, 0.5, 0.5, "SetWidth" },
}

function UI.Shadow(frame, spread, alpha, drop)
  local shape = newShape(frame, "BACKGROUND", -8)
  local piece = shape.piece
  for _, spot in ipairs(SHADOW_CORNERS) do
    local corner = piece(shape.corners, UI.GLOW)
    corner:SetSize(spread, spread)
    corner:SetPoint(spot[1], frame, spot[2], 0, -drop)
    corner:SetTexCoord(spot[3], spot[4], spot[5], spot[6])
  end
  for _, spot in ipairs(SHADOW_SIDES) do
    local side = piece(shape.corners, UI.GLOW)
    side:SetPoint(spot[1], frame, spot[2], 0, -drop)
    side:SetPoint(spot[3], frame, spot[4], 0, -drop)
    side:SetTexCoord(spot[5], spot[6], spot[7], spot[8])
    side[spot[9]](side, spread)
  end
  local middle = piece(shape.rects)
  middle:SetPoint("TOPLEFT", 0, -drop)
  middle:SetPoint("BOTTOMRIGHT", 0, -drop)
  shape:SetColor(SHADOW, alpha)
  return shape
end

function UI.Dot(parent, size, layer, color)
  local dot = parent:CreateTexture(nil, layer or "ARTWORK")
  dot:SetTexture(UI.ROUND)
  dot:SetSize(size, size)
  if color then UI.Tint(dot, color) end
  return dot
end

function UI.RoundIcon(parent, icon)
  if not parent.CreateMaskTexture or not icon.AddMaskTexture then return end
  local mask = parent:CreateMaskTexture()
  if not mask then return end
  mask:SetTexture(UI.ROUNDED, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints(icon)
  icon:AddMaskTexture(mask)
end

function UI.Icon(parent, size, holder)
  local icon = parent:CreateTexture(nil, "ARTWORK")
  icon:SetSize(size, size)
  icon:SetTexCoord(unpack(UI.ICON_CROP))
  UI.RoundIcon(holder or parent, icon)
  return icon
end

function UI.Hover(widget, shape, base, over, baseAlpha, overAlpha)
  shape:SetColor(base, baseAlpha)
  widget:HookScript("OnEnter", function() shape:SetColor(over, overAlpha) end)
  widget:HookScript("OnLeave", function() shape:SetColor(base, baseAlpha) end)
end

local function resolve(value, widget)
  if type(value) == "function" then return value(widget) end
  return value
end

-- Descriptions on the shop's own windows are off unless you want them; the
-- options keep theirs.
local PLAIN = { PortalShopV2Frame = true, PortalShopV2Talk = true, PortalShopV2Tavern = true, PortalShopV2Test = true }

local function quiet(widget)
  if ns.db.profile.tooltips then return false end
  local frame = widget
  while frame do
    local name = frame.GetName and frame:GetName()
    if name and PLAIN[name] then return true end
    frame = frame.GetParent and frame:GetParent()
  end
  return false
end

function UI.Tooltip(widget, title, body, note)
  widget:HookScript("OnEnter", function(self)
    if quiet(self) then return end
    local heading = resolve(title, self)
    if not heading then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(heading, 1, 1, 1)
    local text = resolve(body, self)
    if text then GameTooltip:AddLine(text, TOOLTIP_BODY[1], TOOLTIP_BODY[2], TOOLTIP_BODY[3], true) end
    if note then GameTooltip:AddLine(resolve(note, self), C.accent[1], C.accent[2], C.accent[3], true) end
    GameTooltip:Show()
  end)
  widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Key names people know: PADRSHOULDER is R1, SHIFT-F5 is S-F5.
local PAD_NAMES = {
  PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "L1", PADRSHOULDER = "R1", PADLTRIGGER = "L2",
  PADRTRIGGER = "R2", PADLSTICK = "L3", PADRSTICK = "R3", PADDUP = "D-Up", PADDDOWN = "D-Down", PADDLEFT = "D-Left",
  PADDRIGHT = "D-Right", PADFORWARD = "Menu", PADBACK = "View", PADSYSTEM = "Steam", PADSOCIAL = "Share",
  PADPADDLE1 = "P1", PADPADDLE2 = "P2", PADPADDLE3 = "P3", PADPADDLE4 = "P4",
}

function UI.KeyText(key)
  local mods, base = "", key or ""
  for _, mod in ipairs({ { "ALT-", "A-" }, { "CTRL-", "C-" }, { "SHIFT-", "S-" } }) do
    if #base > #mod[1] and string.sub(base, 1, #mod[1]) == mod[1] then
      mods, base = mods .. mod[2], string.sub(base, #mod[1] + 1)
    end
  end
  return mods .. (PAD_NAMES[base] or base)
end

function UI.Button(parent, text, width, height, fill, color)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)
  local base = fill or C.surface
  button.bg = UI.Box(button)
  UI.Hover(button, button.bg, base, UI.Lighten(base, 0.08))
  button.label = UI.Title(button, 14, color or C.text)
  button.label:SetPoint("CENTER")
  button.label:SetText(text)
  return button
end

function UI.ShiftButton(parent, text, width, color, hint, action)
  local button = UI.Button(parent, text, width, 30, C.surface, color)
  button:SetScript("OnClick", function()
    if not IsShiftKeyDown() then
      ns.Print(hint)
      return
    end
    action()
  end)
  return button
end

function UI.Ghost(parent, size)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(size, size)
  button.bg = UI.Box(button)
  UI.Hover(button, button.bg, C.raised, C.raised, 0, 1)
  return button
end

function UI.GlyphButton(parent, size, paint)
  local button = UI.Ghost(parent, size)
  paint(button, C.faint)
  button:HookScript("OnEnter", function() paint(button, C.text) end)
  button:HookScript("OnLeave", function() paint(button, C.faint) end)
  return button
end

function UI.Glyph(parent, name, size, layer)
  local glyph = parent:CreateTexture(nil, layer or "ARTWORK")
  glyph:SetSize(size, size)
  glyph:SetTexture(UI.ICONS)
  local index = UI.ICON_INDEX[name] - 1
  glyph:SetTexCoord(index / UI.ICON_SLOTS, (index + 1) / UI.ICON_SLOTS, 0, 1)
  return glyph
end

-- The coloured pictures on the buttons, in one file, eight in a row.
local PICTURES = ns.MEDIA .. "media\\glyphs"
local PICTURE_SPOT = { tavern = 0, test = 1, trade = 2, earnings = 3, options = 4, price = 5, where = 6, invite = 7,
  spot = 8, kick = 9, forget = 10, send = 11, pause = 12, small = 13, mail = 14, gift = 15 }

function UI.HasPicture(name)
  return PICTURE_SPOT[name] ~= nil
end

function UI.Picture(parent, name, size, layer)
  local picture = parent:CreateTexture(nil, layer or "ARTWORK", nil, 3)
  local spot = PICTURE_SPOT[name]
  local column, row = spot % 8, math.floor(spot / 8)
  picture:SetTexture(PICTURES)
  picture:SetTexCoord(column / 8, (column + 1) / 8, row / 2, (row + 1) / 2)
  picture:SetSize(size, size)
  return picture
end

-- A little bigger under the mouse, that is all the button there is around it.
local GROWN = 1.14
function UI.Lively(button, picture, size)
  button:HookScript("OnEnter", function() picture:SetSize(size * GROWN, size * GROWN) end)
  button:HookScript("OnLeave", function() picture:SetSize(size, size) end)
end

function UI.IconButton(parent, size, name)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(size, size)
  button.icon = UI.Picture(button, name, size)
  button.icon:SetPoint("CENTER")
  UI.Lively(button, button.icon, size)
  return button
end

-- A picture before the words of a button, the two together in its middle.
function UI.WithPicture(button, name, size)
  local picture = UI.Picture(button, name, size)
  button.label:ClearAllPoints()
  button.label:SetPoint("CENTER", (size + 3) / 2, 0)
  picture:SetPoint("RIGHT", button.label, "LEFT", -3, 0)
  button.picture = picture
  return button
end

function UI.Close(parent, onClick, size, glyphSize)
  local button
  button = UI.GlyphButton(parent, size or CLOSE_SIZE, function(self, color)
    if not self.glyph then
      self.glyph = UI.Label(self, glyphSize or 20, color, nil, "CENTER")
      self.glyph:SetPoint("CENTER", 0, 1)
      self.glyph:SetText(CLOSE_GLYPH)
    end
    UI.Color(self.glyph, color)
  end)
  button:SetScript("OnClick", onClick)
  return button
end

function UI.Card(frame, fill, edge)
  local card = {
    edge = UI.Box(frame, "BACKGROUND", -2, -1),
    fill = UI.Box(frame, "BACKGROUND", -1),
  }
  function card.SetColors(fillColor, edgeColor, edgeAlpha)
    card.fill:SetColor(fillColor)
    card.edge:SetColor(edgeColor, edgeAlpha)
  end
  card.SetColors(fill or C.card, edge or C.line)
  return card
end

function UI.Glow(parent, width, height, layer)
  local glow = parent:CreateTexture(nil, layer or "BACKGROUND", nil, 1)
  glow:SetTexture(UI.GLOW)
  glow:SetSize(width, height)
  glow:SetBlendMode("ADD")
  return glow
end

local TRACK_WIDTH, TRACK_HEIGHT = 34, 18
local KNOB_SIZE, KNOB_GAP = 12, 3

local function newTrack(holder)
  holder:SetSize(TRACK_WIDTH, TRACK_HEIGHT)
  local track = UI.Round(holder, TRACK_HEIGHT / 2, "ARTWORK")
  local knob = UI.Dot(holder, KNOB_SIZE, "OVERLAY")
  return function(on)
    track:SetColor(on and C.accent or C.raised)
    UI.Tint(knob, on and C.ground or C.dim)
    knob:ClearAllPoints()
    knob:SetPoint(on and "RIGHT" or "LEFT", holder, on and "RIGHT" or "LEFT", on and -KNOB_GAP or KNOB_GAP, 0)
  end
end

function UI.Toggle(parent, onClick)
  local button = CreateFrame("Button", nil, parent)
  button.Set = newTrack(button)
  button:SetScript("OnClick", onClick)
  button.Set(false)
  return button
end

local CUT = 16
local CUT_CELL = 0.25
local CUT_FILL, CUT_THIN, CUT_THICK = 0, 1, 2
local BRACKET_LONG, BRACKET_SHORT = 44, 30
local PANEL_ALPHA = 0.95
local RIM_ALPHA = 0.1

UI.CUT_SIZE = CUT

local function cutPiece(parent, cell, flip, layer, sublevel)
  local piece = parent:CreateTexture(nil, layer, nil, sublevel)
  piece:SetTexture(UI.CUT)
  piece:SetSize(CUT, CUT)
  local left, right = cell * CUT_CELL, (cell + 1) * CUT_CELL
  if flip then piece:SetTexCoord(right, left, 1, 0) else piece:SetTexCoord(left, right, 0, 1) end
  return piece
end

local function strip(parent, layer, sublevel, color, alpha)
  local texture = parent:CreateTexture(nil, layer, nil, sublevel)
  UI.Paint(texture, color, alpha)
  return texture
end

-- On the Steam Deck the windows can sit above everything, and then nothing
-- shines through them.
function UI.OnTop()
  local profile = ns.db and ns.db.profile
  return profile and profile.onTop and (profile.steamDeck or profile.deckView) and true or false
end

function UI.Lift(frame, level, always)
  if not always and not UI.OnTop() then return end
  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(level)
end

local function cutFill(frame)
  local PANEL_ALPHA = UI.OnTop() and 1 or PANEL_ALPHA
  local top = strip(frame, "BACKGROUND", -8, C.panel, PANEL_ALPHA)
  top:SetPoint("TOPLEFT", CUT, 0)
  top:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, -CUT)
  local middle = strip(frame, "BACKGROUND", -8, C.panel, PANEL_ALPHA)
  middle:SetPoint("TOPLEFT", 0, -CUT)
  middle:SetPoint("BOTTOMRIGHT", 0, CUT)
  local bottom = strip(frame, "BACKGROUND", -8, C.panel, PANEL_ALPHA)
  bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, CUT)
  bottom:SetPoint("BOTTOMRIGHT", -CUT, 0)
  local first = cutPiece(frame, CUT_FILL, false, "BACKGROUND", -8)
  first:SetPoint("TOPLEFT")
  local last = cutPiece(frame, CUT_FILL, true, "BACKGROUND", -8)
  last:SetPoint("BOTTOMRIGHT")
  UI.Tint(first, C.panel, PANEL_ALPHA)
  UI.Tint(last, C.panel, PANEL_ALPHA)
end

local function cutRim(frame)
  local top = strip(frame, "BORDER", 0, C.white, RIM_ALPHA)
  top:SetPoint("TOPLEFT", CUT, 0)
  top:SetPoint("TOPRIGHT")
  top:SetHeight(1)
  local right = strip(frame, "BORDER", 0, C.white, RIM_ALPHA)
  right:SetPoint("TOPRIGHT")
  right:SetPoint("BOTTOMRIGHT", 0, CUT)
  right:SetWidth(1)
  local bottom = strip(frame, "BORDER", 0, C.white, RIM_ALPHA)
  bottom:SetPoint("BOTTOMLEFT")
  bottom:SetPoint("BOTTOMRIGHT", -CUT, 0)
  bottom:SetHeight(1)
  local left = strip(frame, "BORDER", 0, C.white, RIM_ALPHA)
  left:SetPoint("TOPLEFT", 0, -CUT)
  left:SetPoint("BOTTOMLEFT")
  left:SetWidth(1)
  local first = cutPiece(frame, CUT_THIN, false, "BORDER", 0)
  first:SetPoint("TOPLEFT")
  local last = cutPiece(frame, CUT_THIN, true, "BORDER", 0)
  last:SetPoint("BOTTOMRIGHT")
  UI.Tint(first, C.white, RIM_ALPHA)
  UI.Tint(last, C.white, RIM_ALPHA)
end

local function cutBrackets(frame, color)
  local first = cutPiece(frame, CUT_THICK, false, "BORDER", 1)
  first:SetPoint("TOPLEFT")
  local last = cutPiece(frame, CUT_THICK, true, "BORDER", 1)
  last:SetPoint("BOTTOMRIGHT")
  local parts = { first, last }
  local function line(point, x, y, width, height)
    local bar = strip(frame, "BORDER", 1, color)
    bar:SetPoint(point, x, y)
    bar:SetSize(width, height)
    parts[#parts + 1] = bar
  end
  line("TOPLEFT", CUT - 1, 0, BRACKET_LONG, 2)
  line("TOPLEFT", 0, -(CUT - 1), 2, BRACKET_SHORT)
  line("BOTTOMRIGHT", -(CUT - 1), 0, BRACKET_LONG, 2)
  line("BOTTOMRIGHT", 0, CUT - 1, 2, BRACKET_SHORT)
  for _, part in ipairs(parts) do UI.Tint(part, color) end
  return parts
end

function UI.Window(frame, color)
  cutFill(frame)
  cutRim(frame)
  return cutBrackets(frame, color or C.accent)
end

function UI.CircleIcon(parent, size, layer)
  local icon = parent:CreateTexture(nil, layer or "ARTWORK")
  icon:SetSize(size, size)
  icon:SetTexCoord(unpack(UI.ICON_CROP))
  if parent.CreateMaskTexture and icon.AddMaskTexture then
    local mask = parent:CreateMaskTexture()
    if mask then
      mask:SetTexture(UI.ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
      mask:SetAllPoints(icon)
      icon:AddMaskTexture(mask)
    end
  end
  return icon
end

function UI.Ordinal(count)
  local last, tens = count % 10, count % 100
  if (tens >= 11 and tens <= 13) or last == 0 or last > 3 then return string.format(L["%dth"], count) end
  return string.format(({ L["%dst"], L["%dnd"], L["%drd"] })[last], count)
end

function UI.Header(frame, text, onClose, options)
  options = options or {}
  local title = UI.Title(frame, options.size or 18, UI.HeadColor())
  title:SetPoint("TOPLEFT", options.left or 16, options.top or HEADER_TITLE_Y)
  title:SetText(UI.Upper(text))
  if options.kicker then
    local kicker = UI.Title(frame, 10, C.accent)
    kicker:SetPoint("BOTTOMLEFT", title, "TOPLEFT", 0, 3)
    kicker:SetText(UI.Upper(options.kicker))
  end
  local close = UI.Close(frame, onClose)
  local inset = options.closeInset or CLOSE_INSET
  close:SetPoint("TOPRIGHT", inset[1], inset[2])
  return title, close
end

function UI.Movable(frame, onStop, guard)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self)
    if not guard or guard() then self:StartMoving() end
  end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if onStop then onStop(self) end
  end)
end

local GRIP_STEP = 5
local GRIP_DOTS = 3
local GRIP_DOT = 2
UI.GRIP_SIZE = 28
UI.SCALE_MIN, UI.SCALE_MAX = 0.6, 1.5

local function clampScale(scale)
  scale = math.floor(scale * 100 + 0.5) / 100
  return math.max(UI.SCALE_MIN, math.min(UI.SCALE_MAX, scale))
end

local function corner(frame)
  local scale = frame:GetScale() or 1
  local right, top = frame:GetRight(), frame:GetTop()
  if not right or not top then return end
  return right * scale, top * scale
end

local function place(frame, scale, right, top)
  frame:SetScale(scale)
  frame:ClearAllPoints()
  frame:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right / scale, top / scale)
end

local function cursor()
  local x, y = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale() or 1
  return x / scale, y / scale
end

function UI.SizeGrip(frame, onStop, guard)
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(UI.GRIP_SIZE, UI.GRIP_SIZE)
  grip:SetPoint("BOTTOMLEFT")
  grip:SetFrameLevel(frame:GetFrameLevel() + 10)
  local dots = {}
  for x = 1, GRIP_DOTS do
    for y = 1, GRIP_DOTS do
      if x + y <= GRIP_DOTS + 1 then
        local dot = grip:CreateTexture(nil, "OVERLAY")
        dot:SetSize(GRIP_DOT, GRIP_DOT)
        dot:SetPoint("CENTER", grip, "BOTTOMLEFT", x * GRIP_STEP, y * GRIP_STEP)
        dots[#dots + 1] = dot
      end
    end
  end
  local function paint(color)
    for _, dot in ipairs(dots) do UI.Paint(dot, color) end
  end
  paint(C.faint)
  local start
  local function release()
    start = nil
    grip:SetScript("OnUpdate", nil)
    if not grip:IsMouseOver() then paint(C.faint) end
  end
  local function stop()
    if not start then return end
    release()
    if onStop then onStop(frame) end
  end
  local function follow()
    if (guard and not guard()) or not IsMouseButtonDown("LeftButton") then return stop() end
    local x, y = cursor()
    local dx, dy = start.right - x, start.top - y
    local ratio = (dx * start.dx + dy * start.dy) / start.length
    place(frame, clampScale(start.scale * ratio), start.right, start.top)
  end
  grip:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" or (guard and not guard()) then return end
    local right, top = corner(frame)
    if not right then return end
    local x, y = cursor()
    local dx, dy = right - x, top - y
    start = { scale = frame:GetScale() or 1, right = right, top = top, dx = dx, dy = dy,
      length = math.max(1, dx * dx + dy * dy) }
    GameTooltip:Hide()
    paint(C.accent)
    grip:SetScript("OnUpdate", follow)
  end)
  grip:SetScript("OnMouseUp", stop)
  grip:SetScript("OnDoubleClick", function()
    release()
    if guard and not guard() then return end
    local right, top = corner(frame)
    if not right then return end
    place(frame, 1, right, top)
    if onStop then onStop(frame) end
  end)
  grip:HookScript("OnEnter", function() paint(C.accent) end)
  grip:HookScript("OnLeave", function() if not start then paint(C.faint) end end)
  UI.Tooltip(grip, L["Window size"], L["Drag to make the window smaller or larger. Double-click for the normal size."])
  return grip
end

function UI.Closable(name)
  table.insert(UISpecialFrames, name)
end

function UI.EditBox(parent, width, height, size, color)
  local box = CreateFrame("EditBox", nil, parent)
  box:SetSize(width, height)
  box:SetAutoFocus(false)
  box:SetFontObject("ChatFontNormal")
  UI.Readable(box, UI.BODY_FONT, size)
  box:HookScript("OnTextChanged", UI.FitFont)
  UI.Color(box, color or C.text)
  return box
end

function UI.Field(parent, width, height, color)
  local box = UI.EditBox(parent, width, height, 15, color)
  box:SetTextInsets(EDIT_INSET, EDIT_INSET, 0, 0)
  box:SetMaxLetters(220)
  local ring = UI.Box(box, "BACKGROUND", -2, -1)
  ring:SetColor(C.accent, 0)
  UI.Box(box, "BACKGROUND", -1):SetColor(C.surface)
  box:HookScript("OnEditFocusGained", function() ring:SetColor(C.accent, 0.8) end)
  box:HookScript("OnEditFocusLost", function() ring:SetColor(C.accent, 0) end)
  return box
end

function UI.ReadOnly(box, text)
  box:SetScript("OnTextChanged", function(self, typed)
    if not typed then return end
    self:SetText(resolve(text, self))
    self:HighlightText()
  end)
end

function UI.Scroll(frame, step)
  frame:EnableMouseWheel(true)
  frame:SetScript("OnMouseWheel", function(self, delta)
    local range = self:GetVerticalScrollRange() or 0
    self:SetVerticalScroll(math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - delta * step)))
  end)
end

local THUMB_WIDTH = 3
local THUMB_MIN = 24

function UI.ScrollThumb(scroll, gap)
  local thumb = scroll:GetParent():CreateTexture(nil, "ARTWORK")
  thumb:SetWidth(THUMB_WIDTH)
  UI.Paint(thumb, C.white, 0.2)
  local function move()
    local view, range = scroll:GetHeight() or 0, scroll:GetVerticalScrollRange() or 0
    thumb:SetShown(range > 0 and view > 0)
    if range <= 0 or view <= 0 then return end
    local height = math.max(THUMB_MIN, view * view / (view + range))
    local offset = math.min(range, scroll:GetVerticalScroll() or 0) / range * (view - height)
    thumb:SetHeight(height)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPLEFT", scroll, "TOPRIGHT", gap or 2, -offset)
  end
  scroll:HookScript("OnScrollRangeChanged", move)
  scroll:HookScript("OnVerticalScroll", move)
  scroll.thumb = thumb
  move()
  return move
end

function UI.FollowCursor(box, scroll)
  box:SetScript("OnCursorChanged", function(_, _, y, _, height)
    local top, view = scroll:GetVerticalScroll(), scroll:GetHeight()
    y = -y
    if y < top then
      scroll:SetVerticalScroll(y)
    elseif y + height > top + view then
      scroll:SetVerticalScroll(y + height - view)
    end
  end)
end

function UI.Pool(make)
  local items, used = {}, 0
  local pool = {}
  function pool.Reset()
    for i = 1, #items do items[i]:Hide() end
    used = 0
  end
  function pool.Get()
    used = used + 1
    local item = items[used]
    if not item then
      item = make()
      items[used] = item
    end
    item:Show()
    return item
  end
  return pool
end

function UI.Switch(parent, width, height, text, hint, name)
  local button = CreateFrame("Button", name, parent)
  button:SetSize(width, height)
  button.bg = UI.Box(button)
  UI.Hover(button, button.bg, C.surface, C.surface, 0, 1)
  local holder = CreateFrame("Frame", nil, button)
  local paint = newTrack(holder)
  holder:SetPoint("TOPRIGHT", -8, -(height - TRACK_HEIGHT) / 2)
  local line = UI.Label(button, 14, C.text)
  line:SetPoint("TOPLEFT", 6, -8)
  line:SetText(text)
  if hint then
    local info = button:CreateTexture(nil, "ARTWORK")
    info:SetSize(14, 14)
    UI.Paint(info, C.raised)
    info:SetPoint("LEFT", line, "RIGHT", 6, 0)
    local mark = UI.Title(button, 11, C.dim)
    mark:SetPoint("CENTER", info, "CENTER", 0, 0)
    mark:SetText("i")
    UI.Tooltip(button, text, hint)
  end
  function button.Set(on, faded)
    paint(on)
    UI.Color(line, faded and C.faint or on and C.text or C.soft)
  end
  button.holder, button.line = holder, line
  return button
end

function UI.Credit(parent, onClick, clickHint)
  local holder = CreateFrame("Frame", nil, parent)
  local made = UI.Label(holder, 13, C.dim)
  made:SetPoint("LEFT", 0, 0)
  made:SetText(L["Made by"])
  local logo = CreateFrame("Button", nil, holder)
  local name = UI.Title(logo, 15, C.soft)
  name:SetPoint("LEFT", 0, 0)
  name:SetText("BukLasu")
  logo:SetSize((name:GetStringWidth() or 60) + 2, LOGO_HEIGHT)
  logo:SetPoint("LEFT", made, "RIGHT", 6, 0)
  holder:SetSize((made:GetStringWidth() or 44) + 6 + logo:GetWidth(), LOGO_HEIGHT)
  logo:HookScript("OnEnter", function() UI.Color(name, C.accent) end)
  logo:HookScript("OnLeave", function() UI.Color(name, C.soft) end)
  UI.Tooltip(logo, "BukLasu", L["PortalShop V2, made by BukLasu. Based on PortalShop by Streambliss (MIT licence)."])
  if onClick then logo:SetScript("OnClick", onClick) end
  return holder
end

-- The same as a sign for the big window: the logo and the name on a plate.
function UI.Sign(parent)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(174, 48)
  local logo = holder:CreateTexture(nil, "ARTWORK", nil, 3)
  logo:SetTexture(ns.MEDIA .. "media\\logo")
  logo:SetSize(47, 47)
  logo:SetPoint("LEFT")
  local name = holder:CreateTexture(nil, "ARTWORK", nil, 1)
  name:SetTexture(ns.MEDIA .. "media\\nametag")
  name:SetSize(124, 27)
  name:SetPoint("LEFT", logo, "RIGHT", 1, -10)
  local made = UI.Label(holder, 12, C.soft)
  made:SetPoint("LEFT", logo, "RIGHT", 7, 15)
  made:SetText(string.lower(L["Made by"]))
  UI.Tooltip(holder, "BukLasu", L["Taxi Portal, made by BukLasu. Based on PortalShop by Streambliss (MIT licence)."])
  return holder
end

local REPORT_DATE = "%d %b"
local REPORT_LINES = 3

function UI.ReasonText(reason, city)
  if reason ~= ns.Reports.UNPAID then return L["did not pay"] end
  local portal = ns.PortalByKey(city)
  if not portal then return L["took a portal without paying"] end
  return string.format(L["took a portal to %s without paying"], portal.name)
end

function UI.ReportLines(key)
  local list = ns.Reports.Of(key)
  if #list == 0 then return nil end
  local lines = {}
  for i = 1, math.min(#list, REPORT_LINES) do
    local report = list[i]
    lines[i] = string.format(L["%s, %s: %s"], report.mage, date(REPORT_DATE, report.at),
      UI.ReasonText(report.reason, report.city))
  end
  return table.concat(lines, "\n")
end
