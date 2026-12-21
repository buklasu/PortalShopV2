# Changelog

## 4.14.0

- The command is /pshop now, and /ps is gone. Other addons use /ps too, so for some players it opened the wrong window or nothing at all. Everything after it stays the same: /pshop open, /pshop price 40, /pshop receipt. /portalshop works as well. Change /ps to /pshop in your macros.

## 4.13.0

- Watch in: pick where PortalShop reads requests, on the Shop page under Customers. Say, yell and each of your channels has its own switch, kept by name, so you can leave out a Trade that every city shares.
- Chat requests in the tooltip: point at someone who asked in chat and you see what they wrote and in which channel, so you can check it really was a request.
- Pickups by Teleport: with "Pick up people from other cities" on and no Scroll of Liminal Passage in your bags, your key teleports you to their city, if you know that Teleport and have a Rune of Teleportation. They are asked to stay there and come over to you, and your ad names the cities you teleport to.
- A request for the city you're standing in is a pickup now, if you sell pickups. They get the pickup price and the invite, and once they join PortalShop sees where they are.
- Brazilian Portuguese: on a ptBR client the window, options and tooltips are in Portuguese, thanks to a translation a player sent in. Whispers and ads stay the way you wrote them.
- Someone with a food and water order who answers "inv" or "yes" is no longer invited and asked where to. They get the price again and trade you for it.
- The tooltip of a food and water order no longer says a click invites. A click only whispers the price again.

## 4.12.0

- Water and Food: sell just one of them with the new switches on the Food & water page. Requests for the other are skipped and only logged, someone asking for both gets just the one you sell, and your ads and the {supplies} in your own ad name only that.

## 4.11.0

- Selling outside cities: in a town like Gadgetzan or the Crossroads or at a raid entrance, ads and whispers name the spot you stand in instead of its zone. A request like "port from Gadgetzan to UC" counts as yours while you stand there, instead of being turned away.
- Outside a city, ads go to General when none of your picked channels is around. If you turned General off yourself, it stays off.
- Someone who joins from elsewhere in your zone, out of sight, is asked to come over to you and stays in the group. The new "Come to me" whisper is under Problems on the Whispers page.

## 4.10.0

- Portal timer: an open portal counts down on its city button in the shop window, so you see at a glance how long it stays open. After a /reload the time comes from the spell cooldown.
- Russian: the whispers read more naturally, thanks to a native speaker's proofreading. "порт к коровам" now counts as a request for Thunder Bluff.

## 4.9.0

- Russian: PortalShop reads portal requests written in Russian, with the usual city names, slang and case forms like "порт в шторм" or "из айрона в дарнас кто кинет". Customers who write in Russian get Russian whispers, while your own whisper texts stay as they are. Cyrillic names and text show in a font that has the letters.
- The PortalShop window can be made smaller or larger: drag the dots in its bottom left corner, from 60% to 150%. A double-click brings back the normal size.

## 4.8.0

- New look for the PortalShop window, now a bit wider: cut corners, the next portal inside a glowing ring with a slowly turning halo that sweeps round while you cast, a pulsing dot while the shop is open, a button per city that shows who waits, a second line under each customer with their visit, and today, gold per hour and the next ad at the bottom.
- Options, Earnings, the setup and What's new get the same look: sharp edges, cut corners and clearer headings.
- The options window is bigger, so Earnings has taller charts, wider blue bars and room for more sales. A long sale list shows a scroll bar, and the best day in the footer no longer runs under Done.
- Sales, returning regulars and players who take a portal without paying float up over the window like combat text. Turn it off under Window on the Shop page.
- PortalShop now remembers your customers. Point at someone in the window to see how often they came, what they paid and tipped, and if they ever left before paying. From the third portal on they count as a regular and get a blue dot.
- Closing the shop shows a receipt for that shift: portals per city, pickups, food and water, total, tips, gold per hour, new and returning customers and who tipped most. Turn it off under Window on the Shop page, or bring it back with /ps receipt. Every shift is saved, even over a reload: on the Earnings page the sales of a day are split by shift, each with a Receipt button, and Day receipt adds up the whole day.
- The Earnings page shows who bought each portal, and how many came from regulars.
- After an update the What's new window shows the changelog once: the versions on the left, the changes of the picked one on the right, the new ones marked. /ps new brings it back.

