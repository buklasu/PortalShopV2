local _, ns = ...

local UI = ns.UI
local C = UI.C
local Tavern = ns.Tavern

local TavernPanel = ns.addon:NewModule("TavernPanel", "AceEvent-3.0")
ns.TavernPanel = TavernPanel

-- The Inn Finder window: people found on the left, the talk with the one you pick
-- on the right, one row of ready answers below. A window of its own: it opens
-- with the shop closed and the main window hidden.

local WIDTH, HEIGHT = 502, 600
local PAD = 12
local HEAD = 58
local FOOT = 34
local LIST_WIDTH = 168
local ROW_HEIGHT, ROW_GAP = 42, 4
local CHAT_X = PAD + LIST_WIDTH + 13
local CHAT_WIDTH = WIDTH - CHAT_X - PAD - 4
local BUBBLE_MAX = CHAT_WIDTH - 34
local BUBBLE_PAD = 7
local META_HEIGHT = 13
local LINE_GAP = 6
local QUICK_HEIGHT, INPUT_HEIGHT = 26, 28
local INPUT_Y = FOOT + 2
local QUICK_Y = INPUT_Y + INPUT_HEIGHT + 7
local BODY_BOTTOM = QUICK_Y + QUICK_HEIGHT + 9
local HINT_HEIGHT = 62
local PICK_ROW = 24
local EVERYWHERE = "EVERYWHERE"
local SCROLL_NAME = "PortalShopV2TavernScroll"

local STATUS = {
  new = { "NEW", C.dim },
  waiting = { "WAITING", C.soft },
  haggle = { "HAGGLING", C.gold },
  agreed = { "AGREED", C.good },
  group = { "IN GROUP", C.accent },
  ported = { "TELEPORTED", C.good },
  paid = { "PAID", C.good },
  no = { "REFUSED", C.bad },
  failed = { "NOT NOW", C.gold },
  done = { "ENDED", C.dim },
}
local FILTERS = { { "all", "ALL" }, { "agreed", "AGREED" }, { "waiting", "WAITING" } }
local NEXT = { new = "ask", haggle = "raise", agreed = "invite", group = "scroll", ported = "pay", paid = "finish" }
local WHO = {
  them = { fill = C.surface, edge = C.dim, side = "LEFT" },
  auto = { fill = { 0.07, 0.15, 0.25 }, edge = C.accent, tag = "AUTO", side = "RIGHT" },
  me = { fill = { 0.16, 0.13, 0.05 }, edge = C.gold, tag = "YOU", side = "RIGHT" },
}

local panel, list, history, field, scrollButton
local rows, bubbles
local picks, filters, buttons = {}, {}, {}
local filter, selected = "all", nil
local appliedMacro
local pending = false

local function person()
  return Tavern:Get(selected)
end

local function classColor(who)
  local color = who.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[who.class]
  return color and { color.r, color.g, color.b } or C.text
end

local function inFight()
  if not InCombatLockdown() then return false end
  ns.Print("Inn Finder cannot be opened or closed in combat.")
  return true
end

-- A button whose colour can change while the mouse is on it.
local function dress(button, text, size)
  button.bg = UI.Box(button)
  button.label = UI.Title(button, size or 12, C.text, "CENTER")
  button.label:SetPoint("CENTER")
  button.label:SetText(text)
  button.label:SetShadowOffset(0, 0)
  local function paint()
    local fill = button.fill or C.surface
    button.bg:SetColor(button.over and not button.dead and UI.Lighten(fill, 0.12) or fill)
  end
  function button.Set(fill, color, dead)
    button.fill, button.dead = fill, dead
    UI.Color(button.label, color)
    paint()
  end
  button:HookScript("OnEnter", function() button.over = true paint() end)
  button:HookScript("OnLeave", function() button.over = false paint() end)
  button.Set(C.surface, C.soft)
  return button
end

local function newButton(parent, text, width, height, size)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)
  return dress(button, text, size)
end

-- Left column -----------------------------------------------------------------

