local _, ns = ...

local CITY_MAP_TYPE = 3
local LAST_BAG = 4
local CHAT_PREFIX = "|cffffd100Taxi Portal|r "
local COIN_SOUND = ns.MEDIA .. "media\\coin.ogg"
local ALERT_SOUND = 3081

local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage

function ns.IsSecret(value)
  if type(issecretvalue) ~= "function" then return false end
  local ok, secret = pcall(issecretvalue, value)
  return ok and secret == true
end

function ns.Text(value)
  if ns.IsSecret(value) or type(value) ~= "string" or value == "" then return nil end
  return value
end

function ns.Number(value)
  if ns.IsSecret(value) or type(value) ~= "number" then return nil end
  return value
end

function ns.Print(message)
  DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. message)
end

function ns.PlayCoins()
  pcall(PlaySoundFile, COIN_SOUND, "Master")
end

function ns.PlayAlert()
  local kit = (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or ALERT_SOUND
  pcall(PlaySound, kit, "Master")
end

local function surnameSeparator()
  local consts = Constants and Constants.CharacterNameSeparatorConsts
  local separator = consts and consts.CHARACTERNAME_SURNAME_SEPARATOR
  if type(separator) == "string" and separator ~= "" then return separator end
  return " "
end

function ns.UnitFullName(unit)
  local first, second = UnitName(unit)
  first, second = ns.Text(first), ns.Text(second)
  if not first then return nil end
  if not second then return first end
  if ns.FOREVER then return first .. surnameSeparator() .. second end
  return first .. "-" .. second
end

function ns.Key(name)
  local realm = GetNormalizedRealmName()
  if not ns.FOREVER and type(realm) == "string" and realm ~= "" then
    local suffix = "-" .. realm
    if #name > #suffix and string.sub(name, -#suffix) == suffix then
      name = string.sub(name, 1, -#suffix - 1)
    end
  end
  return string.lower(name)
end

function ns.SpellKnown(spell)
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    local ok, known = pcall(C_SpellBook.IsSpellKnown, spell)
    if ok and not ns.IsSecret(known) then return known == true end
  end
  if IsPlayerSpell then return IsPlayerSpell(spell) == true end
  if IsSpellKnown then return IsSpellKnown(spell) == true end
  return false
end

function ns.SpellName(spell)
  if C_Spell and C_Spell.GetSpellName then return ns.Text(C_Spell.GetSpellName(spell)) end
  if GetSpellInfo then return ns.Text((GetSpellInfo(spell))) end
  return nil
end

function ns.SpellIcon(spell)
  if C_Spell and C_Spell.GetSpellTexture then return (C_Spell.GetSpellTexture(spell)) end
  if GetSpellTexture then return (GetSpellTexture(spell)) end
  return nil
end

-- The picture of a city: the clean one, from your own teleport there.
function ns.CityIcon(portal)
  return portal and (ns.SpellIcon(portal.teleport) or ns.SpellIcon(portal.spell)) or nil
end

local function cooldownOf(spell)
  if C_Spell and C_Spell.GetSpellCooldown then
    local ok, info = pcall(C_Spell.GetSpellCooldown, spell)
    if not ok or type(info) ~= "table" then return nil end
    return info.startTime, info.duration
  end
  if not GetSpellCooldown then return nil end
  local ok, start, duration = pcall(GetSpellCooldown, spell)
  if not ok then return nil end
  return start, duration
end

function ns.SpellCooldown(spell)
  if not spell then return nil end
  local start, duration = cooldownOf(spell)
  if ns.IsSecret(start) or ns.IsSecret(duration) then return nil end
  if type(start) ~= "number" or type(duration) ~= "number" or start <= 0 or duration <= 0 then return nil end
  return start, duration
end

-- False when the game keeps the cooldown from addons.
function ns.CooldownKnown(spell)
  local ok, start, duration = pcall(cooldownOf, spell)
  return ok and not ns.IsSecret(start) and not ns.IsSecret(duration)
    and type(start) == "number" and type(duration) == "number"
end

function ns.SpellReady(spell)
  local usable = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
  if not usable or not spell then return false end
  local ok, ready, noMana = pcall(usable, spell)
  if not ok or ns.IsSecret(ready) or ns.IsSecret(noMana) then return false end
  return ready == true or noMana == true
end

function ns.ClassOf(guid)
  if not GetPlayerInfoByGUID or ns.IsSecret(guid) or type(guid) ~= "string" or guid == "" then return nil end
  local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
  return ok and ns.Text(class) or nil
end

function ns.IsNearby(guid)
  if not UnitTokenFromGUID or ns.IsSecret(guid) or type(guid) ~= "string" or guid == "" then return false end
  local ok, unit = pcall(UnitTokenFromGUID, guid)
  return ok and ns.Text(unit) ~= nil
end

function ns.ItemCount(item)
  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not count or not item then return 0 end
  local ok, amount = pcall(count, item)
  return ok and ns.Number(amount) or 0
end

function ns.RuneCount()
  return ns.ItemCount(ns.RUNE_ITEM)
end

function ns.ItemName(item)
  local read = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
  if not read or not item then return nil end
  local ok, name = pcall(read, item)
  return ok and ns.Text(name) or nil
end

function ns.ItemIcon(item)
  local read = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  if not read or not item then return nil end
  local ok, icon = pcall(read, item)
  return ok and not ns.IsSecret(icon) and icon or nil
end

local function flag(value)
  return not ns.IsSecret(value) and value == true
end

local function bagItem(bag, slot)
  local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
  if not ok or type(info) ~= "table" then return nil end
  return ns.Number(info.itemID), ns.Number(info.stackCount), flag(info.isLocked)
end

local function bagSize(bag)
  local ok, size = pcall(C_Container.GetContainerNumSlots, bag)
  return ok and ns.Number(size) or 0
end

function ns.BagStacks(item)
  local list = {}
  if not C_Container or not item then return list end
  for bag = 0, LAST_BAG do
    for slot = 1, bagSize(bag) do
      local id, count, locked = bagItem(bag, slot)
      if id == item and count then list[#list + 1] = { bag = bag, slot = slot, count = count, locked = locked } end
    end
  end
  return list
end

local function linkedItem(index)
  if not GetTradePlayerItemLink then return nil end
  local ok, link = pcall(GetTradePlayerItemLink, index)
  link = ok and ns.Text(link)
  return link and tonumber(string.match(link, "item:(%d+)")) or nil
end

function ns.TradeItem(index)
  if not GetTradePlayerItemInfo then return nil end
  local ok, _, _, count, _, _, _, _, item = pcall(GetTradePlayerItemInfo, index)
  if not ok then return nil end
  count = ns.Number(count)
  if not count or count <= 0 then return nil end
  return ns.Number(item) or linkedItem(index), count
end

function ns.CursorEmpty()
  if not GetCursorInfo then return false end
  local ok, kind = pcall(GetCursorInfo)
  return ok and not ns.IsSecret(kind) and kind == nil
end

local function holding(item)
  local ok, kind, id = pcall(GetCursorInfo)
  return ok and not ns.IsSecret(kind) and kind == "item" and ns.Number(id) == item
end

-- One bag stack onto another of the same item.
function ns.JoinStacks(from, onto, item)
  if not C_Container or not ns.CursorEmpty() then return false end
  if pcall(C_Container.PickupContainerItem, from.bag, from.slot) and holding(item) then
    pcall(C_Container.PickupContainerItem, onto.bag, onto.slot)
  end
  local done = ns.CursorEmpty()
  pcall(ClearCursor)
  return done
end

-- Part of a stack onto another one of the same.
function ns.MoveOnto(from, count, onto, item)
  if not C_Container or not C_Container.SplitContainerItem or not ns.CursorEmpty() then return false end
  if pcall(C_Container.SplitContainerItem, from.bag, from.slot, count) and holding(item) then
    pcall(C_Container.PickupContainerItem, onto.bag, onto.slot)
  end
  local done = ns.CursorEmpty()
  pcall(ClearCursor)
  return done
end

-- The stack a drink is taken from: the game goes by the place in the bags. In
-- the trade it is locked, and then the key does nothing at all.
function ns.FirstStack(item)
  return ns.BagStacks(item)[1]
end

-- Part of a stack into an empty place in the bags; false when they are full.
function ns.SplitInBags(stack, count, item)
  if not C_Container or not C_Container.SplitContainerItem or not ns.CursorEmpty() then return false end
  for bag = 0, LAST_BAG do
    for slot = 1, bagSize(bag) do
      if not bagItem(bag, slot) then
        if pcall(C_Container.SplitContainerItem, stack.bag, stack.slot, count) and holding(item) then
          pcall(C_Container.PickupContainerItem, bag, slot)
        end
        local done = ns.CursorEmpty()
        pcall(ClearCursor)
        return done
      end
    end
  end
  return false
end

function ns.PutInTrade(bag, slot, tradeSlot, item)
  if not C_Container or not ClickTradeButton or not ns.CursorEmpty() then return false end
  if not pcall(C_Container.PickupContainerItem, bag, slot) or not holding(item) then
    pcall(ClearCursor)
    return false
  end
  pcall(ClickTradeButton, tradeSlot)
  if ns.CursorEmpty() then return true end
  pcall(ClearCursor)
  return false
end

-- Part of a bag stack into a trade slot: split it off, then drop it in.
function ns.PutPartInTrade(bag, slot, tradeSlot, item, count)
  if not C_Container or not C_Container.SplitContainerItem or not ClickTradeButton or not ns.CursorEmpty() then
    return false
  end
  if not pcall(C_Container.SplitContainerItem, bag, slot, count) or not holding(item) then
    pcall(ClearCursor)
    return false
  end
  pcall(ClickTradeButton, tradeSlot)
  if ns.CursorEmpty() then return true end
  pcall(ClearCursor)
  return false
end

function ns.TakeFromTrade(slot)
  if not ClickTradeButton or not ns.CursorEmpty() then return false end
  pcall(ClickTradeButton, slot)
  pcall(ClearCursor)
  return ns.CursorEmpty()
end

function ns.UnitLevel(unit)
  if not UnitLevel then return nil end
  local ok, level = pcall(UnitLevel, unit)
  level = ok and ns.Number(level) or nil
  return level and level > 0 and level or nil
end

function ns.Zone()
  return ns.Text(GetRealZoneText())
end

function ns.SubZone()
  if not GetSubZoneText then return nil end
  return ns.Text(GetSubZoneText())
end

function ns.CityOf(unit)
  if not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetMapInfo then return nil end
  local ok, id = pcall(C_Map.GetBestMapForUnit, unit)
  id = ok and ns.Number(id) or nil
  local info = id and C_Map.GetMapInfo(id)
  while info and ns.Number(info.mapType) and info.mapType > CITY_MAP_TYPE
    and ns.Number(info.parentMapID) and info.parentMapID > 0 do
    id = info.parentMapID
    info = C_Map.GetMapInfo(id)
  end
  if not info then return nil end
  return id, ns.Text(info.name)
end

function ns.CanSee(unit)
  local ok, visible = pcall(UnitIsVisible, unit)
  return ok and not ns.IsSecret(visible) and visible == true
end

function ns.IsGone(unit)
  local ok, visible = pcall(UnitIsVisible, unit)
  return ok and not ns.IsSecret(visible) and visible == false
end

function ns.IsClose(unit)
  if not UnitInRange then return false end
  local ok, near = pcall(UnitInRange, unit)
  return ok and not ns.IsSecret(near) and near == true
end

function ns.IsOnline(unit)
  if not UnitIsConnected then return false end
  local ok, online = pcall(UnitIsConnected, unit)
  return ok and not ns.IsSecret(online) and online == true
end

function ns.Position(unit)
  if not UnitPosition then return nil end
  local ok, y, x, _, map = pcall(UnitPosition, unit)
  if not ok then return nil end
  y, x, map = ns.Number(y), ns.Number(x), ns.Number(map)
  if not (y and x and map) then return nil end
  return { x = x, y = y, map = map }
end

local function castName(info, unit)
  if not info then return nil end
  local ok, name = pcall(info, unit)
  return ok and ns.Text(name) or nil
end

function ns.IsCasting(unit)
  return castName(UnitCastingInfo, unit) ~= nil or castName(UnitChannelInfo, unit) ~= nil
end

function ns.GroupUnits()
  local units = {}
  if not IsInGroup() then return units end
  if IsInRaid() then
    for i = 1, MAX_RAID_MEMBERS or 40 do
      local unit = "raid" .. i
      if UnitExists(unit) then
        local own = UnitIsUnit(unit, "player")
        if ns.IsSecret(own) or not own then units[#units + 1] = unit end
      end
    end
  else
    for i = 1, MAX_PARTY_MEMBERS or 4 do
      local unit = "party" .. i
      if UnitExists(unit) then units[#units + 1] = unit end
    end
  end
  return units
end

function ns.IsLeader()
  return UnitIsGroupLeader("player") == true
end

function ns.CanMark()
  if not IsInRaid() then return true end
  return ns.IsLeader() or UnitIsGroupAssistant("player") == true
end

function ns.SendWhisper(text, to)
  return pcall(send, text, "WHISPER", nil, to)
end

function ns.SendChannel(text, channel)
  return pcall(send, text, "CHANNEL", nil, channel)
end

function ns.SendGuild(text)
  return pcall(send, text, "GUILD")
end

function ns.SendGroup(text)
  if not IsInGroup() then return false end
  return pcall(send, text, IsInRaid() and "RAID" or "PARTY")
end

function ns.Yell(text)
  return pcall(send, text, "YELL")
end

function ns.AddonVersion()
  local read = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  if not read then return "?" end
  local ok, value = pcall(read, ns.NAME, "Version")
  return ok and ns.Text(value) or "?"
end

function ns.AddonLoaded(name)
  local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if not loaded then return false end
  local ok, on = pcall(loaded, name)
  return ok and not ns.IsSecret(on) and on == true
end

function ns.IsDevBuild()
  return string.find(ns.AddonVersion(), "@", 1, true) ~= nil
end

local inviteUnit = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
local uninviteUnit = (C_PartyInfo and C_PartyInfo.UninviteUnit) or UninviteUnit
local convertToRaid = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
local convertToParty = (C_PartyInfo and C_PartyInfo.ConvertToParty) or ConvertToParty

function ns.Invite(name)
  pcall(inviteUnit, name)
end

function ns.Uninvite(name)
  pcall(uninviteUnit, name)
end

function ns.MakeParty()
  if convertToParty then pcall(convertToParty) end
end

function ns.MakeRaid()
  pcall(convertToRaid)
end

function ns.DeclineInvite()
  pcall(DeclineGroup)
  pcall(StaticPopup_Hide, "PARTY_INVITE")
end

function ns.RaidMark(unit)
  local mark = GetRaidTargetIndex(unit)
  if ns.IsSecret(mark) then return nil, false end
  return mark, true
end

function ns.SystemPattern(global)
  local text = _G[global]
  if type(text) ~= "string" or not string.find(text, "%s", 1, true) then return nil end
  text = string.gsub(text, "([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
  return "^" .. string.gsub(text, "%%s", "(.+)") .. "$"
end

function ns.AddonMessagesHeld()
  local held = C_ChatInfo and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted
  if type(held) ~= "function" then return false end
  local ok, on = pcall(held)
  return ok and not ns.IsSecret(on) and on == true
end

function ns.InChannel(id)
  local ok, number = pcall(GetChannelName, id)
  return not ok or ns.IsSecret(number) or (tonumber(number) or 0) > 0
end

function ns.TradeMoney()
  local okTarget, offered = pcall(GetTargetTradeMoney)
  local okPlayer, given = pcall(GetPlayerTradeMoney)
  return okTarget and ns.Number(offered) or nil, okPlayer and ns.Number(given) or nil
end

function ns.ChannelId(name)
  local ok, id = pcall(GetChannelName, name)
  id = ok and ns.Number(id) or nil
  return id and id > 0 and id or nil
end

function ns.HideChannel(name)
  for i = 1, NUM_CHAT_WINDOWS or 10 do
    local frame = _G["ChatFrame" .. i]
    if frame then pcall(ChatFrame_RemoveChannel, frame, name) end
  end
end

function ns.JoinHiddenChannel(name)
  local ok = pcall(JoinTemporaryChannel, name)
  if ok then ns.HideChannel(name) end
  return ok
end

function ns.InGuild()
  return IsInGuild() == true
end

function ns.Faction()
  if not UnitFactionGroup then return nil end
  local ok, faction = pcall(UnitFactionGroup, "player")
  return ok and ns.Text(faction) or nil
end

function ns.AddChatFilter(event, filter)
  pcall(ChatFrame_AddMessageEventFilter, event, filter)
end

function ns.IsResting()
  if not IsResting then return true end
  local ok, resting = pcall(IsResting)
  return ok and not ns.IsSecret(resting) and resting == true
end
