import { gunzipSync, strFromU8 } from 'fflate'
import { decodePayload, extractPayload } from '../archive/payload'
import type { Database } from '../db/db'
import { readDeletions } from '../db/deletions'
import { genomeBlobName, importCalls, insertSourceFile, pruneBlobs, setParent, storeCalls } from '../db/repo'
import { parseRawText } from '../import/parseFile'
import { sha256Hex } from '../import/unpack'
import type { Person, SourceFile } from '../types'
import { type Container, type GenomeEntry, openContainer, readHeader, sha256 } from './container'
import { type DumpV1, deserialiseDump, expandDump } from './dump'

/**
 * Restores a dump into the database as a union by id: people, entries and consents that already
 * exist are left alone, everything else is added. Genotypes are only loaded for people who have
 * none yet. The exception is people deleted here or on the device that wrote the file: they are
 * removed, and left out of what the file adds (db/deletions.ts). Accepts dump v2 (zip or envelope),
 * dump v1 (gzip or envelope) and a portable archive (.html with the v2 payload embedded).
 */
/** Progress callback: an i18n key (`src/i18n/en/restore.json`) plus its placeholders. */
export type Progress = (key: string, params?: Record<string, string | number>) => void

/**
 * A genome a folder snapshot keeps beside itself. `textSha` is the sha256 of the original's text
 * (its `source_file` row): a copy that reached this device decompressed, or compressed again, is
 * still known by it.
 */
export interface Elsewhere {
  entry: GenomeEntry
  name: string
  textSha?: string
}

export interface RestoreResult {
  people: number
  genomes: number
  /** People whose genome file the dump listed but did not carry, and this browser does not have. */
  missing: { id: string; name: string }[]
  /**
   * A folder snapshot's genomes that were not beside it: loaded on its own (picked from a cloud
   * drive on a phone), it carries none of them. `loadGenomeFiles` takes them from the files.
   */
  elsewhere: Elsewhere[]
  /** People in the file who were deleted earlier, and so were not added (`bringBack` lets them in). */
  deleted: { id: string; name: string }[]
  version: 1 | 2
  exportedAt: string
}

/**
 * Fetches a genome a folder snapshot keeps beside itself (`external_genomes`); null when the folder
 * does not have it (yet). Its bytes are checked against the manifest before anything is parsed.
 */
export type LoadGenome = (entry: GenomeEntry) => Promise<Uint8Array | null>

export async function restoreBytes(
  db: Database,
  bytes: Uint8Array,
  passphrase: string | undefined,
  onProgress: Progress = () => {},
  loadGenome: LoadGenome = async () => null,
): Promise<RestoreResult> {
  const b64 = looksLikeHtml(bytes) ? extractPayload(strFromU8(bytes)) : null
  if (b64) return restoreBytes(db, decodePayload(b64), passphrase, onProgress, loadGenome)
  if (readHeader(bytes)) {
    onProgress('restore.openingDump')
    return restoreContainer(db, await openContainer(bytes, passphrase), onProgress, loadGenome)
  }
  onProgress('restore.openingDump')
  return restoreV1(db, await deserialiseDump(bytes, passphrase), onProgress)
}

const looksLikeHtml = (b: Uint8Array) => strFromU8(b.subarray(0, 512)).trimStart().startsWith('<')

/** A file the restore recognises on sight: a dump v2 (or folder snapshot) or a portable archive. */
export const isDumpFile = (b: Uint8Array) => readHeader(b) !== null || looksLikeHtml(b)

async function existingIds(db: Database, table: string): Promise<Set<string>> {
  return new Set((await db.query(`SELECT id FROM ${table}`)).map((r) => r.id as string))
}

async function personsWithGenotypes(db: Database): Promise<Set<string>> {
  return new Set(
    (await db.query('SELECT DISTINCT person_id FROM genotype')).map((r) => r.person_id as string),
  )
}

type Rows = Record<string, unknown>[]

/** INSERT OR IGNORE of raw rows, column names taken from the allowlist, never from the file. */
async function insertRows(db: Database, table: string, cols: string[], rows: Rows): Promise<void> {
  for (const r of rows) {
    await db.exec(
      `INSERT OR IGNORE INTO ${table}(${cols.join(',')}) VALUES (${cols.map(() => '?').join(',')})`,
      cols.map((c) => r[c] ?? null),
    )
  }
}

