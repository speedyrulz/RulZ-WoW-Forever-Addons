# Developer Guide

## Running from source

You need [Node.js](https://nodejs.org) 22 or newer.

```bat
install.bat
run.bat
```

| Command | What it does |
| --- | --- |
| `run.bat dev` | Start with hot reload |
| `npm test` | Run the tests |
| `npm run typecheck` | Check the types |
| `npm run build:win` | Build the installer `.exe` into `dist` |
| `luacheck addons` | Lint the addons' Lua (needs [luacheck](https://github.com/lunarmodules/luacheck)) |
| `lua5.1 tests/lua/run.lua` | Run the addon tests (needs Lua 5.1; run from the repository root) |
| `node scripts/pack-addons.mts <folder>` | Pack the addons into zips and a manifest, as the release does for **Check for updates** |

The installer is built with Electron, electron-vite, React, Tailwind and TypeScript.

## Repo layout

| Path | Holds |
| --- | --- |
| `addons/` | One folder for each addon |
| `catalog/addons.json` | The name, description and features shown in the installer |
| `catalog/icons/` | One square icon for each addon |
| `src/main/` | Finding the game, installing and uninstalling addons, and downloading online updates |
| `src/renderer/` | The installer's interface |
| `scripts/` | `pack-addons.mts`, which zips the addons for online updates |
| `tests/` | Installer tests, and the addons' Lua tests in `tests/lua/` |

## Adding an addon

1. Put the addon's folder in `addons/`, named the same as its `.toc` file. Its `## Version:` line sets the version shown in the installer.
2. Add an entry to `catalog/addons.json`. Its `id` is the folder name.
3. Add a square PNG icon at `catalog/icons/<id>.png`.

## Updating an addon

Raise the `## Version:` line in the addon's `.toc` file whenever the addon changes, or the installer won't offer **Update**. A pull request that changes an addon without raising its version fails the CI check.

## Releases

Every push to `main` runs the type checks and installer tests, packs the addons, builds the installer, and publishes a release with the `.exe` and the addon zips attached. If a check fails, nothing is released. Pushes that only change docs (`.md` files), tests or CI settings don't publish a release. Don't create tags by hand.

The Lua lint and the addon tests run on every push to `main` and on every pull request.

The release uses the version in `package.json`. If that version already has a release, it uses the next patch version instead. Raise `package.json` only for a bigger jump.

The installer's version and the addons' versions are separate. Each addon's version is the `## Version:` line in its `.toc` file, and the installer's is in `package.json`.

## License

MIT, except the RulZ name and logo. See [LOGO-NOTICE.md](https://github.com/speedyrulz/RulZ-WoW-Forever-Addons/blob/main/LOGO-NOTICE.md).
