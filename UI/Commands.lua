local _, ns = ...

local L = ns.L
local Settings = ns.UI.Settings

local Commands = ns.addon:NewModule("Commands", "AceConsole-3.0")
ns.Commands = Commands

local HELP = {
  L["/pshop2 - show or hide the window"],
  L["/pshop2 open, /pshop2 close - start or stop answering requests"],
  L["/pshop2 price 40 - price in silver (also 1g 20s)"],
  L["/pshop2 key F5, /pshop2 key none - key for the portal button"],
  L["/pshop2 block Name, /pshop2 unblock Name"],
  L["/pshop2 sorry, sorry Name, sorry skip - apologies for a mistaken block"],
  L["/pshop2 earnings - what you made each day"],
  L["/pshop2 stats - earnings in chat"],
  L["/pshop2 minimap - show or hide the minimap button"],
  L["/pshop2 log - what was done with each message, ready to copy"],
  L["/pshop2 reset - every setting back to the start, earnings stay"],
  L["/pshop2 setup - the first steps again: price, key, food and water, pickups"],
  L["/pshop2 receipt - the receipt of your last shift"],
  L["/pshop2 new - what is new in this version"],
  L["/pshop2 keep 5, /pshop2 keep food 2 - pieces you keep for yourself, never sold"],
  L["/pshop2 talk - show or hide the Conversations panel"],
  L["/pshop2 test, test on, test off, test add Name, test remove Name - tester mode"],
}

local function printHelp()
  for _, line in ipairs(HELP) do ns.Print(line) end
end

local function printStats()
  local stats, day = ns.db.global.stats, ns.Database.Today()
  local coins = ns.Money.Text
  ns.Print(string.format(L["Today %s from %d portals."], coins(day.gold), day.count))
  ns.Print(string.format(L["All time %s from %d portals, %s of it tips."], coins(stats.total), stats.count,
    coins(stats.tips)))
  local printed = {}
  for _, portal in ipairs(ns.PORTALS) do
    local count = stats.cities[portal.key]
    if count and not printed[portal.key] then
      printed[portal.key] = true
      ns.Print(portal.name .. ": " .. count)
    end
  end
end

local function setPrice(text)
  local price = ns.Money.Text(ns.db.profile.price)
  if not Settings.SetPrice(text) then
    ns.Print(string.format(L["Price is %s. Set it with /pshop2 price 40"], price))
    return
  end
  Settings.Changed()
  ns.Print(string.format(L["Price is now %s."], ns.Money.Text(ns.db.profile.price)))
end

local function setKey(text)
  Settings.SetKey(text)
  Settings.Changed()
  local key = ns.db.profile.castKey
  ns.Print(key == "" and L["Portal key removed."] or string.format(L["Portal key is %s."], key))
end

local function block(name)
  if name == "" then return printHelp() end
  ns.Group:Block(name)
  ns.Print(string.format(L["%s is blocked."], name))
end

local function unblock(name)
  if name == "" then return printHelp() end
  if ns.Freeload.Pardon(name) then ns.Print(string.format(L["%s is no longer blocked."], name)) end
end

local function keep(rest)
  local profile = ns.db.profile
  local kind, count = string.match(string.lower(rest), "^(%a*)%s*(%d*)$")
  if kind == "" and count == "" then
    ns.Print(string.format(L["You keep %d water and %d food for yourself."], profile.keepWater or 0, profile.keepFood or 0))
    return
  end
  count = tonumber(count)
  if not count then return printHelp() end
  if kind == "food" then profile.keepFood = count else profile.keepWater = count end
  ns.Print(string.format(L["You keep %d water and %d food for yourself."], profile.keepWater or 0, profile.keepFood or 0))
  ns.Changed()
end

local function reset(rest)
  if string.lower(rest) ~= "yes" then
    ns.Print(L["This sets prices, switches, whispers, ads and your key back to the start. Type /pshop2 reset yes"])
    return
  end
  Settings.ResetSettings()
end

local COMMANDS = {
  [""] = function() ns.MainWindow:Toggle() end,
  small = function()
    ns.db.profile.deckView = not ns.db.profile.deckView
    ReloadUI()
  end,
  open = function() ns.Session:SetOpen(true) end,
  close = function() ns.Session:SetOpen(false) end,
  pause = function() ns.Rescue:Toggle() end,
  price = setPrice,
  key = setKey,
  block = block,
  unblock = unblock,
  sorry = function(rest) ns.Freeload.Letter(rest) end,
  stats = printStats,
  earnings = function() ns.Earnings:Toggle() end,
  minimap = function() ns.Broker:ToggleIcon() end,
  log = function() ns.LogWindow:Show() end,
  reset = reset,
  setup = function() ns.Setup:Show() end,
  receipt = function() ns.Receipt:ShowLatest() end,
  new = function() ns.WhatsNew:Show() end,
  demo = function() ns.Demo:Toggle() end,
  keep = keep,
  talk = function() ns.TalkPanel:Toggle() end,
  inn = function() ns.TavernPanel:Toggle() end,
  deck = function() ns.SteamDeck.Report() end,
  test = function(rest)
    local word, name = string.match(rest, "^(%S*)%s*(.-)$")
    word = string.lower(word or "")
    if word == "on" or word == "off" then ns.Test.SetOn(word == "on")
    elseif word == "add" and name ~= "" then ns.Test.Set(name, true) ns.Print(string.format(L["%s is a tester."], name))
    elseif word == "remove" and name ~= "" then ns.Test.Set(name, false) ns.Print(string.format(L["%s is no longer a tester."], name))
    else ns.TestPanel:Toggle() end
  end,
}

function Commands:Run(input)
  local command, rest = string.match(input or "", "^%s*(%S*)%s*(.-)%s*$")
  local run = COMMANDS[string.lower(command or "")] or printHelp
  run(rest or "")
end

function Commands:OnEnable()
  self:RegisterChatCommand("pshop2", "Run")
  self:RegisterChatCommand("portalshop2", "Run")
  self:RegisterChatCommand("inn", function() ns.TavernPanel:Toggle() end)
  self:RegisterChatCommand("karczma", function() ns.TavernPanel:Toggle() end)
end
