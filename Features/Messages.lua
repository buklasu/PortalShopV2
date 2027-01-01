local _, ns = ...

local L = ns.L
local Messages = ns.addon:NewModule("Messages", "AceTimer-3.0")
ns.Messages = Messages

local DEFAULT_WINDOW = 15
local WHISPER_GAP = 1.2

local WHISPERS = {
  quote = {
    L["Sure! {city} is {price}. Inviting you - trade me and I open it."],
    L["{city} for {price}, invite is on the way. Trade me and it opens."],
  },
  ask = {
    L["Sure! Portals are {price}. Inviting you - where to? {cities}"],
    L["Portals are {price}, invite is on the way. Where to? {cities}"],
  },
  quoteHeld = { L["{city} is {price}. A portal is open right now, I'll invite you once it closes."] },
  askHeld = { L["Portals are {price}. A portal is open right now, I'll invite you once it closes. Where to? {cities}"] },
  mineHeld = {
    L["I'll invite you instead, so I can port everyone. A portal is open right now, you're next once it closes. It's {price}."],
  },
  askPaid = { L["Got your {paid}, thanks! Where to? {cities}"] },
  unknown = { L["Sorry, I can't do that one. I have: {cities}"] },
  offer = { L["Hi! I can open a portal from {where} to {city} for {price}. Whisper me 'inv' and I'll invite you."] },
  offerAny = { L["Hi! Mage in {where} - portals to {cities} for {price}. Whisper me the city and I'll invite you."] },
  which = { L["Which one - {options}?"] },
  confirm = { L["{city} it is! Trade me {price} and I open it."] },
  confirmPaid = { L["{city} it is."] },
  mine = { L["I'll invite you instead, so I can port everyone. It's {price}."] },
  mineAsk = {
    L["Hi! I sell portals, {price} per person. Want one? Where to? {cities}. If you're a group, each of you joins me and pays {price}."],
  },
  groupDeal = {
    L["{party} of you: {price} each, {partyTotal} in all. One of you can pay for everyone. Each of you has to join my group."],
  },
  elsewhere = { L["I'm in {where} and can only port from here: {cities}"] },
  short = { L["Got {paid}, the portal is {price} - {missing} more please."] },
  shortTrade = { L["You put in {paid}, the portal is {price}. Add {missing} more please."] },
  thanksTip = { L["Got it, and thanks for the {tip} tip! {city} is next."] },
  tipNote = { L["Thanks for the {tip} tip!"] },
  busy = { L["You're in a group. Leave it and I'll invite you again."] },
  busyAsk = { L["You're in another group. Leave it and I'll invite you."] },
  thanks = {
    L["Thanks! Your portal to {city} opens in a moment."],
    L["Thanks! {city} is coming right up."],
  },
  thanksOpen = { L["Thanks! {city} is open, just click it."] },
  tipThanks = { L["Thanks a lot for the tip!"] },
  open = {
    L["Portal to {city} is open. Safe travels!"],
    L["{city} is open - have a good trip!"],
  },
  noRunes = { L["Sorry, I'm out of runes right now."] },
  payFirst = { L["It's {price}. Please trade me first, then I'll invite you."] },
  wrongCity = { L["You're in {zone} and I'm in {where}, so I can't port you from here. Please leave the group."] },
  comeHere = { L["I'm in {where}. Come over to me there and I'll port you."] },
  pickup = {
    L["You're in {zone}, so I'll come to you. Go into the inn and stay there. With the pickup it's {price}, trade me once I'm there."],
  },
  pickupOffer = {
    L["Hi! I can pick you up in {zone} and port you to {city} for {price}. Whisper me 'inv', then wait in the inn."],
  },
  pickupOfferAny = {
    L["Hi! I can pick you up in {zone} and port you to {cities} for {price}. Whisper me the city, then wait in the inn."],
  },
  pickupQuote = {
    L["Sure! I'll pick you up in {zone}: {city} for {price}. Inviting you - wait in the inn and trade me once I'm there."],
  },
  pickupAsk = {
    L["Sure! I'll pick you up in {zone}, it's {price}. Inviting you - where to? {cities} Wait in the inn."],
  },
  pickupHome = { L["Sure! I'm in {where} myself, so I'll come and get you. With the pickup it's {price}. Inviting you."] },
  pickupHomeOffer = {
    L["Hi! I'm in {where} myself and can come and get you. With the pickup it's {price}. Whisper me 'inv' and I'll invite you."],
  },
  pickupComing = { L["On my way to you now. Stay in the inn!"] },
  away = { L["I'm picking someone up right now. {city} is {price}, I'll invite you once I'm back in {home}."] },
  awayAsk = {
    L["I'm picking someone up right now. Portals are {price}, I'll invite you once I'm back in {home}. Where to? {cities}"],
  },
  pickupRest = {
    L["I can't reach you yet, the scroll needs you resting. Go into the inn in {zone} and tell me when you're in."],
  },
  supplyQuote = {
    L["Sure! {goods} is {supplyTotal}. Trade me and it goes right in."],
    L["{goods} for {supplyTotal}, just trade me and I put it in."],
  },
  supplyAdded = { L["I add {goods} for {supplyTotal} too. It goes into the same trade."] },
  together = { L["{goods} {supplyTotal} + portal to {city} {portalLeft} = {grandTotal} total. Trade me and it all goes in one trade."] },
  shortTogether = { L["You put in {paid}. Together with the portal it's {grandTotal}, {missing} more please."] },
  supplyOffer = { L["Hi! I have {goods} for {supplyTotal}. Trade me and it goes right in."] },
  supplyAsk = { L["Hi! Conjured {kinds} is {supplyPrice} per stack of 20. How many stacks do you want?"] },
  caught = { L["You took my portal to {city} without paying. Trade me {price} and you're cleared."] },
  reported = {
    L["You took a portal without paying and were reported. No portals for you until {until}. Pay {mage} to be cleared."],
  },
  cleared = { L["Thanks, we're square. You're no longer blocked."] },
  blocked = { L["Sorry, TaxiPortal can no longer offer you its services. Take care!"] },
  waterPortal = { L["No worries this time! Just so you know for next time: food and water are separate from the portal. The portal is {fullPrice}."] },
  notFree = { L["Hi! Just so you know, it's not free: a portal is {price}."] },
  notFreeSupply = { L["Sorry, it's not free, {supplyPrice} per stack of 20. Want some?"] },
  dealOnce = { L["Ok, this time it's fine. Next time it's {fullPrice} - sorry, that's just how it works here."] },
  supplyThanks = { L["Thanks, enjoy!"] },
  wuFree = { L["Hi, thank you! Would you like water, food or a mix? Just tell me how many stacks of each."] },
  wuShort = { L["Hi! A stack of 20 is {stackPrice}, so {amount} is a little short for one. Add {missing} and tell me: water or food?"] },
  wuExtra = { L["Hi! {amount} gets you {stacks} and {extra} more ({stackPrice} per stack of 20). Water, food or a mix?"] },
  wuOne = { L["Hi! {amount} gets you one stack of 20. Would you like water or food?"] },
  wuMany = { L["Hi! {amount} gets you {count} stacks (20 each, {stackPrice} a stack). Water, food or a mix? For example \"{half} water {rest} food\"."] },
  wuTip = { L["The extra {tip} counts as a tip, thank you!"] },
  wuHalf = { L["Add {more} for half a stack more."] },
  wuApart = { L["A portal is separate, {price}."] },
  wuPortal = { L["{amount} is a portal. Where to: {options}? Or do you want water or food?"] },
  wuEither = { L["Got {amount}. A portal is {price}, water or food {stackPrice} per stack of 20. Which one would you like?"] },
  wuAuto = { L["Got {amount}: that's {goods}, putting it in now. Want food or a mix instead? Just say so."] },
  wuAsk = { L["Hi! Looking for conjured water or food? It's {stackPrice} for a stack of 20. How many stacks of each would you like? For example \"2 water 1 food\"."] },
  wuReady = { L["Great, {goods} coming right up. That's {total}, accept when you're ready!"] },
  wuAddMore = { L["Great, {goods} is {total}. Please add {missing} and accept."] },
  conjureWait = { L["Give me a moment to conjure it."] },
  helloWater = { L["Hi! Water is {stackPrice} per stack of 20."] },
  helloFood = { L["Hi! Food is {stackPrice} per stack of 20."] },
  helloBoth = { L["Hi! Water and food are {stackPrice} per stack of 20."] },
  askMoreAny = { L["How many more stacks, and of water or food?"] },
  askMore = { L["How many more stacks of {kind}?"] },
  askKindTotal = { L["{count} stacks of water or food?"] },
  askWhat = { L["Do you want water, food or both, and how many stacks?"] },
  askSplit = { L["How many of the {count} are water and how many food? For example \"{half} water {rest} food\"."] },
  askBoth = { L["How many stacks of water and how many of food? For example \"2 water 1 food\"."] },
  askOneOther = { L["How many stacks of {kind}? Want {other} too?"] },
  askOne = { L["How many stacks of {kind}?"] },
  orderOffer = { L["Hi! I have {goods} for {total}. Trade me and it goes right in."] },
  orderSure = { L["Sure, {goods}. That's {total}, trade me and it goes right in."] },
  noThanksTip = { L["No problem, thank you for the tip!"] },
  gotStacks = { L["Got it, {stacks}. Water, food or a mix?"] },
  orderShort = { L["{goods} is {total}. Please add {missing}."] },
  tradeMore = { L["You put in {amount}, enough for {stacks} more. Want it? Say water or food."] },
  groupedGoods = { L["{short}, {goodsPrice}. You're in another group, so come to me and trade me: {pin} Don't see me? Different layer: leave your group and I'll invite you."] },
  groupedAsk = { L["Hi! Portals are {price}: {cities}. If you have another invite or group, leave it and whisper me the city, I'll invite you."] },
  stillCity = { L["Still {city}, or any changes?"] },
  levelYes = { L["Yes, level {level} {kind}, {stackPrice} per stack of 20, same price for every level. {tail}"] },
  samePriceLevel = { L["Same price for every level, {stackPrice} a stack."] },
  tradeWater = { L["Sure! {kind} is {stackPrice} a stack, the portal is {portal}.{covers} How many do you want?"] },
  tradeBoth = { L["Ok, portal and {goods}, that's {total}.{tail}"] },
  shortStock = { L["Sure, {goods}, that's {goodsPrice}. I'm short on {kinds}. I'm making it right now, give me a moment!"] },
  shortCrowd = { L["Sure, {goods}, that's {goodsPrice}. It's a bit crowded, so quick portals first, then I make your {kinds}. Give me a moment, I've got you!"] },
  making = { L["One moment, I just have to make the rest of it. Keep the trade open!"] },
  notYet = { L["I'm still making your {kinds}, and a few people wait before you. Close the trade for a moment please, I'll whisper you as soon as it's ready!"] },
  noMore = { L["You put in {amount}, {goods} is {total}. I can't make more right now, so {total} is enough."] },
  goodsReady = { L["Your {short} is ready! Come to me and trade me {goodsPrice}."] },
  cameIn = { L["Trade me {owed} and I open {city}."] },
  momentNext = { L["One moment, finishing a trade, you're next!"] },
  momentFew = { L["One moment, a few people before you."] },
  readyNow = { L["Ready! Trade me {owed} and I open {city}."] },
  palAway = { L["You're in {zone}, I'm in {where}. Come over if you like."] },
  groupedAny = { L["You're in another group. Leave it and I'll invite you, or just come to me and trade me: {pin}"] },
  stillGrouped = { L["You're still in another group. Leave it and I'll invite you, or just come to me and trade me: {pin}"] },
  stillGroupedPortal = { L["You still have another invite or group. Leave it and whisper me, I'll invite you."] },
  sureGoods = { L["{lead} {goods}, that's {goodsPrice}.{tail}"] },
  sureAgain = { L["{lead} {goods}, {goodsPrice}.{tail}"] },
  firstPart = { L["Let's do {short} first, that's {goodsPrice}, then the rest in a second trade."] },
  checkGoods = { L["{goods}, that's {goodsPrice}. Right?"] },
  offerGoods = { L["Hi! {kinds} {bePrice} {stackPrice} per stack of 20, so {amount} {be} {total}. Want it?"] },
  offerOne = { L["Hi! {kinds} is {stackPrice} per stack of 20. Want one?"] },
  askGoodsBoth = { L["{hello}Water and food are {stackPrice} per stack of 20. How many of each?"] },
  askEach = { L["How many water and how many food?"] },
  askToo = { L["Yes, {kind} is {stackPrice} per stack too. How many do you want?"] },
  askOffer = { L["Hi! {kind} is {stackPrice} per stack of 20. How many do you want?"] },
  askPrice = { L["{stackPrice} per stack of 20. How many do you want?"] },
  askFirst = { L["Sure! It's {stackPrice} per stack of 20. How many?"] },
  aboutGoods = { L["{lead} {item}, level {level}, 20 in a stack. {tail}"] },
  lowerLevel = { L["Not the level {level} one, but I can make {kind} for your level. Same price for every level, {stackPrice} a stack."] },
  -- They named a lower price for the portal.
  portalFixed = { L["{city} is {price}, sorry, no discounts. Invite is on the way if that's ok - trade me and I open it."] },
  -- The portal is paid, now they want water or food.
  paidMore = { L["Sure, {kinds} {be} {stackPrice} per stack of 20. How many stacks? Trade me before you take the portal."] },
  priceRight = { L["Yes, {stackPrice} per stack of 20. How many do you want?"] },
  noDiscount = { L["Sorry, it's {stackPrice} per stack, no discounts."] },
  affordLess = { L["Then {amount} for {sum}. Want it?"] },
  affordOne = { L["No problem, for {gold}: 1 water or 1 food?"] },
  affordBoth = { L["No problem, for {gold}: {count} water, or {half} water and {rest} food?"] },
  layerSoon = { L["You're in my group, so the layer changes in a few seconds. I'm in {where}, {spot}: {pin}"] },
  layerLeave = { L["You're on another layer. Leave your group and I'll invite you, then you'll see me."] },
  layerStuck = { L["You're on another layer. If you don't leave your group, you won't see me and we can't trade. I can't leave mine, I have customers in it, sorry."] },
  whereAmI = { L["I'm in {where}, {spot}: {pin}"] },
  comeToMe = { L["I can't leave my spot, please come to me: {pin} I'm in {where}, {spot}."] },
  howTrade = { L["Just come to me and trade me: {pin} I'm in {where}, {spot}."] },
  stuckGoods = { L["No problem, stay in your group. Just come to me and trade me: {pin} I'm {spot}."] },
  stuckGoodsOnly = { L["No problem. No portal then, but you can still get the {kinds}, {goodsPrice}. Come to me and trade me: {pin}"] },
  stuckPortal = { L["Then I can't do the portal, sorry. It only works for people in my group."] },
  joinMineGoods = { L["I can't, I have my own group with customers. No group needed, just come to me and trade me: {pin}"] },
  joinMinePortal = { L["I can't, I have my own group with customers. Leave yours and I'll invite you."] },
  noRush = { L["No rush, I'm here."] },
  tooPricey = { L["Ok, no problem! Come back if you change your mind."] },
  goodbye = { L["No problem, have a good one!"] },
  bot = { L["An addon helps me answer, but I'm here. It's a normal WoW addon, it only does what Blizzard lets addons do."] },
  rude = { L["Sorry you feel that way. Have a good one!"] },
  noSummon = { L["Sorry, mages can't summon, you need a warlock."] },
  noPortal = { L["Sorry, there's no portal there. Horde mages in WoW Forever only have 3: Undercity, Thunder Bluff and Orgrimmar."] },
  groupedPortal = { L["Hi! Portal to {city} is {price}, I can open it right away. If you have another invite or group, leave it and whisper me, I'll invite you."] },
  groupedPortalHi = { L["Hi! Portal to {city} is {price}, I can open it right away. If you have another invite or group, leave it and whisper me, I'll invite you."] },
  groupedShort = { L["You're in another group. For the portal you need to be in mine, so leave yours and I'll invite you."] },
  partyPrice = { L["Sure, {city} is {price} each, so {sum} for {count}. You all need to be in my group, so your friends should whisper me too."] },
  bothSure = { L["{lead} portal to {city} and {goods}, that's {total}.{tail}"] },
  bothGrouped = { L["Sure, portal to {city} and {goods}, that's {total}. You're in another group. For the portal you need to be in mine, so leave yours and I'll invite you."] },
  bothCity = { L["Ok, {city} instead. Still {total} with the {kinds}."] },
  bothOffer = { L["Hi! Portal to {city} and {goods}, that's {total}. Want it?"] },
  bothAsk = { L["{lead} to {city} is {price}, {kinds} {be} {stackPrice} per stack of 20. How many stacks do you want?"] },
  bothAskEach = { L["{lead} to {city} is {price}, {kinds} {be} {stackPrice} per stack of 20. How many of each?"] },
  goodsBeforePortal = { L["Sure, {goods}, {goodsPrice}. Trade me before you take the portal."] },
  justPortal = { L["Ok, just the portal, {price}."] },
  tradeMe = { L["Trade me {owed} and I'll open {city} for you."] },
  clickIt = { L["Your portal to {city} is open. Click it before it closes!"] },
  portalWaits = { L["Your portal to {city} is open, just click it."] },
  youAreNext = { L["Just a moment, you're next."] },
  oneBefore = { L["Just a moment, 1 person is before you."] },
  someBefore = { L["Just a moment, {count} people are before you."] },
  onlyPortal = { L["{amount} is just the portal. Want the {kinds} too? Add {missing}."] },
  shortBoth = { L["You put in {amount}, together it's {owed}. Add {missing} more please."] },
  shortPortal = { L["You put in {amount}, the portal is {owed}. Add {missing} more please."] },
  shortGoods = { L["You put in {amount}, it's {owed}. Add {missing} more please."] },
  thanksGoods = { L["Thanks! Enjoy your {named}."] },
  stillDue = { L["I still owe you {short}, already paid. Trade me again in a moment and it goes right in."] },
  thanksGoodsTip = { L["Thanks! Enjoy your {named}. Thanks for the {tip} tip!"] },
  thanksGoodsNext = { L["Thanks! Enjoy your {named}. Your portal to {city} is next."] },
  thanksGoodsOpen = { L["Thanks! Enjoy your {named}. Your portal to {city} is open."] },
  thanksGoodsWait = { L["Thanks! Enjoy your {named}. Please wait, the open portal goes to {there}. Yours to {city} is next."] },
  wrongTold = { L["Unfortunately you clicked the wrong portal: {there}, not {city}. Always check the name before you click. I can't bring you back, I have too many customers waiting here, sorry."] },
  wrongUnseen = { L["Unfortunately you clicked the wrong portal. Always check the name before you click. I can't bring you back, I have too many customers waiting here, sorry."] },
  wrongNoCome = { L["Sorry, I can't, other customers are waiting here."] },
  wrongNoRefund = { L["Sorry, no refunds. Your portal was open, you clicked the other one."] },
  wrongAgain = { L["Ok, {city} again, free this time."] },
  myMistake = { L["Sorry, my mistake! I can mail your {paid} back, or come and get you once I finish with the customers here. What do you prefer?"] },
  myMail = { L["Ok, I'll mail you {paid}. Sorry again!"] },
  myCome = { L["Ok, stay in {there}. I'll finish with the customers here first, then I come to you."] },
  myHere = { L["I'm in {there} now. Join my group and I'll open {city} for you: {pin}"] },
  myHereIn = { L["I'm in {there} now, I'll open {city} for you: {pin}"] },
  onBreak = { L["I'm on a short break, back in a few minutes."] },
  stillLooking = { L["Still need a portal to {city}? It's {price}. Whisper me and I'll invite you."] },
  ownParty = { L["Sorry, I can't join your group, I have my own party with customers. No group needed: come to me and open a trade. I'm in {where}, {spot}."] },
  ownPartyPortal = { L["Sorry, I can't join your group, I have my own party with customers. Leave your group and I'll invite you. I'm in {where}, {spot}."] },
  ownPartyCity = { L["{city} is {price} each. I can't join your group, I have my own party with customers. Leave your group and I'll invite you. I'm in {where}, {spot}."] },
  noLeader = { L["Sorry, I can't give you leader. Invite your friend from the group and I'll accept, or he can whisper me: inv"] },
  withWho = { L["Are you with {there}?"] },
  payAll = { L["Ok, {partyTotal} for {party} of you. Trade me, and your friend can whisper me: inv"] },
  paidPlaces = { L["Got {paid}, thanks! That's for {party} of you. Invite your friend from the group and I'll accept, or he can whisper me: inv"] },
  friendPaid = { L["{there} paid for you. {city} is next."] },
  mapPin = { L["Click for my spot: {pin}"] },
  portalAgain = { L["The portal closed before you took it. I'll open a new one for you, no extra cost."] },
  arrived = { L["Great, thanks! Have a good one!"] },
  paidWhere = { L["You're right, you paid. Which city? {cities}"] },
  paidRight = { L["You're right, you paid. Your portal is next."] },
  whereSpot = { L["I'm in {where}, {spot}. Look for {me}."] },
  whereCity = { L["I'm in {where}. Look for {me} on the map."] },
  wrongPortal = {
    L["Sorry! You clicked {there}, not {city}. I can't come for you, many people are waiting. Please check the portal name next time."],
  },
  wrongPortalMaybe = {
    L["Sorry! I can't come for you, many people are waiting. Please check the portal name next time."],
  },
  waitPortal = { L["Thanks! Please wait, the open portal goes to {there}. Yours to {city} is next."] },
  dealNo = { L["Sorry, it's {price}. If that's too much, maybe another mage is cheaper."] },
  noGoldYet = { L["It's {missing}. Please put the gold in the trade."] },
  openTwo = { L["Thanks! {city} is open. Check the name first: {there} is open too!"] },
  twoPortals = { L["2 portals open: {cities}. Check the name before you click! I can't bring you back."] },
  addonSorry = { L["lol sorry bro, making my own addon and its still buggy. my bad"], L["haha sorry man, im working on my own addon and its still a bit dumb.. my bad"] },
  noGems = { L["Sorry, mana gems can't be traded. I have water, food and portals."] },
  samePrice = { L["Sorry, that's how it works here. Portal is {price}, a stack is {supplyPrice}, separately. If it's too much, try another mage."] },
  quickWhere = { L["Where to? {cities}"] },
  quickPrice = { L["Portals are {price}. Where to? {cities}"] },
}

