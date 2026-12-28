local _, ns = ...

local Shelf = {}
ns.Shelf = Shelf

-- Who is off the list but not forgotten: in another group, no answer to the
-- invite, silent for a while. They are back, city and talk included, as soon
-- as they write or walk into your group.

local KEEP_FOR = 1800
local QUIET, SILENT = 60, 180     -- never wrote back; wrote, then went quiet

local kept = {}
local wrote = {}               -- when each of them wrote last

function Shelf.Keep(customer)
  if customer.demo or customer.paid > 0 then return end
  kept[customer.key] = { name = customer.name, dest = customer.dest, class = customer.class, at = GetTime() }
  ns.Group.Forget(customer.key)
end

function Shelf.Kept(key)
  local entry = key and kept[key]
  if entry and GetTime() - entry.at > KEEP_FOR then
    kept[key] = nil
    return nil
  end
  return entry
end

function Shelf.Forget(key)
  kept[key] = nil
end

-- Every line someone writes passes here first.
function Shelf.Heard(key)
  local customer, order = ns.Customers:Find(key), ns.Supplies:Find(key)
  wrote[key] = GetTime()
  if order then order.hidden = nil end
  -- Maybe free by now: the next invite tells.
  if not customer and not order and kept[key] then ns.Counter.Ungroup(key) end
end

-- Silent for so long that they leave the list.
function Shelf.Gone(who, now)
  if ns.TalkPanel and ns.TalkPanel.Clicked and ns.TalkPanel.Clicked() == who.key then return false end
  local since = who.since or now
  -- An ad in a channel is no answer to you: only what came after it counts.
  local heard = wrote[who.key]
  if heard and (heard > since + 1 or who.source ~= "channel") and heard >= since - 5 then
    return now - math.max(since, heard) > SILENT
  end
  return now - since > QUIET
end

-- They wanted a portal, were off the list for another group, and now open a
-- trade: the gold is for that portal, nothing else is guessed from it.
function Shelf.Trading(key)
  local entry = Shelf.Kept(key)
  if not entry or ns.Customers:Find(key) or ns.Supplies:Find(key) then return nil end
  kept[key] = nil
  local customer = ns.Customers:Add(entry.name, "whisper", entry.class)
  customer.dest = entry.dest or customer.dest
  customer.replied = true
  return customer
end

-- In your group after all, though off the list: a customer again.
function Shelf.Joined(key)
  local entry = Shelf.Kept(key)
  if not entry then return nil end
  -- On the list already: nothing to bring back, also not once they are done.
  if ns.Customers:Find(key) then
    kept[key] = nil
    return nil
  end
  kept[key] = nil
  local customer = ns.Customers:Add(entry.name, "whisper", entry.class)
  customer.dest = entry.dest or customer.dest
  customer.status, customer.replied = "invited", true
  return customer
end
