import { mkdtemp, mkdir, readFile, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

// Lets a test make the copy of one addon fail, as it would if a file were locked.
const copy = vi.hoisted(() => ({ failFor: '' }))

vi.mock('node:fs/promises', async (importOriginal) => {
  const real = await importOriginal<typeof import('node:fs/promises')>()
  return {
    ...real,
    cp: async (from: string, to: string, options?: Parameters<typeof real.cp>[2]) => {
      if (copy.failFor && from.endsWith(copy.failFor)) {
        throw Object.assign(new Error('copy failed'), { code: 'EBUSY' })
      }
      return real.cp(from, to, options)
    }
  }
})

import {
  addonsFolder,
  installAddon,
  listAddons,
  openSettingsFolder,
  settingsFolder,
  updateAllAddons,
  type AddonPaths
} from '../src/main/addons'
import { launchGame } from '../src/main/wow'

let root: string
let paths: AddonPaths
let forever: string

async function write(path: string, content: string): Promise<void> {
  await mkdir(join(path, '..'), { recursive: true })
  await writeFile(path, content)
}

const bundled: string[] = []

/** Puts an addon into the bundle at `version` and lists it in the catalog. */
async function bundle(id: string, version: string): Promise<void> {
  if (!bundled.includes(id)) bundled.push(id)
  const entry = (name: string) => ({ id: name, name, tagline: 't', description: 'd', features: [] })
  await write(join(paths.catalogDir, 'addons.json'), JSON.stringify(bundled.map(entry)))
  await write(join(paths.addonsDir, id, `${id}.toc`), `## Version: ${version}\n`)
  await write(join(paths.addonsDir, id, 'Core.lua'), `-- ${id} ${version}`)
  await write(join(paths.catalogDir, 'icons', `${id}.png`), 'png')
}

/** Puts an addon into the game folder at `version`. */
async function installed(id: string, version: string): Promise<void> {
  await write(join(addonsFolder(forever), id, `${id}.toc`), `## Version: ${version}\n`)
}

async function installedVersion(id: string): Promise<string> {
  return (await readFile(join(addonsFolder(forever), id, `${id}.toc`), 'utf8')).trim()
}

beforeEach(async () => {
  root = await mkdtemp(join(tmpdir(), 'rulz-update-'))
  paths = { addonsDir: join(root, 'bundle', 'addons'), catalogDir: join(root, 'bundle', 'catalog') }
  forever = join(root, 'World of Warcraft', '_forever_')
  copy.failFor = ''
  bundled.length = 0
})

afterEach(() => rm(root, { recursive: true, force: true }))

describe('updating every addon', () => {
  it('updates the outdated ones and leaves the rest alone', async () => {
    await bundle('A', '2.0.0')
    await bundle('B', '2.0.0')
    await bundle('C', '2.0.0')
    await bundle('D', '2.0.0')
    await installed('A', '1.0.0') // outdated
    await installed('B', '2.0.0') // current
    await installed('C', '1.5.0') // outdated
    // D is not installed
    const outcome = await updateAllAddons(paths, forever)
    expect(outcome.updated).toEqual(['A', 'C'])
    expect(outcome.failed).toEqual([])
    expect(await installedVersion('A')).toContain('2.0.0')
    expect(await installedVersion('C')).toContain('2.0.0')
    const list = await listAddons(paths, forever)
    expect(list.find((addon) => addon.id === 'D')?.status).toBe('not-installed')
  })

  it('does nothing when everything is current', async () => {
    await bundle('A', '1.0.0')
    await installed('A', '1.0.0')
    expect(await updateAllAddons(paths, forever)).toEqual({ updated: [], failed: [] })
  })

  it('carries on past one that fails, says which, and keeps its old copy', async () => {
    await bundle('A', '2.0.0')
    await bundle('B', '2.0.0')
    await installed('A', '1.0.0')
    await installed('B', '1.0.0')
    copy.failFor = join('addons', 'A')
    const outcome = await updateAllAddons(paths, forever)
    expect(outcome.updated).toEqual(['B'])
    expect(outcome.failed).toHaveLength(1)
    expect(outcome.failed[0]?.id).toBe('A')
    expect(outcome.failed[0]?.message).toContain('Close WoW')
    expect(await installedVersion('A')).toContain('1.0.0')
    expect(await installedVersion('B')).toContain('2.0.0')
  })
})

describe('the saved settings folder', () => {
  it('lives in WTF', () => {
    expect(settingsFolder(forever)).toBe(join(forever, 'WTF'))
  })

  it('says so when the game has not saved anything yet', async () => {
    await expect(openSettingsFolder(forever, async () => '')).rejects.toThrow('no saved settings yet')
  })

  it('opens the folder when it exists', async () => {
    await mkdir(settingsFolder(forever), { recursive: true })
    let opened = ''
    await openSettingsFolder(forever, async (path) => {
      opened = path
      return ''
    })
    expect(opened).toBe(settingsFolder(forever))
  })

  it('passes on the error when the system cannot open it', async () => {
    await mkdir(settingsFolder(forever), { recursive: true })
    await expect(openSettingsFolder(forever, async () => 'Access denied')).rejects.toThrow('Access denied')
  })
})

describe('launching the game', () => {
  it('starts Wow.exe from the game folder', async () => {
    await write(join(forever, 'Wow.exe'), '')
    const started: string[][] = []
    await launchGame(forever, async (exe, cwd) => {
      started.push([exe, cwd])
    })
    expect(started).toEqual([[join(forever, 'Wow.exe'), forever]])
  })

  it('says so when Wow.exe is missing and starts nothing', async () => {
    let called = false
    await expect(
      launchGame(forever, async () => {
        called = true
      })
    ).rejects.toThrow("Couldn't find Wow.exe")
    expect(called).toBe(false)
  })

  it('passes on a failure to start', async () => {
    await write(join(forever, 'Wow.exe'), '')
    await expect(
      launchGame(forever, async () => {
        throw new Error('spawn EACCES')
      })
    ).rejects.toThrow('spawn EACCES')
  })
})

describe('installing one at a time still works', () => {
  it('is unaffected by the update-all path', async () => {
    await bundle('A', '2.0.0')
    await installAddon(paths, forever, 'A')
    expect(await installedVersion('A')).toContain('2.0.0')
  })
})