local TIP_WHISPERS = {
  quote = {
    L["Sure! Inviting you to {city}, it's free - tips welcome."],
    L["{city} is on me, invite is on the way. Tips welcome!"],
  },
  confirm = { L["{city} it is! Tips are welcome."] },
  pickup = {
    L["You're in {zone}, so I'll come to you. Go into the inn and stay there. It's free, tips welcome."],
  },
  pickupQuote = {
    L["Sure! I'll pick you up in {zone} and port you to {city}, free - tips welcome. Inviting you, wait in the inn."],
  },
  supplyAdded = { L["I add {goods} too. It goes into the same trade."] },
  supplyAsk = { L["Hi! Conjured {kinds} is free, tips welcome. How many stacks of 20 do you want?"] },
  wuAsk = { L["Hi! Looking for conjured water or food? It's free, tips welcome. How many stacks of each would you like?"] },
  wuReady = { L["Great, {goods} coming right up. Accept when you're ready!"] },
  helloWater = { L["Hi! Water is free, tips welcome."] },
  helloFood = { L["Hi! Food is free, tips welcome."] },
  helloBoth = { L["Hi! Water and food are free, tips welcome."] },
  orderOffer = { L["Hi! I have {goods} for you, free. Trade me and it goes right in."] },
  orderSure = { L["Sure, {goods}. Trade me and it goes right in."] },
  quickPrice = { L["Portals are free, tips welcome. Where to? {cities}"] },
  mineAsk = { L["Hi! I port for free, tips welcome. Want one? Where to? {cities} If you're a group, each of you joins me."] },
  groupDeal = { L["{party} of you: each joins my group and I port you all, tips welcome."] },
}

