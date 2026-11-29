import { createHash } from 'node:crypto'
import { mkdir, readFile, rm, writeFile } from 'node:fs/promises'
import { dirname, join, resolve, sep } from 'node:path'
import { unzipSync } from 'fflate'

/** Newer addon versions come from the latest release of this repository. */
export const RELEASE_BASE = 'https://github.com/speedyrulz/RulZ-WoW-Forever-Addons/releases/latest/download/'
// Also named in scripts/pack-addons.mts, which writes the file.
const MANIFEST_FILE = 'addons-manifest.json'
const MANIFEST_SCHEMA = 1
const MAX_MANIFEST_BYTES = 256 * 1024
const MAX_ZIP_BYTES = 20 * 1024 * 1024
const MAX_UNPACKED_BYTES = 60 * 1024 * 1024
const REQUEST_TIMEOUT_MS = 30_000

const ID_PATTERN = /^[A-Za-z0-9_-]+$/
const VERSION_PATTERN = /^\d+(\.\d+)*$/
const HASH_PATTERN = /^[0-9a-f]{64}$/

export type Fetcher = (url: string, init?: { signal?: AbortSignal }) => Promise<Response>

export interface OnlineEntry {
  id: string
  version: string
  file: string
  sha256: string
  size: number
}

const INVALID_LIST = 'The update list on GitHub is not valid, so nothing was changed.'

/** Checks every field, since the file comes from the network. The zip name is fixed by id and version. */
export function parseManifest(value: unknown): OnlineEntry[] {
  const root = value as { schema?: unknown; addons?: unknown } | null
  if (!root || typeof root !== 'object' || root.schema !== MANIFEST_SCHEMA || !Array.isArray(root.addons)) {
    throw new Error(INVALID_LIST)
  }
  return root.addons.map((raw: unknown) => {
    const entry = raw as Partial<Record<keyof OnlineEntry, unknown>> | null
    if (
      !entry ||
      typeof entry.id !== 'string' || !ID_PATTERN.test(entry.id) ||
      typeof entry.version !== 'string' || !VERSION_PATTERN.test(entry.version) ||
      entry.file !== `${entry.id}-${entry.version}.zip` ||
      typeof entry.sha256 !== 'string' || !HASH_PATTERN.test(entry.sha256) ||
      typeof entry.size !== 'number' || !Number.isInteger(entry.size) || entry.size < 1 || entry.size > MAX_ZIP_BYTES
    ) {
      throw new Error(INVALID_LIST)
    }
    return { id: entry.id, version: entry.version, file: entry.file, sha256: entry.sha256, size: entry.size }
  })
}

async function download(fetcher: Fetcher, file: string, maxBytes: number): Promise<Uint8Array> {
  let response: Response
  try {
    response = await fetcher(RELEASE_BASE + encodeURIComponent(file), { signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS) })
  } catch {
    throw new Error("Couldn't reach GitHub. Check your internet connection and try again.")
  }
  if (response.status === 404) throw new Error('No addon updates have been published on GitHub yet.')
  if (!response.ok) throw new Error(`GitHub answered with an error (${response.status}). Try again later.`)
  const declared = Number(response.headers.get('content-length') ?? 0)
  if (declared > maxBytes) throw new Error('A download was larger than expected, so it was refused.')
  let data: Uint8Array
  try {
    data = new Uint8Array(await response.arrayBuffer())
  } catch {
    throw new Error('The download was interrupted. Try again.')
  }
  if (data.length > maxBytes) throw new Error('A download was larger than expected, so it was refused.')
  return data
}

/** The newest version of every addon on GitHub. */
export async function fetchOnlineVersions(fetcher: Fetcher): Promise<OnlineEntry[]> {
  const data = await download(fetcher, MANIFEST_FILE, MAX_MANIFEST_BYTES)
  let json: unknown
  try {
    json = JSON.parse(new TextDecoder().decode(data))
  } catch {
    throw new Error(INVALID_LIST)
  }
  return parseManifest(json)
}

/**
 * Writes the zip's files under destDir. Only paths inside the addon's own folder are accepted,
 * and the size is checked while unpacking, so a bad or hostile zip can't write elsewhere or fill the disk.
 */
export async function extractAddonZip(data: Uint8Array, id: string, destDir: string): Promise<void> {
  let unpacked = 0
  const files = unzipSync(data, {
    filter: (file) => {
      unpacked += file.originalSize
      if (unpacked > MAX_UNPACKED_BYTES) throw new Error('A download unpacks to more than expected, so it was refused.')
      return true
    }
  })
  const root = resolve(destDir)
  for (const [name, content] of Object.entries(files)) {
    if (name.endsWith('/')) continue
    const parts = name.split('/')
    const safe =
      parts[0] === id && parts.length > 1 && parts.every((part) => part !== '' && part !== '.' && part !== '..' && !/[\\:]/.test(part))
    if (!safe) throw new Error(`A download contains an unexpected file (${name}), so it was refused.`)
    const target = resolve(root, name)
    if (!target.startsWith(root + sep)) throw new Error(`A download contains an unexpected file (${name}), so it was refused.`)
    await mkdir(dirname(target), { recursive: true })
    await writeFile(target, content)
  }
}

/**
 * Downloads an addon, checks it against the manifest and unpacks it under workDir.
 * Returns the folder to install from. Nothing is installed until every check has passed.
 */
export async function downloadAddon(fetcher: Fetcher, entry: OnlineEntry, workDir: string): Promise<string> {
  const data = await download(fetcher, entry.file, entry.size)
  if (data.length !== entry.size || createHash('sha256').update(data).digest('hex') !== entry.sha256) {
    throw new Error(`The download of ${entry.id} didn't match what GitHub listed, so it was refused.`)
  }
  const extractTo = join(workDir, entry.id)
  await rm(extractTo, { recursive: true, force: true })
  await extractAddonZip(data, entry.id, extractTo)
  const source = join(extractTo, entry.id)
  const toc = await readFile(join(source, `${entry.id}.toc`), 'utf8').catch(() => '')
  if (toc.match(/^##\s*Version:\s*(\S+)/m)?.[1] !== entry.version) {
    throw new Error(`The download of ${entry.id} isn't the version GitHub listed, so it was refused.`)
  }
  return source
}
