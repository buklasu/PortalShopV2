local _, ns = ...

local UI = ns.UI
local C = UI.C

-- What moves in the wheel: three blades that shut it when there is nothing to
-- do, a spark that burns a circle round the icon while you cast a portal, water that floods the
-- icon while you make it, sparks from the ring, a coin, the seconds left.
-- The icon is the game's own and nothing touches it until you press.
-- Only pictures: nothing here casts, sells or decides anything.

local Gate = {}
ns.Gate = Gate

local M = ns.MEDIA .. "media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"

-- Sizes as shares of the wheel's own size.
local WELL = 0.74            -- the round inside of the coloured ring
local BLADES = 0.768
local EMBLEM = 0.406
local WAVE = 0.192

local FRAMES, ACROSS, DOWN = 32, 8, 4
local OPEN, SLIT, SHUT = 0, 0.9, 1
local MOVE = 0.65            -- seconds for the blades, all the way
local TURN = 230             -- degrees the bronze turns with them

local GLOW = { 0.3, 0.8, 1 }
local LOGO = { 0.85, 0.22, 0.12 }
local BRONZE = { 0.72, 0.52, 0.32 }
local RED = { 1, 0.25, 0.15 }
local PURPLE = { 0.7, 0.5, 1 }
local DRINK_SECONDS, FOOD_SECONDS = 30, 30
local DEEP = { 0.1, 0.38, 0.95 }
local BUBBLES, SPARKS, COMETS = 7, 14, 3
local EMBERS = 44
local CIRCLE = 0.329          -- where the fire runs, as a share of the wheel
local BREAK, DONE, COIN = 1.9, 0.9, 1.0

local well, tank, top, front, ring, metal
local size, unit
local cover, light, light2, core, icon
local waves, bubbles, sparks, comets = {}, {}, {}, {}
local fires, blaze, embers, head, tip = {}, {}, {}, nil, nil
local blades, emblem, flash, shock, words, drop, coin
local tag, tagText, tagLast

local now = 0
local mode, tint = "open", C.accent
local from, to, movedAt = OPEN, OPEN, nil
local angle, spin = 0, 0
local work                   -- { kind, tint, start, length } while something is made
local water, waterAt, waterCost, waterLeft, lastWater, lastSeen
local burning, burntAt, burntTint
local coinAt, doneAt, doneTint, brokeAt
local level = 0
local iconAlpha, iconX

local sin, cos, floor, max, min, exp = math.sin, math.cos, math.floor, math.max, math.min, math.exp
local TAU = math.pi * 2
local atan2 = math.atan2 or math.atan

local function moving()
  return ns.db.profile.gateMotion ~= false
end

local function ease(share)
  share = max(0, min(1, share))
  return share * share * (3 - 2 * share)
end

local function art(parent, file, layer, sublevel, width, height, add)
  local texture = parent:CreateTexture(nil, layer, nil, sublevel)
  texture:SetTexture(file)
  texture:SetSize(width, height or width)
  texture:SetPoint("CENTER")
  if add then texture:SetBlendMode("ADD") end
  return texture
end

-- Cut to the round inside of the wheel.
local function round(texture)
  if not (well.mask and texture.AddMaskTexture) then return end
  pcall(texture.AddMaskTexture, texture, well.mask)
end

local function show(texture, alpha)
  if alpha <= 0.004 then
    if texture:IsShown() then texture:Hide() end
    return
  end
  texture:SetAlpha(min(1, alpha))
  if not texture:IsShown() then texture:Show() end
end

