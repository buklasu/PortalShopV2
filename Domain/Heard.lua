local _, ns = ...

-- Puts right what dictation writes down wrong, from what it wrote when you
-- taught it a word. Pure text, nothing of the game.
local Heard = {}
ns.Heard = Heard

local LONGEST = 3

-- Everyday words. One of these stands for your word only when it is all you
-- said, or next to a word of the game: "first" stays in "I was first".
local EVERYDAY = {}
for word in string.gmatch([[a about above across after again against ago ahead all almost alone along already also although always am an and
another any anyone anything are area around as ask at away back bad be because been before behind being best better between big bit both bring
broke broken brother but buy by call came can care case cast catch chance change check city class clear close cold come cool cost could course
cross cut day dead deal did different do does doing done door down draw drink drop during each early easy eat either else end enough even ever
every everyone everything face fact fall far fast feel few find fine finish fire first five follow food for force forest forget form found four
free fresh friend friends from front frost froze frozen fruit full fun game gave get getting give go goes going gold gone good got great green
ground group guess had half hand happen hard has have he head hear heard heart hello help her here hey hi high him his hold home hope horse hot
hour house how i idea if in inside into is it its just keep kill kind knew know land large last late later least leave left less let life light
like line list little live long look lost lot love low made make man many may maybe me mean meet might mind mine minute miss money month moon
more most move much must my name near need never new next nice night no none nor not nothing now of off offer often oh ok okay old on once one
only open or order other our out over own part party past pay people place plan play please point power price probably problem put quick quite
raid rather reach read ready real really red rest right road rock room round run safe said same save saw say second see seem sell send sent set
she short should show side since sir six slow small so sold some someone something soon sorry sound speak spell stand star start stay step still
stone stop strong such sure take talk team tell ten than thank thanks that the their them then there these they thing things think this those
though thought three through time to today together told tomorrow tonight too took top toward town trade tree true trust try turn two under
until up upon us use very wait walk want war warm was watch water way we week well went were what when where which while white who whole why will
wind wish with without woman word work world would wow wrong year yes yet you your]], "%a+") do EVERYDAY[word] = true end

local GAME = {}
for word in string.gmatch([[mage priest warlock druid rogue warrior hunter shaman paladin bolt nova armor ward resist resistance spec talent talents
build gear dmg damage staff wand blizzard arcane fire shadow nature holy portal portals teleport raid dungeon tank healer dps boss loot set tier
robe ring trinket enchant potion flask scroll rune spell spells shield totem pet mount quest guild undercity orgrimmar thunder bluff]], "%a+") do GAME[word] = true end

local function letters(text)
  return (string.gsub(string.lower(text), "[%s%p]", ""))
end
Heard.Letters = letters

function Heard.Everyday(phrase)
  return EVERYDAY[letters(phrase)] == true
end

local function split(text)
  local words, at = {}, 1
  while true do
    local from, to = string.find(text, "%S+", at)
    if not from then return words end
    -- The word itself, without what stands before and after it.
    local lead, core, tail = string.match(string.sub(text, from, to), "^(%p*)(.-)(%p*)$")
    words[#words + 1] = { lead = lead, core = core, tail = tail }
    at = to + 1
  end
end

local function joined(words, from, count)
  local parts = {}
  for i = from, from + count - 1 do parts[#parts + 1] = words[i].core end
  return letters(table.concat(parts))
end

local function fits(words, from, count)
  if count == #words then return true end
  local before, last, after = words[from - 1], words[from + count - 1], words[from + count]
  if before and before.tail == "" and GAME[letters(before.core)] then return true end
  return after ~= nil and last.tail == "" and GAME[letters(after.core)] == true
end

-- known: what was heard (letters only) -> the word you meant.
-- guess: may give a better spelling of one or two words, nil for none.
function Heard.Fix(text, known, guess)
  local words, out, i, changed = split(text), {}, 1, false
  while i <= #words do
    local took
    for count = math.min(LONGEST, #words - i + 1), 1, -1 do
      local phrase = joined(words, i, count)
      local meant = known[phrase]
      if meant and EVERYDAY[phrase] and not fits(words, i, count) then meant = nil end
      if not meant and guess and phrase ~= "" and not (count == 1 and EVERYDAY[phrase]) then meant = guess(phrase, count) end
      if meant and letters(meant) ~= phrase then
        out[#out + 1] = words[i].lead .. meant .. words[i + count - 1].tail
        took, changed = count, true
        break
      end
    end
    if not took then
      out[#out + 1] = words[i].lead .. words[i].core .. words[i].tail
      took = 1
    end
    i = i + took
  end
  return changed and table.concat(out, " ") or text
end
