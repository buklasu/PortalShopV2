local _, ns = ...

local Regulars = {}
ns.Regulars = Regulars

Regulars.REGULAR_FROM = 3

local function book()
  return ns.db.global.customers
end

local function entryFor(customer, stamp)
  local entry = book()[customer.key]
  if not entry then
    entry = { visits = 0, paid = 0, tips = 0, left = 0, first = stamp }
    book()[customer.key] = entry
  end
  entry.name = customer.name
  entry.class = customer.class or entry.class
  entry.seen = stamp
  return entry
end

function Regulars:Get(key)
  return key and book()[key] or nil
end

function Regulars:Visits(key)
  local entry = self:Get(key)
  return entry and entry.visits or 0
end

function Regulars.IsRegular(visit)
  return (visit or 0) >= Regulars.REGULAR_FROM
end

function Regulars:Record(customer, tip, stamp)
  if customer.demo then return nil end
  local entry = entryFor(customer, stamp or time())
  entry.visits = entry.visits + 1
  entry.paid = entry.paid + (customer.paid or 0)
  entry.tips = entry.tips + (tip or 0)
  entry.last = entry.seen
  entry.city = customer.dest or entry.city
  return entry.visits
end

function Regulars:Left(customer, stamp)
  if customer.demo then return end
  local entry = entryFor(customer, stamp or time())
  entry.left = (entry.left or 0) + 1
  entry.leftAt = entry.seen
end

function Regulars.Prune(customers, cutoff)
  for key, entry in pairs(customers) do
    if (entry.seen or 0) < cutoff then customers[key] = nil end
  end
end
