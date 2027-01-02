import Foundation

/// What a restore did, for the message the user sees afterwards.
struct RestoreResult: Equatable {
    /// People that were not here before.
    let persons: Int
    /// Health log entries that were not here before.
    let healthEntries: Int
    /// Genomes loaded: only for people who had no genotypes here yet.
    let genomes: Int
    /// Attachment rows restored or already here, whose files a backup file does not carry (they
    /// travel in the backup folder, which this build does not read yet).
    let skippedAttachmentFiles: Int
    let exportedAt: String
    /// People whose genome file the backup listed but did not carry, and this phone does not have.
    var missing: [PersonRef] = []
    /// A folder snapshot's genomes that were not beside it: picked on their own, they load later.
    var elsewhere: [Elsewhere] = []
    /// People in the file who were deleted earlier, and so were not added (`Repo.bringBack` lets them in).
    var deleted: [PersonRef] = []
}

struct PersonRef: Equatable {
    let id: String
    let name: String
}

/// A genome a folder snapshot keeps beside itself. `textSha` is the sha256 of the original's text
/// (its `source_file` row): a copy that reached this phone decompressed, or compressed again, is
/// still known by it.
struct Elsewhere: Equatable {
    let entry: GenomeEntry
    let name: String
    var textSha: String?
}

/// Merges an opened dump v2 into the database, a port of `restoreContainer` in
/// `frontend/src/export/restore.ts`:
///
/// - a union by id: `INSERT OR IGNORE` per row, so whatever is already here is left alone and a
///   second restore of the same file adds nothing;
/// - except people deleted here or on the device that wrote the file: they are removed, and nothing
///   about them is taken from the file (`Repo.applyDeletions`);
/// - column names from the allowlists below, never from the file;
/// - health rows get `withDefaults()` for columns an older file lacks;
/// - an attachment row whose entry is absent is skipped, a consent is added only when no row with
///   the same kind, version and subject exists, and a sharing-log row only when no row with the same
///   kind, destination and time does;
/// - genotypes load only for people who have none yet, parsed with the manifest's provider for an
///   original file and as generic text otherwise; an original is kept as a blob so this phone's own
///   backups ship it too.
///
/// Unlike the web, everything happens in one transaction: a row that breaks a constraint (a
/// damaged file) rolls the whole restore back instead of leaving it half merged.
///
/// Attachment bytes come from the backup folder, which this build does not read; the result counts
/// them so the screen can say so. Slow with genomes in the file: call it off the main thread.
enum Restore {
    static let personCols = ["id", "label", "display_name", "sex", "birth_year", "birth_date", "notes", "created_at"]
    static let sourceFileCols = [
        "id", "person_id", "provider", "build", "sha256", "original_name", "row_count", "imported_at",
    ]
    static let healthCols = [
        "id", "person_id", "date", "time", "kind", "title", "body", "source", "body_part", "side",
        "severity", "tags", "value", "value2", "unit", "analyte", "ref_low", "ref_high", "flag",
        "value_text", "conditions", "details", "created_at",
    ]
    static let attachmentCols = ["id", "health_log_id", "person_id", "sha256", "mime", "bytes", "name", "created_at"]
    static let noteCols = ["id", "person_id", "topic", "markdown", "updated_at"]
    static let chatCols = ["id", "person_ids", "question", "context_pack", "answer", "tier", "created_at"]

    /// `withDefaults()`: only for a key the row does not have. A key present with null stays null,
    /// as the spread in the web code leaves it.
    private static let healthDefaults: JSONRow = [
        "time": .string(""), "source": .string(""), "body_part": .string(""), "severity": .null,
        "tags": .string(""), "value": .null, "value2": .null, "unit": .string(""), "side": .string(""),
        "analyte": .string(""), "ref_low": .null, "ref_high": .null, "flag": .string(""),
        "value_text": .string(""), "conditions": .string(""), "details": .string(""),
    ]

