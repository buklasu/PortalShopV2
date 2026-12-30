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

-- Bought food or water and took a portal as if it came with it: told once,
-- kindly, that they are separate. The next time it counts as usual.
local function boughtSupplies(key)
  return ns.Supplies:Find(key) ~= nil or ns.Supplies.LastKind(key) ~= nil
end

local function toldBefore(key)
  local told = ns.db.global.waterNoted
  return told ~= nil and told[key] ~= nil
end

local function tellSeparate(watch)
  local customer, portal = watch.customer, watch.portal
  ns.db.global.waterNoted = ns.db.global.waterNoted or {}
  ns.db.global.waterNoted[customer.key] = time()
  ns.Log.Add("portal", customer.name, portal.name, L["took the portal after buying food or water, told they are separate"])
  ns.Ask.Line(customer.name, "waterPortal", { fullPrice = ns.Money.Text(ns.db.profile.price) })
  ns.Notify(string.format(L["%s took your portal to %s after buying food or water. Not blocked. Tell them it is separate? See Conversations."],
    customer.name, portal.name), "warn", NOTICE_SECONDS)
end

local function catch(watch)
  local customer, portal = watch.customer, watch.portal
  -- Paid earlier and never seen arriving: this was the portal they are owed.
  if ns.Help.Owed(customer.key) then
    ns.Help.Settled(customer.key)
    ns.Log.Add("portal", customer.name, portal.name, L["took the portal they had paid for"])
    return
  end
  -- Only someone who really paid for their food or water is let off once.
  -- An unpaid order and a free portal: blocked like anyone else.
  if ns.Supplies.PaidFor(customer.key) and not toldBefore(customer.key) then return tellSeparate(watch) end
  if customer.meantToPay then
    ns.Log.Add("portal", customer.name, portal.name, L["took the portal, their gold was in a trade that was cancelled"])
    local note = L["%s took your portal to %s, but the trade with their gold was cancelled. Not blocked. Click here to block."]
    ns.Notify(string.format(note, customer.name, portal.name), "warn", NOTICE_SECONDS, function()
      ns.Group:Block(customer.name, ns.Reports.UNPAID, portal.key, true)
    end)
    return
  end
  local payer = customer.with or ns.Counter.IsFriend(customer, portal.key)
  if payer then
    ns.Log.Add("portal", customer.name, portal.name, string.format(L["took the portal, %s paid for more people"], payer))
    ns.Notify(string.format(L["%s took your portal to %s. %s paid for more people, so not blocked. Click here to block."],
      customer.name, portal.name, payer), "warn", NOTICE_SECONDS, function()
      ns.Group:Block(customer.name, ns.Reports.UNPAID, portal.key, true)
    end)
    return
  end
  ns.Log.Add("portal", customer.name, portal.name, L["took the portal without paying"])
  ns.Group:Block(customer.name, ns.Reports.UNPAID, portal.key, true, true)
  ns.addon:SendMessage(ns.CAUGHT, customer, portal, ns.Customers:Price(customer))
  local text = L["%s took your portal to %s without paying. Blocked. Click here to undo."]
  ns.Notify(string.format(text, customer.name, portal.name), "bad", NOTICE_SECONDS, function()
    if Freeload.Pardon(customer.name) then
      ns.Notify(string.format(L["%s is no longer blocked."], customer.name), "info")
    end
  end)
end

-- Left without paying and nobody saw them take the portal: they changed their mind.
local function unproven(watch)
  ns.Log.Add("portal", watch.customer.name, watch.portal.name, L["left without paying, not seen taking the portal"])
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

local function unitOf(key)
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.UnitFullName(unit)
    if name and ns.Key(name) == key then return unit end
  end
  return nil
end

