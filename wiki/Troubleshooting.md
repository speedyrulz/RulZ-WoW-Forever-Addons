# Troubleshooting

## Installer

### Windows warns about the installer

The installer isn't code-signed, so Windows may show a warning. To run it anyway, choose **More info**, then **Run anyway**.

Only do this with a file downloaded from this repo's [releases page](https://github.com/speedyrulz/RulZ-WoW-Forever-Addons/releases).

### It can't find my game

Press **Change folder** and pick your `World of Warcraft` folder or the `_forever_` folder inside it.

### It says my folder is wrong

The folder has to be a WoW Forever install. It needs `Wow.exe` and a `.flavor.info` file for the Forever client. Check that you aren't choosing a `_retail_` or `_classic_` folder.

### Install or Update fails

Close WoW and try again. If the game is installed in `Program Files`, you may also need to run the installer as an administrator. Your existing addon is put back if an update fails.

### Check for updates fails

The installer couldn't reach GitHub or the update list was not valid. Nothing is changed when this happens. Check your internet connection and try again.

### Open saved settings says there are none

The `WTF` folder only exists after you have started WoW once.

### Launch WoW says it couldn't find Wow.exe

The selected folder has no `Wow.exe`. Press **Change folder** and pick your Forever install.

## All addons

### The addon doesn't appear in the game

1. Close WoW fully and start it again.
2. Check the **AddOns** list on the character select screen, and make sure the addon is enabled.
3. If it's marked out of date, turn on loading out-of-date addons in that list.
4. Check the folder is directly inside `_forever_\Interface\AddOns`, such as `_forever_\Interface\AddOns\RulZLevelUpTracker`, not nested inside another folder.

### I see errors after updating

Close WoW fully and start it again. A `/reload` can miss new files.

## Level Up Tracker

### The panel is missing

Type `/rulz` to show it, or left-click the minimap button.

### The panel is stuck in place

The panel may be locked. Type `/rulz lock` to unlock it.

### The estimate says "Gathering data"

The addon needs a minute of tracked time and some XP earned in the selected mode. **1 Hour** and **Session** can both be empty just after you log in. Try **Level** or **All Time**.

### The estimate looks wrong

Check the selected mode. Time spent traveling or idle lowers your rate unless you're flagged AFK. To start a mode over, select it and type `/rulz reset`. This also resets that mode for your pets.

### The pet section doesn't appear

It only appears on hunters. If it says `No pet out`, summon your pet.

### My pet's numbers restarted

Pets are tracked by name, so a renamed pet starts a new record.

### Time to max shows a dash, or there is no pace percentage

Time to max needs a pace in the selected mode. The pace percentage also needs at least 2 fully tracked finished levels.

## Equipment Tracker

### The window won't open

Type `/rgear`, or left-click the RulZ minimap button. If the minimap button is hidden, `/rgear minimap show` brings it back.

### A slot has no "Bag +" note but I have a better item

Bag suggestions only offer items you can use right now: your level must be high enough, and the item must fit your hands. Check that **Suggest better items from my bags** is on in the settings, and use `/rgear bags` to list what was found.

### The warnings are missing

Turn on **Warn about missing enchants, empty gem sockets and worn-out gear** in the settings. Durability is only flagged at 30% or below.

## Auction and Price Tracker

### A scan doesn't start

The button is gray only while a scan is running. If you press it and nothing starts, the reason appears in chat. The game allows a full scan about once every 15 minutes, and the auction house must be open. Type `/rulzah status` to see what scanning depends on and the time until the next scan. If a scan was interrupted, nothing was saved: keep the auction house open until the scan has finished reading.

### An item has no price

Prices are saved only for items you have scanned or browsed on this realm and faction. Run a scan, or search for the item at the auction house.

### My price alert never fires

Alerts only check prices as they are recorded, so they need a scan or some browsing. An alert fires once when the price is below your amount, then again only after the price has been back at or above it. If the saved lowest price is already below the amount when you set the alert, it stays quiet until the price goes back up and drops again. Type `/rulzah alerts` to check the alert is set.

### Bag value is short

Soulbound items and items with no saved price aren't counted. If item data was still loading, run `/rulzah bags` again.

## Still stuck?

[Open an issue](https://github.com/speedyrulz/RulZ-WoW-Forever-Addons/issues) with your addon version, what you did and what you saw.