## 4.7.2

- The PortalShop window no longer stays in front of everything. Bags, the trade window and other windows opened after it go in front, and clicking it brings it back.

## 4.7.1

- The hidden PortalShopSync channel no longer takes /1 and pushes General and Trade back. It now joins after your other channels.

## 4.7.0

- Other PortalShop mages no longer hold you back. Every mage answers a chat request at once, and the fastest gets the customer. Before, one mage was picked for each customer and the rest waited, so some mages lost almost every customer.
- New switch on the Shop page under Mage network: Share blocks with other PortalShop mages. It's on and should stay on. Off, reports from other mages count for nothing for you and your own catches aren't passed on. The Blocked players page says so while it's off.
- Every whisper can be turned off now, "Paid, no city yet" and the offers included. The ones customers rely on say so next to the switch. With the offer whisper off, unsure asks from chat are only listed.
- Requests for lockpicking, lockboxes, enchants or a rogue are skipped.
- New Chat page: add your own words, one per line, like "water". Chat and new whispers with one of them are skipped, and the log says which word did it. Customers you already have are never skipped for it.

## 4.6.0

- Chat reading rebuilt. "port?", "lf mage uc", "wtb uc", "mage tb", "how much is a port", "ud port" and typos like "prot uc" get picked up now. Ads, group searches and small talk are skipped better.
- Clear requests get invited right away, Trade included. Unclear ones like "port" get an offer first. On by default, unless you had chat offers turned off.
- With several PortalShop mages in one city, one of them takes each customer right away and the rest hold back. No more losing customers to mages without the addon.
- "invv" and other inv typos work, and a "ty" after "where to?" isn't asked again.
- The mage network knows about layers and factions now. Reports reach other layers, and Horde and Alliance no longer message each other.
- No more "No player named ... is currently playing" spam from the network.

## 4.5.0

- Players another PortalShop mage caught taking a portal without paying are now blocked for you too, if you trust that mage. They get no answer and no invite, and if they're already in your group without paying they're removed. Someone only reported for a scam needs reports from two mages you trust.
- A mage you trust is in your guild, or you saw their shop open on three different days. Reports from mages you don't trust yet still make the player pay before the invite.
- Unblock a player the network blocked and they're free for you. Every mage who reported them gets a strike, and after two strikes in 30 days their reports stop counting for you. Reports run out after 30 days, and reports from someone the game shows as another class don't count.
- Someone you caught can still pay up. When they trade you your price they're unblocked and your report is taken back from all other mages. Less than your price counts as earnings and keeps the block. Only the mage they didn't pay can lift it.
- Blocked players who whisper you or ask you for a portal get one whisper a day: what they owe, or why they're blocked and until when. They get a thank you when they pay. Change or turn these off on the Whispers page under Blocked players.
- PortalShop now stays in its hidden channel while you're online, even with the shop closed. After login it asks up to three other mages for the reports they have, then once an hour for new ones, so you also get reports from mages who aren't online right now. A passed on report only blocks if you trust both the mage who made it and the one who passed it on.
- The Blocked players page now has three lists: your own blocks, players the network blocked, and players who only pay first. The top shows how many PortalShop mages you saw this month and how many of them you trust.
- The Other mages switches on the Shop page are gone. All of this is always on.

## 4.4.0

- New setup for a fresh install. It walks you through your price or tips only, your portal key, food and water, pickups and your mark, one step at a time, and opens the shop at the end. Run it again with /ps setup or Run setup at the bottom of the Shop page.
- New Reset settings at the bottom of the Shop page (shift-click), also /ps reset yes. Prices, switches, whispers, ads and your key go back to the start. Earnings, block list, log and window spots stay. Uninstalling an addon keeps its settings, so this is the way to start clean.

## 4.3.0

