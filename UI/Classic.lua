local _, ns = ...

local UI = ns.UI
local C = UI.C

-- The classic look: grey stone, a bronze frame with riveted corners, red buttons
-- with gold words. The frame is the one from BukLasu Ellesmere, so both match.
-- Chosen once, when the interface loads; without it everything is as it was.

local M = ns.MEDIA .. "media\\"
local STONE, SHADE, RIVET = M .. "stone", M .. "shade", M .. "rivet"
local ACROSS, DOWN = M .. "bronzeh", M .. "bronzev"
local RING, GLOSS = M .. "bronzering", M .. "gloss"

local METAL = { 0.66, 0.47, 0.26 }
local RED, WORDS = { 0.34, 0.055, 0.04 }, { 1, 0.82, 0.12 }
local COLORS = {
  panel = { 0.09, 0.088, 0.085 }, edge = { 0.38, 0.35, 0.29 }, surface = { 0.165, 0.158, 0.15 },
  raised = { 0.25, 0.24, 0.22 }, card = { 0.12, 0.115, 0.11 }, field = { 0.045, 0.043, 0.04 },
  line = { 0.34, 0.31, 0.25 }, rim = { 0.38, 0.35, 0.29 }, text = { 1, 1, 1 }, soft = { 0.9, 0.88, 0.83 },
  dim = { 0.7, 0.67, 0.61 }, faint = { 0.57, 0.54, 0.49 }, accent = { 1, 0.82, 0.12 }, gold = { 1, 0.82, 0.12 },
}
local INK = {
  bar = { 0.42, 0.31, 0.17 }, barToday = { 0.6, 0.45, 0.24 }, capToday = { 1, 0.9, 0.5 }, capPicked = { 1, 0.95, 0.75 },
  grid = { 0.2, 0.19, 0.17 }, base = { 0.36, 0.33, 0.27 }, dash = { 0.5, 0.46, 0.38 }, panel = { 0.1, 0.097, 0.092 },
  tip = { 0.16, 0.155, 0.145 }, rug = { 0.42, 0.39, 0.33 }, picked = { 0.24, 0.2, 0.1 }, closed = { 0.32, 0.3, 0.27 },
}

local on = false

-- The colours everyone holds are changed in place, before any window is built.
function UI.Dress()
  if on or ns.db.profile.classicLook == false then return end
  on = true
  for name, color in pairs(COLORS) do
    local mine = C[name]
    mine[1], mine[2], mine[3] = color[1], color[2], color[3]
  end
  local ink = UI.EarningsKit and UI.EarningsKit.INK
  for name, color in pairs(ink and INK or {}) do
    local mine = ink[name]
    if mine then mine[1], mine[2], mine[3] = color[1], color[2], color[3] end
  end
  UI.NOTICE.info.bg = { 0.14, 0.135, 0.13 }
  UI.NOTICE.accent.bg = { 0.19, 0.16, 0.06 }
end

function UI.Classic()
  return on
end

-- The title of a window: gold here, white in the plain look.
function UI.HeadColor()
  return on and C.gold or C.text
end

