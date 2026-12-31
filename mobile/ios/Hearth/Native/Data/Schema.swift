/// The database schema, copied verbatim from `frontend/src/db/schema.ts` (ADR 0010). The web app is
/// the reference: change it there first, then paste the new text here. `SchemaTests` compares the
/// two, so a copy that drifts fails the build's tests instead of writing rows the others cannot read.
/// What runs is `IOS_SCHEMA_SQL`, which stores genotypes in less space (ADR 0012).
let SCHEMA_SQL = """

CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS person (
  id TEXT PRIMARY KEY, label TEXT NOT NULL, display_name TEXT NOT NULL, sex TEXT NOT NULL,
  birth_year INTEGER, notes TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL,
  birth_date TEXT NOT NULL DEFAULT ''
);
CREATE TABLE IF NOT EXISTS relationship (
  parent_id TEXT NOT NULL REFERENCES person(id) ON DELETE CASCADE,
  child_id TEXT NOT NULL REFERENCES person(id) ON DELETE CASCADE,
  PRIMARY KEY (parent_id, child_id)
);
CREATE TABLE IF NOT EXISTS source_file (
  id TEXT PRIMARY KEY, person_id TEXT NOT NULL REFERENCES person(id) ON DELETE CASCADE,
  provider TEXT NOT NULL, build TEXT NOT NULL, sha256 TEXT NOT NULL, original_name TEXT NOT NULL,
  row_count INTEGER NOT NULL, imported_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS genotype (
  person_id TEXT NOT NULL REFERENCES person(id) ON DELETE CASCADE,
  rsid TEXT NOT NULL, chromosome TEXT NOT NULL, position INTEGER NOT NULL,
  a1 TEXT NOT NULL, a2 TEXT NOT NULL,
  PRIMARY KEY (person_id, rsid)
) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS genotype_rsid ON genotype(rsid);
CREATE TABLE IF NOT EXISTS consent (
  id INTEGER PRIMARY KEY, kind TEXT NOT NULL, version INTEGER NOT NULL, subject TEXT NOT NULL DEFAULT '',
  granted_at TEXT NOT NULL, revoked_at TEXT -- legacy, always NULL: revoking deletes the row
);
CREATE TABLE IF NOT EXISTS health_log (
  id TEXT PRIMARY KEY, person_id TEXT NOT NULL REFERENCES person(id) ON DELETE CASCADE,
  date TEXT NOT NULL, time TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL, title TEXT NOT NULL, body TEXT NOT NULL,
  source TEXT NOT NULL DEFAULT '', body_part TEXT NOT NULL DEFAULT '', side TEXT NOT NULL DEFAULT '', severity INTEGER,
  tags TEXT NOT NULL DEFAULT '', value REAL, value2 REAL, unit TEXT NOT NULL DEFAULT '',
  analyte TEXT NOT NULL DEFAULT '', ref_low REAL, ref_high REAL, flag TEXT NOT NULL DEFAULT '',
  value_text TEXT NOT NULL DEFAULT '', conditions TEXT NOT NULL DEFAULT '',
  details TEXT NOT NULL DEFAULT '',
  created_at TEXT NOT NULL
);
/* Added after schema version 1; created idempotently like every other table. The bytes live in
   the OPFS file cache as att-<sha256>.bin, never in a BLOB column (ADR 0001). */
CREATE TABLE IF NOT EXISTS attachment (
  id TEXT PRIMARY KEY,
  health_log_id TEXT NOT NULL REFERENCES health_log(id) ON DELETE CASCADE,
  person_id TEXT NOT NULL REFERENCES person(id) ON DELETE CASCADE,
  sha256 TEXT NOT NULL, -- of the plaintext bytes: identity, dedup key and integrity check
  mime TEXT NOT NULL, bytes INTEGER NOT NULL,
  name TEXT NOT NULL, -- display only; never used to build a file name
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS attachment_entry ON attachment(health_log_id);
CREATE INDEX IF NOT EXISTS attachment_sha ON attachment(sha256);
CREATE TABLE IF NOT EXISTS note (
  id TEXT PRIMARY KEY, person_id TEXT, topic TEXT NOT NULL, markdown TEXT NOT NULL, updated_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS chat (
  id TEXT PRIMARY KEY, person_ids TEXT NOT NULL, question TEXT NOT NULL, context_pack TEXT NOT NULL,
  answer TEXT NOT NULL DEFAULT '', tier TEXT NOT NULL, created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS sharing_log (
  id INTEGER PRIMARY KEY, kind TEXT NOT NULL, destination TEXT NOT NULL, payload TEXT NOT NULL, created_at TEXT NOT NULL
);
/* Who was deleted, so that a backup which still has them does not bring them back: an odd n is
   deleted, an even one brought back, the higher of two devices' counts wins (db/deletions.ts). */
CREATE TABLE IF NOT EXISTS person_deletion (
  person_id TEXT PRIMARY KEY, n INTEGER NOT NULL
);

"""

