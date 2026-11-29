import { mkdtemp, mkdir, readFile, readdir, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

// The swap is two renames: the old folder aside, then the new one into place.
// This wraps rename so a test can make the second one fail, as Windows does when
// WoW holds a file open.
const failure = vi.hoisted(() => ({ onCall: 0, calls: 0, code: 'EPERM' }))

vi.mock('node:fs/promises', async (importOriginal) => {
  const real = await importOriginal<typeof import('node:fs/promises')>()
  return {
    ...real,
    rename: async (from: string, to: string) => {
      failure.calls += 1
      if (failure.calls === failure.onCall) {
        throw Object.assign(new Error('rename failed'), { code: failure.code })
      }
      return real.rename(from, to)
    }
  }
})

const { installAddon, addonsFolder, listAddons } = await import('../src/main/addons')

const ID = 'TestAddon'
let root: string
let paths: { addonsDir: string; catalogDir: string }
let forever: string

async function write(path: string, content: string): Promise<void> {
  await mkdir(join(path, '..'), { recursive: true })
  await writeFile(path, content)
}

beforeEach(async () => {
  failure.onCall = 0
  failure.calls = 0
  failure.code = 'EPERM'
  root = await mkdtemp(join(tmpdir(), 'rulz-rollback-'))
  paths = { addonsDir: join(root, 'bundle', 'addons'), catalogDir: join(root, 'bundle', 'catalog') }
  forever = join(root, 'World of Warcraft', '_forever_')
  await write(join(paths.addonsDir, ID, `${ID}.toc`), '## Version: 2.0.0\n')
  await write(join(paths.addonsDir, ID, 'New.lua'), 'new')
  await write(
    join(paths.catalogDir, 'addons.json'),
    JSON.stringify([{ id: ID, name: 'Test', tagline: 't', description: 'd', features: [] }])
  )
  await write(join(paths.catalogDir, 'icons', `${ID}.png`), 'png')
  await write(join(addonsFolder(forever), ID, `${ID}.toc`), '## Version: 1.0.0\n')
  await write(join(addonsFolder(forever), ID, 'Old.lua'), 'old')
})

afterEach(() => rm(root, { recursive: true, force: true }))

describe('a failed swap', () => {
  it('puts the old copy back when the new one cannot be moved into place', async () => {
    failure.onCall = 2 // the second rename: new copy into place
    await expect(installAddon(paths, forever, ID)).rejects.toThrow('Windows blocked access')
    const target = join(addonsFolder(forever), ID)
    expect(await readFile(join(target, 'Old.lua'), 'utf8')).toBe('old')
    expect(await readFile(join(target, `${ID}.toc`), 'utf8')).toContain('1.0.0')
    expect(await readdir(target)).not.toContain('New.lua')
  })

  it('leaves no temporary folders behind', async () => {
    failure.onCall = 2
    await expect(installAddon(paths, forever, ID)).rejects.toThrow()
    expect((await readdir(addonsFolder(forever))).sort()).toEqual([ID])
  })

  it('says to close the game when a file is in use', async () => {
    failure.onCall = 2
    failure.code = 'EBUSY'
    await expect(installAddon(paths, forever, ID)).rejects.toThrow('Close WoW')
  })

  it('works again once the problem is gone', async () => {
    failure.onCall = 2
    await expect(installAddon(paths, forever, ID)).rejects.toThrow()
    failure.onCall = 0
    await installAddon(paths, forever, ID)
    expect(await readFile(join(addonsFolder(forever), ID, 'New.lua'), 'utf8')).toBe('new')
  })
})

describe('icons', () => {
  it('reads each icon once, however often the list is asked for', async () => {
    const first = await listAddons(paths, forever)
    await rm(join(paths.catalogDir, 'icons', `${ID}.png`))
    const second = await listAddons(paths, forever)
    expect(first[0]?.icon).toBe(`data:image/png;base64,${Buffer.from('png').toString('base64')}`)
    expect(second[0]?.icon).toBe(first[0]?.icon)
  })
})
