// Packs every addon in addons/ into a zip and writes the manifest the installer reads to find
// newer versions online. The release workflow runs it and attaches the result to the release.
//
//   node scripts/pack-addons.mts <output folder>
//
// The zips are the same for the same input, so a re-run gives the same hashes.
import { createHash } from 'node:crypto'
import { mkdir, readdir, readFile, rm, writeFile } from 'node:fs/promises'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import { zipSync, type Zippable } from 'fflate'

// Also named in src/main/online.ts, which reads what this writes.
export const MANIFEST_FILE = 'addons-manifest.json'
const SCHEMA = 1
const VERSION_PATTERN = /^\d+(\.\d+)*$/
const FIXED_TIME = new Date('2020-01-01T00:00:00Z')

export interface PackedAddon {
  id: string
  version: string
  file: string
  sha256: string
  size: number
}

async function filesIn(dir: string, prefix = ''): Promise<string[]> {
  const found: string[] = []
  const entries = (await readdir(join(dir, prefix), { withFileTypes: true })).sort((a, b) => a.name.localeCompare(b.name))
  for (const entry of entries) {
    const path = prefix ? `${prefix}/${entry.name}` : entry.name
    if (entry.isDirectory()) found.push(...(await filesIn(dir, path)))
    else if (entry.isFile()) found.push(path)
  }
  return found
}

async function versionOf(addonsDir: string, id: string): Promise<string> {
  const toc = await readFile(join(addonsDir, id, `${id}.toc`), 'utf8')
  const version = toc.match(/^##\s*Version:\s*(\S+)/m)?.[1]
  if (!version || !VERSION_PATTERN.test(version)) throw new Error(`${id}: the .toc has no usable "## Version:" line`)
  return version
}

export async function packAddons(addonsDir: string, outDir: string): Promise<PackedAddon[]> {
  await rm(outDir, { recursive: true, force: true })
  await mkdir(outDir, { recursive: true })
  const ids = (await readdir(addonsDir, { withFileTypes: true })).filter((entry) => entry.isDirectory()).map((entry) => entry.name)
  const packed: PackedAddon[] = []
  for (const id of ids.sort()) {
    const version = await versionOf(addonsDir, id)
    const zippable: Zippable = {}
    for (const path of await filesIn(join(addonsDir, id))) {
      zippable[`${id}/${path}`] = [new Uint8Array(await readFile(join(addonsDir, id, path))), { mtime: FIXED_TIME, level: 9 }]
    }
    const data = zipSync(zippable)
    const file = `${id}-${version}.zip`
    await writeFile(join(outDir, file), data)
    packed.push({ id, version, file, sha256: createHash('sha256').update(data).digest('hex'), size: data.length })
  }
  await writeFile(join(outDir, MANIFEST_FILE), JSON.stringify({ schema: SCHEMA, addons: packed }, null, 2) + '\n')
  return packed
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const outDir = process.argv[2]
  if (!outDir) {
    console.error('Usage: node scripts/pack-addons.mts <output folder>')
    process.exit(1)
  }
  const packed = await packAddons('addons', outDir)
  for (const addon of packed) console.log(`${addon.file}  ${addon.size} bytes  ${addon.sha256}`)
}
