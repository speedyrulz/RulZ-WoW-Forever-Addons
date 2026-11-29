import { createHash } from 'node:crypto'
import { mkdtemp, mkdir, readFile, readdir, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { zipSync } from 'fflate'
import { afterEach, beforeEach, describe, expect, it } from 'vitest'
import { packAddons } from '../scripts/pack-addons.mts'
import { addonsFolder, installAddon, listAddons, updateAllAddons, type AddonPaths } from '../src/main/addons'
import {
  RELEASE_BASE,
  downloadAddon,
  extractAddonZip,
  fetchOnlineVersions,
  parseManifest,
  type Fetcher,
  type OnlineEntry
} from '../src/main/online'

const ID = 'TestAddon'
let root: string
let paths: AddonPaths
let forever: string
let published: string // what "GitHub" serves

async function write(path: string, content: string): Promise<void> {
  await mkdir(join(path, '..'), { recursive: true })
  await writeFile(path, content)
}

/** Serves the files in `published`, and records what was asked for. */
function fakeGitHub(overrides: Record<string, () => Response> = {}): { fetcher: Fetcher; asked: string[] } {
  const asked: string[] = []
  const fetcher: Fetcher = async (url) => {
    asked.push(url)
    const file = decodeURIComponent(url.slice(RELEASE_BASE.length))
    if (overrides[file]) return overrides[file]()
    try {
      return new Response(new Uint8Array(await readFile(join(published, file))))
    } catch {
      return new Response('not found', { status: 404 })
    }
  }
  return { fetcher, asked }
}

function entryFor(file: string, data: Uint8Array, id = ID, version = '2.0.0'): OnlineEntry {
  return { id, version, file, sha256: createHash('sha256').update(data).digest('hex'), size: data.length }
}

beforeEach(async () => {
  root = await mkdtemp(join(tmpdir(), 'rulz-online-'))
  paths = { addonsDir: join(root, 'bundle', 'addons'), catalogDir: join(root, 'bundle', 'catalog') }
  forever = join(root, 'World of Warcraft', '_forever_')
  published = join(root, 'published')
  await write(join(paths.addonsDir, ID, `${ID}.toc`), '## Version: 2.0.0\n')
  await write(join(paths.addonsDir, ID, 'Core.lua'), 'print("hi")')
  await write(join(paths.addonsDir, ID, 'Media', 'Icon.tga'), 'image')
  await write(
    join(paths.catalogDir, 'addons.json'),
    JSON.stringify([{ id: ID, name: 'Test', tagline: 't', description: 'd', features: [] }])
  )
  await write(join(paths.catalogDir, 'icons', `${ID}.png`), 'png')
})

afterEach(() => rm(root, { recursive: true, force: true }))

const validEntry = {
  id: ID,
  version: '1.2.3',
  file: `${ID}-1.2.3.zip`,
  sha256: 'a'.repeat(64),
  size: 100
}

describe('the update list', () => {
  it('accepts a well-formed list', () => {
    expect(parseManifest({ schema: 1, addons: [validEntry] })).toEqual([validEntry])
  })

  it.each([
    ['null', null],
    ['a wrong schema', { schema: 2, addons: [] }],
    ['no addons array', { schema: 1 }],
    ['an id that climbs out of the folder', { schema: 1, addons: [{ ...validEntry, id: '../evil', file: '../evil-1.2.3.zip' }] }],
    ['a version with letters', { schema: 1, addons: [{ ...validEntry, version: '1.2.x', file: `${ID}-1.2.x.zip` }] }],
    ['a file name that is not id and version', { schema: 1, addons: [{ ...validEntry, file: 'other.zip' }] }],
    ['a file name with a path', { schema: 1, addons: [{ ...validEntry, file: `../${ID}-1.2.3.zip` }] }],
    ['a short hash', { schema: 1, addons: [{ ...validEntry, sha256: 'abc' }] }],
    ['an uppercase hash', { schema: 1, addons: [{ ...validEntry, sha256: 'A'.repeat(64) }] }],
    ['a huge size', { schema: 1, addons: [{ ...validEntry, size: 10 ** 9 }] }],
    ['a size of zero', { schema: 1, addons: [{ ...validEntry, size: 0 }] }]
  ])('rejects %s', (_name, value) => {
    expect(() => parseManifest(value)).toThrow('not valid')
  })
})

describe('packing and downloading', () => {
  it('goes from the addons folder to an install, checking each step', async () => {
    const packed = await packAddons(paths.addonsDir, published)
    expect(packed).toHaveLength(1)
    const { fetcher, asked } = fakeGitHub()

    const entries = await fetchOnlineVersions(fetcher)
    expect(entries).toEqual(packed)
    expect(entries[0]?.file).toBe(`${ID}-2.0.0.zip`)

    const source = await downloadAddon(fetcher, entries[0]!, join(root, 'work'))
    expect(await readFile(join(source, 'Core.lua'), 'utf8')).toBe('print("hi")')
    expect(await readFile(join(source, 'Media', 'Icon.tga'), 'utf8')).toBe('image')

    await installAddon(paths, forever, ID, source)
    expect(await readFile(join(addonsFolder(forever), ID, 'Core.lua'), 'utf8')).toBe('print("hi")')
    expect(asked.every((url) => url.startsWith(RELEASE_BASE))).toBe(true)
  })

  it('packs the same bytes every time', async () => {
    const first = await packAddons(paths.addonsDir, join(root, 'one'))
    const second = await packAddons(paths.addonsDir, join(root, 'two'))
    expect(first).toEqual(second)
  })

  it('refuses a download that does not match the listed hash', async () => {
    const packed = await packAddons(paths.addonsDir, published)
    const { fetcher } = fakeGitHub()
    const tampered = { ...packed[0]!, sha256: 'b'.repeat(64) }
    await expect(downloadAddon(fetcher, tampered, join(root, 'work'))).rejects.toThrow("didn't match")
    expect(await readdir(root)).not.toContain('work')
  })

  it('refuses a download whose size differs from the list', async () => {
    const packed = await packAddons(paths.addonsDir, published)
    const { fetcher } = fakeGitHub()
    await expect(downloadAddon(fetcher, { ...packed[0]!, size: packed[0]!.size + 1 }, join(root, 'work'))).rejects.toThrow(
      "didn't match"
    )
  })

  it('refuses a zip that is not the version listed', async () => {
    const zip = zipSync({ [`${ID}/${ID}.toc`]: new TextEncoder().encode('## Version: 1.0.0\n') })
    await mkdir(published, { recursive: true })
    await writeFile(join(published, `${ID}-2.0.0.zip`), zip)
    const { fetcher } = fakeGitHub()
    await expect(downloadAddon(fetcher, entryFor(`${ID}-2.0.0.zip`, zip), join(root, 'work'))).rejects.toThrow(
      "isn't the version"
    )
  })

  it('refuses a download that says it is too large before reading it', async () => {
    const packed = await packAddons(paths.addonsDir, published)
    const { fetcher } = fakeGitHub({
      [packed[0]!.file]: () => new Response('x', { headers: { 'content-length': String(100 * 1024 * 1024) } })
    })
    await expect(downloadAddon(fetcher, packed[0]!, join(root, 'work'))).rejects.toThrow('larger than expected')
  })
})

describe('network trouble', () => {
  it('says so when GitHub cannot be reached', async () => {
    const fetcher: Fetcher = async () => {
      throw new TypeError('fetch failed')
    }
    await expect(fetchOnlineVersions(fetcher)).rejects.toThrow("Couldn't reach GitHub")
  })

  it('says so when nothing is published yet', async () => {
    const { fetcher } = fakeGitHub()
    await expect(fetchOnlineVersions(fetcher)).rejects.toThrow('No addon updates have been published')
  })

  it('reports a server error', async () => {
    const { fetcher } = fakeGitHub({ 'addons-manifest.json': () => new Response('oops', { status: 503 }) })
    await expect(fetchOnlineVersions(fetcher)).rejects.toThrow('503')
  })

  it('refuses a list that is not JSON', async () => {
    const { fetcher } = fakeGitHub({ 'addons-manifest.json': () => new Response('<html>') })
    await expect(fetchOnlineVersions(fetcher)).rejects.toThrow('not valid')
  })
})

describe('hostile zips', () => {
  const bytes = (text: string) => new TextEncoder().encode(text)

  async function extractInto(files: Record<string, Uint8Array>): Promise<void> {
    await extractAddonZip(zipSync(files), ID, join(root, 'out'))
  }

  it.each([
    ['climbing out with ..', { '../evil.lua': bytes('x') }],
    ['climbing out from inside the folder', { [`${ID}/../../evil.lua`]: bytes('x') }],
    ['another addon folder', { 'Other/Core.lua': bytes('x') }],
    ['an absolute path', { '/etc/evil.lua': bytes('x') }],
    ['a backslash path', { [`${ID}\\..\\evil.lua`]: bytes('x') }],
    ['a drive letter', { 'C:/evil.lua': bytes('x') }],
    ['a file at the top level', { 'evil.lua': bytes('x') }]
  ])('refuses %s', async (_name, files) => {
    await expect(extractInto(files)).rejects.toThrow('unexpected file')
    // Nothing escaped into the folder above the destination.
    expect(await readdir(root)).not.toContain('evil.lua')
  })

  it('refuses a zip that unpacks to far more than it should', async () => {
    const big = new Uint8Array(30 * 1024 * 1024) // compresses to almost nothing
    await expect(extractInto({ [`${ID}/a.bin`]: big, [`${ID}/b.bin`]: big, [`${ID}/c.bin`]: big })).rejects.toThrow(
      'more than expected'
    )
  })

  it('writes an ordinary zip where it belongs', async () => {
    await extractInto({ [`${ID}/Core.lua`]: bytes('ok'), [`${ID}/Media/Icon.tga`]: bytes('img') })
    expect(await readFile(join(root, 'out', ID, 'Core.lua'), 'utf8')).toBe('ok')
    expect(await readFile(join(root, 'out', ID, 'Media', 'Icon.tga'), 'utf8')).toBe('img')
  })
})

describe('listing with online versions', () => {
  it('uses a newer online version and says where it comes from', async () => {
    const list = await listAddons(paths, forever, new Map([[ID, '3.0.0']]))
    expect(list[0]?.version).toBe('3.0.0')
    expect(list[0]?.source).toBe('online')
    expect(list[0]?.status).toBe('not-installed')
  })

  it('offers an update when the installed copy is older than the online one', async () => {
    await write(join(addonsFolder(forever), ID, `${ID}.toc`), '## Version: 2.0.0\n')
    const list = await listAddons(paths, forever, new Map([[ID, '3.0.0']]))
    expect(list[0]?.status).toBe('update-available')
  })

  it('ignores an online version that is not newer than the bundled one', async () => {
    for (const version of ['2.0.0', '1.9.9']) {
      const list = await listAddons(paths, forever, new Map([[ID, version]]))
      expect(list[0]?.source).toBe('bundled')
      expect(list[0]?.version).toBe('2.0.0')
    }
  })

  it('updates through the installer it is given', async () => {
    await write(join(addonsFolder(forever), ID, `${ID}.toc`), '## Version: 2.0.0\n')
    const installed: string[] = []
    const outcome = await updateAllAddons(paths, forever, new Map([[ID, '3.0.0']]), async (id) => {
      installed.push(id)
    })
    expect(outcome.updated).toEqual([ID])
    expect(installed).toEqual([ID])
  })
})