local TELEPORTS = {
  pickup = {
    L["You're in {zone}, so I'll teleport over to you. Stay there. With the pickup it's {price}, trade me once I'm there."],
  },
  pickupOffer = {
    L["Hi! I can teleport to {zone} and port you to {city} for {price}. Whisper me 'inv' and wait for me there."],
  },
  pickupOfferAny = {
    L["Hi! I can teleport to {zone} and port you to {cities} for {price}. Whisper me the city and wait for me there."],
  },
  pickupQuote = {
    L["Sure! I'll teleport to {zone}: {city} for {price}. Inviting you - stay there and trade me once I've arrived."],
  },
  pickupAsk = { L["Sure! I'll teleport to {zone}, it's {price}. Inviting you - where to? {cities}"] },
  pickupComing = { L["Teleporting to you now. Find me on your map and come over!"] },
}

local TIP_TELEPORTS = {
  pickup = { L["You're in {zone}, so I'll teleport over to you. Stay there. It's free, tips welcome."] },
  pickupQuote = {
    L["Sure! I'll teleport to {zone} and port you to {city}, free - tips welcome. Inviting you, stay there."],
  },
}

local SPARE = {
  quote = true, mine = true, confirm = true, confirmPaid = true, thanks = true, thanksOpen = true, open = true,
  tipThanks = true,
  short = true, supplyAdded = true, supplyThanks = true, wrongCity = true, comeHere = true, pickup = true,
  pickupComing = true, caught = true, reported = true, cleared = true, blocked = true,
}

