# GoldMaster

A gold-making addon for **WoW: Forever** (client 1.60.1, `## Interface: 16001`). It handles price scanning, deal finding,
sniping, posting, cancelling, crafting profits, a price outlook (what might get more expensive, and why), sales logging,
merchant chores, a farm tracker with gold per hour, a sourced farm guide, a price lookup with 30-day charts and the value
of what's in your bags and bank, in one addon with no dependencies.

`/gold` (or the coin on the minimap) opens the window. A panel docks next to the auction house whenever it's open.

## What it does

| Tab | What it does |
|---|---|
| **Dashboard** | Cards for gold on all characters (and net worth), items in bags and bank, this session with gold/hour, today and the last 7 days; a gold goal progress bar; best deals, latest sales, vendor flips at the open merchant and the most valuable things you own. |
| **Scan & Deals** | Scans the whole AH (about a minute, no cooldown) and keeps 30 days of daily prices. **Market value** is the median of the daily minimums over 14 days, so one lure listing doesn't move it. Lists three kinds of deal: **vendor** flips (cheaper than a vendor pays, a sure profit; bought units are sold at your next merchant), **resale** flips (30 % under market once there are 3+ days of history) and **disenchant** (gear whose average materials are worth more). Each Buy press works down the list. |
| **Sniper** | A watch list with a max price and a quantity per item. While sniping it searches those items over and over, alerts you with a sound, a taskbar flash and an on-screen message, and the Buy button or key buys. |
| **Sell & Cancel** | Finds bag items worth listing (the AH, after its 5 % cut, must beat the vendor by 15 %). It checks each item's live price, undercuts the cheapest other seller, never goes under your floor (70 % of market by default) and never undercuts you. Commodities go up as one post, gear one per press. **Cancel scan** lists your undercut auctions where reposting still clears the floor. |
| **Crafting** | Learns your recipes when you open a profession window. Material cost is the cheaper of the AH and a vendor price you've seen. Recipes are sorted by profit after the AH cut. You can put the materials for N crafts on a shopping list, which buys up to 20 % over market. |
| **Price outlook** | Items that **might** get more expensive, each with its reasons, from things the addon can check: **craft demand** (a reagent of a recipe whose product sells for more than its materials: your learned recipes on any character, plus 19 raid-consumable recipes as Wowhead's Forever database lists them until you've learned them; stronger when the product is rising and the reagent hasn't followed), **cheap** against its own 30-day level, **supply down** against the usual number on sale, **rising**, **weekday dips** (14+ days of scans), **events** (Darkmoon Faire turn-ins and Winter Veil, dates from the in-game calendar, else the published holiday table), **raid consumables**, and a dated **tracker outlook** (warcraftmaps.com, one EU realm, 14 Dec 2026, expires 11 Jan 2027). Warnings count against an item: falling, a tracker expecting a fall, or a **vendor that sells it at a fixed price** (Black Lotus and Arcane Crystal reportedly 50g from Mister Graphed). Click a row to buy up to N units near today's cheapest price; **investments** are tracked with their cost, and sales logged from mail close them. The AH panel's **Rise** tab lists them too. |
| **Farming** | A session tracker: looted gold plus looted items valued at your prices give a real gold/hour, shown live in a small overlay. Pick a farm in the guide before starting and the session counts for that farm. The **farm guide** has 44 farms for Forever in tabs: **Mob kills**, **Skinning**, **Gathering** (Herbalism, Mining, Fishing), **Dungeons**, **Levelling** (under level 50) and **Weekly** cooldowns, each with its count; a farm that fits two tabs (turtles you kill and skin) is in both, and the Type column names the profession. Each one shows three numbers kept apart: **Guides** (the gold/hour range public guides quote; the tooltip lists every figure with its source, date and whether it was timed, player-reported, modelled or just claimed; grey means only bare claims), **Your prices** (drop chance x kills per hour x your realm's prices, where a guide gives the drop data) and **You** (your own sessions). |
| **Ledger** | Income and expenses by source (AH, mail, merchants, loot, quests, trade), a 14-day chart, gold per character, and auction sales logged from mail. **Collect gold** takes the money from the mailbox (skipping COD and GM mail). |
| **Prices** | Every item in the price database, searchable by name and sortable by market value, trend or supply. Click one for its details: what it's worth to you, 30 days of lowest prices and units on sale as bar charts (hover a bar for the day), how many you own, and buttons to snipe it at 70 % or print it in chat. Shift+click an item into the search box to jump to it. |
| **Settings** | Profit thresholds, undercut, floors, spending cap per session, merchant automation, tooltip, alerts, and the report button. |

Also included:
- **Minimap button:** click opens the window, Shift+click the Prices tab, right-click starts or stops a farm session, drag moves it. Its tooltip shows gold, items, the goal, deals and the farm session. It's also in the addon compartment, and can be hidden in Settings.
- **Bag and bank value:** bags are read whenever they change and the bank whenever you open it, for every character on the realm. Items count at what they're worth to you (the best of the AH after its cut, a vendor, or disenchanting); soulbound items count their vendor price only.
- **Tooltips:** AH cheapest, market value with trend, vendor price, average disenchant value, "cheaper at a vendor", craft cost, "might rise", and how many you own (bags, bank, alts).
- **At a merchant:** auto repair, junk sold, merchant prices remembered, vendor flips (this merchant sells it for less than the AH pays) printed and shown on the Dashboard.
- **Auction house panel:** docks to the right of the AH. Scan with a progress bar, what you spent and posted this session, and four tabs, each with its list, its tools and one big button that says what the next press does: **Buy** (deals from the last scan; click a row to buy it next, right-click to skip; best deal, sniper, shopping list), **Sell** (the post queue; click a row to post it next; skip, auction duration), **Cancel** (your undercut auctions; click one to cancel it next) and **Rise** (the price outlook). A tab turns green when its button has something to do while you're on another tab. The `-` button folds the panel up; it remembers the open tab.
- **Key bindings** (Options > Key Bindings > AddOns > GoldMaster): Buy, Post next, Cancel next, Scan, Sniper on/off, Toggle window.
- **Commands:** `/gold scan`, `/gold price <item>`, `/gold prices <item>` (opens it in the Prices tab), `/gold goal <gold>`, `/gold farm start|stop`, `/gold collect`, `/gold report`, plus `/gold deals | snipe | sell | craft | outlook | farm | ledger | prices | settings`.
- **Window:** sidebar with an icon per tab and live status (scan age, auction house, sniper, farm gold/hour), sortable tables with a scrollbar, and a window size setting (60-150 %).

## Where the farm figures come from

The guide quotes these pages (December 2026). Several sell gold or boosts, and their ranges run high: the same Dire Maul
East route is 55-85 g/h on one and 95-145 g/h on another. wowbis.app and wowforever.vi.ki label or credit each figure,
so they're the most useful. Your own measured number beats all of them.

| Source | Checked | Notes |
|---|---|---|
| [wowbis.app](https://wowbis.app/guides/wow-forever-gold-farming/) | 14 Dec 2026 | marks every figure timed or modelled |
| [wowforever.vi.ki](https://wowforever.vi.ki/gold-guide) | 13 Dec 2026 | credits each figure to a player and date |
| [gamingcy.com](https://gamingcy.com/blog/wow-forever-gold-per-hour) | 9 Dec 2026 | ranges collected from other guides |
| [conquestcapped.com](https://conquestcapped.com/guides/wow-forever/wow-forever-gold-farming/) | 7 Dec 2026 | per-kill values from an EU scan |
| [lfcarry.com](https://lfcarry.com/guides/wow-forever-gold-economy) | 7 Dec 2026 | no method given |
| [boostingqu.com](https://boostingqu.com/blog/wow-forever-gold-farming-guide) | 23 Nov 2026 | highest figures, no method or dates |

Left out because hotfixes killed them: Blackmaw Hold Devotee pulls (0 gold since 16 Nov) and Zul'Farrak graveyard zombies.
Hotfixes since then (dungeon entries capped at 5 an hour from 20 Nov, enemies hitting 20% harder from 1 Dec, the Dire Maul
North tribute limited to players present from 7 Dec, Hunter nerfs on 4 Dec) mean older figures can be high.

Price-outlook sources: [warcraftmaps.com price outlook](https://warcraftmaps.com/auction-house/price-outlook) (forecast
list), [talentsforever.com calendar](https://talentsforever.com/wow-forever-calendar) (fallback holiday dates),
[lfcarry.com](https://lfcarry.com/guides/wow-forever-gold-economy) and conquestcapped.com (the Black Lotus / Arcane Crystal
vendor), [Wowhead's Forever database](https://www.wowhead.com/forever) (item names and the consumable recipes: Forever
changed several, e.g. flasks take 20 + 6 herbs and Elixir of Giants is Elixir of Greater Strength). A recipe you've
learned replaces the listed one. The event item lists are classic knowledge.

## What it can't do, and why

The game only lets a purchase, post or cancel happen from a real click or key press. Each Buy, Post or Cancel press does
exactly one of them, and the addon never buys, posts or cancels on its own. Commodities take a second press to confirm the
quoted price. Searching and scanning need no press.

Fully automatic buying would be blocked by the client and is against the game's rules.

## Install

**From the release zip:** download `GoldMaster-<version>.zip` from the repository's Releases page and unzip it into
`World of Warcraft\_forever_\Interface\AddOns\`, so that you get `AddOns\GoldMaster\GoldMaster.toc`. Restart the game or
type `/reload`.

(GitHub's green "Code > Download ZIP" button gives the whole repository instead, with tests and tools. If you use it,
copy only its `GoldMaster` folder into `AddOns`.)

**From a clone:**

```
powershell -ExecutionPolicy Bypass -File tools\install.ps1
```

This copies `GoldMaster\` to `C:\SPEL\World of Warcraft\_forever_\Interface\AddOns\GoldMaster`. Then type `/reload` in game.

## First run in game (please check these)

Nothing here has run in the live client yet. Everything is tested against a simulated Forever client. In game:

1. Open the AH and press **Scan** on the docked panel. It should finish in about a minute. Don't use the AH search box while it runs: any other search replaces the scan's results, and the scan stops and says so.
2. Scan once a day: the price outlook's "cheap", "supply" and "weekday" reasons need days of history.
3. Press **Buy** on a deal. Gear should take one press. Stackables take two: buy, then confirm the quoted price.
4. **Sell > Find items to sell**, then **Post** once per item.
5. Pick a farm in the Farming tab, start a session, and check the overlay's gold per hour.
6. Open your bank once: the Dashboard's "Items, bags + bank" card and the tooltips' "You own" line should include it.
7. Open the mailbox after a sale: the sale should appear in the Ledger.
8. Run `/gold report` and paste the text back. It lists what worked this session, the client's API support and any errors.

### Unverified in the live client

- **Scan:** the empty browse query plus paging, at Forever's page size and speed. The scan throws away an answer of fewer than 20 results (throttling), so a nearly empty real AH would also be thrown away.
- **Click order:** the protected call is the first thing in every click. A live-tested Forever addon found Forever blocks a purchase that comes after other addon work in the same click. The tests enforce this, but the real rule is the client's.
- **Commodity confirm:** `ConfirmCommoditiesPurchase` is always done on a press, even though the docs don't mark it restricted.
- **Copper prices:** `C_AuctionHouse.SupportsCopperValues()` decides whether prices round to whole silver. Which way Forever answers is unknown.
- **Price fields:** a gear search row's `buyoutAmount` is taken as the price of one auction, with rows grouping identical auctions (as the default UI and a live-tested Forever sniper treat it). Owned auctions' `buyoutAmount` is taken as the price per unit.
- **Disenchant deals:** shown only on characters with Enchanting (skill line 333 from `GetProfessions`).
- **Selling junk:** `C_MerchantFrame.SellAllJunkItems` from an addon, and `C_Container.UseContainerItem` to sell vendor-deal purchases at a merchant.
- **Mail invoices:** `GetInboxInvoiceInfo` on unopened mail. TSM-style addons use it this way.
- **Disenchant table:** the classic table, with one Forever correction (epics give one Nexus Crystal). Other bands may differ a little.
- **Name indexing:** after each scan (and 10 s after login) the addon asks the client for the names of every item in the price database, 100 every half second, to find Forever-only items by name. Watch for client stutter on a large database.
- **Farm and outlook item IDs:** items are stored as ID plus name (all checked on Wowhead's Forever database). If an ID is another item in game, the addon looks it up by name and lists the mismatch in `/gold report`; Forever-only items (Fel Hide, ...) are found by name once a scan has seen them. The report lists any not seen yet.
- **Calendar:** holiday dates come from `C_Calendar` (read without changing the month the calendar shows). If it doesn't answer, or answers with no holidays, the published dates are used.
- **Event demand:** the Darkmoon Faire turn-ins and the Winter Veil cookie are classic; check Forever's Faire before stocking up.
- **Bank containers:** the bank is read from the containers `Enum.BagIndex` names (Bank, bank bags, character bank tabs, reagent bank), or the classic -1 and the seven bags after yours when the client has no `Enum.BagIndex`. `/gold report` lists which ones were tried and whether anything was read.
- **Textures:** the sidebar, cards and minimap button use classic icon paths and `Interface\Buttons\UI-SortArrow`. A missing one only shows as an empty square.
- **Known Forever bugs:** the AH can stop answering posts until you relog (forever-bugs #610), and GoldMaster says so after 10 s. The minimum deposit was 1 silver (#108); lfcarry reports it was lowered to 1 copper on 17-18 Nov.

## Development

```
pip install lupa
python tests/run_tests.py
```

The tests run the addon in Lua 5.1 against `tests/wowmock.lua`, a simulated Forever client with an auction house, bags,
mail, merchant and profession window. The mock is strict in four ways:
- A restricted AH call raises unless it's made inside a simulated click, as the first game call, and once per click.
- Every global, `C_` function and event the addon touches is checked against the Forever client's lists in `tests/data`, both at runtime and by a static scan of every source file (so untested code paths are checked too). The API lists come from [forever-addon-kit](https://github.com/Thunderz96/forever-addon-kit) (MIT) and the event names from the Forever branch of the UI source.
- Errors are reported, whether they surface directly or are caught inside the addon.
- Unintended global writes are reported.

Widget methods the mock doesn't model are no-ops; `GM_DUMP_METHODS=1 python tests/run_tests.py` lists them, so new ones can
be checked against the client's widget API by hand.

Sources for Forever behaviour: Blizzard's `Blizzard_APIDocumentationGenerated` and `Blizzard_AuctionHouseUI` (Forever
branch of Gethe/wow-ui-source); the ClassicWoWCommunity/forever-bugs issues; public notes from live-tested Forever AH addons.
No code was copied from them.
