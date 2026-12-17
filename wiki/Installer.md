# Installer

The installer shows every addon in this repo, with a description and its status in your game. It's a single Windows `.exe` that runs without setup.

Download it from the [latest release](https://github.com/speedyrulz/RulZ-WoW-Forever-Addons/releases/latest).

## Your game folder

The installer scans for WoW Forever when it opens. It looks in these places, in order:

1. Battle.net's install records
2. The Windows registry
3. The usual game folders on every drive

A folder only counts if it holds `Wow.exe` and its `.flavor.info` file says it's the Forever client, so `_retail_` is never picked by mistake.

| Button | What it does |
| --- | --- |
| **Change folder** | Pick the folder yourself. Either your `World of Warcraft` folder or the `_forever_` folder inside it works |
| **Scan again** | Run the scan again |
| **Open AddOns folder** | Open your game's AddOns folder |
| **Open saved settings** | Open the game's `WTF` folder, where addon settings are saved. It only exists after you have started WoW once |
| **Launch WoW** | Start the game from the selected folder |

If it finds more than one install, you can choose from a list. Your choice is remembered.

## Addon buttons

| Button | What it does |
| --- | --- |
| **Install** | Adds the addon to your game |
| **Update** | Appears when the installer has a newer version than the one in your game |
| **Reinstall** | Replaces your copy with the same version |
| **Uninstall** | Moves the addon to the Recycle Bin |

When one or more installed addons have an update, a bar appears with **Update all**. Each addon is updated on its own, so one failing doesn't stop the others.

**Close WoW fully and start it again after any of these.** A `/reload` can miss new addon files.

## Your saved data

Installing, updating and uninstalling all leave your saved addon data alone, because the game stores it separately under `WTF`.

An update writes the new copy in full before it replaces the old one. If something goes wrong partway through, your existing addon is put back.

## Getting updates

The installer carries the addon versions from when it was built. Press **Check for updates** to look on GitHub for newer ones, so you don't need a new installer to get an addon fix. It only runs when you press it.

Each download is checked against the size and SHA-256 hash listed in the release, and may only write inside its own addon folder. The new copy is then swapped in the same safe way as a normal install. If GitHub can't be reached, nothing is changed.

Downloading a newer installer also works, and gives you whatever addon versions it was built with.

## Installing by hand

If you can't use the installer:

1. Download the addon's zip, such as `RulZLevelUpTracker-<version>.zip`, from the [latest release](https://github.com/speedyrulz/RulZ-WoW-Forever-Addons/releases/latest). Each addon has its own zip, and the addon's folder is at the top of it.
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns`.
3. Keep the folder's name as it is, such as `RulZLevelUpTracker`.
4. Close WoW fully and start it again.
