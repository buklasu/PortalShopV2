local _, ns = ...

local UI = {}
ns.UI = UI

UI.TITLE_FONT = ns.MEDIA .. "fonts\\BarlowSemiCondensed-SemiBold.ttf"
UI.BODY_FONT = ns.MEDIA .. "fonts\\BarlowSemiCondensed-Medium.ttf"
UI.ROUND = ns.MEDIA .. "media\\round"
UI.ROUNDED = ns.MEDIA .. "media\\rounded"
UI.GLOW = ns.MEDIA .. "media\\glow"
UI.RING = ns.MEDIA .. "media\\ring"
UI.DOTS = ns.MEDIA .. "media\\dots"
UI.MIC = ns.MEDIA .. "media\\mic"
UI.BAG = ns.MEDIA .. "media\\bag"
UI.TEETH = ns.MEDIA .. "media\\teeth"
UI.DASH = ns.MEDIA .. "media\\dash"
UI.LOGO = ns.MEDIA .. "media\\streambliss"
UI.ICONS = ns.MEDIA .. "media\\icons"
UI.CUT = ns.MEDIA .. "media\\cut"
UI.ICON_SLOTS = 16
UI.ICON_INDEX = {
  options = 1, earnings = 2, shop = 3, whispers = 4, ads = 5, log = 6, blocked = 7, supplies = 8, chat = 9, trade = 10, test = 11,
  tavern = 12, look = 13, deck = 14,
}
UI.UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
UI.RAID_MARK = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
UI.COIN_TEXTURES = {
  "Interface\\MoneyFrame\\UI-GoldIcon",
  "Interface\\MoneyFrame\\UI-SilverIcon",
  "Interface\\MoneyFrame\\UI-CopperIcon",
}
UI.ICON_CROP = { 0.08, 0.92, 0.08, 0.92 }
UI.WEBSITE = "streambliss.cloud"

local C = {
  ground = { 0, 0, 0 },
  panel = { 0.035, 0.04, 0.06 },
  edge = { 0.15, 0.16, 0.2 },
  surface = { 0.09, 0.1, 0.13 },
  raised = { 0.14, 0.15, 0.19 },
  card = { 0.06, 0.065, 0.09 },
  field = { 0.03, 0.035, 0.05 },
  line = { 0.1, 0.11, 0.14 },
  rim = { 0.17, 0.18, 0.22 },
  text = { 0.95, 0.95, 0.95 },
  soft = { 0.8, 0.8, 0.8 },
  dim = { 0.56, 0.56, 0.56 },
  faint = { 0.42, 0.42, 0.42 },
  accent = { 0.55, 0.77, 1 },
  gold = { 0.98, 0.79, 0.3 },
  bad = { 1, 0.54, 0.48 },
  good = { 0.43, 0.9, 0.6 },
  white = { 1, 1, 1 },
  tradeTag = { 1, 0.75, 0.63 },
}
UI.C = C

UI.NOTICE = {
  bad = { bg = { 0.15, 0.05, 0.06 }, text = { 1, 0.72, 0.67 } },
  good = { bg = { 0.05, 0.15, 0.09 }, text = C.good },
  warn = { bg = { 0.16, 0.12, 0.03 }, text = C.gold },
  accent = { bg = { 0.05, 0.1, 0.18 }, text = C.accent },
  info = { bg = C.surface, text = C.soft },
}

UI.TINTS = {
  orgrimmar = { 1, 0.47, 0.16 },
  undercity = { 0.6, 0.86, 0.3 },
  thunderbluff = { 0.3, 0.8, 0.95 },
  silvermoon = { 1, 0.35, 0.45 },
  stonard = { 0.85, 0.6, 0.3 },
  stormwind = { 0.35, 0.6, 1 },
  ironforge = { 1, 0.6, 0.25 },
  darnassus = { 0.75, 0.5, 1 },
  exodar = { 0.5, 0.7, 1 },
  theramore = { 0.4, 0.75, 0.9 },
}

UI.SHORT = {
  orgrimmar = "ORG", undercity = "UC", thunderbluff = "TB", silvermoon = "SMC", stonard = "STON",
  stormwind = "SW", ironforge = "IF", darnassus = "DARN", exodar = "EXO", theramore = "THERA",
  shattrath = "SHATT", dalaran = "DAL",
}

local CITY_COLORS = {
  { 0.88, 0.38, 0.16 },
  { 0.24, 0.56, 0.88 },
  { 0.33, 0.65, 0.28 },
  { 0.63, 0.48, 0.88 },
  { 0.81, 0.36, 0.54 },
  { 0.5, 0.5, 0.5 },
}

local CITY_SLOT = {
  orgrimmar = 1, ironforge = 1,
  thunderbluff = 2, stormwind = 2,
  undercity = 3, darnassus = 3,
  exodar = 4, silvermoon = 4,
  theramore = 5, stonard = 5,
  shattrath = 6, dalaran = 6,
}

local SUPPLY_COLOR = { 0.2, 0.72, 0.74 }

function UI.CityColor(key)
  if key == ns.Stats.SUPPLY then return SUPPLY_COLOR end
  return CITY_COLORS[CITY_SLOT[key] or #CITY_COLORS]
end

function UI.Lighten(color, amount)
  return {
    color[1] + (1 - color[1]) * amount,
    color[2] + (1 - color[2]) * amount,
    color[3] + (1 - color[3]) * amount,
  }
end

function UI.Shade(color, amount)
  return { color[1] * amount, color[2] * amount, color[3] * amount }
end

function UI.Paint(texture, color, alpha)
  texture:SetColorTexture(color[1], color[2], color[3], alpha or 1)
end

function UI.Tint(texture, color, alpha)
  texture:SetVertexColor(color[1], color[2], color[3], alpha or 1)
end

function UI.Color(text, color)
  text:SetTextColor(color[1], color[2], color[3])
end

function UI.Hex(color)
  local function byte(value) return math.floor(value * 255 + 0.5) end
  return string.format("|cff%02x%02x%02x", byte(color[1]), byte(color[2]), byte(color[3]))
end

function UI.Colored(text, color)
  return UI.Hex(color) .. text .. "|r"
end

local function upperAccent(tail)
  return "\195" .. string.char(string.byte(tail) - 32)
end

function UI.Upper(text)
  return (string.gsub(string.upper(text), "\195([\160-\182\184-\190])", upperAccent))
end
