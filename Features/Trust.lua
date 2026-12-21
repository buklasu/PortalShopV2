local _, ns = ...

local Trust = ns.addon:NewModule("Trust")
ns.Trust = Trust

local DAY_SECONDS = 86400
local TRUST_DAYS = 3
local STRIKES_OUT = 2
local STRIKE_SECONDS = 30 * DAY_SECONDS
local GUILD_SECONDS = 30 * DAY_SECONDS
local FORGET_SECONDS = 60 * DAY_SECONDS
local KEEP_DAYS = 10
local MAX_MAGES = 500
local CLASS_CACHE = 200
local AWAY_FIRST = 3600
local AWAY_MAX = DAY_SECONDS
local AWAY_STEPS = 5
local BOOK_SECONDS = 7 * DAY_SECONDS
local LABEL_MAX = 16
local MAGE = "MAGE"

Trust.TRUST_DAYS = TRUST_DAYS
Trust.STRIKES_OUT = STRIKES_OUT

local classes, cached = {}, 0

local function mages()
  return ns.db.global.mages
end

local function recent(stamp, window)
  return type(stamp) == "number" and time() - stamp <= window
end

local function record(key, name)
  local mage = mages()[key]
  if not mage then
    mage = { days = {}, strikes = {} }
    mages()[key] = mage
  end
  mage.name = name or mage.name
  mage.class = mage.class or classes[key]
  return mage
end

local function trimDays(days)
  local list = {}
  for day in pairs(days) do list[#list + 1] = day end
  if #list <= KEEP_DAYS then return end
  table.sort(list)
  for i = 1, #list - KEEP_DAYS do days[list[i]] = nil end
end

function Trust.SawShop(key, name)
  if key == ns.playerKey then return end
  local mage = record(key, name)
  mage.seen = time()
  mage.days[ns.Database.DayKey(time())] = true
  trimDays(mage.days)
end

function Trust.SawGuild(key, name)
  if key == ns.playerKey then return end
  local mage = record(key, name)
  mage.seen, mage.guild = time(), time()
end

function Trust.SawClass(key, class)
  if not key or not class then return end
  local mage = mages()[key]
  if mage then
    mage.class = class
    return
  end
  if not classes[key] then
    if cached >= CLASS_CACHE then
      wipe(classes)
      cached = 0
    end
    cached = cached + 1
  end
  classes[key] = class
end

local function label(value)
  return type(value) == "string" and #value > 0 and #value <= LABEL_MAX and value or nil
end

function Trust.Heard(key, name, faction, layer, network)
  if not key or key == ns.playerKey then return end
  local mage = record(key, name)
  mage.heard = time()
  mage.faction = label(faction) or mage.faction
  if label(layer) then mage.layer = layer end
  mage.off = network == false or nil
end

function Trust.Told(key, name, faction, layer, at)
  if not key or key == ns.playerKey or not label(faction) then return end
  local mage = mages()[key]
  if mage and type(mage.heard) == "number" and mage.heard >= at then return end
  mage = record(key, name)
  mage.heard, mage.faction = at, faction
  if label(layer) then mage.layer = layer end
end

function Trust.Faction(key)
  local mage = mages()[key]
  return mage and mage.faction
end

function Trust.Layer(key)
  local mage = mages()[key]
  return mage and mage.layer
end

function Trust.Book()
  return mages()
end

function Trust.Gone(key, name)
  if not key or key == ns.playerKey then return end
  local mage = record(key, name)
  local level = math.min(mage.awayLevel or 0, AWAY_STEPS)
  mage.away = time() + math.min(AWAY_FIRST * 2 ^ level, AWAY_MAX)
  mage.awayLevel = level + 1
end

function Trust.Away(key)
  local mage = mages()[key]
  return mage ~= nil and type(mage.away) == "number" and mage.away > time()
end

function Trust.Back(key)
  local mage = mages()[key]
  if mage then mage.away, mage.awayLevel = nil, nil end
end

function Trust.Strike(key, name)
  if not key or key == ns.playerKey then return end
  local strikes = record(key, name).strikes
  strikes[#strikes + 1] = time()
end

function Trust.Strikes(key)
  local mage = mages()[key]
  if not mage then return 0 end
  local count = 0
  for _, at in ipairs(mage.strikes) do
    if recent(at, STRIKE_SECONDS) then count = count + 1 end
  end
  return count
end

local function notMage(key)
  local mage = mages()[key]
  local class = mage and mage.class or classes[key]
  return class ~= nil and class ~= MAGE
end

function Trust.Banned(key)
  return notMage(key) or Trust.Strikes(key) >= STRIKES_OUT
end

function Trust.Days(key)
  local mage = mages()[key]
  local count = 0
  if mage then
    for _ in pairs(mage.days) do count = count + 1 end
  end
  return count
end

function Trust.InGuild(key)
  local mage = mages()[key]
  return mage ~= nil and recent(mage.guild, GUILD_SECONDS)
end

function Trust.Trusted(key)
  if Trust.Banned(key) then return false end
  return Trust.InGuild(key) or Trust.Days(key) >= TRUST_DAYS
end

function Trust.Name(key)
  local mage = mages()[key]
  return mage and mage.name or key
end

function Trust.Counts()
  local seen, trusted = 0, 0
  for key, mage in pairs(mages()) do
    if recent(mage.seen, STRIKE_SECONDS) then
      seen = seen + 1
      if Trust.Trusted(key) then trusted = trusted + 1 end
    end
  end
  return seen, trusted
end

function Trust.Prune()
  local list = {}
  for key, mage in pairs(mages()) do
    local kept = recent(mage.seen, FORGET_SECONDS) or recent(mage.heard, BOOK_SECONDS)
    if not kept and Trust.Strikes(key) == 0 then
      mages()[key] = nil
    else
      list[#list + 1] = { key = key, seen = math.max(mage.seen or 0, mage.heard or 0) }
    end
  end
  if #list <= MAX_MAGES then return end
  table.sort(list, function(a, b) return a.seen > b.seen end)
  for i = MAX_MAGES + 1, #list do mages()[list[i].key] = nil end
end

function Trust:OnEnable()
  Trust.Prune()
end
