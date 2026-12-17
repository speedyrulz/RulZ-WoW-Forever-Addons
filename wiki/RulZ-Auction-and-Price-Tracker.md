# RulZ Auction and Price Tracker

Records auction house prices and shows them on item tooltips.

## Scanning

Open the auction house and press **RulZ Scan** at the top of its window, or type `/rulzah scan`. A full scan reads every auction and saves the prices.

- The game allows a full scan about once every 15 minutes. The button shows the time left.
- If it can't scan when you press it, the reason appears in chat. The button is gray only while a scan is running.
- Receiving the list can take a minute or more on a busy realm.
- Keep the auction house open until the scan has finished reading. Closing it earlier stops the scan and saves nothing.
- Auctions with only a bid and no buyout are left out.

Prices are also recorded while you browse: commodity prices from the search list, and all buyouts of an item when you open its page. You can turn this off in the settings.

## Tooltips

| Line | Shows |
| --- | --- |
| **Lowest buyout** | The cheapest buyout per item when it was last seen, and how long ago that was |
| **Market price** | The usual price: the middle of the daily values of the last 14 days. A full daily value is the price at which a quarter of the items on sale could be bought |
| **Vendor price** | What a vendor pays |

For a stack in your bags, each line is followed by the price of the whole stack. Each line can be turned off in the settings.

## The window

- Type `/rulzah` or `/rah`.
- Left-click the RulZ button on the minimap.

Type in the search box to filter the saved items, and click a column heading to sort by it.

| Column | Shows |
| --- | --- |
| **Item** | The item's name |
| **Lowest** | The lowest buyout seen |
| **Market** | The market price |
| **Margin** | How far the market price sits above the lowest buyout, such as `+35%`. `-` when either price is missing |
| **Qty** | How many were on sale when last seen |
| **Last seen** | How long ago the item's price was recorded |

Click an item to see its lowest price on each of the last 30 days; hover over a bar for that day's prices. Under the chart you also see the item's vendor price and how many times the market price is above it, and any price alert you've set.

The **Bags** button in the window does the same as `/rulzah bags`. The **Export** button does the same as `/rulzah export`, except that it only includes the items matching the search box.

Press `Esc` or the close button to hide it. Drag the window to move it; it remembers where you left it.

## Price alerts

An alert tells you in chat, once, when a price recorded for an item drops below the amount you set. It tells you again only after the price has been back at or above that amount.

| Command | What it does |
| --- | --- |
| `/rulzah alert [item link] 5g 20s` | Set an alert. Amounts like `5g`, `1g 50s`, `20s 5c` or a bare number of gold such as `1.5` work |
| `/rulzah alert 5g` | Set an alert on the item selected in the window |
| `/rulzah alert remove [item link]` | Remove an alert. Without a link, it uses the selected item |
| `/rulzah alerts` | List the alerts for this realm |

To put an item link in the command, shift-click the item in your bags or chat while the chat box is open. Alerts are kept per realm and faction, like prices.

## Bag value

`/rulzah bags` adds up what the items in your bags would fetch at the auction house, using the market price where one is saved and otherwise the lowest buyout. It also shows what a vendor would pay for the same items and lists your 5 most valuable stacks. Soulbound items can't be sold at the auction house, so they are left out, and items with no saved price aren't counted. If some item data was still loading, run it again.

## Exporting prices

`/rulzah export` opens a window with the saved prices for this realm as CSV text. Press `Ctrl+C` to copy it, then paste it into a spreadsheet or a file. It uses the window's sort and includes every saved item, and holds at most 3,000. The **Export** button in the window includes only the items matching its search box. The columns are `item_id`, `key`, `name`, `lowest_copper`, `market_copper`, `quantity` and `last_seen_unix`.

## What is saved

Prices are kept per realm and faction, and shared by all your characters there. History goes back 30 days; the last known price stays after that. Weapons and armor with a random suffix ("of the Bear") are saved separately from each other.

## Commands

| Command | What it does |
| --- | --- |
| `/rulzah` | Show or hide the window |
| `/rulzah scan` | Start a full scan (the auction house must be open) |
| `/rulzah bags` | Show what the items in your bags would fetch at the auction house |
| `/rulzah export` | Show the saved prices as text you can copy |
| `/rulzah alert ...`, `/rulzah alerts` | Set, remove and list price alerts (see above) |
| `/rulzah status` | Show in chat what scanning depends on: whether the auction house counts as open, the realm and the time until the next scan |
| `/rulzah minimap` | Show or hide the minimap button (`/rulzah minimap show` or `hide` to choose) |
| `/rulzah reset` | Move the window back to its starting place |
| `/rulzah config` | Open the settings page |
| `/rulzah help` | List the commands |

`/rah` works the same as `/rulzah`.

## Settings

Right-click the minimap button, or go to **Options > AddOns > RulZ Auction and Price Tracker**: show or hide the window and the minimap button, choose the tooltip lines, record prices while browsing, scan when the auction house opens (off by default), and change the window size.