    /// `onProgress` gets an i18n key from `restore.json` and its placeholders, on the calling thread.
    ///
    /// `loadGenome` fetches a genome a folder snapshot keeps beside itself (nil when the place does
    /// not have it yet); each is checked against the manifest's sha256 like an embedded one.
    static func run(
        _ dump: Dump, into repo: Repo,
        onProgress: ((String, [String: CustomStringConvertible]) -> Void)? = nil,
        loadGenome: ((GenomeEntry) throws -> Data?)? = nil
    ) throws -> RestoreResult {
        var removed = false
        let result = try repo.db.transaction { () throws -> RestoreResult in
            removed = try repo.applyDeletions(deletions(dump))
            return try merge(dump, into: repo, without: repo.deletedPeople(), onProgress: onProgress, loadGenome: loadGenome)
        }
        // Files go only once the rows that named them are gone for good.
        if removed { try repo.pruneBlobs() }
        return result
    }

    /// The deletions a file carries; anything malformed is left out.
    private static func deletions(_ dump: Dump) throws -> [String: Int] {
        var out: [String: Int] = [:]
        for r in try dump.rows("deletions") {
            guard case .string(let id)? = r["person_id"], case .number(let n)? = r["n"], n > 0, n < 1e9 else { continue }
            out[id] = Int(n)
        }
        return out
    }

    /// Adds what the file has, except anything about the people in `gone`.
    private static func merge(
        _ dump: Dump, into repo: Repo, without gone: Set<String>,
        onProgress: ((String, [String: CustomStringConvertible]) -> Void)?,
        loadGenome: ((GenomeEntry) throws -> Data?)?
    ) throws -> RestoreResult {
        let db = repo.db
        func isGone(_ value: JSONValue?) -> Bool {
            guard case .string(let id)? = value else { return false }
            return gone.contains(id)
        }
        func kept(_ key: String, _ person: String = "person_id") throws -> [JSONRow] {
            try dump.rows(key).filter { !isGone($0[person]) }
        }
        let hadGenotypes = try Set(db.query("SELECT DISTINCT person_id FROM genotype").map { $0.text("person_id") })
        let peopleBefore = try count(db, "person")
        let entriesBefore = try count(db, "health_log")

        // birth_date came later: an older dump's people have none, and NOT NULL would skip them.
        let personRows = try kept("persons", "id").map { row in
            row.merging(["birth_date": .string("")]) { present, _ in present }
        }
        try insertRows(db, "person", personCols, personRows)
        for r in try kept("relationships", "parentId") where !isGone(r["childId"]) {
            try db.run(
                "INSERT OR IGNORE INTO relationship(parent_id, child_id) VALUES (?,?)",
                [sqlValue(r["parentId"]), sqlValue(r["childId"])]
            )
        }
        try insertRows(db, "source_file", sourceFileCols, kept("source_files"))
        let health = try kept("health_log").map { row in
            row.merging(healthDefaults) { present, _ in present }
        }
        try insertRows(db, "health_log", healthCols, health)
        let attachments = try kept("attachments")
        try insertAttachments(db, attachments)
        try insertRows(db, "note", noteCols, kept("notes"))
        let chats = try dump.rows("chats").filter { row in
            guard case .string(let ids)? = row["person_ids"] else { return true }
            return gone.isDisjoint(with: ids.split(separator: ",").map { String($0) })
        }
        try insertRows(db, "chat", chatCols, chats)
        try insertConsents(db, kept("consents", "subject"))
        for s in try dump.rows("sharing_log") {
            let kind = try sqlValue(s["kind"])
            let destination = try sqlValue(s["destination"])
            let createdAt = try sqlValue(s["created_at"])
            try db.run(
                """
                INSERT INTO sharing_log(kind,destination,payload,created_at) SELECT ?,?,?,?
                WHERE NOT EXISTS (SELECT 1 FROM sharing_log WHERE kind=? AND destination=? AND created_at=?)
                """,
                [kind, destination, sqlValue(s["payload"]), createdAt, kind, destination, createdAt]
            )
        }

        let persons = try count(db, "person") - peopleBefore
        let healthEntries = try count(db, "health_log") - entriesBefore

        var genomes = 0
        var missing: [String] = []
        var elsewhere: [GenomeEntry] = []
        // The rsid index covers everyone's genotypes, so it is dropped before the first genome and
        // built once after the last, not once per person. A failure in between rolls the drop back with everything else.
        let wanted = dump.genomes.filter { !gone.contains($0.personId) }
        for g in wanted where !hadGenotypes.contains(g.personId) {
            var file = dump.genomeFiles[g.path]
            if file == nil && dump.external {
                onProgress?("restore.fetchingGenome", ["n": genomes + 1, "total": wanted.count])
                // Not in the folder yet (another device is still uploading it): this person keeps no
                // genotypes for now, and the next load, which skips people who have them, tries again.
                guard let fetched = try loadGenome?(g) else {
                    elsewhere.append(g)
                    continue
                }
                if sha256Hex(fetched) == g.sha256 { file = fetched }
            }
            guard let gz = file else {
                missing.append(g.personId)
                continue
            }
            if genomes == 0 { try repo.db.dropGenotypeIndex() }
            try restoreGenome(repo, g, gz, reindex: false, onProgress: onProgress, n: genomes + 1, total: wanted.count)
            genomes += 1
        }
        if genomes > 0 { try repo.db.createGenotypeIndex() }

        let people = try dump.rows("persons")
        func name(_ id: String) -> String {
            guard let p = people.first(where: { $0["id"] == JSONValue.string(id) }) else { return id }
            if case .string(let n)? = p["display_name"], !n.isEmpty { return n }
            if case .string(let l)? = p["label"] { return l }
            return id
        }
        let sources = try dump.rows("source_files")
        return RestoreResult(
            persons: persons,
            healthEntries: healthEntries,
            genomes: genomes,
            skippedAttachmentFiles: attachments.count,
            exportedAt: dump.exportedAt,
            missing: missing.map { PersonRef(id: $0, name: name($0)) },
            elsewhere: elsewhere.map { g in
                var textSha: String?
                if let id = g.sourceFileId, case .string(let sha)? = sources.first(where: { $0["id"] == JSONValue.string(id) })?["sha256"] {
                    textSha = sha
                }
                return Elsewhere(entry: g, name: name(g.personId), textSha: textSha)
            },
            deleted: people.compactMap { p -> PersonRef? in
                guard case .string(let id)? = p["id"], gone.contains(id) else { return nil }
                return PersonRef(id: id, name: name(id))
            }
        )
    }

