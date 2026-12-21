local _, ns = ...

local L = ns.L
local Freeload = ns.addon:NewModule("Freeload", "AceEvent-3.0", "AceTimer-3.0")
ns.Freeload = Freeload

local WATCH_SECONDS = 90
local LEAVE_SECONDS = 60
local CHECK_EVERY = 0.25
local PORTAL_REACH = 15
local NOTICE_SECONDS = 60

local watched = {}
local ticker

local function inCity(unit, portal)
  local _, name = ns.CityOf(unit)
  return name ~= nil and string.lower(name) == string.lower(portal.name)
end

local function catch(watch)
  local customer, portal = watch.customer, watch.portal
  ns.Log.Add("portal", customer.name, portal.name, L["took the portal without paying"])
  ns.Group:Block(customer.name, ns.Reports.UNPAID, portal.key, true)
  ns.addon:SendMessage(ns.CAUGHT, customer, portal, ns.Customers:Price(customer))
  local text = L["%s took your portal to %s without paying. Blocked. Click here to undo."]
  ns.Notify(string.format(text, customer.name, portal.name), "bad", NOTICE_SECONDS, function()
    ns.Group:Unblock(customer.name)
    ns.Notify(string.format(L["%s is no longer blocked."], customer.name), "info")
  end)
end

local function standsAtPortal(watch, unit)
  local spot, here = watch.spot, ns.Position(unit)
  if not spot or not here then return ns.IsClose(unit) end
  if spot.map ~= here.map then return false end
  local dx, dy = spot.x - here.x, spot.y - here.y
  return dx * dx + dy * dy <= PORTAL_REACH * PORTAL_REACH
end

local function track(watch, now)
  local unit = watch.customer.unit
  if not ns.IsOnline(unit) then
    watch.atPortal, watch.jumped = false, false
    watch.offline = true
  elseif ns.CanSee(unit) then
    watch.seenNear = true
    watch.atPortal = standsAtPortal(watch, unit) and not ns.IsCasting(unit)
    if watch.atPortal then watch.wasAtPortal = true end
  elseif ns.IsGone(unit) then
    watch.sawFar = true
    if watch.atPortal then
      watch.jumped = true
      watch.ends = math.max(watch.ends, now + LEAVE_SECONDS)
    end
    watch.atPortal = false
  end
end

local function settled(watch, now)
  local customer = watch.customer
  if ns.Customers:HasPaid(customer) then return true end
  if not customer.unit then
    -- Left the group while a portal was open, unpaid. Through the portal and
    -- out at once leaves no time to see them jump; and this client can keep
    -- who is visible from addons. Only someone seen far away the whole time,
    -- or offline, is let go.
    local farAway = watch.sawFar and not watch.seenNear
    if watch.jumped or watch.wasAtPortal or (not farAway and not watch.offline) then catch(watch) end
    return true
  end
  if now > watch.ends or ns.Customers:Find(customer.key) ~= customer then return true end
  if inCity(customer.unit, watch.portal) then
    catch(watch)
    return true
  end
  track(watch, now)
  return false
end

function Freeload:Stop()
  if ticker then self:CancelTimer(ticker) end
  ticker = nil
end

function Freeload:Check()
  local now = GetTime()
  for key, watch in pairs(watched) do
    if settled(watch, now) then watched[key] = nil end
  end
  if not next(watched) then self:Stop() end
end

local function watchable(customer, portal)
  if not customer.unit or customer.demo or ns.Customers:HasPaid(customer) then return false end
  return not inCity(customer.unit, portal)
end

local function sold(portal)
  for _, customer in ipairs(ns.Customers:All()) do
    if customer.unit and customer.dest == portal.key and ns.Customers:HasPaid(customer) then return true end
  end
  return false
end

function Freeload:OnPortalOpened(_, key)
  local portal = ns.PortalByKey(key)
  if not portal or ns.Demo:Active() or ns.TipsOnly() or not sold(portal) then return end
  local ends = GetTime() + WATCH_SECONDS
  local spot = ns.Position("player")
  for _, customer in ipairs(ns.Customers:All()) do
    local old = watched[customer.key]
    if watchable(customer, portal) and not (old and old.jumped) then
      watched[customer.key] = { customer = customer, portal = portal, ends = ends, spot = spot }
    end
  end
  if next(watched) and not ticker then ticker = self:ScheduleRepeatingTimer("Check", CHECK_EVERY) end
end

-- Someone who joins while a portal is already open is watched too: invited,
-- in, through the portal and out again takes a few seconds.
function Freeload:WatchJoiners()
  if ns.Demo:Active() or ns.TipsOnly() then return end
  local open = ns.Portals:OpenKeys()
  if #open == 0 then return end
  local now, spot = GetTime(), ns.Position("player")
  for _, customer in ipairs(ns.Customers:All()) do
    if not watched[customer.key] and customer.unit and not customer.demo and not ns.Customers:HasPaid(customer) then
      local key = ns.Portals:IsOpen(customer.dest) and customer.dest or open[1]
      local portal = ns.PortalByKey(key)
      if portal and not inCity(customer.unit, portal) then
        watched[customer.key] = { customer = customer, portal = portal, ends = now + WATCH_SECONDS, spot = spot }
      end
    end
  end
  if next(watched) and not ticker then ticker = self:ScheduleRepeatingTimer("Check", CHECK_EVERY) end
end

function Freeload:GROUP_ROSTER_UPDATE()
  self:ScheduleTimer("WatchJoiners", 0.2)
end

function Freeload:OnEnable()
  self:RegisterMessage(ns.PORTAL_OPENED, "OnPortalOpened")
  self:RegisterEvent("GROUP_ROSTER_UPDATE")
end