local function buildWater()
  tank = CreateFrame("StatusBar", nil, well)
  tank:SetAllPoints(well)
  tank:SetFrameLevel(well:GetFrameLevel() + 1)
  tank:SetOrientation("VERTICAL")
  tank:SetStatusBarTexture(WHITE)
  tank:SetStatusBarColor(DEEP[1], DEEP[2], DEEP[3], 0.55)
  tank:SetMinMaxValues(0, 1)
  tank:SetValue(0)
  local fill = tank:GetStatusBarTexture()
  round(fill)
  for i = 1, 2 do
    local wave = tank:CreateTexture(nil, "ARTWORK", nil, i)
    wave:SetTexture(M .. "wave")
    wave:SetHeight(size * WAVE)
    wave:SetPoint("BOTTOMLEFT", fill, "TOPLEFT", 0, i == 1 and unit * 0.02 or 0)
    wave:SetPoint("BOTTOMRIGHT", fill, "TOPRIGHT", 0, i == 1 and unit * 0.02 or 0)
    round(wave)
    waves[i] = wave
  end
  waves[1]:SetAlpha(0.45)
  for i = 1, BUBBLES do
    bubbles[i] = art(tank, M .. "bubble", "OVERLAY", 1, unit * (0.07 + 0.03 * (i % 3)))
    bubbles[i]:Hide()
  end
  tank:Hide()
end

local function buildTop()
  for i = 1, SPARKS do
    sparks[i] = art(front, M .. "spark", "ARTWORK", 4, unit * 0.05)
  end
  words = art(top, M .. "nomana", "ARTWORK", 5, unit * 1.12, unit * 0.28)
  drop = art(top, M .. "drop", "ARTWORK", 6, unit * 0.13, unit * 0.26)
  blades = art(top, M .. "blades", "OVERLAY", 1, size * BLADES)
  emblem = art(top, M .. "emblem", "OVERLAY", 2, size * EMBLEM)
  flash = art(top, UI.ROUND, "OVERLAY", 3, size * WELL, nil, true)
  shock = art(top, M .. "shock", "OVERLAY", 4, size, nil, true)
  coin = art(top, M .. "penny", "OVERLAY", 5, unit * 0.7)
  for _, texture in ipairs({ words, drop, blades, emblem, flash, shock, coin }) do texture:Hide() end
  for _, spark in ipairs(sparks) do spark:Hide() end
end