/// person columns added after the native apps first shipped; db.ts adds the same ones.
let PERSON_ADDED_COLUMNS = ["birth_date TEXT NOT NULL DEFAULT ''"]

/// health_log columns added after the native apps first shipped; db.ts adds the same ones.
let HEALTH_LOG_ADDED_COLUMNS = [
    "side TEXT NOT NULL DEFAULT ''",
    "analyte TEXT NOT NULL DEFAULT ''",
    "ref_low REAL",
    "ref_high REAL",
    "flag TEXT NOT NULL DEFAULT ''",
    "value_text TEXT NOT NULL DEFAULT ''",
    "conditions TEXT NOT NULL DEFAULT ''",
    "details TEXT NOT NULL DEFAULT ''",
]

/// The web's genotype table, as it stands in `SCHEMA_SQL` (`SchemaTests` checks that it does).
let WEB_GENOTYPE_SQL = """
CREATE TABLE IF NOT EXISTS genotype (
  person_id TEXT NOT NULL REFERENCES person(id) ON DELETE CASCADE,
  rsid TEXT NOT NULL, chromosome TEXT NOT NULL, position INTEGER NOT NULL,
  a1 TEXT NOT NULL, a2 TEXT NOT NULL,
  PRIMARY KEY (person_id, rsid)
) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS genotype_rsid ON genotype(rsid);
"""

/// How this app stores genotypes (ADR 0012): the 36-character person id once per person, not twice
/// per marker, which takes a genome from about 80 MB to 33.
let GENOTYPE_TABLES_SQL = """
CREATE TABLE IF NOT EXISTS genotype_person (
  key INTEGER PRIMARY KEY, person_id TEXT NOT NULL UNIQUE REFERENCES person(id) ON DELETE CASCADE
);
CREATE TABLE IF NOT EXISTS genotype_row (
  person_key INTEGER NOT NULL REFERENCES genotype_person(key) ON DELETE CASCADE,
  rsid TEXT NOT NULL, chromosome TEXT NOT NULL, position INTEGER NOT NULL,
  a1 TEXT NOT NULL, a2 TEXT NOT NULL,
  PRIMARY KEY (person_key, rsid)
) WITHOUT ROWID;
"""

/// `genotype` is a view with the web table's columns, so every query reads as it does there. In a
/// database not converted yet (`Db.compactGenotypes`) it is still the table, and this does nothing.
let GENOTYPE_VIEW_SQL = """
CREATE VIEW IF NOT EXISTS genotype AS
  SELECT k.person_id, r.rsid, r.chromosome, r.position, r.a1, r.a2
  FROM genotype_row r JOIN genotype_person k ON k.key = r.person_key;
"""

let IOS_SCHEMA_SQL = SCHEMA_SQL.replacingOccurrences(of: WEB_GENOTYPE_SQL, with: GENOTYPE_TABLES_SQL + "\n" + GENOTYPE_VIEW_SQL)