    /// One genome file (gzipped raw text, already checked against its manifest entry) into the
    /// person's genotypes. The original is kept so this phone's own backups ship it too.
    static func restoreGenome(
        _ repo: Repo, _ g: GenomeEntry, _ gz: Data, reindex: Bool = true,
        onProgress: ((String, [String: CustomStringConvertible]) -> Void)?, n: Int, total: Int
    ) throws {
        let text: String
        do {
            text = GenomeImport.decode(try Gzip.decompress(gz))
        } catch {
            throw BackupError.damaged
        }
        onProgress?("restore.parsingGenome", ["n": n, "total": total])
        let parsed = GenomeParser.parseRawText(text, forced: g.original ? Provider.of(g.provider) : .generic)
        onProgress?("restore.storingCalls", ["n": parsed.calls.count])
        try repo.storeCalls(personId: g.personId, calls: parsed.calls, reindex: reindex)
        if g.original { try repo.blobs.put(Repo.genomeBlobName(sha256Hex(text)), gz) }
    }

    /// After a repair (`Db.repair`) every person is without genotypes, but the genome files kept
    /// beside the database survived it: each person's latest original (`genome-<sha>.gz`, named by
    /// its source_file row) or, for someone imported before originals were kept, the rebuilt copy
    /// (`generic-<person>-<rows>.gz`). Returns how many people got their genotypes back.
    static func rebuildGenomesFromCache(
        _ repo: Repo, onProgress: ((String, [String: CustomStringConvertible]) -> Void)? = nil
    ) throws -> Int {
        let people = try repo.db.query(
            "SELECT p.id FROM person p WHERE NOT EXISTS (SELECT 1 FROM genotype g WHERE g.person_id = p.id)"
        ).map { $0.text("id") }
        let cached = repo.blobs.list()
        var n = 0
        for (i, id) in people.enumerated() {
            let sf = try repo.db.query(
                "SELECT id, provider, build, sha256 FROM source_file WHERE person_id = ? ORDER BY imported_at DESC LIMIT 1",
                [.text(id)]
            ).first
            let original = sf.flatMap { repo.blobs.get(Repo.genomeBlobName($0.text("sha256"))) }
            let rebuilt = original == nil ? cached.first(where: { $0.hasPrefix("generic-\(id)-") }) : nil
            guard let gz = original ?? rebuilt.flatMap({ repo.blobs.get($0) }) else { continue }
            let entry = original != nil && sf != nil
                ? GenomeEntry(path: "", sha256: "", personId: id, provider: sf!.text("provider"), original: true, sourceFileId: sf!.text("id"))
                : GenomeEntry(path: "", sha256: "", personId: id, provider: "generic", original: false)
            try restoreGenome(repo, entry, gz, onProgress: onProgress, n: i + 1, total: people.count)
            n += 1
        }
        return n
    }