local function settled(watch, now)
  local customer = watch.customer
  if watch.supply then
    if ns.Customers:Find(customer.key) then return true end
    customer.unit = unitOf(customer.key)
  elseif ns.Customers:HasPaid(customer) then
    return true
  end
  if not customer.unit then
    -- Out of the group. That alone proves nothing: only someone seen vanishing
    -- at the portal is blocked. A portal customer who left unpaid is reported
    -- to you, and you decide.
    if watch.jumped then
      catch(watch)
    elseif customer.dest and customer.dest ~= watch.portal.key then
      -- They wanted another city: this portal was of no use to them.
      return true
    elseif not watch.supply and not watch.offline and (watch.seenNear or not watch.sawFar) then
      unproven(watch)
    end
    return true
  end
  if now > watch.ends or (not watch.supply and ns.Customers:Find(customer.key) ~= customer) then return true end
  if inCity(customer.unit, watch.portal) then
    -- Seen somewhere else first, so they came through the portal. Someone who
    -- was in that city all along (their place shows a moment after joining) did not.
    if watch.elsewhere or watch.seenNear then catch(watch) end
    return true
  end
  local _, place = ns.CityOf(customer.unit)
  if place then watch.elsewhere = true end
  track(watch, now)
  return false
end

function Freeload:Stop()
  if ticker then self:CancelTimer(ticker) end
  ticker = nil
end

-- You went through a portal yourself, or your screen is loading: everyone
-- seems to vanish at once then, and that proves nothing about anyone.
local function youLeft()
  local here, city = ns.Position("player"), ns.CityOf("player")
  for _, watch in pairs(watched) do
    if watch.spot and (not here or here.map ~= watch.spot.map) then return true end
    if watch.home and watch.home ~= city then return true end
  end
  return false
end

function Freeload:Check()
  local now = GetTime()
  if youLeft() then
    watched = {}
    return self:Stop()
  end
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

local function watchBuyers(portal, ends, spot)
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.UnitFullName(unit)
    local key = name and ns.Key(name)
    if key and not watched[key] and not ns.Customers:Find(key) and boughtSupplies(key) and not inCity(unit, portal) then
      watched[key] = { customer = { name = name, key = key, unit = unit, paid = 0 }, portal = portal, ends = ends,
        spot = spot, home = ns.CityOf("player"), supply = true }
    end
  end
end

function Freeload:OnPortalOpened(_, key)
  local portal = ns.PortalByKey(key)
  if not portal or ns.Demo:Active() or ns.TipsOnly() or not sold(portal) then return end
  local ends = GetTime() + WATCH_SECONDS
  local spot = ns.Position("player")
  for _, customer in ipairs(ns.Customers:All()) do
    local old = watched[customer.key]
    if watchable(customer, portal) and not (old and old.jumped) then
      watched[customer.key] = { customer = customer, portal = portal, ends = ends, spot = spot,
        home = ns.CityOf("player") }
    end
  end
  watchBuyers(portal, ends, spot)
  if next(watched) and not ticker then ticker = self:ScheduleRepeatingTimer("Check", CHECK_EVERY) end
end

-- Someone who joins while a portal is already open is watched too: invited,
-- in, through the portal and out again takes a few seconds.
function Freeload:WatchJoiners()
  if ns.Demo:Active() or ns.TipsOnly() then return end
  local open = ns.Portals:OpenKeys()
  if #open == 0 then return end
  local now, spot = GetTime(), ns.Position("player")
  local first = ns.PortalByKey(open[1])
  if first then watchBuyers(first, now + WATCH_SECONDS, spot) end
  for _, customer in ipairs(ns.Customers:All()) do
    if not watched[customer.key] and customer.unit and not customer.demo and not ns.Customers:HasPaid(customer) then
      local key = ns.Portals:IsOpen(customer.dest) and customer.dest or open[1]
      local portal = ns.PortalByKey(key)
      if portal and not inCity(customer.unit, portal) then
        watched[customer.key] = { customer = customer, portal = portal, ends = now + WATCH_SECONDS, spot = spot,
          home = ns.CityOf("player") }
      end
    end
  end
  if next(watched) and not ticker then ticker = self:ScheduleRepeatingTimer("Check", CHECK_EVERY) end
