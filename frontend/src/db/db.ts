import type { StartupLog } from '../app/startup'
import type { Deletion } from './deletions'
import { SCHEMA_SQL, SCHEMA_VERSION } from './schema'

/** Matches OPFS_ATTEMPTS in db.worker.ts (a worker module cannot be imported here). */
const STORAGE_ATTEMPTS = 10

/**
 * Main-thread handle to the SQLite worker (db.worker.ts). One request in flight at a time is not
 * required — requests are matched by id — but the worker executes them sequentially.
 */
export type Row = Record<string, unknown>

type Pending = { resolve: (v: unknown) => void; reject: (e: Error) => void; onProgress?: (n: number) => void }

export interface OpenOptions {
  /** Fires if a newer tab claims the database; this instance is dead from then on. */
  onTakenOver?: () => void
  /** Memory only, no lock, no OPFS: the portable archive. */
  memory?: boolean
  /** Where sqlite3.wasm lives when the worker cannot find it next to itself (inline worker). */
  wasmUrl?: string
  /** A worker constructor other than the bundled module worker (the archive inlines it). */
  worker?: () => Worker
  /** Reports each stage (tab lock, SQLite engine, storage, schema) for the start screen. */
  log?: StartupLog
}

/** SQLite's words for a damaged file: SQLITE_CORRUPT ("database disk image is malformed"), NOTADB. */
export const isCorrupt = (e: unknown) =>
  /malformed|SQLITE_CORRUPT|SQLITE_NOTADB|not a database/i.test(e instanceof Error ? e.message : String(e))

/** Opening found the database file damaged; `db` is open and can `repair()` it. */
export class CorruptDatabaseError extends Error {
  constructor(
    readonly db: Database,
    cause: unknown,
  ) {
    super(cause instanceof Error ? cause.message : String(cause))
  }
}

export class Database {
  private nextId = 1
  private readonly pending = new Map<number, Pending>()
  private readonly listeners = new Set<() => void>()
  private readonly corruptListeners = new Set<() => void>()

  private constructor(
    private readonly worker: Worker,
    readonly persistent: boolean,
    /** Why the database is not persistent ('' when it is). */
    readonly reason = '',
  ) {}

  private static instance: Promise<Database> | null = null

  /** How long a new tab waits for the owner to hand over before stealing the lock. */
  static readonly TAKEOVER_GRACE_MS = 1500

  /** Singleton: React StrictMode runs effects twice in dev, and the OPFS VFS allows one connection. */
  static open(opts: OpenOptions = {}): Promise<Database> {
    Database.instance ??= Database.openOnce(opts)
    return Database.instance
  }

  /** `?profile=name` selects a separate local database (a second family, or a dev sandbox). */
  static profile(): string {
    const p = new URLSearchParams(location.search).get('profile') ?? 'default'
    return /^[a-z0-9_-]{1,32}$/i.test(p) ? p : 'default'
  }

