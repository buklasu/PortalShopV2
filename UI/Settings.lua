local _, ns = ...

local L = ns.L
local UI = ns.UI

local Settings = {}
UI.Settings = Settings

Settings.MARK_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
Settings.RUNE_WARN_MAX = 100
Settings.RUNE_WARN_SOFT_MAX = 20
Settings.REPLY_DELAY_MAX = 10
Settings.AD_EVERY_MAX = 3600
Settings.AD_EVERY_SOFT_MAX = 600

local function profile()
  return ns.db.profile
end

function Settings.Changed()
  ns.addon:SendMessage(ns.SETTINGS_CHANGED)
  ns.Changed()
end

function Settings.IsOn(entry)
  if entry.get then return entry.get() end
  return profile()[entry.key] == true
end

function Settings.Turn(entry, on)
  if entry.set then entry.set(on) else profile()[entry.key] = on end
  Settings.Changed()
end

function Settings.SetPrice(text)
  local copper = ns.Money.Parse(text)
  if not copper or copper <= 0 then return false end
  profile().price = copper
  return true
end

function Settings.SetSupplyPrice(text)
  local copper = ns.Money.Parse(text)
  if not copper or copper <= 0 then return false end
  profile().supplyPrice = copper
  return true
end

function Settings.SetPickupPrice(text)
  local copper = ns.Money.Parse(text)
  if not copper or copper <= 0 then return false end
  profile().pickupPrice = copper
  return true
end

-- What is printed on the gamepad, for typing the key by hand.
local PAD_KEYS = { R1 = "PADRSHOULDER", L1 = "PADLSHOULDER", R2 = "PADRTRIGGER", L2 = "PADLTRIGGER",
  R3 = "PADRSTICK", L3 = "PADLSTICK", L4 = "PADPADDLE1", R4 = "PADPADDLE2", L5 = "PADPADDLE3", R5 = "PADPADDLE4" }

function Settings.SetKey(text)
  text = string.upper(string.gsub(text or "", "%s+", ""))
  text = PAD_KEYS[text] or text
  profile().castKey = text == "NONE" and "" or text
  ns.CastButton:ApplyKey()
end

function Settings.SetRuneWarn(value)
  local amount = tonumber(value)
  if not amount or amount < 0 then return end
  profile().runeWarn = math.min(Settings.RUNE_WARN_MAX, math.floor(amount))
end

function Settings.SetReplyDelay(value)
  local seconds = tonumber(value)
  if not seconds or seconds < 0 then return end
  profile().replyDelay = math.min(Settings.REPLY_DELAY_MAX, math.floor(seconds))
end

function Settings.SetAdEvery(value)
  local seconds = tonumber(value)
  if not seconds then return end
  profile().adEvery = math.max(ns.Ads.GAP_MIN, math.min(Settings.AD_EVERY_MAX, math.floor(seconds)))
end

function Settings.SetAdText(text)
  profile().adText = ns.Templates.IsBlank(text) and "" or text
end

function Settings.SetIgnoreWords(text)
  profile().ignoreWords = ns.Templates.IsBlank(text) and "" or text
end

function Settings.SetMark(index)
  profile().markIcon = (index - 1) % #Settings.MARK_NAMES + 1
end

function Settings.MarkName(index)
  return L[Settings.MARK_NAMES[index or profile().markIcon]]
end

