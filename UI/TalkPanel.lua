local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Customers = ns.Customers

local TalkPanel = ns.addon:NewModule("TalkPanel", "AceEvent-3.0")
ns.TalkPanel = TalkPanel

-- Slides out of the right edge of the main window: one row per customer on the
-- left, the whole conversation with the one you pick on the right, and a box
-- to answer them yourself.

local WIDTH = 484
local GAP = 14
local PAD = 12
local TOP = 107
local LIST_WIDTH = 184
local ROW_HEIGHT = 40
local ROW_GAP = 4
local CHAT_X = PAD + LIST_WIDTH + 10
local CHAT_WIDTH = WIDTH - CHAT_X - PAD - 6
local BUBBLE_MAX = CHAT_WIDTH - 40
local BUBBLE_PAD = 7
local META_HEIGHT = 13
local LINE_GAP = 6
local INPUT_HEIGHT = 26
local QUICK_HEIGHT = 38
local BOTTOM = PAD + QUICK_HEIGHT + 6 + INPUT_HEIGHT + 8
local TAB_WIDTH, TAB_HEIGHT = 14, 64
local PULSE_TIME = 0.9
local SCROLL_STEP = 40

local FILTERS = {
  { key = "all", text = L["All"] },
  { key = "portal", text = L["Portals"] },
  { key = "supply", text = L["Water"] },
  { key = "history", text = L["History"] },
  { key = "bad", text = L["My bad"] },
}

local WHO = {
  them = { fill = C.surface, edge = C.dim, tag = nil },
  auto = { fill = { 0.07, 0.15, 0.25 }, edge = C.accent, tag = L["auto"] },
  me = { fill = { 0.16, 0.13, 0.05 }, edge = C.gold, tag = L["you"] },
}
local VIA = { party = L["party"], say = L["say"], chat = L["chat"] }

local QUICK_LINES = 1

-- Deck view: no list, the column on the right is the list. It stands at the
-- bottom left of it and always shows the current customer.
local DECK_HEIGHT = 220
local TEXT_SIZE = 14
local function shrink()
  PAD, GAP, TOP, LIST_WIDTH, WIDTH = 10, 0, 14, 0, 424
  CHAT_X, CHAT_WIDTH = PAD, WIDTH - PAD * 2
  BUBBLE_MAX = CHAT_WIDTH - 24
  BUBBLE_PAD, META_HEIGHT, LINE_GAP = 6, 0, 3
  TEXT_SIZE = 18
  QUICK_HEIGHT, QUICK_LINES, INPUT_HEIGHT = 30, 1, 32
  BOTTOM = PAD + QUICK_HEIGHT + 6 + INPUT_HEIGHT + 6
end

local panel, tab, list, history, field
local rows, bubbles
local filter, selected = "all", nil
local picked, replying = nil, false
local showing, choosing        -- on the panel now; who you are unblocking
local live                     -- who was open before you went to the history
local pending = false

-- Old conversations are on show, not the ones of now.
local function looking()
  return filter == "history" or filter == "bad"
end

function TalkPanel.Reviewing()
  if ns.small then return TalkPanel.past ~= nil and TalkPanel.bad == true end
  return filter == "bad"
end

local function profile()
  return ns.db.profile
end

local function classColor(key)
  local who = Customers:Find(key) or ns.Supplies:Find(key)
  local colors = RAID_CLASS_COLORS
  local color = colors and who and who.class and colors[who.class]
  return color and { color.r, color.g, color.b } or C.text
end

-- What the deal stands at, for the line under the name.
local PARTY = { 0.72, 0.58, 1 }

-- You asked them in, and the last thing the game said is that they sit in a
-- party of their own: the next step is theirs.
local GROUPED = { "is in another group", "in their own group" }
local MOVED = { "joined", "invited", "left the group", "portal open", "paid", "done", "dropped", "declined", "no answer", "removed" }
local function hasParty(talk)
  if not talk then return false end
  for i = #talk.lines, 1, -1 do
    local line = talk.lines[i]
    if line.who == "event" then
      local text = string.lower(line.text)
      for _, words in ipairs(GROUPED) do
        if string.find(text, words, 1, true) then return true end
      end
      for _, words in ipairs(MOVED) do
        if string.find(text, words, 1, true) then return false end
      end
    end
  end
  return false
end

