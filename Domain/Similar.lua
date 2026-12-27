local _, ns = ...

-- Finds a name from a part of it, from a typo, or from what dictation heard:
-- "hoiks mac dead" is Hoix Mcdead. Pure text, nothing of the game.
local Similar = {}
ns.Similar = Similar

local SOUNDS = { { "ph", "f" }, { "ck", "k" }, { "x", "ks" }, { "qu", "kw" }, { "c", "k" }, { "q", "k" }, { "y", "i" }, { "w", "v" }, { "z", "s" } }

local function letters(text)
  return (string.gsub(string.lower(text), "[%s%p%d]", ""))
end

local function sound(text)
  text = letters(text)
  for _, pair in ipairs(SOUNDS) do text = string.gsub(text, pair[1], pair[2]) end
  return (string.gsub(text, "(.)%1+", "%1"))
end

-- The fewest changes that turn a into some start of b, or all of it.
local function changes(a, b, whole)
  local row = {}
  for j = 0, #b do row[j] = j end
  for i = 1, #a do
    local corner = row[0]
    row[0] = i
    for j = 1, #b do
      local kept = row[j]
      local same = string.byte(a, i) == string.byte(b, j) and 0 or 1
      row[j] = math.min(kept + 1, row[j - 1] + 1, corner + same)
      corner = kept
    end
  end
  if whole then return row[#b] end
  local best = row[0]
  for j = 1, #b do best = math.min(best, row[j]) end
  return best
end

-- 0 is a hit as written, more is further off, nil is someone else.
function Similar.Score(wanted, name)
  local a, b = letters(wanted), letters(name)
  if a == "" then return 0 end
  local at = string.find(b, a, 1, true)
  if at then return at == 1 and 0 or 0.5 end
  a = sound(wanted)
  if #a < 3 then return nil end
  local best
  local first, last = string.match(name, "^(%S+)%s+(.+)$")
  for _, part in ipairs({ name, last or name, first or name }) do
    local off = changes(a, sound(part), false)
    best = best and math.min(best, off) or off
  end
  return best <= math.floor(#a * 0.28 + 0.4) and 1 + best or nil
end

-- The part of a name that this sounds like, spelled as in the name. Strict:
-- one slip in four letters, the same first letter, and no names shorter than
-- that. Two words together can only be the whole name.
function Similar.Part(phrase, name, whole)
  local a = sound(phrase)
  if #a < 4 then return nil end
  local parts = { whole and name or nil }
  if not whole then for part in string.gmatch(name, "%S+") do parts[#parts + 1] = part end end
  local best, meant
  for _, part in ipairs(parts) do
    local b = sound(part)
    if #b >= 4 and math.abs(#a - #b) <= 2 and string.lower(string.sub(phrase, 1, 1)) == string.lower(string.sub(part, 1, 1)) then
      local off = changes(a, b, true)
      if off <= math.floor(#b / (whole and 6 or 4)) and (not best or off < best) then best, meant = off, part end
    end
  end
  return meant
end

-- How far two sounds are from each other, 0 the same, 1 nothing in common.
local function apart(a, b)
  return changes(a, b, true) / math.max(#a, #b, 1)
end

local function offThing(a, name)
  local b = sound(name)
  if string.find(b, a, 1, true) then return 0.3 * (1 - #a / #b) end
  local off = apart(a, b)
  -- Only a part was said: "blizard" of a longer name.
  if #a >= 4 and #a < #b then off = math.min(off, 0.15 + changes(a, b, false) / #a) end
  return off
end

-- A person is called by the whole name, the first or the last.
local function offPerson(a, name)
  local off = apart(a, sound(name))
  local extra = 0
  for part in string.gmatch(name, "%S+") do
    local b = sound(part)
    if #a >= 3 and string.sub(b, 1, #a) == a then off = math.min(off, extra + 0.3 * (1 - #a / #b)) end
    if #b >= 3 then off = math.min(off, extra + apart(a, b)) end
    extra = 0.04
  end
  return off
end

-- The entries of a list that what was heard could be, the likeliest first.
-- Here only the list counts: a plain word is never taken for a plain word.
function Similar.Rank(phrase, list, most, people)
  local a = sound(phrase)
  local found = {}
  if #a < 2 then return found end
  for i, entry in ipairs(list) do
    local off = (people and offPerson or offThing)(a, entry.name)
    if off <= 0.5 then found[#found + 1] = { name = entry.name, icon = entry.icon, tag = entry.tag, off = off, at = i } end
  end
  table.sort(found, function(x, y)
    if x.off ~= y.off then return x.off < y.off end
    return x.at < y.at
  end)
  for i = #found, (most or 5) + 1, -1 do found[i] = nil end
  return found
end
