local _, ns = ...

local L = ns.L
local Settings = ns.UI.Settings

local BlizzardOptions = ns.addon:NewModule("BlizzardOptions", "AceEvent-3.0")
ns.BlizzardOptions = BlizzardOptions

local AceConfig = LibStub("AceConfig-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")
local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")

local AD_EVERY_STEP = 30
local WHISPER_LINES = 4

local applying = false

local function profile()
  return ns.db.profile
end

local function fromHere(action, ...)
  applying = true
  local ok, problem = pcall(action, ...)
  applying = false
  if not ok then geterrorhandler()(problem) end
end

local function changed()
  fromHere(Settings.Changed)
end

local function switches(entries, args, first)
  for i, entry in ipairs(entries) do
    args[entry.key] = {
      type = "toggle",
      name = entry.text,
      desc = entry.hint,
      width = "full",
      order = first + i,
      get = function() return Settings.IsOn(entry) end,
      set = function(_, on) fromHere(Settings.Turn, entry, on) end,
    }
  end
  return args
end

local function section(name, order, args)
  return { type = "group", inline = true, name = name, order = order, args = args }
end

local function validPrice(_, text)
  local copper = ns.Money.Parse(text)
  if copper and copper > 0 then return true end
  return L["Write the price like 40 or 1g 20s."]
end

local function basics(args)
  args.price = {
    type = "input", order = 1, name = L["Price"], desc = L["In silver, like 40, or 1g 20s."],
    get = function() return ns.Money.Text(profile().price) end,
    set = function(_, text) Settings.SetPrice(text) changed() end,
    validate = validPrice,
  }
  args.castKey = {
    type = "keybinding", order = 2, name = L["Portal key"],
    get = function() return profile().castKey end,
    set = function(_, key) Settings.SetKey(key) changed() end,
  }
  args.runeWarn = {
    type = "range", order = 3, name = L["Warn at runes"], min = 0, max = Settings.RUNE_WARN_MAX,
    softMax = Settings.RUNE_WARN_SOFT_MAX, step = 1,
    get = function() return profile().runeWarn end,
    set = function(_, value) Settings.SetRuneWarn(value) changed() end,
  }
  args.replyDelay = {
    type = "range", order = 4, name = L["Reply delay (s)"],
    desc = L["Seconds before each whisper goes out. Instant answers can look like a bot."],
    min = 0, max = Settings.REPLY_DELAY_MAX, step = 1,
    get = function() return profile().replyDelay end,
    set = function(_, value) Settings.SetReplyDelay(value) changed() end,
  }
  args.pickupPrice = {
    type = "input", order = 5, name = L["Pickup price"],
    desc = L["What someone in another city pays when you pick them up. Needs Pick up people from other cities."],
    get = function() return ns.Money.Text(profile().pickupPrice) end,
    set = function(_, text) Settings.SetPickupPrice(text) changed() end,
    validate = validPrice,
  }
  return args
end

local function group()
  local args = switches(Settings.GROUP, {}, 0)
  args.markIcon = {
    type = "select", order = #Settings.GROUP + 1, name = L["Raid icon"],
    values = function()
      local names = {}
      for i in ipairs(Settings.MARK_NAMES) do names[i] = Settings.MarkName(i) end
      return names
    end,
    get = function() return profile().markIcon end,
    set = function(_, index) Settings.SetMark(index) changed() end,
    disabled = function() return not profile().markSelf end,
  }
  return section(L["Group"], 20, args)
end

local function channelNames()
  local names = {}
  for _, channel in ipairs(ns.Ads:Channels()) do names[channel.name] = channel.label end
  return names
end

local function customers()
  local args = switches(Settings.CUSTOMERS, {}, 0)
  switches(Settings.GUILD, args, 100)
  args.watch = {
    type = "multiselect", order = args.readChannels.order + 0.5, name = L["Watch in"], width = "full",
    desc = L["Requests are read only where the switch is on. Your pick is kept by name, so it holds in every city."],
    values = function()
      local names = {}
      for index, entry in ipairs(ns.Inbox:Sources()) do names[index] = entry.label end
      return names
    end,
    get = function(_, index)
      local entry = ns.Inbox:Sources()[index]
      return entry ~= nil and entry.on
    end,
    set = function(_, index, on)
      local entry = ns.Inbox:Sources()[index]
      if entry then ns.Inbox:SetWatched(entry.source, entry.channel, on) end
      changed()
    end,
  }
  return section(L["Customers"], 10, args)
end

local function ads()
  local args = {
    channels = {
      type = "multiselect", order = 1, name = L["Post in"], width = "full",
      desc = L["Your channels right now. Your pick is kept by name, so it holds in every city."],
      values = channelNames,
      get = function(_, name) return ns.Ads:ChannelOn(name) end,
      set = function(_, name, on) ns.Ads:SetChannel(name, on) changed() end,
    },
  }
  switches(Settings.ADS, args, 1)
  local after = #Settings.ADS + 2
  args.adEvery = {
    type = "range", order = after, name = L["Seconds between ads"], width = "full",
    min = ns.Ads.GAP_MIN, max = Settings.AD_EVERY_MAX, softMax = Settings.AD_EVERY_SOFT_MAX, step = 1,
    bigStep = AD_EVERY_STEP,
    get = function() return profile().adEvery end,
    set = function(_, value) Settings.SetAdEvery(value) changed() end,
  }
  args.adText = {
    type = "input", order = after + 1, name = L["Your own ad line"], width = "full",
    desc =
      L["Leave empty for the built-in lines. {cities}, {price}, {where}, {supplies} and {supplyPrice} are filled in."],
    get = function() return profile().adText end,
    set = function(_, text) Settings.SetAdText(text) changed() end,
  }
  args.preview = {
    type = "description", order = after + 2, fontSize = "medium",
    name = function() return L["Next ad"] .. ": " .. Settings.AdPreview() end,
  }
  return { type = "group", name = L["Ads"], order = 30, args = args }
