local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Settings = UI.Settings
local Kit = UI.OptionsKit

local Shop = {}
Kit.Shop = Shop

local COLUMN = Kit.COLUMN
local FIELDS_PER_ROW = 3
local WATCH_LEFT = Kit.RIGHT - (Kit.PAD - Kit.EDGE)

local profile = Kit.Profile

local function markPicker(button)
  local icon = CreateFrame("Button", "PortalShopV2MarkPicker", button)
  icon:SetSize(22, 22)
  icon:SetPoint("RIGHT", button.holder, "LEFT", -10, 0)
  icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local art = icon:CreateTexture(nil, "ARTWORK")
  art:SetAllPoints()
  local function show()
    art:SetTexture(UI.RAID_MARK .. profile().markIcon)
    art:SetAlpha(profile().markSelf and 1 or 0.4)
  end
  icon:SetScript("OnClick", function(_, mouse)
    Settings.SetMark(profile().markIcon + (mouse == "RightButton" and -1 or 1))
    Settings.Changed()
  end)
  UI.Tooltip(icon, function() return Settings.MarkName() end,
    L["Click for the next icon, right-click for the one before."])
  Kit.OnRefresh(show)
end

Kit.EXTRAS.markSelf = markPicker

local function watchRow(col)
  col:Picker({
    frame = "PortalShopV2Watch", row = "PortalShopV2WatchRow", text = L["Watch in"], title = L["Watched chat"],
    hint = L["Click to pick where requests are read."],
    note = L["Requests are read only where the switch is on. Your pick is kept by name, so it holds in every city."],
    items = function() return ns.Inbox:Sources() end,
    turn = function(entry, on) ns.Inbox:SetWatched(entry.source, entry.channel, on) end,
    summary = Settings.WatchSummary,
    place = function(picker, button)
      picker:SetPoint("TOPLEFT", button:GetParent():GetParent(), "TOPLEFT", WATCH_LEFT, -Kit.TOP)
    end,
  })
end

function Shop.Customers()
  local entries = {}
  for _, entry in ipairs(Settings.CUSTOMERS) do
    entries[#entries + 1] = entry
    if entry.key == "readChannels" then entries[#entries + 1] = { build = watchRow } end
  end
  return entries
end

function Shop.Fields(col)
  local third = math.floor((COLUMN - 16) / FIELDS_PER_ROW)
  local fields = {
    { L["Price"], function() return ns.Money.Text(profile().price) end, Settings.SetPrice, C.gold },
    { L["Portal key"], function() return profile().castKey end, Settings.SetKey, key = true },
    { L["Warn at runes"], function() return tostring(profile().runeWarn) end, Settings.SetRuneWarn },
    { L["Reply delay (s)"], function() return tostring(profile().replyDelay) end, Settings.SetReplyDelay },
    { L["Pickup price"], function() return ns.Money.Text(profile().pickupPrice) end, Settings.SetPickupPrice, C.gold },
  }
  local row = 18 + Kit.FIELD_HEIGHT + 10
  for i, spec in ipairs(fields) do
    local slot = (i - 1) % FIELDS_PER_ROW
    if i > 1 and slot == 0 then col:Take(row) end
    local x = col.x + (third + 8) * slot
    local caption = UI.Label(col.parent, 13, C.dim)
    caption:SetPoint("TOPLEFT", x, -col.y)
    caption:SetText(spec[1])
    local build = spec.key and Kit.KeyField or Kit.Field
    build(col.parent, x, col.y + 18, third, spec[2], spec[3], spec[4])
  end
  col:Take(row)
end
