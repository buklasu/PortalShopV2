local _, ns = ...

local L = ns.L
local FriendSupply = ns.addon:NewModule("FriendSupply", "AceEvent-3.0", "AceTimer-3.0")
ns.FriendSupply = FriendSupply

-- Friends (and your guild, while it is free) who open a trade with you get
-- food and water by their class, for nothing, even with the shop closed.
-- What they asked for themselves wins over these amounts. You click Accept.

local BY_CLASS = {
  WARRIOR = { food = 1 }, ROGUE = { food = 1 }, DEATHKNIGHT = { food = 1 }, MONK = { food = 1 },
  DEMONHUNTER = { food = 1 },
  HUNTER = { water = 1, food = 1 }, PALADIN = { water = 1, food = 1 }, SHAMAN = { water = 1, food = 1 },
  DRUID = { water = 1, food = 1 }, EVOKER = { water = 1, food = 1 },
  PRIEST = { water = 1, food = 1 }, WARLOCK = { water = 1, food = 1 },
}
local CLEAN_AFTER = 3

local made = {}

local function on()
  return ns.db and ns.db.profile.friendSupply == true
end

local function eligible(key)
  if ns.Free.IsFriend(key) then return true end
  return ns.db.profile.freeGuild == true and ns.Free.InGuild(key)
end

function FriendSupply.Covers(key)
  return on() and key ~= nil and eligible(key)
end

function FriendSupply:TRADE_SHOW()
  if not on() then return end
  local name = ns.UnitFullName("NPC")
  if not name and TradeFrameRecipientNameText then name = ns.Text(TradeFrameRecipientNameText:GetText()) end
  if not name then return end
  local key = ns.Key(name)
  if ns.Tavern.Owns(key) or not eligible(key) or ns.Supplies:Find(key) or ns.Customers:Find(key) then return end
  local _, class = UnitClass("NPC")
  local plan = BY_CLASS[class or ""]
  if not plan then return end
  local order = ns.Supplies:Add(name, "whisper", class, { water = plan.water, food = plan.food })
  if not order then return end
  order.friendAuto, order.class = true, class
  made[key] = order
  ns.Log.Add("trade", name, "", string.format(L["friend: %s"], class))
  ns.Changed()
end

function FriendSupply:TRADE_CLOSED()
  self:ScheduleTimer(function()
    for key, order in pairs(made) do
      if ns.Supplies:Find(key) == order then ns.Supplies:Drop(order) end
      made[key] = nil
    end
    ns.Changed()
  end, CLEAN_AFTER)
end

function FriendSupply:OnEnable()
  self:RegisterEvent("TRADE_SHOW")
  self:RegisterEvent("TRADE_CLOSED")
  self:RegisterEvent("TRADE_REQUEST_CANCEL", "TRADE_CLOSED")
end
