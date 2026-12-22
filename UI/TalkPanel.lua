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

local WIDTH = 460
local GAP = 14
local PAD = 12
local TOP = 66
local LIST_WIDTH = 160
local ROW_HEIGHT = 40
local ROW_GAP = 4
local CHAT_X = PAD + LIST_WIDTH + 10
local CHAT_WIDTH = WIDTH - CHAT_X - PAD - 6
local BUBBLE_MAX = CHAT_WIDTH - 40
local BUBBLE_PAD = 7
local META_HEIGHT = 13
local LINE_GAP = 6
local INPUT_HEIGHT = 26
local QUICK_HEIGHT = 20
local BOTTOM = PAD + QUICK_HEIGHT + 6 + INPUT_HEIGHT + 8
local TAB_WIDTH, TAB_HEIGHT = 14, 64
local PULSE_TIME = 0.9
local SCROLL_STEP = 40

local FILTERS = {
  { key = "all", text = L["All"] },
  { key = "portal", text = L["Portals"] },
  { key = "supply", text = L["Water"] },
  { key = "waiting", text = L["Waiting"] },
}

local WHO = {
  them = { fill = C.surface, edge = C.dim, tag = nil },
  auto = { fill = { 0.07, 0.15, 0.25 }, edge = C.accent, tag = L["auto"] },
  me = { fill = { 0.16, 0.13, 0.05 }, edge = C.gold, tag = L["you"] },
}
local VIA = { party = L["party"], say = L["say"], chat = L["chat"] }

local QUICK_LINES = 1

-- Small window: no list of its own, the customers are the list.
local function shrink()
  PAD, GAP, TOP, LIST_WIDTH, WIDTH = 10, 6, 24, 0, 300
  CHAT_X, CHAT_WIDTH = PAD, WIDTH - PAD * 2
  BUBBLE_MAX = CHAT_WIDTH - 24
  QUICK_HEIGHT, QUICK_LINES, INPUT_HEIGHT = 52, 2, 28
  BOTTOM = PAD + QUICK_HEIGHT + 6 + INPUT_HEIGHT + 8
end

local panel, tab, list, history, field
local rows, bubbles
local filter, selected = "all", nil
local pending = false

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
local function statusOf(key)
  local parts = {}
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
    return "pending"
  end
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

