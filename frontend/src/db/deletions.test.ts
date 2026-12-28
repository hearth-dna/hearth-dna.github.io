import sqlite3InitModule from '@sqlite.org/sqlite-wasm'
import { beforeAll, describe, expect, it } from 'vitest'
import type { Container } from '../export/container'
import { restoreBytes, restoreContainer } from '../export/restore'
import { buildSnapshot } from '../export/snapshot'
import type { Database } from './db'
import { applyDeletions, readDeletions } from './deletions'
import { bringBack, deletePerson } from './repo'
import { SCHEMA_SQL } from './schema'

type Sqlite = Awaited<ReturnType<typeof sqlite3InitModule>>
let sqlite3: Sqlite
beforeAll(async () => {
  sqlite3 = await sqlite3InitModule()
  // buildSnapshot asks which profile the page is on.
  Object.assign(globalThis, { location: { search: '' } })
})

/** A device: the real schema and SQL in a real SQLite, behind the calls the app makes. */
function device() {
  const raw = new sqlite3.oo1.DB(':memory:', 'c')
  raw.exec('PRAGMA foreign_keys = ON')
  raw.exec(SCHEMA_SQL)
  const query = async (sql: string, bind?: unknown[]) =>
    raw.exec({ sql, bind: bind as never, rowMode: 'object', returnValue: 'resultRows' })
  const files = new Map<string, Uint8Array>()
  const db = {
    exec: async (sql: string, bind?: unknown[]) => void raw.exec({ sql, bind: bind as never }),
    query,
    one: async (sql: string, bind?: unknown[]) => (await query(sql, bind))[0],
    deletePeople: async (list: never[]) =>
      void applyDeletions(
        {
          exec: (sql, bind) => void raw.exec({ sql, bind: bind as never }),
          values: (sql, bind) => raw.selectValues(sql, bind as never),
        },
        list,
      ),
    fileList: async () => [...files.keys()],
    filePut: async (n: string, b: Uint8Array) => void files.set(n, b),
    fileGet: async (n: string) => files.get(n) ?? null,
    fileDelete: async (n: string) => void files.delete(n),
    genomeGz: async () => new Uint8Array([1]),
  } as unknown as Database
  const count = (sql: string) => Number(raw.selectValue(sql))
  const people = () => raw.selectValues('SELECT id FROM person ORDER BY id')
  return { db, raw, files, count, people }
}

/** Ann and Bob, her son, with something about each in every table. */
function family(d: ReturnType<typeof device>) {
  for (const id of ['ann', 'bob'])
    d.raw.exec(`
      INSERT INTO person(id,label,display_name,sex,created_at) VALUES ('${id}','${id}','${id.toUpperCase()}','unknown','2020');
      INSERT INTO health_log(id,person_id,date,kind,title,body,created_at) VALUES ('h-${id}','${id}','2020','note','t','','2020');
      INSERT INTO attachment(id,health_log_id,person_id,sha256,mime,bytes,name,created_at) VALUES ('a-${id}','h-${id}','${id}','sha-${id}','m',1,'n','2020');
      INSERT INTO note(id,person_id,topic,markdown,updated_at) VALUES ('n-${id}','${id}','t','m','2020');
      INSERT INTO consent(kind,version,subject,granted_at) VALUES ('import_genome',1,'${id}','2020');
      INSERT INTO chat(id,person_ids,question,context_pack,tier,created_at) VALUES ('c-${id}','${id}','q','p','copy-out','2020');`)
  d.raw.exec(`
    INSERT INTO relationship VALUES ('ann','bob');
    INSERT INTO chat(id,person_ids,question,context_pack,tier,created_at) VALUES ('c-both','ann,bob','q','p','copy-out','2020');
    INSERT INTO consent(kind,version,subject,granted_at) VALUES ('first_launch',1,'','2020');`)
}

/** What a sync does: `to` loads everything `from` has. */
const load = async (from: ReturnType<typeof device>, to: ReturnType<typeof device>) =>
  restoreContainer(to.db, (await buildSnapshot(from.db, 'test')) as Container)