    // MARK: - Private

    /// `insertRows`. `table` and `cols` are the constants above; only values come from the file.
    private static func insertRows(_ db: Db, _ table: String, _ cols: [String], _ rows: [JSONRow]) throws {
        let sql = "INSERT OR IGNORE INTO \(table)(\(cols.joined(separator: ","))) VALUES (\(marks(cols.count)))"
        for r in rows {
            try db.run(sql, cols.map { try sqlValue(r[$0]) })
        }
    }

    /// `insertAttachmentRows`: ON CONFLICT does not cover foreign-key violations, so an orphan row
    /// from a damaged file would abort the restore; the WHERE EXISTS skips it instead.
    private static func insertAttachments(_ db: Db, _ rows: [JSONRow]) throws {
        let sql = """
            INSERT OR IGNORE INTO attachment(\(attachmentCols.joined(separator: ",")))
            SELECT \(marks(attachmentCols.count))
            WHERE EXISTS (SELECT 1 FROM health_log WHERE id = ?)
            """
        for a in rows {
            try db.run(sql, attachmentCols.map { try sqlValue(a[$0]) } + [sqlValue(a["health_log_id"])])
        }
    }

    /// `insertConsents`: camelCase in the journal. A row carrying `revokedAt` comes from before
    /// revoking meant deleting, and stays revoked.
    private static func insertConsents(_ db: Db, _ rows: [JSONRow]) throws {
        for c in rows {
            if c["revokedAt"]?.isTruthy == true || c["revoked_at"]?.isTruthy == true { continue }
            let kind = try sqlValue(c["kind"])
            let version = try sqlValue(c["version"])
            let subject = try sqlValue(c["subject"])
            // `c.grantedAt ?? c.granted_at`: the camelCase name unless it is missing or null.
            let camel = c["grantedAt"] ?? .null
            let grantedAt = try sqlValue(camel == .null ? c["granted_at"] : Optional(camel))
            try db.run(
                """
                INSERT INTO consent(kind,version,subject,granted_at) SELECT ?,?,?,?
                WHERE NOT EXISTS (SELECT 1 FROM consent WHERE kind=? AND version=? AND subject=?)
                """,
                [kind, version, subject, grantedAt, kind, version, subject]
            )
        }
    }

    /// A journal value as a bound parameter, the way the web's SQLite binding takes it: a missing
    /// key is NULL, a whole number an integer, a boolean 1 or 0. An array or object has no column
    /// to go in; the web's binding throws on one too, so the file is damaged.
    private static func sqlValue(_ value: JSONValue?) throws -> SQLValue {
        switch value {
        case nil, .null?:
            return .null
        case .bool(let b)?:
            return .integer(b ? 1 : 0)
        case .number(let n)?:
            if n.rounded() == n && abs(n) < 9e15 { return .integer(Int64(n)) }
            return .real(n)
        case .string(let s)?:
            return .text(s)
        case .array?, .object?:
            throw BackupError.damaged
        }
    }

    private static func marks(_ n: Int) -> String {
        Array(repeating: "?", count: n).joined(separator: ",")
    }

    private static func count(_ db: Db, _ table: String) throws -> Int {
        try db.query("SELECT COUNT(*) AS n FROM \(table)").first?.int("n") ?? 0
    }

    /// Any Hearth backup this app reads (restore.ts `restoreBytes`): dump v2, plain or sealed, or an
    /// older dump v1. Slow: call it off the main thread.
    static func bytes(
        _ data: Data, passphrase: String?, into repo: Repo,
        onProgress: ((String, [String: CustomStringConvertible]) -> Void)? = nil,
        loadGenome: ((GenomeEntry) throws -> Data?)? = nil
    ) throws -> RestoreResult {
        if DumpV1.isV1(data) { return try DumpV1.restore(DumpV1.open(data, passphrase: passphrase), into: repo) }
        return try run(Container.open(data, passphrase: passphrase), into: repo, onProgress: onProgress, loadGenome: loadGenome)
    }
}