  private static async openOnce(opts: OpenOptions): Promise<Database> {
    const profile = Database.profile()
    const name = `hearth-db-${profile}`
    let release = () => {}
    let channel: BroadcastChannel | null = null
    let lost = () => {} // called when a newer tab steals our lock
    const log = opts.log
    if (!opts.memory) {
      log?.begin('lock')
      // One tab owns the database at a time: the OPFS SAH pool needs exclusive handles. The newest
      // tab always wins (WhatsApp Web style): it asks the current owner to let go over a
      // BroadcastChannel and waits briefly for the Web Lock; if the owner does not answer — a tab
      // running older code, or a parked page — it steals the lock. The browser also releases the
      // lock when the owning tab closes.
      channel = new BroadcastChannel(name)
      channel.postMessage('takeover')
      const hold = (lock: Lock | null) => {
        if (!lock) return
        return new Promise<void>((r) => {
          release = r
        })
      }
      let stealing = false
      const acquired = await new Promise<boolean>((resolve) => {
        const timer = setTimeout(() => resolve(false), Database.TAKEOVER_GRACE_MS)
        navigator.locks
          .request(name, (lock) => {
            clearTimeout(timer)
            resolve(true)
            return hold(lock)
          })
          // Rejects when a newer tab steals from us — or when we steal ourselves (then ignore).
          .catch(() => !stealing && lost())
      })
      log?.end('lock')
      if (!acquired) {
        log?.begin('takeover')
        stealing = true
        await new Promise<void>((resolve) => {
          navigator.locks
            .request(name, { steal: true }, (lock) => {
              resolve()
              return hold(lock)
            })
            .catch(() => lost())
        })
        // The previous owner learns of the steal asynchronously; let it terminate its worker
        // before we ask OPFS for the same access handles.
        await new Promise((r) => setTimeout(r, 300))
        log?.end('takeover')
      }
    }
    const worker = opts.worker
      ? opts.worker()
      : new Worker(new URL('./db.worker.ts', import.meta.url), { type: 'module' })
    const db = new Database(worker, false)
    let ready: Database | undefined // assigned after the open handshake; shutdown may run before
    const shutdown = () => {
      worker.terminate()
      db.failPending('database closed')
      ready?.failPending('database closed')
      release()
    }
    // The OPFS SAH pool holds exclusive sync access handles; a page parked in the back-forward
    // cache would otherwise keep them and block the next load from opening the database.
    window.addEventListener('pagehide', shutdown)
    const takenOver = () => {
      shutdown()
      opts.onTakenOver?.()
    }
    if (channel) channel.onmessage = (ev) => ev.data === 'takeover' && takenOver()
    lost = takenOver
    worker.onmessage = (ev) => db.onMessage(ev.data)
    log?.begin('engine')
    const { persistent, reason } = (await db.send(
      { op: 'open', profile, memory: opts.memory, wasmUrl: opts.wasmUrl },
      (code) => {
        if (code === 0) {
          log?.end('engine')
          if (!opts.memory) log?.begin('storage', { attempt: 1, of: STORAGE_ATTEMPTS })
        } else if (code > 1) log?.begin('storage', { attempt: code, of: STORAGE_ATTEMPTS })
      },
    )) as { persistent: boolean; reason: string }
    log?.end('storage')
    log?.begin('schema')
    if (!persistent && !opts.memory) console.warn('[hearth db] not persistent —', reason)
    ready = new Database(worker, persistent, reason)
    // Re-point the worker at the final instance's pending map.
    worker.onmessage = (ev) => ready.onMessage(ev.data)
    try {
      await Database.prepare(ready)
    } catch (e) {
      // A damaged file opens but fails its first statement: the app offers to repair it.
      if (isCorrupt(e)) throw new CorruptDatabaseError(ready, e)
      throw e
    }
    log?.end('schema')
    return ready
  }

