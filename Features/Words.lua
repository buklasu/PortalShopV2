local _, ns = ...

local Heard = ns.Heard

-- Your own words for dictation. You type a word and say it three times: what
-- "My Steam Deck Gets Me" wrote down is remembered and put right from then on,
-- in the shop's fields and in that addon's own box. In Conversations the name
-- of the customer who is open is put right too. That addon also gets the names
-- of your customers for its own list, which it reads after a /reload.

local Words = ns.addon:NewModule("Words", "AceEvent-3.0")
ns.Words = Words

Words.TIMES = 3
local NAMES = 60

local known                    -- what was heard, letters only -> the word

local function store()
  ns.db.global.words = ns.db.global.words or {}
  return ns.db.global.words
end

local function build()
  known = {}
  for _, entry in ipairs(store()) do
    for _, phrase in ipairs(entry.heard) do known[Heard.Letters(phrase)] = entry.word end
  end
end

function Words.List()
  return store()
end

-- heard: what came out each time. Those that came out right teach nothing.
-- Returns how many were new.
function Words.Learn(word, heard)
  local list, entry = store(), nil
  for _, one in ipairs(list) do if Heard.Letters(one.word) == Heard.Letters(word) then entry = one end end
  local fresh, had = {}, {}
  for _, phrase in ipairs(entry and entry.heard or {}) do had[Heard.Letters(phrase)] = true end
  for _, phrase in ipairs(heard) do
    local key = Heard.Letters(phrase)
    if key ~= "" and key ~= Heard.Letters(word) and not had[key] then
      had[key] = true
      fresh[#fresh + 1] = phrase
    end
  end
  if #fresh == 0 then return 0 end
  if not entry then
    entry = { heard = {} }
    table.insert(list, 1, entry)
  end
  entry.word = word
  for _, phrase in ipairs(fresh) do entry.heard[#entry.heard + 1] = phrase end
  build()
  return #fresh
end

function Words.Forget(word)
  local list = store()
  for i = #list, 1, -1 do if list[i].word == word then table.remove(list, i) end end
  build()
end

-- Another spelling for a word that is learned already.
function Words.Rename(word, better)
  for _, entry in ipairs(store()) do if entry.word == word then entry.word = better end end
  build()
end

function Words.Fix(text, name)
  if not known then build() end
  return Heard.Fix(text, known, name and function(phrase, count) return ns.Similar.Part(phrase, name, count > 1) end)
end

function Words.FixBox(box, name)
  local text = box and box:GetText() or ""
  if text == "" then return end
  local better = Words.Fix(text, name)
  if better == text then return end
  box:SetText(better)
  box:SetCursorPosition(#better)
  if ns.Trace then pcall(ns.Trace.Add, "WORDS", text, better) end
end

-- That addon's own box, for the game's chat. In a fight its text is out of
-- reach, so it is left alone.
local hooked
local function followTheirs()
  local box = _G.WowVoiceBox
  if hooked or type(box) ~= "table" or not box.HookScript then return end
  hooked = true
  local function fix()
    if not InCombatLockdown() then Words.FixBox(box) end
  end
  box:HookScript("OnShow", fix)
  box:HookScript("OnKeyDown", function(_, pressed)
    if pressed == "F5" and IsShiftKeyDown() and IsControlKeyDown() then fix() end
  end)
end

-- Its list of names: friends, guild, group. Your latest customers go with them.
local function handNames()
  local theirs = _G.WowVoiceDB
  if type(theirs) ~= "table" or type(theirs.ctx) ~= "string" then return end
  local names = {}
  for i, talk in ipairs(ns.Talk.Everyone()) do
    if i > NAMES then break end
    if type(talk.name) == "string" and not string.find(talk.name, "[;%c]") then names[#names + 1] = talk.name end
  end
  for _, entry in ipairs(store()) do names[#names + 1] = (string.gsub(entry.word, "[;%c]", "")) end
  for _, spell in ipairs(ns.SpellSearch.Names()) do names[#names + 1] = (string.gsub(spell, "[;%c]", "")) end
  if #names > 0 then theirs.ctx = theirs.ctx .. ";" .. table.concat(names, ";") end
end

function Words:OnEnable()
  build()
  self:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    followTheirs()
    if Words.handing then return end
    -- After their own logout work: whoever registers later is called later.
    Words.handing = CreateFrame("Frame")
    Words.handing:RegisterEvent("PLAYER_LOGOUT")
    Words.handing:SetScript("OnEvent", function() pcall(handNames) end)
  end)
end
