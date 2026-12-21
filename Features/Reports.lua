local _, ns = ...

local Reports = ns.addon:NewModule("Reports", "AceTimer-3.0")
ns.Reports = Reports

Reports.MANUAL = "manual"
Reports.UNPAID = "unpaid"

local SHARE_DELAY = 300
local TICK = 30
local BATCH = 50

function Reports.On()
  return ns.db.profile.network ~= false
end

local function mine()
  return ns.db.global.blockInfo
end

local function withdrawn()
  return ns.db.global.withdrawn
end

local function tombstone(mageKey, mageName, key, at)
  local list = withdrawn()[key] or {}
  local old = list[mageKey]
  if old and old.at >= at then return end
  list[mageKey] = { at = at, got = time(), by = mageName }
  withdrawn()[key] = list
end

local function isWithdrawn(mageKey, key, at)
  local list = withdrawn()[key]
  local tomb = list and list[mageKey]
  return tomb ~= nil and tomb.at >= at
end

function Reports.Note(key, reason, city)
  reason = reason or Reports.MANUAL
  mine()[key] = {
    reason = reason, city = city, at = time(), since = GetTime(),
    share = reason == Reports.UNPAID,
  }
end

function Reports.InfoOf(key)
  return mine()[key]
end

local function withdraw(keys)
  for _, key in ipairs(keys) do tombstone(ns.playerKey, ns.playerName, key, time()) end
  for first = 1, #keys, BATCH do
    local part = {}
    for i = first, math.min(#keys, first + BATCH - 1) do part[#part + 1] = keys[i] end
    ns.Sync:WithdrawReports(part)
  end
end

function Reports.Forget(key)
  local info = mine()[key]
  if info and info.sent then withdraw({ key }) end
  mine()[key] = nil
end

function Reports.ForgetAll()
  local sent = {}
  for key, info in pairs(mine()) do
    if info.sent then sent[#sent + 1] = key end
  end
  if #sent > 0 then withdraw(sent) end
  wipe(mine())
end

function Reports.SetShared(key, on)
  if not mine()[key] then
    if not on then return end
    Reports.Note(key, Reports.MANUAL)
  end
  local info = mine()[key]
  if not on and info.sent then withdraw({ key }) end
  info.share, info.sent = on == true, nil
  ns.Changed()
end

local function wire(key, info)
  return {
    key = key, name = ns.db.global.blocked[key] or key, at = info.at, city = info.city,
    reason = info.reason == Reports.UNPAID and "unpaid" or "scam",
  }
end

local function due(info, now)
  if not info.share or info.sent then return false end
  if info.reason ~= Reports.UNPAID or not info.since or info.since > now then return true end
  return now - info.since >= SHARE_DELAY
end

function Reports:Tick()
  if not Reports.On() then return end
  local now, list, keys = GetTime(), {}, {}
  for key, info in pairs(mine()) do
    if due(info, now) and #list < BATCH then
      list[#list + 1] = wire(key, info)
      keys[#keys + 1] = key
    end
  end
  if #list == 0 or not ns.Sync:SendReports(list) then return end
  for _, key in ipairs(keys) do mine()[key].sent, mine()[key].sentAt = true, time() end
end

function Reports.Shared()
  local list, now = {}, time()
  for key, info in pairs(mine()) do
    if info.sent and now - info.at <= 30 * 86400 then list[#list + 1] = wire(key, info) end
  end
  table.sort(list, function(a, b) return a.at > b.at end)
  for i = #list, BATCH + 1, -1 do list[i] = nil end
  return list
end

local KEEP_SECONDS = 30 * 86400
local FUTURE_SLACK = 3600
local MAX_REPORTS = 1000
local PER_MAGE = 50
local RELAY_MAX = 300
local RELAY_PER_MAGE = 300
local SINCE_SLACK = 60
local UNTIL_FORMAT = "%b %d"
local KEY_MAX = 64
local WIRE = { unpaid = true, scam = true }

Reports.PER_MAGE = PER_MAGE
Reports.KEEP_SECONDS = KEEP_SECONDS
Reports.BLOCK = "block"
Reports.SUSPECT = "suspect"

local function others()
  return ns.db.global.reports
end

local function allowed()
  return ns.db.global.allowed
end

local function usable(mageKey, report)
  if ns.Trust.Banned(mageKey) then return false end
  return not report.via or not ns.Trust.Banned(report.via)
end

local function trusted(mageKey, report)
  if not ns.Trust.Trusted(mageKey) then return false end
  return not report.via or ns.Trust.Trusted(report.via)
end

local function valid(item, now)
  if type(item) ~= "table" or type(item.key) ~= "string" or type(item.name) ~= "string" then return false end
  if #item.key == 0 or #item.key > KEY_MAX or ns.Key(item.name) ~= item.key then return false end
  if string.find(item.name, "|", 1, true) then return false end
  if not WIRE[item.reason] or (item.city ~= nil and not ns.PortalByKey(item.city)) then return false end
  return type(item.at) == "number" and item.at <= now + FUTURE_SLACK and now - item.at <= KEEP_SECONDS
end

local function latest(entry)
  local newest
  for _, report in pairs(entry.by) do
    if not newest or report.at > newest.at then newest = report end
  end
  return newest
end

local function drop(key, mageKey)
  local entry = others()[key]
  if not entry or not entry.by[mageKey] then return false end
  entry.by[mageKey] = nil
  if not next(entry.by) then others()[key] = nil end
  return true
end

local function trim(belongs, cap)
  local found = {}
  for key, entry in pairs(others()) do
    for mageKey, report in pairs(entry.by) do
      if belongs(mageKey, report) then found[#found + 1] = { key = key, mage = mageKey, at = report.at } end
    end
  end
  if #found <= cap then return end
  table.sort(found, function(a, b) return a.at > b.at end)
  for i = cap + 1, #found do drop(found[i].key, found[i].mage) end
end

local function backed(entry)
  for mageKey, report in pairs(entry.by) do
    if trusted(mageKey, report) then return true end
  end
  return false
end

local function trimAll()
  local total = 0
  for _ in pairs(others()) do total = total + 1 end
  if total <= MAX_REPORTS then return end
  local list = {}
  for key, entry in pairs(others()) do
    list[#list + 1] = { key = key, at = latest(entry).at, backed = backed(entry) }
  end
  table.sort(list, function(a, b)
    if a.backed ~= b.backed then return a.backed end
    return a.at > b.at
  end)
  for i = MAX_REPORTS + 1, #list do others()[list[i].key] = nil end
end

function Reports:Prune()
  local now = time()
  for key, entry in pairs(others()) do
    for mage, report in pairs(entry.by) do
      if now - report.at > KEEP_SECONDS then entry.by[mage] = nil end
    end
    if not next(entry.by) then others()[key] = nil end
  end
  for key, at in pairs(allowed()) do
    if now - at > KEEP_SECONDS then allowed()[key] = nil end
  end
  for key, list in pairs(withdrawn()) do
    for mage, tomb in pairs(list) do
      if now - tomb.at > KEEP_SECONDS then list[mage] = nil end
    end
    if not next(list) then withdrawn()[key] = nil end
  end
  for key, upto in pairs(ns.db.global.pulled) do
    if now - upto > KEEP_SECONDS then ns.db.global.pulled[key] = nil end
  end
end

local function store(mageKey, mageName, item, via, viaName)
  local entry = others()[item.key] or { name = item.name, by = {} }
  local old = entry.by[mageKey]
  local report = { mage = mageName, at = item.at, reason = item.reason, city = item.city, via = via, viaName = viaName }
  local same = old and old.at == item.at and old.via == via
  report.got = same and old.got or time()
  entry.by[mageKey] = report
  others()[item.key] = entry
end

local function crossCheck(mageKey, list)
  local listed, oldest, count = {}, nil, 0
  for _, item in ipairs(list) do
    if type(item) == "table" and type(item.key) == "string" and type(item.at) == "number" then
      listed[item.key] = true
      count = count + 1
      if not oldest or item.at < oldest then oldest = item.at end
    end
  end
  if count == 0 then return 0 end
  local full, stale = #list >= BATCH, {}
  for key, entry in pairs(others()) do
    local report = entry.by[mageKey]
    if report and not listed[key] and (not full or report.at >= oldest) then stale[#stale + 1] = key end
  end
  for _, key in ipairs(stale) do drop(key, mageKey) end
  return #stale
end

function Reports:Receive(mageKey, mageName, list, complete)
  if type(list) ~= "table" then return 0 end
  local removed = complete and crossCheck(mageKey, list) or 0
  local now, added = time(), 0
  for i = 1, math.min(#list, PER_MAGE) do
    local item = list[i]
    if valid(item, now) and item.key ~= mageKey and item.key ~= ns.playerKey then
      store(mageKey, mageName, item)
      added = added + 1
    end
  end
  trim(function(mage, report) return mage == mageKey and not report.via end, PER_MAGE)
  trimAll()
  if added > 0 then ns.Group:EnforceReports() end
  if added > 0 or removed > 0 then ns.Changed() end
  return added
end

function Reports:Withdraw(mageKey, keys, mageName)
  if type(keys) ~= "table" then return end
  for i = 1, math.min(#keys, PER_MAGE) do
    local key = keys[i]
    if type(key) == "string" and #key <= KEY_MAX then
      if drop(key, mageKey) and mageName then tombstone(mageKey, mageName, key, time()) end
    end
  end
  ns.Changed()
end

local function originOf(item)
  local by = type(item) == "table" and item.by
  if type(by) ~= "string" or #by == 0 or #by > KEY_MAX or string.find(by, "|", 1, true) then return nil end
  return ns.Key(by), by
end

local function applyTombs(viaKey, tombs)
  local dropped = {}
  if type(tombs) ~= "table" then return dropped end
  local now = time()
  for i = 1, math.min(#tombs, RELAY_MAX) do
    local tomb = tombs[i]
    local origin, by = originOf(tomb)
    if origin and type(tomb.key) == "string" and type(tomb.at) == "number" and tomb.at <= now + FUTURE_SLACK then
      local entry = others()[tomb.key]
      local report = entry and entry.by[origin]
      local mayDrop = report ~= nil and (origin == viaKey or report.via ~= nil) and report.at <= tomb.at
      if mayDrop and drop(tomb.key, origin) then
        dropped[#dropped + 1] = { key = tomb.key, by = by, at = tomb.at }
        tombstone(origin, by, tomb.key, tomb.at)
      end
    end
  end
  return dropped
end

local function relayable(origin, item)
  if origin == ns.playerKey or item.key == origin or isWithdrawn(origin, item.key, item.at) then return false end
  local entry = others()[item.key]
  return not (entry and entry.by[origin])
end

local function fresh(mageKey, item)
  local entry = others()[item.key]
  local old = entry and entry.by[mageKey]
  return not old or old.at < item.at
end

function Reports:ReceiveRelay(viaKey, viaName, items, tombs)
  if type(items) ~= "table" then items = {} end
  local now, added, own, news = time(), 0, {}, {}
  for i = 1, math.min(#items, RELAY_MAX) do
    local item = items[i]
    local origin, by = originOf(item)
    if origin and valid(item, now) and item.key ~= ns.playerKey then
      if origin == viaKey then
        if fresh(origin, item) then news[#news + 1] = item end
        own[#own + 1] = item
      elseif relayable(origin, item) then
        store(origin, by, item, viaKey, viaName)
        news[#news + 1] = item
        added = added + 1
      end
    end
  end
  local dropped = applyTombs(viaKey, tombs)
  trim(function(_, report) return report.via == viaKey end, RELAY_PER_MAGE)
  if #own > 0 then added = added + self:Receive(viaKey, viaName, own) end
  trimAll()
  if added > 0 then ns.Group:EnforceReports() end
  if added > 0 or #dropped > 0 then ns.Changed() end
  return added, news, dropped
end

function Reports.Relay(since)
  since = (type(since) == "number" and since or 0) - SINCE_SLACK
  local now, found, tombs = time(), {}, {}
  for key, info in pairs(mine()) do
    local got = info.sentAt or info.at
    if info.sent and now - info.at <= KEEP_SECONDS and got >= since then
      local item = wire(key, info)
      item.by = ns.playerName
      found[#found + 1] = { item = item, got = got }
    end
  end
  for key, entry in pairs(others()) do
    for mageKey, report in pairs(entry.by) do
      local got = report.got or report.at
      if got >= since and now - report.at <= KEEP_SECONDS and usable(mageKey, report) then
        local item = { key = key, name = entry.name, at = report.at, reason = report.reason, city = report.city }
        item.by = report.mage
        found[#found + 1] = { item = item, got = got }
      end
    end
  end
  for key, list in pairs(withdrawn()) do
    for _, tomb in pairs(list) do
      if tomb.by and tomb.got >= since then
        tombs[#tombs + 1] = { item = { key = key, by = tomb.by, at = tomb.at }, got = tomb.got }
      end
    end
  end
  local upto = now
  local function oldestFirst(list)
    table.sort(list, function(a, b) return a.got < b.got end)
    local out = {}
    for i = 1, math.min(#list, RELAY_MAX) do out[i] = list[i].item end
    if #list > RELAY_MAX then upto = math.min(upto, list[RELAY_MAX].got) end
    return out
  end
  return oldestFirst(found), oldestFirst(tombs), upto
end

local function counted(key)
  local entry = key and Reports.On() and others()[key]
  if not entry then return {} end
  local since, now, list = allowed()[key], time(), {}
  for mageKey, report in pairs(entry.by) do
    local fresh = now - report.at <= KEEP_SECONDS and not (since and (report.got or report.at) <= since)
    if fresh and usable(mageKey, report) then list[#list + 1] = { report = report, mage = mageKey } end
  end
  return list
end

function Reports.Verdict(key)
  local list = counted(key)
  if #list == 0 then return nil end
  local distinct = 0
  for _, found in ipairs(list) do
    if trusted(found.mage, found.report) then
      if found.report.reason == Reports.UNPAID then return Reports.BLOCK end
      distinct = distinct + 1
    end
  end
  return distinct >= 2 and Reports.BLOCK or Reports.SUSPECT
end

function Reports.Until(at)
  return date(UNTIL_FORMAT, at + KEEP_SECONDS)
end

function Reports.Allow(key)
  for _, found in ipairs(counted(key)) do
    ns.Trust.Strike(found.mage, found.report.mage)
    if found.report.via then ns.Trust.Strike(found.report.via, found.report.viaName) end
  end
  allowed()[key] = time()
  ns.Changed()
end

function Reports.Disallow(key)
  allowed()[key] = nil
end

function Reports.Of(key)
  local list = {}
  for _, found in ipairs(counted(key)) do list[#list + 1] = found.report end
  table.sort(list, function(a, b) return a.at > b.at end)
  return list
end

function Reports.Count(key)
  return #counted(key)
end

function Reports.Listed()
  local list = {}
  for key, entry in pairs(others()) do
    local reports = not ns.db.global.blocked[key] and Reports.Of(key) or {}
    if #reports > 0 then
      list[#list + 1] = {
        key = key, name = entry.name, count = #reports, latest = reports[1], verdict = Reports.Verdict(key),
      }
    end
  end
  table.sort(list, function(a, b) return a.latest.at > b.latest.at end)
  return list
end

function Reports:OnEnable()
  self:Prune()
  self:ScheduleRepeatingTimer("Tick", TICK)
end