-- The burning circle: the game's own cooldown sweep draws it as far as the cast
-- is. Three drawings of the fire change places all the time, so it flickers.
local function newFire(file, hot)
  local sweep = CreateFrame("Cooldown", nil, well, "CooldownFrameTemplate")
  if not sweep.SetSwipeTexture then return end
  sweep:SetPoint("CENTER")
  sweep:SetSize(size, size)
  sweep:SetFrameLevel(well:GetFrameLevel() + 3)
  sweep:SetSwipeTexture(M .. file)
  sweep:SetDrawEdge(false)
  sweep:SetDrawBling(false)
  sweep:SetHideCountdownNumbers(true)
  sweep:SetReverse(true)
  sweep.noCooldownCount = true
  sweep.hot = hot
  sweep:EnableMouse(false)
  sweep:Hide()
  fires[#fires + 1] = sweep
end

local function buildFire()
  for i, letter in ipairs({ "a", "b", "c" }) do
    newFire("fire" .. letter)
    newFire("hot" .. letter, true)
    -- The whole circle, for the moment after the last spark.
    blaze[i] = art(top, M .. (i == 3 and "hota" or "fire" .. letter), "ARTWORK", i, size, nil, true)
    blaze[i]:Hide()
  end
  for i = 1, EMBERS do
    embers[i] = art(front, M .. "streak", "ARTWORK", 5, unit * 0.4, nil, true)
    embers[i]:Hide()
  end
  head = art(front, UI.GLOW, "ARTWORK", 6, unit * 0.62, nil, true)
  tip = art(front, M .. "spark", "ARTWORK", 7, unit * 0.2)
  head:Hide()
  tip:Hide()
end

-- The seconds left, on a riveted plate that sits on the foot of the ring: clear
-- of the icon above it and of the mana bar below.
local function buildTag(button)
  tag = CreateFrame("Frame", nil, button)
  tag:SetSize(ns.small and 32 or 41, ns.small and 16 or 20.5)
  tag:SetPoint("CENTER", ring, "CENTER", 0, -size * 0.422)
  tag:SetFrameLevel(ring:GetFrameLevel() + 3)
  local plate = tag:CreateTexture(nil, "BACKGROUND")
  plate:SetTexture(M .. "timer")
  plate:SetAllPoints()
  tagText = UI.Title(tag, ns.small and 10 or 12, C.text, "CENTER")
  tagText:SetPoint("CENTER", 0, 0)
  tag:Hide()
end

-- The wheel's own parts, made once. The icon it gives back is the spell's.
function Gate.Build(button, wheel, wheelSize, iconSize, bronze)
  ring, metal, size, unit = wheel, bronze, wheelSize, wheelSize * 0.5485
  well = CreateFrame("Frame", nil, button)
  well:SetSize(size * WELL, size * WELL)
  well:SetPoint("CENTER", ring, "CENTER")
  well:SetFrameLevel(button:GetFrameLevel() + 1)
  if well.CreateMaskTexture then
    local mask = well:CreateMaskTexture()
    if mask then
      mask:SetTexture(UI.ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
      mask:SetAllPoints(well)
      well.mask = mask
    end
  end
  icon = UI.CircleIcon(well, iconSize, "BORDER")
  icon:SetPoint("CENTER")
  cover = art(well, UI.ROUND, "ARTWORK", 1, size * WELL)
  UI.Tint(cover, { 0.02, 0.05, 0.09 })
  light = art(well, M .. "whirl", "ARTWORK", 2, size * BLADES, nil, true)
  light2 = art(well, M .. "swirl", "ARTWORK", 3, size * BLADES, nil, true)
  core = art(well, UI.GLOW, "ARTWORK", 4, unit * 0.9, nil, true)
  UI.Tint(light, GLOW)
  UI.Tint(light2, GLOW)
  UI.Tint(core, { 0.75, 0.93, 1 })
  buildWater()
  top = CreateFrame("Frame", nil, well)
  top:SetAllPoints(well)
  top:SetFrameLevel(well:GetFrameLevel() + 2)
  ring:SetFrameLevel(well:GetFrameLevel() + 4)
  -- Over the ring and its bar: the sparks that fly off it.
  front = CreateFrame("Frame", nil, well)
  front:SetAllPoints(well)
  front:SetFrameLevel(ring:GetFrameLevel() + 2)
  buildTop()
  buildFire()
  for i = 1, COMETS do
    comets[i] = ring:CreateTexture(nil, "ARTWORK", nil, 1)
    comets[i]:SetTexture(M .. "comet")
    comets[i]:SetAllPoints()
    comets[i]:Hide()
  end
  buildTag(button)
  well:SetScript("OnUpdate", Gate.Tick)
  return icon
end

-- What the wheel shows ---------------------------------------------------------

-- "shut" for a closed shop, "slit" when nothing is due, "open" for a spell.
function Gate.Show(wanted, color)
  if not well then return end
  local target = wanted == "shut" and SHUT or wanted == "slit" and SLIT or OPEN
  if target ~= to then
    from, to = Gate.At(), target
    movedAt = moving() and now or nil
    if movedAt and from == SHUT and target == SLIT then doneAt, doneTint = now + 0.35, C.good end
  end
  mode, tint = wanted, color or tint
  if wanted ~= "open" then
    work, water = nil, nil
  end
  if not moving() then Gate.Still() end
end

function Gate.At()
  if not movedAt then return to end
  local share = ease((now - movedAt) / MOVE)
  if share >= 1 then movedAt = nil return to end
  return from + (to - from) * share
end

-- Something is being made: "portal", "water", "food" or "evoke".
function Gate.Work(kind, color, start, length)
  if not well then return end
  if not kind then
    work = nil
    return
  end
  if work and work.kind == kind and work.start == start then return end
  work = { kind = kind, tint = color, start = start or GetTime(), length = length or 3 }
end

-- "mana": as high as your mana is towards that cost. "drink": it runs out.
function Gate.Water(kind, cost, left)
  if not well then return end
  -- The wheel is painted anew all the time: the same water goes on where it was.
  if not kind then
    if water then lastWater, lastSeen = water, GetTime() end
  elseif kind ~= water and not (kind == lastWater and GetTime() - lastSeen < 0.2) then
    waterAt = GetTime()
  end
  water, waterCost, waterLeft = kind, cost, left and GetTime() + left or nil
end

function Gate.Eating(on, left)
  if on and not Gate.eating then Gate.ateAt = GetTime() end
  Gate.eating = on == true
  Gate.foodLeft = on and left and GetTime() + left or nil
end

-- A portal behind you: how long it still stands.
function Gate.Standing(left)
  Gate.standing = left and GetTime() + left or false
end

function Gate.Coin()
  if not (well and moving() and well:IsVisible()) or coinAt then return end
  coinAt = now
  -- The blades wait for it: the coin lands on them and then they open.
  if movedAt and to == OPEN and from > 0.5 and now - movedAt < 0.2 then movedAt = now + COIN * 0.85 end
end

function Gate.Done(color)
  if well and moving() and well:IsVisible() then doneAt, doneTint = now, color or tint end
end

function Gate.Broke()
  if well and moving() and well:IsVisible() then brokeAt, work = now, nil end
end

-- Drawing ----------------------------------------------------------------------

local function drawBlades(close)
  local frame = floor(close * (FRAMES - 1) + 0.5)
  if frame <= 0 then
    show(blades, 0)
  else
    local column, row = frame % ACROSS, floor(frame / ACROSS)
    blades:SetTexCoord(column / ACROSS, (column + 1) / ACROSS, row / DOWN, (row + 1) / DOWN)
    show(blades, 1)
  end
  show(emblem, ease((close - 0.95) / 0.05))
end

local function drawLight(close)
  local share = ease((close - 0.25) / 0.45)
  local breath = 0.7 + 0.3 * sin(now * 2.4)
  show(cover, share)
  show(light, share * 0.95)
  show(light2, share * 0.5)
  show(core, share * breath)
  light:SetRotation(now * 1.4)
  light2:SetRotation(now * 1.2)
end

-- The same number for the same spark every time, 0 to 1.
local function chance(i, salt)
  local value = sin(i * 12.9898 + salt * 78.233) * 43758.5453
  return value - floor(value)
end

local function lightFire(on)
  for _, sweep in ipairs(fires) do
    if on then
      local color = sweep.hot and UI.Lighten(on.tint, 0.78) or on.tint
      sweep:SetSwipeColor(color[1], color[2], color[3], 1)
      sweep:SetCooldown(on.start, on.length)
      sweep:Show()
    else
      sweep:Hide()
    end
  end
end

-- A spark that left the circle some time ago, on its way out or in.
local function drawEmber(i, texture, share, color)
  local life = 0.4 + 0.45 * chance(i, 1)
  local way = (now / life + chance(i, 2)) % 1
  local born = share - way * life / work.length
  if i % 4 == 0 then born = share * chance(i, 3) end
  if born <= 0 or share >= 1 then return show(texture, 0) end
  local turn = born * TAU - math.pi / 2
  local x, y = cos(turn), -sin(turn)
  local side = chance(i, 4)
  local out = side > 0.4 and 0.6 or -0.45
  local far = (0.14 + 0.30 * chance(i, 5)) * size
  local along = 0.35 + 0.75 * side
  -- Thrown out of the circle and a little back along it, then it falls.
  local dx, dy = x * out - sin(turn) * -along, y * out + cos(turn) * along
  local px = x * CIRCLE * size + dx * far * way
  local py = y * CIRCLE * size + dy * far * way - 0.07 * size * way * way
  texture:SetPoint("CENTER", px, py)
  texture:SetRotation(atan2(dy * far - 0.14 * size * way, dx * far))
  local long = unit * (0.30 + 0.20 * chance(i, 6)) * (1 - 0.45 * way)
  texture:SetSize(long, long)
  UI.Tint(texture, color)
  show(texture, min(1, (1 - way) * 1.7))
end

local function drawPortal(share)
  local on = work and work.kind == "portal" and work or nil
  if on ~= burning then
    if on then
      burntAt = nil
    elseif not brokeAt and not burntAt and mode == "open" then
      burntAt, burntTint = now, burning.tint
    end
    burning = on
    lightFire(on)
  end
  if on and share >= 1 and burntAt == nil then burntAt, burntTint = now, on.tint end
  if not on or share >= 1 then
    show(head, 0)
    show(tip, 0)
    for _, ember in ipairs(embers) do show(ember, 0) end
  else
    for i, sweep in ipairs(fires) do
      local beat = 0.5 + 0.5 * sin(now * 9 + floor((i - 1) / 2) * TAU / 3)
      sweep:SetAlpha(0.25 + 0.75 * beat)
    end
    local pale = UI.Lighten(on.tint, 0.6)
    for i, ember in ipairs(embers) do drawEmber(i, ember, share, pale) end
    local turn = share * TAU - math.pi / 2
    local x, y = cos(turn) * CIRCLE * size, -sin(turn) * CIRCLE * size
    local beat = 1 + 0.14 * sin(now * 31) + 0.08 * sin(now * 47)
    head:SetPoint("CENTER", x, y)
    head:SetSize(unit * 0.72 * beat, unit * 0.72 * beat)
    UI.Tint(head, on.tint)
    show(head, 1)
    tip:SetPoint("CENTER", x, y)
    tip:SetSize(unit * 0.21 * beat, unit * 0.21 * beat)
    UI.Tint(tip, UI.Lighten(on.tint, 0.88))
    show(tip, 1)
  end
  -- The circle is closed: it flares up once and goes out.
  local since = burntAt and now - burntAt
  local left = since and since < 0.8 and 1 - ease(since / 0.8) or 0
  for i, ring in ipairs(blaze) do
    if left > 0 then UI.Tint(ring, i == 3 and UI.Lighten(burntTint, 0.78) or burntTint) end
    show(ring, left)
  end
  if left <= 0 and not on then burntAt = nil end
end

local function drawWater(share)
  local wanted
  if work and work.kind == "water" then wanted = share
  elseif water == "drink" then
    wanted = waterLeft and (waterLeft - GetTime()) / DRINK_SECONDS or 1 - (GetTime() - waterAt) / DRINK_SECONDS
    wanted = max(0, min(1, wanted))
  end
  local mana = water == "mana" and waterCost ~= nil and not work
  if not wanted and not mana then
    if tank:IsShown() then tank:Hide() end
    show(words, 0)
    show(drop, 0)
    return
  end
  tank:Show()
  local half = size * WELL / 2
  if mana then
    -- The game fills this one: it never tells an addon how much mana there is.
    tank:SetMinMaxValues(0, waterCost)
    tank:SetValue(UnitPower("player", 0))
    for _, bubble in ipairs(bubbles) do show(bubble, 0) end
  else
    level = wanted
    tank:SetMinMaxValues(0, 1)
    tank:SetValue(level * 1.02)
    local surface = -half + level * 2 * half
    for i, bubble in ipairs(bubbles) do
      local way = (now * (0.38 + 0.05 * (i % 4)) + i * 0.37) % 1
      local x, y = sin(i * 2.4) * unit * 0.42 + sin(now * 4 + i) * unit * 0.03, -half * 0.8 + way * 2 * half * 0.9
      if y > surface - unit * 0.04 then show(bubble, 0) else
        bubble:SetPoint("CENTER", x, y)
        show(bubble, 0.85)
      end
    end
  end
  for i, wave in ipairs(waves) do
    local shift = (now * (i == 1 and -0.13 or 0.17)) % 1 * 0.5
    wave:SetTexCoord(shift, shift + 0.5, 0, 1)
  end
  if not mana then
    show(words, 0)
    show(drop, 0)
    return
  end
  -- The last drops, and the words rocking under them.
  local beat = 1.15
  local fall = (now % beat) / beat
  if fall < 0.35 then
    drop:SetSize(unit * 0.13 * ease(fall / 0.35) + 0.1, unit * 0.26 * ease(fall / 0.35) + 0.1)
    drop:SetPoint("CENTER", 0, half * 0.72)
    show(drop, 1)
  elseif fall < 0.8 then
    local way = (fall - 0.35) / 0.45
    drop:SetPoint("CENTER", 0, half * 0.72 - way * way * half * 1.0)
    show(drop, 1 - ease((way - 0.8) / 0.2))
  else
    show(drop, 0)
  end
  local since = (now - 0.75 * beat) % beat
  local kick = exp(-since * 5) * sin(since * 18)
  words:SetPoint("CENTER", 0, -unit * 0.2 + unit * (0.014 * sin(now * 2.6) - 0.035 * kick))
  words:SetRotation(math.rad(3.5 * sin(now * 1.9) + 5 * kick))
  show(words, 1)
end

local function spark(i, x, y, alpha, scale, color)
  local texture = sparks[i]
  texture:SetPoint("CENTER", x * unit, y * unit)
  texture:SetSize(unit * 0.07 * scale, unit * 0.07 * scale)
  UI.Tint(texture, color)
  show(texture, alpha)
end

-- Food: the sparks fly off the ring where the bar is just now.
local function drawSparks(share, broke)
  local food = work and work.kind == "food" and share < 1
  local at = TAU * share - math.pi / 2
  local rim = size * 0.39 / unit
  for i = 1, SPARKS do
    if broke and broke < 0.6 then
      local way = 0.5 + 0.6 * broke
      spark(i, way * cos(i * 0.449), way * sin(i * 0.449) - 0.5 * broke * broke, 1 - broke * 1.7, 1.3, { 1, 0.55, 0.3 })
    elseif food and i == 1 then
      spark(i, rim * cos(at), -rim * sin(at), 1, 3.2 + 0.5 * sin(now * 23), { 1, 0.86, 0.5 })
    elseif food then
      local way = (now * 1.7 + i * 0.194) % 1
      local turn = at - way * 0.55 + sin(i * 7.1) * 0.22
      local far = rim * (1.1 + 0.34 * way * (0.5 + 0.5 * math.abs(sin(i * 3.3))))
      spark(i, far * cos(turn), -far * sin(turn) - 0.2 * way * way, (1 - way) ^ 1.2, 1.7 - way, { 1, 0.7, 0.25 })
    else
      show(sparks[i], 0)
    end
  end
end

-- Bright tails running along the coloured ring: one while there is nothing to
-- do, three red ones on a closed shop.
local function drawComets(close)
  local many, color, speed, alpha = 0, BRONZE, 1.3, 0.75
  if work and work.kind == "evoke" then
    many, color, speed, alpha = 3, PURPLE, 4.2, 1
  elseif Gate.eating and mode == "open" then
    many, color, speed, alpha = 3, C.good, 3, 1
  elseif close > 0.5 and mode == "shut" then
    many, color, speed = 3, LOGO, 1.2
  elseif close > 0.5 and not Gate.standing then
    many = 1
  end
  for i, comet in ipairs(comets) do
    if i > many then show(comet, 0) else
      UI.Tint(comet, color)
      comet:SetRotation(-now * speed - (i - 1) * TAU / many)
      show(comet, alpha)
    end
  end
end

local function drawBursts(broke)
  local glow = 0
  local color = doneTint or tint
  local since = doneAt and now - doneAt
  if since and since > DONE then doneAt, since = nil, nil end
  if since and since >= 0 then
    shock:SetSize(size * (1.0 + 0.75 * since / DONE), size * (1.0 + 0.75 * since / DONE))
    UI.Tint(shock, color)
    show(shock, (1 - since / DONE) * 0.9)
    glow = exp(-since * 6) * 0.75
  else
    show(shock, 0)
  end
  if coinAt then
    local fly = (now - coinAt) / COIN
    if fly >= 1 then
      coinAt = nil
      doneAt, doneTint = now, C.gold
      show(coin, 0)
    else
      local big = unit * 0.72 * (1.25 - 0.45 * fly)
      coin:SetSize(max(1, big * math.abs(cos(fly * 9.4))), big)
      coin:SetPoint("CENTER", 0, unit * 1.05 * (1 - fly * fly))
      show(coin, 1)
    end
  end
  if broke then color, glow = RED, max(glow, exp(-broke * 3) * 0.7) end
  UI.Tint(flash, color)
  show(flash, glow)
end

-- The icon itself: grey without mana or after a broken cast, and it shakes then.
local function drawIcon(broke)
  local x = broke and unit * 0.05 * sin(broke * 55) * exp(-broke * 5) or 0
  if x ~= iconX then
    iconX = x
    icon:SetPoint("CENTER", x, 0)
  end
  if broke or Gate.wasBroke then
    local red = broke and 1 - ease((broke - 1.1) / 0.7) or 0
    icon:SetVertexColor(1, 1 - 0.65 * red, 1 - 0.72 * red)
    iconAlpha = nil
  end
  Gate.wasBroke = broke ~= nil
  local alpha = water == "mana" and 0.6 or Gate.faded and 0.45 or 1
  if alpha ~= iconAlpha then
    iconAlpha = alpha
    icon:SetAlpha(alpha)
  end
end

-- Tenths for a cast, whole seconds for whatever takes longer.
local function drawTag(close)
  local ends = work and work.start + work.length
    or water == "drink" and (waterLeft or waterAt + DRINK_SECONDS)
    or Gate.eating and mode == "open" and (Gate.foodLeft or Gate.ateAt + FOOD_SECONDS)
    or close > 0.5 and Gate.standing or nil
  local left = ends and ends - GetTime() or 0
  if left <= 0.05 then
    if tag:IsShown() then tag:Hide() end
    tagLast = nil
    return
  end
  local text = left < 10 and work and string.format("%.1f", left) or tostring(math.ceil(left))
  if text ~= tagLast then
    tagLast = text
    tagText:SetText(text)
  end
  if not tag:IsShown() then tag:Show() end
end

function Gate.Tick(_, elapsed)
  drawTag(Gate.At())
  if not moving() then return end
  now = now + min(0.1, elapsed)
  local close = Gate.At()
  local share = work and max(0, min(1, (GetTime() - work.start) / work.length)) or 0
  if work and GetTime() > work.start + work.length + 0.6 then work = nil end
  local broke = brokeAt and now - brokeAt
  if broke and broke > BREAK then brokeAt, broke = nil, nil end
  local kind = work and work.kind
  drawBlades(close)
  drawLight(close)
  drawPortal(share)
  drawWater(share)
  drawSparks(share, broke)
  drawComets(close)
  drawBursts(broke)
  drawIcon(broke)
  -- The bronze: slow when idle, fast while you cast, and it turns with the blades.
  local wanted = kind and 170 or close > 0.5 and 8 or water == "drink" and 14 or 0
  spin = spin + (wanted - spin) * min(1, elapsed * 3)
  angle = angle + spin * min(0.1, elapsed)
  if metal then
    local jolt = broke and 6 * sin(broke * 55) * exp(-broke * 5) or 0
    metal:SetRotation(-math.rad((angle + TURN * (1 - close) + jolt) % 360))
  end
end

-- Without motion: the blades stand where they belong, and nothing else.
function Gate.Still()
  movedAt, work, coinAt, doneAt, brokeAt = nil, nil, nil, nil, nil
  drawBlades(to)
  local shut = to > 0.5 and 1 or 0
  show(cover, shut)
  show(light, shut * 0.95)
  show(light2, 0)
  show(core, shut)
  for _, texture in ipairs({ words, drop, flash, shock, coin }) do show(texture, 0) end
  for _, list in ipairs({ sparks, comets, bubbles }) do
    for _, texture in ipairs(list) do show(texture, 0) end
  end
  for _, list in ipairs({ embers, blaze }) do
    for _, texture in ipairs(list) do show(texture, 0) end
  end
  show(head, 0)
  show(tip, 0)
  burning, burntAt = nil, nil
  lightFire(nil)
  tank:Hide()
  icon:SetPoint("CENTER", 0, 0)
  icon:SetAlpha(Gate.faded and 0.45 or 1)
  iconAlpha = nil
end
