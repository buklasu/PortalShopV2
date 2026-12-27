local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Customers = ns.Customers

local MainWindow = ns.addon:NewModule("MainWindow", "AceEvent-3.0")
ns.MainWindow = MainWindow

local WIDTH = 380
local PAD = 14
local INNER = WIDTH - PAD * 2
local HERO_TOP = 62
local HERO_HEIGHT = 104
local STRIP_BASE = HERO_TOP + HERO_HEIGHT + 13
local function stripTop()
  return STRIP_BASE + (ns.ManaBar.Shown() and ns.ManaBar.HEIGHT + 8 or 0)
end
local SEG_HEIGHT = 40
local SEG_GAP = 6
local SEGS_PER_LINE = 4
local SEG_ICON = 22
local SEG_WIDE = 90
local TILE_ALPHA = 0.04
local TILE_ON_ALPHA = 0.1
local TILE_HOVER_ALPHA = 0.07
local CARD_GAP = 12
local CARD_HEAD = 26
local CARD_BOTTOM = 2
local ROWS = 8
local MIN_ROWS = 6
local FEWEST_ROWS = 3
local GHOST_ALPHA = 0.015
local PULSE_LOW = 0.45
local PULSE_TIME = 1.2
local ROW_HEIGHT = 44
local ROW_TILE = 40
local ROW_ICON = 24
local STATUS_BAR = 3
local BADGE = 14
local NAME_WIDTH = 170
MainWindow.NAME_WIDTH = NAME_WIDTH
local REGULAR_DOT = 6
local ORDER_RESEND = 10
local STACKS = { water = L["%dx water"], food = L["%dx food"] }
local ITEMS = { water = L["%d water"], food = L["%d food"] }
local PAY_ALPHA = 0.8
local NOTICE_PAD = 14
local EMPTY_HEIGHT = 34
local MORE_HEIGHT = 26
local FOOTER_HEIGHT = 58
local FOOTER_GAP = 10
local CREDIT_ROW = 58
local STAT_COIN = 14
local STAT_SIZE, STAT_TEXT_SIZE = 18, 13
local CHIP_WIDTH, CHIP_HEIGHT = 76, 24
local HEAD_BUTTON = 24
local TICK = 0.5
local MINUTE, HOUR = 60, 3600
local DEFAULT_POINT = { "CENTER", UIParent, "CENTER", 320, 60 }

local stripHeight = SEG_HEIGHT

-- The Deck view: a column down the right side with five customers in big
-- letters, and what the current one writes at the bottom next to it (see
-- TalkPanel). Chosen when the interface loads. Everything stands still.
local BUTTON_ROW = 32
local function shrink()
  WIDTH, PAD, INNER = 300, 10, 280
  HERO_TOP, HERO_HEIGHT = 46, 84
  STRIP_BASE = HERO_TOP + HERO_HEIGHT + 8
  CARD_GAP, ROWS, MIN_ROWS = 4, 5, 5
  SEG_HEIGHT, SEG_ICON, stripHeight = 30, 20, 30
  CARD_HEAD, CARD_BOTTOM = 20, 0
  ROW_HEIGHT, ROW_TILE, NAME_WIDTH = 66, 62, 216
  FOOTER_HEIGHT, FOOTER_GAP, CREDIT_ROW = 44, 4, 38
  STAT_SIZE, STAT_TEXT_SIZE, STAT_COIN = 18, 15, 15
end

local frame, strip, list, notice, emptyText, footer, header, tradeBox
local roomTop
local rows, cells, conjureCells, ghosts = {}, {}, {}, {}
local needs, needsKey = {}, ""

local function paintCell(cell)
  local alpha = cell.selected and TILE_ON_ALPHA or cell.hover and TILE_HOVER_ALPHA or TILE_ALPHA
  UI.Paint(cell.bg, C.white, alpha)
  cell.line:SetShown(cell.selected == true)
  if cell.tint then UI.Paint(cell.line, cell.tint) end
  UI.Color(cell.label, cell.selected and C.text or C.soft)
end

local function newCell(name, body)
  local cell = CreateFrame("Button", name, frame, "SecureActionButtonTemplate")
  cell:SetHeight(SEG_HEIGHT)
  cell:RegisterForClicks("AnyUp", "AnyDown")
  cell.bg = cell:CreateTexture(nil, "BACKGROUND")
  cell.bg:SetAllPoints()
  cell.line = cell:CreateTexture(nil, "BORDER")
  cell.line:SetPoint("BOTTOMLEFT")
  cell.line:SetPoint("BOTTOMRIGHT")
  cell.line:SetHeight(2)
  cell.icon = UI.CircleIcon(cell, SEG_ICON)
  cell.icon:SetPoint("LEFT", 8, 0)
  cell.label = UI.Title(cell, 13, C.soft)
  cell.label:SetPoint("TOPLEFT", cell.icon, "TOPRIGHT", 7, 1)
  cell.count = UI.Title(cell, 11, C.soft)
  cell.count:SetPoint("BOTTOMLEFT", cell.icon, "BOTTOMRIGHT", 7, -1)
  cell.what = UI.Title(cell, 10, C.faint)
  if ns.small then
    cell.label:SetFont(UI.TITLE_FONT, 16, "")
    cell.label:ClearAllPoints()
    cell.label:SetPoint("LEFT", cell.icon, "RIGHT", 7, 0)
    cell.count:SetFont(UI.TITLE_FONT, 16, "")
    cell.count:ClearAllPoints()
    cell.count:SetPoint("RIGHT", -9, 0)
    cell.what:Hide()
  end
  cell:HookScript("OnEnter", function()
    cell.hover = true
    paintCell(cell)
  end)
  cell:HookScript("OnLeave", function()
    cell.hover = false
    paintCell(cell)
  end)
  UI.Tooltip(cell, function(self) return self.title or "" end, body)
  paintCell(cell)
  return cell
end

local function buildCell(index)
  cells[index] = newCell("PortalShopV2Portal" .. index, L["Opens this portal now, paid or not."])
  return cells[index]
end

local function buildConjureCell(index)
  conjureCells[index] = newCell("PortalShopV2Conjure" .. index,
    L["Click conjures it. New stacks go right into an open trade."])
  return conjureCells[index]
end

-- The whole name of the city when the tile has room for it, the short one when not.
local function nameCell(cell, width)
  if not cell.city then return end
  cell.label:SetWidth(0)
  cell.label:SetText(cell.city)
  local room = width - SEG_ICON - 22
  if ns.small then
    local count = cell.narrow and "0:00" or L["closed"]
    cell.count:SetText(count)
    room = room - (cell.count:GetStringWidth() or 0) - 8
  end
  if (cell.label:GetStringWidth() or 0) > room then cell.label:SetText(cell.short) end
end

local function layoutCell(cell, index, count)
  local line = math.floor((index - 1) / SEGS_PER_LINE)
  local column = (index - 1) % SEGS_PER_LINE
  local inLine = math.min(SEGS_PER_LINE, count - line * SEGS_PER_LINE)
  local width = math.floor((INNER - SEG_GAP * (inLine - 1)) / inLine)
  cell:SetWidth(width)
  cell.wide = width >= SEG_WIDE
  cell.narrow = width < 110
  nameCell(cell, width)
  cell.label:SetWidth(width - SEG_ICON - 20)
  cell:ClearAllPoints()
  cell:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + column * (width + SEG_GAP),
    -(stripTop() + line * (SEG_HEIGHT + SEG_GAP)))
end