local NEW_SPARE = {
  "wuFree", "wuAuto", "wuHalf", "wuApart", "wuPortal", "wuEither", "wuShort", "wuExtra", "wuOne", "wuMany", "wuTip", "wuAsk", "wuReady", "wuAddMore", "conjureWait",
  "helloWater", "helloFood", "helloBoth", "askMoreAny", "askMore", "askKindTotal", "askWhat", "askSplit", "askBoth",
  "askOneOther", "askOne", "orderOffer", "orderSure", "noThanksTip", "gotStacks", "orderShort", "tradeMore",
  "quickWhere", "quickPrice", "supplyAsk", "waterPortal", "notFree", "notFreeSupply", "dealOnce", "shortTrade", "together", "shortTogether", "thanksTip", "tipNote", "blocked", "mineAsk", "groupDeal",
  "groupedGoods", "groupedAny", "stillGrouped", "stillGroupedPortal", "sureGoods", "sureAgain", "firstPart", "checkGoods", "offerGoods", "offerOne", "askGoodsBoth", "askEach", "askToo", "askOffer", "askPrice", "askFirst", "aboutGoods", "lowerLevel", "noDiscount", "affordLess", "affordOne", "affordBoth", "layerSoon", "layerLeave", "layerStuck", "whereAmI", "comeToMe", "howTrade", "stuckGoods", "stuckGoodsOnly", "stuckPortal", "joinMineGoods", "joinMinePortal", "noRush", "tooPricey", "goodbye", "bot", "rude", "noSummon", "noPortal", "groupedPortal", "groupedPortalHi", "groupedShort", "partyPrice", "bothSure", "bothGrouped", "bothCity", "bothOffer", "bothAsk", "bothAskEach", "goodsBeforePortal", "justPortal", "tradeMe", "clickIt", "portalWaits", "youAreNext", "oneBefore", "someBefore", "onlyPortal", "shortBoth", "shortPortal", "shortGoods", "thanksGoods", "thanksGoodsTip", "thanksGoodsNext", "thanksGoodsOpen", "thanksGoodsWait", "wrongTold", "wrongUnseen", "wrongNoCome", "wrongNoRefund", "wrongAgain", "myMistake", "myMail", "myCome", "myHere", "myHereIn", "onBreak",
  "whereSpot", "whereCity", "stillLooking", "ownParty", "ownPartyPortal", "ownPartyCity", "noLeader", "withWho", "payAll", "paidPlaces", "friendPaid", "mapPin", "portalAgain", "paidRight", "paidWhere", "arrived", "groupedAsk", "stillCity", "levelYes", "priceRight", "portalFixed", "paidMore", "stillDue", "samePriceLevel", "tradeWater", "tradeBoth",
  "shortStock", "shortCrowd", "making", "notYet", "noMore", "goodsReady", "cameIn", "momentNext", "momentFew", "readyNow", "palAway", "wrongPortal", "wrongPortalMaybe", "samePrice", "waitPortal", "openTwo", "noGoldYet", "dealNo", "twoPortals", "noGems", "addonSorry",
}
for _, key in ipairs(NEW_SPARE) do SPARE[key] = true end
for key, lines in pairs(ns.Polish.WHISPERS) do
  WHISPERS["pl_" .. key] = lines
  SPARE["pl_" .. key] = true
