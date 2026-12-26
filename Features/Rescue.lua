local _, ns = ...

local L = ns.L
local Rescue = ns.addon:NewModule("Rescue", "AceEvent-3.0", "AceTimer-3.0")
ns.Rescue = Rescue

-- You opened the wrong portal and a customer went through it: they choose
-- between their gold by mail and you coming for them. For that there is a
-- break: no new customers, the ones you have are finished, then your key takes
-- you there and back. Break and Resume are always your own click.

local TICK = 1
local KEEP = 3600
local AGAIN = 600
local MAIL_EVERY = 90
local NOTICE = 30
local REMEMBER = 1800
local SCROLL_FOR = 60

local BY_HAND = 600
local onBreak, victim = false, nil
local told, asked = {}, {}
local mailAt = 0

local MAIL = { "mail", "send it", "send the gold", "send gold", "gold back", "money back", "refund", "poczt", "mailem" }
local COME = { "come", "get me", "pick me", "port me", "come here", "u come", "przyjdz", "przylec", "zabierz" }

local function has(text, list)
  for _, word in ipairs(list) do
    if string.find(text, word, 1, true) then return true end
  end
  return false
end

local function name(key)
  local portal = ns.PortalByKey(key)
  return portal and portal.name or L["here"]
end

local function save()
  ns.db.char.rescue = (onBreak or victim) and { on = onBreak, victim = victim, at = time() } or nil
end

local function filled()
  return { there = victim.place or name(victim.there), city = name(victim.dest), paid = ns.Money.Text(victim.paid) }
end

local function say(template)
  ns.Counter.Say(victim.name, template, filled())
end

local function finish()
  victim = nil
  save()
  ns.Changed()
end

function Rescue:OnBreak()
  return onBreak
end

-- The button lights up: someone waits for you to come.
function Rescue:Wanted()
  return victim ~= nil and victim.mode == "come" and not onBreak and not victim.served
end

function Rescue:Set(on)
  on = on == true
  if on == onBreak then return end
  if on and not ns.Session:IsOpen() then return end
  onBreak = on
  told = {}
  save()
  ns.Log.Add("group", L["you"], "", on and L["break: no new customers"] or L["break over"])
  ns.Notify(on and L["Break. No new customers until you click Resume."] or L["Open again for new customers."], "info", 8)
  ns.Changed()
end

function Rescue:Toggle()
  self:Set(not onBreak)
end

function Rescue.IsVictim(key)
  return victim ~= nil and victim.key == key
end

-- They went through a portal you opened by mistake.
function Rescue.Wrong(entry, there, paid)
  if victim and not victim.served and victim.mode then return end
  victim = { key = entry.key, name = entry.name, dest = entry.dest, there = there,
    paid = paid and paid > 0 and paid or ns.db.profile.price, at = time() }
  save()
  ns.Log.Add("portal", entry.name, name(there), L["went through a portal you opened by mistake"])
  ns.Notify(string.format(L["You opened %s, but %s paid for %s."], name(there), entry.name, name(entry.dest)), "warn", NOTICE)
  ns.PlayAlert()
  ns.Changed()
end

local function mailNotice()
  mailAt = GetTime()
  ns.Notify(string.format(L["Mail %s to %s. Click here when it is sent."], ns.Money.Text(victim.paid), victim.name), "warn",
    MAIL_EVERY, function()
      if victim and victim.mode == "mail" then
        ns.Log.Add("group", victim.name, "", L["gold mailed back"])
        finish()
      end
    end)
end

local function victimSays(msg)
  local text = string.lower(ns.Polish.Ascii(msg.text))
  local parsed = ns.Parser.Parse(msg.text)
  if victim.mode ~= "mail" and has(text, MAIL) then
    victim.mode = "mail"
    say("myMail")
    mailNotice()
  elseif victim.mode ~= "come" and has(text, COME) and not string.find(text, "come back", 1, true) then
    victim.mode = "come"
    say("myCome")
    ns.Notify(string.format(L["%s waits in %s. Click Pause when you want to go."], victim.name, name(victim.there)), "warn", NOTICE)
    ns.PlayAlert()
  elseif victim.mode == "come" and parsed.invite then
    if not ns.Group:Has(victim.key) then ns.Invite(victim.name) end
  elseif not victim.sorry then
    victim.sorry = true
    say("myMistake")
  else
    return false
  end
  save()
  ns.Log.Add("whisper", msg.sender, msg.text, L["about the wrong portal"])
  ns.Changed()
  return true
end

local function known(key)
  return ns.Customers:Find(key) ~= nil or ns.Supplies:Find(key) ~= nil or ns.Group:Has(key)
end

local function wants(msg)
  local parsed = ns.Parser.Parse(msg.text)
  return parsed.dest ~= nil or parsed.supply ~= nil or parsed.portal or parsed.invite or false, parsed
end

-- Someone new while you are away: told so, and what they wanted is kept.
function Rescue.Away(sender, text)
  local key = ns.Key(sender)
  if text then asked[key] = { text = text, at = GetTime() } end
  -- You are writing with them yourself: they know you are there.
  local talk = ns.Talk.Get(key)
  if talk and talk.panelAt and time() - talk.panelAt < BY_HAND then return end
  if not told[key] or GetTime() - told[key] > AGAIN then
    told[key] = GetTime()
    ns.Counter.Say(sender, "onBreak")
  end
end