local function conjureCellsFor(shown)
  for i, need in ipairs(needs) do
    local cell = conjureCells[i] or buildConjureCell(i)
    cell.icon:SetTexture(ns.Stock.Icon(need.entry) or UI.UNKNOWN_ICON)
    cell.label:SetText(UI.Upper(ns.Stock.Short(need.entry) or ""))
    cell.unit = L["stacks"]
    cell.tint = C.gold
    cell:SetAttribute("type", "spell")
    cell:SetAttribute("spell", need.entry.spell)
    cell:Show()
    shown[#shown + 1] = cell
  end
  for i = #needs + 1, #conjureCells do conjureCells[i]:Hide() end
  needsKey = ns.Conjure.Key(needs)
end

local function rebuildCells()
  local offered = ns.Portals:Offered()
  local shown = {}
  for i, portal in ipairs(offered) do
    local cell = cells[i] or buildCell(i)
    cell.key = portal.key
    cell.title = portal.spellName
    cell.tint = UI.TINTS[portal.key] or C.accent
    cell.unit = L["waiting"]
    cell.icon:SetTexture(ns.CityIcon(portal) or UI.UNKNOWN_ICON)
    cell.city = UI.Upper(portal.name or "")
    cell.short = UI.SHORT[portal.key] or cell.city
    cell:SetAttribute("type", "spell")
    cell:SetAttribute("spell", portal.spellName)
    cell:Show()
    shown[#shown + 1] = cell
  end
  for i = #offered + 1, #cells do cells[i]:Hide() end
  conjureCellsFor(shown)
  local count = #shown
  for i, cell in ipairs(shown) do layoutCell(cell, i, count) end
  local lines = math.max(1, math.ceil(count / SEGS_PER_LINE))
  stripHeight = lines * SEG_HEIGHT + (lines - 1) * SEG_GAP
  strip:SetHeight(stripHeight)
end

local function showCount(cell, count, color)
  cell.count:SetText(count > 0 and count or "")
  UI.Color(cell.count, color)
  cell.what:ClearAllPoints()
  if count > 0 then
    cell.what:SetPoint("LEFT", cell.count, "RIGHT", 4, 0)
    cell.what:SetText(cell.wide and UI.Upper(cell.unit or "") or "")
  else
    cell.what:SetPoint("BOTTOMLEFT", cell.icon, "BOTTOMRIGHT", 7, -1)
    cell.what:SetText(UI.Upper(L["none"]))
  end
end

local function showLeft(cell, left)
  local seconds = math.ceil(left)
  cell.count:SetText(string.format("%d:%02d", math.floor(seconds / MINUTE), seconds % MINUTE))
  UI.Color(cell.count, C.accent)
  cell.what:ClearAllPoints()
  cell.what:SetPoint("LEFT", cell.count, "RIGHT", 4, 0)
  cell.what:SetText(cell.wide and UI.Upper(L["Open"]) or "")
end

-- Small: only what matters while playing, which portal stands and for how long.
local function showSmall(cell, left)
  if left then
    local seconds = math.ceil(left)
    cell.count:SetText(string.format("%d:%02d", math.floor(seconds / MINUTE), seconds % MINUTE))
  else
    cell.count:SetText(cell.narrow and "" or L["closed"])
  end
  UI.Color(cell.count, left and C.good or C.faint)
  cell.icon:SetDesaturated(not left)
  cell.icon:SetAlpha(left and 1 or 0.45)
end

local function refreshConjure()
  needs = ns.Conjure.Needs()
  if ns.Conjure.Key(needs) ~= needsKey then ns.Secure.Run("portals", rebuildCells) end
  for i, cell in ipairs(conjureCells) do
    local need = needs[i]
    if need and cell:IsShown() then
      local name = ns.Stock.Name(need.entry)
      cell.title = string.format(L["%s for %s"], name, table.concat(need.names, ", "))
      showCount(cell, math.ceil(need.missing / ns.Conjured.STACK), C.gold)
      if ns.small then cell.label:SetText("") end
    end
  end
end

local function refreshStrip()
  local waiting, paid = Customers:Waiting()
  local due = Customers:Next()
  for _, cell in ipairs(cells) do
    if cell:IsShown() then
      local left = ns.Portals:Left(cell.key)
      if ns.small then
        showSmall(cell, left)
      elseif left then
        showLeft(cell, left)
      else
        showCount(cell, waiting[cell.key] or 0, paid[cell.key] and C.gold or C.soft)
      end
      cell.selected = due ~= nil and due.key == cell.key
      paintCell(cell)
      if ns.small and left then
        UI.Paint(cell.bg, C.good, 0.16)
        UI.Color(cell.label, C.text)
      end
    end
  end
end

function MainWindow:RebuildPortals()
  if not frame then return end
  ns.Secure.Run("portals", function()
    rebuildCells()
    self:Refresh()
  end)
end

local function place(customer)
  return customer.zone or L["another zone"]
end

local STATUS = {
  lead = function(customer)
    if customer.offerWaits then return L["Offer waits"], C.dim end
    if customer.pickup and customer.offered then
      return string.format(L["Offer sent, in %s"], place(customer)), C.dim
    end
    if customer.pickup then return string.format(L["Asked in %s"], place(customer)), C.dim end
    if customer.offered then return L["Offer sent"], C.dim end
    return L["Asked in chat"], C.dim
  end,
  queued = function(customer)
    if Customers:Held(customer) and ns.Pickup:OnTrip() then return L["Invite after the pickup"], C.soft end
    if Customers:Held(customer) then return L["Invite after the portal"], C.soft end
    return L["Waiting for a slot"], C.soft
  end,
  invited = function(customer)
    if customer.pickup then return string.format(L["Invited, in %s"], place(customer)), C.accent end
    return L["Invited"], C.accent
  end,
  payfirst = function() return L["Reported, pays first"], C.bad end,
  busy = function() return L["In another group"], C.dim end,
  left = function(customer)
    if customer.paid == 0 then return L["Left the group"], C.dim end
    return L["Paid, left the group"], C.gold
  end,
  unpaid = function(customer)
    if customer.looking then return L["Left, still looking"], C.dim end
    return L["Left without paying"], C.bad
  end,
  ported = function() return L["Done"], C.good end,
  paid = function(customer)
    if ns.TipsOnly() then
      if not customer.dest then return L["Needs a city"], C.gold end
      if customer.paid > 0 then return string.format(L["Tipped %s"], UI.Coins(customer.paid)), C.good end
      return L["Ready"], C.good
    end
    if not customer.dest then return L["Paid, needs a city"], C.gold end
    local spare = Customers:Spare(customer)
    if spare > 0 then return string.format(spare == 1 and L["Paid, %d place left"] or L["Paid, %d places left"], spare), C.gold end
    local tip = Customers:Tip(customer)
    if tip > 0 then return string.format(L["Paid +%s tip"], UI.Coins(tip)), C.good end
    return L["Paid"], C.good
  end,
  joined = function(customer)
    if customer.pickup and customer.unit and ns.IsGone(customer.unit) then
      if customer.restAsked then return L["Asked to go into the inn"], C.gold end
      return string.format(L["In %s"], place(customer)), C.accent
    end
    if Customers:Owed(customer) <= 0 then return L["Joined"], C.soft end
    local owed = UI.Coins(Customers:Owed(customer))
    if customer.paid > 0 then return string.format(L["%s short"], owed), C.bad end
    return string.format(L["Owes %s"], owed), C.gold
  end,
}

local function statusOf(customer)
  if customer.unclear and not customer.dest then return L["City unclear"], C.gold end
  return STATUS[customer.status](customer)
end

local function classColor(customer)
  local colors = RAID_CLASS_COLORS
  local color = colors and customer.class and colors[customer.class]
  if not color then return nil end
  return { color.r, color.g, color.b }
end

local function paidShare(customer)
  if ns.Flow.Is(customer.status, "settled") then return 1 end
  local paid, owed = customer.paid or 0, Customers:Owed(customer)
  if owed <= 0 then return 1 end
  if paid <= 0 then return 0 end
  return paid / (paid + owed)
end

local function removeClicked(row)
  local customer = row.customer or row.order
  if not customer then return end
  if IsShiftKeyDown() then
    ns.Group:Block(customer.name)
  elseif row.order then
    ns.Supplies:Remove(row.order)
  else
    Customers:Remove(customer)
  end
end

local function rowClicked(row)
  if ns.small then
    local who = row.customer or row.order
    if who then ns.TalkPanel:Pick(who.key, who.name) end
    return
  end
  if row.customer then
    ns.Group:Engage(row.customer)
  elseif row.order then
    -- Told once is enough: another click only shows the conversation.
    if row.order.offered or row.order.talked then
      local frame = ns.TalkPanel:Frame()
      if not (frame and frame:IsShown() and ns.TalkPanel.Selected() == row.order.key) then
        ns.TalkPanel:Open(row.order.key, row.order.name)
      end
      return
    end
    row.order.offered = true
    ns.Messages:Reply(row.order, row.order.source == "channel" and "supplyOffer" or "supplyQuote", ORDER_RESEND)
  end
end

local function orderText(order)
  local parts = {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local entry = order[kind] and ns.Conjure.Promise(order, kind)
    local extra = order.extra and order.extra[kind] or 0
    if entry then
      parts[#parts + 1] = string.format(L["%dx %s"], order[kind], ns.Stock.Short(entry))
        .. (extra > 0 and string.format(L[" +%d"], extra) or "")
    elseif order[kind] then
      parts[#parts + 1] = string.format(STACKS[kind], order[kind]) .. (extra > 0 and string.format(L[" +%d"], extra) or "")
    end
  end
  return table.concat(parts, ", ")
end

local function orderIcon(order)
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if order[kind] then
      local entry = ns.Conjure.Promise(order, kind) or ns.Stock.Wanted(kind, ns.Conjure.LevelOf(order, kind))
      return entry and ns.Stock.Icon(entry)
    end
  end
  return nil
end

local function portalsText(count)
  return count == 1 and L["1 portal"] or string.format(L["%d portals"], count)
end

local function timesText(count)
  return count == 1 and L["once"] or string.format(L["%d times"], count)
end

local function historyText(key)
  local entry = ns.Regulars:Get(key)
  local lines = {}
  if entry and entry.visits > 0 then
    local head = string.format(L["Bought %s before, last on %s"], portalsText(entry.visits),
      UI.EarningsKit.ShortDate(entry.last))
    if ns.Regulars.IsRegular(entry.visits + 1) then head = UI.Colored(L["Regular"], C.accent) .. "  " .. head end
    lines[#lines + 1] = head
    local paid = ns.Money.Text(entry.paid)
    lines[#lines + 1] = entry.tips > 0 and string.format(L["Paid %s in all, %s of it tips"], paid,
      ns.Money.Text(entry.tips)) or string.format(L["Paid %s in all"], paid)
  end
  if entry and (entry.left or 0) > 0 then
    lines[#lines + 1] = UI.Colored(string.format(L["Left before paying %s"], timesText(entry.left)), C.gold)
  end
  if #lines == 0 then return UI.Colored(L["New customer"], C.dim) end
  return table.concat(lines, "\n")
end

local function subText(customer)
  if ns.Reports.Count(customer.key) > 0 then return L["Reported by other mages"], C.bad end
  if customer.with then return string.format(L["With %s"], ns.Templates.FirstName(customer.with)), C.accent end
  local entry = ns.Regulars:Get(customer.key)
  if entry and (entry.left or 0) > 0 then
    return string.format(L["Left before paying %s"], timesText(entry.left)), C.gold
  end
  local visits = entry and entry.visits or 0
  if visits <= 0 then return L["First time"], C.faint end
  local visit = string.format(L["%s visit"], UI.Ordinal(visits + 1))
  if ns.Regulars.IsRegular(visits + 1) then return string.format(L["Regular, %s"], visit), C.accent end
  return visit, C.dim
end

local function saidText(entry)
  if not entry or not entry.said then return nil end
  local head = entry.saidIn and string.format(L["Asked in %s"], entry.saidIn) or L["Asked in chat"]
  return UI.Colored(head .. ":", C.dim) .. "\n" .. UI.Colored("\"" .. entry.said .. "\"", C.text)
end

local function rowTitle(row)
  return row.order and L["Food and water"] or L["Customer"]
end

local function customerHint(row)
  local customer = row.customer
  local parts = { saidText(customer or row.order) }
  if customer then parts[#parts + 1] = historyText(customer.key) end
  parts[#parts + 1] = customer and L["Click whispers the price and invites, if they are not in your group yet."]
    or L["Click opens the conversation. If they were not told the price yet, it whispers it. Food and water need no invite, they just trade you."]
  local reports = customer and UI.ReportLines(customer.key)
  if reports then parts[#parts + 1] = UI.Colored(L["Reported by other mages:"], C.bad) .. "\n" .. reports end
  return table.concat(parts, "\n\n")
end

local function buildRow(index)
  local row = CreateFrame("Button", nil, list)
  row:SetSize(INNER, ROW_TILE)
  row:RegisterForClicks("LeftButtonUp")
  local tile = row:CreateTexture(nil, "BACKGROUND")
  tile:SetAllPoints()
  UI.Paint(tile, C.white, TILE_ALPHA)
  row.tile = tile
  local over = row:CreateTexture(nil, "HIGHLIGHT")
  over:SetAllPoints()
  UI.Paint(over, C.white, TILE_HOVER_ALPHA - TILE_ALPHA)
  row.bar = row:CreateTexture(nil, "BORDER")
  row.bar:SetPoint("TOPLEFT")
  row.bar:SetPoint("BOTTOMLEFT")
  row.bar:SetWidth(STATUS_BAR)
  row.dest = CreateFrame("Button", nil, row)
  row.dest:SetSize(ROW_ICON + 6, ROW_ICON + 6)
  row.dest:SetPoint("LEFT", 9, 0)
  row.dest.icon = UI.CircleIcon(row.dest, ROW_ICON)
  row.dest.icon:SetPoint("CENTER")
  row.dest:SetScript("OnClick", function()
    local customer = row.customer
    -- A click meant for the trade lands here when that window goes away.
    if not customer or customer.status == "ported" or ns.Trade:Lately(2) then return end
    ns.Log.Add("group", customer.name, "", L["you changed their city"])
    Customers:CycleDest(customer)
  end)
  UI.Tooltip(row.dest, L["City"], L["Click to change the city for this customer."])
  row.name = UI.Title(row, 15, C.text)
  row.name:SetPoint("TOPLEFT", row.dest, "TOPRIGHT", 7, -1)
  row.name:SetWidth(NAME_WIDTH)
  row.sub = UI.Title(row, 10, C.faint)
  row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
  row.sub:SetWidth(NAME_WIDTH)
  row.status = UI.Title(row, 13, C.soft, "RIGHT")
  row.status:SetPoint("RIGHT", -30, 0)
  row.status:SetWidth(130)
  row.remove = UI.Close(row, function() removeClicked(row) end, 22, 16)
  row.remove:SetPoint("RIGHT", -5, 0)
  UI.Tooltip(row.remove, L["Remove"], L["Click removes this customer from the list. Shift-click blocks them for good."])
  row.unread = UI.Dot(row, 8, "OVERLAY", C.accent)
  row.unread:Hide()
  if ns.small then
    row.name:SetFont(UI.TITLE_FONT, 20, "")
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", 11, -4)
    row.status:SetFont(UI.TITLE_FONT, 16, "")
    row.status:ClearAllPoints()
    row.status:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
    row.status:SetJustifyH("LEFT")
    row.status:SetWidth(INNER - 24)
    row.said = UI.Label(row, 15, C.soft)
    row.said:SetPoint("TOPLEFT", row.status, "BOTTOMLEFT", 0, 0)
    row.said:SetWidth(INNER - 44)
    -- The city, on the right: a click changes it, as the icon does in the big window.
    row.dest.icon:Hide()
    row.dest:SetSize(44, 26)
    row.dest:ClearAllPoints()
    row.dest:SetPoint("TOPRIGHT", -6, -3)
    row.city = UI.Title(row.dest, 19, C.text, "RIGHT")
    row.city:SetPoint("RIGHT", -2, 0)
    row.remove:ClearAllPoints()
    row.remove:SetPoint("BOTTOMRIGHT", -3, 2)
    row.rim = {}
    for at, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
      local line = row:CreateTexture(nil, "OVERLAY")
      if at <= 2 then
        line:SetPoint(side .. "LEFT")
        line:SetPoint(side .. "RIGHT")
        line:SetHeight(2)
      else
        line:SetPoint("TOP" .. side)
        line:SetPoint("BOTTOM" .. side)
        line:SetWidth(2)
      end
      row.rim[at] = line
    end
    row.sub:Hide()
  end
  row.pay = row:CreateTexture(nil, "ARTWORK")
  row.pay:SetPoint("BOTTOMLEFT", STATUS_BAR, 0)
  row.pay:SetHeight(2)
  row.badge = UI.Icon(row, BADGE)
  row.regular = UI.Dot(row, REGULAR_DOT, "ARTWORK", C.accent)
  row:SetScript("OnClick", function() rowClicked(row) end)
  UI.Tooltip(row, rowTitle, customerHint)
  rows[index] = row
  return row
end

local function showPay(row, customer)
  local share = math.max(0, math.min(1, paidShare(customer)))
  row.pay:SetShown(share > 0)
  if share <= 0 then return end
  row.pay:SetWidth(math.max(1, (INNER - STATUS_BAR) * share))
  UI.Paint(row.pay, C.gold, PAY_ALPHA)
end

local function showSub(row, text, color)
  row.sub:SetText(UI.Upper(text or ""))
  UI.Color(row.sub, color or C.faint)
end

local function lastSaid(key)
  local talk = ns.Talk.Get(key)
  if not talk then return "" end
  for at = #talk.lines, 1, -1 do
    if talk.lines[at].who == "them" then return talk.lines[at].text end
  end
  return ""
end

-- Deck view: the city on the right, their last words under where the deal
-- stands. A green frame is the current one, a gold one your own pick.
local function showDeck(row, who, city, tint)
  if not ns.small then return end
  row.city:SetText(city or "?")
  UI.Color(row.city, tint or C.gold)
  local draft = ns.TalkPanel.Draft(who.key)
  row.said:SetText(draft and UI.Colored(string.format(L["Not sent: %s"], draft), C.gold) or (string.gsub(lastSaid(who.key), "\n", " ")))
  local current, mine = ns.TalkPanel.Selected()
  local on = current == who.key
  UI.Paint(row.tile, on and C.accent or C.white, on and 0.13 or TILE_ALPHA)
  for _, line in ipairs(row.rim) do
    line:SetShown(on)
    UI.Paint(line, mine and C.gold or C.good)
  end
end

local function showRow(row, customer, y)
  local portal = ns.Portals:Get(customer.dest)
  local text, color = statusOf(customer)
  local class = classColor(customer)
  row.dest.icon:SetTexture(portal and ns.CityIcon(portal) or UI.UNKNOWN_ICON)
  local flag = ns.Reports.Count(customer.key) > 0 and UI.Colored("! ", C.bad) or ""
  row.name:SetText(flag .. customer.name)
  UI.Color(row.name, class or C.text)
  row:SetAlpha(customer.status == "lead" and 0.75 or 1)
  row.status:SetText(text)
  UI.Color(row.status, color)
  UI.Paint(row.bar, color)
  local about, tone = subText(customer)
  row.plainSub = tone == C.faint or tone == C.dim
  showSub(row, about, tone)
  showPay(row, customer)
  local nameEnd = math.min(row.name:GetStringWidth() or 0, NAME_WIDTH)
  local regular = ns.Regulars.IsRegular(ns.Regulars:Visits(customer.key) + 1)
  row.regular:SetShown(regular)
  if regular then
    row.regular:ClearAllPoints()
    row.regular:SetPoint("LEFT", row.name, "LEFT", nameEnd + 6, 0)
    nameEnd = nameEnd + REGULAR_DOT + 6
  end
  showDeck(row, customer, customer.dest and (UI.SHORT[customer.dest] or portal and portal.name), customer.dest and UI.TINTS[customer.dest])
  local order = ns.Supplies:Find(customer.key)
  row.badge:SetShown(order ~= nil and not ns.small)
  if ns.small and order and ns.Supplies:Stacks(order) > 0 then
    row.status:SetText(text .. UI.Colored("  + " .. orderText(order), C.gold))
  end
  if order then
    row.badge:SetTexture(orderIcon(order) or UI.UNKNOWN_ICON)
    row.badge:ClearAllPoints()
    row.badge:SetPoint("LEFT", row.name, "LEFT", nameEnd + 5, 0)
  end
  row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
  row:Show()
end

local function showOrder(row, order, y)
  row.dest.icon:SetTexture(orderIcon(order) or UI.UNKNOWN_ICON)
  row.name:SetText(order.name)
  showDeck(row, order, UI.Upper(L["water"]) and (order.water or 0) .. "+" .. (order.food or 0), C.gold)
  UI.Color(row.name, classColor(order) or C.text)
  row:SetAlpha(order.source == "channel" and not order.offered and 0.75 or 1)
  row.status:SetText(orderText(order))
  if ns.small then
    row.status:SetText(string.format("%s  %s", ns.Money.Text(ns.Supplies:Value(order)), orderText(order)))
  end
  UI.Color(row.status, C.soft)
  UI.Paint(row.bar, C.gold)
  row.plainSub = true
  showSub(row, L["Food and water"], C.faint)
  row.pay:Hide()
  row.badge:Hide()
  row.regular:Hide()
  row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
  row:Show()
end

local function runesText()
  if not ns.Portals:Any() or ns.db.profile.runesFree then return nil end
  local runes = ns.RuneCount()
  if runes <= 0 and ns.Portals:RunesFree() then return nil end
  local color = runes < ns.db.profile.runeWarn and C.bad or C.dim
  return UI.Colored(string.format(L["%d runes"], runes), color)
end

local function stockText(parts)
  if not ns.Supplies:On() then return end
  for _, kind in ipairs(ns.Conjured.KINDS) do
    if ns.Supplies:Sells(kind) then
      local _, count = ns.Stock.Top(kind)
      parts[#parts + 1] = UI.Colored(string.format(ITEMS[kind], count), count > 0 and C.dim or C.bad)
    end
  end
end

local function refreshCaption(waiting)
  local parts = { string.format(L["%d waiting"], waiting) }
  -- More of them than rows here: said in gold.
  if ns.small and waiting > ROWS then parts[1] = UI.Colored(parts[1], C.gold) end
  local runes = runesText()
  if runes then parts[#parts + 1] = runes end
  stockText(parts)
  list.caption:SetText(table.concat(parts, UI.Colored(", ", C.dim)))
end

local function refreshNotice(y)
  local text, tone = ns.Trade:Line()
  local current = ns.CurrentNotice()
  notice.action = nil
  if not text and current then text, tone, notice.action = current.text, current.tone, current.action end
  notice:EnableMouse(notice.action ~= nil)
  if not text then
    notice:Hide()
    return y
  end
  local style = UI.NOTICE[tone] or UI.NOTICE.info
  UI.Paint(notice.bg, style.bg)
  UI.Paint(notice.bar, style.text)
  UI.Color(notice.text, style.text)
  notice.text:SetText(UI.Iconize(text))
  local height = math.floor((notice.text:GetStringHeight() or 14) + NOTICE_PAD)
  notice:SetHeight(height)
  local talk = ns.small and ns.TalkPanel:Frame()
  if ns.small then
    -- Over the conversation, so the five rows keep their place.
    notice:ClearAllPoints()
    if talk then
      notice:SetPoint("BOTTOMRIGHT", tradeBox:IsShown() and tradeBox or talk, "TOPRIGHT", 0, 4)
    else
      notice:SetPoint("TOPRIGHT", frame, "TOPLEFT", -4, -4)
    end
    notice:Show()
    return y
  end
  notice:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
  notice:Show()
  return y + height + 6
end

local function placeEmpty(text, y)
  emptyText:SetText(text)
  emptyText:ClearAllPoints()
  emptyText:SetPoint("TOPLEFT", list, "TOPLEFT", 14, -(y + 13))
  emptyText:Show()
end

local function showGhosts(y, shown, most)
  for i = 1, MIN_ROWS do
    local ghost = ghosts[i]
    if not ghost then
      ghost = list:CreateTexture(nil, "BACKGROUND")
      ghost:SetSize(INNER, ROW_TILE)
      UI.Paint(ghost, C.white, GHOST_ALPHA)
      ghosts[i] = ghost
    end
    ghost:ClearAllPoints()
    ghost:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(y + (i - 1) * ROW_HEIGHT))
    ghost:SetShown(i > shown and i <= most)
  end
end

-- As many rows as fit above the bottom of the screen (small on a Steam Deck);
-- the rest is counted under the list.
local function rowsThatFit(above)
  local room
  local side, _, tall = ns.TalkPanel:Wants()
  if side or ns.db.profile.position then
    room = side and roomTop or frame:GetTop()
    if room and side == "bottom" then room = room - tall end
  else
    room = UIParent:GetHeight() / frame:GetScale() - 2 * DEFAULT_POINT[5]
  end
  if not room then return ROWS end
  room = room - above - CARD_BOTTOM - FOOTER_GAP - FOOTER_HEIGHT - CREDIT_ROW - MORE_HEIGHT
  return math.max(FEWEST_ROWS, math.min(ROWS, math.floor(room / ROW_HEIGHT)))
end

-- Deck view: always five, and the current one is always among them.
local function deckQueue(customers, orders)
  local current = ns.TalkPanel.Selected()
  local function up(list, most)
    for at, who in ipairs(list) do
      if who.key == current and at > most and most > 0 then
        local copy = { unpack(list) }
        table.remove(copy, at)
        table.insert(copy, most, who)
        return copy
      end
    end
    return list
  end
  for _, order in ipairs(orders) do
    -- The current one only wants food or water: they need a row of their own.
    if order.key == current and #customers >= ROWS then
      local copy = {}
      for at = 1, ROWS - 1 do copy[at] = customers[at] end
      copy.left = #customers - #copy
      return copy, up(orders, 1)
    end
  end
  return up(customers, ROWS), up(orders, math.max(1, ROWS - #customers))
end

local function refreshRows(y, above)
  local queue, orders = Customers:Visible(), ns.Supplies:Visible()
  if ns.small then queue, orders = deckQueue(queue, orders) end
  local total = #queue + #orders + (queue.left or 0)
  local most = ns.small and ROWS or rowsThatFit(above + y)
  local floor = y + math.min(MIN_ROWS, most) * ROW_HEIGHT - (ROW_HEIGHT - ROW_TILE)
  showGhosts(y, math.min(total, most), most)
  for i = 1, ROWS do
    local row = rows[i] or buildRow(i)
    local customer, order = queue[i], orders[i - #queue]
    if i > most then customer, order = nil, nil end
    row.customer, row.order = customer, not customer and order or nil
    if customer then
      showRow(row, customer, y + (i - 1) * ROW_HEIGHT)
    elseif row.order then
      showOrder(row, row.order, y + (i - 1) * ROW_HEIGHT)
    else
      row:Hide()
    end
  end
  refreshCaption(ns.small and total or #queue)
  if ns.small then
    emptyText:SetShown(total == 0)
    if total == 0 then
      placeEmpty(ns.Session:IsOpen() and L["Nobody is waiting."] or L["Shop is closed. Turn it on to start."], y)
    end
    return y + ROWS * ROW_HEIGHT
  end
  local shown = math.min(total, most)
  if shown == 0 then
    placeEmpty(ns.Session:IsOpen() and L["Nobody is waiting."] or L["Shop is closed. Turn it on to start."], y)
    return math.max(floor, y + EMPTY_HEIGHT)
  end
  emptyText:Hide()
  y = y + shown * ROW_HEIGHT - (ROW_HEIGHT - ROW_TILE)
  if total <= most then return math.max(floor, y) end
  placeEmpty(string.format(L["+%d more waiting"], total - most), y - 4)
  return math.max(floor, y + MORE_HEIGHT)
end

local function openText()
  local seconds = ns.Session:OpenFor()
  if not seconds then return L["Open"] end
  if seconds < HOUR then return string.format(L["Open for %d min"], math.floor(seconds / MINUTE)) end
  return string.format(L["Open for %d h %d min"], math.floor(seconds / HOUR), math.floor(seconds % HOUR / MINUTE))
end

local function tripText()
  local trip = ns.Pickup:Trip()
  local minutes = math.floor((GetTime() - (trip.since or GetTime())) / MINUTE)
  if trip.to then return string.format(L["Picking up %s, %d min"], ns.Templates.FirstName(trip.to), minutes) end
  return string.format(L["On a pickup, %d min"], minutes)
end

local function refreshHeader()
  header.tavern.unread:SetShown(ns.Tavern:Unread())
  local open = ns.Session:IsOpen() or ns.Demo:Active()
  local away = open and ns.Pickup:OnTrip() and not ns.Demo:Active()
  header.toggle.Set(open, away or ns.Rescue:OnBreak())
  header.pause.Refresh()
  if ns.Test.On() then
    header.state:SetText(UI.Upper(L["Tester mode"]))
    UI.Color(header.state, C.gold)
    return
  end
  UI.Color(header.state, C.dim)
  header.state:SetText(UI.Upper(away and tripText() or open and openText() or L["Closed"]))
end

local function adState()
  local demo = ns.Demo:Figures()
  local wait = demo and demo.adIn or ns.Ads:ReadyIn()
  local open = ns.Session:IsOpen()
  if wait > 0 then
    return string.format("%d:%02d", math.floor(wait / MINUTE), wait % MINUTE),
      string.format(L["Next ad in %ds"], wait), C.text
  end
  if open and ns.Portals:Paused() then return L["Ads paused"], L["Ads wait until the portal closes"], C.dim end
  if open and ns.Rescue:OnBreak() then return L["Ads paused"], L["Ads wait until you click Resume"], C.gold end
  if open and ns.Pickup:OnTrip() then return L["Ads paused"], L["Ads wait until you are back"], C.dim end
  if ns.Ads:AutoArmed() then return ns.small and L["Next key"] or L["Ad on next key"], L["Ad goes out on your next key press"], C.accent end
  if ns.db.profile.autoAd and not open then
    return L["Ads wait"], L["Ads start when the shop is open"], C.dim
  end
  return L["Ready to post"], L["Ready to advertise"], C.soft
end

local function refreshFooter()
  local demo = ns.Demo:Figures()
  local day = demo or ns.Database.Today()
  footer.today.value:SetText(UI.Coins(ns.Money.FloorSilver(day.gold), STAT_COIN))
  local rate = demo and demo.rate or ns.Session:PerHour()
  footer.hour.value:SetText(rate and UI.Coins(ns.Money.FloorSilver(rate), STAT_COIN) or "-")
  UI.Color(footer.hour.value, rate and C.text or C.faint)
  local short, long, color = adState()
  local clock = string.find(short, "^%d+:%d%d$") ~= nil
  footer.ad:SetFont(UI.TITLE_FONT, clock and STAT_SIZE or STAT_TEXT_SIZE, "")
  footer.ad:SetText(short)
  footer.ad.long = long
  UI.Color(footer.ad, color)
  footer.post:SetShown(ns.db.profile.autoAd ~= true)
end

-- The mana bar can be turned off: everything under it moves up.
local manaShown
local function placeMana()
  ns.ManaBar:Refresh()
  local wanted = ns.ManaBar.Shown()
  if wanted == manaShown then return end
  ns.Secure.Run("manaBar", function()
    manaShown = wanted
    ns.ManaBar.Frame():SetShown(wanted)
    strip:ClearAllPoints()
    strip:SetPoint("TOPLEFT", PAD, -stripTop())
    rebuildCells()
    ns.ManaBar:Marks()
    ns.ManaBar:Refresh()
    MainWindow:Dock()
  end)
end

function MainWindow:Refresh()
  if not frame or not frame:IsShown() then return end
  refreshHeader()
  ns.CastButton:Refresh()
  refreshFooter()
  refreshConjure()
  refreshStrip()
  placeMana()
  local top = stripTop() + stripHeight + CARD_GAP
  local trading = ns.TradeBox.Refresh()
  list:ClearAllPoints()
  if trading and ns.small then
    local talk = ns.TalkPanel:Frame()
    tradeBox:ClearAllPoints()
    if talk then
      tradeBox:SetPoint("BOTTOMRIGHT", talk, "TOPRIGHT", 0, 4)
    else
      tradeBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, 224)
    end
    list:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -CARD_GAP)
  elseif trading then
    list:SetPoint("TOPLEFT", tradeBox, "BOTTOMLEFT", 0, -CARD_GAP)
    top = top + ns.TradeBox.HEIGHT + CARD_GAP
  else
    list:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -CARD_GAP)
  end
  local y = refreshRows(refreshNotice(CARD_HEAD), top) + CARD_BOTTOM
  ns.Secure.Run("height", function()
    list:SetHeight(y)
    if ns.small then return end
    frame:SetHeight(top + y + FOOTER_GAP + FOOTER_HEIGHT + CREDIT_ROW)
  end)
end

function MainWindow:Toggle()
  if not frame then return end
  if InCombatLockdown() then
    ns.Print(L["The window cannot be shown or hidden in combat."])
    return
  end
  ns.db.profile.shown = not frame:IsShown()
  frame:SetShown(ns.db.profile.shown)
  ns.CastButton:ApplyKey()
  self:Refresh()
end

function MainWindow.Rows() return rows end
function MainWindow:Frame()
  return frame
end

local function buildChip()
  local chip = CreateFrame("Button", nil, frame)
  chip:SetSize(CHIP_WIDTH, CHIP_HEIGHT)
  local over = chip:CreateTexture(nil, "HIGHLIGHT")
  over:SetAllPoints()
  UI.Paint(over, C.white, 0.06)
  chip:SetScript("OnClick", function() ns.Session:SetOpen(not ns.Session:IsOpen()) end)
  -- The plate says it: green and lit, red and dark, gold while you are away.
  local plate = chip:CreateTexture(nil, "ARTWORK")
  plate:SetPoint("CENTER")
  local function fit()
    local width = chip:GetWidth()
    plate:SetSize(width, width * 0.29)
  end
  chip:HookScript("OnSizeChanged", fit)
  fit()
  function chip.Set(open, away)
    plate:SetTexture(ns.MEDIA .. "media\\" .. (not open and "swclosed" or away and "swaway" or "swopen"))
  end
  chip.Set(false)
  return chip
end

-- Pause and Resume, both your own click. It glows when someone waits for you
-- to come after a portal you opened by mistake.
local function buildPause(width, height)
  local pause = UI.Button(frame, UI.Upper(L["Pause"]), width, height or CHIP_HEIGHT, C.surface, C.soft)
  pause.label:SetFont(UI.TITLE_FONT, 12, "")
  UI.WithPicture(pause, "pause", 14)
  pause.glow = pause:CreateTexture(nil, "ARTWORK")
  pause.glow:SetAllPoints()
  UI.Paint(pause.glow, C.gold, 0.45)
  pause.blink = pause.glow:CreateAnimationGroup()
  pause.blink:SetLooping("BOUNCE")
  local fade = pause.blink:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(PULSE_LOW)
  fade:SetDuration(PULSE_TIME)
  fade:SetSmoothing("IN_OUT")
  pause.label:SetDrawLayer("OVERLAY")
  function pause.Refresh()
    local on, wanted = ns.Rescue:OnBreak(), ns.Rescue:Wanted()
    pause:SetShown(ns.Session:IsOpen())
    pause.label:SetText(UI.Upper(on and L["Resume"] or L["Pause"]))
    UI.Color(pause.label, (on or wanted) and C.gold or C.soft)
    pause.glow:SetShown(wanted)
    if wanted then pause.blink:Play() else pause.blink:Stop() end
  end
  pause:SetScript("OnClick", function() ns.Rescue:Toggle() end)
  pause:Hide()
  return pause
end

local function unstickTrade()
  if ns.Dispense and ns.Dispense.Stop then ns.Dispense:Stop() end
  if ClearCursor then pcall(ClearCursor) end
  if CancelTrade then pcall(CancelTrade) end
  if CloseTrade then pcall(CloseTrade) end
  if TradeFrame and TradeFrame:IsShown() and not InCombatLockdown() then
    pcall(HideUIPanel, TradeFrame)
    if TradeFrame:IsShown() then pcall(TradeFrame.Hide, TradeFrame) end
  end
  if ns.Trade and ns.Trade.Close then ns.Trade:Close() end
  if ns.WalkUp and ns.WalkUp.Stop then ns.WalkUp:Stop() end
  ns.Notify(L["Trade window reset. Ask them to trade you again."], "info")
  ns.Changed()
end

local function buildDeckHeader()
  header = {}
  header.toggle = buildChip()
  header.toggle:SetSize(80, BUTTON_ROW)
  header.toggle:SetPoint("TOPLEFT", PAD, -8)
  header.state = UI.Title(frame, 12, C.dim)
  header.state:Hide()
  header.pause = buildPause(68, 22)
  header.pause:SetPoint("LEFT", header.toggle, "RIGHT", 5, 0)
  local close = UI.Close(frame, function() MainWindow:Toggle() end)
  close:SetPoint("TOPRIGHT", -5, -11)
  local function add(icon, size, title, onClick)
    local button = UI.IconButton(frame, size, icon)
    button:SetScript("OnClick", onClick)
    UI.Tooltip(button, title)
    return button
  end
  local options = add("options", 28, L["Options"], function() ns.Options:Toggle() end)
  options:SetPoint("RIGHT", close, "LEFT", 1, 0)
  local unstick = add("trade", 28, L["Fix trade"], unstickTrade)
  unstick:SetPoint("RIGHT", options, "LEFT", -4, 0)
  local tavern = add("tavern", 28, "Inn Finder", function() ns.TavernPanel:Toggle() end)
  tavern:SetPoint("RIGHT", unstick, "LEFT", -4, 0)
  -- The two you need less, along the bottom.
  local earnings = add("earnings", 30, L["Earnings"], function() ns.Earnings:Toggle() end)
  earnings:SetPoint("BOTTOMLEFT", PAD, 4)
  local tester = add("test", 30, L["Tester mode"], function() ns.TestPanel:Toggle() end)
  tester:SetPoint("LEFT", earnings, "RIGHT", 8, 0)
  tavern.unread = UI.Dot(tavern, 6, "OVERLAY", C.accent)
  tavern.unread:SetPoint("TOPRIGHT", -2, -2)
  header.tavern = tavern
  local big = UI.Button(frame, UI.Upper(L["Big"]), 46, 30, C.surface, C.soft)
  big.label:SetFont(UI.TITLE_FONT, 15, "")
  big:SetPoint("BOTTOMRIGHT", -PAD, 4)
  big:SetScript("OnClick", function()
    ns.db.profile.deckView = false
    ReloadUI()
  end)
end

local function buildHeader()
  if ns.small then return buildDeckHeader() end
  header = {}
  local title = UI.Title(frame, 19, UI.HeadColor())
  title:SetPoint("TOPLEFT", PAD + 8, -15)
  title:SetText("TAXI PORTAL")
  title:SetAlpha(0)
  local art = frame:CreateTexture(nil, "ARTWORK")
  art:SetTexture(ns.MEDIA .. "media\\headmain")
  art:SetSize(108, 18)
  art:SetPoint("LEFT", title, "LEFT", -2, 0)
  header.state = UI.Title(frame, 10, C.dim)
  header.state:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
  local close = UI.Close(frame, function() MainWindow:Toggle() end)
  close:SetPoint("TOPRIGHT", -8, -14)
  local options = UI.IconButton(frame, HEAD_BUTTON, "options")
  options:SetPoint("RIGHT", close, "LEFT", 4, 0)
  options:SetScript("OnClick", function() ns.Options:Toggle() end)
  UI.Tooltip(options, L["Options"])
  local earnings = UI.IconButton(frame, HEAD_BUTTON, "earnings")
  earnings:SetPoint("RIGHT", options, "LEFT", -3, 0)
  earnings:SetScript("OnClick", function() ns.Earnings:Toggle() end)
  UI.Tooltip(earnings, L["Earnings"], L["What you made each day."])
  local unstick = UI.IconButton(frame, HEAD_BUTTON, "trade")
  unstick:SetPoint("RIGHT", earnings, "LEFT", -3, 0)
  unstick:SetScript("OnClick", unstickTrade)
  UI.Tooltip(unstick, L["Fix trade"],
    L["Closes a stuck trade window and drops anything held on the cursor. Nothing is traded."])
  local tester = UI.IconButton(frame, HEAD_BUTTON, "test")
  tester:SetPoint("RIGHT", unstick, "LEFT", -3, 0)
  tester:SetScript("OnClick", function() ns.TestPanel:Toggle() end)
  UI.Tooltip(tester, L["Tester mode"], L["Serve only the friends you tick, with no ads. To try things out with them."])
  local tavern = UI.IconButton(frame, HEAD_BUTTON, "tavern")
  tavern:SetPoint("RIGHT", tester, "LEFT", -3, 0)
  tavern:SetScript("OnClick", function() ns.TavernPanel:Toggle() end)
  UI.Tooltip(tavern, "Inn Finder", "Find someone at an inn far away, tip them and use a scroll to get there.")
  tavern.unread = UI.Dot(tavern, 6, "OVERLAY", C.accent)
  tavern.unread:SetPoint("TOPRIGHT", -2, -2)
  header.tavern = tavern
  header.toggle = buildChip()
  header.toggle:SetPoint("RIGHT", tavern, "LEFT", -4, 0)
  UI.Tooltip(header.toggle, L["Shop"],
    L["Open: whispers and chat requests are answered and invited. Closed: nothing is sent."])
  local rule = frame:CreateTexture(nil, "BORDER")
  rule:SetPoint("TOPLEFT", 1, -54)
  rule:SetPoint("TOPRIGHT", -1, -54)
  rule:SetHeight(1)
  UI.Paint(rule, C.white, 0.06)
end

local function buildStrip()
  strip = CreateFrame("Frame", nil, frame)
  strip:SetSize(INNER, stripHeight)
  strip:SetPoint("TOPLEFT", PAD, -stripTop())
end

local function buildList()
  list = CreateFrame("Frame", nil, frame)
  list:SetSize(INNER, CARD_HEAD)
  list:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -CARD_GAP)
  tradeBox = ns.TradeBox.Build(frame, ns.small and 380 or INNER)
  if ns.small then tradeBox.bg:SetColor(C.panel, 0.96) end
  tradeBox:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -CARD_GAP)
  local title = UI.Title(list, 11, C.accent)
  title:SetPoint("TOPLEFT", 2, -4)
  title:SetText(UI.Upper(L["Customers"]))
  if not header.pause then
    header.pause = buildPause(78, 20)
    header.pause:SetPoint("LEFT", title, "RIGHT", 12, 0)
    header.pause:SetParent(list)
    header.pause:SetFrameLevel(list:GetFrameLevel() + 5)
  end
  list.caption = UI.Label(list, ns.small and 14 or 12, C.dim, nil, "RIGHT")
  list.caption:SetPoint("TOPRIGHT", -2, -4)
  notice = CreateFrame("Frame", nil, list)
  notice:SetWidth(ns.small and 380 or INNER)
  notice.bg = notice:CreateTexture(nil, "BACKGROUND")
  notice.bg:SetAllPoints()
  notice.bar = notice:CreateTexture(nil, "BORDER")
  notice.bar:SetPoint("TOPLEFT")
  notice.bar:SetPoint("BOTTOMLEFT")
  notice.bar:SetWidth(STATUS_BAR)
  notice.text = UI.Wrapped(UI.Title(notice, ns.small and 19 or 13, C.soft), (ns.small and 380 or INNER) - 28)
  notice.text:SetPoint("TOPLEFT", 14, -7)
  notice:SetScript("OnMouseUp", function()
    local action = notice.action
    if not action then return end
    ns.Notify(nil)
    action()
  end)
  notice:Hide()
  emptyText = UI.Label(list, 13, C.dim)
  emptyText:SetWidth(INNER - 8)
end

local function buildStat(parent, index, text)
  local width = INNER / 3
  local stat = CreateFrame("Frame", nil, parent)
  stat:SetSize(width, FOOTER_HEIGHT)
  stat:SetPoint("TOPLEFT", (index - 1) * width, 0)
  if index > 1 then
    local rule = stat:CreateTexture(nil, "BORDER")
    rule:SetPoint("TOPLEFT", 0, -8)
    rule:SetPoint("BOTTOMLEFT", 0, 8)
    rule:SetWidth(1)
    UI.Paint(rule, C.white, 0.07)
  end
  local label = UI.Title(stat, ns.small and 13 or 10, C.dim)
  label:SetPoint("TOPLEFT", ns.small and 6 or 12, ns.small and -4 or -10)
  label:SetText(UI.Upper(text))
  stat.value = UI.Title(stat, STAT_SIZE, C.text)
  stat.value:SetPoint("BOTTOMLEFT", ns.small and 6 or 12, ns.small and 4 or 10)
  stat.value:SetWidth(width - (ns.small and 8 or 16))
  return stat
end

-- What you carry: bag slots taken of all, and your gold.
local PURSE_COIN = 13
local ROOMY, TIGHT = 12, 5
local purse

local function slots()
  local size = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
  local free = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
  local all, empty = 0, 0
  for bag = 0, 4 do
    local ok, count = pcall(size or function() end, bag)
    local fine, left = pcall(free or function() end, bag)
    if ok and fine and type(count) == "number" and type(left) == "number" and not ns.IsSecret(count) and not ns.IsSecret(left) then
      all, empty = all + count, empty + left
    end
  end
  return all, empty
end

-- Every character of yours that was here with the addon on.
local function allGold()
  local list, total = {}, 0
  for name, copper in pairs(ns.db.global.purse or {}) do
    list[#list + 1] = { name = name, copper = copper }
    total = total + copper
  end
  table.sort(list, function(a, b) return a.copper > b.copper end)
  return list, total
end

local function refreshPurse()
  if not purse then return end
  local all, empty = slots()
  local gold = GetMoney and GetMoney() or 0
  if ns.IsSecret(gold) then gold = 0 end
  ns.db.global.purse = ns.db.global.purse or {}
  ns.db.global.purse[ns.UnitFullName("player") or "?"] = gold
  purse.count:SetText(string.format("%d/%d", all - empty, all))
  UI.Color(purse.count, empty <= TIGHT and C.bad or empty <= ROOMY and C.gold or C.text)
  purse.gold:SetText(UI.Coins(ns.Money.FloorSilver(gold), PURSE_COIN))
  if ns.small then return end
  purse:SetWidth(32 + math.max(purse.count:GetStringWidth(), purse.gold:GetStringWidth()))
end

-- Out of the way while the yes or no reminder stands in the same place.
function MainWindow.Purse(on)
  if purse then purse:SetShown(on) end
end

local function buildPurse(button)
  local small = ns.small
  purse = CreateFrame("Frame", nil, frame)
  purse:SetSize(92, small and 28 or 22)
  if small then
    purse:SetPoint("BOTTOMRIGHT", -PAD - 46, 4)
  else
    purse:SetPoint("RIGHT", button, "LEFT", -12, 0)
  end
  purse.icon = purse:CreateTexture(nil, "ARTWORK")
  purse.icon:SetSize(small and 20 or 26, small and 20 or 26)
  purse.icon:SetPoint("LEFT")
  purse.icon:SetTexture(UI.BAG)
  purse.count = UI.Title(purse, small and 13 or 14, C.text)
  purse.count:SetPoint("LEFT", purse.icon, "RIGHT", small and 5 or 6, small and 7 or 9)
  purse.gold = UI.Title(purse, small and 13 or 14, C.gold)
  purse.gold:SetPoint("LEFT", purse.icon, "RIGHT", small and 5 or 6, small and -7 or -9)
  purse:EnableMouse(true)
  UI.Tooltip(purse, L["Your bags"], function()
    local all, empty = slots()
    local lines = { string.format(L["%d of %d slots taken, %d free."], all - empty, all, empty), "" }
    local list, total = allGold()
    for _, one in ipairs(list) do lines[#lines + 1] = one.name .. "  " .. UI.Coins(ns.Money.FloorSilver(one.copper)) end
    lines[#lines + 1] = UI.Colored(string.format(L["All your characters: %s"], UI.Coins(ns.Money.FloorSilver(total))), C.gold)
    return table.concat(lines, "\n")
  end)
  for _, event in ipairs({ "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD" }) do pcall(purse.RegisterEvent, purse, event) end
  purse:SetScript("OnEvent", refreshPurse)
  purse:SetScript("OnShow", refreshPurse)
  refreshPurse()
end

local function buildFooter()
  footer = CreateFrame("Frame", nil, frame)
  footer:SetSize(INNER, FOOTER_HEIGHT)
  footer:SetPoint("BOTTOMLEFT", PAD, CREDIT_ROW)
  local bg = footer:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  UI.Paint(bg, C.ground, 0.35)
  local rule = footer:CreateTexture(nil, "BORDER")
  rule:SetPoint("TOPLEFT")
  rule:SetPoint("TOPRIGHT")
  rule:SetHeight(1)
  UI.Paint(rule, C.white, 0.08)
  footer.today = buildStat(footer, 1, L["Today"])
  UI.Color(footer.today.value, C.gold)
  UI.Tooltip(footer.today, L["Today"], function()
    local demo = ns.Demo:Figures()
    local day = demo or ns.Database.Today()
    local rate = demo and demo.rate or ns.Session:PerHour()
    local lines = { string.format(L["Portals %s"], day.count) }
    if rate then lines[#lines + 1] = string.format(L["Hour %s"], UI.Coins(ns.Money.FloorSilver(rate))) end
    return table.concat(lines, "\n")
  end)
  footer.hour = buildStat(footer, 2, L["Per hour"])
  local ads = buildStat(footer, 3, L["Next ad"])
  footer.ad = ads.value
  UI.Tooltip(ads, L["Ads"], function() return footer.ad.long end)
  footer.post = CreateFrame("Button", nil, ads)
  footer.post:SetSize(44, 20)
  footer.post:SetPoint("TOPRIGHT", ns.small and -2 or -6, ns.small and -1 or -6)
  local label = UI.Title(footer.post, 11, C.accent, "RIGHT")
  label:SetPoint("RIGHT")
  label:SetText(UI.Upper(L["Post now"]))
  footer.post:HookScript("OnEnter", function() UI.Color(label, C.text) end)
  footer.post:HookScript("OnLeave", function() UI.Color(label, C.accent) end)
  footer.post:SetScript("OnClick", function() ns.Ads:Advertise() end)
  UI.Tooltip(footer.post, L["Advertise"], L["Posts your ad line once. The game only allows this from a click."])
  if ns.small then return buildPurse() end
  UI.Sign(frame):SetPoint("BOTTOMLEFT", 16, 6)
  -- The same place as Big in the small view, so one spot goes both ways.
  local small = UI.Button(frame, UI.Upper(L["Small"]), 60, 24, C.surface, C.soft)
  small.label:SetFont(UI.TITLE_FONT, 13, "")
  UI.WithPicture(small, "small", 15)
  small:SetPoint("BOTTOMRIGHT", -PAD, 16)
  small:SetScript("OnClick", function()
    ns.db.profile.deckView = true
    ReloadUI()
  end)
  UI.Tooltip(small, L["Small"], L["The small view for the Steam Deck, down the right side. The interface reloads."])
  buildPurse(small)
end

local function savePosition(self)
  local left, top = self:GetLeft(), self:GetTop()
  -- In the units of your own size: the window can be smaller for a while, see MakeRoom.
  local ratio = self:GetScale() / ns.db.profile.scale
  if left and top then ns.db.profile.position = { left * ratio, top * ratio } end
  ns.TalkPanel:Place()
end

local function saveSize(self)
  ns.db.profile.scale = self:GetScale()
  savePosition(self)
end

local function outOfCombat()
  return not InCombatLockdown()
end

-- The conversations are pinned to a side with no room left: the window steps
-- aside, and above or below it gets smaller too when the screen is too low.
-- Where you put it is kept, and it goes back when they are closed.
local ROOM_ROWS, ROOM_NOTICE = 3, 30
function MainWindow:MakeRoom()
  if not frame or ns.small then return end
  ns.Secure.Run("room", function()
    local side, wide, tall = ns.TalkPanel:Wants()
    local own, position = ns.db.profile.scale, ns.db.profile.position
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local least = stripTop() + stripHeight + CARD_GAP * 2 + ns.TradeBox.HEIGHT + CARD_HEAD + ROOM_NOTICE + ROOM_ROWS * ROW_HEIGHT
      + CARD_BOTTOM + FOOTER_GAP + FOOTER_HEIGHT + CREDIT_ROW + MORE_HEIGHT
    local scale = own
    roomTop = nil
    if side == "top" or side == "bottom" then scale = math.min(own, height / (least + tall)) end
    frame:SetScale(own)
    frame:ClearAllPoints()
    if position then
      frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position[1], position[2])
    else
      frame:SetPoint(unpack(DEFAULT_POINT))
    end
    local left, top = frame:GetLeft(), frame:GetTop()
    if not side or not left or not top then return end
    width, height, left, top = width / scale, height / scale, left * own / scale, top * own / scale
    local x, y = left, top
    if side == "left" then x = math.max(left, wide)
    elseif side == "right" then x = math.max(0, math.min(left, width - WIDTH - wide))
    elseif side == "top" then y = math.min(top, height - tall)
    else y = math.min(height, math.max(top, least + tall)) end
    roomTop = y
    if x == left and y == top and scale == own then return end
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
  end)
end

-- What the whole column needs, top to bottom.
local function deckHeight()
  return stripTop() + stripHeight + CARD_GAP + CARD_HEAD + ROWS * ROW_HEIGHT + FOOTER_GAP + FOOTER_HEIGHT + CREDIT_ROW
end

-- Deck view: down the right side, as big as the height of the screen allows.
function MainWindow:Dock()
  if not frame or not ns.small then return end
  ns.Secure.Run("dock", function()
    local scale = UIParent:GetHeight() / deckHeight()
    frame:SetScale(math.max(0.7, math.min(scale, UIParent:GetWidth() * 0.34 / WIDTH)))
    frame:SetHeight(UIParent:GetHeight() / frame:GetScale())
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, 0)
  end)
end

local function build()
  ns.small = ns.db.profile.deckView == true
  if ns.small then shrink() end
  frame = CreateFrame("Frame", "PortalShopV2Frame", UIParent)
  frame:SetSize(WIDTH, 300)
  frame:SetFrameStrata("MEDIUM")
  UI.Lift(frame, 100)
  if ns.small then
    MainWindow:Dock()
  else
    frame:SetScale(ns.db.profile.scale)
    UI.Movable(frame, savePosition, outOfCombat)
    local position = ns.db.profile.position
    if position then
      frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position[1], position[2])
    else
      frame:SetPoint(unpack(DEFAULT_POINT))
    end
  end
  UI.Window(frame)
  buildHeader()
  ns.CastButton:Build(frame, INNER, HERO_HEIGHT):SetPoint("TOPLEFT", PAD, -HERO_TOP)
  -- The wheel on the left, the radar on the right, the words in between.
  ns.Radar.Build(frame, ns.CastButton.ROUND):SetPoint("CENTER", frame, "TOPRIGHT", -PAD - ns.CastButton.ROUND / 2,
    -HERO_TOP - HERO_HEIGHT / 2)
  local mine = ns.Teleports.Build(frame, ns.small and 20 or 24)
  mine:SetPoint("BOTTOM", frame, "TOP", 0, -HERO_TOP - HERO_HEIGHT + 1)
  ns.ManaBar.Build(frame, INNER):SetPoint("TOPLEFT", PAD, -STRIP_BASE)
  buildStrip()
  buildList()
  buildFooter()
  if not ns.small then UI.SizeGrip(frame, saveSize, outOfCombat) end
  local elapsed = 0
  frame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < TICK then return end
    elapsed = 0
    refreshHeader()
    refreshFooter()
    if ns.Portals:AnyOpen() then refreshStrip() end
  end)
  frame:SetScript("OnShow", ns.Changed)
end

-- A trade opens on the left, clear of the Deck view: only kept on top.
local tradeStrata

function MainWindow:TradeAside()
  local trade = TradeFrame
  -- The Inn Finder is above everything, and you trade from it.
  local inn = PortalShopV2Tavern
  if trade and (UI.OnTop() or inn and inn:IsShown()) and not InCombatLockdown() then
    tradeStrata = tradeStrata or trade:GetFrameStrata()
    trade:SetFrameStrata("HIGH")
    trade:SetFrameLevel(500)
  end
end

function MainWindow:TradeBack()
  if not tradeStrata or InCombatLockdown() then return end
  TradeFrame:SetFrameStrata(tradeStrata)
  tradeStrata = nil
end

-- R2 hides the whole window for a look at the game and brings it back. Only
-- while the shop is open and out of a fight; the rest of the time it is yours.
local PEEK_KEY = "PADRTRIGGER"
local peek
local peeking = false

local function canPeek()
  local profile = ns.db.profile
  return profile.peekKey and (profile.steamDeck or profile.deckView) and ns.Session:IsOpen()
end

local function showAgain()
  peeking = false
  if frame:IsShown() or not ns.db.profile.shown then return end
  frame:Show()
  ns.CastButton:ApplyKey()
  MainWindow:Refresh()
end

function MainWindow:ApplyPeek()
  if not frame then return end
  if not peek then
    peek = CreateFrame("Button", "PortalShopV2PeekButton", UIParent)
    peek:RegisterForClicks("AnyDown")
    peek:SetScript("OnClick", function()
      if InCombatLockdown() then return end
      peeking = frame:IsShown()
      frame:SetShown(not peeking)
      ns.CastButton:ApplyKey()
      MainWindow:Refresh()
    end)
  end
  ns.Secure.Run("peek", function()
    ClearOverrideBindings(peek)
    if canPeek() then
      SetOverrideBindingClick(peek, true, PEEK_KEY, "PortalShopV2PeekButton", "LeftButton")
    elseif peeking then
      showAgain()
    end
  end)
end

function MainWindow:OnEnable()
  build()
  self:RegisterEvent("TRADE_SHOW", "TradeAside")
  self:RegisterEvent("TRADE_CLOSED", "TradeBack")
  self:RegisterMessage(ns.OPEN_CHANGED, "ApplyPeek")
  self:RegisterEvent("PLAYER_REGEN_ENABLED", "ApplyPeek")
  self:RegisterEvent("PLAYER_REGEN_DISABLED", function() if peek then ClearOverrideBindings(peek) end end)
  rebuildCells()
  frame:SetShown(ns.db.profile.shown)
  ns.CastButton:ApplyKey()
  self:ApplyPeek()
  self:Refresh()
  self:RegisterMessage(ns.CHANGED, "Refresh")
  self:RegisterMessage(ns.PORTALS_CHANGED, "RebuildPortals")
  if ns.small then
    pcall(self.RegisterEvent, self, "UI_SCALE_CHANGED", "Dock")
    pcall(self.RegisterEvent, self, "DISPLAY_SIZE_CHANGED", "Dock")
  end
end