async function insertConsents(db: Database, consents: Rows): Promise<void> {
  for (const c of consents) {
    if (c.revokedAt || c.revoked_at) continue // dumps from before revoke-is-delete
    await db.exec(
      `INSERT INTO consent(kind,version,subject,granted_at) SELECT ?,?,?,?
       WHERE NOT EXISTS (SELECT 1 FROM consent WHERE kind=? AND version=? AND subject=?)`,
      [c.kind, c.version, c.subject, c.grantedAt ?? c.granted_at, c.kind, c.version, c.subject],
    )
  }
}

export const HEALTH_COLS = [
  'id',
  'person_id',
  'date',
  'time',
  'kind',
  'title',
  'body',
  'source',
  'body_part',
  'side',
  'severity',
  'tags',
  'value',
  'value2',
  'unit',
  'analyte',
  'ref_low',
  'ref_high',
  'flag',
  'value_text',
  'conditions',
  'details',
  'created_at',
]
export const ATTACHMENT_COLS = [
  'id',
  'health_log_id',
  'person_id',
  'sha256',
  'mime',
  'bytes',
  'name',
  'created_at',
]
const PERSON_COLS = ['id', 'label', 'display_name', 'sex', 'birth_year', 'birth_date', 'notes', 'created_at']
const NOTE_COLS = ['id', 'person_id', 'topic', 'markdown', 'updated_at']
const CHAT_COLS = ['id', 'person_ids', 'question', 'context_pack', 'answer', 'tier', 'created_at']

function withDefaults(rows: Rows): Rows {
  return rows.map((h) => ({
    time: '',
    source: '',
    body_part: '',
    side: '',
    severity: null,
    tags: '',
    value: null,
    value2: null,
    unit: '',
    analyte: '',
    ref_low: null,
    ref_high: null,
    flag: '',
    value_text: '',
    conditions: '',
    details: '',
    ...h,
  }))
}

/**
 * Attachment rows, skipping any whose entry is not here: ON CONFLICT does not cover foreign-key
 * violations, so a plain INSERT OR IGNORE would throw on an orphan row from a damaged file.
 *
 * Only metadata travels in a dump. Rows whose bytes this device does not have show as missing
 * until the backup folder hands them over (attachments/mirror.ts).
 */
async function insertAttachmentRows(db: Database, rows: Rows): Promise<void> {
  const cols = ATTACHMENT_COLS.join(',')
  for (const a of rows) {
    await db.exec(
      `INSERT OR IGNORE INTO attachment(${cols})
       SELECT ${ATTACHMENT_COLS.map(() => '?').join(',')}
       WHERE EXISTS (SELECT 1 FROM health_log WHERE id = ?)`,
      [...ATTACHMENT_COLS.map((c) => a[c] ?? null), a.health_log_id ?? null],
    )
  }
}

/**
 * One genome file (gzipped raw text, already checked against its manifest entry) into the person's
 * genotypes. The original is kept so this browser's own backups ship it too.
 */
export async function restoreGenome(
  db: Database,
  g: GenomeEntry,
  gz: Uint8Array,
  onProgress: Progress,
  at: { n: number; total: number },
): Promise<void> {
  const text = strFromU8(gunzipSync(gz))
  onProgress('restore.parsingGenome', at)
  const r = await parseRawText(text, undefined, g.kind === 'original' ? g.provider : 'generic')
  onProgress('restore.storingCalls', { n: r.calls.length.toLocaleString() })
  await storeCalls(db, g.person_id, r.calls)
  if (g.kind === 'original') await db.filePut(genomeBlobName(await sha256Hex(text)), gz)
}

/** Ids of everyone who is deleted, after merging the deletions a file carries. */
async function mergeDeletions(db: Database, rows: unknown): Promise<Set<string>> {
  const before = await existingIds(db, 'person')
  const list = readDeletions(rows)
  if (list.length) await db.deletePeople(list)
  const after = await existingIds(db, 'person')
  // The files of whoever just went: genomes and documents nothing refers to any more.
  if (after.size < before.size) await pruneBlobs(db)
  const gone = await db.query('SELECT person_id FROM person_deletion WHERE n % 2 = 1')
  return new Set(gone.map((r) => r.person_id as string))
}