end

local ADS_ONE = {
  L["WTS Portal from {where} to {city} - {price}. Whisper me \"inv\" for an instant invite."],
  L["WTS Mage portal from {where} to {city} for {price}. /w me \"inv\", the invite is instant."],
  L["WTS Portal {where} > {city}, {price}. Whisper me \"inv\" and I'll invite you right away."],
}

local ADS_MANY = {
  L["WTS Portals from {where} to {cities} - {price} each. Whisper me the city for an instant invite."],
  L["WTS Mage portals from {where} to {cities}, {price} each. /w me the city, the invite is instant."],
  L["WTS Portals out of {where}: {cities}, {price} each. Whisper me the city and I'll invite you right away."],
}

local GOODS = {
  water = { L["a stack of water"], L["%d stacks of water"] },
  food = { L["a stack of food"], L["%d stacks of food"] },
}

local AD_SUPPLIES = L["Also selling {supplies}, {supplyPrice} a stack."]
local AD_PICKUP = L["Somewhere else? I pick you up from any inn for {pickupPrice}."]
local AD_TELEPORT = L["In {reach}? I teleport over and pick you up for {pickupPrice}."]
local AD_LIMIT = 255

local ADS_SUPPLIES_ONLY = {
  L["WTS {supplies}, {supplyPrice} a stack. Whisper me and trade me, lower levels too."],
  L["WTS Conjured {supplies}, {supplyPrice} per stack of 20. /w me and trade me."],
}