local function shown(talk)
  -- Lost (in another group, declined, no answer) leave the list until they write again.
  local last = talk.lines[#talk.lines]
  if last and last.who ~= "them" and talk.key ~= selected and TalkPanel.Outcome(talk) == "lost" then return false end
  local portal, water = ns.Talk.Tags(talk)
  if filter == "portal" then return portal end
  if filter == "supply" then return water end
  if filter == "waiting" then return talk.waiting == true end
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
  row.pill = CreateFrame("Frame", nil, row)
  row.pill:SetHeight(14)
  row.pill:SetPoint("TOPRIGHT", -5, -5)
  row.pill.bg = UI.Box(row.pill)
  row.pill.text = UI.Title(row.pill, 10, C.text, "CENTER")
  row.pill.text:SetPoint("CENTER", 0, 0)
  row.last = UI.Label(row, 11, C.dim)
  row.last:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
  row.last:SetWidth(LIST_WIDTH - 20)
  row.dot = UI.Dot(row, 7, "OVERLAY", C.accent)
  row.dot:SetPoint("BOTTOMRIGHT", -7, 8)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      TalkPanel:Menu(self)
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

local function showList(talks)
  rows.Reset()
  local y = 0
  for _, talk in ipairs(talks) do
    local row = rows.Get()
    row.key = talk.key
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    local picked = talk.key == selected
    row.bg:SetColor(picked and C.raised or C.surface)
    row.name:SetText(talk.pinned and ("* " .. talk.name) or talk.name)
    UI.Color(row.name, classColor(talk.key))
    row.last:SetText(lastLine(talk))
    local unread = (talk.unread or 0) > 0
    row.dot:SetShown(unread)
    local outcome, owed = TalkPanel.Outcome(talk)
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
    row:SetAlpha(1)
    y = y + ROW_HEIGHT + ROW_GAP
  end
  list.child:SetHeight(math.max(1, y))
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
  bubble.text = UI.Label(bubble, ns.small and 15 or 12, C.text)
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
  if line.via and VIA[line.via] then meta = meta .. "  ·  " .. UI.Upper(VIA[line.via]) end
  bubble.meta:SetText(meta)
  UI.Color(bubble.meta, look.tag and look.edge or C.faint)
  return height + 2 + META_HEIGHT + LINE_GAP
end

local function toBottom()
  C_Timer.After(0, function()
    if history then history:SetVerticalScroll(history:GetVerticalScrollRange() or 0) end
  end)
end

local function showTalk(talk)
  bubbles.Reset()
  panel.who:SetText(talk and talk.name or L["Pick a conversation"])
  UI.Color(panel.who, talk and classColor(talk.key) or C.dim)
  panel.state:SetText(talk and statusOf(talk.key) or "")
  panel.quick:SetShown(talk ~= nil)
  field:SetShown(talk ~= nil)
  panel.send:SetShown(talk ~= nil)
  if not talk then
    history.child:SetHeight(1)
    return
  end
  local y = 4
  for _, line in ipairs(talk.lines) do
    local bubble = bubbles.Get()
    bubble.line, bubble.who = line, talk.name
    bubble:EnableMouse(hiddenId(line) ~= nil)
    if line.who == "event" then y = y + placeEvent(bubble, line, y) else y = y + placeMessage(bubble, line, y) end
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
  if key and not field:HasFocus() and ns.Templates.IsBlank(field:GetText() or "") then
    selected = key
    list:SetVerticalScroll(0)
  end
  return key
end

function TalkPanel:Refresh()
  pending = false
  if not panel or not panel:IsShown() then return end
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
  if current and not current.keepUnread then ns.Talk.Read(selected) end
  for _, chip in ipairs(panel.chips) do
    local on = chip.key == filter
    chip.bg:SetColor(on and C.accent or C.surface)
    UI.Color(chip.label, on and C.ground or C.soft)
  end
  if not ns.small then showList(talks) end
  showTalk(ns.Talk.Get(selected))
end

local function later()
  if pending then return end
  pending = true
  C_Timer.After(0.05, function() TalkPanel:Refresh() end)
end

-- Answering yourself --------------------------------------------------------

local function sendTyped()
  local text = field:GetText()
  field:SetText("")
  field:ClearFocus()
  local talk = ns.Talk.Get(selected)
  if talk and text and not ns.Templates.IsBlank(text) then ns.Talk.Send(talk.name, text) end
  TalkPanel:Refresh()
end

local function quickAction(action)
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

local function buildChips()
  panel.chips = {}
  local x = -42
  for i = #FILTERS, 1, -1 do
    local item = FILTERS[i]
    local chip = CreateFrame("Button", nil, panel)
    chip.key = item.key
    chip.bg = UI.Box(chip)
    chip.label = UI.Title(chip, 11, C.soft)
    chip.label:SetPoint("CENTER")
    chip.label:SetText(UI.Upper(item.text))
    local width = math.max(44, chip.label:GetStringWidth() + 14)
    chip:SetSize(width, 20)
    chip:SetPoint("TOPRIGHT", x, -16)
    x = x - width - 4
    chip:SetScript("OnClick", function()
      filter = item.key
      TalkPanel:Refresh()
    end)
    panel.chips[#panel.chips + 1] = chip
  end
end

local function buildQuick()
  local quick = CreateFrame("Frame", nil, panel)
  quick:SetPoint("BOTTOMLEFT", CHAT_X, PAD)
  quick:SetSize(CHAT_WIDTH, QUICK_HEIGHT)
  local actions = {
    { "price", L["Price"], L["Sends them the price (and asks where to, or what they want)."] },
    { "where", L["Where to?"], L["Asks which city, with the cities you can port to from here."] },
    { "invite", L["Invite"], L["Invites them to your group now."] },
    { "kick", L["Kick"], L["Removes them from your group."] },
    { "forget", L["Clear"], L["Removes this conversation from the list."] },
  }
  if ns.small then
    table.insert(actions, 4, { "spot", L["Where I am"], L["Tells them where you stand, with a pin for their map."] })
    local width, height = math.floor((CHAT_WIDTH - 8) / 3), (QUICK_HEIGHT - 4) / QUICK_LINES
    for i, action in ipairs(actions) do
      local button = UI.Button(quick, action[2], width, height, C.surface, C.soft)
      button.label:SetFont(UI.TITLE_FONT, 13, "")
      button:SetPoint("TOPLEFT", (i - 1) % 3 * (width + 4), -math.floor((i - 1) / 3) * (height + 4))
      button:SetScript("OnClick", function() quickAction(action[1]) end)
    end
    panel.quick = quick
    return
  end
  local x = 0
  for _, action in ipairs(actions) do
    local button = UI.Button(quick, UI.Upper(action[2]), 10, QUICK_HEIGHT, C.surface, C.soft)
    button.label:SetFont(UI.TITLE_FONT, 11, "")
    local width = button.label:GetStringWidth() + 14
    button:SetWidth(width)
    button:SetPoint("LEFT", x, 0)
    x = x + width + 4
    button:SetScript("OnClick", function() quickAction(action[1]) end)
    UI.Tooltip(button, action[2], action[3])
  end
  panel.quick = quick
end

local function buildInput()
  field = UI.Field(panel, CHAT_WIDTH - 66, INPUT_HEIGHT)
  field:SetPoint("BOTTOMLEFT", CHAT_X, PAD + QUICK_HEIGHT + 6)
  field:SetMaxLetters(250)
  field:SetScript("OnEnterPressed", sendTyped)
  field:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local send = UI.Button(panel, UI.Upper(L["Send"]), 60, INPUT_HEIGHT, C.accent, C.ground)
  send:SetPoint("LEFT", field, "RIGHT", 6, 0)
  send:SetScript("OnClick", sendTyped)
  panel.send = send
end

local function paintTab()
  if not tab then return end
  local open = panel and panel:IsShown()
  tab.arrow:SetText(open and "<" or ">")
  local unread = ns.Talk.Unread() > 0
  tab.unread = unread and not open
  UI.Color(tab.arrow, tab.unread and C.accent or C.soft)
  tab.bg:SetColor(tab.unread and { 0.07, 0.15, 0.25 } or C.surface)
end

function TalkPanel:Toggle(show)
  if not panel then return end
  if show == nil then show = not panel:IsShown() end
  panel:SetShown(show)
  if not ns.small then profile().talkOpen = show end
  paintTab()
  if show then self:Refresh() end
end

-- Small window: a customer was clicked. The same one again closes it.
function TalkPanel:Open(key, name)
  if not panel then return end
  if panel:IsShown() and selected == key then return self:Toggle(false) end
  if not ns.Talk.Get(key) then ns.Talk.Add(name, "event", L["no messages yet"]) end
  selected = key
  self:Toggle(true)
end

local function buildTab(main)
  tab = CreateFrame("Button", nil, main)
  tab:SetSize(TAB_WIDTH, TAB_HEIGHT)
  tab:SetPoint("LEFT", main, "RIGHT", 0, 0)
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

local function build()
  local main = ns.MainWindow:Frame()
  if not main or panel then return end
  if ns.small then shrink() end
  panel = CreateFrame("Frame", "PortalShopV2Talk", main)
  panel:SetWidth(WIDTH)
  panel:SetPoint("TOPLEFT", main, "TOPRIGHT", GAP, 0)
  panel:SetPoint("BOTTOMLEFT", main, "BOTTOMRIGHT", GAP, 0)
  panel:EnableMouse(true)
  UI.Window(panel)
  local title = UI.Title(panel, 17, C.text)
  title:SetPoint("TOPLEFT", PAD + 6, -16)
  title:SetText(UI.Upper(L["Conversations"]))
  local close = UI.Close(panel, function() TalkPanel:Toggle(false) end)
  close:SetPoint("TOPRIGHT", -8, -14)
  buildChips()
  -- Clear all: the first click asks, a second within a few seconds clears.
  local wipe = UI.Button(panel, UI.Upper(L["Clear all"]), LIST_WIDTH - 6, 22, C.surface, C.dim)
  wipe.label:SetFont(UI.TITLE_FONT, 11, "")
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
  UI.Tooltip(wipe, L["Clear all"], L["Deletes every conversation. Click twice to confirm."])
  local rule = panel:CreateTexture(nil, "BORDER")
  rule:SetPoint("TOPLEFT", 1, -48)
  rule:SetPoint("TOPRIGHT", -1, -48)
  rule:SetHeight(1)
  UI.Paint(rule, C.white, 0.06)

  list = newScroll(panel, LIST_WIDTH - 6)
  list:SetPoint("TOPLEFT", PAD, -(TOP - 8))
  list:SetPoint("BOTTOMLEFT", PAD, PAD + 28)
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
  panel.state = UI.Label(panel, 12, C.soft)
  panel.state:SetPoint("TOPLEFT", panel.who, "BOTTOMLEFT", 0, -3)
  panel.state:SetWidth(CHAT_WIDTH)

  history = newScroll(panel, CHAT_WIDTH)
  history:SetPoint("TOPLEFT", CHAT_X, -(TOP + 32))
  history:SetPoint("BOTTOMLEFT", CHAT_X, BOTTOM)
  history:SetWidth(CHAT_WIDTH)
  bubbles = UI.Pool(newBubble)

  buildInput()
  buildQuick()
  buildTab(main)
  if ns.small then
    for _, part in ipairs({ title, wipe, rule, list, list.empty, divider, tab }) do part:Hide() end
    for _, chip in ipairs(panel.chips) do chip:Hide() end
    panel.who:SetFont(UI.TITLE_FONT, 18, "")
    panel.who:SetWidth(CHAT_WIDTH - 30)
    if UISpecialFrames then table.insert(UISpecialFrames, "PortalShopV2Talk") end
    -- The pad's cursor works in it while it is open; B closes it.
    if type(ConsolePort) == "table" and ConsolePort.AddInterfaceCursorFrame then
      pcall(ConsolePort.AddInterfaceCursorFrame, ConsolePort, "PortalShopV2Talk")
    end
  end
  panel:Hide()
  ns.Talk.onChange = function()
    paintTab()
    if not ns.small and profile().talkAutoOpen and not panel:IsShown() and ns.Talk.Unread() > 0 then TalkPanel:Toggle(true) end
    later()
  end
  panel:SetScript("OnShow", later)
  if profile().talkOpen and not ns.small then TalkPanel:Toggle(true) end
  paintTab()
end

function TalkPanel:OnEnable()
  self:RegisterMessage(ns.CHANGED, function()
    if not panel then build() end
    if panel and panel:IsShown() then later() end
  end)
  C_Timer.After(0.5, build)
end