describe('deleting a person', () => {
  it('takes everything about them and nothing about anyone else', async () => {
    const a = device()
    family(a)
    a.raw.exec("INSERT INTO genotype VALUES ('bob','rs1','1',1,'A','G'), ('ann','rs1','1',1,'A','A')")
    a.files.set('att-sha-bob.bin', new Uint8Array())
    a.files.set('att-sha-ann.bin', new Uint8Array())
    await deletePerson(a.db, 'bob')
    expect(a.people()).toEqual(['ann'])
    for (const t of ['health_log', 'attachment', 'note', 'chat', 'genotype'])
      expect(a.count(`SELECT COUNT(*) FROM ${t}`), t).toBe(1)
    expect(a.raw.selectValues('SELECT subject FROM consent ORDER BY id')).toEqual(['ann', ''])
    expect(a.count('SELECT COUNT(*) FROM relationship')).toBe(0)
    expect([...a.files.keys()]).toEqual(['att-sha-ann.bin'])
    expect(a.count("SELECT COUNT(*) FROM sqlite_master WHERE name = 'genotype_rsid'")).toBe(1)
  })

  it('survives a backup that still has them, and reaches the device that wrote it', async () => {
    const [a, b] = [device(), device()]
    family(a)
    await load(a, b)
    await deletePerson(a.db, 'bob')
    const r = await load(b, a)
    expect(a.people()).toEqual(['ann'])
    expect(r.deleted).toEqual([{ id: 'bob', name: 'BOB' }])
    expect(a.count("SELECT COUNT(*) FROM consent WHERE subject = 'bob'")).toBe(0)
    expect(a.count('SELECT COUNT(*) FROM chat')).toBe(1)
    expect((await load(a, b)).deleted).toEqual([])
    expect(b.people()).toEqual(['ann'])
    // A third device that never had them still learns of it, and a stale one cannot undo it there.
    const [c, stale] = [device(), device()]
    family(stale)
    await load(b, c)
    await load(stale, c)
    expect(c.people()).toEqual(['ann'])
  })

  it('is undone only by asking, and that travels too', async () => {
    const [a, b, old] = [device(), device(), device()]
    family(a)
    await load(a, b)
    await load(a, old)
    await deletePerson(a.db, 'bob')
    await load(a, b)
    await bringBack(a.db, ['bob'])
    await load(old, a)
    expect(a.people()).toEqual(['ann', 'bob'])
    await load(b, a)
    expect(a.people()).toEqual(['ann', 'bob'])
    await load(a, b)
    expect(b.people()).toEqual(['ann', 'bob'])
    // And deleting them again wins over the earlier return.
    await deletePerson(b.db, 'bob')
    await load(b, a)
    expect(a.people()).toEqual(['ann'])
  })

  it('holds against an older dump v1', async () => {
    const a = device()
    family(a)
    await deletePerson(a.db, 'bob')
    const v1 = {
      format: 'hearth-dump',
      version: 1,
      exported_at: '2020',
      persons: ['ann', 'bob', 'cy'].map((id) => ({
        ...{ id, label: id, displayName: id, sex: 'unknown', birthYear: null, notes: '', createdAt: '2020' },
      })),
      relationships: [{ parentId: 'ann', childId: 'bob' }],
      source_files: [],
      snp_index: { rsids: [], chromosomes: [], positions: [] },
      genotypes: {},
      consents: [{ kind: 'import_genome', version: 1, subject: 'bob', grantedAt: '2020' }],
    }
    Object.assign(a.db, { bulkInsert: async () => {} })
    const gz = new Uint8Array(
      await new Response(
        new Blob([JSON.stringify(v1)]).stream().pipeThrough(new CompressionStream('gzip')),
      ).arrayBuffer(),
    )
    const r = await restoreBytes(a.db, gz, undefined)
    expect(a.people()).toEqual(['ann', 'cy'])
    expect(r.deleted).toEqual([{ id: 'bob', name: 'bob' }])
    expect(a.count("SELECT COUNT(*) FROM consent WHERE subject = 'bob'")).toBe(0)
  })

  it('ignores malformed deletions in a file', () => {
    expect(readDeletions(undefined)).toEqual([])
    expect(
      readDeletions([null, { person_id: 1, n: 1 }, { person_id: 'x', n: '1' }, { person_id: 'y', n: 1 }]),
    ).toEqual([{ person_id: 'y', n: 1 }])
  })
})
