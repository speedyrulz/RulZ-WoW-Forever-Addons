# RulZ Level Up Tracker

Estimates how long it will take to reach your next level, based on how fast you're earning XP.

## The panel

The top of the panel shows the time to your next level and the clock time you should reach it. Below that is your XP bar, with rested XP shown behind it.

| Row | Shows |
| --- | --- |
| **XP per hour** | Your XP rate for the selected mode, with a green or red percentage beside it once it can be compared with your past levels (see [Pace](#pace)) |
| **XP earned** | XP earned in the selected mode |
| **Time tracked** | Play time counted in the selected mode. Shows `(AFK)` while paused |
| **Rested XP** | Your remaining rested XP |
| **Kills left** | Same-level kills to level, if you only killed mobs |
| **Quests left** | Same-level quests to level, if you only did quests |
| **Time to max** | Estimated play time to the level cap, or `-` when there isn't enough data. Shows `-` at max level |

The kills and quests rows are either/or. You'll usually do a mix, so your real count falls between the two. They come from your level, so they don't change with the selected mode.

Until about a minute of play is tracked, the estimate shows `Gathering data`. At max level, the panel shows `Max level`.

## Tracking modes

The buttons along the bottom choose which XP the estimate is based on.

| Mode | Uses |
| --- | --- |
| **1 Hour** | The past 60 minutes |
| **Session** | Everything since you logged in. A `/reload` doesn't restart it |
| **Level** | Your current level. If the addon missed the start of the level, it fills in the time from `/played` at login |
| **All Time** | Everything since the addon was installed on this character |

Tracking is saved separately for each character.

## Pace

Once you have finished at least 2 levels with full tracking, the addon compares your current XP rate with up to your last 5 fully tracked levels. It adjusts for level, because XP per hour normally rises as you level. That way a rising rate isn't counted as getting faster.

- The percentage beside **XP per hour** is green when you're faster and red when you're slower.
- Type `/rulz pace` to print it in chat.

## Time to max

**Time to max** adds up the XP of every level to the cap and estimates the play time it needs at your current pace. It allows for each level paying more per kill than the last. It is a rough figure: it assumes you keep playing the same way and leaves out rested XP. Type `/rulz max` to print it in chat.

## XP by source

`/rulz sources` splits the XP of the selected mode into **Kills and other**, **Quests** and **Exploration**, with the share and the XP per hour of each.

## Hunter pets

Hunters get an extra section on the panel. Other classes never see it.

| Item | Shows |
| --- | --- |
| **Pet bar** | Your pet's name, level and progress |
| **Pet XP per hour** | Your pet's XP rate for the selected mode |
| **Pet time to level** | Your pet's time to its next level for the selected mode |

- Each pet has its own record, so swapping pets doesn't mix up their numbers.
- Pets are matched by name. Renaming a pet starts it fresh, and two pets with the same name share a record.
- A pet's clock only runs while that pet is out and you aren't AFK.
- A pet at your level shows `At your level`, because pets can't pass you.
- Pet tracking keeps working after your hunter reaches max level.

With no pet out, the bar shows `No pet out`.

## Compact mode

Compact mode shrinks the panel to just the progress bar, with the mode and estimate on it.

- Hover over it to see the mode, and your pet's estimate if you're a hunter.
- Right-click it to switch to the next mode.

## Minimap button

| Action | What it does |
| --- | --- |
| Left-click | Show or hide the panel |
| Right-click | Switch to the next mode |
| Drag | Move the button around the minimap |

Drag the panel to move it.

## Commands

| Command | What it does |
| --- | --- |
| `/rulz` | Show or hide the panel |
| `/rulz hour`, `/rulz session`, `/rulz level`, `/rulz alltime` | Choose a tracking mode |
| `/rulz history` | Show the time spent on your last 20 levels |
| `/rulz max` | Show the estimated play time to the level cap |
| `/rulz pace` | Compare your pace with your last finished levels |
| `/rulz sources` | Show your XP by source: kills, quests and exploration |
| `/rulz compact` | Turn compact mode on or off |
| `/rulz lock` | Lock or unlock the panel's position |
| `/rulz scale 70-150` | Set the panel's size, such as `/rulz scale 90` |
| `/rulz config` | Open the settings page |
| `/rulz reset` | Reset the selected mode, for your character and all your pets |

## Settings

Open the page with `/rulz config`, or find **RulZ Level Up Tracker** under AddOns in the game's settings. It has the panel, compact and lock options, plus a panel size slider.

## Level history

When you level up, the addon prints how long the level took and your XP rate. A level it didn't fully see is marked as partly tracked, and has no time. Use `/rulz history` to see past levels.
