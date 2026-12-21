# PortalShop

A WoW addon for mages who sell portals. It answers people who want a port, invites them, watches the trade
for the gold and puts the right portal on one button. You accept the trade and press it.

Made for World of Warcraft: Forever (interface 16001), English client. That's the only one it's tested on.

![PortalShop window and options](docs/screenshots/window-and-options.png)

## What it does

Whispers get answered. "port org pls", "uc", "need to go to Thunder Bluff", typos and all caps too. The
reply has your price in it and the invite goes out right away.

It reads Trade, General, say, yell and the other channels you're in. Every line gets points: a port word,
"mage", a city, "wtb", "lf" or "need", "pls", a question mark, "tip". Ads, group searches, dungeons, thank
yous and small talk about the zeppelin or the trainer count against it. A clear ask like "WTB port to UC",
"LF mage UC", "uc port?" or "UC > OG" is invited right away, with a whisper that has your price and asks
where to if they named no city. An unsure one like "port" or "lf mage" gets one whisper with your offer, or
the invite right away if they're near you. Once they answer with "inv", "yes" or the city, the invite goes
out. Ads of other sellers are skipped, and so is a request that names one of them, like "Kon can you port
me". If the route starts in a city you're not in, it's ignored, unless you sell pickups. Someone invited
from another city gets a whisper that you're elsewhere and is taken off the list, or offered a pickup if
you sell them.

Pick where it reads with "Watch in" on the Shop page. Say, yell and each of your channels has its own
switch, kept by name. Turn off a Trade that every city shares if you don't want requests from elsewhere.
Point at someone who asked in chat and the tooltip shows what they wrote and in which channel, so you can
check it really was a request.

Requests for lockpicking, lockboxes or enchants are skipped. Add your own words on the Chat page, one per
line, like "water" if you can't make the water people ask for. Anyone new whose request has one of them is
skipped, and the log says which word did it. Customers you already have are never skipped for it.

Other PortalShop mages in your city don't hold you back. Every mage answers at once, and the fastest
gets the customer.

It sells outside cities too, in a town like Gadgetzan or the Crossroads or at a raid entrance. Ads and
whispers then name the spot you stand in, not its zone, and a request like "port from Gadgetzan to UC"
counts as yours while you're there. Trade is only in cities, so out there your ads go to General when
none of your picked channels is around. Someone who joins from elsewhere in your zone, out of sight, is
asked to come over to you and stays in the group.

Pickups take you to people in other cities and in inn towns like Gadgetzan or Booty Bay. Turn on "Pick up
people from other cities" and keep a Scroll of Liminal Passage in your bags. They get your pickup price
and a whisper to wait in the inn, and the invite right away when they asked clearly. Once they are in your
group, your key uses the scroll on them. They trade you there and you open their portal. In a city you
simply keep selling from there: ads, invites and offers go on as soon as you arrive. From an inn town the
key leads you home again, through your own portal or with Teleport, and invites, offers and ads wait until
you're back.

No scroll? Then your own Teleport does it for the cities you can teleport to, with a Rune of Teleportation
in your bags. They get a whisper to stay in their city, your key teleports you there, and they come over to
you. Towns still need a scroll. Your ad names the cities you teleport to.

Someone who asks for the city you're standing in must be somewhere else. With pickups on that is a pickup
too: they get your pickup price and the invite, and once they join PortalShop sees where they are and tells
them what to do. If you can't get there, they are told so and taken off the list.

The window shows what's in the trade and whether it's enough. Short payments get a whisper with what's
missing, and anything over your price is counted as a tip.

Rather let people tip what they like? Turn on "Tips only, no prices". Portals, pickups, food and water are
free then, and whispers and ads say "free, tips welcome". Anyone who joins is ready for their portal right
away, a tip gets a thank you, and nobody is blocked or reported for not paying. Your prices stay saved.

Once someone has paid, the button switches to their portal. Click it or press the key you bound. Your
portals sit in a row above the customer list with how many people wait for each, and a click on one opens
that portal.

Finished customers get removed, a full party becomes a raid, and when someone invites you it declines and
invites them instead. Someone who whispered you and is already in a group gets invited again for two
minutes, or, with "Keep inviting people who are in a group" off, once and a whisper to message you when
they're free. Someone from chat who is already in a group most likely got a portal elsewhere and is left
alone, and so is someone who declined your invite, for 30 minutes.

Every whisper it sends can be rewritten on the Whispers page, where you also see what the customer gets
with your price and city filled in. Write more than one line and a random one goes out each time. Every
whisper can be turned off. The ones customers rely on, like the offer or the one asking where to, say so
next to the switch. With the offer whisper off, unsure asks from chat are only listed in your window.

