local _, ns = ...

local L = ns.L
local UI = ns.UI
local C = UI.C
local Settings = UI.Settings
local Kit = UI.OptionsKit

local ChatPage = {}
Kit.Chat = ChatPage

local COLUMN = Kit.COLUMN
local BOX_HEIGHT = 220
local WORDS_MAX = 2000
local SCROLL_STEP = 40

local function wordBox(col)
  col:Caption(L["One word or phrase per line. Chat with one of them is skipped and shows in the log."], nil, COLUMN)
  col:Take(40)
  local well = CreateFrame("Button", nil, col.parent)
  well:SetSize(COLUMN, BOX_HEIGHT)
  well:SetPoint("TOPLEFT", col.x, -col:Take(BOX_HEIGHT + 8))
  local ring = UI.Box(well, "BACKGROUND", -2, -1)
  ring:SetColor(C.accent, 0)
  UI.Box(well, "BACKGROUND", -1):SetColor(C.surface)
  local scroll = CreateFrame("ScrollFrame", nil, well)
  scroll:SetPoint("TOPLEFT", 10, -8)
  scroll:SetPoint("BOTTOMRIGHT", -10, 8)
  UI.Scroll(scroll, SCROLL_STEP)
  local box = CreateFrame("EditBox", "PortalShopV2IgnoreWords", scroll)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetMaxLetters(WORDS_MAX)
  box:SetFontObject("ChatFontNormal")
  UI.Readable(box, UI.BODY_FONT, 14)
  UI.Color(box, C.text)
  box:SetWidth(COLUMN - 20)
  scroll:SetScrollChild(box)
  UI.FollowCursor(box, scroll)
  well:SetScript("OnClick", function() box:SetFocus() end)
  box:HookScript("OnEditFocusGained", function() ring:SetColor(C.accent, 0.8) end)
  box:HookScript("OnEditFocusLost", function()
    ring:SetColor(C.accent, 0)
    Settings.Changed()
  end)
  box:SetScript("OnTextChanged", function(self, typed)
    UI.FitFont(self)
    if typed then Settings.SetIgnoreWords(self:GetText()) end
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  Kit.OnRefresh(function()
    if not box:HasFocus() then box:SetText(Kit.Profile().ignoreWords or "") end
  end)
  col.parent:HookScript("OnHide", function() box:ClearFocus() end)
  col:Caption(L["Customers you already have are never skipped for it."], C.faint, COLUMN)
  col:Take(24)
end

local function builtIn(col)
  col:Caption(L["Lockpick, lockbox and enchant requests are always skipped, so are trainers, boats and zeppelins."],
    nil, COLUMN)
  col:Take(40)
end

function ChatPage.Build(page)
  local left = Kit.Column(page, Kit.LEFT, Kit.TOP)
  left:Card(L["Ignore chat with these words"], wordBox)
  left:Card(L["Always skipped"], builtIn)
  local right = Kit.Column(page, Kit.RIGHT, Kit.TOP)
  right:Section(L["Conversations"], ns.UI.Settings.TALK)
  Kit.Logs(right)
end