local function newRow()
  local row = CreateFrame("Button", nil, list.child)
  row:SetSize(LIST_WIDTH - 4, ROW_HEIGHT)
  row.bg = UI.Box(row)
  row.strip = row:CreateTexture(nil, "ARTWORK")
  row.strip:SetPoint("TOPLEFT")
  row.strip:SetPoint("BOTTOMLEFT")
  row.strip:SetWidth(3)
  row.level = UI.Label(row, 11, C.dim, nil, "RIGHT")
  row.level:SetPoint("TOPRIGHT", -7, -6)
  row.name = UI.Title(row, 14, C.text)
  row.name:SetPoint("TOPLEFT", 10, -5)
  row.status = UI.Label(row, 11, C.dim)
  row.status:SetPoint("BOTTOMLEFT", 10, 6)
  row.status:SetWidth(LIST_WIDTH - 20)
  row.city = UI.Label(row, 11, C.dim, nil, "RIGHT")
  row.city:SetPoint("BOTTOMRIGHT", -7, 6)
  row.city:SetWidth(LIST_WIDTH - 82)
  row.dot = UI.Dot(row, 6, "OVERLAY", C.accent)
  row.dot:SetPoint("LEFT", row.status, "LEFT", -7, 0)
  row:SetScript("OnClick", function(self)
    selected = self.key
    TavernPanel:Refresh()
  end)
  row:SetScript("OnEnter", function(self) self.bg:SetColor(C.raised) end)
  row:SetScript("OnLeave", function(self) self.bg:SetColor(self.key == selected and C.raised or C.surface) end)
  return row
end

local function statusText(who)
  if who.status == "new" and who.helped then return "HELPED YOU", C.gold end
  if who.status == "new" and Tavern:IsThere(who) then return "IN TOWN", C.good end
  local look = STATUS[who.status] or STATUS.new
  local text = look[1]
  if who.status == "haggle" and who.want then text = text .. " · " .. string.upper(ns.Money.Text(who.want)) end
  if who.status == "agreed" and who.price then text = text .. " · " .. string.upper(ns.Money.Text(who.price)) end
  return text, look[2]
end

