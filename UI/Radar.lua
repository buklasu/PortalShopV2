local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

-- Where the people of your party are: how far, which way, and if they come. A
-- round radar opposite the wheel, and an arrow with the metres in every row.
-- Up is where you look. The game tells an addon the place of party members in
-- the open world only; in a dungeon the radar stays empty.

local Radar = {}
ns.Radar = Radar

local M = ns.MEDIA .. "media\\"
local METRE = 0.9144
local HERE = 9               -- metres: close enough to trade
local PACE = 0.8             -- metres a second that count as walking
local RANGE = 60             -- metres to the rim; whoever is further stands on it
local LOOKS_EVERY = 0.1
local FAR = 300

local sin, cos, floor, max, min, abs = math.sin, math.cos, math.floor, math.max, math.min, math.abs
local atan2 = math.atan2 or math.atan
local now = 0
local track = {}
local people = {}
local disc
local parts = {}
local places = {}

local function facing()
  if not GetPlayerFacing then return 0 end
  local ok, turn = pcall(GetPlayerFacing)
  return ok and ns.Number(turn) or 0
end

local LOOK = {
  here = { C.good, L["here"] },
  coming = { C.gold, L["coming"] },
  waiting = { C.soft, L["waiting"] },
  far = { C.bad },
  hidden = { C.dim },
}

local TRADING = { 0.45, 0.78, 1 }

local function placeOf(key, unit)
  local seen = places[key]
  if not seen or now - seen.at > 2 then
    local _, city = ns.CityOf(unit)
    seen = { at = now, city = city }
    places[key] = seen
  end
  return seen.city
end

-- How fast the way to them gets shorter, over about a second.
local function paceOf(key, metres)
  local old = track[key]
  if not old then
    track[key] = { metres = metres, at = now, pace = 0 }
    return 0
  end
  if now - old.at >= 0.4 then
    old.pace = old.pace * 0.5 + (metres - old.metres) / (now - old.at) * 0.5
    old.metres, old.at = metres, now
  end
  return old.pace
end

local function look(unit, me, turn)
  local name = ns.UnitFullName(unit)
  if not name then return nil end
  local key = ns.Key(name)
  local ok, _, class = pcall(UnitClass, unit)
  class = ok and ns.Text(class) or nil
  local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  local one = { key = key, name = name, state = "far", class = color and { color.r, color.g, color.b } or C.text }
  local spot = ns.Position(unit)
  if not me or not spot and ns.CanSee(unit) then
    one.state = "hidden"
    return one
  end
  if spot and spot.map == me.map then
    local north, east = spot.y - me.y, me.x - spot.x
    local metres = math.sqrt(north * north + east * east) * METRE
    if metres <= FAR then
      local pace = paceOf(key, metres)
      one.metres, one.angle = metres, atan2(east, north) + turn
      one.state = metres <= HERE and "here" or pace < -PACE and "coming" or "waiting"
      return one
    end
  end
  track[key] = nil
  one.place = placeOf(key, unit)
  return one
end

local function trading(one)
  local trade = ns.Trade:Current()
  return trade ~= nil and trade.name ~= nil and ns.Key(trade.name) == one.key
end