- New switch on the Shop page under Customers: Tips only, no prices. Portals, pickups, food and water are free, and whatever people trade you counts as a tip. Whispers and ads say "free, tips welcome", and your own ad line fills {price} the same way. Your prices stay saved for when you turn it off.
- With tips only, anyone who joins is ready for their portal right away. Someone in another city is picked up first. A tip gets a coin sound and a thank you, a new whisper on the Whispers page. Nobody is blocked or reported for leaving without paying.

## 4.2.3

- Mark yourself no longer leaves you running. A key you hold down while the mark is armed, like W, keeps walking and only marks you once you let go of it. Before, letting go went to the mark and your character kept moving until a reload.

## 4.2.1

- A pickup trip ends as soon as you arrive in another city. Ads, invites and chat offers go on from there right away, so you can keep selling where you are. A trip to an inn town like Gadgetzan still ends once you are back in your city.
- With Pick up people from other cities off, using a Scroll of Liminal Passage starts no trip and holds nothing back. Turning it off during a trip ends the trip.

## 4.2.0

- Pickups: turn on Shop > Group > Pick up people from other cities and keep a Scroll of Liminal Passage in your bags. Someone asking from another city or an inn town, like "port from Gadgetzan to UC", "bb to uc" or "need portal in Ratchet", gets an offer to be picked up for the new Pickup price on the Shop page, 1g to start. Your own city counts as a destination for them. About 40 towns with an inn are known by name.
- Once they are in your group, your portal key uses the scroll on them. They get a whisper that you are on your way. If the scroll fails because they are not in the inn yet, they are asked to go in, and you hear a sound when they answer. Both of you must rest in an inn or a city.
- While you are away, invites, chat offers and ads wait. Someone who whispers you is told that you are picking someone up and is invited once you are back. The window header shows whom you pick up and for how long.
- After their portal, the key leads you home: into your own portal while it is open, then with Teleport if you have the rune. The trip ends once you are back in your city.
- Someone who joins from another city while pick up is on pays the pickup price too, and the window shows where they are.
- Your ads mention pickups while you have a scroll. Turn that off on the Ads page. Your own ad line can use {pickupPrice}.
- The Earnings page counts pickups next to your portals.
- Other PortalShop mages hear about your pickup offers in every city, so a buyer gets one offer, not two.
- All new whispers can be changed or turned off on the Whispers page, in the new Pickups group.
- Chat offers that waited for an open portal go out once it closes. Before, they were never sent.

## 4.1.0

- New field on the Shop page: Reply delay. Whispers wait that many seconds before they go out, up to 10, so instant answers don't look like a bot. Invites still go out right away. It starts at 0.
- Someone who leaves your group without paying stays in the window for five minutes as "Left without paying", so you can still shift-click the X to block them.

## 4.0.2

- Levels written after the water or before "lvl" are read right: "55 lvl water", "water 55" and "food 55" are one stack of level 55 now, not three stacks without a level.
- Warlocks who invite you to sell a summon are left alone: no whisper and no invite back. Whispers about summons are no portal request, and invites from sellers are ignored for 15 minutes.
- An invite is answered two seconds later, so a whisper sent with it is read first.

## 4.0.1

- Someone who jumps through your portal without paying and leaves the group right away is blocked and reported now too. Someone who hearths away is not.

## 4.0.0

- Buyers now get your best water and food, whatever their level. Only someone who names a level or a rank, like "lvl 45 water" or "spring water", gets exactly that. No second trade for someone who wanted better water than their level.
- Your ads say which level you make: "Also selling level 55 water and food, 30s a stack." Your own ad line can use {supplies} for that.
- Whispers name the water and food with its level, like "a stack of Crystal Water (level 55)". So does the offer to people asking in chat.
- The trade line tells you when a buyer is below the level of the water or food in the trade.
- People asking in chat now get one whisper with your offer and are invited once they answer with "inv", "yes" or the city. Nobody is invited unasked anymore. Turn on Shop > Customers > Invite people asking near you right away to invite people in say, yell and General at once, like before.
- Someone from chat who is already in a group is no longer invited again and again. They most likely got a portal from another mage and are dropped. Someone who whispered you is still waited for.
- Someone who declined your invite gets no offer or invite from chat for 30 minutes. A whisper from them works as always.
- Requests that name another seller, like "Kon can you port me", are left alone. Other sellers are known from their ads for 15 minutes.
- Chat is read better: "anyone selling port to uc?" and "who sells ports" are requests now, and group searches like "lfm deadmines, need port to org" are not.
- A line posted in two channels at once is read once.
- A portal you open without anyone having paid for it is a gift. Nobody who takes it is blocked or reported anymore.
- The "Please leave the group" whisper to someone in another city can be turned off on the Whispers page.
- The log keeps 300 lines and says why a line was skipped, like "ignored: seller ad". The same line from the same player within ten minutes is kept once with a count. It also shows what became of each customer: joined, paid, declined, in another group, done.