  /** Schema, additive migrations and the meta rows every database has; safe to run again. */
  private static async prepare(db: Database): Promise<void> {
    await db.exec('PRAGMA foreign_keys = ON')
    await db.exec(SCHEMA_SQL)
    // Revoking a consent deletes it; rows stamped by the old flag-only revoke are dead weight.
    await db.exec('DELETE FROM consent WHERE revoked_at IS NOT NULL')
    // Duplicates from before grantConsent was idempotent: keep the earliest record of each.
    await db.exec(
      'DELETE FROM consent WHERE id NOT IN (SELECT MIN(id) FROM consent GROUP BY kind, version, subject)',
    )
    // Additive column migrations: CREATE TABLE IF NOT EXISTS leaves existing tables untouched.
    for (const col of [
      "source TEXT NOT NULL DEFAULT ''",
      "body_part TEXT NOT NULL DEFAULT ''",
      'severity INTEGER',
      "tags TEXT NOT NULL DEFAULT ''",
      'value REAL',
      'value2 REAL',
      "unit TEXT NOT NULL DEFAULT ''",
      "time TEXT NOT NULL DEFAULT ''",
      "side TEXT NOT NULL DEFAULT ''",
      "analyte TEXT NOT NULL DEFAULT ''",
      'ref_low REAL',
      'ref_high REAL',
      "flag TEXT NOT NULL DEFAULT ''",
      "value_text TEXT NOT NULL DEFAULT ''",
      "conditions TEXT NOT NULL DEFAULT ''",
      "details TEXT NOT NULL DEFAULT ''",
    ]) {
      await db.exec(`ALTER TABLE health_log ADD COLUMN ${col}`).catch(() => {})
    }
    // Added after the native apps first shipped; a full date for growth curves (birth_year stays).
    await db.exec("ALTER TABLE person ADD COLUMN birth_date TEXT NOT NULL DEFAULT ''").catch(() => {})
    // CSV imports used to start an entry's text with "Imported: 11200 g" after converting a reading;
    // the entry's value and unit already say it. Drop that first line, keep any note after it.
    await db.exec(
      `UPDATE health_log SET body = CASE WHEN instr(body, char(10)) > 0
         THEN substr(body, instr(body, char(10)) + 1) ELSE '' END
       WHERE source LIKE 'csv:%' AND body LIKE 'Imported: %'`,
    )
    await db.exec('INSERT OR IGNORE INTO meta(key, value) VALUES (?, ?)', [
      'schema_version',
      String(SCHEMA_VERSION),
    ])
    // Identifies this browser profile in backup headers (random, not derived from hardware).
    await db.exec('INSERT OR IGNORE INTO meta(key, value) VALUES (?, ?)', ['device', crypto.randomUUID()])
    await db.exec('INSERT OR IGNORE INTO meta(key, value) VALUES (?, ?)', ['generation', '0'])
  }

  /**
   * SQLite's quick_check over the whole file. Damage in pages no query reads (an index, a far
   * corner of the genotype table) raises no error until something does; this finds it. On damage
   * the corrupt listeners fire, which puts the repair screen up.
   */
  async check(): Promise<boolean> {
    let ok = false
    try {
      ok = (await this.query('PRAGMA quick_check(1)'))[0]?.quick_check === 'ok'
    } catch {
      // a damaged file can fail the check itself; onMessage has told the listeners already
      return false
    }
    if (!ok) for (const l of this.corruptListeners) l()
    return ok
  }

  /** Fires when a statement finds the database file damaged (SQLITE_CORRUPT). */
  onCorrupt(listener: () => void): () => void {
    this.corruptListeners.add(listener)
    return () => this.corruptListeners.delete(listener)
  }

  /**
   * Replaces a damaged database with a fresh one holding everything that could still be read
   * (db.worker.ts `repair`): every table but genotypes, inserted again by column name with foreign
   * keys off, since an orphan row is better kept than lost here. Genotypes come back from the
   * original genome files kept beside the database, or from a backup (see repair.ts).
   */
  async repair(): Promise<{ rows: Record<string, number>; lost: string[] }> {
    const { tables, lost } = (await this.send({ op: 'repair' })) as {
      tables: Record<string, Row[]>
      lost: string[]
    }
    await Database.prepare(this)
    const rows: Record<string, number> = {}
    await this.send({ op: 'exec', sql: 'PRAGMA foreign_keys = OFF' })
    for (const [table, list] of Object.entries(tables)) {
      const have = new Set(
        ((await this.query(`PRAGMA table_info("${table.replace(/"/g, '""')}")`)) as Row[]).map(
          (c) => c.name as string,
        ),
      )
      if (!have.size) continue
      // Cached counts would describe the genotypes that are gone.
      const keep = table === 'meta' ? list.filter((r) => r.key !== 'genotype_counts') : list
      // Meta first written by prepare() (device, generation) gives way to the old values.
      const verb = table === 'meta' ? 'INSERT OR REPLACE' : 'INSERT OR IGNORE'
      let n = 0
      for (const r of keep) {
        const cols = Object.keys(r).filter((c) => have.has(c))
        if (!cols.length) continue
        try {
          await this.send({
            op: 'exec',
            sql: `${verb} INTO "${table}"(${cols.map((c) => `"${c}"`).join(',')}) VALUES (${cols.map(() => '?').join(',')})`,
            bind: cols.map((c) => r[c]),
          })
          n++
        } catch {
          // a row the new schema refuses (a constraint): it stays behind
        }
      }
      rows[table] = n
    }
    await this.send({ op: 'exec', sql: 'PRAGMA foreign_keys = ON' })
    return { rows, lost }
  }

