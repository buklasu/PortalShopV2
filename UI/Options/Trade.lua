local _, ns = ...

local L = ns.L
local UI = ns.UI
local Kit = UI.OptionsKit

local TradePage = {}
Kit.Trade = TradePage

local SWITCHES = {
  {
    key = "tradeGuide", text = L["Show me where to click"],
    hint = L["Trade glows until you have clicked it twice, then Accept glows."],
  },
  {
    key = "tradeSpot", text = L["Trade in one spot (mouse)"],
    hint = L["The trade window comes to the place where Accept will be. Keep the mouse there and click three times. Not used in Steam Deck Mode."],
  },
}

local STEPS = {
  L["1. Click Trade. The game counts down three seconds."],
  L["2. Click Trade again. The countdown is gone."],
  L["3. Click Accept. They accept too, and it is done."],
  L["If they change the offer, it starts over from step 1."],
  L["Every click is yours. No addon can click for you."],
}

local function steps(col)
  for _, text in ipairs(STEPS) do
    col:Caption(text, nil, Kit.COLUMN)
    col:Take(36)
  end
end

SWITCHES[#SWITCHES + 1] = {
  key = "warnTwoPortals", text = L["Warn the group about two portals"],
  hint = L["Two of your portals open at once: one line in party or raid chat with both names. Edit it under Whispers > Problems."],
}

for _, entry in ipairs(UI.Settings.GROUP) do
  if entry.key == "paidSound" then SWITCHES[#SWITCHES + 1] = entry end
end

function TradePage.Build(page)
  local left = Kit.Column(page, Kit.LEFT, Kit.TOP)
  left:Section(L["Trade window"], SWITCHES)
  left:Section(L["Steam Deck"], UI.Settings.DECK)
  local right = Kit.Column(page, Kit.RIGHT, Kit.TOP)
  right:Card(L["How a trade goes"], steps)
  right:Card(L["Where you stand"], function(col)
    local text = col:Caption("", nil, Kit.COLUMN)
    Kit.OnRefresh(function()
      text:SetText(string.format(L["Told to anyone who asks where you are. For %s:"], ns.Portals:Where()))
    end)
    col:Take(24)
    Kit.Field(col.parent, col.x, col.y, Kit.COLUMN, ns.Help.Spot, ns.Help.SetSpot)
    col:Take(Kit.FIELD_HEIGHT + 6)
  end)
end
