local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

-- Dictating into the game's own fields. In the spellbook it can only be a spell
-- of yours, in the letter's "To" only someone you know, in the bags only what is
-- in them: what was heard is held against that list and nothing else. The
-- likeliest goes in, the next ones wait under the field, and the one you pick
-- there is remembered for what was heard. Everywhere else your own words
-- (My words) are put right.

local Fields = ns.addon:NewModule("Fields", "AceEvent-3.0")
ns.Fields = Fields

local MOST = 5
local BOOKS = { "spellbook", "playerspells", "classtalent" }
local BAGS = { "bagsearch", "banksearch", "bagitemsearch", "bagnon", "euibags", "bankframe", "containerframe" }
local SHOPS = { "auction" }
local PEOPLE = { SendMailNameEditBox = true, AddFriendNameEditBox = true }

local names, icons = {}, {}
local known = false
local panel

local function add(name, icon)
  name = ns.Text(name)
  if not name or name == "" or icons[name] ~= nil then return end
  names[#names + 1] = name
  icons[name] = icon or false
end

local function readBook()
  names, icons = {}, {}
  local book = C_SpellBook
  local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
  if book and book.GetNumSpellBookSkillLines and bank ~= nil then
    for i = 1, ns.Number(book.GetNumSpellBookSkillLines()) or 0 do
      local line = book.GetSpellBookSkillLineInfo(i)
      for slot = line and line.itemIndexOffset + 1 or 1, line and line.itemIndexOffset + line.numSpellBookItems or 0 do
        local ok, name = pcall(book.GetSpellBookItemName, slot, bank)
        local okIcon, icon = pcall(book.GetSpellBookItemTexture, slot, bank)
        if ok then add(name, okIcon and icon) end
      end
    end
  elseif GetNumSpellTabs and GetSpellBookItemName then
    for i = 1, GetNumSpellTabs() do
      local _, _, offset, count = GetSpellTabInfo(i)
      for slot = offset + 1, offset + count do
        local ok, name = pcall(GetSpellBookItemName, slot, "spell")
        add(ok and name, GetSpellBookItemTexture and GetSpellBookItemTexture(slot, "spell"))
      end
    end
  end
  known = #names > 0
end

function Fields.Spells()
  if not known then pcall(readBook) end
  return names
end

-- Lists: entries of { name, icon or false, what they are }.
local function spells()
  local list = {}
  for i, name in ipairs(Fields.Spells()) do list[i] = { name = name, icon = icons[name] or false } end
  return list
end

local function items()
  local list, had = {}, {}
  local bags = C_Container
  if not bags or not bags.GetContainerNumSlots then return list end
  for bag = 0, 5 do
    for slot = 1, ns.Number(bags.GetContainerNumSlots(bag)) or 0 do
      local link = ns.Text(bags.GetContainerItemLink(bag, slot))
      local name = link and string.match(link, "%[(.-)%]")
      if name and not had[name] then
        had[name] = true
        local info = bags.GetContainerItemInfo and bags.GetContainerItemInfo(bag, slot)
        list[#list + 1] = { name = name, icon = info and info.iconFileID or false }
      end
    end
  end
  return list
end

-- You on other characters, friends, their alts, the guild, your customers.
local function people()
  local list, had = {}, {}
  local me = ns.UnitFullName("player")
  if me then had[ns.Key(me)] = true end
  local function add(name, tag)
    name = ns.Text(name)
    if not name or name == "" or had[ns.Key(name)] then return end
    had[ns.Key(name)] = true
    list[#list + 1] = { name = name, tag = tag }
  end
  for name in pairs(type(PortalShopV2DB) == "table" and PortalShopV2DB.profileKeys or {}) do
    add(string.match(name, "^(.-) %- .+$") or name, L["you"])
  end
  for _, name in ipairs(ns.Free.Names()) do add(name, L["friend"]) end
  for _, name in ipairs(ns.Alts.Names()) do add(name, L["alt"]) end
  for _, name in ipairs(ns.Free.GuildNames()) do add(name, L["guild"]) end
  for _, talk in ipairs(ns.Talk.Everyone()) do add(talk.name, L["customer"]) end
  -- Taught by you: that is someone or something you say often.
  for _, entry in ipairs(ns.Words.List()) do add(entry.word, L["your word"]) end
  return list
end

-- sure: how close it must be to go in by itself, below 0 it never does.
local KINDS = {
  spells = { list = spells, title = L["Your spells"], sure = 0.42 },
  people = { list = people, title = L["Who do you mean?"], sure = 0.34, people = true },
  bags = { list = items, title = L["In your bags"], sure = 0.42, part = true },
  shop = { list = items, title = L["In your bags"], sure = -1 },
}

local function put(box, name)
  box:SetText(name)
  if box.SetCursorPosition then box:SetCursorPosition(#name) end
end

local function hide()
  if panel then panel:Hide() end
end

local function picks()
  ns.db.global.picks = ns.db.global.picks or {}
  return ns.db.global.picks
end

local function build()
  panel = CreateFrame("Frame", "PortalShopV2Fields", UIParent)
  panel:SetFrameStrata("TOOLTIP")
  panel:SetWidth(260)
  panel:EnableMouse(true)
  panel:SetClampedToScreen(true)
  UI.Window(panel)
  panel.title = UI.Title(panel, 11, C.dim)
  panel.title:SetPoint("TOPLEFT", 14, -12)
  panel.rows = {}
  for i = 1, MOST do
    local row = CreateFrame("Button", nil, panel)
    row:SetSize(236, 28)
    row:SetPoint("TOPLEFT", 12, -28 - (i - 1) * 29)
    row.bg = UI.Box(row)
    UI.Hover(row, row.bg, C.surface, UI.Lighten(C.surface, 0.1))
    row.icon = UI.Icon(row, 22)
    row.icon:SetPoint("LEFT", 3, 0)
    row.label = UI.Title(row, 14, C.text)
    row.tag = UI.Label(row, 12, C.dim, nil, "RIGHT")
    row.tag:SetPoint("RIGHT", -8, 0)
    row:SetScript("OnClick", function()
      picks()[panel.heard] = row.name
      put(panel.box, row.name)
      hide()
    end)
    panel.rows[i] = row
  end
end

local function offer(box, kind, heard, found)
  if #found == 0 or #found == 1 and box:GetText() == found[1].name then return hide() end
  if not panel then build() end
  panel.box, panel.heard = box, heard
  panel.title:SetText(UI.Upper(kind.title))
  for i, row in ipairs(panel.rows) do
    local one = found[i]
    row:SetShown(one ~= nil)
    if one then
      row.name = one.name
      row.label:SetText(one.name)
      UI.Color(row.label, i == 1 and C.gold or C.text)
      row.icon:SetShown(one.icon ~= nil)
      if one.icon ~= nil then row.icon:SetTexture(one.icon or UI.UNKNOWN_ICON) end
      row.label:SetPoint("LEFT", one.icon ~= nil and 32 or 10, 0)
      row.tag:SetText(one.tag or "")
    end
  end
  panel:SetHeight(40 + #found * 29)
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -6)
  panel:Show()
end

-- What was said is in the box: which one of the list is it?
local function heardIn(box, kind)
  local text = box:GetText() or ""
  if text == "" then return hide() end
  local list = kind.list()
  local heard = ns.Heard.Letters(text)
  -- "Water", "scroll": in the bags that is a word to search by, and shows all
  -- that have it. It stays as said, without the full stop.
  if kind.part then
    local word = string.gsub(text, "^[%s%p]*(.-)[%s%p]*$", "%1")
    local with = {}
    for _, one in ipairs(list) do
      if #word >= 2 and string.find(string.lower(one.name), string.lower(word), 1, true) then with[#with + 1] = one end
    end
    if #with > 0 then
      put(box, word)
      if ns.Trace then pcall(ns.Trace.Add, "FIELD", text, word, #with) end
      for i = #with, MOST + 1, -1 do with[i] = nil end
      return offer(box, kind, heard, with)
    end
  end
  local found = ns.Similar.Rank(ns.Words.Fix(text), list, MOST, kind.people)
  -- Picked by you for these very words before.
  local mine = picks()[heard]
  if mine then
    for i = #found, 1, -1 do if found[i].name == mine then table.remove(found, i) end end
    for _, one in ipairs(list) do
      if one.name == mine then
        table.insert(found, 1, { name = mine, icon = one.icon, tag = one.tag, off = 0 })
        found[MOST + 1] = nil
        break
      end
    end
  end
  local best = found[1]
  if ns.Trace then pcall(ns.Trace.Add, "FIELD", text, best and best.name or "-") end
  if best and best.off <= kind.sure then put(box, best.name) else ns.Words.FixBox(box) end
  offer(box, kind, heard, found)
end

local function matches(name, parts)
  for _, part in ipairs(parts) do if string.find(name, part, 1, true) then return true end end
  return false
end

-- nil: not ours to touch. false: any text, only your own words are put right.
local function kindOf(box)
  local frame, whole = box, ""
  for _ = 1, 8 do
    if type(frame) ~= "table" or not frame.GetName then break end
    local name = frame:GetName()
    if name then
      if PEOPLE[name] then return KINDS.people end
      -- That addon looks after its own box, the game's chat is left alone.
      if string.find(name, "^WowVoice") or string.find(name, "^ChatFrame") then return nil end
      whole = whole .. " " .. string.gsub(string.lower(name), "_", "")
    end
    frame = frame.GetParent and frame:GetParent()
  end
  if matches(whole, BOOKS) then return KINDS.spells end
  if matches(whole, SHOPS) then return KINDS.shop end
  if matches(whole, BAGS) then return KINDS.bags end
  return false
end

local passed = setmetatable({}, { __mode = "k" })

local function meet(box)
  if passed[box] then return end
  local kind = kindOf(box)
  if kind == nil then
    passed[box] = true
    return
  end
  ns.Ear.Hang(box, function(key)
    ns.Ear.Show(box, key)
    if InCombatLockdown() then return end
    if key == "F10" then
      -- One name, not a sentence: said again, it takes the place of the last.
      if kind then box:HighlightText() end
      if WowVoiceIndicator then WowVoiceIndicator:Hide() end
      hide()
    elseif key == "F5" or key == "F6" or key == "F9" then
      if not kind then return ns.Words.FixBox(box) end
      -- The app says "sent" a little after "written": the same words once.
      if box:GetText() == box.portalShopPut then return end
      heardIn(box, kind)
      box.portalShopPut = box:GetText()
    end
  end)
  box:HookScript("OnHide", hide)
  box:HookScript("OnEditFocusLost", function() ns.Ear.Show(box) end)
end

function Fields:OnEnable()
  self:RegisterEvent("SPELLS_CHANGED", function() known = false end)
  ns.Ear.OnFocus(meet)
end