local function statusOf(key)
  local parts = {}
  if hasParty(ns.Talk.Get(key)) then parts[1] = UI.Colored(L["Has party"], PARTY) end
  local customer = Customers:Find(key)
  if ns.Group:IsBlocked(key) then parts[#parts + 1] = UI.Colored(L["Blocked"], C.bad) end
  if customer then
    if Customers:HasPaid(customer) then
      parts[#parts + 1] = UI.Colored(L["Paid"], C.good)
    elseif customer.paid > 0 or Customers:Owed(customer) > 0 then
      parts[#parts + 1] = UI.Colored(string.format(L["Owes %s"], ns.Money.Text(Customers:Owed(customer))), C.bad)
    end
    local portal = customer.dest and ns.PortalByKey(customer.dest)
    parts[#parts + 1] = portal and UI.Colored(portal.name, C.accent) or UI.Colored(L["no city yet"], C.dim)
  end
  local order = ns.Supplies:Find(key)
  if order then
    local goods = {}
    for _, kind in ipairs(ns.Conjured.KINDS) do
      local extra = order.extra and order.extra[kind] or 0
      if (order[kind] or 0) > 0 or extra > 0 then
        local text = string.format(L[kind == "water" and "%dx water" or "%dx food"], order[kind] or 0)
        if extra > 0 then text = text .. string.format(L[" +%d"], extra) end
        goods[#goods + 1] = text
      end
    end
    parts[#parts + 1] = UI.Colored(#goods > 0 and table.concat(goods, ", ") or L["food or water, not chosen"], C.gold)
  end
  local why = TalkPanel.Reviewing() and ns.Freeload.Why(key)
  if why == "mail" then parts[#parts + 1] = UI.Colored(L["A letter waits"], C.gold) end
  if why == "unheard" then parts[#parts + 1] = UI.Colored(L["Your sorry did not arrive"], C.gold) end
  if #parts == 0 then return UI.Colored(L["no deal now"], C.dim) end
  return table.concat(parts, "  ·  ")
end

-- Where the deal with them stands, for the colour and the label on the row:
-- green done, yellow on its way, orange short of gold, red lost or failed.
local ORANGE = { 1, 0.6, 0.25 }
local OUTCOMES = {
  { "took the portal without paying", "failed" }, { "left, still looking", "lost" }, { "left without paying", "failed" }, { "blocked", "failed" },
  { "reported", "failed" }, { "already in another group", "lost" }, { "still in another group", "lost" },
  { "declined", "lost" }, { "no answer", "lost" }, { "dropped", "lost" }, { "removed", "lost" },
  { "no portal wanted", "lost" }, { "not invited", "lost" }, { "portal open", "paid" }, { "done", "paid" },
  { "paid", "paid" }, { "for free", "paid" }, { "left the group", "paid" }, { "you accepted", "paid" }, { "invited", "pending" },
  { "joined", "pending" }, { "offer sent", "pending" }, { "order", "pending" }, { "asked", "pending" },
  { "listed", "pending" },
}
local LOOKS = {
  paid = { color = C.good, text = L["Paid"] },
  pending = { color = C.gold, text = L["Pending"] },
  mail = { color = C.gold, text = L["Mail"] },
  unheard = { color = C.gold, text = L["Offline"] },
  blocked = { color = C.bad, text = L["Blocked"] },
  party = { color = PARTY, text = L["Has party"] },
  missing = { color = ORANGE },
  failed = { color = C.bad, text = L["Failed"] },
  lost = { color = C.bad, text = L["Lost"] },
}

local function lastOutcome(talk)
  for i = #talk.lines, 1, -1 do
    local line = talk.lines[i]
    if line.who == "event" then
      local text = string.lower(line.text)
      for _, rule in ipairs(OUTCOMES) do
        if string.find(text, rule[1], 1, true) then return rule[2] end
      end
    end
  end
  return nil
end

function TalkPanel.Outcome(talk)
  local key = talk.key
  if ns.Group:IsBlocked(key) then return "failed" end
  local customer = Customers:Find(key)
  if customer then
    if Customers:HasPaid(customer) then return "paid" end
    if customer.paid > 0 then return "missing", Customers:Owed(customer) end
    if customer.status == "unpaid" then return customer.looking and "lost" or "failed" end
    return hasParty(talk) and "party" or "pending"
  end
  if hasParty(talk) then return "party" end
  if ns.Supplies:Find(key) then return "pending" end
  return lastOutcome(talk)
end

local function lastLine(talk)
  local line = talk.lines[#talk.lines]
  if not line then return "" end
  if line.who == "event" then return line.text end
  local prefix = line.who == "them" and "" or (line.who == "auto" and L["auto: "] or L["you: "])
  return prefix .. line.text
end

-- What you began to write to each of them and did not send. It waits with them,
-- also over a reload, until you send it or throw it away.
local draftOf                  -- whose text is in the box now

local function drafts()
  local global = ns.db.global
  global.drafts = global.drafts or {}
  return global.drafts
end

function TalkPanel.Draft(key)
  local entry = key and drafts()[key]
  return entry and entry.text or nil
end

local function keepDraft()
  if not draftOf then return end
  local text = field:GetText() or ""
  local blank = ns.Templates.IsBlank(text)
  local had = drafts()[draftOf.key]
  drafts()[draftOf.key] = not blank and { name = draftOf.name, text = text } or nil
  return blank ~= (had == nil)
end

local function swapDraft(talk)
  if (talk and talk.key) == (draftOf and draftOf.key) then return end
  keepDraft()
  draftOf = talk and { key = talk.key, name = talk.name } or nil
  field:SetText(talk and TalkPanel.Draft(talk.key) or "")
  ns.Voice.Loaded()
end

-- Only who the shop is about now; everyone else is in History.
local RECENT = 180

local function current(talk)
  local key = talk.key
  if talk.pinned or key == selected or TalkPanel.Draft(key) then return true end
  if Customers:Find(key) then return true end
  local order = ns.Supplies:Find(key)
  if order and not order.hidden then return true end
  if key == live and looking() then return true end
  return time() - (TalkPanel.WroteAt(talk)) < RECENT
end

local function shown(talk)
  if TalkPanel.Draft(talk.key) then return true end
  -- Lost (in another group, declined, no answer) leave the list until they write again.
  local last = talk.lines[#talk.lines]
  if last and last.who ~= "them" and talk.key ~= selected and TalkPanel.Outcome(talk) == "lost" then return false end
  if not current(talk) then return false end
  local portal, water = ns.Talk.Tags(talk)
  if filter == "portal" then return portal end
  if filter == "supply" then return water end
  return true
end

-- Left column ---------------------------------------------------------------

local function newRow()
  local row = CreateFrame("Button", nil, list.child)
  row:SetSize(LIST_WIDTH - 6, ROW_HEIGHT)
  row.bg = UI.Box(row)
  row.strip = row:CreateTexture(nil, "ARTWORK")
  row.strip:SetPoint("TOPLEFT")
  row.strip:SetPoint("BOTTOMLEFT")
  row.strip:SetWidth(3)
  row.name = UI.Title(row, 13, C.text)
  row.name:SetPoint("TOPLEFT", 9, -5)
  row.name:SetWidth(LIST_WIDTH - 34)
  row.kind = UI.CircleIcon(row, 16)
  row.kind:SetPoint("LEFT", row, "TOPLEFT", 9, -12)
  row.also = UI.CircleIcon(row, 16)
  row.also:SetPoint("LEFT", row.kind, "RIGHT", 1, 0)
  row.pill = CreateFrame("Frame", nil, row)
  row.pill:SetHeight(14)
  row.pill:SetPoint("TOPRIGHT", -5, -5)
  row.pill.bg = UI.Box(row.pill)
  row.pill.text = UI.Title(row.pill, 10, C.text, "CENTER")
  row.pill.text:SetPoint("CENTER", 0, 0)
  row.last = UI.Label(row, 11, C.dim)
  row.last:SetPoint("TOPLEFT", 9, -23)
  row.last:SetWidth(LIST_WIDTH - 20)
  -- Not read yet: a mark on the corner of their picture, never over the words.
  row.dotRim = UI.Dot(row, 11, "OVERLAY", C.ground)
  row.dot = UI.Dot(row, 8, "OVERLAY", C.accent)
  row.dot:SetDrawLayer("OVERLAY", 1)
  row.dotRim:SetPoint("CENTER", row.dot, "CENTER")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    if self.more then
      TalkPanel.Page(self.more)
      return
    end
    if button == "RightButton" then
      if not looking() then TalkPanel:Menu(self) end
      return
    end
    selected = self.key
    local talk = ns.Talk.Get(self.key)
    if talk then talk.keepUnread = nil end
    ns.Talk.Read(self.key)
    TalkPanel:Refresh()
  end)
  row:SetScript("OnEnter", function(self) self.bg:SetColor(C.raised) end)
  row:SetScript("OnLeave", function(self) self.bg:SetColor(self.key == selected and C.raised or C.surface) end)
  return row
end

-- What they came for: the city of a portal, water, food, or more than one.
local KINDS = {}
local KIND_LINES = 60        -- what they said last is what counts
local BEST_WATER, BEST_FOOD = 8079, 22895

local function saidKind(talk)
  local known = KINDS[talk.key]
  if known and known.count == #talk.lines then return known end
  known = { count = #talk.lines }
  for i = #talk.lines, math.max(1, #talk.lines - KIND_LINES), -1 do
    local line = talk.lines[i]
    if line.who == "them" and not (known.dest and known.supply) then
      local ok, parsed = pcall(ns.Parser.Parse, line.text)
      if ok and parsed then
        known.dest = known.dest or parsed.dest or parsed.portal and "any" or nil
        local want = parsed.supply
        if want and not known.supply then
          known.supply = (want.food or 0) > 0 and (want.water or 0) == 0 and "food" or "water"
        end
      end
    end
  end
  KINDS[talk.key] = known
  return known
end

function TalkPanel.Kind(talk)
  local customer, order = Customers:Find(talk.key), ns.Supplies:Find(talk.key)
  local dest, supply = customer and customer.dest, order and "water" or nil
  if order and (order.food or 0) > 0 and (order.water or 0) == 0 then supply = "food" end
  if dest and supply then return dest, supply end
  local said = saidKind(talk)
  dest, supply = dest or said.dest, supply or said.supply
  if not dest and not supply then
    local portal, goods = ns.Talk.Tags(talk)
    dest, supply = portal and "any" or nil, goods and "water" or nil
  end
  return dest, supply
end

local function kindIcon(icon, dest, supply)
  local first = ns.Portals:First()
  local portal = dest and (ns.PortalByKey(dest) or first)
  local item = not dest and (supply == "food" and BEST_FOOD or BEST_WATER) or nil
  icon:SetTexture(portal and ns.CityIcon(portal) or ns.ItemIcon(item or BEST_WATER))
end

-- One small picture before the name, two when they want both.
local function paintKind(row, talk)
  local dest, supply
  if not talk.more then dest, supply = TalkPanel.Kind(talk) end
  local x = 9
  row.kind:SetShown(dest ~= nil or supply ~= nil)
  row.also:SetShown(dest ~= nil and supply ~= nil)
  if dest or supply then
    kindIcon(row.kind, dest, supply)
    x = x + 19
  end
  if dest and supply then
    kindIcon(row.also, nil, supply)
    x = x + 17
  end
  -- Nobody's picture: the mark stands before the name.
  row.dot:ClearAllPoints()
  if x > 9 then
    row.dot:SetPoint("CENTER", row.kind, "TOPLEFT", 2, -2)
  else
    row.dot:SetPoint("LEFT", row, "TOPLEFT", 9, -12)
    if row.dot:IsShown() then x = x + 12 end
  end
  row.name:SetPoint("TOPLEFT", x, -5)
  row.name:SetWidth(LIST_WIDTH - 13 - x - (row.pill:IsShown() and row.pill:GetWidth() + 4 or 0))
end

-- The headings in ALL: who wants a portal, who wants water, everyone else.
local GROUPS = { { L["Portals"], 1 }, { L["Food & water"], 2 }, { L["Others"], 0 } }
local heads
local function newHead()
  local head = CreateFrame("Frame", nil, list.child)
  head:SetSize(LIST_WIDTH - 6, 24)
  head.picture = head:CreateTexture(nil, "ARTWORK")
  head.picture:SetTexture(ns.MEDIA .. "media\\tabs")
  head.picture:SetSize(18, 18)
  head.picture:SetPoint("LEFT", 2, 1)
  head.text = UI.Title(head, 13, C.gold)
  head.text:SetPoint("LEFT", 24, 1)
  local rule = head:CreateTexture(nil, "ARTWORK")
  rule:SetTexture(ns.MEDIA .. "media\\rule")
  rule:SetSize(LIST_WIDTH - 6, 11)
  rule:SetPoint("BOTTOM", 0, -4)
  return head
end

local function grouped(talks)
  local lists = { {}, {}, {} }
  for _, talk in ipairs(talks) do
    local dest, supply = TalkPanel.Kind(talk)
    local mine = lists[dest and 1 or supply and 2 or 3]
    mine[#mine + 1] = talk
  end
  local all, starts = {}, {}
  for i, mine in ipairs(lists) do
    if #mine > 0 then starts[#all + 1] = { GROUPS[i], #mine } end
    for _, talk in ipairs(mine) do all[#all + 1] = talk end
  end
  return all, starts
end

local days
local function newDay()
  local line = CreateFrame("Frame", nil, list.child)
  line:SetSize(LIST_WIDTH - 6, 18)
  line.text = UI.Title(line, 11, C.dim)
  line.text:SetPoint("LEFT", 4, 0)
  return line
end

local function dayOf(at)
  if at <= 0 then return "" end
  local day = date("%d.%m.%Y", at)
  if day == date("%d.%m.%Y") then return L["Today"] end
  if day == date("%d.%m.%Y", time() - 86400) then return L["Yesterday"] end
  return day
end

local function showList(talks)
  rows.Reset()
  days = days or UI.Pool(newDay)
  days.Reset()
  local y, lastDay = 0, nil
  heads = heads or UI.Pool(newHead)
  heads.Reset()
  local starts = {}
  if filter == "all" and not looking() then talks, starts = grouped(talks) end
  for i, talk in ipairs(talks) do
    local start = starts[i]
    if start then
      if y > 0 then y = y + 6 end
      local head = heads.Get()
      head:ClearAllPoints()
      head:SetPoint("TOPLEFT", 0, -y)
      head.picture:SetTexCoord(start[1][2] / 8, (start[1][2] + 1) / 8, 0, 1)
      head.text:SetText(UI.Upper(start[1][1]) .. "   " .. start[2])
      y = y + 30
    end
    if looking() then
      local day = dayOf(talk.last or 0)
      if day ~= lastDay then
        lastDay = day
        local line = days.Get()
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 0, -y)
        line.text:SetText(UI.Upper(day))
        y = y + 20
      end
    end
    local row = rows.Get()
    row.key, row.more = talk.key, talk.more
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    local picked = talk.key == selected
    row.bg:SetColor(picked and C.raised or C.surface)
    row.name:SetText(talk.pinned and ("* " .. talk.name) or talk.name)
    UI.Color(row.name, classColor(talk.key))
    local draft = TalkPanel.Draft(talk.key)
    row.last:SetText(draft and string.format(L["Not sent: %s"], draft) or lastLine(talk))
    UI.Color(row.last, draft and C.gold or C.dim)
    local unread = (talk.unread or 0) > 0
    row.dot:SetShown(unread)
    row.dotRim:SetShown(unread)
    if unread and not draft then UI.Color(row.last, C.text) end
    local outcome, owed = TalkPanel.Outcome(talk)
    if filter == "bad" then outcome = talk.why end
    local look = outcome and LOOKS[outcome]
    if look then
      local label = outcome == "missing" and string.format(L["%s missing"], ns.Money.Text(owed or 0)) or look.text
      row.pill.text:SetText(UI.Upper(label))
      UI.Color(row.pill.text, look.color)
      row.pill.bg:SetColor({ look.color[1] * 0.22, look.color[2] * 0.22, look.color[3] * 0.22 })
      row.pill:SetWidth(row.pill.text:GetStringWidth() + 10)
      row.pill:Show()
      row.name:SetWidth(LIST_WIDTH - 22 - row.pill:GetWidth())
      UI.Paint(row.strip, look.color)
    else
      row.pill:Hide()
      row.name:SetWidth(LIST_WIDTH - 20)
      UI.Paint(row.strip, picked and C.accent or C.edge, picked and 1 or 0.6)
    end
    paintKind(row, talk)
    row:SetAlpha(1)
    y = y + ROW_HEIGHT + ROW_GAP
  end
  list.child:SetHeight(math.max(1, y))
  -- A shorter list than before: not left scrolled past its end, looking empty.
  local most = math.max(0, y - (list:GetHeight() or 0))
  if (list:GetVerticalScroll() or 0) > most then list:SetVerticalScroll(most) end
  list.empty:SetText(filter == "bad" and L["Nobody to check. Whoever the addon blocks over a portal lands here."]
    or L["No conversations yet. Whispers from customers land here."])
  list.empty:SetShown(#talks == 0)
end

-- Right side ----------------------------------------------------------------

-- A message the game hides behind "[Show Message]": a click shows it here. The
-- game only still has it for a while, and must still know it is from them.
local HIDDEN = "censoredmessage:(%d+)"

local function hiddenId(line)
  return line and line.who == "them" and tonumber(string.match(line.text or "", HIDDEN)) or nil
end

local function readHidden(id, name)
  local chat = C_ChatInfo
  if not chat or not chat.UncensorChatLine or not chat.GetChatLineText then return nil end
  if chat.GetChatLineSenderName then
    local ok, sender = pcall(chat.GetChatLineSenderName, id)
    sender = ok and ns.Text(sender)
    if not sender or ns.Key(sender) ~= ns.Key(name) then return nil end
  end
  pcall(chat.UncensorChatLine, id)
  local ok, text = pcall(chat.GetChatLineText, id)
  text = ok and ns.Text(text)
  if not text or text == "" or string.find(text, HIDDEN) then return nil end
  return text
end

local function showHidden(bubble)
  local line, id = bubble.line, hiddenId(bubble.line)
  if not id then return end
  local text = readHidden(id, bubble.who or "")
  if not text then
    ns.Notify(L["The game no longer has this message, it cannot be shown."], "warn", 8)
    return
  end
  line.text = text
  ns.Changed()
  if ns.Talk.onChange then ns.Talk.onChange() end
end

local function newBubble()
  local bubble = CreateFrame("Frame", nil, history.child)
  bubble.bg = UI.Box(bubble)
  bubble.edge = bubble:CreateTexture(nil, "ARTWORK")
  bubble.edge:SetWidth(2)
  bubble.text = UI.Label(bubble, TEXT_SIZE, C.text)
  bubble.text:SetWordWrap(true)
  bubble.text:SetNonSpaceWrap(true)
  bubble.meta = UI.Label(bubble, 10, C.faint)
  bubble:SetScript("OnMouseUp", showHidden)
  -- Links work like in the game's own chat: a map pin opens the map.
  if bubble.SetHyperlinksEnabled then
    bubble:SetHyperlinksEnabled(true)
    bubble:SetScript("OnHyperlinkClick", function(_, link, text, button)
      if SetItemRef then pcall(SetItemRef, link, text, button or "LeftButton", DEFAULT_CHAT_FRAME) end
    end)
  end
  return bubble
end

local function placeEvent(bubble, line, y)
  bubble.bg:SetShown(false)
  bubble.edge:Hide()
  bubble.text:SetWidth(CHAT_WIDTH - 20)
  bubble.text:SetJustifyH("CENTER")
  UI.Color(bubble.text, C.dim)
  bubble.text:SetText(line.at .. "  " .. line.text)
  local height = bubble.text:GetStringHeight() + 4
  bubble:SetSize(CHAT_WIDTH - 20, height)
  bubble:ClearAllPoints()
  bubble:SetPoint("TOPLEFT", 4, -y)
  bubble.text:ClearAllPoints()
  bubble.text:SetPoint("TOPLEFT", 0, -2)
  bubble.meta:SetText("")
  return height + LINE_GAP
end

local function placeMessage(bubble, line, y)
  local look = WHO[line.who] or WHO.them
  bubble.bg:SetShown(true)
  bubble.bg:SetColor(look.fill)
  bubble.text:SetJustifyH("LEFT")
  UI.Color(bubble.text, C.text)
  bubble.text:SetWidth(BUBBLE_MAX - BUBBLE_PAD * 2)
  bubble.text:SetText(line.text)
  local width = math.min(BUBBLE_MAX, math.max(40, bubble.text:GetStringWidth() + BUBBLE_PAD * 2 + 2))
  bubble.text:SetWidth(width - BUBBLE_PAD * 2)
  local height = bubble.text:GetStringHeight() + BUBBLE_PAD * 2 - 2
  bubble:SetSize(width, height)
  bubble:ClearAllPoints()
  bubble.edge:ClearAllPoints()
  bubble.meta:ClearAllPoints()
  local mine = line.who ~= "them"
  if mine then
    bubble:SetPoint("TOPRIGHT", history.child, "TOPRIGHT", -2, -y)
    bubble.edge:SetPoint("TOPRIGHT")
    bubble.edge:SetPoint("BOTTOMRIGHT")
    bubble.meta:SetPoint("TOPRIGHT", bubble, "BOTTOMRIGHT", 0, -2)
    bubble.meta:SetJustifyH("RIGHT")
  else
    bubble:SetPoint("TOPLEFT", history.child, "TOPLEFT", 2, -y)
    bubble.edge:SetPoint("TOPLEFT")
    bubble.edge:SetPoint("BOTTOMLEFT")
    bubble.meta:SetPoint("TOPLEFT", bubble, "BOTTOMLEFT", 0, -2)
    bubble.meta:SetJustifyH("LEFT")
  end
  bubble.edge:Show()
  UI.Paint(bubble.edge, look.edge)
  bubble.text:ClearAllPoints()
  bubble.text:SetPoint("TOPLEFT", BUBBLE_PAD, -BUBBLE_PAD + 1)
  local meta = line.at
  if look.tag then meta = meta .. "  ·  " .. UI.Upper(look.tag) end
  if ns.small then meta = "" elseif line.via and VIA[line.via] then meta = meta .. "  ·  " .. UI.Upper(VIA[line.via]) end
  bubble.meta:SetText(meta)
  UI.Color(bubble.meta, look.tag and look.edge or C.faint)
  return height + 2 + META_HEIGHT + LINE_GAP
end

local function toBottom()
  C_Timer.After(0, function()
    if history then history:SetVerticalScroll(history:GetVerticalScrollRange() or 0) end
  end)
end

-- The microphone: lit while your voice goes to the one who is open here.
local voiceLine = false
local VOICE_LINE = ns.small and 32 or 25

-- What you write is always all there: the box grows upwards with it, and on the
-- Deck the whole panel does.
local extra, measure = 0, nil

local function placeChat()
  local open = field:IsShown()
  local bottom = open and BOTTOM + extra + (voiceLine and VOICE_LINE or 0) or ns.small and (panel.quick:IsShown() and PAD + QUICK_HEIGHT + 6 or PAD) or BOTTOM
  history:SetPoint("BOTTOMLEFT", CHAT_X, bottom)
  panel.ear:SetPoint("BOTTOMLEFT", CHAT_X, BOTTOM + extra - 2)
  if ns.small then panel:SetHeight(DECK_HEIGHT + (open and extra or 0)) end
end

local function fitField()
  if not measure then
    measure = field:CreateFontString(nil, "OVERLAY")
    measure:SetWordWrap(true)
    measure:SetNonSpaceWrap(true)
    measure:SetJustifyH("LEFT")
    measure:SetAlpha(0)
    measure:SetPoint("TOPLEFT")
  end
  local font, size, flags = field:GetFont()
  if font then measure:SetFont(font, size, flags or "") end
  -- A little narrower than the box, so it never needs one line more than this.
  measure:SetWidth(CHAT_WIDTH - 66 - 26)
  measure:SetText(field:GetText() or "")
  local gap = 14
  local height = math.max(INPUT_HEIGHT, math.ceil(measure:GetStringHeight() or 0) + gap)
  if height - INPUT_HEIGHT == extra then return end
  extra = height - INPUT_HEIGHT
  field:SetHeight(height)
  placeChat()
end
function TalkPanel.PaintVoice(talk)
  if not panel or not panel.mic then return end
  if talk == nil then talk = selected and ns.Talk.Get(selected) end
  local past = TalkPanel.past or looking()
  panel.mic:SetShown(talk ~= nil and not past and ns.Voice.Available())
  local text, color = ns.Voice.Status()
  panel.mic.bg:SetColor(text and color or C.surface)
  UI.Tint(panel.mic.icon, text and C.ground or C.soft)
  -- The plate over the field is there whenever you can write: dark while it
  -- waits, red while it listens. The chat ends above it.
  local on = talk ~= nil and not past and field:IsShown() and ns.Voice.Available()
  if on then
    local phase = ns.Voice.Phase()
    ns.Ear.Paint(panel.ear, phase == "listen" and "F10" or phase == "work" and "F11" or nil)
    panel.voice:SetText(text and phase ~= "listen" and phase ~= "work" and UI.Colored(text, color) or "")
  end
  if on == voiceLine then return end
  voiceLine = on
  panel.ear:SetShown(on)
  panel.voice:SetShown(on)
  placeChat()
end

-- Who the field writes to now.
function TalkPanel.With()
  local talk = selected and ns.Talk.Get(selected)
  return talk and talk.name or nil
end

function TalkPanel.Field()
  return field
end

function TalkPanel.VoiceOff(keepOpen)
  if ns.small then
    replying = keepOpen
    if not TalkPanel.past then TalkPanel:Follow() end
  end
  TalkPanel.PaintVoice()
end

function TalkPanel.VoiceHere()
  local talk = selected and ns.Talk.Get(selected)
  if not talk then return end
  if ns.small then picked = selected end
  ns.Voice.On(talk.key, talk.name)
  TalkPanel:Refresh()
end

local function toggleVoice()
  if ns.Voice.Key() then ns.Voice.Off() else TalkPanel.VoiceHere() end
end

-- A long story: the newest part of it, the rest is in the History window.
local MAX_BUBBLES = 250

function TalkPanel.PaintAlt(talk)
  local owner = talk and ns.Alts.Of(talk.key)
  -- Someone on your friends list needs no link.
  panel.alt:SetShown(talk ~= nil and (owner ~= nil or not ns.Free.OnList(talk.key)))
  if showing ~= talk then ns.AltPicker.Close() end
  panel.alt.label:SetText(owner and string.format(L["ALT: %s"], ns.small and ns.Templates.FirstName(owner) or owner) or L["ALT OF..."])
  UI.Color(panel.alt.label, owner and C.good or C.soft)
  panel.alt:SetWidth((panel.alt.label:GetStringWidth() or 40) + (ns.small and 8 or 16))
  TalkPanel.PlaceNameButtons(talk)
end

-- COPY stands by the name and the alt by the line under it. In the small window
-- there is no room by the name: there a click on the name itself copies it.
-- The line is long while you dictate, then the alt is away.
function TalkPanel.PlaceNameButtons(talk)
  local small = ns.small
  panel.copy:ClearAllPoints()
  panel.alt:ClearAllPoints()
  if small then
    panel.copy:SetAllPoints(panel.who)
  else
    panel.copy:SetPoint("LEFT", panel.who, "LEFT", math.min(panel.who:GetWidth(), panel.who:GetStringWidth() or 0) + 10, 0)
  end
  panel.alt:SetPoint("LEFT", panel.state, "LEFT", math.min(small and 78 or 190, panel.state:GetStringWidth() or 0) + 8, small and -1 or 0)
  if ns.Voice.Key() ~= nil then panel.alt:Hide() end
end

local function showTalk(talk)
  bubbles.Reset()
  swapDraft(talk)
  panel.who:SetText(talk and talk.name or L["Pick a conversation"])
  UI.Color(panel.who, talk and classColor(talk.key) or C.dim)
  panel.copy:SetShown(talk ~= nil)
  panel.state:SetText(talk and statusOf(talk.key) or "")
  TalkPanel.PaintAlt(talk)
  panel.quick:SetShown(talk ~= nil)
  showing = talk
  TalkPanel.PaintQuick(talk)
  field:SetShown(talk ~= nil)
  panel.send:SetShown(talk ~= nil)
  if ns.small then
    -- Nobody to show: nothing in the way.
    panel:SetAlpha(talk and 1 or 0)
    panel:EnableMouse(talk ~= nil)
    local voice = ns.Voice.Key() ~= nil and not TalkPanel.past
    local writing = talk ~= nil and (replying or voice or ns.Group:IsBlocked(talk.key) and not TalkPanel.past or TalkPanel.Draft(talk.key) ~= nil)
    panel.quick:SetShown(writing)
    field:SetShown(writing)
    panel.send:SetShown(writing)
    panel.reply:SetShown(talk ~= nil)
    panel.back:SetShown(picked ~= nil)
    panel.now:SetShown(picked == nil and talk ~= nil and not TalkPanel.past)
    TalkPanel.DeckPast(talk)
  end
  TalkPanel.PaintVoice(talk)
  placeChat()
  TalkPanel.PaintDrafts()
  if not talk then
    history.child:SetHeight(1)
    return
  end
  local y = 4
  for at = math.max(1, #talk.lines - MAX_BUBBLES + 1), #talk.lines do
    local line = talk.lines[at]
    local bubble = bubbles.Get()
    bubble.line, bubble.who = line, talk.name
    bubble:EnableMouse(hiddenId(line) ~= nil)
    if ns.small and line.who == "event" and not TalkPanel.past then
      bubble:Hide()
    elseif line.who == "event" then y = y + placeEvent(bubble, line, y) else y = y + placeMessage(bubble, line, y) end
  end
  history.child:SetHeight(math.max(1, y))
  toBottom()
end

-- Who you trade with now: first in the list, and open, unless you are writing
-- to someone else.
local tradingWith

local function tradePartner()
  local trade = ns.Trade:Current()
  local key = trade and trade.name and ns.Key(trade.name) or nil
  if key == tradingWith then return key end
  if key and not ns.Talk.Get(key) then return nil end
  tradingWith = key
  if key and not ns.Voice.Key() and not field:HasFocus() and ns.Templates.IsBlank(field:GetText() or "") then
    selected = key
    list:SetVerticalScroll(0)
  end
  return key
end

-- Deck view: who the shop is about right now. The one trading with you, then
-- whoever wrote last, then a paid one, then the first in line.
local WROTE, STRANGER = 60, 25

local function dealing(key)
  return Customers:Find(key) ~= nil or ns.Supplies:Find(key) ~= nil
end

local function wroteAt(talk)
  for at = #talk.lines, 1, -1 do
    local line = talk.lines[at]
    if line.who == "them" then return line.t or 0 end
  end
  return 0
end
TalkPanel.WroteAt = wroteAt

function TalkPanel.Clicked()
  if ns.small then return picked end
  return panel and panel:IsShown() and not looking() and selected or nil
end

local function currentKey()
  local trade = ns.Trade:Current()
  if trade and trade.name then return ns.Key(trade.name) end
  local now, best, bestAt = time(), nil, 0
  for _, talk in ipairs(ns.Talk.All()) do
    local at = wroteAt(talk)
    if at > bestAt and now - at < (dealing(talk.key) and WROTE or STRANGER) then best, bestAt = talk.key, at end
  end
  if best then return best end
  local paid = Customers:WithStatus("paid")[1] or Customers:WithStatus("joined")[1] or Customers:Visible()[1]
  local order = ns.Supplies:Visible()[1]
  return paid and paid.key or order and order.key or nil
end

function TalkPanel.Selected()
  return selected, picked ~= nil
end

function TalkPanel:Frame()
  return panel
end

-- You clicked a customer: it stays on them until you go back, or they are gone.
function TalkPanel:Pick(key, name)
  TalkPanel.past = nil
  if picked == key then
    picked = nil
    ns.Voice.Off()
  else
    if not ns.Talk.Get(key) then ns.Talk.Add(name, "event", L["no messages yet"]) end
    picked = key
    ns.Voice.Follow(key, name)
  end
  self:Follow()
end

function TalkPanel:Follow()
  if not panel then return end
  TalkPanel.past = nil
  if ns.Voice.Key() then picked = ns.Voice.Key() end
  if picked and not ns.Voice.Key() and not TalkPanel.Draft(picked) and not dealing(picked) then
    local talk = ns.Talk.Get(picked)
    if not talk or time() - wroteAt(talk) > WROTE then picked = nil end
  end
  local wanted = picked or currentKey()
  -- Not while you are writing to someone.
  if field and field:HasFocus() and selected and not picked then wanted = selected end
  if wanted ~= selected then
    selected = wanted
    if selected and not ns.Talk.Get(selected) then
      local who = Customers:Find(selected) or ns.Supplies:Find(selected)
      if who then ns.Talk.Add(who.name, "event", L["no messages yet"]) end
    end
  end
  showTalk(selected and ns.Talk.Get(selected))
  if selected then ns.Talk.Read(selected) end
  ns.Changed()
end

function TalkPanel.PaintChips()
  for _, chip in ipairs(panel.chips) do
    local on = chip.key == filter
    TalkPanel.PaintChip(chip, on)
  end
end

-- History: everyone ever, newest first, a page at a time.
local PAGE = 60
local page, past = 1, nil      -- past: who is open in it

function TalkPanel.Page(step)
  page = math.max(1, page + step)
  past = nil
  list:SetVerticalScroll(0)
  TalkPanel:Refresh()
end

local function whole(key, everyone)
  for _, talk in ipairs(everyone) do
    if talk.key == key then
      return { key = key, name = talk.name, last = talk.last, lines = ns.Talk.History(key) }
    end
  end
  return nil
end

local function reviewed()
  local list = ns.Freeload.Review()
  for _, talk in ipairs(list) do talk.lines = ns.Talk.History(talk.key) end
  return list
end

function TalkPanel.ShowHistory()
  local everyone, talks = filter == "bad" and reviewed() or ns.Talk.Everyone(), {}
  local from = (page - 1) * PAGE
  if page > 1 then talks[1] = { key = "<", name = L["Newer"], lines = {}, more = -1, last = everyone[from + 1] and everyone[from + 1].last } end
  for i = from + 1, math.min(#everyone, from + PAGE) do talks[#talks + 1] = everyone[i] end
  if #everyone > from + PAGE then talks[#talks + 1] = { key = ">", name = L["Older"], lines = {}, more = 1, last = everyone[from + PAGE].last } end
  if selected and whole(selected, everyone) then past = selected end
  if past and filter == "bad" and not whole(past, everyone) then past = nil end
  if not past and everyone[from + 1] then past = everyone[from + 1].key end
  selected = past
  TalkPanel.PaintChips()
  showList(talks)
  local talk = past and whole(past, everyone)
  showTalk(talk)
  if talk and talk.last > 0 then panel.state:SetText(date("%d.%m.%Y %H:%M", talk.last) .. "  ·  " .. statusOf(talk.key)) end
end

function TalkPanel:Refresh()
  pending = false
  if not panel or not panel:IsShown() then return end
  if ns.small then
    if TalkPanel.Bar then TalkPanel.Bar() end
    if TalkPanel.past then return TalkPanel.ShowPast() end
    local before, mine = selected, picked
    if picked or currentKey() ~= before then return self:Follow() end
    showTalk(selected and ns.Talk.Get(selected))
    if before ~= selected or mine ~= picked then ns.Changed() end
    return
  end
  if TalkPanel.Bar then TalkPanel.Bar() end
  if looking() then
    ns.Voice.Off()
    return TalkPanel.ShowHistory()
  end
  local talks = {}
  local partner = tradePartner()
  for _, talk in ipairs(ns.Talk.All()) do
    if partner and talk.key == partner then
      table.insert(talks, 1, talk)
    elseif shown(talk) then
      talks[#talks + 1] = talk
    end
  end
  local inList = false
  for _, talk in ipairs(talks) do
    if talk.key == selected then inList = true end
  end
  if not inList then selected = nil end
  if not selected and talks[1] then selected = talks[1].key end
  local current = selected and ns.Talk.Get(selected)
  ns.Voice.Follow(current and selected, current and current.name)
  if current and not current.keepUnread then ns.Talk.Read(selected) end
  TalkPanel.PaintChips()
  if not ns.small then showList(talks) end
  showTalk(ns.Talk.Get(selected))
end

local function later()
  if pending then return end
  pending = true
  C_Timer.After(0.05, function() TalkPanel:Refresh() end)
end

-- Answering yourself --------------------------------------------------------

-- The pad's cursor waits on Send while you write and after that, so A sends
-- instead of pressing whatever it stood on.
local function cursorToSend()
  C_Timer.After(0.05, function()
    local addon = ConsolePort
    if not ns.db.profile.steamDeck or type(addon) ~= "table" or not addon.SetCursorNode or InCombatLockdown() then return end
    if not panel.send or not panel.send:IsVisible() or ns.Trade:Lately(0) then return end
    ns.PadCursor.Wake()
    pcall(addon.SetCursorNode, addon, panel.send, nil, true)
  end)
end

-- Buttons that move or wipe things are for the mouse only: too easy to hit with
-- A by mistake.
local function mouseOnly(button)
  pcall(button.SetAttribute, button, "nodeignore", true)
end

-- One word of what you wrote, picked with a click: what you say or type next
-- comes in its place, one word or five.
local picked

function TalkPanel.Picked()
  return picked
end

-- From and to of the word at a place in the text, without the comma after it.
local function wordAt(text, at)
  local from, to = at, at
  while from > 0 and not string.find(string.sub(text, from, from), "%s") do from = from - 1 end
  while to < #text and not string.find(string.sub(text, to + 1, to + 1), "%s") do to = to + 1 end
  while to > from and string.find(string.sub(text, to, to), "[%.,!%?:;]") do to = to - 1 end
  while from < to and string.find(string.sub(text, from + 1, from + 1), "[%(\"]") do from = from + 1 end
  if to <= from then return nil end
  return from, to
end

function TalkPanel.Mark()
  if picked and not picked.changed then field:HighlightText(picked.from, picked.to) end
end

local function pickWord()
  local text, at = field:GetText() or "", field:GetCursorPosition() or 0
  picked = nil
  if at >= #text or not field:HasFocus() then return end
  local from, to = wordAt(text, at)
  if not from then return end
  picked = { before = text, from = from, to = to, word = string.sub(text, from + 1, to) }
  TalkPanel.Mark()
end

local function put(text, at)
  field.quiet = true
  field:SetText(text)
  field:SetCursorPosition(at)
  field.quiet = nil
end

-- The new words are in. Spoken ones come as a sentence of their own ("Portal."):
-- in the middle of yours they lose the big letter and the full stop.
function TalkPanel.Tidy()
  local was = picked
  picked = nil
  if not was or not was.changed then return end
  local head, tail = string.sub(was.before, 1, was.from), string.sub(was.before, was.to + 1)
  local text = field:GetText() or ""
  if #text < #head + #tail or string.sub(text, 1, #head) ~= head or string.sub(text, #text - #tail + 1) ~= tail then return end
  local new = strtrim(string.sub(text, #head + 1, #text - #tail))
  if was.spoken then
    if tail ~= "" and not string.find(was.word, "[%.!%?]$") then new = string.gsub(new, "[%.!%?]+$", "") end
    local first, second = string.sub(new, 1, 1), string.sub(new, 2, 2)
    if string.find(was.word, "^%l") and string.find(first, "%u") and string.find(second, "%l") then
      new = string.lower(first) .. string.sub(new, 2)
    end
  end
  put(head .. new .. tail, #head + #new)
  keepDraft()
end

-- B: the picked word, or one character before the cursor.
function TalkPanel.Erase()
  local text = field:GetText() or ""
  local from, to
  local whole = picked ~= nil and not picked.changed
  if whole then
    from, to = picked.from, picked.to
  else
    to = math.min(field:GetCursorPosition() or #text, #text)
    from = math.max(0, to - 1)
    -- A letter like "\197\130" is two bytes long.
    while from > 0 and string.find(string.sub(text, from + 1, from + 1), "[\128-\191]") do from = from - 1 end
  end
  picked = nil
  if to <= from then return end
  local head, tail = string.sub(text, 1, from), string.sub(text, to + 1)
  -- One space is enough where the word was.
  if whole and (head == "" or string.find(head, "%s$")) and string.find(tail, "^%s") then tail = string.gsub(tail, "^%s+", "") end
  put(head .. tail, #head)
  keepDraft()
  TalkPanel:Refresh()
end

local function sendTyped()
  TalkPanel.Tidy()
  local text = field:GetText()
  -- To the one it was written to, whoever is picked by now.
  local talk = draftOf
  if not talk then return end
  field:SetText("")
  keepDraft()
  field:ClearFocus()
  if text and not ns.Templates.IsBlank(text) then
    ns.Talk.Send(talk.name, strtrim((string.gsub(text, "%s+", " "))))
  end
  ns.Voice.Sent()
  TalkPanel:Refresh()
  cursorToSend()
end
TalkPanel.SendTyped = sendTyped

function TalkPanel.DropDraft()
  field:SetText("")
  keepDraft()
  field:ClearFocus()
  ns.Voice.Sent()
  TalkPanel:Refresh()
end

-- A trade is three quick presses of A. One more lands on whatever the pad's
-- cursor goes to next, so for a moment after it these buttons do nothing.
local AFTER_TRADE = 1.5

local function quickAction(action)
  local late = ns.db.profile.steamDeck and ns.Trade:ClosedLately(AFTER_TRADE)
  if ns.Trace then pcall(ns.Trace.Add, "QUICK", action, showing and showing.name or "-", late and "ignored, a trade just closed" or "done") end
  if late then return end
  -- These work on whoever is on show, also someone from the history.
  local who = showing
  if action == "ask" or action == "back" then
    choosing = action == "ask" and who and who.key or nil
    return TalkPanel:Refresh()
  elseif action == "free" or action == "sorry" or action == "mail" or action == "thief" or action == "nomail" or action == "done" then
    choosing = nil
    if not who then return end
    if action == "thief" or action == "nomail" or action == "done" then
      ns.Freeload.Settle(who.name)
    else
      ns.Freeload.Forgive(who.name, action == "sorry" and "whisper" or action == "mail" and "mail" or nil)
    end
    return TalkPanel:Refresh()
  end
  local talk = ns.Talk.Get(selected)
  if not talk then return end
  local customer = Customers:Find(talk.key)
  local order = ns.Supplies:Find(talk.key)
  if action == "price" then
    if customer then
      ns.Messages:Reply(customer, customer.dest and "quote" or "ask", 1)
    elseif order then
      ns.Messages:Reply(order, "supplyQuote", 1)
    else
      local free = ns.Free.Is(talk.key)
      local text = ns.Messages:Line("quickPrice", { price = free and L["free"] or ns.Money.Text(Customers:Price({})),
        cities = ns.Portals:Cities() }, talk.key)
      if text then ns.Talk.Send(talk.name, text) end
    end
  elseif action == "where" then
    local text = ns.Messages:Line("quickWhere", { cities = ns.Portals:Cities() }, talk.key)
    if text then ns.Talk.Send(talk.name, text) end
  elseif action == "spot" then
    local to = customer or { key = talk.key, name = talk.name, paid = 0 }
    ns.Messages:Reply(to, ns.Help.Spot() ~= "" and "whereSpot" or "whereCity", 1)
    ns.Help.Pin(talk.name, true)
  elseif action == "invite" then
    if customer then ns.Group:Invite(customer, true) else ns.Invite(talk.name) end
  elseif action == "kick" then
    ns.Uninvite(talk.name)
  elseif action == "gift" then
    ns.Free.Give(talk.name, not ns.Free.Given(talk.key))
  elseif action == "forget" then
    ns.Talk.Forget(talk.key)
    selected = nil
  end
  later()
end

-- Right-click menu -----------------------------------------------------------

local menu
local MENU_WIDTH, MENU_ROW = 168, 22

local function menuItems(key)
  local talk = ns.Talk.Get(key)
  local blocked = ns.Group:IsBlocked(key)
  local tester = ns.Test.IsTester(key)
  return {
    { talk and talk.pinned and L["Unpin"] or L["Pin to top"], function() ns.Talk.Pin(key, not (talk and talk.pinned)) end },
    { L["History"], function() if talk then ns.History:Open(talk.name) end end },
    { L["Mark as unread"], function() ns.Talk.MarkUnread(key) end },
    { L["Invite"], function()
      local customer = Customers:Find(key)
      if customer then ns.Group:Invite(customer, true) elseif talk then ns.Invite(talk.name) end
    end },
    { blocked and L["Unblock"] or L["Block"], function()
      if not talk then return end
      if blocked then ns.Freeload.Pardon(talk.name) else ns.Group:Block(talk.name) end
    end, not blocked and C.bad or nil },
    { tester and L["Remove from testers"] or L["Make a tester"], function()
      if talk then ns.Test.Set(talk.name, not tester) end
    end },
    { L["Delete conversation"], function()
      ns.Talk.Forget(key)
      if selected == key then selected = nil end
    end, C.bad },
  }
end

local function hideMenu()
  if menu then menu:Hide() end
end

function TalkPanel:Menu(row)
  if not menu then
    menu = CreateFrame("Frame", nil, panel)
    menu:SetFrameStrata("DIALOG")
    menu:SetWidth(MENU_WIDTH)
    menu.bg = UI.Box(menu)
    menu.bg:SetColor(C.raised)
    menu.edge = UI.Box(menu, "BACKGROUND", -1, -1)
    menu.edge:SetColor(C.accent, 0.6)
    menu.buttons = {}
    menu:SetScript("OnEvent", function(self)
      if self:IsShown() and not self:IsMouseOver() then self:Hide() end
    end)
    pcall(menu.RegisterEvent, menu, "GLOBAL_MOUSE_DOWN")
  end
  local items = menuItems(row.key)
  for i, item in ipairs(items) do
    local button = menu.buttons[i]
    if not button then
      button = CreateFrame("Button", nil, menu)
      button:SetSize(MENU_WIDTH - 4, MENU_ROW)
      button:SetPoint("TOPLEFT", 2, -2 - (i - 1) * MENU_ROW)
      button.bg = UI.Box(button)
      UI.Hover(button, button.bg, C.raised, C.surface, 0, 1)
      button.label = UI.Label(button, 13, C.text)
      button.label:SetPoint("LEFT", 8, 0)
      menu.buttons[i] = button
    end
    button.label:SetText(item[1])
    UI.Color(button.label, item[3] or C.text)
    button:SetScript("OnClick", function()
      hideMenu()
      item[2]()
      later()
    end)
    button:Show()
  end
  for i = #items + 1, #menu.buttons do menu.buttons[i]:Hide() end
  menu:SetHeight(#items * MENU_ROW + 4)
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", row, "TOPRIGHT", 4, 0)
  menu:Show()
end

-- Deck: who is open in the history, and its three buttons.
function TalkPanel.DeckPast(talk)
  local on = TalkPanel.past ~= nil
  panel:SetAlpha(1)
  panel.reply:SetShown(not on and talk ~= nil)
  panel.hist:SetShown(not on)
  if not on then panel.hist:SetPoint("RIGHT", panel.reply, "LEFT", -6, 0) end
  for _, button in ipairs({ panel.older, panel.newer, panel.close, panel.badOnly }) do button:SetShown(on) end
  panel.badOnly.bg:SetColor(TalkPanel.bad and C.accent or C.surface)
  UI.Color(panel.badOnly.label, TalkPanel.bad and C.ground or C.text)
  -- The line about them goes under the four buttons, not behind them.
  panel.state:SetPoint("TOPLEFT", panel.who, "BOTTOMLEFT", 0, on and -12 or -3)
  history:SetPoint("TOPLEFT", CHAT_X, on and -62 or -52)
  -- Only the buttons for someone blocked or waiting, no box to write in.
  local act = on and talk ~= nil and (ns.Group:IsBlocked(talk.key) or TalkPanel.bad and ns.Freeload.Why(talk.key) ~= nil)
  if on then panel.quick:SetShown(act) end
end

function TalkPanel.ShowPast()
  local everyone = TalkPanel.bad and reviewed() or ns.Talk.Everyone()
  TalkPanel.past = math.max(1, math.min(TalkPanel.past or 1, #everyone))
  local entry = everyone[TalkPanel.past]
  local talk = entry and { key = entry.key, name = entry.name, lines = ns.Talk.History(entry.key) }
  showTalk(talk)
  if entry and entry.last > 0 then
    panel.state:SetText(string.format("%d/%d  %s  ·  %s", TalkPanel.past, #everyone, date("%d.%m %H:%M", entry.last), statusOf(entry.key)))
  end
end

-- What waits for your yes or no: on top of the panel, whoever is open in it.
local BAR = 64
local bar

local function buildBar()
  bar = CreateFrame("Frame", nil, panel)
  bar:SetFrameLevel(panel:GetFrameLevel() + 60)
  bar:EnableMouse(true)
  bar.bg = UI.Box(bar)
  bar.bg:SetColor({ 0.16, 0.13, 0.05 })
  bar.edge = UI.Box(bar, "BACKGROUND", -1, -1)
  bar.edge:SetColor(C.gold, 0.8)
  if ns.small then
    BAR = 92
    bar:SetPoint("BOTTOMLEFT", panel, "TOPLEFT", 0, 4)
    bar:SetPoint("BOTTOMRIGHT", panel, "TOPRIGHT", 0, 4)
  else
    bar:SetPoint("TOPLEFT", 6, -52)
    bar:SetPoint("TOPRIGHT", -6, -52)
  end
  bar:SetHeight(BAR)
  local big = ns.small and 18 or 13
  bar.count = UI.Title(bar, ns.small and 30 or 24, C.gold, "CENTER")
  bar.count:SetPoint("TOPRIGHT", -8, -6)
  bar.count:SetWidth(100)
  bar.no = UI.Button(bar, UI.Upper(L["No"]), 48, ns.small and 36 or 24, C.bad, C.ground)
  bar.no:SetPoint("BOTTOMRIGHT", -8, 6)
  bar.yes = UI.Button(bar, UI.Upper(L["Yes"]), 48, ns.small and 36 or 24, C.good, C.ground)
  bar.yes:SetPoint("RIGHT", bar.no, "LEFT", -4, 0)
  for _, button in ipairs({ bar.no, bar.yes }) do button.label:SetFont(UI.TITLE_FONT, big + 2, "") end
  bar.yes:SetScript("OnClick", function() ns.Ask.Answer(true) end)
  bar.no:SetScript("OnClick", function() ns.Ask.Answer(false) end)
  bar.title = UI.Title(bar, big, C.gold)
  bar.title:SetPoint("TOPLEFT", 8, -7)
  bar.title:SetWidth(WIDTH - 140)
  bar.text = UI.Label(bar, big, C.text)
  bar.text:SetPoint("TOPLEFT", bar.title, "BOTTOMLEFT", 0, -3)
  UI.Wrapped(bar.text, WIDTH - 140)
end

local moved = 0
function TalkPanel.Bar()
  local ask = ns.Ask.First()
  if ask and not bar then buildBar() end
  if bar then bar:SetShown(ask ~= nil) end
  if ask then
    bar.title:SetText(string.format(L["Send this to %s?"], ns.Templates.FirstName(ask.name)))
    bar.text:SetText(ask.text)
    bar.count:SetText("1 / " .. ns.Ask.Count())
  end
  local room = ask and not ns.small and BAR + 4 or 0
  if room == moved or ns.small then return end
  moved = room
  list:SetPoint("TOPLEFT", PAD, -(TOP - 8) - room)
  panel.who:SetPoint("TOPLEFT", CHAT_X, -(TOP - 8) - room)
  panel.mic:SetPoint("TOPRIGHT", -PAD - 4, -(TOP - 10) - room)
  history:SetPoint("TOPLEFT", CHAT_X, -(TOP + 32) - room)
  list.empty:SetPoint("TOPLEFT", PAD + 4, -TOP - room)
end

-- The same number on the main window while the conversations are closed.
local pill
local function showPill(main)
  local count = ns.Ask.Count()
  local on = count > 0 and not ns.small and not (panel and panel:IsShown())
  if not pill then
    if not on then return end
    pill = CreateFrame("Button", nil, main)
    pill:SetSize(130, 24)
    pill:SetPoint("BOTTOM", main, "BOTTOM", 20, 6)
    pill:SetFrameLevel(main:GetFrameLevel() + 80)
    pill.bg = UI.Box(pill)
    pill.bg:SetColor(C.gold)
    pill.text = UI.Title(pill, 15, C.ground, "CENTER")
    pill.text:SetPoint("CENTER")
    pill:SetScript("OnClick", function() TalkPanel:Toggle(true) end)
  end
  pill:SetShown(on)
  ns.MainWindow.Purse(not on)
  pill.text:SetText(string.format(L["Yes or no: %d"], count))
end

-- Deck: there is no list, so whoever has an unsent text gets a button on top.
local waits
function TalkPanel.PaintDrafts()
  if not ns.small then return end
  local key, entry
  for other, one in pairs(drafts()) do
    if not (draftOf and draftOf.key == other) and (not key or other < key) then key, entry = other, one end
  end
  if not waits then
    if not key then return end
    waits = UI.Button(panel, "", 200, 34, C.gold, C.ground)
    waits.label:SetFont(UI.TITLE_FONT, 16, "")
    waits:SetPoint("BOTTOMRIGHT", panel, "TOPLEFT", -6, -34)
    waits:SetScript("OnClick", function(self)
      TalkPanel.past, picked = nil, nil
      TalkPanel:Pick(self.key, self.name)
    end)
  end
  waits:SetShown(key ~= nil)
  if key then
    waits.key, waits.name = key, entry.name
    waits.label:SetText(string.format(L["Not sent: %s"], ns.Templates.FirstName(entry.name)))
  end
end

-- Building ------------------------------------------------------------------

local function newScroll(parent, width)
  local scroll = CreateFrame("ScrollFrame", nil, parent)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(width, 1)
  scroll:SetScrollChild(child)
  scroll.child = child
  UI.Scroll(scroll, SCROLL_STEP)
  UI.ScrollThumb(scroll, 1)
  return scroll
end

-- The tabs: a picture and a name, the one you are in red with a gold edge.
local TAB_TOP, TAB_ROW, TAB_GAP = 52, 30, 4
local TAB_ON = { 0.34, 0.055, 0.04 }

local function tabEdge(chip)
  chip.edge = {}
  for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", "SetHeight" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
    { "TOPLEFT", "BOTTOMLEFT", "SetWidth" }, { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" } }) do
    local line = chip:CreateTexture(nil, "BORDER")
    line:SetPoint(side[1])
    line:SetPoint(side[2])
    line[side[3]](line, 1.5)
    chip.edge[#chip.edge + 1] = line
  end
end

local function buildChips()
  panel.chips = {}
  local width = (WIDTH - PAD * 2 - TAB_GAP * #FILTERS) / #FILTERS
  for i, item in ipairs(FILTERS) do
    local chip = CreateFrame("Button", nil, panel)
    chip.key = item.key
    chip:SetSize(width, TAB_ROW)
    chip:SetPoint("TOPLEFT", PAD + 2 + (i - 1) * (width + TAB_GAP), -TAB_TOP)
    chip.bg = UI.Box(chip)
    local gloss = chip:CreateTexture(nil, "BACKGROUND", nil, 3)
    gloss:SetTexture(ns.MEDIA .. "media\\gloss")
    gloss:SetAllPoints()
    tabEdge(chip)
    chip.picture = chip:CreateTexture(nil, "ARTWORK")
    chip.picture:SetTexture(ns.MEDIA .. "media\\tabs")
    chip.picture:SetTexCoord((i - 1) / 8, i / 8, 0, 1)
    chip.picture:SetSize(22, 22)
    chip.label = UI.Title(chip, 13, C.soft)
    chip.label:SetText(UI.Upper(item.text))
    chip.picture:SetPoint("LEFT", chip, "CENTER", -(25 + chip.label:GetStringWidth()) / 2, 0)
    chip.label:SetPoint("LEFT", chip.picture, "RIGHT", 3, 0)
    chip:SetScript("OnClick", function()
      -- Back from old conversations: the one you were in is open again.
      local before = looking()
      if not before then live = selected end
      filter, page, past = item.key, 1, nil
      if before and not looking() then selected = live end
      list:SetVerticalScroll(0)
      TalkPanel:Refresh()
    end)
    panel.chips[#panel.chips + 1] = chip
  end
  if ns.small then return end
  local rule = panel:CreateTexture(nil, "ARTWORK")
  rule:SetTexture(ns.MEDIA .. "media\\rule")
  rule:SetSize(WIDTH - PAD * 2, 16)
  rule:SetPoint("TOP", 0, -TAB_TOP - TAB_ROW)
end

local function paintChip(chip, on)
  chip.bg:SetColor(on and TAB_ON or C.surface)
  UI.Color(chip.label, on and C.gold or C.soft)
  chip.picture:SetAlpha(on and 1 or 0.8)
  for _, line in ipairs(chip.edge) do
    if on then UI.Paint(line, { 0.95, 0.72, 0.32 }) else UI.Paint(line, { 0.66, 0.47, 0.26 }, 0.45) end
  end
end
TalkPanel.PaintChip = paintChip

-- The row under the conversation. Which buttons are in it depends on who is on
-- show: someone blocked gets Unblock, and that asks how: without a word, with a
-- sorry whispered now, or with a letter at your next mailbox.
local ACTIONS = {
  price = { L["Price"], L["Sends them the price (and asks where to, or what they want)."] },
  where = { L["Where to?"], L["Asks which city, with the cities you can port to from here."] },
  invite = { L["Invite"], L["Invites them to your group now."] },
  spot = { L["I'm here"], L["Tells them where you stand, with a pin for their map."] },
  kick = { L["Kick"], L["Removes them from your group."] },
  forget = { L["Clear"], L["Removes this conversation from the list."] },
  gift = { L["4 free"], L["This one is for nothing: no price, no reminder, no block. Good for this deal, an hour at most. Click again to take it back."] },
  ask = { L["Unblock"], L["Lets them back in. You pick how: nothing said, a sorry now, or a letter."], C.gold },
  free = { L["Unblock"], L["Only unblocks. Nothing is written."], C.good },
  sorry = { L["Sorry"], L["Unblocks and whispers a sorry now. No letter."], C.accent },
  mail = { L["Mail"], L["Unblocks, and a sorry letter waits at your next mailbox. No whisper."], C.gold },
  back = { L["Back"], L["Leaves them blocked."] },
  thief = { L["Thief"], L["They stay blocked and leave this list."], C.bad },
  nomail = { L["No mail"], L["No letter for them. They leave this list."], C.gold },
  done = { L["Done"], L["Settled. They leave this list."], C.good },
}
local NORMAL = { "invite", "spot", "kick", "gift" }
local NORMAL_SMALL = { "invite", "spot", "kick", "gift" }

local function rowOf(talk)
  local key = talk and talk.key
  if key and ns.Group:IsBlocked(key) then
    if choosing == key then return { "free", "sorry", "mail", "back" } end
    if TalkPanel.Reviewing() and ns.Freeload.Why(key) then return { "ask", "thief" } end
    return ns.small and { "ask" } or { "ask", "forget" }
  end
  if key and TalkPanel.Reviewing() then
    local why = ns.Freeload.Why(key)
    if why == "mail" then return { "nomail" } elseif why == "unheard" then return { "mail", "done" } end
  end
  return ns.small and NORMAL_SMALL or NORMAL
end

local quickButtons
function TalkPanel.PaintQuick(talk)
  if not quickButtons then return end
  if choosing and (not talk or talk.key ~= choosing) then choosing = nil end
  for _, button in pairs(quickButtons) do button:Hide() end
  local x, slot = 0, math.floor((CHAT_WIDTH - 16) / 5)
  local row = rowOf(talk)
  if #row == 4 then slot = math.floor((CHAT_WIDTH - 12) / 4) end
  -- The pictures share the width that their words leave.
  local spare = CHAT_WIDTH - 4 * (#row - 1)
  for _, action in ipairs(row) do spare = spare - quickButtons[action].label:GetStringWidth() end
  spare = spare / #row
  for _, action in ipairs(row) do
    local button = quickButtons[action]
    button:SetWidth(ns.small and slot or button.bare and button.label:GetStringWidth() + spare or button.label:GetStringWidth() + 12)
    if button.bare and action == "gift" then
      local given = talk ~= nil and ns.Free.Given(talk.key)
      UI.Color(button.label, given and C.good or C.text)
      button.label:SetText(UI.Upper(given and L["Is free"] or L["Free"]))
    end
    button:ClearAllPoints()
    button:SetPoint("LEFT", x, 0)
    button:Show()
    x = x + button:GetWidth() + 4
  end
end

local function buildQuick()
  local quick = CreateFrame("Frame", nil, panel)
  quick:SetPoint("BOTTOMLEFT", CHAT_X, PAD)
  quick:SetSize(CHAT_WIDTH, QUICK_HEIGHT)
  quickButtons = {}
  for action, about in pairs(ACTIONS) do
    local button
    if UI.HasPicture(action) and not ns.small and action ~= "mail" then
      -- A picture with its name under it, and nothing around.
      button = CreateFrame("Button", nil, quick)
      button.bare = true
      button:SetSize(10, QUICK_HEIGHT)
      button.label = UI.Title(button, 11, C.text)
      button.label:SetPoint("BOTTOM", 0, 1)
      button.label:SetText(UI.Upper(about[1]))
      local picture = UI.Picture(button, action, 25)
      picture:SetPoint("CENTER", button, "TOP", 0, -12)
      UI.Lively(button, picture, 25)
    else
      button = UI.Button(quick, ns.small and about[1] or UI.Upper(about[1]), 10, ns.small and QUICK_HEIGHT or 24, C.surface, about[3] or C.soft)
      button.label:SetFont(UI.TITLE_FONT, ns.small and 15 or 11, "")
    end
    button:SetScript("OnClick", function() quickAction(action) end)
    if action == "forget" then mouseOnly(button) end
    UI.Tooltip(button, about[1], about[2])
    quickButtons[action] = button
  end
  panel.quick = quick
end

local function buildInput()
  field = UI.Field(panel, CHAT_WIDTH - 66, INPUT_HEIGHT)
  field:SetPoint("BOTTOMLEFT", CHAT_X, PAD + QUICK_HEIGHT + 6)
  field:SetMaxLetters(250)
  field:SetMultiLine(true)
  field:SetTextInsets(10, 10, ns.small and 6 or 5, 4)
  -- While you stand in the box: X sends, B throws it away.
  -- Every other button goes on to the game: a frame that hears the pad keeps all
  -- of it otherwise, and then neither R1 nor A on Trade does anything. Giving it
  -- the script turns the hearing on by itself, so it is turned off after that.
  if field.EnableGamePadButton then
    local function hear(isOn)
      if not InCombatLockdown() then pcall(field.EnableGamePadButton, field, isOn) end
    end
    field:HookScript("OnGamePadButtonDown", function(self, button)
      local mine = self:HasFocus() and ns.Voice.Pad(button)
      if not InCombatLockdown() and self.SetPropagateKeyboardInput then
        pcall(self.SetPropagateKeyboardInput, self, not mine)
        C_Timer.After(0, function()
          if not InCombatLockdown() then pcall(self.SetPropagateKeyboardInput, self, false) end
        end)
      end
      if not self:HasFocus() then
        if ns.Trace then pcall(ns.Trace.Add, "PAD", "the text box heard it without focus", button) end
        hear(false)
      end
    end)
    field:HookScript("OnEditFocusGained", function()
      hear(true)
      cursorToSend()
    end)
    field:HookScript("OnGamePadButtonUp", function(self, button)
      local mine = self:HasFocus() and ns.Voice.PadUp(button)
      if not InCombatLockdown() and self.SetPropagateKeyboardInput then
        pcall(self.SetPropagateKeyboardInput, self, not mine)
        C_Timer.After(0, function()
          if not InCombatLockdown() then pcall(self.SetPropagateKeyboardInput, self, false) end
        end)
      end
    end)
    field:HookScript("OnEditFocusLost", function()
      hear(false)
      picked = nil
    end)
    field:HookScript("OnShow", function(self) hear(self:HasFocus()) end)
    hear(false)
  end
  if ns.Voice.Available() then ns.Voice.Listen() end
  field:HookScript("OnMouseDown", function()
    if not ns.Voice.Key() and ns.Voice.Available() then TalkPanel.VoiceHere() end
  end)
  field:HookScript("OnTextChanged", function(self)
    local text = self:GetText() or ""
    if string.find(text, "\n", 1, true) then
      self:SetText((string.gsub(text, "\n", " ")))
      return
    end
    fitField()
    local written = not ns.Templates.IsBlank(text)
    if written and not self.written and self:HasFocus() then cursorToSend() end
    self.written = written
    if picked and not self.quiet and text ~= picked.before then
      local mine = picked
      mine.changed, mine.at = true, GetTime()
      C_Timer.After(0.7, function()
        if picked == mine and GetTime() - mine.at >= 0.65 then TalkPanel.Tidy() end
      end)
    end
    if keepDraft() then ns.Changed() end
  end)
  field:HookScript("OnMouseUp", function(_, button)
    -- A moment later: the game puts its own cursor there first.
    if button == "LeftButton" then C_Timer.After(0, pickWord) end
  end)
  field:SetScript("OnEnterPressed", sendTyped)
  field:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local send = UI.Button(panel, UI.Upper(L["Send"]), 60, INPUT_HEIGHT, C.surface, C.soft)
  UI.WithPicture(send, "send", 15)
  send:SetPoint("LEFT", field, "RIGHT", 6, 0)
  send:SetScript("OnClick", sendTyped)
  panel.send = send
end

local function paintTab()
  if not tab then return end
  local open = panel and panel:IsShown()
  tab.arrow:SetText(TalkPanel.Arrow(open))
  local unread = ns.Talk.Unread() > 0
  tab.unread = unread and not open
  UI.Color(tab.arrow, tab.unread and C.accent or C.soft)
  tab.bg:SetColor(tab.unread and { 0.07, 0.15, 0.25 } or C.surface)
end

function TalkPanel:Toggle(show)
  if not panel then return end
  if show == nil then show = not panel:IsShown() end
  panel:SetShown(show)
  if not ns.small then self:Place() end
  if not ns.small then profile().talkOpen = show end
  paintTab()
  if show then self:Refresh() end
  showPill(ns.MainWindow:Frame())
end

-- Small window: a customer was clicked. The same one again closes it.
function TalkPanel:Open(key, name)
  if not panel then return end
  if ns.small then
    picked = nil
    return self:Pick(key, name)
  end
  if panel:IsShown() and selected == key then return self:Toggle(false) end
  if not ns.Talk.Get(key) then ns.Talk.Add(name, "event", L["no messages yet"]) end
  selected = key
  self:Toggle(true)
end

-- Which side of the main window the conversations slide out of, or "free":
-- a window of its own that you drag where you want it.
local SIDES = { left = true, right = true, top = true, bottom = true, free = true }
local ACROSS = 280
local ARROWS = {
  right = { "<", ">" }, left = { ">", "<" }, top = { "v", "^" }, bottom = { "^", "v" }, free = { "<", ">" },
}

local function side()
  local wanted = profile().talkSide
  return SIDES[wanted] and wanted or "right"
end

local function placePanel()
  if not panel or ns.small then return end
  local main, at = ns.MainWindow:Frame(), side()
  panel:ClearAllPoints()
  tab:ClearAllPoints()
  tab:SetSize(TAB_WIDTH, TAB_HEIGHT)
  if at == "left" then
    panel:SetPoint("TOPRIGHT", main, "TOPLEFT", -GAP, 0)
    panel:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", -GAP, 0)
    tab:SetPoint("RIGHT", main, "LEFT", 0, 0)
  elseif at == "top" or at == "bottom" then
    -- Lined up with the edge of the window that is nearer the middle of the screen.
    local edge, x = "LEFT", main:GetCenter()
    if x and x * main:GetScale() > UIParent:GetWidth() / 2 then edge = "RIGHT" end
    panel:SetHeight(ACROSS)
    tab:SetSize(TAB_HEIGHT, TAB_WIDTH)
    if at == "top" then
      panel:SetPoint("BOTTOM" .. edge, main, "TOP" .. edge, 0, GAP)
      tab:SetPoint("BOTTOM", main, "TOP", 0, 0)
    else
      panel:SetPoint("TOP" .. edge, main, "BOTTOM" .. edge, 0, -GAP)
      tab:SetPoint("TOP", main, "BOTTOM", 0, 0)
    end
  elseif at == "free" then
    local spot = profile().talkSpot
    panel:SetHeight(420)
    panel:SetFrameLevel(main:GetFrameLevel() + 100)
    if spot then
      panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", spot[1], spot[2])
    else
      panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    tab:SetPoint("LEFT", main, "RIGHT", 0, 0)
  else
    panel:SetPoint("TOPLEFT", main, "TOPRIGHT", GAP, 0)
    panel:SetPoint("BOTTOMLEFT", main, "BOTTOMRIGHT", GAP, 0)
    tab:SetPoint("LEFT", main, "RIGHT", 0, 0)
  end
  for key, button in pairs(panel.sides) do
    local on = key == at
    button.bg:SetColor(on and C.accent or C.surface)
    UI.Color(button.label, on and C.ground or C.soft)
  end
end

function TalkPanel:SetSide(at)
  if not SIDES[at] then return end
  -- Taken off: it stays where it is until you drag it.
  if at == "free" and side() ~= "free" then
    local left, top = panel:GetLeft(), panel:GetTop()
    local ratio = panel:GetEffectiveScale() / UIParent:GetEffectiveScale() / profile().scale
    if left and top then profile().talkSpot = { left * ratio, top * ratio } end
  end
  profile().talkSide = at
  TalkPanel:Place()
  paintTab()
  ns.Changed()
  later()
end

function TalkPanel.Arrow(open)
  return ARROWS[side()][open and 1 or 2]
end

local function buildSides()
  panel.sides = {}
  local list = {
    { "left", "<", 24, L["Pin to the left"] }, { "right", ">", 24, L["Pin to the right"] },
    { "top", "^", 24, L["Pin above"] }, { "bottom", "v", 24, L["Pin below"] },
    { "free", UI.Upper(L["Move"]), 42, L["Take it off and drag it where you want it"] },
  }
  local x = PAD
  for _, item in ipairs(list) do
    local button = CreateFrame("Button", nil, panel)
    button:SetSize(item[3], 22)
    button:SetPoint("BOTTOMLEFT", x, PAD + 26)
    button.bg = UI.Box(button)
    button.label = UI.Title(button, item[1] == "free" and 11 or 15, C.soft, "CENTER")
    button.label:SetPoint("CENTER")
    button.label:SetText(item[2])
    button:SetScript("OnClick", function() TalkPanel:SetSide(item[1]) end)
    mouseOnly(button)
    UI.Tooltip(button, item[4])
    panel.sides[item[1]] = button
    x = x + item[3] + 4
  end
  panel:SetMovable(true)
  panel:SetClampedToScreen(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", function(self)
    if side() == "free" then self:StartMoving() end
  end)
  panel:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local left, top = self:GetLeft(), self:GetTop()
    if side() == "free" and left and top then profile().talkSpot = { left, top } end
  end)
end

local function buildTab(main)
  tab = CreateFrame("Button", nil, main)
  tab.bg = UI.Box(tab)
  tab.bg:SetColor(C.surface)
  tab.arrow = UI.Title(tab, 18, C.soft, "CENTER")
  tab.arrow:SetPoint("CENTER", 0, 1)
  tab:SetScript("OnClick", function() TalkPanel:Toggle() end)
  UI.Tooltip(tab, L["Conversations"], L["Everything said with each customer, by whisper, party or say."])
  local elapsed = 0
  tab:SetScript("OnUpdate", function(self, delta)
    if not self.unread then self:SetAlpha(1) return end
    elapsed = elapsed + delta
    self:SetAlpha(0.55 + 0.45 * math.abs(math.sin(elapsed * math.pi / PULSE_TIME)))
  end)
end

function TalkPanel:Place()
  if not panel or not panel.sides then return end
  ns.MainWindow:MakeRoom()
  placePanel()
end

-- The side it is pinned to and the room it takes there; nil while it is closed
-- or a window of its own.
function TalkPanel:Wants()
  if ns.small or not panel or not panel:IsShown() or side() == "free" then return end
  return side(), WIDTH + GAP, ACROSS + GAP
end

local function build()
  local main = ns.MainWindow:Frame()
  if not main or panel then return end
  if ns.small then shrink() end
  panel = CreateFrame("Frame", "PortalShopV2Talk", main)
  panel:SetWidth(WIDTH)
  if ns.small then
    panel:SetHeight(DECK_HEIGHT)
    panel:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", 0, 0)
  end
  panel:EnableMouse(true)
  UI.Window(panel)
  local title = UI.Title(panel, 17, UI.HeadColor())
  title:SetPoint("TOPLEFT", PAD + 6, -16)
  title:SetText(UI.Upper(L["Conversations"]))
  title:SetAlpha(0)
  local art = panel:CreateTexture(nil, "ARTWORK")
  art:SetShown(not ns.small)
  art:SetTexture(ns.MEDIA .. "media\\headtalk")
  art:SetSize(152, 19)
  art:SetPoint("LEFT", title, "LEFT", -3, 0)
  local close = UI.Close(panel, function() TalkPanel:Toggle(false) end)
  close:SetPoint("TOPRIGHT", -8, -14)
  buildChips()
  if not ns.small then
    local face = panel:CreateTexture(nil, "BACKGROUND", nil, 4)
    face:SetTexture(ns.MEDIA .. "media\\face")
    face:SetSize(230, 230)
    face:SetAlpha(0.085)
    face:SetPoint("BOTTOM", panel, "BOTTOMLEFT", CHAT_X + CHAT_WIDTH / 2, BOTTOM + 4)
  end
  -- Clear all: the first click asks, a second within a few seconds clears.
  local wipe = UI.Button(panel, UI.Upper(L["Clear all"]), LIST_WIDTH - 6, 24, C.surface, C.soft)
  wipe.label:SetFont(UI.TITLE_FONT, 12, "")
  UI.WithPicture(wipe, "forget", 17)
  wipe:SetPoint("BOTTOMLEFT", PAD, PAD)
  local armedAt
  wipe:SetScript("OnClick", function(self)
    if armedAt and GetTime() - armedAt < 4 then
      armedAt = nil
      ns.Talk.Clear()
      selected = nil
      self.label:SetText(UI.Upper(L["Clear all"]))
      UI.Color(self.label, C.dim)
      later()
      return
    end
    armedAt = GetTime()
    self.label:SetText(UI.Upper(L["Sure?"]))
    UI.Color(self.label, C.bad)
    C_Timer.After(4, function()
      if armedAt and GetTime() - armedAt >= 4 then
        armedAt = nil
        self.label:SetText(UI.Upper(L["Clear all"]))
        UI.Color(self.label, C.dim)
      end
    end)
  end)
  mouseOnly(wipe)
  UI.Tooltip(wipe, L["Clear all"], L["Clears the list. The last 2 days stay in History. Click twice to confirm."])
  local rule = panel:CreateTexture(nil, "BORDER")
  rule:SetPoint("TOPLEFT", 1, -48)
  rule:SetPoint("TOPRIGHT", -1, -48)
  rule:SetHeight(1)
  UI.Paint(rule, C.white, 0.06)

  list = newScroll(panel, LIST_WIDTH - 6)
  list:SetPoint("TOPLEFT", PAD, -(TOP - 8))
  list:SetPoint("BOTTOMLEFT", PAD, PAD + 54)
  list:SetWidth(LIST_WIDTH - 6)
  list.empty = UI.Label(panel, 12, C.dim)
  list.empty:SetPoint("TOPLEFT", PAD + 4, -(TOP))
  UI.Wrapped(list.empty, LIST_WIDTH - 12)
  list.empty:SetText(L["No conversations yet. Whispers from customers land here."])
  rows = UI.Pool(newRow)
  panel:HookScript("OnHide", hideMenu)

  local divider = panel:CreateTexture(nil, "BORDER")
  divider:SetPoint("TOPLEFT", PAD + LIST_WIDTH + 3, -(TOP - 8))
  divider:SetPoint("BOTTOMLEFT", PAD + LIST_WIDTH + 3, PAD)
  divider:SetWidth(1)
  UI.Paint(divider, C.white, 0.06)

  panel.who = UI.Title(panel, 16, C.text)
  panel.who:SetPoint("TOPLEFT", CHAT_X, -(TOP - 8))
  panel.who:SetWidth(CHAT_WIDTH)
  -- Their name, to paste in the search of the blocked players.
  if ns.small then
    panel.copy = CreateFrame("Button", nil, panel)
  else
    panel.copy = UI.Button(panel, UI.Upper(L["Copy"]), 40, 18, C.surface, C.soft)
    panel.copy.label:SetFont(UI.TITLE_FONT, 11, "")
  end
  panel.copy:SetScript("OnClick", function() ns.Clip.Copy(panel.who:GetText()) end)
  -- Whose other character this is. A click links or unlinks.
  panel.alt = UI.Button(panel, "", 58, 18, C.surface, C.soft)
  panel.alt.label:SetFont(UI.TITLE_FONT, 11, "")
  panel.alt:SetScript("OnClick", function()
    local name = panel.who:GetText()
    if ns.Alts.Of(ns.Key(name)) then ns.Alts.Unlink(name) else ns.AltPicker.Open(panel, name) end
  end)
  panel.state = UI.Label(panel, 12, C.soft)
  panel.state:SetPoint("TOPLEFT", panel.who, "BOTTOMLEFT", 0, -3)
  panel.state:SetWidth(CHAT_WIDTH)

  panel.mic = CreateFrame("Button", nil, panel)
  panel.mic:SetSize(ns.small and 40 or 28, ns.small and 32 or 28)
  panel.mic:SetPoint("TOPRIGHT", -PAD - 4, -(TOP - 10))
  panel.mic.bg = UI.Box(panel.mic)
  panel.mic.icon = panel.mic:CreateTexture(nil, "ARTWORK")
  panel.mic.icon:SetTexture(UI.MIC)
  panel.mic.icon:SetSize(ns.small and 24 or 18, ns.small and 24 or 18)
  panel.mic.icon:SetPoint("CENTER")
  panel.mic:SetScript("OnClick", toggleVoice)
  UI.Tooltip(panel.mic, L["Speak to this customer"],
    L["Lit: hold your talk button (R4) and what you say goes to this customer. Click it again, click in the game or close this window, and it goes to the game's chat as always."])
  panel.voice = UI.Title(panel, ns.small and 18 or 13, C.gold)
  panel.ear = ns.Ear.Plate(panel, ns.small)
  panel.ear:SetPoint("BOTTOMLEFT", CHAT_X, BOTTOM)
  panel.ear:SetScript("OnClick", function()
    if not ns.Voice.Key() then TalkPanel.VoiceHere() end
    field:SetFocus()
  end)
  panel.ear:Hide()
  panel.voice:SetPoint("LEFT", panel.ear, "RIGHT", 8, 0)
  panel.voice:Hide()
  panel:HookScript("OnHide", function() ns.Voice.Off() end)

  history = newScroll(panel, CHAT_WIDTH)
  history:SetPoint("TOPLEFT", CHAT_X, -(TOP + 32))
  history:SetPoint("BOTTOMLEFT", CHAT_X, BOTTOM)
  history:SetWidth(CHAT_WIDTH)
  bubbles = UI.Pool(newBubble)

  buildInput()
  buildQuick()
  buildTab(main)
  if not ns.small then
    buildSides()
    placePanel()
  end
  if ns.small then
    for _, part in ipairs({ title, wipe, rule, list, list.empty, divider, tab }) do part:Hide() end
    for _, chip in ipairs(panel.chips) do chip:Hide() end
    close:Hide()
    panel.who:SetFont(UI.TITLE_FONT, 22, "")
    panel.who:SetWidth(148)
    panel.state:SetFont(UI.BODY_FONT, 15, "")
    history:SetPoint("TOPLEFT", CHAT_X, -52)
    panel.reply = UI.Button(panel, UI.Upper(L["Reply"]), 64, 32, C.surface, C.text)
    panel.reply.label:SetFont(UI.TITLE_FONT, 16, "")
    panel.reply:SetPoint("TOPRIGHT", -PAD, -7)
    panel.reply:SetScript("OnClick", function()
      replying = not replying
      TalkPanel:Follow()
    end)
    panel.back = UI.Button(panel, UI.Upper(L["To current"]), 104, 32, C.gold, C.ground)
    panel.back.label:SetFont(UI.TITLE_FONT, 16, "")
    panel.back:SetPoint("RIGHT", panel.reply, "LEFT", -6, 0)
    panel.back:SetScript("OnClick", function()
      ns.Voice.Off()
      picked = nil
      TalkPanel:Follow()
    end)
    -- History on the Deck: one conversation at a time, older and newer.
    panel.hist = UI.Button(panel, UI.Upper(L["History"]), 74, 32, C.surface, C.text)
    panel.hist.label:SetFont(UI.TITLE_FONT, 16, "")
    panel.hist:SetPoint("RIGHT", panel.reply, "LEFT", -6, 0)
    panel.hist:SetScript("OnClick", function()
      ns.Voice.Off()
      TalkPanel.past, TalkPanel.bad, picked, replying = 1, false, nil, false
      TalkPanel.ShowPast()
    end)
    panel.mic:ClearAllPoints()
    panel.mic:SetPoint("RIGHT", panel.hist, "LEFT", -6, 0)
    panel.back:ClearAllPoints()
    panel.back:SetPoint("RIGHT", panel.mic, "LEFT", -6, 0)
    panel.back:SetWidth(54)
    panel.back.label:SetText(UI.Upper(L["Back"]))
    panel.older = UI.Button(panel, UI.Upper(L["Older"]), 64, 32, C.surface, C.text)
    panel.newer = UI.Button(panel, UI.Upper(L["Newer"]), 64, 32, C.surface, C.text)
    panel.close = UI.Button(panel, UI.Upper(L["Close"]), 64, 32, C.gold, C.ground)
    for _, button in ipairs({ panel.older, panel.newer, panel.close }) do button.label:SetFont(UI.TITLE_FONT, 16, "") end
    panel.close:SetPoint("TOPRIGHT", -PAD, -7)
    panel.newer:SetPoint("RIGHT", panel.close, "LEFT", -4, 0)
    panel.older:SetPoint("RIGHT", panel.newer, "LEFT", -4, 0)
    -- The same list as the My bad tab of the big window, one at a time.
    panel.badOnly = UI.Button(panel, UI.Upper(L["My bad"]), 70, 32, C.surface, C.text)
    panel.badOnly.label:SetFont(UI.TITLE_FONT, 16, "")
    panel.badOnly:SetPoint("RIGHT", panel.older, "LEFT", -4, 0)
    panel.badOnly:SetScript("OnClick", function()
      TalkPanel.bad, TalkPanel.past = not TalkPanel.bad, 1
      TalkPanel.ShowPast()
    end)
    panel.older:SetScript("OnClick", function() TalkPanel.past = TalkPanel.past + 1 TalkPanel.ShowPast() end)
    panel.newer:SetScript("OnClick", function() TalkPanel.past = math.max(1, TalkPanel.past - 1) TalkPanel.ShowPast() end)
    panel.close:SetScript("OnClick", function() TalkPanel:Follow() end)
    panel.now = UI.Title(panel, 15, C.good, "RIGHT")
    panel.now:SetPoint("RIGHT", panel.mic, "LEFT", -8, 0)
    panel.now:SetText(L["Current"])
    field:SetFont(UI.BODY_FONT, 18, "")
    -- The pad's cursor works in it.
    if type(ConsolePort) == "table" and ConsolePort.AddInterfaceCursorFrame then
      pcall(ConsolePort.AddInterfaceCursorFrame, ConsolePort, "PortalShopV2Talk")
    end
    local wait = 0
    panel:HookScript("OnUpdate", function(_, elapsed)
      wait = wait + elapsed
      if wait < 1 then return end
      wait = 0
      if not picked and not TalkPanel.past and currentKey() ~= selected then TalkPanel:Follow() end
    end)
  end
  panel:Hide()
  ns.Talk.onChange = function()
    paintTab()
    if not ns.small and profile().talkAutoOpen and not panel:IsShown() and ns.Talk.Unread() > 0 then TalkPanel:Toggle(true) end
    later()
  end
  panel:SetScript("OnShow", later)
  if profile().talkOpen or ns.small then TalkPanel:Toggle(true) end
  paintTab()
end

function TalkPanel:OnEnable()
  self:RegisterMessage(ns.CHANGED, function()
    if not panel then build() end
    if panel and panel:IsShown() then later() end
    if panel then showPill(ns.MainWindow:Frame()) end
  end)
  C_Timer.After(0.5, build)
end