local PRICED_ADS = {
  one = ADS_ONE, many = ADS_MANY, suppliesOnly = ADS_SUPPLIES_ONLY, supplies = AD_SUPPLIES, pickup = AD_PICKUP,
  teleport = AD_TELEPORT,
}

local TIP_ADS = {
  one = {
    L["Free portal from {where} to {city}, tips welcome. Whisper me \"inv\" for an instant invite."],
    L["Mage portal from {where} to {city} for free, tips welcome. /w me \"inv\", the invite is instant."],
    L["Free portal {where} > {city}, tip what you like. Whisper me \"inv\" and I'll invite you right away."],
  },
  many = {
    L["Free portals from {where} to {cities}, tips welcome. Whisper me the city for an instant invite."],
    L["Mage portals from {where} to {cities} for free, tips welcome. /w me the city, the invite is instant."],
    L["Free portals out of {where}: {cities}, tip what you like. Whisper me the city and I'll invite you."],
  },
  suppliesOnly = {
    L["Free {supplies}, tips welcome. Whisper me and trade me, lower levels too."],
    L["Conjured {supplies} for free, tip what you like. /w me and trade me."],
  },
  supplies = L["Free {supplies} too."],
  pickup = L["Somewhere else? I pick you up from any inn too."],
  teleport = L["In {reach}? I teleport over and pick you up too."],
}

local function money(copper, russian)
  if russian then return ns.Russian.Money(copper) end
  return ns.Money.Text(copper)
end

local function priceText(copper, russian)
  if ns.TipsOnly() then return russian and ns.Russian.FREE or L["free, tips welcome"] end
  return money(copper, russian)
end

local repliedAt = {}
local russianKeys = {}
local outbox = {}
local pumping = false

local function sold(kind)
  return ns.Supplies:Sells(kind) and ns.Stock.Offer(kind) or nil
end

local function supplies()
  local water, food = sold("water"), sold("food")
  if water and food and water.level == food.level then
    return string.format(L["level %d water and food"], water.level)
  end
  if water and food then return string.format(L["level %d water and level %d food"], water.level, food.level) end
  if water then return string.format(L["level %d water"], water.level) end
  if food then return string.format(L["level %d food"], food.level) end
  if not ns.Supplies:Sells("food") then return L["water"] end
  if not ns.Supplies:Sells("water") then return L["food"] end
  return L["water and food"]
end

local function goodsPart(order, kind, stacks, russian)
  local entry, best = ns.Conjure.Promise(order, kind)
  if russian then return ns.Russian.Goods(kind, stacks, entry and entry.level, best) end
  if not entry then return stacks == 1 and GOODS[kind][1] or string.format(GOODS[kind][2], stacks) end
  local name = ns.Stock.Short(entry)
  local level = string.format(best and L["level %d, best I can make"] or L["level %d"], entry.level)
  if stacks == 1 then return string.format(L["a stack of %s (%s)"], name, level) end
  return string.format(L["%d stacks of %s (%s)"], stacks, name, level)
end