## 3.4.1

- Fixed: catching someone who took your portal without paying caused an "action blocked" error. They are now removed from the group on your next key press.

## 3.4.0

- Someone who takes your portal without paying is now blocked, and the window tells you. Click the note to undo it.
- Scam reports: five minutes after such a block, other PortalShop mages in the hidden channel and your guild hear about it. On the Blocked players page you can report your own blocks too.
- Players other mages reported get a red mark in your window, with who reported them and why, and a whisper to trade you before the invite. Nobody is blocked for a report alone, and only first-hand reports are passed on.
- The Blocked players page shows why and when you blocked someone, and lists the players others reported with a Block button.
- Two new switches under Shop > Other mages: Share scam reports with other mages, and Reported players pay before the invite. Both start on.
- New whisper on the Whispers page: Pay first.

## 3.3.0

- New option, Shop > Customers: Only invite, send no whispers. One switch turns off every whisper PortalShop sends, the price and short payments too, and people still get invited. Your texts on the Whispers page stay as they are.

## 3.2.0

- Portals that cost no rune, with legacy points or a talent, are noticed after the first one. Then there are no rune warnings, no "out of runes" whisper and no rune count in the window. Shop > Runes has a switch for it too.
- New option, Shop > Group: Pick up people from other cities. For teleport scrolls or summons. Nobody is removed for joining from another zone, the window tells you where they are, and routes that start in another city are taken.
- Whispers now say "I'll invite you" instead of "I invite you".

## 3.1.0

- New: sell conjured food and water. Turn it on on the new Food & water page. Whispers like "got lvl 55 water?" and requests like "WTB mage water" in Trade become orders. Nobody gets invited for them.
- When a buyer trades you, the best water and food their level can use goes into the trade from your bags. You still click Accept. Turn that off on the same page if you'd rather put it in yourself.
- Buyers can name what they want, like "crystal water", "sweet rolls" or "lvl 45 water", and they get exactly that rank, never a lower one. Whispers, the trade line and the window name the water and food they get. If they ask for more than you can make, the whisper says it's your best.
- Changed their mind while the trade is open? A new whisper like "2 spring water" swaps the stacks in the trade, and stacks they no longer want come back out.
- No portal spell yet? With food and water on, the shop opens anyway and the ads sell only food and water.
- One price per stack of 20, 30s to start. The trade line shows what's in the trade and whether the gold covers it. Anything over is a tip.
- A portal and water in one trade are split: the water is paid first, the rest goes to the portal. If it's not enough for the portal, they get the usual whisper for the rest.
- No water of the right rank in your bags? A button with that water shows up next to your portals at the top of the window. Click it to conjure exactly the rank the buyer can use, and new stacks go right into the open trade. The number on it is how many stacks are still missing.
- Orders get their own row in the window with what they want. The top of the window counts the best water and food you carry.
- Food and water sales show on the Earnings page with their own share. Portal counts stay portals only.
- Four new whispers for food and water on the Whispers page. Your ads mention food and water too, which you can switch off, and your own ad line can use {supplyPrice}.
- The Food & water page warns you if another addon that fills trades is loaded, so nothing goes in twice.

## 3.0.2

- The zone around your city now counts as your city, so customers in Tirisfal Glades are no longer turned away while you're in Undercity. The same goes for Durotar and Orgrimmar, Elwynn Forest and Stormwind, and the others.