![Whispers page](docs/screenshots/whispers.png)

Three ad lines rotate with your city, destinations and price filled in. You can also write your own.

It sells conjured food and water too, once you turn that on. Your ads say which level you make.
"got lvl 55 water?" or "WTB mage water" becomes an order without an invite, and the whisper names the
water and food they get. When they trade you, your best water and food goes in from your bags, or the
level they named, at one price per stack of 20. If they are below the level of that water, the trade
line tells you. A portal and water in one trade are split, the water first. If you're out of that rank,
a button with that water or food shows up next to your portals. Click it to conjure it, and the new
stacks go straight into the trade. A mage without portals yet can open the shop for food and water alone.
Sell only water or only food with the Water and Food switches: the other one is skipped, and your ads
leave it out.

Someone who takes your portal without paying is blocked, and the window tells you so. Click the note to
undo it. Five minutes later the report goes to other PortalShop mages. If they whisper you again, they
hear once a day what they owe. When they trade you your price, the block and the report are lifted.

Reports from other mages work by trust. A mage you trust is in your guild, or you saw their shop open on
three different days. A player a trusted mage caught taking a portal unpaid, or two trusted mages
reported, is blocked for you too: no answer, no invite, and once a day a whisper why. Everyone else other
mages reported gets a mark in your window and a whisper to trade you before the invite. A report runs out
after 30 days, and reports from someone the game shows as another class count for nothing.

The Blocked players page lists your own blocks with why and when, the players the network blocked, the
players who only pay first, and how many PortalShop mages you saw this month. Unblock someone the network
blocked and they are free for you, and every mage who reported them gets a strike. With two strikes in 30
days a mage's reports no longer count for you.

It keeps count of gold today, gold per hour, ports sold, tips, sales per city and runes left. The Earnings
page has a bar for every day of the month. Click a day and you get its total, how long you were open,
gold per hour, tips, how your gold went up over the day, where everyone went and every single portal.

It remembers your customers: how often each one came, what they paid and tipped, and if they ever left
before paying. Point at someone in the window to see it. From the third portal on they count as a regular
and get a blue dot. The Earnings page shows who bought each portal and how many came from regulars.

Close the shop and you get a receipt for that shift: portals per city, pickups, food and water, the total,
tips, gold per hour, how many customers were new or came back, and who tipped most. Turn it off under
Window on the Shop page. `/pshop receipt` shows it again.

Sales, regulars coming back and anyone who takes a portal without paying float up over the window like
combat text. Turn it off under Window on the Shop page.

After an update, the What's new window shows the changelog once, with the new versions marked. `/pshop new`
brings it back.

It only offers portals your character knows, and never one to the city you're standing in, unless you
pick them up.

Options, Earnings, the log and the block list share one window with a list of pages on the left. Open it
with the buttons at the top of the PortalShop window.

![Earnings window next to the PortalShop window](docs/screenshots/window-and-earnings.png)

## Getting started

1. Type `/pshop` to open the window.
2. Flip the switch in the top row to open the shop. While it's closed nothing gets answered, and it starts
   closed after every login.
3. Wait for someone to whisper you. Your ad goes out on your next key press, or click Post now at the
   bottom of the window if you turned that off.
4. Accept the trade and click the big button when it lights up.

## What you still have to do

The game won't let any addon cast the portal, accept a trade, post in Trade or General, or remove someone
from the group without a real click or key press. So the portal is on one button and one key, and a due
ad or the removal of finished customers goes out on your next key press.

Conjuring needs a click too, so a missing rank gets its own button in the window, like a portal.

## Commands

| Command | Does |
| --- | --- |
| `/pshop` | show or hide the window |
| `/pshop open`, `/pshop close` | start or stop answering requests |
| `/pshop price 40` | price in silver, also `1g 20s` |
| `/pshop key F5`, `/pshop key none` | key for the portal button |
| `/pshop block Name`, `/pshop unblock Name` | block list |
| `/pshop earnings` | earnings page, day by day |
| `/pshop stats` | earnings in chat |
| `/pshop minimap` | show or hide the minimap button |
| `/pshop log` | the last messages and what was done with each |
| `/pshop setup` | the first steps again: price, key, food and water, pickups, mark |
| `/pshop receipt` | the receipt of your last shift |
| `/pshop new` | what is new in this version |
| `/pshop reset yes` | every setting back to the start, earnings and block list stay |

`/portalshop` does the same as `/pshop`. Up to 4.13.0 the command was `/ps`, which other addons use too.

