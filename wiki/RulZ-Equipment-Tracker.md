# RulZ Equipment Tracker

Shows the item level, required level and stats of the gear in every slot, so you can see at a glance which slot to upgrade next. It also points out better items in your bags, missing enchants, empty gem sockets and worn-out gear.

## Opening the window

- Type `/rgear` or `/rulzgear`.
- Left-click the RulZ button on the minimap.
- Press the **Gear** button at the top of the character sheet (press `C` to open it).

Press `Esc` or the close button to hide it. Drag the window to move it; it remembers where you left it.

## The window

The top of the window shows your **average item level** and how many **empty slots** you have.

Each row is one slot: Head, Neck, Shoulder, Back, Chest, Wrist, Hands, Waist, Legs, Feet, both rings, both trinkets, Main Hand, Off Hand and Ranged/Relic. Shirt and tabard are left out because they carry no stats.

| Part of a row | Shows |
| --- | --- |
| **Icon** | The item. Hover for its tooltip; shift-click to link it in chat |
| **Name** | The item's name in its quality color |
| **ilvl** | The item level, colored against your average: red when well below it, green when well above it |
| **req** | The level needed to wear the item |
| **Stats** | A short line such as `+12 Sta  +8 Str  14 Armor`, followed by green "Equip:" effects such as `+12 Spell Dmg` |
| **Notes** | Short flags for that slot: a better item in your bags, low durability, a missing enchant or empty sockets. See [Bags, enchants and durability](#bags-enchants-and-durability) |

## What to upgrade next

Rows marked with a red bar and the word **Upgrade** are the best places to look for new gear:

- every empty slot, and
- the 3 slots with the lowest item level, as long as they are below your average.

**Lowest ilvl first** at the bottom of the window sorts the list so the weakest slots are on top. **Slot order** puts it back. Your choice is remembered.

## Bags, enchants and durability

Each row can carry short notes. Hover over a row for the details.

| Note | Meaning |
| --- | --- |
| **Bag +N** | An item in your bags has an item level N higher than what's in that slot. It's only offered if you can use it: your level is high enough, nothing on it is shown in red, and it fits your hands (for example, a two-hander isn't suggested over a one-hander). Rings and trinkets share the candidates, so the weaker slot gets the best one |
| **Dur N%** or **Broken** | The slot is at 30% durability or below, or broken |
| **No enchant** | An enchantable slot (back, chest, wrist, hands, feet, main hand, off hand) has no enchant. Grey and white items, and items held in the off hand, are skipped |
| **Empty socket** | The item has gem sockets with no gem |

A line in the window also shows your lowest durability and how many bag upgrades there are.

You can turn off the warnings (enchants, sockets and durability) and the bag suggestions separately in the settings.

## How the average works

- It counts the items you're wearing. Empty slots are left out, so the number shows how good your worn gear is; they are counted separately instead.
- A two-handed weapon counts for both hands, as the game counts it. The Off Hand row then says *Two-handed weapon equipped*.

## Commands

| Command | What it does |
| --- | --- |
| `/rgear` | Show or hide the window |
| `/rgear minimap` | Show or hide the minimap button (`/rgear minimap show` or `hide` to choose) |
| `/rgear bags` | List the better items found in your bags, slot by slot |
| `/rgear check` | List worn-out gear, missing enchants and empty sockets, slot by slot |
| `/rgear reset` | Move the window back to its starting place |
| `/rgear config` | Open the settings page |
| `/rgear help` | List the commands |

`/rulzgear` works the same as `/rgear`.

## Settings

Right-click the minimap button, or go to **Options > AddOns > RulZ Equipment Tracker**, to show or hide the window and the minimap button, sort by lowest item level, change the window size, turn the warnings on or off, and turn the bag suggestions on or off. Settings are saved separately for each character.
