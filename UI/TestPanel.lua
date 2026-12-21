local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C

local TestPanel = ns.addon:NewModule("TestPanel", "AceEvent-3.0")
ns.TestPanel = TestPanel

-- Tester mode switch and who the testers are: your friends list to tick, and
-- names you add by hand.

local WIDTH = 300
local PAD = 14
local ROW = 30
local ROW_GAP = 3
local LIST_HEIGHT = 260
local NAME_FIELD = WIDTH - PAD * 2 - 66

local frame, switch, list, rows, field, caption

local function showRows()
  rows.Reset()
  local y = 0
  for _, friend in ipairs(ns.Test.Friends()) do
    local row = rows.Get()
    row.friend = friend
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    local where = friend.friend and (friend.online and L["online"] or L["offline"]) or L["added by hand"]
    row.line:SetText(friend.name .. "  " .. UI.Colored(where, friend.online and C.good or C.faint))
    row.Set(friend.tester, not friend.online and friend.friend)
    y = y + ROW + ROW_GAP
  end
  list.child:SetHeight(math.max(1, y))
  list.empty:SetShown(y == 0)
end

function TestPanel:Refresh()
  if not frame or not frame:IsShown() then return end
  switch.Set(ns.Test.On())
  local count = 0
  for _ in pairs(ns.Test.Testers()) do count = count + 1 end
  caption:SetText(string.format(L["Only the players ticked below are served. No ads. Test blocks are lifted after. %d testers."], count))
  showRows()
end

local function newRow()
  local row = UI.Switch(list.child, WIDTH - PAD * 2 - 8, ROW, "", nil)
  row:SetScript("OnClick", function(self)
    ns.Test.Set(self.friend.name, not ns.Test.IsTester(self.friend.key))
    TestPanel:Refresh()
  end)
  return row
end

local function add()
  local name = field:GetText()
  name = name and string.match(name, "^%s*(.-)%s*$")
  if name and name ~= "" then ns.Test.Set(name, true) end
  field:SetText("")
  field:ClearFocus()
  TestPanel:Refresh()
end

local function build()
  local main = ns.MainWindow:Frame()
  if not main then return false end
  frame = CreateFrame("Frame", "PortalShopV2Test", main)
  frame:SetWidth(WIDTH)
  frame:SetPoint("TOPRIGHT", main, "TOPRIGHT", -10, -50)
  frame:SetFrameLevel(main:GetFrameLevel() + 30)
  frame:EnableMouse(true)
  UI.Window(frame, C.gold)
  UI.Closable("PortalShopV2Test")
  local title = UI.Title(frame, 16, C.text)
  title:SetPoint("TOPLEFT", PAD + 4, -14)
  title:SetText(UI.Upper(L["Tester mode"]))
  local close = UI.Close(frame, function() frame:Hide() end)
  close:SetPoint("TOPRIGHT", -8, -10)

  switch = UI.Switch(frame, WIDTH - PAD * 2, 34, L["Tester mode on"], nil)
  switch:SetPoint("TOPLEFT", PAD, -42)
  switch:SetScript("OnClick", function()
    ns.Test.SetOn(not ns.Test.On())
    TestPanel:Refresh()
  end)
  caption = UI.Label(frame, 12, C.dim)
  caption:SetPoint("TOPLEFT", PAD + 4, -82)
  UI.Wrapped(caption, WIDTH - PAD * 2 - 8)

  local head = UI.Title(frame, 12, C.gold)
  head:SetPoint("TOPLEFT", PAD + 4, -122)
  head:SetText(UI.Upper(L["Testers"]))

  list = CreateFrame("ScrollFrame", nil, frame)
  list:SetPoint("TOPLEFT", PAD, -140)
  list:SetSize(WIDTH - PAD * 2 - 4, LIST_HEIGHT)
  list.child = CreateFrame("Frame", nil, list)
  list.child:SetSize(WIDTH - PAD * 2 - 8, 1)
  list:SetScrollChild(list.child)
  UI.Scroll(list, ROW * 2)
  UI.ScrollThumb(list, 1)
  list.empty = UI.Label(frame, 12, C.dim)
  list.empty:SetPoint("TOPLEFT", PAD + 4, -146)
  UI.Wrapped(list.empty, WIDTH - PAD * 2 - 8)
  list.empty:SetText(L["Your friends list is empty. Add a tester by name below."])
  rows = UI.Pool(newRow)

  field = UI.Field(frame, NAME_FIELD, 26)
  field:SetPoint("TOPLEFT", PAD, -(146 + LIST_HEIGHT))
  field:SetScript("OnEnterPressed", add)
  field:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local button = UI.Button(frame, UI.Upper(L["Add"]), 60, 26, C.gold, C.ground)
  button:SetPoint("LEFT", field, "RIGHT", 6, 0)
  button:SetScript("OnClick", add)
  UI.Tooltip(button, L["Add a tester"], L["Type a name (Name or Name-Realm) and add it to the testers."])
  frame:SetHeight(146 + LIST_HEIGHT + 26 + PAD + 4)
  frame:SetScript("OnShow", function() TestPanel:Refresh() end)
  frame:Hide()
  return true
end

function TestPanel:Toggle()
  if not frame and not build() then return end
  frame:SetShown(not frame:IsShown())
  if frame:IsShown() and C_FriendList and C_FriendList.ShowFriends then pcall(C_FriendList.ShowFriends) end
end

function TestPanel:OnEnable()
  self:RegisterEvent("FRIENDLIST_UPDATE", function() TestPanel:Refresh() end)
  self:RegisterMessage(ns.CHANGED, function() TestPanel:Refresh() end)
end