/** The file without anything about the people in `gone`. */
function withoutPeople(c: Container, gone: Set<string>): Container {
  if (!gone.size) return c
  const j = c.journal
  const here = (key: string) => (r: unknown) => !gone.has((r as Record<string, unknown>)[key] as string)
  return {
    ...c,
    manifest: { ...c.manifest, genomes: c.manifest.genomes.filter(here('person_id')) },
    journal: {
      ...j,
      persons: j.persons.filter(here('id')),
      relationships: j.relationships.filter(here('parentId')).filter(here('childId')),
      source_files: j.source_files.filter(here('person_id')),
      consents: j.consents.filter(here('subject')),
      health_log: j.health_log.filter(here('person_id')),
      attachments: j.attachments?.filter(here('person_id')),
      notes: j.notes.filter(here('person_id')),
      chats: j.chats.filter(
        (r) =>
          !String((r as Record<string, unknown>).person_ids ?? '')
            .split(',')
            .some((id) => gone.has(id)),
      ),
    },
  }
}

export async function restoreContainer(
  db: Database,
  file: Container,
  onProgress: Progress = () => {},
  loadGenome: LoadGenome = async () => null,
): Promise<RestoreResult> {
  const gone = await mergeDeletions(db, file.journal.deletions)
  const c = withoutPeople(file, gone)
  const j = c.journal
  const hadGenotypes = await personsWithGenotypes(db)
  const before = await existingIds(db, 'person')
  // birth_date came later: an older dump's people have none.
  await insertRows(
    db,
    'person',
    PERSON_COLS,
    (j.persons as Rows).map((p) => ({ birth_date: '', ...p })),
  )
  for (const r of j.relationships as { parentId: string; childId: string }[])
    await setParent(db, r.parentId, r.childId)
  for (const s of j.source_files as Rows)
    await insertSourceFile(db, {
      id: s.id as string,
      personId: s.person_id as string,
      provider: s.provider as SourceFile['provider'],
      build: s.build as string,
      sha256: s.sha256 as string,
      originalName: s.original_name as string,
      rowCount: s.row_count as number,
      importedAt: s.imported_at as string,
    })
  await insertRows(db, 'health_log', HEALTH_COLS, withDefaults(j.health_log as Rows))
  await insertAttachmentRows(db, (j.attachments ?? []) as Rows)
  await insertRows(db, 'note', NOTE_COLS, j.notes as Rows)
  await insertRows(db, 'chat', CHAT_COLS, j.chats as Rows)
  await insertConsents(db, j.consents as Rows)
  for (const s of j.sharing_log as Rows) {
    await db.exec(
      `INSERT INTO sharing_log(kind,destination,payload,created_at) SELECT ?,?,?,?
       WHERE NOT EXISTS (SELECT 1 FROM sharing_log WHERE kind=? AND destination=? AND created_at=?)`,
      [s.kind, s.destination, s.payload, s.created_at, s.kind, s.destination, s.created_at],
    )
  }
  let genomes = 0
  const missing = new Set<string>()
  const elsewhere: GenomeEntry[] = []
  for (const g of c.manifest.genomes) {
    if (hadGenotypes.has(g.person_id)) continue
    let gz: Uint8Array | null = c.genomes[g.path] ?? null
    if (!gz && c.manifest.external_genomes) {
      onProgress('restore.fetchingGenome', { n: genomes + 1, total: c.manifest.genomes.length })
      const fetched = await loadGenome(g)
      // Not in the folder yet (the other device is still uploading it): this person keeps no
      // genotypes for now, and the next load, which skips people who have them, tries again.
      if (!fetched) {
        elsewhere.push(g)
        continue
      }
      if ((await sha256(fetched)) === g.sha256) gz = fetched
    }
    if (!gz) {
      missing.add(g.person_id)
      continue
    }
    await restoreGenome(db, g, gz, onProgress, { n: genomes + 1, total: c.manifest.genomes.length })
    genomes++
  }
  const after = await existingIds(db, 'person')
  const name = (id: string) => {
    const p = (file.journal.persons as Rows).find((x) => x.id === id)
    return p ? (p.display_name as string) || (p.label as string) : id
  }
  return {
    people: after.size - before.size,
    genomes,
    missing: [...missing].map((id) => ({ id, name: name(id) })),
    elsewhere: elsewhere.map((entry) => ({
      entry,
      name: name(entry.person_id),
      textSha: (j.source_files as Rows).find((s) => s.id === entry.source_file_id)?.sha256 as
        | string
        | undefined,
    })),
    deleted: (file.journal.persons as Rows)
      .map((p) => p.id as string)
      .filter((id) => gone.has(id))
      .map((id) => ({ id, name: name(id) })),
    version: 2,
    exportedAt: c.header.exported_at,
  }
}

