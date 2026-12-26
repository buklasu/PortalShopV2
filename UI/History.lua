local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local History = {}
ns.History = History

-- What happened with one player: what was said, whether their trade went
-- through, the portal, and who blocked them. Opens before an apology, so you
-- can see first whose mistake it was.

local WIDTH, HEIGHT = 480, 540
local PAD = 18
local LINES = 250
local WHO = { them = "text", auto = "accent", me = "gold", event = "dim" }

local frame, current

local function dayOf(line)
  return line.t and date("%d.%m", line.t) .. " " or ""
end

local function speaker(line, first)
  if line.who == "them" then return first .. ": " end
  if line.who == "auto" then return L["Addon"] .. ": " end
  if line.who == "me" then return L["You"] .. ": " end
  return "- "
end

-- The last trade with gold in it, the last time they were caught, who blocked.
local function facts(lines)
  local found = {}
  for i, line in ipairs(lines) do
    if line.who == "event" then
      local got = string.match(line.text, "^trade completed: got ([^,]+)")
      if got then
        found.paid, found.paidAt, found.paidLine = got, line, i
        found.goods = string.match(line.text, "gave (.+)$")
      elseif string.find(line.text, "^trade cancelled") then
        found.cancelled = line
      elseif string.find(line.text, "^took the portal without paying") then
        found.caught, found.caughtLine = line, i
      elseif string.find(line.text, "^blocked by") then
        found.blocked = line
      end
    end
  end
  return found
end

local function when(line)
  return dayOf(line) .. line.at
end