## 3.0.1

- Customers in Undercity are no longer turned away as being in Tirisfal Glades. Someone you can see, or who stands inside your city, always counts as being in your city.

## 3.0.0

- New look. The window is darker and calmer, the portal button shows the city icon of the portal you open next, and a row of your portals at the top shows how many wait for each. Click one to open that portal.
- Customers show in their class colour, and the window tells how long the shop has been open. Flip the switch in the top row to open or close it.
- Options, Earnings and the log are now pages of one window with a list on the left. The buttons in the PortalShop window, `/ps earnings`, `/ps log` and the minimap button open the right page.
- New page: Blocked players. See everyone you blocked and unblock them one by one.
- Reset earnings is now on the Earnings page and Clear block list on the Blocked players page. Both still need a shift-click.
- Every whisper PortalShop sends can now be rewritten on the Whispers page. Pick one to see when it goes out and what the customer gets with your price and city filled in. Write more than one line and a random one goes out each time.
- Whispers that only confirm or thank can be turned off one by one, so a sale can be a single whisper. The whisper asking for the rest of a short payment can be turned off too; the notice in the window still shows. This replaces "Whisper thanks and when the portal opens". If you had that off, thanks and the portal open whisper start off.
- The built-in whispers are shorter and plainer, and the most common ones come in two wordings.
- New option: Keep inviting people who are in a group. Turn it off and someone already in a group gets one invite and a whisper to message you once they're free. Their whisper then brings the invite at once.
- The log no longer selects everything when it opens. Select a part with the mouse, or click Select all, then press Ctrl+C.
- A line in chat after login or `/reload` tells which PortalShop version is loaded.
- The game options (Esc > Options > AddOns > PortalShop) are split into Shop, Whispers and Ads tabs.
- The Streambliss logo is now in the side list of the new window as well.
- Fixed: invites still waiting for an answer now count toward a full party, so the group becomes a raid before the next one goes out.
- Fixed: a long own ad line or whisper could be cut in the middle of a letter.

## 2.1.0

- PortalShop is now in the game options too: Esc > Options > AddOns > PortalShop. Everything from the Options panel is there, and a change in one shows up in the other.
- Broker addons like Titan Panel, ChocolateBar or ElvUI datatexts can show PortalShop: open or closed and what you made today. Click and right-click work like the minimap button.
- Mages who both use PortalShop now work together. In the same city, a customer one of you has already invited or sent an offer to is left alone by the others. A lead you only listed drops off your list when another mage takes it. While your shop is open PortalShop sits in a hidden channel for this, which never shows in your chat. Turn it off in Options > Other mages.
- You get a note in chat, once, when a PortalShop mage in your guild or in the hidden channel runs a newer version.
- Fixed: Mark yourself kept asking for the mark when the game did not tell PortalShop which mark you have.
- `/ps price` and `/ps key` now update open option panels right away.

## 2.0.0

- PortalShop now runs on Ace3. It works the same as before. Under the hood it is split into small parts, which makes
  it easier to fix and extend.
- Your settings, earnings, block list and log are moved to the new saved variables format the first time you log in.
  Keep a copy of `WTF/Account/<account>/SavedVariables/PortalShop.lua` if you want to be able to go back to 1.3.
- The minimap button is now a LibDBIcon button. It stays where you had it, and works with minimap and broker addons.
- Every text is in `Locales/enUS.lua`, ready for translations. The chat reading stays English.

## 1.3.3

- Pick the channels the ad goes to: Options > Ads > Post in opens a list of every channel you are in, with a switch each. So Trade and Trade (Local) can now be told apart, and General or a channel of your own can get the ad too.
- A pick is kept by the channel's name without the city, so Trade (Local) off stays off in every city.
- Channels you never picked keep what you had: Trade and Trade (Services) on, General off, unless you had changed them. Channels of your own start off.

## 1.3.2

- PortalShop now shows who made it: the Streambliss logo at the bottom of the window and in Options. In Options, click it to copy streambliss.cloud.

## 1.3.1

