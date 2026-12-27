local _, ns = ...

local L = ns.L
local Settings = ns.UI.Settings
local Kit = ns.UI.OptionsKit

local Options = ns.addon:NewModule("Options", "AceEvent-3.0")
ns.Options = Options

local SAVED = L["Changes save right away."]
local FOOT_PAD = 14
local RESET_WIDTH = 130
local SETUP_WIDTH = 110

local function shopFooter(holder)
  local reset = ns.UI.ShiftButton(holder, L["Reset settings"], RESET_WIDTH, ns.UI.C.bad,
    L["Shift-click Reset settings to set everything back to the start."], Settings.ResetSettings)
  reset:SetPoint("LEFT", FOOT_PAD, 0)
  ns.UI.Tooltip(reset, L["Reset settings"],
    L["Prices, switches, whispers, ads and your key go back to the start. Earnings, block list and log stay."],
    L["Shift-click to reset."])
  local setup = ns.UI.Button(holder, L["Run setup"], SETUP_WIDTH, 30, ns.UI.C.surface, ns.UI.C.text)
  setup:SetPoint("LEFT", reset, "RIGHT", 8, 0)
  setup:SetScript("OnClick", function() ns.Setup:Show() end)
  ns.UI.Tooltip(setup, L["Run setup"], L["Price, key, food and water, pickups and your mark, one step at a time."])
  return FOOT_PAD + RESET_WIDTH + 8 + SETUP_WIDTH + FOOT_PAD
end

-- Where you stand in this city, for whoever asks.
local function standCard(col)
  local text = col:Caption("", nil, Kit.COLUMN)
  Kit.OnRefresh(function()
    text:SetText(string.format(L["Told to anyone who asks where you are. For %s:"], ns.Portals:Where()))
  end)
  col:Take(24)
  Kit.Field(col.parent, col.x, col.y, Kit.COLUMN, ns.Help.Spot, ns.Help.SetSpot)
  col:Take(Kit.FIELD_HEIGHT + 6)
end

-- The coin sound sits on the Trades page and the runes share the Group card.
local function groupEntries()
  local list = {}
  for _, entry in ipairs(Settings.GROUP) do
    if entry.key ~= "paidSound" then list[#list + 1] = entry end
  end
  for _, entry in ipairs(Settings.RUNES) do list[#list + 1] = entry end
  return list
end

local function shopPage(page)
  local left = Kit.Column(page, Kit.LEFT, Kit.TOP)
  left:Card(L["Price and key"], Kit.Shop.Fields)
  left:Section(L["Customers"], Kit.Shop.Customers())
  left:Section(L["Mage network"], Settings.NETWORK)
  local right = Kit.Column(page, Kit.RIGHT, Kit.TOP)
  right:Section(L["Group"], groupEntries())
  right:Section(L["Guild & friends"], Settings.GUILD)
  right:Card(L["Where you stand"], standCard)
end

local function lookPage(page)
  local left = Kit.Column(page, Kit.LEFT, Kit.TOP)
  left:Section(L["Window"], Settings.WINDOW)
  local right = Kit.Column(page, Kit.RIGHT, Kit.TOP)
  right:Section(L["Mana"], Settings.MANA)
end

local function deckPage(page)
  local left = Kit.Column(page, Kit.LEFT, Kit.TOP)
  left:Section(L["Steam Deck"], Settings.DECK)
  local right = Kit.Column(page, Kit.RIGHT, Kit.TOP)
  right:Card(L["My words"], Kit.Words)
end

local function adsPage(page)
  local left = Kit.Column(page, Kit.LEFT, Kit.TOP)
  Kit.Ads.Section(left)
  local right = Kit.Column(page, Kit.RIGHT, Kit.TOP)
  Kit.Ads.Text(right)
end

local function editedCount()
  local count = 0
  for _, group in ipairs(Settings.MESSAGES) do
    for _, entry in ipairs(group) do
      if ns.Messages:IsCustom(entry.key) then count = count + 1 end
    end
  end
  return count > 0 and string.format(L["%d edited"], count) or ""
end

ns.Hub:AddPage({
  key = "shop", name = L["Shop"], subtitle = L["Your price, your portal key and who gets invited."],
  note = SAVED, build = shopPage, show = Kit.RefreshAll, footer = shopFooter,
})
ns.Hub:AddPage({
  key = "whispers", name = L["Whispers"], subtitle = L["What customers read from you. Turn one off or write your own."],
  note = L["Saved as you type."], build = Kit.Whispers.Build, show = Kit.RefreshAll, count = editedCount,
})
ns.Hub:AddPage({
  key = "ads", name = L["Ads"], subtitle = L["Your line in Trade and the channels it goes to."],
  note = SAVED, build = adsPage, show = Kit.RefreshAll,
})

ns.Hub:AddPage({
  key = "supplies", name = L["Food & water"],
  subtitle = L["Sell conjured food and water by the stack, right in the trade."],
  note = SAVED, build = Kit.Supplies.Build, show = Kit.RefreshAll,
})

ns.Hub:AddPage({
  key = "chat", name = L["Chat"], subtitle = L["Which chat is skipped, your conversations and their logs."],
  note = L["Saved as you type."], build = Kit.Chat.Build, show = Kit.RefreshAll,
})

ns.Hub:AddPage({
  key = "trade", name = L["Trades"], subtitle = L["Trade, Trade, Accept: faster and without looking for the buttons."],
  note = SAVED, build = Kit.Trade.Build, show = Kit.RefreshAll,
})
ns.Hub:AddPage({
  key = "tavern", name = "Inn Finder", subtitle = "Scroll of Liminal Passage: tips and ready messages.",
  note = SAVED, build = Kit.Tavern.Build, show = Kit.RefreshAll,
})

ns.Hub:AddPage({
  key = "look", name = L["Look"], subtitle = L["How Taxi Portal looks and what it shows."],
  note = SAVED, build = lookPage, show = Kit.RefreshAll,
})
ns.Hub:AddPage({
  key = "deck", name = L["Steam Deck"], subtitle = L["Playing with the pad: trades, the small view and the window."],
  note = SAVED, build = deckPage, show = Kit.RefreshAll,
})

function Options:Toggle()
  ns.Hub:Toggle("shop")
end

function Options:OnChannelsChanged()
  if not ns.Hub:IsShown() then return end
  Kit.ChannelsChanged()
end

function Options:OnSettingsChanged()
  if not ns.Hub:IsShown() then return end
  Kit.RefreshAll()
end

function Options:OnEnable()
  self:RegisterMessage(ns.SETTINGS_CHANGED, "OnSettingsChanged")
  self:RegisterEvent("CHANNEL_UI_UPDATE", "OnChannelsChanged")
  self:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE", "OnChannelsChanged")
end
