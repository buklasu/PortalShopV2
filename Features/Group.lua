local _, ns = ...

local L = ns.L
local Group = ns.addon:NewModule("Group", "AceEvent-3.0", "AceTimer-3.0")
ns.Group = Group

local Customers = ns.Customers

local TICK_EVERY = 2
local INVITE_GAP = 20
local MANUAL_GAP = 3
local PARTY_SIZE = 5
local RAID_SIZE = 40
local MARK_SETTLE = 3
local NOTICE_SECONDS = 12
local BUSY_WAIT_TTL = 300
local PORTAL_TTL = 75
local STILL_HERE = 6
local TELL_GAP = 86400

local invitedAt = {}
local pendingKicks = {}
local markedAt = -1000

local function reply(customer, template, window)
  ns.Messages:Reply(customer, template, window)
end

local function queueKick(customer)
  pendingKicks[#pendingKicks + 1] = customer.name
end

local function openInvites(except)
  local count = 0
  for _, customer in ipairs(Customers:All()) do
    if customer ~= except and customer.status == "invited" and not customer.demo then count = count + 1 end
  end
  return count
end

local function groupState(customer)
  local grouped = IsInGroup()
  if grouped and not ns.IsLeader() then return "follower" end
  local size = (grouped and GetNumGroupMembers() or 1) + openInvites(customer)
  if IsInRaid() then return size < RAID_SIZE and "open" or "full" end
  return size < PARTY_SIZE and "open" or "partyFull"
end

local function holdInvite(customer)
  local status = customer.status
  if status == "queued" then return end
  local why = ns.Pickup:OnTrip() and L["held: you are on a pickup"] or L["held: a portal is open"]
  ns.Log.Add("invite", customer.name, "", why)
  Customers:SetStatus(customer, "queued")
end

local function noRoom(customer, state)
  Customers:SetStatus(customer, "queued")
  if state == "follower" then
    ns.Notify(L["You are not the group leader, so nobody can be invited."], "bad")
  elseif state == "partyFull" and ns.db.profile.autoRaid then
    if IsInGroup() then ns.MakeRaid() end
  elseif state == "partyFull" then
    ns.Notify(L["Group is full. Make room or turn on raids in Options."], "warn")
  else
    ns.Notify(L["Raid is full. Make room to invite more."], "warn")
  end
end

function Group:MustPayFirst(customer)
  if customer.unit or customer.demo then return false end
  return ns.Reports.Count(customer.key) > 0 and not Customers:HasPaid(customer)
end

function Group:AskPayFirst(customer)
  Customers:SetStatus(customer, "payfirst")
  reply(customer, "payFirst", 30)
  local count = ns.Reports.Count(customer.key)
  local text = count == 1 and L["%s was reported by another mage. They pay before the invite."]
    or L["%s was reported by %d mages. They pay before the invite."]
  ns.Notify(string.format(text, customer.name, count), "warn", NOTICE_SECONDS)
end

function Group:Invite(customer, manual)
  if not ns.Session:IsOpen() then return false end
  if not manual and self:MustPayFirst(customer) then
    if customer.status ~= "payfirst" then self:AskPayFirst(customer) end
    return false
  end
  if not manual and Customers:Held(customer) then
    holdInvite(customer)
    return false
  end
  local state = groupState(customer)
  if state ~= "open" then
    noRoom(customer, state)
    return false
  end
  local now = GetTime()
  local gap = manual and MANUAL_GAP or INVITE_GAP
  if invitedAt[customer.key] and now - invitedAt[customer.key] < gap then return false end
  invitedAt[customer.key] = now
  Customers:SetStatus(customer, "invited")
  ns.Invite(customer.name)
  if ns.Chat.WatchInvite then pcall(ns.Chat.WatchInvite, customer) end
  return true
end

-- They left the other group or ask again: the next invite goes out at once.
function Group.Forget(key)
  invitedAt[key] = nil
end

function Group:NeedsMark()
  local profile = ns.db.profile
  if not ns.Session:IsOpen() or not profile.markSelf or ns.Demo:Active() or not IsInGroup() then return false end
  if GetTime() - markedAt < MARK_SETTLE then return false end
  if not ns.CanMark() then return false end
  local current, readable = ns.RaidMark("player")
  return readable and current ~= profile.markIcon
end

function Group:MarkSent()
  markedAt = GetTime()
  self:ScheduleTimer(ns.Changed, MARK_SETTLE)
end

-- A tip is thanked for only once the city is set: someone buying food or
-- water, or not done choosing, hears nothing about a portal tip.
function Group:ThankTip(customer)
  if ns.TipsOnly() or not customer.dest or customer.tipThanked then return false end
  if Customers:Tip(customer) <= 0 then return false end
  customer.tipThanked = true
  reply(customer, "tipNote", 60)
  return true
end

local function justPaid(customer)
  return customer.paidAt ~= nil and GetTime() - customer.paidAt < 3
end

function Group:Thank(customer)
  if Customers:Spare(customer) > 0 then
    reply(customer, "paidPlaces", 60)
    if customer.status == "paid" and ns.Portals:IsOpen(customer.dest) then Customers:SetStatus(customer, "ported") end
    return ns.Changed()
  end
  if customer.saidThanks then
    -- The thanks for the food and water named the portal too.
    customer.saidThanks = nil
    if customer.status == "paid" and ns.Portals:IsOpen(customer.dest) then Customers:SetStatus(customer, "ported") end
    return ns.Changed()
  end
  -- Their portal stands and they were told so a moment ago: "yours opens in a
  -- moment" or "please wait" after that would send them the wrong way.
  if customer.status == "ported" and justPaid(customer) and ns.Portals:IsOpen(customer.dest) then
    self:ThankTip(customer)
    return ns.Changed()
  end
  local tip = not ns.TipsOnly() and customer.dest and not customer.tipThanked and Customers:Tip(customer) > 0
  if customer.status == "paid" and ns.Portals:IsOpen(customer.dest) then
    Customers:SetStatus(customer, "ported")
    reply(customer, ns.Help.Others(customer) and "openTwo" or "thanksOpen", 60)
    if tip then self:ThankTip(customer) end
  elseif tip then
    customer.tipThanked = true
    reply(customer, "thanksTip", 60)
  else
    reply(customer, ns.Help.Others(customer) and "waitPortal" or "thanks", 60)
  end
  ns.Changed()
end

-- Another mage was first, or they are in a group: told once, then off the list
-- until they write. Nobody is invited over and over.
function Group:Busy(customer)
  Customers:SetStatus(customer, "busy")
  customer.busySince = customer.busySince or GetTime()
  invitedAt[customer.key] = nil
  if ns.Counter.Plain(customer.key) then
    ns.Counter.Busy(customer.name)
  else
    if ns.Chat.RememberBusy then pcall(ns.Chat.RememberBusy, customer) end
    reply(customer, "busyAsk", BUSY_WAIT_TTL)
  end
  if customer.paid > 0 then return end
  ns.Shelf.Keep(customer)
  local order = ns.Supplies:Find(customer.key)
  if order then order.hidden = true end
  Customers:Drop(customer)
end

function Group:Engage(customer)
  if customer.unit then return end
  if not ns.Session:IsOpen() then
    ns.Notify(L["Shop is closed. Open it to whisper and invite."], "warn")
    return
  end
  if not ns.Portals:CanPort() then
    ns.Notify(L["No Rune of Portals left."], "bad")
    return
  end
  reply(customer, customer.dest and "quote" or "ask", 30)
  self:Invite(customer, true)
  ns.Changed()
end

function Group:Block(name, reason, city, later, byAddon)
  ns.Log.Add("group", name, "", byAddon and L["blocked by the addon"] or L["blocked by you"])
  local key = ns.Key(name)
  if not ns.db.global.blocked[key] then ns.Messages:Farewell(name) end
  ns.db.global.blocked[key] = name
  ns.Messages:Hush(key)
  ns.Reports.Note(key, reason, city)
  if ns.Test.On() then
    -- A test block stays here and is lifted when the test ends.
    local info = ns.Reports.InfoOf(key)
    if info then info.share = false end
    ns.Test.NoteBlock(key)
  end
  ns.Reports.Disallow(key)
  local customer = Customers:Find(key)
  if customer then
    if customer.unit then queueKick(customer) end
    Customers:Drop(customer)
    if not later then self:FlushKicks(true) end
  end
  local order = ns.Supplies:Find(key)
  if order then ns.Supplies:Drop(order) end
  ns.Changed()
end

function Group:Unblock(name)
  local key = ns.Key(name)
  if ns.db.global.blocked[key] or not self:BlockedByNetwork(key) then
    ns.db.global.blocked[key] = nil
    ns.Reports.Forget(key)
    return
  end
  ns.Reports.Allow(key)
end

function Group:BlockedByNetwork(key)
  if ns.db.global.blocked[key] then return false end
  return ns.Reports.Verdict(key) == ns.Reports.BLOCK
end

function Group:IsBlocked(key)
  return ns.db.global.blocked[key] ~= nil or self:BlockedByNetwork(key)
end

local function newestCatch(key)
  local reports = ns.Reports.Of(key)
  for _, report in ipairs(reports) do
    if report.reason == ns.Reports.UNPAID then return report, reports[1] end
  end
  return reports[1], reports[1]
end

local function blockedNote(name, key)
  local note = { name = name, key = key, paid = 0 }
  if ns.db.global.blocked[key] then
    local info = ns.Reports.InfoOf(key)
    if not info or info.reason ~= ns.Reports.UNPAID then return nil end
    note.dest = info.city
    return note, "caught"
  end
  if not Group:BlockedByNetwork(key) then return nil end
  local catch, newest = newestCatch(key)
  note.mage, note.untilText = catch.mage, ns.Reports.Until(newest.at)
  return note, "reported"
end

function Group:TellBlocked(name, key)
  if not ns.Session:IsOpen() then return end
  local told = ns.db.global.told
  if told[key] and time() - told[key] < TELL_GAP then return end
  local note, template = blockedNote(name, key)
  if not note or not ns.Messages:IsOn(template) then return end
  told[key] = time()
  reply(note, template, TELL_GAP)
end

function Group:Redeem(name, amount)
  local key = ns.Key(name)
  local info = ns.db.global.blocked[key] and ns.Reports.InfoOf(key)
  if not info or info.reason ~= ns.Reports.UNPAID then return false end
  ns.Session:Earn(amount)
  local price = ns.db.profile.price
  if amount < price then
    ns.Log.Add("trade", name, "", string.format(L["paid %s of the %s they owe, still blocked"],
      ns.Money.Text(amount), ns.Money.Text(price)))
    return true
  end
  self:Unblock(name)
  ns.Log.Add("trade", name, "", string.format(L["paid %s they owed, unblocked"], ns.Money.Text(amount)))
  ns.Notify(string.format(L["%s paid what they owed and is no longer blocked."], name), "good")
  reply({ name = name, key = key, paid = amount }, "cleared", 60)
  return true
end

function Group:EnforceReports()
  local dropped = false
  local queue = Customers:All()
  for i = #queue, 1, -1 do
    local customer = queue[i]
    if not customer.demo and customer.paid == 0 and self:BlockedByNetwork(customer.key) then
      if customer.unit then queueKick(customer) end
      Customers:Drop(customer, L["reported by other mages, removed"])
      dropped = true
    end
  end
  local orders = ns.Supplies:All()
  for i = #orders, 1, -1 do
    if self:BlockedByNetwork(orders[i].key) then
      ns.Supplies:Drop(orders[i])
      dropped = true
    end
  end
  if dropped then ns.Changed() end
end

local function roster()
  local present = {}
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.UnitFullName(unit)
    if name then present[ns.Key(name)] = unit end
  end
  return present
end

function Group:Has(key)
  return roster()[key] ~= nil
end

function Group:FlushKicks(forced)
  if #pendingKicks == 0 or not (ns.Session:IsOpen() or forced) then return end
  local waiting = pendingKicks
  pendingKicks = {}
  if not ns.IsLeader() then return end
  local present = roster()
  for _, name in ipairs(waiting) do
    -- Friends and guild stay as long as they like.
    if present[ns.Key(name)] and (forced or not ns.Free.Pal(ns.Key(name))) then ns.Uninvite(name) end
  end
end

function Group:QueueKick(name)
  pendingKicks[#pendingKicks + 1] = name
end

function Group:PendingKicks()
  return #pendingKicks
end

-- Where a customer whose portal is open really is: "there" (arrived), "here"
-- (never went) or nil (the game does not say).
local function whereabouts(customer)
  if not customer.unit then return nil end
  local _, name = ns.CityOf(customer.unit)
  local city = name and ns.CityKey(name)
  if city and city == customer.dest then return "there" end
  if ns.CanSee(customer.unit) or city and city == ns.Portals:Here() then return "here" end
  return nil
end

local function complete(customer, kick)
  if whereabouts(customer) == "there" then ns.Help.Settled(customer.key) else ns.Help.Owe(customer) end
  ns.Session:RecordSale(customer)
  if kick and customer.unit and ns.db.profile.autoKick then queueKick(customer) end
  ns.Shelf.Forget(customer.key)
  ns.Free.Used(customer.key)
  Customers:Drop(customer, L["done"])
end

-- Paid, never said which city, and went through an open portal anyway. Where
-- they are now tells the city. Out of your group: the portal that was open.
local function wentAnyway(customer)
  if customer.dest or customer.demo or customer.pickup or ns.TipsOnly() then return false end
  if customer.paid <= 0 or not Customers:HasPaid(customer) then return false end
  local city, sure
  if customer.unit then
    if ns.CanSee(customer.unit) then return false end
    local _, name = ns.CityOf(customer.unit)
    city = name and ns.CityKey(name)
    for _, portal in ipairs(ns.PORTALS) do
      if name and not city and portal.around == name then city = portal.key end
    end
    if not city or city == ns.Portals:Here() then return false end
    sure = true
  else
    city = ns.Portals:LastOpen()
    if not city then return false end
  end
  customer.dest = city
  ns.Log.Add("group", customer.name, "", string.format(L["never named a city, took the portal to %s"], ns.PortalByKey(city).name))
  complete(customer, customer.unit ~= nil)
  ns.Help.OweGuess(customer, sure)
  return true
end

local function sameCity(unit, mine, theirs, zone)
  if ns.CanSee(unit) then return true end
  local here = ns.PortalByKey(ns.Portals:Here())
  if not here then return false end
  return mine == theirs or (here.around ~= nil and here.around == zone)
end

local function comeOver(customer)
  reply(customer, "comeHere", 60)
  ns.Log.Add("group", customer.name, "", L["out of sight in your zone, asked to come to you"])
  local text = string.format(L["%s is elsewhere in your zone and was asked to come to you."], customer.name)
  ns.Notify(text, "info", NOTICE_SECONDS)
end

local function hereAfterAll(customer)
  customer.pickup, customer.zone, customer.origin = nil, nil, nil
  ns.Log.Add("group", customer.name, "", L["in your city after all, no pickup"])
  if customer.dest == nil or customer.dest ~= ns.Portals:Here() then return end
  customer.dest, customer.asked = nil, true
  reply(customer, "unknown", 30)
end

local function pickUp(customer, told, placed)
  if told and not placed and not ns.Pickup:Ready(customer.origin) then return false end
  if not told and not ns.db.profile.pickUp then return false end
  customer.pickup = true
  if not told or not placed then reply(customer, "pickup", 60) end
  local text = string.format(L["%s is in %s. Pick them up first."], customer.name, customer.zone)
  ns.Notify(text, "info", NOTICE_SECONDS)
  return true
end

-- Told they are in another city: a moment later the same request is no news.
local FAR_FOR = 90
local farAt = {}

function Group.Far(key)
  return farAt[key] ~= nil and GetTime() - farAt[key] < FAR_FOR
end

local function wrongCity(customer)
  if customer.zoneChecked or not customer.unit or customer.paid > 0 or ns.Pickup:OnTrip() then return false end
  local mine = ns.CityOf("player")
  local theirs, name = ns.CityOf(customer.unit)
  if not mine or not theirs then return false end
  customer.zoneChecked = true
  local told = customer.pickup
  if sameCity(customer.unit, mine, theirs, name) then
    if told then hereAfterAll(customer) end
    return false
  end
  if mine == theirs and not told then
    comeOver(customer)
    return false
  end
  local placed = customer.zone ~= nil
  customer.zone = customer.zone or name or L["another zone"]
  if ns.Free.Pal(customer.key) then
    reply(customer, "palAway", 600)
    return false
  end
  if not placed then customer.origin = ns.CityKey(name) end
  if pickUp(customer, told, placed) then return false end
  reply(customer, "wrongCity", 60)
  farAt[customer.key] = GetTime()
  ns.Help.NotBackYet(customer)
  if ns.db.profile.autoKick then queueKick(customer) end
  if ns.db.global.blocked[customer.key] then
    Customers:Drop(customer)
    return true
  end
  ns.Notify(string.format(L["%s is in %s, not in your city."], customer.name, customer.zone), "warn", NOTICE_SECONDS)
  Customers:Drop(customer, L["in another zone, removed"])
  return true
end

-- Paid, and the portal to their city already stands: it is theirs too. No new
-- one is asked of you, and they are counted when they go.
local function useOpen(customer)
  if customer.status ~= "paid" or not customer.unit or not customer.dest or customer.pickup then return false end
  if not ns.Portals:IsOpen(customer.dest) or not Customers:HasPaid(customer) then return false end
  Customers:SetStatus(customer, "ported")
  -- The thanks for food and water with it said already that it is open.
  if customer.saidThanks then return true end
  reply(customer, ns.Help.Others(customer) and "openTwo" or justPaid(customer) and "thanksOpen" or "open", 60)
  return true
end

-- Paid and gone from the group while the portal to their city stood: they took it.
local function tookOpen(customer)
  if customer.status ~= "paid" or not customer.dest or customer.pickup or customer.demo then return false end
  if not ns.Portals:IsOpen(customer.dest) or not Customers:HasPaid(customer) then return false end
  complete(customer, false)
  return true
end

local function settle(customer, present)
  local status = customer.status
  customer.unit = present[customer.key]
  if customer.unit then
    customer.busySince = nil
    local waiting = not ns.Flow.Is(status, "grouped")
    if wrongCity(customer) then return end
    local paid = Customers:HasPaid(customer)
    if waiting or (status == "joined" and paid) then
      Customers:SetStatus(customer, paid and "paid" or "joined")
      if waiting and not paid then ns.Counter.CameIn(customer) end
      useOpen(customer)
    end
  elseif status == "ported" then
    complete(customer, false)
  elseif (status == "joined" or status == "paid") and (tookOpen(customer) or wentAnyway(customer)) then
    return
  elseif status == "joined" or status == "paid" then
    -- Bought food or water and never named a city: nothing is owed.
    if customer.paid <= 0 and not customer.dest and ns.Supplies.PaidFor(customer.key) then
      ns.Log.Add("group", customer.name, "", L["done"])
      Customers:Drop(customer)
      return
    end
    local unpaid = customer.paid <= 0 and not ns.TipsOnly()
    Customers:SetStatus(customer, unpaid and "unpaid" or "left")
    if not unpaid and Customers:HasPaid(customer) then ns.Help.Owe(customer) end
    if unpaid then ns.Regulars:Left(customer) end
  end
end

function Group:UpdateRoster()
  if ns.Demo:Active() then return end
  local present = roster()
  if ns.Session:IsOpen() then
    for key in pairs(present) do ns.Shelf.Joined(key) end
  end
  local queue = Customers:All()
  for i = #queue, 1, -1 do settle(queue[i], present) end
  ns.Changed()
end

local function pumpQueue()
  if not ns.Session:IsOpen() then return end
  for _, customer in ipairs(Customers:All()) do
    if customer.status == "queued" and not Group:Invite(customer) and customer.status == "queued" then return end
  end
end

local function age(customer, now)
  local status, since = customer.status, now - customer.since
  if ns.Flow.Is(status, "quiet") and customer.paid <= 0 and not customer.unit then
    if customer.offerWaits or not ns.Shelf.Gone(customer, now) then return false end
    ns.Shelf.Keep(customer)
    Customers:Drop(customer, L["no answer, dropped"])
    return true
  end
  if status == "busy" then
    -- Paid already: that one keeps getting your invite.
    Group:Invite(customer)
  elseif status == "paid" and customer.unit and (useOpen(customer) or wentAnyway(customer)) then
    return true
  elseif ns.Flow.Expires(status) and since > ns.Flow.Expires(status) then
    Customers:Drop(customer, L["no answer, dropped"])
    return true
  elseif status == "ported" then
    local place = whereabouts(customer)
    if place ~= "here" then
      customer.stillHere = nil
      if place == "there" or since > PORTAL_TTL or customer.unit and ns.IsGone(customer.unit) then
        complete(customer, true)
        return true
      end
    elseif not ns.Portals:IsOpen(customer.dest) then
      -- The portal is gone and they are not: theirs is still to come. A moment
      -- first, because the game is slow to say that someone travelled.
      customer.stillHere = customer.stillHere or now
      if now - customer.stillHere >= STILL_HERE then
        customer.stillHere = nil
        Customers:SetStatus(customer, "paid")
        reply(customer, "portalAgain", 30)
        ns.Log.Add("group", customer.name, "", L["still here after the portal closed, gets a new one"])
        return true
      end
    end
  elseif status == "joined" then
    if wrongCity(customer) then return true end
    if not customer.unit or not Customers:HasPaid(customer) then return false end
    Customers:SetStatus(customer, "paid")
    return true
  end
  return false
end

function Group:Tick()
  local queue = Customers:All()
  if #queue == 0 or ns.Demo:Active() then return end
  local now = GetTime()
  for i = #queue, 1, -1 do
    if age(queue[i], now) then ns.Changed() end
  end
  ns.Leads:SendWaiting()
  pumpQueue()
end

function Group:OnPortalOpened(_, key)
  for _, customer in ipairs(Customers:All()) do
    local paid = customer.status == "paid" or (customer.status == "joined" and Customers:HasPaid(customer))
    if paid and customer.dest == key then
      Customers:SetStatus(customer, "ported")
      reply(customer, ns.Help.Others(customer) and "openTwo" or "open", 60)
    end
  end
end

function Group:OnOpenChanged(_, open)
  if not open then pendingKicks = {} end
end

-- A raid of five or fewer, invites on the way counted, goes back to a party.
local PARTY_SETTLE = 3
local partyCheck

-- Someone is still to come in: a party now would only be made a raid again.
local function awaited()
  for _, customer in ipairs(Customers:All()) do
    local status = customer.status
    if not customer.demo and status == "queued" then return true end
  end
  return false
end

function Group:BackToParty()
  partyCheck = nil
  if not ns.db.profile.autoRaid or not IsInRaid() or not ns.IsLeader() or InCombatLockdown() then return end
  if awaited() then
    partyCheck = self:ScheduleTimer("BackToParty", PARTY_SETTLE)
    return
  end
  -- Never while an invite is out: it would land in a group that changed under it.
  if openInvites() > 0 or GetNumGroupMembers() > PARTY_SIZE then return end
  ns.MakeParty()
end

function Group:GROUP_ROSTER_UPDATE()
  self:UpdateRoster()
  pumpQueue()
  if IsInRaid() and not partyCheck then partyCheck = self:ScheduleTimer("BackToParty", PARTY_SETTLE) end
end

function Group:OnEnable()
  local told = ns.db.global.told
  for key, at in pairs(told) do
    if time() - at >= TELL_GAP then told[key] = nil end
  end
  self:RegisterEvent("GROUP_ROSTER_UPDATE")
  self:RegisterEvent("RAID_TARGET_UPDATE", ns.Changed)
  self:RegisterMessage(ns.PORTAL_OPENED, "OnPortalOpened")
  self:RegisterMessage(ns.OPEN_CHANGED, "OnOpenChanged")
  self:RegisterMessage(ns.INPUT, function() self:FlushKicks() end)
  self:ScheduleRepeatingTimer("Tick", TICK_EVERY)
end