  private failPending(why: string) {
    for (const p of this.pending.values()) p.reject(new Error(why))
    this.pending.clear()
  }

  private onMessage(msg: { id: number; ok?: boolean; result?: unknown; error?: string; progress?: number }) {
    const p = this.pending.get(msg.id)
    if (!p) return
    if (typeof msg.progress === 'number') {
      p.onProgress?.(msg.progress)
      return
    }
    this.pending.delete(msg.id)
    if (msg.ok) p.resolve(msg.result)
    else {
      p.reject(new Error(msg.error ?? 'db error'))
      if (isCorrupt(msg.error)) for (const l of this.corruptListeners) l()
    }
  }

  private send(req: Record<string, unknown>, onProgress?: (n: number) => void): Promise<unknown> {
    const id = this.nextId++
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject, onProgress })
      this.worker.postMessage({ id, ...req })
    })
  }

  /** Called after every write to user data (the worker bumps meta.generation at the same time). */
  onChange(listener: () => void): () => void {
    this.listeners.add(listener)
    return () => this.listeners.delete(listener)
  }

  private changed() {
    for (const l of this.listeners) l()
  }

  async exec(sql: string, bind?: unknown[]): Promise<void> {
    if (await this.send({ op: 'exec', sql, bind })) this.changed()
  }

  /** Merges deletions and removes the people they name, atomically (deletions.ts). */
  async deletePeople(list: Deletion[]): Promise<void> {
    if (await this.send({ op: 'delete-people', list })) this.changed()
  }

  async query<T extends Row = Row>(sql: string, bind?: unknown[]): Promise<T[]> {
    return ((await this.send({ op: 'query', sql, bind })) as T[]) ?? []
  }

  async one<T extends Row = Row>(sql: string, bind?: unknown[]): Promise<T | undefined> {
    return (await this.query<T>(sql, bind))[0]
  }

  /** Prepared-statement insert of every row inside one transaction, in the worker. */
  async bulkInsert(
    table: string,
    cols: string[],
    rows: unknown[][],
    opts: { onProgress?: (n: number) => void; sortBy?: string[]; before?: string; after?: string } = {},
  ): Promise<void> {
    const sql = `INSERT OR REPLACE INTO ${table}(${cols.join(',')}) VALUES (${cols.map(() => '?').join(',')})`
    const sortBy = opts.sortBy?.map((c) => cols.indexOf(c)).filter((i) => i >= 0)
    await this.send(
      { op: 'bulk', sql, rows, sortBy, before: opts.before, after: opts.after },
      opts.onProgress,
    )
    opts.onProgress?.(rows.length)
    this.changed()
  }

  // ---- file cache next to the database (original genome files, see dump-v2.md) ---------------

  async filePut(name: string, bytes: Uint8Array): Promise<void> {
    await this.send({ op: 'file-put', name, bytes })
  }

  async fileGet(name: string): Promise<Uint8Array | null> {
    return (await this.send({ op: 'file-get', name })) as Uint8Array | null
  }

  async fileDelete(name: string): Promise<void> {
    await this.send({ op: 'file-delete', name })
  }

  async fileList(): Promise<string[]> {
    return (await this.send({ op: 'file-list' })) as string[]
  }

  /** A person's genotypes as gzipped generic provider text, built inside the worker. */
  async genomeGz(personId: string): Promise<Uint8Array> {
    return (await this.send({ op: 'genome-gz', personId })) as Uint8Array
  }

  /** The wide genotype table (one column per person) as CSV or JSON Lines bytes, built in the worker. */
  async genotypeTable(
    columns: { id: string; name: string }[],
    format: 'csv' | 'jsonl',
    shared: boolean,
  ): Promise<{ bytes: Uint8Array; rows: number }> {
    return (await this.send({ op: 'genotype-table', columns, format, shared })) as {
      bytes: Uint8Array
      rows: number
    }
  }
}