async function restoreV1(db: Database, dump: DumpV1, onProgress: Progress): Promise<RestoreResult> {
  const calls = expandDump(dump)
  const existing = await existingIds(db, 'person')
  const gone = await mergeDeletions(db, [])
  const added = new Set<string>()
  const deleted: RestoreResult['deleted'] = []
  for (const p of dump.persons as Person[]) {
    if (gone.has(p.id)) {
      deleted.push({ id: p.id, name: p.displayName || p.label })
      continue
    }
    if (existing.has(p.id)) continue
    added.add(p.id)
    await db.exec(
      'INSERT INTO person(id,label,display_name,sex,birth_year,notes,created_at) VALUES (?,?,?,?,?,?,?)',
      [p.id, p.label, p.displayName, p.sex, p.birthYear, p.notes, p.createdAt],
    )
    const sf = dump.source_files.find((s) => s.personId === p.id)
    onProgress('restore.storingGenotypes', { name: p.displayName })
    await importCalls(
      db,
      p.id,
      {
        provider: sf?.provider ?? 'generic',
        build: sf?.build ?? '37',
        sha256: sf?.sha256 ?? '',
        originalName: sf?.originalName ?? 'dump-v1',
      },
      calls[p.id] ?? [],
    )
  }
  for (const r of dump.relationships)
    if (!gone.has(r.parentId) && !gone.has(r.childId)) await setParent(db, r.parentId, r.childId)
  await insertRows(
    db,
    'health_log',
    HEALTH_COLS,
    withDefaults(((dump.health_log ?? []) as Rows).filter((h) => added.has(h.person_id as string))),
  )
  await insertConsents(
    db,
    (dump.consents as Rows).filter((c) => !gone.has(c.subject as string)),
  )
  return {
    people: added.size,
    genomes: added.size,
    missing: [],
    elsewhere: [],
    deleted,
    version: 1,
    exportedAt: dump.exported_at,
  }
}

/**
 * After a repair (Database.repair) every person is without genotypes, but the genome files kept
 * beside the database survived it: each person's latest original (`genome-<sha>.gz`, named by its
 * source_file row) or, for someone imported before originals were kept, the rebuilt copy
 * (`generic-<person>-<rows>.gz`). Returns how many people got their genotypes back.
 */
export async function rebuildGenomesFromCache(
  db: Database,
  onProgress: Progress = () => {},
): Promise<number> {
  const people = (await db.query(
    `SELECT p.id FROM person p WHERE NOT EXISTS (SELECT 1 FROM genotype g WHERE g.person_id = p.id)`,
  )) as { id: string }[]
  const cached = await db.fileList()
  let n = 0
  for (const [i, { id }] of people.entries()) {
    const sf = await db.one(
      'SELECT id, provider, build, sha256 FROM source_file WHERE person_id = ? ORDER BY imported_at DESC LIMIT 1',
      [id],
    )
    const original = sf ? await db.fileGet(genomeBlobName(sf.sha256 as string)) : null
    const rebuilt = original ? null : cached.find((f) => f.startsWith(`generic-${id}-`))
    const gz = original ?? (rebuilt ? await db.fileGet(rebuilt) : null)
    if (!gz) continue
    const entry: GenomeEntry = {
      path: '',
      sha256: '',
      person_id: id,
      source_file_id: original ? (sf?.id as string) : null,
      provider: original ? (sf?.provider as GenomeEntry['provider']) : 'generic',
      build: original ? (sf?.build as string) : '37',
      kind: original ? 'original' : 'reconstructed',
    }
    await restoreGenome(db, entry, gz, onProgress, { n: i + 1, total: people.length })
    n++
  }
  return n
}