end

local function data()
  return section(L["Data"], 50, {
    reset = {
      type = "execute", order = 1, name = L["Reset earnings"],
      confirm = true, confirmText = L["Clear all earnings? This cannot be undone."],
      func = Settings.ResetEarnings,
    },
    unblock = {
      type = "execute", order = 2, name = L["Clear block list"],
      confirm = true, confirmText = L["Unblock everyone?"],
      func = Settings.ClearBlocked,
    },
  })
end

local function whisperArgs(key, hint)
  local needed = ns.Messages:Needed(key)
  return {
    hint = { type = "description", order = 1, fontSize = "medium", name = hint },
    on = {
      type = "toggle", order = 2, width = "full",
      name = needed and L["Send this whisper, customers rely on it"] or L["Send this whisper"],
      get = function() return ns.Messages:IsOn(key) end,
      set = function(_, on) fromHere(Settings.TurnMessage, key, on) end,
    },
    text = {
      type = "input", order = 4, width = "full", multiline = WHISPER_LINES,
      name = L["Text"], desc = L["One wording per line. A random one is sent."],
      get = function() return ns.Messages:Text(key) end,
      set = function(_, text) Settings.SetMessage(key, text) changed() end,
    },
    fills = { type = "description", order = 5, name = function() return Settings.MessageFills(key) end },
    preview = {
      type = "description", order = 6, fontSize = "medium",
      name = function() return L["They get"] .. "\n" .. Settings.MessagePreview(key) end,
    },
    reset = {
      type = "execute", order = 7, name = L["Use the built-in text"],
      disabled = function() return not ns.Messages:IsCustom(key) end,
      func = function() fromHere(Settings.ResetMessage, key) end,
    },
  }
end

local function whispers()
  local args, order = {}, 0
  for _, kind in ipairs(Settings.MESSAGES) do
    for _, entry in ipairs(kind) do
      order = order + 1
      args[entry.key] = { type = "group", order = order, name = entry.text, args = whisperArgs(entry.key, entry.hint) }
    end
  end
  return { type = "group", name = L["Whispers"], order = 20, childGroups = "tree", args = args }
end

local function shop()
  return {
    type = "group", name = L["Shop"], order = 10,
    args = basics({
      customers = customers(),
      group = group(),
      runes = section(L["Runes"], 25, switches(Settings.RUNES, {}, 0)),
      window = section(L["Window"], 40, switches(Settings.TALK, switches(Settings.WINDOW, {}, 0), #Settings.WINDOW)),
      network = section(L["Mage network"], 45, switches(Settings.NETWORK, {}, 0)),
      data = data(),
    }),
  }
end

local function supplies()
  local args = {
    supplyPrice = {
      type = "input", order = 1, name = L["Price per stack of 20"], desc = L["In silver, like 30, or 1g."],
      get = function() return ns.Money.Text(profile().supplyPrice) end,
      set = function(_, text) Settings.SetSupplyPrice(text) changed() end,
      validate = validPrice,
    },
  }
  switches(Settings.SUPPLIES, args, 1)
  return { type = "group", name = L["Food & water"], order = 40, args = args }
end

local function chat()
  return {
    type = "group", name = L["Chat"], order = 50,
    args = {
      ignoreWords = {
        type = "input", order = 1, width = "full", multiline = WHISPER_LINES,
        name = L["Ignore chat with these words"],
        desc = L["One word or phrase per line. Chat with one of them is skipped and shows in the log."],
        get = function() return profile().ignoreWords end,
        set = function(_, text) Settings.SetIgnoreWords(text) changed() end,
      },
      builtIn = {
        type = "description", order = 2, fontSize = "medium",
        name = L["Lockpick, lockbox and enchant requests are always skipped, so are trainers, boats and zeppelins."],
      },
    },
  }
end

local function options()
  return {
    type = "group",
    name = ns.NAME,
    childGroups = "tab",
    args = { shop = shop(), whispers = whispers(), ads = ads(), supplies = supplies(), chat = chat() },
  }
end

function BlizzardOptions:Refresh()
  if not applying then AceConfigRegistry:NotifyChange(ns.NAME) end
end

function BlizzardOptions:OnEnable()
  AceConfig:RegisterOptionsTable(ns.NAME, options())
  AceConfigDialog:AddToBlizOptions(ns.NAME, ns.NAME)
  self:RegisterMessage(ns.SETTINGS_CHANGED, "Refresh")
  self:RegisterEvent("CHANNEL_UI_UPDATE", "Refresh")
end