function Settings.ChannelSummary()
  local names = {}
  for _, channel in ipairs(ns.Ads:Channels()) do
    if channel.on then names[#names + 1] = ns.Templates.ChannelBase(channel.name) end
  end
  return #names > 0 and table.concat(names, ", ") or L["None"]
end

function Settings.WatchSummary()
  local names, all = {}, true
  for _, entry in ipairs(ns.Inbox:Sources()) do
    if entry.on then names[#names + 1] = ns.Templates.ChannelBase(entry.name) else all = false end
  end
  if all then return L["Everywhere"] end
  return #names > 0 and table.concat(names, ", ") or L["None"]
end

function Settings.AdPreview()
  return UI.Colored(L["[Trade]"], UI.C.tradeTag) .. " " .. ns.Ads:Text()
end

function Settings.SetMessage(key, text)
  ns.Messages:SetText(key, text)
end

function Settings.ResetMessage(key)
  ns.Messages:SetText(key, "")
  Settings.Changed()
end

function Settings.TurnMessage(key, on)
  ns.Messages:Turn(key, on)
  Settings.Changed()
end

function Settings.MessageState(key)
  if not ns.Messages:IsOn(key) then return L["Off"], UI.C.faint end
  if ns.Messages:IsCustom(key) then return L["Edited"], UI.C.accent end
  return "", UI.C.dim
end

function Settings.MessageFills(key)
  local names = ns.Messages:Fills(key)
  if #names == 0 then return L["Nothing is filled in."] end
  return string.format(L["Filled in: %s"], table.concat(names, " "))
end

function Settings.MessagePreview(key)
  return table.concat(ns.Messages:Preview(key), "\n\n")
end

function Settings.ResetEarnings()
  ns.Database.ResetStats()
  ns.Print(L["Earnings cleared."])
  Settings.Changed()
end

function Settings.ResetSettings()
  ns.Database.ResetSettings()
  ns.CastButton:ApplyKey()
  ns.Sync:Apply()
  if not profile().supplies then ns.Supplies:Clear() end
  if ns.Session:IsOpen() and not ns.Session:CanOpen() then ns.Session:SetOpen(false) end
  ns.Print(L["Settings are back to the start. Earnings and the block list are kept."])
  Settings.Changed()
  ns.Setup:Show()
end

function Settings.ClearBlocked()
  ns.Database.ClearBlocked()
  ns.Reports.ForgetAll()
  ns.Print(L["Block list cleared."])
  Settings.Changed()
end

Settings.CUSTOMERS = {
  { key = "autoInvite", text = L["Answer whispers and invite"] },
  {
    key = "quiet", text = L["Only invite, send no whispers"],
    hint = L["Every whisper stays off, the price and short payments too. Your texts on the Whispers page are kept."],
  },
  {
    key = "tipsOnly", text = L["Tips only, no prices"],
    hint = L["Portals, pickups, food and water are free. What they trade counts as a tip, nobody is blocked for it."],
  },
  {
    key = "holdWhileOpen", text = L["Pause while a portal is open"],
    hint = L["No invites, ads or offers until it closes."],
  },
  { key = "readChannels", text = L["Watch chat for requests"] },
  {
    key = "autoOffer", text = L["Whisper an offer to people asking in chat"],
    hint = L["One whisper per player every 30 minutes. They get the invite once they answer."],
  },
  {
    key = "inviteChat", text = L["Invite people who ask in chat right away"],
    hint = L["Clear asks from every channel. Unsure ones get the offer, or the invite if they are near you."],
  },
  { key = "declineInvites", text = L["Decline group invites and invite them instead"] },
}

Settings.GUILD = {
  {
    key = "freeGuild", text = L["Free for my guild"],
    hint = L["Guild members get portals, food and water for nothing. Switch it on only when you want."],
  },
  {
    key = "guildPolish", text = L["Guild gets Polish whispers"],
    hint = L["While the guild is free: Polish, easy-going, no prices. Edit them under Whispers > Guild (Polish)."],
  },
  {
    key = "guildAd", text = L["Tell the guild where I am"],
    hint = L["Every 4th ad, a short note in guild chat: where you stand and that it is free for them. Only while your guild is free. Edit it under Whispers > Guild (Polish)."],
  },
  {
    key = "guildWatch", text = L["Answer requests in guild chat"],
    hint = L["Someone in guild chat asks for a portal, water or food: they get a Polish whisper and an invite, like a whisper to you. Only while your guild is free."],
  },
  {
    key = "freeFriends", text = L["Free for my friends"],
    hint = L["Players on your friends list get everything for nothing. Their whispers say free instead of a price."],
  },
}

Settings.GROUP = {
  {
    key = "autoRaid", text = L["Turn the group into a raid when it is full"],
    hint = L["And back into a party when five or fewer are left."],
  },
  { key = "markSelf", text = L["Mark yourself once you have a group"] },
  { key = "autoKick", text = L["Remove done customers on your next key press"] },
  {
    key = "pickUp", text = L["Pick up people from other cities"],
    hint = L["They pay the pickup price. Your key takes you there by Scroll of Liminal Passage, or by Teleport."],
  },
  {
    key = "warnTwoPortals", text = L["Warn the group about two portals"],
    hint = L["Two of your portals open at once: one line in party or raid chat with both names. Edit it under Whispers > Problems."],
  },
  { key = "paidSound", text = L["Coin sound when someone has paid in full"] },
}

Settings.RUNES = {
  {
    key = "runesFree", text = L["My portals cost no rune"],
    hint = L["Legacy points or a talent: no rune warnings, no out of runes whisper. Turns on by itself."],
  },
}

Settings.WINDOW = {
  {
    key = "classicLook", text = L["Classic look"],
    hint = L["Grey stone, a bronze frame with rivets and red buttons, like the game's own windows. Off: the plain dark look. Turning it on or off reloads the game's interface."],
    set = function(on)
      profile().classicLook = on
      ReloadUI()
    end,
  },
  {
    key = "gateMotion", text = L["Moving pictures in the wheel"],
    hint = L["The blades, the water, the swirl of a portal and the coin. Off: the same pictures stand still."],
    set = function(on)
      profile().gateMotion = on
      ns.Gate.Still()
      ns.Changed()
    end,
  },
  {
    key = "tooltips", text = L["Descriptions when you point at something"],
    hint = L["What a button does, next to the mouse or the pad's cursor. Here in the options they always show."],
  },
  {
    key = "teleports", text = L["My teleports by the wheel"],
    hint = L["Small round buttons for the cities you can teleport to yourself."],
    set = function(on)
      profile().teleports = on
      ns.Teleports.Refresh()
      ns.Changed()
    end,
  },
  { key = "receipt", text = L["Show a receipt when you close the shop"] },
  { key = "floaters", text = L["Float sales and regulars over the window"] },
  {
    key = "minimapButton", text = L["Show the minimap button"],
    get = function() return not profile().minimap.hide end,
    set = function(on) profile().minimap.hide = not on end,
  },
}

-- Your conversations with customers: on the Chat page.
Settings.TALK = {
  {
    key = "talkHideChat", text = L["Keep customer whispers out of the chat"],
    hint = L["They are in the Conversations panel instead. Whispers from anyone else stay in the chat."],
  },
  {
    key = "talkAutoOpen", text = L["Open Conversations on a new message"],
    hint = L["Off: the arrow at the side of the window lights up instead."],
  },
}

Settings.MANA = {
  {
    key = "manaWheel", text = L["Mana on the wheel"],
    hint = L["Not enough for the next portal or stack: your key becomes Evocation, or a drink of your best water. Also makes the water you keep for yourself."],
  },
  {
    key = "manaBar", text = L["Show my mana in the window"],
    hint = L["Number and percent, with a line for a portal and one for a stack."],
  },
}

Settings.DECK = {
  {
    key = "steamDeck", text = L["Steam Deck Mode"],
    hint = L["A trade opens: the cursor goes to Trade. Press A twice and the pointer comes up for Accept, A once more and you are done. Works in every trade, with the shop open or closed. Your portal key casts, as always. Every press is yours."],
  },
  {
    key = "acceptUnder", text = L["Accept under the cursor"],
    hint = L["While the game asks you to Accept a trade, the whole interface moves a little to the right, so the third A lands on Accept without the trackpad. Turn it off if it does not work for you."],
  },
  {
    key = "acceptStill", text = L["Keep the picture still"],
    hint = L["For Accept the interface has to move over for a moment. This way only its right side does, and other addons' windows are held in place. Turn it off if a window ends up in the wrong place after a trade: then the whole picture moves."],
  },
  {
    key = "deckView", text = L["Deck view"],
    hint = L["For the Steam Deck, with big letters: five customers down the right side and what the current one writes at the bottom. It follows the customer who is on now, until you click another. Turning it on or off reloads the game's interface."],
    set = function(on)
      profile().deckView = on
      ReloadUI()
    end,
  },
  {
    key = "onTop", text = L["Always on top"],
    hint = L["With Steam Deck Mode or the small window: Taxi Portal is above your action bars, chat and other addons, with a solid background. The trade and Accept windows stay above it. Turning it on or off reloads the game's interface."],
    set = function(on)
      profile().onTop = on
      ReloadUI()
    end,
  },
  {
    key = "cursorRests", text = L["The pad's cursor goes away by itself"],
    hint = L["Four seconds without the D-pad and it leaves the window, so A cannot press anything there by accident. The D-pad brings it back."],
    set = function(on)
      profile().cursorRests = on
      ns.PadCursor.Wake()
    end,
  },
  {
    key = "peekKey", text = L["R2 hides the window"],
    hint = L["While the shop is open: R2 hides the window, R2 again brings it back. The shop keeps working. In a fight and with the shop closed R2 is your own button."],
    set = function(on)
      profile().peekKey = on
      ns.MainWindow:ApplyPeek()
    end,
  },
}

Settings.NETWORK = {
  {
    key = "network", text = L["Share blocks with other PortalShop mages"],
    hint = L["Strongly recommended. Off: their reports don't count for you, and yours aren't passed on."],
    set = function(on)
      profile().network = on
      ns.Sync:NetworkChanged()
    end,
  },
}

local function sellSwitch(key)
  return function(on)
    profile()[key] = on
    if ns.Supplies:On() then return end
    ns.Supplies:Clear()
    if ns.Session:IsOpen() and not ns.Session:CanOpen() then ns.Session:SetOpen(false) end
  end
end

Settings.SUPPLIES = {
  {
    key = "supplies", text = L["Sell food and water"],
    hint = L["Whispers and chat asking for conjured food or water become orders."],
    set = sellSwitch("supplies"),
  },
  {
    key = "sellWater", text = L["Water"],
    hint = L["Off: nobody gets water from you, and your ads leave it out."], set = sellSwitch("sellWater"),
  },
  {
    key = "sellFood", text = L["Food"],
    hint = L["Off: nobody gets food from you, and your ads leave it out."], set = sellSwitch("sellFood"),
  },
  {
    key = "inviteSupply", text = L["Invite food and water buyers"],
    hint = L["They join your group so they can find you and no other mage takes them. Removed after they pay, if auto kick is on."],
  },
  {
    key = "walkUp", text = L["Answer walk-up trades"],
    hint = L["Someone trades you without asking first: they are told what their gold buys and asked for water, food or a mix."],
  },
  {
    key = "supplyFill", text = L["Put orders into the trade"],
    hint = L["Your best rank goes in when they trade you, or the level they named. You still click Accept."],
  },
  { key = "adSupplies", text = L["Mention food and water in your ads"] },
  {
    key = "friendSupply", text = L["Friends: auto food & water (even when closed)"],
    hint = L["A friend opens a trade: food and water for their class go in, for free, even with the shop closed. Your guild too while it is free. What they asked for wins. You click Accept."],
  },
}

Settings.MESSAGES = {
  {
    title = L["First reply"],
    { key = "quote", text = L["Price"], hint = L["They asked for a city you have. The invite goes out with it."] },
    { key = "ask", text = L["Price and where to"], hint = L["They want a portal but named no city."] },
    {
      key = "quoteHeld", text = L["Price, portal open"],
      hint = L["Instead of the price while a portal is open and invites wait."],
    },
    {
      key = "askHeld", text = L["Where to, portal open"],
      hint = L["Instead of price and where to while a portal is open and invites wait."],
    },
    { key = "mine", text = L["They invited you"], hint = L["You decline their group invite and invite them instead."] },
    {
      key = "mineAsk", text = L["They invited you, ask first"],
      hint = L["You decline their group invite and ask if they want a portal. The invite goes out once they answer."],
    },
    {
      key = "groupDeal", text = L["A group asks"],
      hint = L["They say how many they are: the price for all, and the deal if one pays for everyone."],
    },
    {
      key = "mineHeld", text = L["They invited you, portal open"],
      hint = L["Instead of the one above while a portal is open and invites wait."],
    },
  },
  {
    title = L["City"],
    { key = "which", text = L["Which city"], hint = L["They named more than one city you have."] },
    { key = "confirm", text = L["City named"], hint = L["They named the city after your first reply."] },
    { key = "confirmPaid", text = L["City named, paid"], hint = L["They named the city after paying."] },
    { key = "unknown", text = L["City you can't open"], hint = L["They asked for a city you have no portal to."] },
    {
      key = "elsewhere", text = L["Leaving from elsewhere"],
      hint = L["They want a portal from a city you are not in."],
    },
    { key = "askPaid", text = L["Paid, no city yet"], hint = L["They paid before naming a city."] },
  },
  {
    title = L["Payment"],
    { key = "short", text = L["Not enough"], hint = L["They traded less than the price."] },
    {
      key = "dealOnce", text = L["You accepted less"],
      hint = L["Sent once you accept a trade below the price: fine this time, the full price next time."],
    },
    {
      key = "notFree", text = L["Wants a free portal"],
      hint = L["They asked for a free portal. They are only told the price and are not invited."],
    },
    {
      key = "notFreeSupply", text = L["Wants free food or water"],
      hint = L["They asked for free food or water. They are only told the price and are not invited."],
    },
    {
      key = "waterPortal", text = L["Took the portal after food or water"],
      hint = L["They bought food or water and took a portal too. Not blocked the first time, told it is separate."],
    },
    {
      key = "together", text = L["Portal and food or water together"],
      hint = L["They want both. One sum for everything, told again when the order changes."],
    },
    {
      key = "shortTogether", text = L["Not enough for both, during the trade"],
      hint = L["They put in less than the portal and the food or water cost together."],
    },
    {
      key = "shortTrade", text = L["Not enough, during the trade"],
      hint = L["They put in less than the price while the trade is still open, so you can settle it before you accept."],
    },
    { key = "thanks", text = L["Thanks"], hint = L["They paid in full. The portal comes next."] },
    {
      key = "thanksTip", text = L["Thanks, with a tip"],
      hint = L["They paid more than the price and their city is set. Instead of the one above."],
    },
    { key = "tipNote", text = L["Tip thanks"], hint = L["A tip that comes later, or while their portal is open. Only once the city is set."] },
    { key = "payFirst", text = L["Pay first"], hint = L["Other mages reported them. They pay before the invite."] },
    { key = "thanksOpen", text = L["Thanks, portal open"], hint = L["They paid while their portal is already open."] },
    { key = "open", text = L["Portal open"], hint = L["You opened the portal they paid for."] },
    { key = "tipThanks", text = L["Thanks for a tip"], hint = L["Tips only is on and they traded you some gold."] },
  },
  {
    title = L["Chat offers"],
    { key = "offer", text = L["Offer"], hint = L["Someone asked in chat for a city you have."] },
    { key = "offerAny", text = L["Offer, no city"], hint = L["Someone asked in chat without naming a city."] },
  },
  {
    title = L["Problems"],
    {
      key = "busy", text = L["In a group"],
      hint = L["Your invite failed because they are in a group. They are invited again on their own."],
    },
    {
      key = "busyAsk", text = L["In a group, one invite"],
      hint = L["Your invite failed because they are in a group, and Keep inviting is off."],
    },
    { key = "whereSpot", text = L["Where are you"], hint = L["They ask where you stand. The place is set per city under Shop."] },
    { key = "stillLooking", text = L["Left, still looking"], hint = L["They left without paying and still ask for a portal in chat. Once."] },
    { key = "ownParty", text = L["They have their own group"], hint = L["For food and water: no group needed, they come to you."] },
    { key = "ownPartyPortal", text = L["Own group, wants a portal"], hint = L["They have to leave their group first."] },
    { key = "ownPartyCity", text = L["Own group, city known"], hint = L["They have to leave their group first."] },
    { key = "noLeader", text = L["Wants the leader"], hint = L["You never give it: they invite from the group or the friend whispers you."] },
    { key = "withWho", text = L["Are you with..."], hint = L["Someone in your group paid for more people and a new one turns up."] },
    { key = "payAll", text = L["One pays for all"], hint = L["They say they pay for their friends too."] },
    { key = "paidPlaces", text = L["Paid for more people"], hint = L["They paid for their friends, who are not here yet."] },
    { key = "friendPaid", text = L["A friend paid for them"], hint = L["They came with someone who paid for both."] },
    { key = "mapPin", text = L["Map pin"], hint = L["A link to your spot on the map, after where you stand. Once per person."] },
    { key = "portalAgain", text = L["Portal closed too early"], hint = L["They paid, the portal closed and they are still here."] },
    { key = "paidRight", text = L["They say they paid, and they did"], hint = L["They get the portal they paid for."] },
    { key = "whereCity", text = L["Where are you, no place set"], hint = L["The same in a city you have written no place for."] },
    { key = "noGems", text = L["Asks for mana gems"], hint = L["They cannot be traded. Not taken for water any more."] },
    { key = "addonSorry", text = L["Complains about the addon"], hint = L["They write things like fix your addon or bot. Said once, then the shop leaves them alone until they ask for something."] },
    { key = "samePrice", text = L["Asks for a lower price"], hint = L["They haggle before paying. Said once a minute at most."] },
    { key = "waitPortal", text = L["Paid, another portal is open"], hint = L["They paid while a portal to another city is open: wait for yours. Instead of Thanks."] },
    { key = "dealNo", text = L["You cancelled on less"], hint = L["They put in too little and you pressed Cancel."] },
    { key = "noGoldYet", text = L["No gold in the trade"], hint = L["The trade is open for a few seconds and they put nothing in."] },
    { key = "openTwo", text = L["Portal open, another one too"], hint = L["Theirs is open and so is one to another city. Instead of Portal open and Thanks, portal open."] },
    { key = "twoPortals", text = L["Two portals, group chat"], hint = L["Said once in party or raid chat when the second portal opens. The switch is under Shop."] },
    { key = "wrongPortal", text = L["Clicked the wrong portal"], hint = L["They write after ending up in another city than they paid for. Said once."] },
    { key = "wrongPortalMaybe", text = L["Says it was the wrong portal"], hint = L["The same when it could not be seen where they went."] },
    { key = "noRunes", text = L["Out of runes"], hint = L["You have no Rune of Portals left."] },
    { key = "wrongCity", text = L["Wrong city"], hint = L["They joined from another zone and are removed."] },
    {
      key = "comeHere", text = L["Come to me"],
      hint = L["You are outside a city and they joined from elsewhere in your zone. They stay in the group."],
    },
  },
  {
    title = L["Blocked players"],
    {
      key = "caught", text = L["Caught by you"],
      hint = L["Someone you caught taking a portal unpaid whispers or invites you. Once a day."],
    },
    {
      key = "reported", text = L["Blocked by the network"],
      hint = L["Someone a trusted mage caught whispers or invites you. Once a day."],
    },
    {
      key = "blocked", text = L["You block them"],
      hint = L["Sent once, right before someone is blocked: by you, or by the addon for taking a portal unpaid."],
    },
    {
      key = "cleared", text = L["Paid what they owed"],
      hint = L["Someone you caught trades you the price. Their block and your report are lifted."],
    },
  },
  {
    title = L["Pickups"],
    {
      key = "pickup", text = L["Pickup"],
      hint = L["They joined from another zone and Pick up people from other cities is on."],
    },
    {
      key = "pickupOffer", text = L["Offer"],
      hint = L["Someone elsewhere asked in chat for a city you have. Needs a scroll, or a Teleport to their city."],
    },
    {
      key = "pickupOfferAny", text = L["Offer, no city"],
      hint = L["Someone in another town asked in chat without naming a city."],
    },
    { key = "pickupQuote", text = L["Price"], hint = L["Someone in another town whispered you for a city you have."] },
    {
      key = "pickupAsk", text = L["Price and where to"],
      hint = L["Someone in another town wants a portal but named no city."],
    },
    {
      key = "pickupHome", text = L["Price, to your city"],
      hint = L["They want a portal to the city you are in, so you go and get them."],
    },
    {
      key = "pickupHomeOffer", text = L["Offer, to your city"],
      hint = L["Someone asked in chat for a portal to the city you are in."],
    },
    { key = "pickupComing", text = L["On my way"], hint = L["You started the scroll or the Teleport to them."] },
    {
      key = "away", text = L["Price, on a pickup"],
      hint = L["Instead of the price while you are on a pickup and invites wait."],
    },
    {
      key = "awayAsk", text = L["Where to, on a pickup"],
      hint = L["Instead of price and where to while you are on a pickup and invites wait."],
    },
    {
      key = "pickupRest", text = L["Go into the inn"],
      hint = L["The scroll failed because they are not resting yet."],
    },
  },
  {
    title = L["Food & water"],
    {
      key = "supplyQuote", text = L["Food and water price"],
      hint = L["They asked only for food or water. Nobody is invited, they just trade you."],
    },
    {
      key = "supplyAdded", text = L["Food and water added"],
      hint = L["They asked for a portal and food or water. Both go into one trade."],
    },
    { key = "supplyOffer", text = L["Food and water offer"], hint = L["Someone asked in chat for food or water."] },
    {
      key = "supplyAsk", text = L["Food and water: how many?"],
      hint = L["They asked for food or water without saying how much. Sent instead of the price or the offer."],
    },
    { key = "supplyThanks", text = L["Food and water thanks"], hint = L["They paid for their food or water."] },
  },
}

local TALK_MESSAGES = {
  title = L["Food & water talk"],
  { key = "helloWater", text = L["Hello, water"], hint = L["Starts the talk with someone who wants water."] },
  { key = "helloFood", text = L["Hello, food"], hint = L["Starts the talk with someone who wants food."] },
  { key = "helloBoth", text = L["Hello, both or not said"], hint = L["Starts the talk when it is both, or not clear yet."] },
  { key = "askWhat", text = L["Ask: what and how much"], hint = L["They did not say water or food."] },
  { key = "askOne", text = L["Ask: how many"], hint = L["They named one kind but no number."] },
  { key = "askOneOther", text = L["Ask: how many, and the other kind?"], hint = L["First answer: how many, and would they like the other kind too."] },
  { key = "askBoth", text = L["Ask: how many of each"], hint = L["They want both, no numbers yet."] },
  { key = "askSplit", text = L["Ask: split a number"], hint = L["They gave one number for both kinds."] },
  { key = "askKindTotal", text = L["Ask: a number, but of what"], hint = L["They gave a number and no kind."] },
  { key = "askMore", text = L["Ask: how many more"], hint = L["They said more, of the kind they have."] },
  { key = "askMoreAny", text = L["Ask: how many more, of what"], hint = L["They said more and it is not clear of what."] },
  { key = "orderSure", text = L["Order confirmed"], hint = L["Everything is known: what, how many, the total."] },
  { key = "orderOffer", text = L["Order offered"], hint = L["Found in public chat with a clear order."] },
  { key = "quickWhere", text = L["Panel: Where to?"], hint = L["The WHERE TO? button in Conversations."] },
  { key = "quickPrice", text = L["Panel: Price"], hint = L["The PRICE button in Conversations, for someone with no deal yet."] },
}

local TRADE_MESSAGES = {
  title = L["Trade talk"],
  { key = "wuAuto", text = L["Gold in trade: put in at once"], hint = L["They gave gold and no number: it becomes water (or what they asked for) right away."] },
  { key = "wuMany", text = L["Gold in trade: stacks"], hint = L["Someone put gold in the trade without asking: what it buys."] },
  { key = "wuOne", text = L["Gold in trade: one stack"], hint = L["Their gold buys one stack."] },
  { key = "wuExtra", text = L["Gold in trade: stacks and pieces"], hint = L["Their gold buys whole stacks and part of one."] },
  { key = "wuShort", text = L["Gold in trade: not a stack"], hint = L["Their gold is less than one stack."] },
  { key = "wuTip", text = L["Gold in trade: the rest is a tip"], hint = L["Added when more than six stacks are paid."] },
  { key = "wuFree", text = L["Gold in trade: free"], hint = L["The same, while it is free for them."] },
  { key = "wuAsk", text = L["Trade, nothing said"], hint = L["They opened a trade and said nothing for a few seconds."] },
  { key = "gotStacks", text = L["A number, which kind?"], hint = L["They gave a number in the trade."] },
  { key = "wuReady", text = L["In the trade, accept"], hint = L["Their order is going in and the gold is enough."] },
  { key = "wuAddMore", text = L["In the trade, add gold"], hint = L["Their order is going in, the gold is short."] },
  { key = "orderShort", text = L["Gold short for the order"], hint = L["They changed the gold and it is now too little."] },
  { key = "tradeMore", text = L["Gold for more stacks"], hint = L["They added gold that buys more stacks."] },
  { key = "conjureWait", text = L["Conjuring, one moment"], hint = L["Added when it is not in your bags yet."] },
  { key = "noThanksTip", text = L["No more, thanks for the tip"], hint = L["They said no to more and left the gold."] },
}

Settings.MESSAGES[#Settings.MESSAGES + 1] = TALK_MESSAGES
Settings.MESSAGES[#Settings.MESSAGES + 1] = TRADE_MESSAGES

-- Polish copies, one per whisper that has one.
local names = {}
for _, group in ipairs(Settings.MESSAGES) do
  for _, entry in ipairs(group) do names[entry.key] = entry.text end
end
names.guildAd = names.guildAd or L["Guild chat ad"]
local polish = { title = L["Guild (Polish)"] }
local keys = {}
for key in pairs(ns.Polish.WHISPERS) do keys[#keys + 1] = key end
table.sort(keys, function(a, b) return (names[a] or a) < (names[b] or b) end)
for _, key in ipairs(keys) do
  polish[#polish + 1] = { key = "pl_" .. key, text = (names[key] or key) .. " (PL)",
    hint = L["Sent instead of the English one to your guild while it is free."] }
end
Settings.MESSAGES[#Settings.MESSAGES + 1] = polish

Settings.ADS = {
  { key = "adYell", text = L["Yell it too"], hint = L["One yell with every third ad, starting with the first. Everyone around you hears it, so yell spam gets reported fast."] },
  { key = "autoAd", text = L["Repeat the ad on your next key press"] },
  {
    key = "adPickup", text = L["Mention pickups in your ads"],
    hint = L["Only while Pick up people from other cities is on and you have a scroll, or a Teleport and its rune."],
  },
}
