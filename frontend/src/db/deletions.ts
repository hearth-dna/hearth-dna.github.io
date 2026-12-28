/**
 * Deleting a person has to reach the other devices. Loading a backup only ever adds, so without a
 * record of the deletion the next snapshot that still has the person would bring them back.
 *
 * `person_deletion` counts, per person, how often they were deleted and brought back: an odd `n` is
 * deleted, an even one is back, and of two devices' counts the higher wins. No clock is involved,
 * and merging the same list twice, or in another order, ends in the same place. Shared by the
 * worker, which runs this in one transaction, and the tests.
 */
export interface Deletion {
  person_id: string
  n: number
}

export interface SqlRunner {
  exec: (sql: string, bind?: unknown[]) => void
  /** The first column of every row. */
  values: (sql: string, bind?: unknown[]) => unknown[]
}

/** Rows a backup file claims are deletions; anything malformed is left out. */
export const readDeletions = (rows: unknown): Deletion[] =>
  (Array.isArray(rows) ? (rows as Partial<Deletion>[]) : []).filter(
    (r): r is Deletion => typeof r?.person_id === 'string' && Number.isSafeInteger(r.n) && (r.n ?? 0) > 0,
  )

/**
 * Merges `list` and removes whoever is deleted by it and still here, with everything that is about
 * them: genotypes, entries, documents and links (ON DELETE CASCADE), notes, consents and every
 * question that included them. Returns whether anything changed. The caller holds the transaction.
 */
export function applyDeletions(db: SqlRunner, list: Deletion[]): boolean {
  let changed = false
  for (const { person_id, n } of list) {
    const known = Number(db.values('SELECT n FROM person_deletion WHERE person_id = ?', [person_id])[0] ?? 0)
    if (n <= known) continue
    db.exec('INSERT OR REPLACE INTO person_deletion(person_id, n) VALUES (?, ?)', [person_id, n])
    changed = true
  }
  const gone = db.values(
    'SELECT id FROM person WHERE id IN (SELECT person_id FROM person_deletion WHERE n % 2 = 1)',
  )
  if (!gone.length) return changed
  // Taking a genome's 700k rows out of the rsid index one by one costs more than the delete itself;
  // building it again for the people who stay takes about a second each.
  const indexed = gone.some(
    (id) => db.values('SELECT 1 FROM genotype WHERE person_id = ? LIMIT 1', [id]).length,
  )
  if (indexed) db.exec('DROP INDEX IF EXISTS genotype_rsid')
  for (const id of gone) {
    db.exec('DELETE FROM note WHERE person_id = ?', [id])
    db.exec('DELETE FROM consent WHERE subject = ?', [id])
    db.exec("DELETE FROM chat WHERE instr(',' || person_ids || ',', ',' || ? || ',') > 0", [id])
    db.exec('DELETE FROM genotype WHERE person_id = ?', [id])
    db.exec('DELETE FROM person WHERE id = ?', [id])
  }
  if (indexed) db.exec('CREATE INDEX IF NOT EXISTS genotype_rsid ON genotype(rsid)')
  return true
}