- Options fit on the screen again: two columns, 560 high instead of 1094. Customers and Group are on the left, Window and Ads on the right.
- The notes under some switches are now tooltips. An i next to the switch shows which ones have one.
- Options open to the left of the window when there is no room on the right.

## 1.3.0

- New option: pause while a portal is open. No invites, ads or offers until it closes, so nobody slips in and takes it for free. Whoever asked in the meantime is invited once it closes, people who already paid right away.
- New option: mark yourself with a raid icon once you have a group. The game only lets a key press set a mark, so your next key press marks you (that one press does nothing else), and so does the portal key.
- New option: yell the ad too. It goes out together with the Trade ad, off by default. Click the icon next to the switch to pick another one.

## 1.2.2

- Paid in full now rings a cash register. The game coin sound it used before is silent on WoW Forever.

## 1.2.1

- The line with today, hour, portals and runes fits again: today is shown without copper.
- Portal names are no longer cut off. The greyed "You are here" tile is gone, so the portals you sell get the whole row, and a name that still does not fit becomes Org, UC, TB and so on.

## 1.2.0

- New Earnings window: one bar per day of the month, with your average day marked. Click a day to see what it made, how long the shop was open, gold per hour, tips, how your gold grew through the day, where everyone went and every single portal. Open it with the chart button next to Options or /ps earnings.
- Each portal is now kept with its time, city, gold and tip, and the open time is counted per day. Days from before 1.2 show their total only.
- Hover the day chart to see each portal: time, city, gold, tip and the total so far. Click to keep it marked.
- New minimap button: click shows or hides the window, right-click opens Earnings, drag to move it. Turn it off in Options or with /ps minimap.
- /ps demo also fills the Earnings window.

## 1.1.1

- New option: invite people who ask for a portal in chat, on by default. Say, yell, General, a route that starts in your city or someone you can see is invited at once. Trade reaches every city, so there they get a whisper with your city first.
- Someone who joins from another city is told so, is not counted as a customer and is removed on your next key press.
- Naming the city after paying now gets the thank-you, or the open portal right away.
- Someone who whispers again after missing your invite gets a new one.
- Someone already in a group is invited again every 20 seconds for two minutes, so they only have to leave it. The repeated "is already in a group" lines stay out of your chat.
- A full group or raid now tells you why nobody gets invited.
- The thank-you whisper goes out right after the trade, not when you cast.
- Paying while a portal to that city is open counts as served, so no late "portal is open" whisper.
- "ogri" and "ogg" are read as Orgrimmar.
- Whispers from other mages and from people selling portals no longer start a sale.
- Trade and Trade (Services) have their own switch for ads. Turning off Trade no longer stops ads in Services.
- /ps log opens a window with the whole log selected, ready to copy with Ctrl+C.
- Portals that need no Rune of Portals (legacy points) are no longer blocked.

## 1.1.0

- New look: black window, rounded shapes, coin icons and a font of its own.
- The portal button takes the colour of the portal and names who has paid.
- Your portals sit in a row with the number of people waiting for each.
- While nothing is due, the big button shows who you are waiting for.
- Options are grouped into Customers, Group and Ads, with a preview of the next ad.
- Advertise now only shows when ads do not repeat on your key press.
- Ads go only to channels you are in, so no more "not in channel" errors.
- Another mage calling out a portal is no longer read as a customer.
- A closed shop sends nothing at all.

## 1.0.1

- Released through the CurseForge packager. Nothing changes in game.

## 1.0.0

First release.

- Answers portal requests by whisper and invites the player.
- Reads Trade, General, say and yell for requests, including routes such as "UC > OG" and "UC - TB".
- Understands long sentences, capitals, typos, corrections and "not X, Y".
- Asks back when two cities are named or the answer is unclear.
- Tracks the trade window and whispers the missing amount on a short payment.
- One button and one key for the portal that is due.
- Declines invites sent to you and invites the sender instead.
- Removes finished customers and turns a full party into a raid.
- Rotating ad lines with your city, destinations and price, or your own line.
- Earnings today, gold per hour, tips, sales per city, rune warning.
- Block list and a log of every decision.