local function goodsText(order, russian)
  local parts = {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local stacks = order[kind]
    if stacks and stacks > 0 then parts[#parts + 1] = goodsPart(order, kind, stacks, russian) end
  end
  return table.concat(parts, russian and ns.Russian.AND or L[" and "])
end

local function addSupply(out, customer, russian)
  local own = customer.water or customer.food
  local order = (not own and ns.Supplies:Find(customer.key)) or customer
  local each = ns.Supplies:Price(customer.key)
  local polish = customer.key and ns.Free.Polish(customer.key)
  out.goods = polish and ns.Polish.Goods(order.water or 0, order.food or 0, order.extra) or goodsText(order, russian)
  out.supplyPrice = priceText(each, russian)
  out.supplies = supplies()
  local value = order.extra and ns.Supplies:Value(order) or ns.Supplies:Stacks(order) * each
  out.supplyTotal = priceText(value, russian)
  local left = math.max(0, ns.Customers:Price(customer) - (customer.paid or 0))
  out.portalLeft = money(left, russian)
  out.grandTotal = money(customer.needed or left + value, russian)
  local water, food = (order.water or 0) > 0, (order.food or 0) > 0
  out.kinds = water and food and L["water and food"] or food and L["food"] or L["water"]
  if polish then out.kinds = water and food and "wody i żarcia" or food and "żarcia" or "wody" end
  return out
end

local function cityName(key, russian)
  local portal = key and ns.PortalByKey(key)
  if not portal then return nil end
  return russian and ns.Russian.Name(key) or portal.name
end

local function values(customer, russian)
  local price = ns.Customers:Price(customer)
  local free = customer.key and ns.Free.Is(customer.key)
  local reach = ns.Pickup:Menu(customer)
  local where = russian and cityName(ns.Portals:Here(), true) or ns.Portals:Where()
  return addSupply({
    price = free and L["free"] or priceText(price, russian),
    city = cityName(customer.dest, russian) or "",
    cities = ns.Portals:Cities(reach, russian),
    options = (customer.key and ns.Free.Polish(customer.key))
      and (string.gsub(ns.Portals:Choices(reach, russian), " or ", " czy "))
      or ns.Portals:Choices(reach, russian),
    where = where,
    home = cityName(ns.Pickup:Home(), russian) or ns.Portals:Where(),
    zone = customer.zone or "",
    spot = ns.Help.Spot(),
    spotPl = ns.Help.PolishSpot(),
    there = customer.there or "",
    me = ns.playerName or "",
    paid = money(customer.paid, russian),
    missing = money((customer.needed or price) - customer.paid, russian),
    mage = customer.mage or "",
    ["until"] = customer.untilText or "",
    party = tostring(customer.party or 1),
    fullPrice = money(customer.pickup and ns.db.profile.pickupPrice or ns.db.profile.price, russian),
    tip = money(customer.paid and ns.Customers:Tip(customer) or 0, russian),
    partyTotal = money(price * (customer.party or 1), russian),
    partyDeal = money(ns.Customers:Deal(customer), russian),
  }, customer, russian)
end

local function custom()
  return ns.db.profile.whisperText
end

local function pick(key, priced, tips)
  return (ns.TipsOnly() and tips[key]) or priced[key]
end

function Messages:Default(key, hops)
  local lines = (hops and pick(key, TELEPORTS, TIP_TELEPORTS)) or pick(key, WHISPERS, TIP_WHISPERS)
  return lines and table.concat(lines, "\n")
end

local function russianDefault(key, hops)
  local texts = ns.Russian
  local lines = (hops and pick(key, texts.TELEPORTS, texts.TIP_TELEPORTS)) or pick(key, texts.WHISPERS, texts.TIP_WHISPERS)
  return lines and table.concat(lines, "\n")
end

function Messages:Text(key, russian, hops)
  return custom()[key] or (russian and russianDefault(key, hops)) or self:Default(key, hops)
end

function Messages:For(key, target, russian, hops)
  if target and ns.Free.Polish(target) and WHISPERS["pl_" .. key] then return self:Text("pl_" .. key) end
  if target and ns.Free.Is(target) and TIP_WHISPERS[key] and not custom()[key] then
    return table.concat(TIP_WHISPERS[key], "\n")
  end
  return self:Text(key, russian, hops)
end

-- One filled line of a whisper, for the player with this key (nil when off).
function Messages:Line(key, filled, target)
  if not self:IsOn(key) then return nil end
  if target and ns.Free.Polish(target) and not self:IsOn("pl_" .. key) then return nil end
  local line = ns.Templates.Pick(self:For(key, target) or "")
  if not line or ns.Templates.IsBlank(line) then return nil end
  return ns.Templates.ChatLine(line, filled or {})
end

-- One line filled as far as the values go: {pin} and the like stay for later. Not cut.
function Messages:Raw(key, filled)
  if not self:IsOn(key) then return nil end
  local line = ns.Templates.Pick(self:Text(key) or "")
  if not line or ns.Templates.IsBlank(line) then return nil end
  return ns.Templates.Fill(line, filled or {})
end

-- "2 stacks of Crystal Water (level 55) and a stack of Sweet Roll (level 45)", from
-- pieces of each kind and the items they really got.
function Messages:NamedGoods(got)
  local parts = {}
  for _, kind in ipairs(ns.Conjured.KINDS) do
    local pieces = got[kind] or 0
    if pieces > 0 then
      local entry = ns.Conjured.ByItem(got.items and got.items[kind])
      local full, rest = math.floor(pieces / ns.Conjured.STACK), pieces % ns.Conjured.STACK
      local name = entry and string.format(L["%s (level %d)"], ns.Stock.Short(entry), entry.level) or L[kind]
      if rest > 0 then
        parts[#parts + 1] = string.format("%d %s", pieces, name)
      elseif full == 1 then
        parts[#parts + 1] = string.format(#parts == 0 and L["stack of %s"] or L["a stack of %s"], name)
      else
        parts[#parts + 1] = string.format(L["%d stacks of %s"], full, name)
      end
    end
  end
  return table.concat(parts, L[" and "])
end

function Messages:Heard(key, text)
  if ns.Russian.Has(text) then russianKeys[key] = true end
end

function Messages:IsRussian(key)
  return russianKeys[key] == true
end

function Messages:IsCustom(key)
  return custom()[key] ~= nil
end

function Messages:SetText(key, text)
  if not WHISPERS[key] then return end
  text = table.concat(ns.Templates.Lines(text), "\n")
  custom()[key] = (text ~= "" and text ~= self:Default(key)) and text or nil
end

function Messages:Fills(key)
  local names, seen = {}, {}
  for name in string.gmatch(self:Default(key) or "", "{%w+}") do
    if not seen[name] then
      seen[name] = true
      names[#names + 1] = name
    end
  end
  return names
end

function Messages:Preview(key)
  local price = ns.db.profile.price
  local first = ns.Portals:First()
  local sample = {
    dest = first and first.key,
    paid = key == "together" and 0 or (key == "short" or key == "shortTogether") and math.floor(price / 2) or price,
    zone = L["another zone"],
    there = "Thunder Bluff",
    water = 2,
    pickup = string.find(key, "^pickup") ~= nil,
    mage = L["another mage"],
    untilText = ns.Reports.Until(time()),
  }
  local filled = values(sample)
  local each = ns.db.profile.supplyPrice or 3000
  local more = {
    amount = ns.Money.Text(each * 3 + 1000), stacks = L["3 stacks"], extra = "6", count = "3", stackPrice = ns.Money.Text(each),
    tip = ns.Money.Text(1000), total = ns.Money.Text(each * 3), half = "2", rest = "1", kind = L["water"], other = L["food"],
  }
  for name, value in pairs(more) do if filled[name] == nil then filled[name] = value end end
  if filled.missing == nil or filled.missing == "" then filled.missing = ns.Money.Text(1000) end
  local lines = {}
  for i, line in ipairs(ns.Templates.Lines(self:Text(key))) do
    lines[i] = ns.Templates.ChatLine(line, filled)
  end
  return lines
end

local function silenced()
  return ns.db.profile.whisperOff
end

function Messages:Needed(key)
  return WHISPERS[key] ~= nil and not SPARE[key]
end

function Messages:IsOn(key)
  return not silenced()[key]
end

function Messages:Turn(key, on)
  if WHISPERS[key] then silenced()[key] = not on or nil end
end

function Messages:Pump()
  if not ns.Session:IsOpen() then outbox = {} end
  local item = outbox[1]
  if not item then
    pumping = false
    return
  end
  local wait = item.due - GetTime()
  if wait > 0 then
    self:ScheduleTimer("Pump", wait)
    return
  end
  table.remove(outbox, 1)
  ns.SendWhisper(item.text, item.to)
  self:ScheduleTimer("Pump", WHISPER_GAP)
end

function Messages:Quiet()
  return ns.db.profile.quiet == true
end

function Messages:Whisper(to, text)
  if not ns.Session:IsOpen() or self:Quiet() then return end
  outbox[#outbox + 1] = { to = to, text = text, due = GetTime() + ns.db.profile.replyDelay }
  if pumping then return end
  pumping = true
  self:Pump()
end

function Messages:Farewell(name)
  if not name or name == "" or not self:IsOn("blocked") then return end
  local line = ns.Templates.Pick(self:Text("blocked", false, false))
  if line and not ns.Templates.IsBlank(line) then ns.SendWhisper(ns.Templates.ChatLine(line, {}), name) end
end

-- Blocked just now: what was still waiting for them is not sent.
function Messages:Hush(key)
  for i = #outbox, 1, -1 do
    if ns.Key(outbox[i].to) == key then table.remove(outbox, i) end
  end
end

function Messages:Reply(customer, template, window)
  if ns.db.global.blocked[customer.key] then return end
  template = ns.Help.NoNeedToAsk(customer, template)
  if not ns.Session:IsOpen() or self:Quiet() or not self:IsOn(template) then return end
  local id = customer.key .. ":" .. template
  local now = GetTime()
  if ns.Rivals.Muted(customer.key) and not ns.Customers:HasPaid(customer) then return end
  if repliedAt[id] and now - repliedAt[id] < (window or DEFAULT_WINDOW) then return end
  repliedAt[id] = now
  local russian = russianKeys[customer.key] and not self:IsCustom(template)
  local hops = customer.pickup == true and ns.Pickup:Way(customer.origin) == "teleport"
  if ns.Free.Polish(customer.key) and not self:IsOn("pl_" .. template) then return end
  local line = ns.Templates.Pick(self:For(template, customer.key, russian, hops))
  if line then self:Whisper(customer.name, ns.Templates.ChatLine(line, values(customer, russian))) end
end

-- Portal and food or water in one: a single sum, so nobody has to add it up.
-- Told again only when it changes. True when they know the sum; false when
-- there is nothing to add up, and the usual whisper goes out instead.
function Messages:Together(customer)
  if ns.Counter.Plain(customer.key) then return ns.Counter.Both(customer) end
  if ns.TipsOnly() or ns.Free.Is(customer.key) or not self:IsOn("together") then return false end
  if ns.Customers:Find(customer.key) ~= customer or not ns.PortalByKey(customer.dest) then return false end
  if (customer.party or 1) > 1 or customer.status == "payfirst" or ns.Customers:HasPaid(customer) then return false end
  local order = ns.Supplies:Find(customer.key)
  if not order or ns.Supplies:Value(order) <= 0 then return false end
  local told = table.concat({ customer.dest, ns.Customers:Owed(customer), ns.Supplies.Items(order, "water"),
    ns.Supplies.Items(order, "food") }, ":")
  if customer.toldTogether ~= told then
    customer.toldTogether = told
    self:Reply(customer, "together", 0)
  end
  return true
end

local function pickupLine(ads)
  if not ns.Pickup:Any() then return nil end
  return ns.Pickup:Scrolls() > 0 and ads.pickup or ads.teleport
end

local function withPickup(template, pickup, filled)
  local longer = template .. " " .. pickup
  if #ns.Templates.Fill(longer, filled) <= AD_LIMIT then return longer end
  return template
end

local function reach()
  local names = {}
  for _, portal in ipairs(ns.Pickup:Teleports()) do names[#names + 1] = portal.name end
  return ns.Templates.List(names, L[" or "])
end

function Messages:Ad(index)
  local profile = ns.db.profile
  local first = ns.Portals:First()
  local filled = {
    price = priceText(profile.price),
    city = first and first.name or "",
    cities = ns.Portals:Cities(),
    where = ns.Portals:Where(),
    supplyPrice = priceText(profile.supplyPrice),
    supplies = supplies(),
    pickupPrice = priceText(profile.pickupPrice),
    reach = reach(),
  }
  local template = profile.adText
  if ns.Templates.IsBlank(template) then
    local ads = ns.TipsOnly() and TIP_ADS or PRICED_ADS
    local count = ns.Portals:Count()
    local lines = count == 0 and ads.suppliesOnly or count == 1 and ads.one or ads.many
    template = lines[index % #lines + 1]
    if count > 0 and profile.supplies and profile.adSupplies then template = template .. " " .. ads.supplies end
    local pickup = count > 0 and profile.adPickup and pickupLine(ads)
    if pickup then template = withPickup(template, pickup, filled) end
  end
  return ns.Templates.ChatLine(template, filled)
end