end

function Freeload:GROUP_ROSTER_UPDATE()
  self:ScheduleTimer("WatchJoiners", 0.2)
end

-- Apologies. Unblocking someone who was blocked for a portal means it was a
-- mistake: they get a whisper at once and a letter at your next mailbox visit.
-- The letter is only filled in; you put in the silver and click Send.
local APOLOGY = "Hi! Sorry, I blocked you by mistake earlier. I'm working on my own addon and it had a bug. "
  .. "You're unblocked now, my apologies!"
local APOLOGY_WATER = "Hi! Sorry, the message about the portal was a mistake. I'm working on my own addon and it "
  .. "had a bug. You did nothing wrong!"
local LETTER_SUBJECT = "Sorry!"
local LETTER = "Hi! I blocked you by mistake and accused you of taking a portal without paying. "
  .. "I'm working on my own addon and it had a bug. You're unblocked now. "
  .. "Please take these 50 silver as an apology.\n\n"
local LETTER_WATER = "Hi! You bought food or water from me and got a message about taking a portal. "
  .. "That was a mistake: I'm working on my own addon and it had a bug. You did nothing wrong, sorry!\n\n"
local FILL_DELAY = 0.7
local WHISPER_WAIT = 10
local NOT_FOUND = ns.SystemPattern("ERR_CHAT_PLAYER_NOT_FOUND_S")
local whisperedAt = {}
local mailTo, mailOpen

local function letters()
  local global = ns.db.global
  global.letters = global.letters or {}
  return global.letters
end

local function letterFor(key)
  for i, letter in ipairs(letters()) do
    if letter.key == key then return letter, i end
  end
  return nil
end