local function verdict(key, lines)
  local found, rows = facts(lines), {}
  if found.paid then
    rows[#rows + 1] = UI.Colored(string.format(L["Trade went through: they paid %s, %s."], found.paid, when(found.paidAt)), C.good)
    if found.goods then rows[#rows + 1] = UI.Colored(string.format(L["You gave %s in that trade."], found.goods), C.gold) end
  elseif found.cancelled then
    rows[#rows + 1] = UI.Colored(string.format(L["Trade cancelled, %s. No payment found."], when(found.cancelled)), C.bad)
  else
    rows[#rows + 1] = UI.Colored(L["No payment found."], C.bad)
  end
  local info = ns.Reports.InfoOf(key)
  local entry = ns.Regulars:Get(key)
  if entry and (entry.visits or 0) > 0 and (entry.paid or 0) > 0 then
    local last = type(entry.last) == "number" and date("%d.%m %H:%M", entry.last) or "?"
    rows[#rows + 1] = UI.Colored(string.format(L["Portals bought: %d, paid %s in all, last %s."], entry.visits,
      ns.Money.Text(entry.paid), last), C.good)
    if info and info.at and type(entry.last) == "number" and info.at >= entry.last and info.at - entry.last < 1800 then
      rows[#rows + 1] = UI.Colored(L["Blocked right after paying: it looks like the addon's mistake."], C.good)
    end
  end
  if found.caught then
    rows[#rows + 1] = UI.Colored(string.format(L["Blocked by the addon, %s: took a portal without paying."], when(found.caught)), C.text)
  elseif found.blocked then
    rows[#rows + 1] = UI.Colored(string.format("%s, %s.", found.blocked.text, when(found.blocked)), C.text)
  elseif ns.db.global.blocked[key] then
    rows[#rows + 1] = UI.Colored(info and info.reason == ns.Reports.UNPAID and L["Blocked for an unpaid portal."] or L["Blocked by you."], C.text)
  end
  if found.caught and found.paid and found.paidLine < found.caughtLine and not found.goods then
    rows[#rows + 1] = UI.Colored(L["They paid before the block: it looks like the addon's mistake."], C.good)
  end
  return table.concat(rows, "\n")
end

local function body(name, lines)
  if #lines == 0 then return UI.Colored(L["Nothing is saved about them."], C.dim) end
  local first = ns.Templates.FirstName(name)
  local out = {}
  for i = math.max(1, #lines - LINES + 1), #lines do
    local line = lines[i]
    out[#out + 1] = UI.Colored(when(line), C.faint) .. "  "
      .. UI.Colored(speaker(line, first) .. line.text, C[WHO[line.who] or "text"] or C.text)
  end
  return table.concat(out, "\n")
end

local function button(text, width, fill, color, action)
  local made = UI.Button(frame, text, width, 32, fill, color)
  made:SetScript("OnClick", function()
    local name = current
    frame:Hide()
    action(name)
    ns.Changed()
  end)
  return made
end

local function build()
  frame = CreateFrame("Frame", "PortalShopV2History", UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  UI.Window(frame)
  UI.Movable(frame, function() end)
  frame.title = UI.Title(frame, 20, C.text)
  frame.title:SetPoint("TOPLEFT", PAD, -16)
  frame.facts = UI.Label(frame, 13, C.text)
  frame.facts:SetPoint("TOPLEFT", PAD, -46)
  frame.facts:SetWidth(WIDTH - PAD * 2)
  frame.facts:SetWordWrap(true)
  frame.facts:SetJustifyH("LEFT")
  local well = CreateFrame("Frame", nil, frame)
  well:SetPoint("TOPLEFT", PAD, -136)
  well:SetPoint("BOTTOMRIGHT", -PAD, 62)
  UI.Card(well, C.field, C.line)
  local scroll = CreateFrame("ScrollFrame", nil, well)
  scroll:SetPoint("TOPLEFT", 10, -8)
  scroll:SetPoint("BOTTOMRIGHT", -10, 8)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(WIDTH - PAD * 2 - 24, 1)
  scroll:SetScrollChild(child)
  UI.Scroll(scroll, 40)
  frame.scroll, frame.child = scroll, child
  frame.text = UI.Label(child, 13, C.text)
  frame.text:SetPoint("TOPLEFT")
  frame.text:SetWidth(WIDTH - PAD * 2 - 24)
  frame.text:SetWordWrap(true)
  frame.text:SetJustifyH("LEFT")
  frame.sorry = button(L["Unblock + sorry"], 122, C.good, C.ground, function(name) ns.Freeload.Forgive(name, "whisper") end)
  frame.sorry:SetPoint("BOTTOMLEFT", PAD, 16)
  frame.mail = button(L["Unblock + mail"], 116, C.good, C.ground, function(name) ns.Freeload.Forgive(name, "mail") end)
  frame.mail:SetPoint("LEFT", frame.sorry, "RIGHT", 6, 0)
  frame.quiet = button(L["Unblock"], 84, C.raised, C.text, function(name)
    if ns.db.global.blocked[ns.Key(name)] then ns.Freeload.Forgive(name) else ns.Freeload.NoLetter(name) end
  end)
  frame.quiet:SetPoint("LEFT", frame.mail, "RIGHT", 6, 0)
  frame.close = button(L["Close"], 100, C.raised, C.text, function() end)
  frame.close:SetPoint("BOTTOMRIGHT", -PAD, 16)
  if UISpecialFrames then table.insert(UISpecialFrames, "PortalShopV2History") end
  frame:Hide()
end

local forLetter = false

function History:MailClosed()
  if forLetter and frame then frame:Hide() end
  forLetter = false
end

-- letter: their apology is filled in at the mailbox, this is why.
function History:Open(name, letter)
  if not frame then build() end
  current = name
  local key = ns.Key(name)
  local lines = ns.Talk.History(key)
  local blocked = ns.db.global.blocked[key] ~= nil
  frame.title:SetText(name)
  frame.facts:SetText(verdict(key, lines))
  frame.text:SetText(body(name, lines))
  frame.child:SetHeight(math.max(1, frame.text:GetStringHeight()))
  frame.sorry:SetShown(blocked)
  frame.mail:SetShown(blocked)
  frame.quiet:SetShown(blocked or letter == true)
  frame.quiet:ClearAllPoints()
  if blocked then
    frame.quiet:SetPoint("LEFT", frame.mail, "RIGHT", 6, 0)
  else
    frame.quiet:SetPoint("BOTTOMLEFT", PAD, 16)
  end
  frame.quiet.label:SetText(blocked and L["Unblock"] or L["No letter"])
  forLetter = letter == true
  if forLetter and MailFrame and MailFrame:IsShown() then
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", MailFrame, "TOPLEFT", -12, 0)
  end
  frame.close.label:SetText(blocked and L["Keep blocked"] or L["Close"])
  frame:Show()
  frame:Raise()
  C_Timer.After(0, function()
    frame.scroll:SetVerticalScroll(math.max(0, frame.child:GetHeight() - frame.scroll:GetHeight()))
  end)
end