local function lines(frame, layer, color, alpha, thick, dark, bright)
  for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", "SetHeight", bright }, { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight", dark },
    { "TOPLEFT", "BOTTOMLEFT", "SetWidth", color }, { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth", dark } }) do
    local line = frame:CreateTexture(nil, layer)
    line:SetPoint(side[1])
    line:SetPoint(side[2])
    line[side[3]](line, thick)
    UI.Paint(line, side[4] or color, alpha)
  end
end

-- How much bigger or smaller than drawn the bronze is, and its parts: how far
-- the corner reaches out of the window and into it, and how wide the bars are.
local SIZE = 0.6
local OUT, IN_X, IN_Y, BAR = 45 * SIZE, 71 * SIZE, 75 * SIZE, 48 * SIZE
local CORNERS = {
  { "TOPLEFT", -1, 1, 1, 0, 0, 1 }, { "TOPRIGHT", 1, 1, 0, 1, 0, 1 },
  { "BOTTOMLEFT", -1, -1, 1, 0, 1, 0 }, { "BOTTOMRIGHT", 1, -1, 0, 1, 1, 0 },
}

local function stone(frame)
  local back = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
  back:SetTexture(STONE)
  back:SetAllPoints()
  local shade = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
  shade:SetTexture(SHADE)
  shade:SetAllPoints()
  -- Cut to the shape of the window, so the stone is never pulled out of shape.
  local function fit()
    local width, height = frame:GetSize()
    if not width or width < 1 or height < 1 then return end
    local most = math.max(width, height)
    back:SetTexCoord(0, width / most, 0, height / most)
  end
  frame:HookScript("OnSizeChanged", fit)
  fit()
end

local function bronze(frame)
  local rim = CreateFrame("Frame", nil, frame)
  rim:SetAllPoints()
  rim:SetFrameLevel(frame:GetFrameLevel() + 30)
  local function piece(file)
    local texture = rim:CreateTexture(nil, "ARTWORK")
    texture:SetTexture(file)
    return texture
  end
  for _, spot in ipairs(CORNERS) do
    local corner = piece(RIVET)
    corner:SetSize(OUT + IN_X, OUT + IN_Y)
    corner:SetPoint(spot[1], spot[2] * OUT, spot[3] * OUT)
    corner:SetTexCoord(spot[4], spot[5], spot[6], spot[7])
  end
  for _, side in ipairs({ { "TOP", 0, 1 }, { "BOTTOM", 1, 0 } }) do
    local bar = piece(ACROSS)
    bar:SetHeight(BAR)
    bar:SetPoint("LEFT", frame, side[1] .. "LEFT", IN_X, 0)
    bar:SetPoint("RIGHT", frame, side[1] .. "RIGHT", -IN_X, 0)
    bar:SetTexCoord(0, 1, side[2], side[3])
  end
  for _, side in ipairs({ { "LEFT", 1, 0 }, { "RIGHT", 0, 1 } }) do
    local bar = piece(DOWN)
    bar:SetWidth(BAR)
    bar:SetPoint("TOP", frame, "TOP" .. side[1], 0, -IN_Y)
    bar:SetPoint("BOTTOM", frame, "BOTTOM" .. side[1], 0, IN_Y)
    bar:SetTexCoord(side[2], side[3], 0, 1)
  end
end

local plainWindow, plainButton, plainField = UI.Window, UI.Button, UI.Field

function UI.Window(frame, color)
  if not on then return plainWindow(frame, color) end
  stone(frame)
  bronze(frame)
  return {}
end

function UI.Button(parent, text, width, height, fill, color)
  if not on then return plainButton(parent, text, width, height, fill, color) end
  local own = fill == nil or fill == C.surface or fill == C.raised
  if own and (color == nil or color == C.soft or color == C.text) then color = WORDS end
  local button = plainButton(parent, text, width, height, own and RED or fill, color)
  local gloss = button:CreateTexture(nil, "BACKGROUND", nil, 2)
  gloss:SetTexture(GLOSS)
  gloss:SetAllPoints()
  lines(button, "BORDER", METAL, 0.75, 1)
  return button
end

function UI.Field(...)
  local field = plainField(...)
  if on then
    local well = field:CreateTexture(nil, "BACKGROUND", nil, 1)
    well:SetAllPoints()
    UI.Paint(well, C.field, 0.9)
    lines(field, "BORDER", METAL, 0.6, 1)
  end
  return field
end

-- The bronze ring around the round button.
local AROUND = 1.38
function UI.MetalRing(button, ring, size)
  if not on then return false end
  local metal = button:CreateTexture(nil, "ARTWORK", nil, 5)
  metal:SetTexture(RING)
  metal:SetSize(size * AROUND, size * AROUND)
  metal:SetPoint("CENTER", ring, "CENTER")
  return metal
end

-- A metal edge and a shine on a bar of this size, from its top left corner.
function UI.MetalBar(bar, width, height)
  if not on then return end
  local edge = CreateFrame("Frame", nil, bar)
  edge:SetPoint("TOPLEFT", -2, 2)
  edge:SetSize(width + 4, height + 4)
  edge:SetFrameLevel(bar:GetFrameLevel() + 3)
  lines(edge, "BORDER", METAL, 1, 2, UI.Shade(METAL, 0.45), UI.Lighten(METAL, 0.25))
  local gloss = edge:CreateTexture(nil, "BACKGROUND")
  gloss:SetTexture(GLOSS)
  gloss:SetPoint("TOPLEFT", 2, -2)
  gloss:SetPoint("BOTTOMRIGHT", -2, 2)
end