local function showList(people)
  rows.Reset()
  local y = 0
  for _, who in ipairs(people) do
    local row = rows.Get()
    row.key = who.key
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    row.bg:SetColor(who.key == selected and C.raised or C.surface)
    row.level:SetText(who.level and tostring(who.level) or "")
    row.name:SetWidth(LIST_WIDTH - 44)
    row.name:SetText(who.name)
    UI.Color(row.name, classColor(who))
    local text, color = statusText(who)
    row.status:SetText(text)
    UI.Color(row.status, color)
    UI.Paint(row.strip, color)
    row.city:SetText(who.status == "new" and (who.zone or Tavern.PlaceOf(who)) or "")
    row.dot:SetShown(who.unread == true)
    y = y + ROW_HEIGHT + ROW_GAP
  end
  list.child:SetHeight(math.max(1, y))
  panel.empty:SetShown(#people == 0)
end

-- The talk --------------------------------------------------------------------

local function newBubble()
  local bubble = CreateFrame("Frame", nil, history.child)
  bubble.bg = UI.Box(bubble)
  bubble.edge = bubble:CreateTexture(nil, "ARTWORK")
  bubble.edge:SetWidth(2)
  bubble.text = UI.Label(bubble, 13, C.text)
  bubble.text:SetWordWrap(true)
  bubble.text:SetNonSpaceWrap(true)
  bubble.meta = UI.Label(bubble, 10, C.faint)
  return bubble
end

local function placeLine(bubble, line, y)
  local look = WHO[line.who]
  bubble:ClearAllPoints()
  bubble.text:ClearAllPoints()
  bubble.meta:ClearAllPoints()
  bubble.edge:ClearAllPoints()
  bubble.bg:SetShown(look ~= nil)
  bubble.edge:SetShown(look ~= nil)
  if not look then
    bubble.text:SetWidth(CHAT_WIDTH - 20)
    bubble.text:SetJustifyH("CENTER")
    UI.Color(bubble.text, C.dim)
    bubble.text:SetText(line.at .. "  " .. line.text)
    local height = bubble.text:GetStringHeight() + 4
    bubble:SetSize(CHAT_WIDTH - 20, height)
    bubble:SetPoint("TOPLEFT", 6, -y)
    bubble.text:SetPoint("TOPLEFT", 0, -2)
    bubble.meta:SetText("")
    return height + LINE_GAP
  end
  bubble.bg:SetColor(look.fill)
  bubble.text:SetJustifyH("LEFT")
  UI.Color(bubble.text, C.text)
  bubble.text:SetWidth(BUBBLE_MAX - BUBBLE_PAD * 2)
  bubble.text:SetText(line.text)
  local width = math.min(BUBBLE_MAX, math.max(40, bubble.text:GetStringWidth() + BUBBLE_PAD * 2 + 2))
  bubble.text:SetWidth(width - BUBBLE_PAD * 2)
  local height = bubble.text:GetStringHeight() + BUBBLE_PAD * 2 - 2
  bubble:SetSize(width, height)
  bubble:SetPoint("TOP" .. look.side, history.child, "TOP" .. look.side, look.side == "RIGHT" and -4 or 0, -y)
  bubble.text:SetPoint("TOPLEFT", BUBBLE_PAD, -BUBBLE_PAD + 1)
  bubble.edge:SetPoint("TOP" .. look.side)
  bubble.edge:SetPoint("BOTTOM" .. look.side)
  UI.Paint(bubble.edge, look.edge)
  bubble.meta:SetPoint("TOP" .. look.side, bubble, "BOTTOM" .. look.side, 0, -2)
  bubble.meta:SetText(look.tag and (line.at .. " · " .. look.tag) or line.at)
  UI.Color(bubble.meta, look.edge)
  return height + META_HEIGHT + LINE_GAP
end

local shownKey, shownLines
local function showTalk(who)
  local count = who and #who.lines or 0
  if shownKey == selected and shownLines == count then return end
  shownKey, shownLines = selected, count
  bubbles.Reset()
  local y = 0
  if who then
    for _, line in ipairs(who.lines) do y = y + placeLine(bubbles.Get(), line, y) end
  end
  history.child:SetHeight(math.max(1, y))
  C_Timer.After(0, function() history:SetVerticalScroll(history:GetVerticalScrollRange() or 0) end)
end

-- What to do next -------------------------------------------------------------

local function groupHint(who)
  if Tavern.Casting() then return "Using the scroll. Stand still and click OK when the game asks.", "accent" end
  if Tavern:Scrolls() < 1 then return "In your group, but you have no Scroll of Liminal Passage in your bags.", "warn" end
  if not ns.IsResting() then return "In your group. Rest first yourself: go into an inn or a city.", "warn" end
  -- From far away the game sees them in your group only after a while.
  local wait = who.joinedAt and 40 - (GetTime() - who.joinedAt) or 0
  if wait > 0 then
    return string.format("Joined. The game needs up to 40 seconds before the scroll works: %d. You can try earlier.", math.ceil(wait)), "accent"
  end
  local yards, zone = Tavern:FromInn(who)
  local where = ""
  if yards and yards <= 30 then
    where = "At the innkeeper. "
  elseif yards then
    where = string.format("About %d yards from the innkeeper. ", math.floor(yards / 10 + 0.5) * 10)
  elseif zone then
    where = "Now in: " .. zone .. ". "
  end
  local dear = who.want and who.want > (who.price or 0)
    and string.format(" Careful, they mentioned %s.", ns.Money.Text(who.want)) or ""
  return where .. "Click SCROLL, then OK in the game window." .. dear, yards and yards > 30 and "warn" or "accent"
end

local function hint(who)
  local note = Tavern:Note()
  if note then return note, "warn" end
  if not who and Tavern:Wait() == 0 and #Tavern:List(filter) > 0 then
    return "Click someone in the list on the left to write to them.", "accent"
  end
  if not who then
    local upcoming = Tavern:NextSearch()
    return upcoming and ("Click SEARCH. Now: " .. upcoming .. ".") or "Click SEARCH.", "accent"
  end
  local money = ns.Money.Text
  local status = who.status
  if status == "new" then
    local mage = who.class == "MAGE" or who.class == "WARLOCK"
    if Tavern:IsThere(who) then
      return "Now in " .. (who.zone or Tavern.PlaceOf(who)) .. ". Click ASK to write to: " .. who.name .. ".", "good"
    end
    return (who.zone and ("Now: " .. who.zone .. ". ") or "") .. (mage and "Ask them first. " or "")
      .. "Click ASK to write to: " .. who.name .. ".", "accent"
  elseif status == "waiting" then
    return "Waiting for an answer.", "info"
  elseif status == "haggle" then
    local want, max = who.want or 0, Tavern:Max()
    return string.format("Wants %s, your limit is %s. Click %s to tell them, or write your own offer.", money(want),
      money(max), string.upper(money(max))), "warn"
  elseif status == "agreed" and who.grouped then
    return "They are in another group. Click INVITE ME to ask them for an invite.", "warn"
  elseif status == "agreed" then
    return string.format("Agreed for %s. Click INVITE or accept their invite.", money(who.price)), "good"
  elseif status == "group" then
    return groupHint(who)
  elseif status == "ported" then
    return string.format("Teleported. Walk up to them and click TRADE: %s.", money(who.price)), "good"
  elseif status == "paid" and not who.ported and Tavern:Unit(who.key) then
    return groupHint(who)
  elseif status == "paid" then
    return "Paid, and thanked. Click END when you are done.", "good"
  elseif status == "no" then
    return "They said no. END closes the talk.", "bad"
  elseif status == "failed" then
    return "Cannot right now. END closes the talk; you can ask them again any time.", "warn"
  end
  return "Closed. The next search lists them again.", "info"
end

local HOT = { pay = C.good, raise = C.gold }

local function showButtons(who)
  -- Every button works at any time; the bright one is only the usual next step.
  local nextUp = who and NEXT[who.status]
  if who and who.paid and not who.ported and Tavern:Unit(who.key) then nextUp = "scroll" end
  buttons.ask.label:SetText("ASK " .. string.upper(ns.Money.Text(Tavern:Offer())))
  buttons.raise.label:SetText(string.upper(ns.Money.Text(Tavern:Max())))
  buttons.pay.label:SetText("TRADE " .. string.upper(ns.Money.Text(who and who.price or Tavern:Offer())))
  buttons.invite.label:SetText(who and who.grouped and "INVITE ME" or "INVITE")
  for key, button in pairs(buttons) do
    if nextUp == key then
      button.Set(HOT[key] or C.accent, C.ground)
    elseif who then
      button.Set(C.raised, C.text)
    else
      button.Set(C.card, C.faint, true)
    end
  end
end

-- The scroll goes through the game's own secure button; it is set up only out
-- of a fight, for the one picked in the list.
local function armScroll(who)
  local macro = Tavern:Macro(who)
  if macro == appliedMacro then return end
  ns.Secure.Run("tavernScroll", function()
    scrollButton:SetAttribute("type", macro and "macro" or nil)
    scrollButton:SetAttribute("macrotext", macro)
    appliedMacro = macro
  end)
end

local function showHead(people)
  panel.found:SetText(string.format("%d PEOPLE · %d IN TOWN · %d TALKS", #people, Tavern:CountThere(), Tavern:Busy()))
  local rest = Tavern:Others()
  panel.others.label:SetText(string.format("TELL THE REST (%d)", rest))
  panel.others.Set(rest > 0 and C.raised or C.card, rest > 0 and C.text or C.faint, rest == 0)
  local town = Tavern:Town()
  if not panel.town:HasFocus() then panel.town:SetText(town and town.name or "") end
  panel.town.empty:SetShown(not panel.town:HasFocus() and town == nil)
  panel.town.hint:SetShown(panel.town:HasFocus() and panel.town:GetText() == "")
  if Tavern:Searching() then
    panel.search.label:SetText("SEARCHING")
    panel.search.Set(C.raised, C.soft, true)
  elseif Tavern:Wait() > 0 then
    panel.search.label:SetText(Tavern:Wait() .. " S")
    panel.search.Set(C.raised, C.soft, true)
  else
    panel.search.label:SetText("SEARCH")
    panel.search.Set(C.accent, C.ground)
  end
  local ready = not Tavern:Searching() and Tavern:Wait() == 0
  panel.again.Set(C.surface, C.text, not ready)
  panel.again.icon:SetAlpha(ready and 1 or 0.35)
  for _, tab in ipairs(filters) do
    local on = tab.key == filter
    tab.Set(on and C.accent or C.surface, on and C.ground or C.soft)
  end
end

local function showFoot()
  local day = Tavern:Day()
  panel.today:SetText(string.format("TODAY %s TELEPORTS · SPENT %s", UI.Colored(tostring(day.ports), C.text),
    UI.Colored(ns.Money.Text(day.gold), C.gold)))
  local resting = ns.IsResting()
  local scrolls = Tavern:Scrolls()
  panel.rest:SetText(string.format("SCROLLS %s · %s", UI.Colored(tostring(scrolls), scrolls > 0 and C.text or C.bad),
    UI.Colored(resting and "RESTING" or "NOT RESTING", resting and C.good or C.bad)))
end

local function showPerson(who)
  panel.who:SetText(who and who.name or "Nobody picked")
  UI.Color(panel.who, who and classColor(who) or C.dim)
  local info = {}
  if who then
    if who.level then info[#info + 1] = who.level .. " " .. (who.className or "") end
    local place = Tavern.PlaceOf(who)
    info[#info + 1] = place
    if who.zone and who.zone ~= place then info[#info + 1] = who.zone end
  end
  panel.info:SetText(table.concat(info, " · "))
  local text, tone = hint(who)
  local look = UI.NOTICE[tone] or UI.NOTICE.info
  panel.hint.text:SetText(text)
  UI.Color(panel.hint.text, look.text)
  panel.hint.bg:SetColor(look.bg)
end

function TavernPanel:Refresh()
  if not panel or not panel:IsShown() then return end
  local people = Tavern:List(filter)
  -- Nobody is picked for you: a whisper only ever goes to a name you clicked.
  if not person() then selected = nil end
  local who = person()
  if who and who.unread then who.unread = nil end
  showHead(people)
  showList(people)
  showPerson(who)
  showTalk(who)
  showButtons(who)
  armScroll(who)
  showFoot()
end

local function later()
  if pending then return end
  pending = true
  C_Timer.After(0.05, function()
    pending = false
    TavernPanel:Refresh()
  end)
end

-- Clicks ----------------------------------------------------------------------

local ACTIONS = {
  ask = function(who) Tavern:Ask(who) end,
  raise = function(who) Tavern:Raise(who) end,
  invite = function(who) Tavern:Invite(who) end,
  pay = function(who) Tavern:Pay(who) end,
  finish = function(who) Tavern:Finish(who) end,
}

local function press(key)
  local who = person()
  if not who then return Tavern.Say("Click someone in the list first.") end
  ACTIONS[key](who)
end

local function sendTyped()
  local text = field:GetText()
  local who = person()
  field:SetText("")
  field:ClearFocus()
  if who then Tavern:Send(who, text) end
end

-- Building --------------------------------------------------------------------

local function newScroll(width)
  local scroll = CreateFrame("ScrollFrame", nil, panel)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(width, 1)
  scroll:SetScrollChild(child)
  scroll.child = child
  scroll:SetWidth(width)
  UI.Scroll(scroll, 46)
  UI.ScrollThumb(scroll, 1)
  return scroll
end

local function line(from, x, y, to, tx, ty, across)
  local rule = panel:CreateTexture(nil, "BORDER")
  rule:SetPoint(from, x, y)
  rule:SetPoint(to, tx, ty)
  if across then rule:SetHeight(1) else rule:SetWidth(1) end
  UI.Paint(rule, C.white, 0.07)
end

local function buildHead()
  local title = UI.Title(panel, 19, C.text)
  title:SetPoint("TOPLEFT", 20, -13)
  title:SetText("INN FINDER")
  panel.found = UI.Label(panel, 11, C.dim)
  panel.found:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
  local close = UI.Close(panel, function() TavernPanel:Toggle(false) end)
  close:SetPoint("TOPRIGHT", -8, -16)
  panel.search = newButton(panel, "SEARCH", 72, 24)
  panel.search:SetPoint("TOPRIGHT", -(28 + 12), -18)
  panel.search:SetScript("OnClick", function() Tavern:Search() end)
  UI.Tooltip(panel.search, "Search", function()
    local upcoming = Tavern:NextSearch()
    return "One click searches one place. People already in the town come first: mages, warlocks, then the rest."
      .. (upcoming and ("\nNow: " .. upcoming .. ".") or "")
  end)
  local again = newButton(panel, "", 24, 24)
  again:SetPoint("RIGHT", panel.search, "LEFT", -4, 0)
  again.icon = again:CreateTexture(nil, "ARTWORK")
  again.icon:SetTexture("Interface\\Buttons\\UI-RefreshButton")
  again.icon:SetSize(15, 15)
  again.icon:SetPoint("CENTER")
  again:SetScript("OnClick", function() Tavern:Again() end)
  UI.Tooltip(again, "Refresh", function()
    local place = Tavern:LastLook()
    return place and ("Looks again: " .. place .. ". Whoever left goes from the list.")
      or "Search for something first."
  end)
  panel.again = again
  local box = UI.Field(panel, 152, 24, C.accent)
  box:SetPoint("RIGHT", again, "LEFT", -4, 0)
  box:SetMaxLetters(30)
  box.empty = UI.Title(box, 13, C.accent)
  box.empty:SetPoint("LEFT", 10, 0)
  box.empty:SetText(EVERYWHERE)
  box.hint = UI.Label(box, 13, C.dim)
  box.hint:SetPoint("LEFT", 10, 0)
  box.hint:SetText("Type where to...")
  box:HookScript("OnEditFocusGained", function(self)
    self:SetText("")
    TavernPanel:Suggest("")
  end)
  box:HookScript("OnEditFocusLost", function() TavernPanel:Refresh() end)
  box:SetScript("OnTextChanged", function(self, typed)
    if typed then TavernPanel:Suggest(self:GetText()) end
  end)
  box:SetScript("OnEnterPressed", function() TavernPanel:Choose(picks[1]) end)
  box:SetScript("OnEscapePressed", function(self)
    panel.picker:Hide()
    self:ClearFocus()
  end)
  UI.Tooltip(box, "Where to?", "Type a town, a zone or a short name, typos are fine. Pick a suggestion, then "
    .. "click SEARCH. Enter picks the first one. EVERYWHERE goes through all inns one by one.")
  panel.town = box
  line("TOPLEFT", 1, -HEAD, "TOPRIGHT", -1, -HEAD, true)
end

-- Suggestions under the field: every town while it is empty, then only what
-- the typed name could mean. The first one is what Enter takes.
local PICK_WIDTH = (WIDTH - PAD * 2 - 4) / 2

local function newPick()
  local pick = newButton(panel.picker, "", PICK_WIDTH, PICK_ROW, 13)
  pick.label:ClearAllPoints()
  pick.label:SetPoint("LEFT", 9, 0)
  pick.count = UI.Title(pick, 12, C.accent, "RIGHT")
  pick.count:SetPoint("RIGHT", -8, 0)
  pick.zone = UI.Label(pick, 11, C.dim, nil, "RIGHT")
  pick.zone:SetPoint("RIGHT", -28, 0)
  pick.zone:SetShadowOffset(0, 0)
  pick:SetScript("OnClick", function(self) TavernPanel:Choose(self, true) end)
  return pick
end

function TavernPanel:Suggest(text)
  local list = {}
  if ns.Templates.IsBlank(text) then
    list[1] = { all = true }
    for _, town in ipairs(Tavern.TOWNS) do
      if not town.capital then list[#list + 1] = { town = town } end
    end
  else
    for i, town in ipairs(Tavern.Match(text)) do
      if i <= 8 then list[i] = { town = town } end
    end
  end
  panel.pool.Reset()
  picks = {}
  local each = math.max(1, math.ceil(#list / 2))
  for i, item in ipairs(list) do
    local pick = panel.pool.Get()
    local town = item.town
    pick.town, pick.all = town, item.all
    pick.label:SetText(town and town.name or EVERYWHERE)
    pick.zone:SetText(town and town.zone ~= town.name and town.zone or item.all and "all inns" or "")
    local first = i == 1
    pick.Set(first and C.accent or C.surface, first and C.ground or C.text)
    UI.Color(pick.zone, first and C.ground or C.dim)
    local count = town and Tavern:CountIn(town) or 0
    pick.count:SetText(count > 0 and tostring(count) or "")
    UI.Color(pick.count, first and C.ground or C.accent)
    -- The zone gets what the name and the number leave, so they never touch.
    local right = count > 0 and 14 + pick.count:GetStringWidth() or 8
    pick.zone:ClearAllPoints()
    pick.zone:SetPoint("RIGHT", -right, 0)
    pick.zone:SetWidth(math.max(10, PICK_WIDTH - 9 - pick.label:GetStringWidth() - 10 - right))
    pick:ClearAllPoints()
    pick:SetPoint("TOPLEFT", 6 + math.floor((i - 1) / each) * (PICK_WIDTH + 4), -6 - ((i - 1) % each) * (PICK_ROW + 2))
    picks[i] = pick
  end
  panel.picker.none:SetShown(#list == 0)
  panel.picker:SetHeight(each * (PICK_ROW + 2) + 12)
  panel.picker:Show()
  self:Refresh()
end

-- Picks it. A click also looks there at once; the game does not take a search
-- from the Enter key, so after Enter SZUKAJ is one click away.
function TavernPanel:Choose(pick, clicked)
  if not pick then return end
  local key = pick.town and pick.town.key or "all"
  Tavern:Pick(key)
  -- First of all, while the click still counts for the game.
  if clicked then Tavern:SearchPicked() end
  panel.picker:Hide()
  panel.town:ClearFocus()
  if not clicked then
    Tavern.Say("Now click SEARCH: " .. Tavern:NextSearch() .. ".")
  end
  self:Refresh()
end

local function buildPicker()
  local picker = CreateFrame("Frame", nil, panel)
  picker:SetFrameLevel(panel:GetFrameLevel() + 20)
  picker:EnableMouse(true)
  picker:SetPoint("TOPLEFT", PAD - 6, -(HEAD + 2))
  picker:SetSize(WIDTH - PAD * 2 + 12, 60)
  UI.Box(picker, "BACKGROUND", -2, -1):SetColor(C.accent, 0.6)
  UI.Box(picker, "BACKGROUND", -1):SetColor(C.panel)
  picker.none = UI.Label(picker, 13, C.dim)
  picker.none:SetPoint("TOPLEFT", 14, -12)
  picker.none:SetText("No inn by that name.")
  picker:SetScript("OnEvent", function(self)
    if self:IsShown() and not self:IsMouseOver() and not panel.town:IsMouseOver() then
      self:Hide()
      panel.town:ClearFocus()
    end
  end)
  pcall(picker.RegisterEvent, picker, "GLOBAL_MOUSE_DOWN")
  picker:Hide()
  panel:HookScript("OnHide", function()
    picker:Hide()
    panel.town:ClearFocus()
  end)
  panel.picker = picker
  panel.pool = UI.Pool(newPick)
end

local function buildList()
  local x = PAD
  for i, entry in ipairs(FILTERS) do
    local tab = newButton(panel, entry[2], 50, 22, 11)
    tab.key = entry[1]
    tab:SetWidth(tab.label:GetStringWidth() + 13)
    tab:SetPoint("TOPLEFT", x, -(HEAD + 9))
    x = x + tab:GetWidth() + 3
    tab:SetScript("OnClick", function(self)
      filter = self.key
      TavernPanel:Refresh()
    end)
    filters[i] = tab
  end
  list = newScroll(LIST_WIDTH - 4)
  list:SetPoint("TOPLEFT", PAD, -(HEAD + 39))
  list:SetPoint("BOTTOMLEFT", PAD, BODY_BOTTOM + 38)
  panel.others = newButton(panel, "", LIST_WIDTH - 4, 24, 12)
  panel.others:SetPoint("BOTTOMLEFT", PAD, BODY_BOTTOM + 8)
  panel.others:SetScript("OnClick", function() Tavern:EndOthers() end)
  UI.Tooltip(panel.others, "Tell the rest", "Tells everyone still waiting that you already found someone, and closes "
    .. "those talks. Whoever is in your group stays.")
  rows = UI.Pool(newRow)
  panel.empty = UI.Wrapped(UI.Label(panel, 12, C.dim), LIST_WIDTH - 12)
  panel.empty:SetPoint("TOPLEFT", PAD + 4, -(HEAD + 44))
  panel.empty:SetText("Nobody here. Click SEARCH.")
  line("TOPLEFT", PAD + LIST_WIDTH + 5, -HEAD, "BOTTOMLEFT", PAD + LIST_WIDTH + 5, BODY_BOTTOM, false)
  line("BOTTOMLEFT", 1, BODY_BOTTOM, "BOTTOMRIGHT", -1, BODY_BOTTOM, true)
end

local function buildTalk()
  panel.who = UI.Title(panel, 16, C.text)
  panel.who:SetPoint("TOPLEFT", CHAT_X, -(HEAD + 9))
  panel.who:SetWidth(CHAT_WIDTH)
  panel.info = UI.Label(panel, 12, C.dim)
  panel.info:SetPoint("TOPLEFT", panel.who, "BOTTOMLEFT", 0, -2)
  panel.info:SetWidth(CHAT_WIDTH)
  history = newScroll(CHAT_WIDTH)
  history:SetPoint("TOPLEFT", CHAT_X, -(HEAD + 52))
  history:SetPoint("BOTTOMLEFT", CHAT_X, BODY_BOTTOM + HINT_HEIGHT + 16)
  bubbles = UI.Pool(newBubble)
  local box = CreateFrame("Frame", nil, panel)
  box:SetSize(CHAT_WIDTH, HINT_HEIGHT)
  box:SetPoint("BOTTOMLEFT", CHAT_X, BODY_BOTTOM + 8)
  box.bg = UI.Box(box)
  box.text = UI.Wrapped(UI.Label(box, 13, C.accent), CHAT_WIDTH - 18)
  box.text:SetPoint("LEFT", 9, 0)
  panel.hint = box
end

local QUICK = {
  { "ask", "ASK", 90, "Asks if they are at the innkeeper and offers a tip." },
  { "raise", "50S", 56, "Tells them the most you pay. TRADE changes only once they agree." },
  { "invite", "INVITE", 76, "Invites them to your group. If they are in another one, asks them to invite you." },
  { "scroll", "SCROLL", 72, "Uses the Scroll of Liminal Passage on them. You confirm the game window yourself." },
  { "pay", "TRADE", 100, "Opens the trade and tells you the agreed tip. The game lets no addon put gold in, so you type it." },
  { "finish", "END", 60, "Closes the talk and leaves the group. If they were still waiting, tells them you found someone." },
}

local function buildQuick()
  local x = PAD
  for _, entry in ipairs(QUICK) do
    local key, button = entry[1], nil
    if key == "scroll" then
      button = CreateFrame("Button", SCROLL_NAME, panel, "SecureActionButtonTemplate")
      button:SetSize(entry[3], QUICK_HEIGHT)
      button:RegisterForClicks("AnyUp", "AnyDown")
      dress(button, entry[2])
      button:HookScript("PostClick", function() Tavern:ScrollClicked(person()) end)
      scrollButton = button
    else
      button = newButton(panel, entry[2], entry[3], QUICK_HEIGHT)
      button:SetScript("OnClick", function() press(key) end)
    end
    button:SetPoint("BOTTOMLEFT", x, QUICK_Y)
    x = x + entry[3] + 4
    UI.Tooltip(button, entry[2], entry[4])
    buttons[key] = button
  end
end

local function buildFoot()
  field = UI.Field(panel, WIDTH - PAD * 2 - 80, INPUT_HEIGHT)
  field:SetPoint("BOTTOMLEFT", PAD, INPUT_Y)
  field:SetMaxLetters(250)
  field:SetScript("OnEnterPressed", sendTyped)
  field:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local send = newButton(panel, "SEND", 74, INPUT_HEIGHT, 13)
  send:SetPoint("LEFT", field, "RIGHT", 6, 0)
  send.Set(C.accent, C.ground)
  send:SetScript("OnClick", sendTyped)
  panel.today = UI.Label(panel, 12, C.dim)
  panel.today:SetPoint("BOTTOMLEFT", UI.GRIP_SIZE, 11)
  panel.rest = UI.Label(panel, 12, C.dim, nil, "RIGHT")
  panel.rest:SetPoint("BOTTOMRIGHT", -22, 11)
end

local function outOfCombat()
  return not InCombatLockdown()
end

local function savePosition(self)
  local left, top = self:GetLeft(), self:GetTop()
  if left and top then ns.db.profile.tavernPosition = { left, top } end
end

local function saveSize(self)
  ns.db.profile.tavernScale = self:GetScale()
  savePosition(self)
end

local function place()
  local position, main = ns.db.profile.tavernPosition, ns.MainWindow:Frame()
  panel:ClearAllPoints()
  if position then
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position[1], position[2])
  elseif main and main:IsShown() then
    panel:SetPoint("TOPRIGHT", main, "TOPLEFT", -14, 0)
  else
    panel:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  end
end

local function build()
  panel = CreateFrame("Frame", "PortalShopV2Tavern", UIParent)
  panel:Hide()
  panel:SetSize(WIDTH, HEIGHT)
  panel:SetFrameStrata("MEDIUM")
  -- With the mouse too: unit frames and action bars stay under it.
  UI.Lift(panel, 200, true)
  panel:SetScale(ns.db.profile.tavernScale or ns.db.profile.scale or 1)
  UI.Movable(panel, savePosition, outOfCombat)
  UI.Window(panel)
  buildHead()
  buildList()
  buildTalk()
  buildQuick()
  buildFoot()
  buildPicker()
  UI.SizeGrip(panel, saveSize, outOfCombat)
  local elapsed = 0
  panel:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 1 then return end
    elapsed = 0
    TavernPanel:Refresh()
  end)
end

function TavernPanel:Toggle(show)
  if inFight() then return end
  if not panel then build() end
  if show == nil then show = not panel:IsShown() end
  if show then place() end
  panel:SetShown(show)
  if show then self:Refresh() end
  ns.Changed()
end

function TavernPanel:OnEnable()
  self:RegisterMessage(Tavern.CHANGED, function()
    later()
    ns.Changed()
  end)
  self:RegisterMessage(ns.SETTINGS_CHANGED, later)
end