local function queueLetter(name, water, from)
  local key = ns.Key(name)
  local letter = letterFor(key)
  if letter then return letter, false end
  letter = { key = key, name = name, at = time(), water = water or nil, from = from or ns.playerKey }
  local list = letters()
  list[#list + 1] = letter
  return letter, true
end

local function dropLetter(key)
  local _, at = letterFor(key)
  if at then table.remove(letters(), at) end
end

-- Blocked again since: no letter for them.
local function nextLetter()
  for _, letter in ipairs(letters()) do
    if letter.from == ns.playerKey and not ns.db.global.blocked[letter.key] then return letter end
  end
  return nil
end

-- Told sorry, but they were offline: still yours to settle.
local function unheard()
  local global = ns.db.global
  global.unheard = global.unheard or {}
  return global.unheard
end

-- What waits for you to look at: was it your mistake? Everyone the addon blocked
-- over a portal and you did not judge yet, whoever has a letter waiting, and
-- whoever your sorry did not reach. Newest first.
function Freeload.Review()
  local list, seen = {}, {}
  local function add(key, name, at, why)
    if seen[key] then return end
    seen[key] = true
    list[#list + 1] = { key = key, name = name, last = at or 0, why = why }
  end
  for _, letter in ipairs(letters()) do
    local talk = ns.Talk.Get(letter.key)
    add(letter.key, letter.name, letter.at or talk and talk.last, "mail")
  end
  for key, entry in pairs(unheard()) do add(key, entry.name, entry.at, "unheard") end
  for key, name in pairs(ns.db.global.blocked) do
    local info = ns.Reports.InfoOf(key)
    if info and info.reason == ns.Reports.UNPAID and not info.judged then add(key, name, info.at, "blocked") end
  end
  table.sort(list, function(a, b) return a.last == b.last and a.key < b.key or a.last > b.last end)
  return list
end

function Freeload.Why(key)
  if letterFor(key) then return "mail" end
  if unheard()[key] then return "unheard" end
  local info = ns.db.global.blocked[key] and ns.Reports.InfoOf(key)
  return info and info.reason == ns.Reports.UNPAID and not info.judged and "blocked" or nil
end

-- Looked at and done: a thief stays blocked, a letter is not needed.
function Freeload.Settle(name)
  local key = ns.Key(name)
  unheard()[key] = nil
  if letterFor(key) then Freeload.NoLetter(name) end
  local info = ns.db.global.blocked[key] and ns.Reports.InfoOf(key)
  if info then info.judged = true end
  ns.Changed()
end

-- You wrote to them yourself: it is talked over, no letter.
function Freeload.TalkedOver(name)
  local key = ns.Key(name)
  unheard()[key] = nil
  if letterFor(key) then
    dropLetter(key)
    ns.Print("You talked with " .. name .. ", so no letter waits for them.")
  end
end

-- The whisper now, or the letter at your next mailbox, whichever you picked.
function Freeload.Sorry(name, water, how)
  if ns.Test.On() then return end
  unheard()[ns.Key(name)] = nil
  if how == "whisper" then
    whisperedAt[ns.Key(name)] = GetTime()
    ns.SendWhisper(water and APOLOGY_WATER or APOLOGY, name)
    return
  elseif how == "mail" then
    queueLetter(name, water)
    ns.Print("A letter to " .. name .. " is filled in at your next mailbox visit.")
    return
  end
  local letter, new = queueLetter(name, water)
  if not new then return end
  whisperedAt[letter.key] = GetTime()
  ns.SendWhisper(water and APOLOGY_WATER or APOLOGY, name)
  ns.Print("Apology sent to " .. name .. ". The letter is filled in at your next mailbox visit.")
end

-- You unblock them yourself (not: they paid their debt).
function Freeload.Pardon(name)
  local key = ns.Key(name)
  local info = ns.Reports.InfoOf(key)
  local mistake = ns.db.global.blocked[key] ~= nil and info ~= nil and info.reason == ns.Reports.UNPAID
  -- An apology is in it: what happened first, and you decide there.
  if mistake then
    ns.History:Open(ns.db.global.blocked[key])
    return false
  end
  ns.Group:Unblock(name)
  return true
end

-- Your decision. how: "whisper", "mail" or nil, which says nothing at all.
function Freeload.Forgive(name, how)
  ns.Group:Unblock(name)
  ns.Log.Add("group", name, "", how == "whisper" and L["unblocked, apology sent"] or how == "mail" and L["unblocked, a letter waits"]
    or L["unblocked, no apology"])
  ns.Notify(string.format(L["%s is no longer blocked."], name), "info")
  if how then
    Freeload.Sorry(name, nil, how)
    local letter = letterFor(ns.Key(name))
    if mailOpen and letter then Freeload.Letter(name) end
  end
end

function Freeload:CHAT_MSG_SYSTEM(_, message)
  message = ns.Text(message)
  local name = message and NOT_FOUND and string.match(message, NOT_FOUND)
  local key = name and ns.Key(name)
  if not key or not whisperedAt[key] or GetTime() - whisperedAt[key] > WHISPER_WAIT then return end
  whisperedAt[key] = nil
  ns.Log.Add("group", name, "", "offline, the apology did not arrive")
  if letterFor(key) then
    ns.Print(name .. " is offline, the whisper did not arrive. The letter will.")
    return
  end
  unheard()[key] = { name = name, at = time() }
  ns.Notify(string.format(L["%s is offline, your sorry did not arrive. See My bad: you can mail it."], name), "warn")
  ns.Changed()
end

local function fillLetter(letter)
  if not mailOpen or not SendMailNameEditBox then
    ns.Print("Open a mailbox first.")
    return
  end
  local text = (letter.water and LETTER_WATER or LETTER) .. ns.playerName
  if MailFrameTab2 and SendMailFrame and not SendMailFrame:IsShown() then MailFrameTab2:Click() end
  SendMailNameEditBox:SetText(letter.name)
  if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText(LETTER_SUBJECT) end
  if MailEditBox and MailEditBox.SetInputText then
    MailEditBox:SetInputText(text)
  elseif SendMailBodyEditBox then
    SendMailBodyEditBox:SetText(text)
  end
  ns.Print("Letter to " .. letter.name .. " is ready. " .. (letter.water and "No silver needed, just click Send."
    or "Put in 50 silver and click Send."))
  ns.History:Open(letter.name, true)
end

local function tryFill(letter)
  local ok, problem = pcall(fillLetter, letter)
  if not ok then ns.Print("The letter could not be filled in: " .. tostring(problem)) end
end

-- "No letter" in the history window: this one is dropped, the mail emptied.
function Freeload.NoLetter(name)
  dropLetter(ns.Key(name))
  if mailOpen then
    if SendMailNameEditBox then SendMailNameEditBox:SetText("") end
    if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText("") end
    if MailEditBox and MailEditBox.SetInputText then
      MailEditBox:SetInputText("")
    elseif SendMailBodyEditBox then
      SendMailBodyEditBox:SetText("")
    end
  end
  ns.Print("No letter to " .. name .. ".")
end

-- /pshop2 sorry: the next letter; sorry skip: none for the one who is next;
-- sorry Name: a mistake with this player, whisper and letter.
function Freeload.Letter(name)
  if name == "skip" then
    local skipped = nextLetter()
    if skipped then dropLetter(skipped.key) end
    name = ""
  end
  if name ~= "" then
    local key = ns.Key(name)
    local noted = ns.db.global.waterNoted
    if ns.db.global.blocked[key] then
      Freeload.Pardon(name)
    elseif not letterFor(key) then
      Freeload.Sorry(name, noted ~= nil and noted[key] ~= nil)
    end
    if mailOpen and letterFor(key) then tryFill(letterFor(key)) end
    return
  end
  local letter = nextLetter()
  if letter then tryFill(letter) else ns.Print("No apology is waiting.") end
end

function Freeload:MAIL_SHOW()
  mailOpen = true
  C_Timer.After(FILL_DELAY, function()
    local letter = mailOpen and nextLetter()
    if letter then tryFill(letter) end
  end)
end

function Freeload:MAIL_CLOSED()
  mailOpen = false
  ns.History:MailClosed()
end

function Freeload:MAIL_SEND_SUCCESS()
  local key = mailTo
  mailTo = nil
  if not key or not letterFor(key) then return end
  dropLetter(key)
  C_Timer.After(FILL_DELAY, function()
    local letter = nextLetter()
    if not letter then
      ns.Print("All apologies are out.")
    elseif mailOpen then
      tryFill(letter)
    end
  end)
end

function Freeload:MAIL_FAILED()
  mailTo = nil
end

-- The list of what may be your mistake starts empty, once: no letters from
-- before, and whoever is blocked already stays so and is not asked about.
local function startAfresh()
  local global = ns.db.global
  if global.reviewSince then return end
  global.reviewSince, global.letters = time(), {}
  for key in pairs(global.blocked) do
    local info = ns.Reports.InfoOf(key)
    if info then info.judged = true end
  end
end

function Freeload:OnEnable()
  startAfresh()
  self:RegisterEvent("CHAT_MSG_SYSTEM")
  for _, event in ipairs({ "MAIL_SHOW", "MAIL_CLOSED", "MAIL_SEND_SUCCESS", "MAIL_FAILED" }) do
    pcall(self.RegisterEvent, self, event)
  end
  if SendMail then
    hooksecurefunc("SendMail", function(name) mailTo = type(name) == "string" and ns.Key(name) or nil end)
  end
  self:RegisterMessage(ns.PORTAL_OPENED, "OnPortalOpened")
  self:RegisterEvent("GROUP_ROSTER_UPDATE")
end