-- True when nothing else should read this whisper.
function Rescue:Listen(msg)
  if Rescue.IsVictim(msg.key) and not victim.served then
    if victimSays(msg) then return true end
    if not known(msg.key) then return true end
  end
  if onBreak then
    if known(msg.key) or msg.source ~= "whisper" then return false end
    local new = wants(msg)
    if not new and not asked[msg.key] then return false end
    Rescue.Away(msg.sender, new and msg.text or nil)
    ns.Log.Add("whisper", msg.sender, msg.text, L["you are on a break, told so"])
    return true
  end
  local before = asked[msg.key]
  if not before or msg.source ~= "whisper" then return false end
  asked[msg.key] = nil
  if GetTime() - before.at > REMEMBER or known(msg.key) then return false end
  local _, parsed = wants(msg)
  -- They only say hello or inv again: it is about what they wanted then.
  if parsed.dest or parsed.supply then return false end
  local text = string.lower(msg.text)
  if string.find(text, "^%s*no") or string.find(text, "nvm", 1, true) or string.find(text, "got ", 1, true) then return false end
  local copy = {}
  for field, value in pairs(msg) do copy[field] = value end
  copy.text = before.text
  ns.Log.Add("whisper", msg.sender, msg.text, string.format(L["asked during the break: %s"], before.text))
  ns.Chat:OnWhisper(copy)
  return true
end

-- Nobody left to finish: free to go.
local function allServed()
  for _, customer in ipairs(ns.Customers:All()) do
    local status = customer.status
    if not customer.demo and customer.key ~= victim.key
      and (status == "paid" or status == "ported" or status == "joined" or status == "invited" or status == "queued") then
      return false
    end
  end
  for _, order in ipairs(ns.Supplies:All()) do
    if not order.demo and ns.Group:Has(order.key) and ns.Supplies:Stacks(order) > 0 then return false end
  end
  return true
end

local function teleportTo(key)
  for _, portal in ipairs(ns.PORTALS) do
    if portal.key == key and portal.teleport and ns.SpellKnown(portal.teleport) then return portal end
  end
  return nil
end

-- With them, however you got there: the teleport, your own portal, a scroll.
local function withThem()
  local here = ns.Portals:Here()
  if here ~= nil and here == victim.there then return true end
  if victim.home ~= nil and here == victim.home then return false end
  for _, unit in ipairs(ns.GroupUnits()) do
    local who = ns.UnitFullName(unit)
    if who and ns.Key(who) == victim.key then return ns.CanSee(unit) == true end
  end
  return false
end

-- What your key does for this: "go" there, or "home" again.
function Rescue:Step()
  if not onBreak or not victim or victim.mode ~= "come" or ns.Demo:Active() then return nil end
  local here = ns.Portals:Here()
  if not victim.served then
    if victim.here or here == victim.there or not allServed() then return nil end
    -- Your own portal there is open, or you are on your way with a scroll: no teleport.
    if ns.Portals:IsOpen(victim.there) or victim.scrollAt and GetTime() - victim.scrollAt < SCROLL_FOR then return nil end
    local portal = teleportTo(victim.there)
    return portal and "go" or nil, portal
  end
  if here == victim.home or ns.Portals:IsOpen(victim.home) then return nil end
  local portal = victim.home and teleportTo(victim.home)
  return portal and "home" or nil, portal
end

local function arrive()
  victim.here = true
  if ns.Portals:Here() ~= victim.there then victim.place = ns.Portals:Where() end
  local inside = ns.Group:Has(victim.key)
  say(inside and "myHereIn" or "myHere")
  if not inside then ns.Invite(victim.name) end
  local customer = ns.Customers:Find(victim.key) or ns.Customers:Add(victim.name, "whisper")
  customer.dest, customer.agreedPrice, customer.paid = victim.dest, 0, 0
  customer.zoneChecked, customer.tipThanked, customer.free = true, true, true
  ns.Group:UpdateRoster()
  save()
end

local function lookAfter()
  local here = ns.Portals:Here()
  if not victim.home and here and here ~= victim.there then victim.home = here end
  if victim.mode == "mail" then
    if GetTime() - mailAt >= MAIL_EVERY then mailNotice() end
    return
  end
  if victim.mode ~= "come" then
    if time() - victim.at > KEEP then finish() end
    return
  end
  if victim.served then
    if not onBreak then
      finish()
    elseif here == victim.home then
      ns.Notify(L["Back. Click Resume when you are in your place."], "good", NOTICE)
      finish()
    end
    return
  end
  if not onBreak then return end
  if victim.here or withThem() then
    if not victim.here then
      arrive()
    elseif not ns.Customers:Find(victim.key) then
      -- Through the portal, or gone: either way that is done.
      victim.served = true
      save()
      ns.Changed()
    end
    return
  end
  if not victim.ready and allServed() then
    victim.ready = true
    ns.Notify(string.format(L["Everyone is served. Go to %s: your key casts the teleport."], name(victim.there)), "good", NOTICE)
    ns.PlayAlert()
  end
end

function Rescue:Tick()
  if victim and ns.Session:IsOpen() then lookAfter() end
end

function Rescue:Victim()
  return victim
end

function Rescue:OnOpenChanged(_, open)
  if open then return end
  onBreak = false
  save()
  ns.Changed()
end

function Rescue:UNIT_SPELLCAST_SUCCEEDED(_, unit, _, spell)
  if ns.IsSecret(unit) or unit ~= "player" or ns.IsSecret(spell) or spell ~= ns.Pickup.SPELL then return end
  if victim and onBreak and not victim.here then
    victim.scrollAt = GetTime()
    ns.Changed()
  end
end

function Rescue:OnEnable()
  local saved = ns.db.char.rescue
  if type(saved) == "table" and type(saved.at) == "number" and time() - saved.at < KEEP then
    onBreak, victim = saved.on == true, saved.victim
    if victim then victim.scrollAt = nil end
  end
  self:ScheduleRepeatingTimer("Tick", TICK)
  self:RegisterMessage(ns.OPEN_CHANGED, "OnOpenChanged")
  self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
end
