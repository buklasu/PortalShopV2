local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

-- Where the people of your party are: how far, which way, and if they come.
-- The game tells an addon the place of party members outside of dungeons.

local Radar = {}
ns.Radar = Radar

local M = ns.MEDIA .. "media\\"
local METRE = 0.9144
local HERE = 9               -- metres: close enough to trade
local PACE = 0.8             -- metres a second that count as walking
local RANGE = 60

local sin, cos, floor, max, min, abs = math.sin, math.cos, math.floor, math.max, math.min, math.abs
local atan2 = math.atan2 or math.atan
local now = 0
local track = {}
local people = {}
local views = {}

local function facing()
  if not GetPlayerFacing then return 0 end
  local ok, turn = pcall(GetPlayerFacing)
  return ok and ns.Number(turn) or 0
end

local LOOK = {
  here = { C.good, L["here"] },
  coming = { C.gold, L["coming"] },
  stands = { C.soft, L["stands"] },
  leaving = { { 1, 0.55, 0.35 }, L["going away"] },
  far = { C.bad, nil },
}

local function measure()
  wipe(people)
  local me, turn = ns.Position("player"), facing()
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.UnitFullName(unit)
    if name then
      local key = ns.Key(name)
      local one = { key = key, name = name, unit = unit }
      local spot = ns.Position(unit)
      if me and spot and spot.map == me.map then
        local north, east = spot.y - me.y, -(spot.x - me.x)
        one.metres = math.sqrt(north * north + east * east) * METRE
        one.angle = atan2(east, north) + turn
        local old = track[key] or { metres = one.metres, at = now, pace = 0 }
        if now - old.at >= 0.4 then
          old.pace = old.pace * 0.5 + (one.metres - old.metres) / (now - old.at) * 0.5
          old.metres, old.at = one.metres, now
        end
        track[key] = old
        one.state = one.metres <= HERE and "here" or old.pace < -PACE and "coming" or old.pace > PACE and "leaving" or "stands"
      end
      if not one.metres or one.metres > 300 then
        one.state = "far"
        local _, city = ns.CityOf(unit)
        one.place = city
      end
      people[#people + 1] = one
    end
  end
  table.sort(people, function(a, b) return (a.metres or 1e6) < (b.metres or 1e6) end)
end

local function distance(one)
  return one.state ~= "far" and string.format("%d m", floor(one.metres + 0.5)) or "-"
end

local function word(one)
  return one.state == "far" and (one.place or L["another zone"]) or LOOK[one.state][2]
end

local function find(key)
  for _, one in ipairs(people) do if one.key == key then return one end end
end

local function tint(one)
  return LOOK[one.state][1]
end

local function texture(parent, file, size, layer, sub, add)
  local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
  t:SetTexture(file)
  t:SetSize(size, size)
  t:SetPoint("CENTER")
  if add then t:SetBlendMode("ADD") end
  return t
end

-- A round radar of this size. metal: with the bronze ring. words: names and metres by the dots.
local function newDisc(parent, size, metal, words, strength, level)
  local disc = CreateFrame("Frame", nil, parent)
  disc:SetFrameLevel(parent:GetFrameLevel() + (level or 1))
  disc:SetSize(size, size)
  strength = strength or 1
  local back = texture(disc, UI.ROUND, size, "BACKGROUND")
  UI.Tint(back, { 0.03, 0.09, 0.07 }, 0.9 * strength)
  local grid = texture(disc, M .. "radar", size, "BORDER")
  UI.Tint(grid, { 0.35, 0.85, 0.55 }, 0.5 * strength)
  local sweep = texture(disc, M .. "sweep", size, "BORDER", 1, true)
  UI.Tint(sweep, { 0.3, 0.95, 0.55 }, 0.55 * strength)
  if metal then texture(disc, M .. "bronzering", size * 1.52, "OVERLAY", 1) end
  local mine = texture(disc, M .. "pointer", max(11, size * 0.11), "ARTWORK", 2)
  UI.Tint(mine, C.white)
  local dots = {}
  local top = CreateFrame("Frame", nil, disc)
  top:SetAllPoints()
  top:SetFrameLevel(disc:GetFrameLevel() + 2)
  for i = 1, 4 do
    local dot = { glow = texture(top, UI.GLOW, max(16, size * 0.2), "ARTWORK", 1, true), rim = texture(top, UI.ROUND, max(9, size * 0.075) + 3, "ARTWORK", 2),
      core = texture(top, UI.ROUND, max(9, size * 0.075), "ARTWORK", 3) }
    UI.Tint(dot.rim, { 0.02, 0.03, 0.02 })
    if words then
      dot.text = UI.Title(top, words, C.text)
      dot.text:SetShadowOffset(1, -1)
    end
    dots[i] = dot
  end
  function disc.Update()
    sweep:SetRotation(-now * 1.9)
    for i, dot in ipairs(dots) do
      local one = people[i]
      local on = one ~= nil and one.metres ~= nil and one.state ~= "far"
      for _, part in pairs(dot) do part:SetShown(on) end
      if on then
        local share = min(1, one.metres / RANGE)
        local far = share ^ 0.8 * size * (metal and 0.43 or 0.46)
        local x, y = sin(one.angle) * far, cos(one.angle) * far
        local color = tint(one)
        dot.core:SetPoint("CENTER", x, y)
        dot.rim:SetPoint("CENTER", x, y)
        dot.glow:SetPoint("CENTER", x, y)
        UI.Tint(dot.core, color)
        UI.Tint(dot.glow, color, one.state == "coming" and 0.55 + 0.4 * sin(now * 6) or 0.4)
        if dot.text then
          dot.text:ClearAllPoints()
          if abs(x) < size * 0.15 and abs(y) < size * 0.15 then
            dot.text:SetPoint("TOP", top, "CENTER", 0, y - 8)
          else
            local left = x > size * 0.12
            dot.text:SetPoint(left and "RIGHT" or "LEFT", top, "CENTER", x + (left and -8 or 8), y)
          end
          dot.text:SetText((ns.Templates.FirstName(one.name)) .. " " .. UI.Colored(distance(one), color))
        end
      end
    end
  end
  return disc
end

-- 1. In the customers' own rows: an arrow that way, the metres, and what they do.
local function rowsView()
  local parts = {}
  return function()
    for i, row in ipairs(ns.MainWindow.Rows()) do
      local part = parts[i]
      if not part then
        part = CreateFrame("Frame", nil, row)
        part:SetSize(62, 24)
        part:SetPoint("LEFT", row, "LEFT", ns.small and 160 or 178, ns.small and -3 or 0)
        part.arrow = part:CreateTexture(nil, "ARTWORK")
        part.arrow:SetTexture(M .. "pointer")
        part.arrow:SetSize(17, 17)
        part.arrow:SetPoint("LEFT")
        part.text = UI.Title(part, 15, C.text)
        part.text:SetPoint("LEFT", 20, 0)
        parts[i] = part
      end
      local one = row:IsShown() and row.customer and find(row.customer.key)
      part:SetShown(one ~= nil and one ~= false)
      if one then
        local color = tint(one)
        part.arrow:SetShown(one.state ~= "far")
        if one.angle then part.arrow:SetRotation(-one.angle) end
        UI.Tint(part.arrow, color)
        part.text:SetText(distance(one))
        UI.Color(part.text, color)
        row.sub:SetText(UI.Upper(word(one)))
        UI.Color(row.sub, color)
        if ns.small then part.text:SetFont(UI.TITLE_FONT, 18, "") part.arrow:SetSize(20, 20) part.text:SetPoint("LEFT", 24, 0) end
      end
    end
  end
end

-- 2. In the empty part under the list, with everyone named next to it.
local function backView()
  local list = ns.MainWindow.List()
  local disc = newDisc(list, 122, false, nil, 0.9)
  local lines = {}
  for i = 1, 4 do
    local line = CreateFrame("Frame", nil, disc)
    line:SetSize(190, 24)
    line:SetPoint("TOPLEFT", disc, "TOPRIGHT", 16, -10 - (i - 1) * 27)
    line.dot = texture(line, UI.ROUND, 9)
    line.dot:ClearAllPoints()
    line.dot:SetPoint("LEFT")
    line.name = UI.Title(line, 14, C.text)
    line.name:SetPoint("LEFT", 16, 0)
    line.far = UI.Title(line, 14, C.text, "RIGHT")
    line.far:SetPoint("RIGHT", 0, 0)
    lines[i] = line
  end
  return function()
    disc:ClearAllPoints()
    disc:SetPoint("BOTTOMLEFT", list, "BOTTOMLEFT", 8, 4)
    disc.Update()
    for i, line in ipairs(lines) do
      local one = people[i]
      line:SetShown(one ~= nil)
      if one then
        line.name:SetText(ns.Templates.FirstName(one.name))
        line.far:SetText(distance(one) .. "  " .. word(one))
        UI.Tint(line.dot, tint(one))
        UI.Color(line.far, tint(one))
      end
    end
  end
end

-- 3. A small one by the big wheel, over your key.
local function sideView()
  local button = ns.CastButton.Frame()
  local disc = newDisc(button, 60, true, nil, 1, 6)
  disc:SetPoint("RIGHT", -10, 12)
  local text = UI.Title(disc, 13, C.text, "RIGHT")
  text:SetPoint("RIGHT", button.keyFrame, "LEFT", -7, 0)
  return function()
    button.keyFrame:ClearAllPoints()
    button.keyFrame:SetPoint("BOTTOMRIGHT", -6, -2)
    disc.Update()
    local one = people[1]
    text:SetText(one and distance(one) or "")
    if one then UI.Color(text, tint(one)) end
  end
end

-- 4. Round the big wheel itself: a mark on the bronze for everyone, the nearest on the plate.
local function wheelView()
  local button = ns.CastButton.Frame()
  local ring = ns.CastButton.Wheel()
  local size = ring:GetWidth()
  local top = CreateFrame("Frame", nil, button)
  top:SetAllPoints(ring)
  top:SetFrameLevel(ring:GetFrameLevel() + 4)
  local marks = {}
  for i = 1, 4 do
    local mark = { glow = texture(top, UI.GLOW, 34, "ARTWORK", 1, true), arrow = texture(top, M .. "pointer", 21, "ARTWORK", 2), text = UI.Title(top, 12, C.text, "CENTER") }
    mark.text:SetShadowOffset(1, -1)
    marks[i] = mark
  end
  return function()
    for i, mark in ipairs(marks) do
      local one = people[i]
      local on = one ~= nil and one.metres ~= nil and one.state ~= "far"
      for _, part in pairs(mark) do part:SetShown(on) end
      if on then
        local color = tint(one)
        local x, y = sin(one.angle), cos(one.angle)
        local far = size * 0.47
        mark.arrow:SetPoint("CENTER", x * far, y * far)
        mark.arrow:SetRotation(-one.angle)
        mark.glow:SetPoint("CENTER", x * far, y * far)
        mark.text:SetPoint("CENTER", x * size * 0.29, y * size * 0.29)
        mark.text:SetText(floor(one.metres + 0.5))
        UI.Tint(mark.arrow, color)
        UI.Tint(mark.glow, color, 0.7)
        UI.Color(mark.text, C.white)
      end
    end
  end
end

-- 5. A road under the mana: they come from the right, you stand at its left end.
local function roadView()
  local frame = ns.MainWindow:Frame()
  local road = CreateFrame("Frame", nil, frame)
  local wide = ns.ManaBar.Frame():GetWidth()
  road:SetSize(wide, 30)
  road:SetPoint("TOPLEFT", ns.ManaBar.Frame(), "BOTTOMLEFT", 0, 2)
  local line = road:CreateTexture(nil, "BORDER")
  line:SetPoint("LEFT", 12, -5)
  line:SetSize(wide - 24, 3)
  UI.Paint(line, { 0.62, 0.42, 0.24 }, 0.9)
  local near = road:CreateTexture(nil, "BORDER", nil, 1)
  near:SetPoint("LEFT", 12, -5)
  near:SetSize((wide - 40) * (HERE / RANGE) ^ 0.7 + 8, 3)
  UI.Paint(near, C.good)
  local me = road:CreateTexture(nil, "ARTWORK")
  me:SetTexture(M .. "emblem")
  me:SetSize(24, 24)
  me:SetPoint("CENTER", road, "LEFT", 10, -5)
  local ones = {}
  for i = 1, 4 do
    local one = { rim = texture(road, UI.ROUND, 18, "ARTWORK", 1), icon = UI.CircleIcon(road, 15, "OVERLAY"), text = UI.Title(road, 11, C.text, "CENTER") }
    ones[i] = one
  end
  return function()
    for i, view in ipairs(ones) do
      local one = people[i]
      local on = one ~= nil and one.metres ~= nil and one.state ~= "far"
      for _, part in pairs(view) do part:SetShown(on) end
      if on then
        local x = 22 + (wide - 44) * min(1, one.metres / RANGE) ^ 0.7
        local customer = ns.Customers:Find(one.key)
        local portal = customer and ns.Portals:Get(customer.dest)
        view.icon:SetTexture(portal and ns.CityIcon(portal) or UI.UNKNOWN_ICON)
        view.rim:ClearAllPoints()
        view.icon:ClearAllPoints()
        view.text:ClearAllPoints()
        view.rim:SetPoint("CENTER", road, "LEFT", x, -5)
        view.icon:SetPoint("CENTER", road, "LEFT", x, -5)
        view.text:SetPoint("BOTTOM", road, "LEFT", x, 5)
        UI.Tint(view.rim, tint(one))
        view.text:SetText(distance(one))
        UI.Color(view.text, tint(one))
      end
    end
  end
end

-- 6. Its own round window, that goes wherever you drag it.
local function ownView()
  local disc = newDisc(ns.MainWindow:Frame(), 128, true, 11)
  disc:SetPoint("CENTER", ns.MainWindow:Frame(), "TOPLEFT", ns.small and -84 or -92, ns.small and -96 or -112)
  return disc.Update
end

local STYLES = { rows = rowsView, back = backView, side = sideView, wheel = wheelView, road = roadView, own = ownView }

function Radar.People() return people end

function Radar.Use(style)
  for name in string.gmatch(style, "%a+") do views[#views + 1] = STYLES[name]() end
end

local ticker = CreateFrame("Frame")
Radar.ticker = ticker
ticker:SetScript("OnUpdate", function(_, elapsed)
  now = now + elapsed
  if #views == 0 then return end
  measure()
  for _, view in ipairs(views) do view() end
end)
