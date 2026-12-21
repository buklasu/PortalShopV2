local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Settings = UI.Settings
local Kit = UI.OptionsKit

local Ads = {}
Kit.Ads = Ads

local COLUMN = Kit.COLUMN
local PREVIEW_HEIGHT = 74

local profile = Kit.Profile

local function channelRow(col)
  col:Picker({
    frame = "PortalShopV2Channels", row = "PortalShopV2ChannelRow", text = L["Post in"], title = L["Ad channels"],
    hint = L["Click to pick each channel the ad goes to."],
    note = L["Your channels right now. Your pick is kept by name, so it holds in every city."],
    items = function() return ns.Ads:Channels() end,
    turn = function(channel, on) ns.Ads:SetChannel(channel.name, on) end,
    summary = Settings.ChannelSummary,
  })
end

local function gapRow(col)
  local label = UI.Label(col.parent, 14, C.text)
  label:SetPoint("TOPLEFT", col.x, -(col.y + 8))
  label:SetText(L["Seconds between ads"])
  Kit.Field(col.parent, col.x + COLUMN - 64, col.y + 1, 64, function() return tostring(profile().adEvery) end,
    Settings.SetAdEvery)
  col:Take(Kit.FIELD_HEIGHT + 4)
end

local ENTRIES = { { build = channelRow } }
for _, entry in ipairs(Settings.ADS) do ENTRIES[#ENTRIES + 1] = entry end
ENTRIES[#ENTRIES + 1] = { build = gapRow }

function Ads.Section(col)
  col:Section(L["Ads"], ENTRIES)
end

local function adLine(col)
  local parent = col.parent
  Kit.Field(parent, col.x, col:Take(Kit.FIELD_HEIGHT + 6), COLUMN, function() return profile().adText end,
    Settings.SetAdText)
  col:Caption(
    L["Leave empty for the built-in lines. {cities}, {price}, {where}, {supplies} and {supplyPrice} are filled in."],
    nil, COLUMN)
  col:Take(40)
  local box = CreateFrame("Frame", nil, parent)
  box:SetSize(COLUMN, PREVIEW_HEIGHT)
  box:SetPoint("TOPLEFT", col.x, -col:Take(PREVIEW_HEIGHT + 4))
  UI.Box(box):SetColor(C.surface)
  local title = UI.Label(box, 13, C.dim)
  title:SetPoint("TOPLEFT", 12, -10)
  title:SetText(L["Next ad"])
  local preview = UI.Wrapped(UI.Label(box, 14, C.text), COLUMN - 24)
  preview:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  Kit.OnRefresh(function() preview:SetText(Settings.AdPreview()) end)
end

function Ads.Text(col)
  col:Card(L["Your own ad line"], adLine)
end
