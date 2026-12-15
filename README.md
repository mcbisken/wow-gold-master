# GoldMaster

A gold-making addon for **WoW: Forever** (client 1.60.1, `## Interface: 16001`). It handles price scanning, deal finding,
sniping, posting, cancelling, crafting profits, sales logging, merchant chores, a farm tracker and a farm guide in one addon,
with no dependencies.

`/gold` opens the window. A panel docks next to the auction house whenever it's open.

## What it does

| Tab | What it does |
|---|---|
| **Dashboard** | Gold on all characters, this session (with gold/hour), today, last 7 days, best deals, latest sales, vendor flips at the open merchant. |
| **Scan & Deals** | Scans the whole AH (about a minute, no cooldown) and keeps 30 days of daily prices. **Market value** is the median of the daily minimums over 14 days, so one lure listing doesn't move it. Lists three kinds of deal: **vendor** flips (cheaper than a vendor pays, a sure profit; bought units are sold at your next merchant), **resale** flips (30 % under market once there are 3+ days of history) and **disenchant** (gear whose average materials are worth more). Each Buy press works down the list. |
| **Sniper** | A watch list with a max price and a quantity per item. While sniping it searches those items over and over, alerts you with a sound, a taskbar flash and an on-screen message, and the Buy button or key buys. |
| **Sell & Cancel** | Finds bag items worth listing (the AH, after its 5 % cut, must beat the vendor by 15 %). It checks each item's live price, undercuts the cheapest other seller, never goes under your floor (70 % of market by default) and never undercuts you. Commodities go up as one post, gear one per press. **Cancel scan** lists your undercut auctions where reposting still clears the floor. |
| **Crafting** | Learns your recipes when you open a profession window. Material cost is the cheaper of the AH and a vendor price you've seen. Recipes are sorted by profit after the AH cut. You can put the materials for N crafts on a shopping list, which buys up to 20 % over market. |
| **Farming** | A session tracker: looted gold plus looted items valued at your prices give a real gold/hour. Items bought at merchants, mail and the AH don't count. Sessions are saved per zone. The **farm guide** lists 16 classic farms, valued at your realm's scanned prices and ranked by your own measured gold/hour. |
| **Ledger** | Income and expenses by source (AH, mail, merchants, loot, quests, trade), a 14-day chart, gold per character, and auction sales logged from mail. **Collect gold** takes the money from the mailbox (skipping COD and GM mail). |
| **Settings** | Profit thresholds, undercut, floors, spending cap per session, merchant automation, tooltip, alerts, and the report button. |

Also included:
- **Tooltips:** AH cheapest, market value with trend, vendor price, average disenchant value, "cheaper at a vendor", craft cost.
- **At a merchant:** auto repair, junk sold, merchant prices remembered, vendor flips (this merchant sells it for less than the AH pays) printed and shown on the Dashboard.
- **Key bindings** (Options > Key Bindings > AddOns > GoldMaster): Buy, Post next, Cancel next, Scan, Sniper on/off, Toggle window.
- **Commands:** `/gold scan`, `/gold price <item>`, `/gold farm start|stop`, `/gold collect`, `/gold report`, plus `/gold deals | snipe | sell | craft | farm | ledger | settings`.

## What it can't do, and why

The game only lets a purchase, post or cancel happen from a real click or key press. Each Buy, Post or Cancel press does
exactly one of them, and the addon never buys, posts or cancels on its own. Commodities take a second press to confirm the
quoted price. Searching and scanning need no press.

Fully automatic buying would be blocked by the client and is against the game's rules.

## Install

```
powershell -ExecutionPolicy Bypass -File tools\install.ps1
```

This copies `GoldMaster\` to `C:\SPEL\World of Warcraft\_forever_\Interface\AddOns\GoldMaster`. Then type `/reload` in game.

## First run in game (please check these)

Nothing here has run in the live client yet. Everything is tested against a simulated Forever client. In game:

1. Open the AH and press **Scan** on the docked panel. It should finish in about a minute. Don't use the AH search box while it runs: any other search replaces the scan's results, and the scan stops and says so.
2. Press **Buy** on a deal. Gear should take one press. Stackables take two: buy, then confirm the quoted price.
3. **Sell > Find items to sell**, then **Post** once per item.
4. Open the mailbox after a sale: the sale should appear in the Ledger.
5. Run `/gold report` and paste the text back. It lists what worked this session, the client's API support and any errors.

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
- **Farm guide:** routes and drops are classic knowledge. No gold/hour figures are shipped; your own sessions measure them.
- **Known Forever bugs:** the AH can stop answering posts until you relog (forever-bugs #610), and GoldMaster says so after 10 s. Every post costs at least 1 silver deposit (#108).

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

Sources for Forever behaviour: Blizzard's `Blizzard_APIDocumentationGenerated` and `Blizzard_AuctionHouseUI` (Forever
branch of Gethe/wow-ui-source); the ClassicWoWCommunity/forever-bugs issues; public notes from live-tested Forever AH addons.
No code was copied from them.
