<p align="center">
  <img src="src/renderer/src/assets/logo.png" alt="RulZ" width="420">
</p>

# RulZ WoW Forever Addons

Addons for World of Warcraft: Forever, with a Windows installer that finds your game and installs an addon in one
click.

| Addon | What it does |
| --- | --- |
| [RulZ Level Up Tracker](addons/RulZLevelUpTracker) | Estimates the time to your next level, and to the level cap, from the rate you earn XP |
| [RulZ Equipment Tracker](addons/RulZEquipmentTracker) | Shows the item level and stats in every gear slot, marks what to upgrade next, and warns about missing enchants and worn gear |
| [RulZ Auction and Price Tracker](addons/RulZAuctionPriceTracker) | Scans the auction house and shows lowest, market and vendor prices on item tooltips, with 30 days of history |

Guides, commands and troubleshooting are on the [wiki](https://github.com/speedyrulz/RulZ-WoW-Forever-Addons/wiki).

## Install

1. Download `RulZ-WoW-Forever-Addons-Installer-<version>.exe` from the
   [latest release](https://github.com/speedyrulz/RulZ-WoW-Forever-Addons/releases/latest) and run it. There's no
   setup.
2. Check that it found your **WoW Forever folder**. If not, press **Change folder** and pick your `World of Warcraft`
   folder or the `_forever_` folder inside it.
3. Press **Install** on the addon you want.
4. If WoW is open, close it and start it again.

The installer can also update and uninstall addons, look on GitHub for newer addon versions (**Check for updates**),
and start the game. Your saved addon data is never touched. See the wiki's
[Installer page](https://github.com/speedyrulz/RulZ-WoW-Forever-Addons/wiki/Installer) for details.

Windows may warn about the installer because it isn't code-signed.

## Run from source

Needs [Node.js](https://nodejs.org) 22 or newer.

```bat
install.bat
run.bat
```

| Command | What it does |
| --- | --- |
| `run.bat dev` | Start with hot reload |
| `npm test` | Run the installer tests |
| `npm run typecheck` | Check the types |
| `npm run build:win` | Build the installer `.exe` into `dist` |
| `luacheck addons` | Lint the addons' Lua (needs [luacheck](https://github.com/lunarmodules/luacheck)) |
| `lua5.1 tests/lua/run.lua` | Run the addon tests (needs Lua 5.1, from the repository root) |

To add an addon or learn how releases work, see the wiki's
[Developer Guide](https://github.com/speedyrulz/RulZ-WoW-Forever-Addons/wiki/Developer-Guide).

## License

MIT, except the RulZ name and logo: see [LOGO-NOTICE.md](LOGO-NOTICE.md).
