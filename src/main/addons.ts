import { access, cp, mkdir, readFile, rename, rm } from 'node:fs/promises'
import { join } from 'node:path'
import type { AddonStatus, AddonView, CatalogEntry, UpdateOutcome } from '@shared/types'

export interface AddonPaths {
  /** Holds one folder per addon, exactly as it goes into the game. */
  addonsDir: string
  /** Holds addons.json and icons/. */
  catalogDir: string
}

export function addonsFolder(wowDir: string): string {
  return join(wowDir, 'Interface', 'AddOns')
}

/** Where the game keeps every addon's saved settings. */
export function settingsFolder(wowDir: string): string {
  return join(wowDir, 'WTF')
}

function versionInToc(toc: string): string | null {
  return toc.match(/^##\s*Version:\s*(\S+)/m)?.[1] ?? null
}

async function readVersion(addonDir: string, id: string): Promise<string | null> {
  try {
    return versionInToc(await readFile(join(addonDir, `${id}.toc`), 'utf8'))
  } catch {
    return null
  }
}

/** The leading digits of one part, so "2-beta" reads as 2 and anything else as 0. */
function versionPart(part: string): number {
  const digits = part.match(/^\d+/)?.[0]
  return digits ? Number(digits) : 0
}

/** Negative when a is older than b. */
export function compareVersions(a: string, b: string): number {
  const left = a.split('.').map(versionPart)
  const right = b.split('.').map(versionPart)
  for (let i = 0; i < Math.max(left.length, right.length); i++) {
    const difference = (left[i] ?? 0) - (right[i] ?? 0)
    if (difference !== 0) return difference
  }
  return 0
}

export function addonStatus(version: string, installed: string | null): AddonStatus {
  if (installed === null) return 'not-installed'
  return compareVersions(installed, version) < 0 ? 'update-available' : 'installed'
}

async function readCatalog(paths: AddonPaths): Promise<CatalogEntry[]> {
  return JSON.parse(await readFile(join(paths.catalogDir, 'addons.json'), 'utf8')) as CatalogEntry[]
}

// The icons are bundled with the app and never change while it runs, so each is read once.
const iconCache = new Map<string, string>()

async function readIcon(path: string): Promise<string> {
  const cached = iconCache.get(path)
  if (cached) return cached
  const icon = `data:image/png;base64,${(await readFile(path)).toString('base64')}`
  iconCache.set(path, icon)
  return icon
}

/** The ids of every addon the installer knows. */
export async function catalogIds(paths: AddonPaths): Promise<string[]> {
  return (await readCatalog(paths)).map((entry) => entry.id)
}

/**
 * `online` holds newer versions found on GitHub. One that is newer than the bundled copy
 * becomes the addon's version, and installing it downloads it.
 */
export async function listAddons(
  paths: AddonPaths,
  wowDir: string | null,
  online: ReadonlyMap<string, string> = new Map()
): Promise<AddonView[]> {
  const catalog = await readCatalog(paths)
  return Promise.all(
    catalog.map(async (entry) => {
      const bundledVersion = (await readVersion(join(paths.addonsDir, entry.id), entry.id)) ?? '0'
      const onlineVersion = online.get(entry.id)
      const fromOnline = onlineVersion !== undefined && compareVersions(onlineVersion, bundledVersion) > 0
      const version = fromOnline ? onlineVersion : bundledVersion
      const icon = await readIcon(join(paths.catalogDir, 'icons', `${entry.id}.png`))
      const installedVersion = wowDir ? await readVersion(join(addonsFolder(wowDir), entry.id), entry.id) : null
      return {
        ...entry,
        version,
        icon,
        status: addonStatus(version, installedVersion),
        installedVersion,
        source: fromOnline ? 'online' : 'bundled'
      }
    })
  )
}

async function requireCatalogId(paths: AddonPaths, id: string): Promise<void> {
  const catalog = await readCatalog(paths)
  if (!catalog.some((entry) => entry.id === id)) throw new Error(`Unknown addon: ${id}`)
}

function friendlyError(error: unknown): Error {
  const code = (error as NodeJS.ErrnoException).code
  if (code === 'EPERM' || code === 'EACCES') {
    return new Error('Windows blocked access to the AddOns folder. Close WoW, then run this installer as administrator.')
  }
  if (code === 'EBUSY') return new Error('A file is in use. Close WoW and try again.')
  return error instanceof Error ? error : new Error(String(error))
}

/**
 * The new copy is fully written before the old one is touched, and the old one
 * comes back if the swap fails, so a failed install never loses the addon.
 * Saved settings live under WTF, so they aren't touched.
 */
export async function installAddon(
  paths: AddonPaths,
  wowDir: string,
  id: string,
  /** Where the addon's files are copied from; the bundled copy unless it was downloaded. */
  sourceDir: string = join(paths.addonsDir, id)
): Promise<void> {
  await requireCatalogId(paths, id)
  const folder = addonsFolder(wowDir)
  const target = join(folder, id)
  const incoming = join(folder, `.${id}.installing`)
  const previous = join(folder, `.${id}.previous`)
  try {
    await mkdir(folder, { recursive: true })
    await rm(incoming, { recursive: true, force: true })
    await rm(previous, { recursive: true, force: true })
    await cp(sourceDir, incoming, { recursive: true })
    await rename(target, previous).catch((error: NodeJS.ErrnoException) => {
      if (error.code !== 'ENOENT') throw error
    })
    try {
      await rename(incoming, target)
    } catch (error) {
      await rename(previous, target).catch(() => undefined)
      throw error
    }
    await rm(previous, { recursive: true, force: true })
  } catch (error) {
    await rm(incoming, { recursive: true, force: true }).catch(() => undefined)
    throw friendlyError(error)
  }
}

export async function uninstallAddon(
  paths: AddonPaths,
  wowDir: string,
  id: string,
  moveToTrash: (path: string) => Promise<void>
): Promise<void> {
  await requireCatalogId(paths, id)
  const target = join(addonsFolder(wowDir), id)
  try {
    await access(target)
  } catch {
    return // nothing to remove
  }
  try {
    await moveToTrash(target)
  } catch (error) {
    throw friendlyError(error)
  }
}

/** `open` returns an error message, or an empty string on success, like Electron's shell.openPath. */
export async function openSettingsFolder(wowDir: string, open: (path: string) => Promise<string>): Promise<void> {
  const folder = settingsFolder(wowDir)
  try {
    await access(folder)
  } catch {
    throw new Error('There are no saved settings yet. Start WoW once and the folder will appear.')
  }
  const error = await open(folder)
  if (error) throw new Error(error)
}

/**
 * Installs every addon that has a newer version. One failing doesn't stop the rest.
 * `install` defaults to the bundled copy; the app passes one that downloads online versions.
 */
export async function updateAllAddons(
  paths: AddonPaths,
  wowDir: string,
  online: ReadonlyMap<string, string> = new Map(),
  install: (id: string) => Promise<void> = (id) => installAddon(paths, wowDir, id)
): Promise<UpdateOutcome> {
  const outdated = (await listAddons(paths, wowDir, online)).filter((addon) => addon.status === 'update-available')
  const outcome: UpdateOutcome = { updated: [], failed: [] }
  for (const addon of outdated) {
    try {
      await install(addon.id)
      outcome.updated.push(addon.id)
    } catch (error) {
      outcome.failed.push({ id: addon.id, message: error instanceof Error ? error.message : String(error) })
    }
  }
  return outcome
}
