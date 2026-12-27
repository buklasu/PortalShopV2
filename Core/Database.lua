local _, ns = ...

local Database = {}
ns.Database = Database

local SCHEMA = 2
local PROFILE_VERSION = 1
local KEEP_SALES_DAYS = 400
local DAY_SECONDS = 86400
local DEFAULT_MINIMAP_ANGLE = 200

local DEFAULTS = {
  profile = {
    price = 4000,
    tipsOnly = false,
    supplies = false,
    sellWater = true,
    sellFood = true,
    supplyPrice = 3000,
    supplyFill = true,
    inviteSupply = true,
    walkUp = true,
    steamDeck = false,
    acceptUnder = true,
    acceptStill = true,
    deckView = false,
    classicLook = true,
    gateMotion = true,
    teleports = true,
    tooltips = false,
    cursorRests = true,
    onTop = true,
    peekKey = true,
    tradeGuide = true,
    tradeSpot = false,
    friendSupply = false,
    guildAd = true,
    guildWatch = true,
    groupDiscount = 0,
    askBeforeInvite = true,
    acceptIsDeal = true,
    keepWater = 5,
    keepFood = 0,
    stockWater = 10,
    stockFood = 6,
    manaBar = true,
    warnTwoPortals = true,
    manaWheel = true,
    talkHideChat = true,
    talkAutoOpen = false,
    talkOpen = false,
    talkSide = "right",
    testMode = false,
    freeGuild = false,
    freeFriends = false,
    guildPolish = true,
    trace = true,
    adSupplies = true,
    adPickup = true,
    autoInvite = true,
    readChannels = true,
    watchSay = true,
    watchYell = true,
    inviteChat = true,
    autoOffer = true,
    holdWhileOpen = false,
    autoRaid = true,
    markSelf = false,
    markIcon = 1,
    autoKick = true,
    quiet = false,
    pickUp = false,
    pickupPrice = 10000,
    adTrade = true,
    adServices = true,
    adGeneral = false,
    adYell = false,
    autoAd = true,
    declineInvites = true,
    retryBusy = true,
    paidSound = true,
    receipt = true,
    floaters = true,
    network = true,
    ignoreWords = "",
    adEvery = 60,
    adText = "",
    runeWarn = 5,
    replyDelay = 0,
    runesFree = false,
    castKey = "",
    shown = true,
    scale = 1,
    adChannels = {},
    watchOff = {},
    whisperText = {},
    whisperOff = {},
    tavern = {
      offer = 2000,
      max = 5000,
      levelMin = 20,
      levelMax = 60,
      town = "all",
      text = {},
    },
    minimap = { hide = false, minimapPos = DEFAULT_MINIMAP_ANGLE },
  },
  global = {
    schema = SCHEMA,
    blocked = {},
    blockInfo = {},
    reports = {},
    mages = {},
    allowed = {},
    withdrawn = {},
    pulled = {},
    told = {},
    log = {},
    customers = {},
    stats = { total = 0, tips = 0, count = 0, days = {}, cities = {} },
  },
}

local function isFlat(saved)
  return type(saved) == "table" and saved.profiles == nil and saved.global == nil and next(saved) ~= nil
end

function Database.Migrate(saved)
  if not isFlat(saved) then return saved end
  local profile = {}
  for key in pairs(DEFAULTS.profile) do
    if saved[key] ~= nil then profile[key] = saved[key] end
  end
  profile.position = saved.position
  profile.thank = saved.thank
  profile.minimap = {
    hide = saved.minimapIcon == false,
    minimapPos = saved.minimapAngle or DEFAULT_MINIMAP_ANGLE,
  }
  return {
    profileKeys = {},
    profiles = { Default = profile },
    global = { schema = SCHEMA, blocked = saved.blocked, log = saved.log, stats = saved.stats },
  }
end

local function pruneSales(stats)
  local cutoff = Database.DayKey(time() - KEEP_SALES_DAYS * DAY_SECONDS)
  for key, day in pairs(stats.days) do
    if key < cutoff then day.sales, day.shifts = nil, nil end
  end
end

function Database.Upgrade(profile)
  if profile.thank == false then
    profile.whisperOff.thanks = true
    profile.whisperOff.open = true
  end
  profile.thank = nil
  profile.sync, profile.shareReports, profile.netBlock, profile.payFirst = nil, nil, nil, nil
  if (rawget(profile, "upgraded") or 0) < PROFILE_VERSION then
    local offers, invites = rawget(profile, "autoOffer"), rawget(profile, "inviteChat")
    if invites == false and offers == nil then profile.autoOffer = false end
    if offers == false and invites == nil then profile.inviteChat = false end
  end
  profile.upgraded = PROFILE_VERSION
end

function Database.Open()
  Database.fresh = PortalShopV2DB == nil
  PortalShopV2DB = Database.Migrate(PortalShopV2DB)
  local db = LibStub("AceDB-3.0"):New("PortalShopV2DB", DEFAULTS, true)
  db.global.schema = SCHEMA
  Database.Upgrade(db.profile)
  pruneSales(db.global.stats)
  ns.Regulars.Prune(db.global.customers, time() - KEEP_SALES_DAYS * DAY_SECONDS)
  return db
end

function Database.DayKey(stamp)
  return date("%Y-%m-%d", stamp)
end

local function newDay()
  return { gold = 0, count = 0, tips = 0, open = 0, sales = {} }
end

local EMPTY_DAY = setmetatable({}, {
  __index = newDay(),
  __newindex = function() error("read-only day") end,
})

function Database.Today(create)
  local days = ns.db.global.stats.days
  local key = Database.DayKey()
  local day = days[key]
  if day then return day end
  if not create then return EMPTY_DAY end
  day = newDay()
  days[key] = day
  return day
end

local KEPT_ON_RESET = { "position", "scale", "hubPosition", "shown", "minimap", "tavernPosition", "tavernScale" }

function Database.ResetSettings()
  local profile = ns.db.profile
  local kept = {}
  for _, key in ipairs(KEPT_ON_RESET) do kept[key] = rawget(profile, key) end
  ns.db:ResetProfile(true, true)
  for key, value in pairs(kept) do profile[key] = value end
end

function Database.ResetStats()
  ns.db.global.stats = { total = 0, tips = 0, count = 0, days = {}, cities = {} }
  ns.db.global.customers = {}
end

function Database.ClearBlocked()
  ns.db.global.blocked = {}
end