local function measure()
  wipe(people)
  local units = ns.GroupUnits()
  if #units == 0 then return end
  local me, turn = ns.Position("player"), facing()
  for _, unit in ipairs(units) do
    local one = look(unit, me, turn)
    if one then
      one.trading = trading(one)
      people[#people + 1] = one
    end
  end
  table.sort(people, function(a, b) return (a.metres or 1e6) < (b.metres or 1e6) end)
end

local function distance(one)
  return string.format("%d m", floor(one.metres + 0.5))
end

local function find(key)
  for _, one in ipairs(people) do if one.key == key then return one end end
end

local function tint(one)
  return one.trading and TRADING or LOOK[one.state][1]
end

-- What they do and where their deal stands, in a word or two, and its color.
local function word(one, customer)
  local move, color = LOOK[one.state][2] or one.place or L["another zone"], LOOK[one.state][1]
  if one.trading then return L["trading"], TRADING end
  if not customer then return move, color end
  if customer.status == "ported" then return L["done"], C.good end
  if customer.status ~= "paid" then return move, color end
  if one.state == "here" or one.state == "waiting" then return L["paid, waiting"], C.good end
  return L["paid"], C.good
end

local function texture(parent, file, size, layer, sub, add)
  local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
  t:SetTexture(file)
  t:SetSize(size, size)
  t:SetPoint("CENTER")
  if add then t:SetBlendMode("ADD") end
  return t
end

local DOTS = 4
local LINE = 11              -- the least room between two names

-- As big as the wheel, on the other side.
function Radar.Build(parent, size)
  disc = CreateFrame("Frame", nil, parent)
  disc:SetSize(size, size)
  disc.size = size
  UI.Tint(texture(disc, UI.ROUND, size, "BACKGROUND"), { 0.03, 0.09, 0.07 }, 0.9)
  UI.Tint(texture(disc, M .. "radar", size, "BORDER"), { 0.35, 0.85, 0.55 }, 0.55)
  disc.sweep = texture(disc, M .. "sweep", size, "BORDER", 1, true)
  UI.Tint(disc.sweep, { 0.3, 0.95, 0.55 }, 0.5)
  UI.Tint(texture(disc, M .. "pointer", 11, "ARTWORK", 2), C.white)
  disc.dots = {}
  for i = 1, DOTS do
    local dot = { glow = texture(disc, UI.GLOW, 22, "ARTWORK", 3, true), rim = texture(disc, UI.ROUND, 11, "ARTWORK", 4),
      core = texture(disc, UI.ROUND, 8, "ARTWORK", 5), text = UI.Title(disc, ns.small and 10 or 11, C.text) }
    UI.Tint(dot.rim, { 0.02, 0.03, 0.02 })
    dot.text:SetShadowOffset(1, -1)
    for _, part in pairs(dot) do part:Hide() end
    disc.dots[i] = dot
  end
  return disc
end

local function showDot(dot, on)
  if dot.on == on then return end
  dot.on = on
  for _, name in ipairs({ "glow", "rim", "core", "text" }) do dot[name]:SetShown(on) end
end

-- The dots glide to where people are, and no name stands on another.
local labels = {}
local function drawDisc(elapsed)
  if ns.db.profile.gateMotion ~= false then disc.sweep:SetRotation(-now * 1.9) end
  wipe(labels)
  local size, glide = disc.size, min(1, elapsed * 9)
  for i, dot in ipairs(disc.dots) do
    local one = people[i]
    local on = one ~= nil and one.metres ~= nil
    showDot(dot, on)
    if not on then dot.key = nil else
      local far = min(1, one.metres / RANGE) ^ 0.8 * size * 0.46
      local x, y = sin(one.angle) * far, cos(one.angle) * far
      if dot.key ~= one.key then dot.key, dot.x, dot.y = one.key, x, y end
      dot.x, dot.y = dot.x + (x - dot.x) * glide, dot.y + (y - dot.y) * glide
      local color = tint(one)
      for _, part in ipairs({ dot.glow, dot.rim, dot.core }) do part:SetPoint("CENTER", dot.x, dot.y) end
      UI.Tint(dot.core, color)
      UI.Tint(dot.glow, color, one.state == "coming" and 0.55 + 0.4 * sin(now * 6) or 0.4)
      -- Only the first name, in the color of their class; the metres are in the rows.
      if one.name ~= dot.said then
        dot.said = one.name
        dot.text:SetText(ns.Templates.FirstName(one.name))
      end
      UI.Color(dot.text, one.class)
      labels[#labels + 1] = dot
    end
  end
  table.sort(labels, function(a, b) return a.y > b.y end)
  local last
  for _, dot in ipairs(labels) do
    local y = dot.y
    local wide = dot.text:GetStringWidth() or 40
    local half = size * 0.5
    -- Beside the dot where the round has room, otherwise under it.
    local x
    if dot.x + 7 + wide <= half + 2 then x = dot.x + 7
    elseif dot.x - 7 - wide >= -half then x = dot.x - 7 - wide
    else x, y = max(-half, min(half - wide, dot.x - wide / 2)), y - LINE end
    if last and last - y < LINE then y = last - LINE end
    last = y
    dot.text:ClearAllPoints()
    dot.text:SetPoint("LEFT", disc, "CENTER", x, y)
  end
end

local function newPart(row)
  local part = CreateFrame("Frame", nil, row)
  local small = ns.small
  part:SetSize(62, 24)
  part.arrow = part:CreateTexture(nil, "ARTWORK")
  part.arrow:SetTexture(M .. "pointer")
  part.arrow:SetSize(small and 20 or 17, small and 20 or 17)
  part.arrow:SetPoint("LEFT")
  part.text = UI.Title(part, small and 18 or 15, C.text)
  part.text:SetPoint("LEFT", small and 24 or 20, 0)
  if small then
    part.word = UI.Title(part, 11, C.text)
    part.word:SetPoint("TOPLEFT", part, "BOTTOMLEFT", 1, 3)
  end
  return part
end

-- In a customer's row: the arrow that way, the metres, and under the name what
-- they do, unless something about them has to be read there.
function Radar.Row(row)
  local who = row:IsShown() and (row.customer or row.order)
  local one = who and find(who.key)
  local part = parts[row]
  if not one or one.state == "hidden" then
    if part and part:IsShown() then
      part:Hide()
      if not ns.small then row.name:SetWidth(ns.MainWindow.NAME_WIDTH) end
    end
    return
  end
  if not part then
    part = newPart(row)
    parts[row] = part
  end
  local color = tint(one)
  if ns.small then
    part:SetPoint("LEFT", row, "LEFT", 158, 6)
  else
    -- Clear of what they owe, however long that is.
    local taken = min(130, row.status:GetStringWidth() or 0)
    local x = min(182, row:GetWidth() - 30 - taken - 72)
    part:SetPoint("LEFT", row, "LEFT", x, 0)
    row.name:SetWidth(x - 46)
  end
  part.arrow:SetShown(one.metres ~= nil)
  if one.metres then
    part.arrow:SetRotation(-one.angle)
    UI.Tint(part.arrow, color)
    part.text:SetText(distance(one))
  else
    part.text:SetText("")
  end
  UI.Color(part.text, color)
  part:Show()
  local said, tone = word(one, row.customer)
  if part.word then
    part.word:SetText(UI.Upper(said))
    UI.Color(part.word, tone)
  elseif row.plainSub or one.trading then
    row.sub:SetText(UI.Upper(said))
    UI.Color(row.sub, tone)
  end
end

local ticker = CreateFrame("Frame")
Radar.ticker = ticker
local wait = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
  if not (disc and disc:IsVisible()) then return end
  now = now + elapsed
  wait = wait - elapsed
  if wait <= 0 then
    wait = LOOKS_EVERY
    measure()
    for _, row in ipairs(ns.MainWindow.Rows()) do Radar.Row(row) end
  end
  drawDisc(elapsed)
end)
