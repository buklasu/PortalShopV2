local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

local INSET = 14
local ROW_HEIGHT = 46
local HEADER_HEIGHT = 40
local STATUS_HEIGHT = 30
local DATE_FORMAT = "%d %b"
local SCROLL_STEP = ROW_HEIGHT * 2
local BUTTON_WIDTH = 80
local BUTTON_ROOM = BUTTON_WIDTH * 3 + 48
local BAR_HEIGHT = 52
local FOUND_MAX = 12
local CLEAR_WIDTH = 140
local WIDTH = ns.Hub.BODY_WIDTH - INSET * 2

local child, empty, status, bar, scroll
local wanted = ""
local headers = {}
local rows = {}

local function hit(name)
  return ns.Similar.Score(wanted, name)
end

local function names()
  local sorted = {}
  for key, name in pairs(ns.db.global.blocked) do
    local score = hit(name)
    if score then sorted[#sorted + 1] = { key = key, name = name, score = score } end
  end
  table.sort(sorted, function(a, b)
    if a.score ~= b.score then return a.score < b.score end
    return string.lower(a.name) < string.lower(b.name)
  end)
  return sorted
end

local function reasonText(key)
  local info = ns.Reports.InfoOf(key)
  if not info then return "" end
  local when = date(DATE_FORMAT, info.at)
  if info.reason ~= ns.Reports.UNPAID then return string.format(L["Blocked by you on %s"], when) end
  local portal = ns.PortalByKey(info.city)
  return string.format(L["Took your portal to %s without paying, %s"], portal and portal.name or L["a city"], when)
end

local function reportText(entry)
  local last = entry.latest
  local text = string.format(L["%s, %s: %s"], last.mage, date(DATE_FORMAT, last.at),
    UI.ReasonText(last.reason, last.city))
  if entry.count == 1 then return text end
  return string.format(L["%d mages. Last: %s"], entry.count, text)
end

local function textButton(row, x, onClick)
  local button = CreateFrame("Button", nil, row)
  button:SetSize(BUTTON_WIDTH, 24)
  button:SetPoint("RIGHT", x, 0)
  button.label = UI.Title(button, 13, C.accent, "RIGHT")
  button.label:SetPoint("RIGHT")
  button:HookScript("OnEnter", function() UI.Color(button.label, C.text) end)
  button:HookScript("OnLeave", function() UI.Color(button.label, C.accent) end)
  button:SetScript("OnClick", function()
    onClick(row)
    ns.Changed()
  end)
  return button
end

local function primaryClicked(row)
  if row.kind == "theirs" or row.kind == "free" then ns.Group:Block(row.who) else ns.Freeload.Pardon(row.who) end
end

local function shareClicked(row)
  local info = ns.Reports.InfoOf(row.key)
  ns.Reports.SetShared(row.key, not (info and info.share))
end

local function buildRow(index)
  local row = CreateFrame("Frame", nil, child)
  row:SetSize(WIDTH, ROW_HEIGHT)
  if index > 1 then
    local rule = row:CreateTexture(nil, "BORDER")
    rule:SetPoint("TOPLEFT")
    rule:SetPoint("TOPRIGHT")
    rule:SetHeight(1)
    UI.Paint(rule, C.line)
  end
  row.name = UI.Title(row, 14, C.text)
  row.name:SetPoint("TOPLEFT", 14, -8)
  row.reason = UI.Label(row, 12, C.dim)
  row.reason:SetPoint("TOPLEFT", 14, -26)
  row.reason:SetWidth(WIDTH - 14 - BUTTON_ROOM)
  row.primary = textButton(row, -12, primaryClicked)
  row.share = textButton(row, -24 - BUTTON_WIDTH, shareClicked)
  row.copy = textButton(row, -36 - BUTTON_WIDTH * 2, function(self) ns.Clip.Copy(self.who) end)
  row.copy.label:SetText(L["Copy"])
  rows[index] = row
  return row
end

local function place(index, y)
  local row = rows[index] or buildRow(index)
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", 0, -y)
  row:Show()
  return row, y + ROW_HEIGHT
end

local function placeMine(index, entry, y)
  local row, after = place(index, y)
  row.kind, row.key, row.who = "mine", entry.key, entry.name
  row.name:SetText(entry.name)
  row.reason:SetText(reasonText(entry.key))
  row.primary.label:SetText(L["Unblock"])
  local info = ns.Reports.InfoOf(entry.key)
  row.share:Show()
  row.share.label:SetText(info and info.share and L["Reported"] or L["Report"])
  return after
end

local function placeTheirs(index, entry, y, kind)
  local row, after = place(index, y)
  row.kind, row.key, row.who = kind, entry.key, entry.name
  row.name:SetText(entry.name)
  row.reason:SetText(reportText(entry))
  row.primary.label:SetText(kind == "net" and L["Unblock"] or L["Block"])
  row.share:Hide()
  return after
end

-- Someone you looked for who is not blocked: said plainly, and since when.
local function placeFree(index, entry, y)
  local row, after = place(index, y)
  row.kind, row.key, row.who = "free", entry.key, entry.name
  row.name:SetText(entry.name)
  row.reason:SetText(entry.since and string.format(L["Not blocked. Unblocked %s"], entry.since) or L["Not blocked."])
  row.primary.label:SetText(L["Block"])
  row.share:Hide()
  return after
end

local function unblockedAt(key)
  local since
  for _, line in ipairs(ns.Talk.History(key) or {}) do
    if line.who == "event" and string.find(line.text, "^unblocked") then
      since = (line.t and date(DATE_FORMAT, line.t) .. ", " or "") .. (line.at or "")
    end
  end
  return since
end

-- Everyone you ever talked to, for a name that is not on the list.
local function others()
  local found = {}
  if #wanted < 2 then return found end
  for _, talk in ipairs(ns.Talk.Everyone()) do
    local score = talk.name and not ns.db.global.blocked[talk.key] and hit(talk.name)
    if score then found[#found + 1] = { key = talk.key, name = talk.name, score = score } end
  end
  table.sort(found, function(a, b)
    if a.score ~= b.score then return a.score < b.score end
    return a.key < b.key
  end)
  for i = #found, FOUND_MAX + 1, -1 do found[i] = nil end
  for _, entry in ipairs(found) do entry.since = unblockedAt(entry.key) end
  return found
end

local function split()
  local net, suspects = {}, {}
  for _, entry in ipairs(ns.Reports.Listed()) do
    if not hit(entry.name) then
      -- Not who you look for.
    elseif entry.verdict == ns.Reports.BLOCK then
      net[#net + 1] = entry
    else
      suspects[#suspects + 1] = entry
    end
  end
  return net, suspects
end

local function section(which, list, index, y)
  local header = headers[which]
  header:SetShown(#list > 0)
  if #list == 0 then return index, y end
  header:ClearAllPoints()
  header:SetPoint("TOPLEFT", 14, -(y + 16))
  y = y + HEADER_HEIGHT
  for _, entry in ipairs(list) do
    index = index + 1
    y = (which == "free" and placeFree or placeTheirs)(index, entry, y, which)
  end
  return index, y
end

local function statusText(reported)
  if not ns.Reports.On() then
    return L["Network is off, so only your own blocks count. The switch is on the Shop page."]
  end
  local seen, trusted = ns.Trust.Counts()
  return string.format(L["Network: %d PortalShop mages seen this month, %d trusted. %d players reported."],
    seen, trusted, reported)
end

local function refresh()
  if not child then return end
  local mine = names()
  local net, suspects = split()
  status:SetText(statusText(#net + #suspects))
  local y, index = wanted == "" and STATUS_HEIGHT or 0, 0
  for _, entry in ipairs(mine) do
    index = index + 1
    y = placeMine(index, entry, y)
  end
  index, y = section("net", net, index, y)
  index, y = section("theirs", suspects, index, y)
  local free = others()
  index, y = section("free", free, index, y)
  for i = index + 1, #rows do rows[i]:Hide() end
  child:SetHeight(math.max(1, y))
  local none = index == 0
  empty:SetShown(none)
  if none then
    empty:SetText(wanted ~= "" and string.format(L["Nobody like \"%s\", blocked or not."], wanted)
      or L["Nobody is blocked. Shift-click the X next to a customer to block them."])
  end
  status:SetShown(wanted == "")
  local all = 0
  for _ in pairs(ns.db.global.blocked) do all = all + 1 end
  bar.count:SetText(string.format(L["%d of %d"], #mine, all))
end

local function headerLabel(text, color)
  local label = UI.Title(child, 13, color or C.bad)
  label:SetText(text)
  label:Hide()
  return label
end

local function seek(text)
  wanted = string.gsub(text or "", "^%s*(.-)[%s%.,!%?]*$", "%1")
  bar.hint:SetShown((text or "") == "")
  bar.clear:SetShown((text or "") ~= "")
  if scroll then scroll:SetVerticalScroll(0) end
  refresh()
end

local HEARD = {
  listen = { L["Listening..."], C.bad },
  work = { L["Writing it down..."], C.gold },
}

local function paintBar()
  local text = ns.Clip.Text()
  bar.paste:SetShown(text ~= nil)
  if text then bar.paste.label:SetText(UI.Upper(L["Paste"]) .. "  " .. UI.Colored(text, C.text)) end
end

-- Type, hold R4 and speak, or paste a name you copied.
local function buildBar(page)
  bar = CreateFrame("Frame", nil, page)
  bar:SetPoint("TOPLEFT", INSET, -8)
  bar:SetPoint("TOPRIGHT", -INSET, -8)
  bar:SetHeight(BAR_HEIGHT - 10)
  local field = UI.Field(bar, 330, 34)
  field:SetPoint("LEFT")
  field:SetTextInsets(38, 34, 0, 0)
  bar.field = field
  bar.mic = field:CreateTexture(nil, "OVERLAY")
  bar.mic:SetTexture(UI.MIC)
  bar.mic:SetSize(18, 18)
  bar.mic:SetPoint("LEFT", 11, 0)
  UI.Tint(bar.mic, C.dim)
  bar.hint = UI.Label(field, 14, C.dim)
  bar.hint:SetPoint("LEFT", 38, 0)
  bar.hint:SetText(L["Search a name"])
  bar.clear = UI.Close(field, function() field:SetText("") end)
  bar.clear:SetPoint("RIGHT", -4, 0)
  bar.paste = UI.Button(bar, "", 210, 30, C.raised, C.gold)
  bar.paste:SetPoint("LEFT", field, "RIGHT", 10, 0)
  bar.paste:SetScript("OnClick", function()
    field:SetText(ns.Clip.Text() or "")
    field:SetFocus()
    field:HighlightText()
  end)
  bar.count = UI.Title(bar, 14, C.soft, "RIGHT")
  bar.count:SetPoint("RIGHT", -6, 0)
  field:SetScript("OnTextChanged", function(self) seek(self:GetText()) end)
  field:SetScript("OnEscapePressed", field.ClearFocus)
  field:SetScript("OnEnterPressed", field.ClearFocus)
  ns.Voice.Watch(field, function(phase)
    local heard = HEARD[phase]
    UI.Tint(bar.mic, heard and heard[2] or field:HasFocus() and C.gold or C.dim)
    bar.hint:SetText(heard and heard[1] or L["Search a name"])
    UI.Color(bar.hint, heard and heard[2] or C.dim)
  end)
  bar.clear:Hide()
  ns.Clip.OnCopy(paintBar)
  paintBar()
end

local function build(page)
  buildBar(page)
  local card = CreateFrame("Frame", nil, page)
  card:SetPoint("TOPLEFT", INSET, -8 - BAR_HEIGHT)
  card:SetPoint("BOTTOMRIGHT", -INSET, 8)
  UI.Card(card)
  scroll = CreateFrame("ScrollFrame", nil, card)
  scroll:SetPoint("TOPLEFT", 0, -2)
  scroll:SetPoint("BOTTOMRIGHT", 0, 2)
  UI.Scroll(scroll, SCROLL_STEP)
  child = CreateFrame("Frame", nil, scroll)
  child:SetSize(WIDTH, 1)
  scroll:SetScrollChild(child)
  status = UI.Wrapped(UI.Label(child, 12, C.dim), WIDTH - 28)
  status:SetPoint("TOPLEFT", 14, -10)
  headers.net = headerLabel(L["Blocked by the network"])
  headers.theirs = headerLabel(L["Reported by other mages, they pay first"])
  headers.free = headerLabel(L["Not blocked"], C.good)
  empty = UI.Wrapped(UI.Label(card, 14, C.dim), WIDTH - 28)
  empty:SetPoint("TOPLEFT", 14, -(STATUS_HEIGHT + 8))
  empty:SetText(L["Nobody is blocked. Shift-click the X next to a customer to block them."])
end

local function clearButton(holder)
  local button = UI.ShiftButton(holder, L["Clear block list"], CLEAR_WIDTH, C.soft,
    L["Shift-click Clear block list to unblock everyone."], UI.Settings.ClearBlocked)
  button:SetPoint("LEFT", INSET, 0)
  return INSET + CLEAR_WIDTH + 12
end

local function count()
  local total = #(split())
  for _ in pairs(ns.db.global.blocked) do total = total + 1 end
  return total > 0 and tostring(total) or ""
end

ns.Hub:AddPage({
  key = "blocked", name = L["Blocked players"], subtitle = L["They get no answer and no invite."],
  note = L["Shift-click to unblock everyone."], build = build, show = refresh, refresh = refresh,
  footer = clearButton, count = count,
})