On a fresh install a short setup walks you through your price, your key, food and water, pickups and your
mark. Uninstalling an addon keeps its settings, so if yours got mixed up, use "Reset settings" at the
bottom of the Shop page (shift-click) or `/pshop reset yes`. Window spots stay, and the setup starts again.

Everything else is under Options in the window, and in the game options under AddOns > PortalShop.

## Good to know

"Invite people who ask in chat right away" is on by default. It only invites people who clearly asked for a
portal. "Whisper an offer to people asking in chat" is on by default too. It sends one whisper to the
unsure ones, at most once every 30 minutes per player, and invites them once they answer. Turn chat invites
off and everyone asking in chat gets the offer first. Turn both off and people asking in chat only show up
in your window. If you turned the offers off before, chat invites start off for you too.

Ads can go out every 30 seconds at the fastest. Two or three minutes is nicer for everyone in the channel.

It only reads English, and it knows which city you're in by the English name. On a Brazilian Portuguese
client the window, options and tooltips are in Portuguese. Whispers and ads stay the way you wrote them.

While you're online PortalShop sits in a hidden channel, PortalShopSync, to talk to other PortalShop
mages, with the shop open or closed. It sends your PortalShop version, your faction, the layer you're on,
the city you're in, whether your shop is open and whether you share blocks. Once after login it also tells
your guild which version you run, so you hear about updates. Players you report for not paying go to that
channel and your guild, with the reason, the city and the time.

The channel only reaches mages on your layer. Right after login PortalShop asks it for the reports you
missed, and one mage there answers for everyone. To reach the other layers, one mage per channel is picked
each hour. Every few minutes that mage asks a few mages of your faction on other layers what they know, by
hidden addon message, and passes anything new on to its own channel. Along with the reports, the mages
swap the names of other PortalShop mages they know and where they last saw them, so the network finds the
other layers by itself. Mages of the other faction are never asked. If one of them is offline, the game's
"No player named" line is hidden, and that mage is left alone for an hour, then longer each time.

A report passed on from another mage only blocks if you trust both the mage who made it and the one who
passed it on. Nothing else is sent, and nothing of it shows in public chat. Please keep it on: the more
mages share, the fewer freeloaders get a free portal. To keep someone off it for yourself, unblock them.

If you want no part in it, turn off Share blocks with other PortalShop mages on the Shop page. Reports
from other mages then count for nothing for you, your own catches stay with you, and you neither ask nor
answer other mages. A report you shared before is still taken back when you unblock that player.

`/pshop log` keeps the last 300 messages it looked at, what it decided and why, and what became of each
customer: joined, paid, declined, in another group. The same line from the same player within ten
minutes is kept once with a count, so other sellers' ads don't push everything else out. It stays in your
saved variables, nothing leaves your computer.

## Found a bug?

Say what the player wrote and what PortalShop did. `/pshop log` shows both.

## Development

PortalShop is built on Ace3 (AceAddon, AceDB, AceEvent, AceTimer, AceConsole, AceLocale, AceConfig, AceComm,
AceSerializer) with LibDataBroker and LibDBIcon for the broker feed and the minimap button. The libraries are
embedded in `Libs/`.

The code is split into layers. Each layer only uses the ones above it in this list:

| Folder | Holds |
| --- | --- |
| `Core/` | the addon object, saved variables and their migration, WoW API wrappers, change messages |
| `Domain/` | plain Lua with no frames or events: portals, chat parser, money, text templates, earnings math |
| `Features/` | the shop itself: session, customers, group, chat, trade, ads, messages, log, demo |
| `UI/` | windows and widgets. They redraw when `PORTALSHOP_CHANGED` is sent |
| `Locales/` | every text a player sees |

- `node tools/locale.js` writes `Locales/enUS.lua` from every `L["..."]` in the code. Run it after adding a text.
- `luacheck .` checks the code against `.luacheckrc`.
- `node tools/icons.js` draws the icon sheet `media/icons.tga`.
- `tools/package.ps1 -Version 1.0.0` builds the zip into `dist/`. Pushing a tag like `v1.0.1` releases
  through the CurseForge packager, which reads `.pkgmeta`.

## Credits

The font is [Barlow Semi Condensed](https://github.com/jpt/barlow) by Jeremy Tribby, under the SIL Open Font License 1.1 (`fonts/OFL.txt`).

The paid sound is [Cash Register Purchase](https://freesound.org/people/Zott820/sounds/209578/) by Zott820, released under CC0, shortened.

## Who made this

PortalShop is free. It's made by the team behind [Streambliss](https://streambliss.cloud), a clip recorder
for games: press a key and your last moments are saved, ready to share.
