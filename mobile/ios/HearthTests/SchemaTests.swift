import XCTest
@testable import Hearth

/// The native schema is the web's, character for character (ADR 0010): a copy that drifts would
/// write rows the other apps cannot restore, or fail to restore theirs.
final class SchemaTests: XCTestCase {
    func testSchemaMatchesTheWebApp() throws {
        let schemaFile = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // HearthTests
            .deletingLastPathComponent() // ios
            .deletingLastPathComponent() // mobile
            .deletingLastPathComponent() // repository root
            .appendingPathComponent("frontend/src/db/schema.ts")
        let source = try String(contentsOf: schemaFile, encoding: .utf8)
        let opening = "export const SCHEMA_SQL = `"
        let start = try XCTUnwrap(source.range(of: opening), "no SCHEMA_SQL in schema.ts").upperBound
        let end = try XCTUnwrap(source[start...].firstIndex(of: "`"), "SCHEMA_SQL is not closed")
        XCTAssertEqual(SCHEMA_SQL, String(source[start..<end]))
        // The one part this app stores its own way (ADR 0012).
        XCTAssertTrue(SCHEMA_SQL.contains(WEB_GENOTYPE_SQL))
    }

    /// The schema runs on the system SQLite, and running it again changes nothing.
    func testSchemaOpensTwice() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).db").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        _ = try Db(path: path)
        let db = try Db(path: path)
        let tables = try db.query("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name").map { $0.text("name") }
        XCTAssertEqual(
            tables,
            ["attachment", "chat", "consent", "genotype_person", "genotype_row", "health_log", "meta", "note", "person", "person_deletion",
             "relationship", "sharing_log", "source_file"]
        )
        XCTAssertEqual(try db.query("SELECT COUNT(*) AS n FROM meta").first?.int("n"), 3)
    }

    /// A database switched to WAL has no log on disk until its first read, which is how a first
    /// launch finds it: marking the files for backup must not fail on the missing ones.
    func testExcludeFromBackupSkipsAMissingLog() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).db").path
        defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) } }
        let db = try Db(path: path)
        defer { db.close() }
        XCTAssertFalse(FileManager.default.fileExists(atPath: path + "-wal"))
        try Db.excludeFromBackup(path: path)
        let values = try URL(fileURLWithPath: path).resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, true)
    }

    /// A restore holds the database for as long as it takes, and iOS kills an app whose main thread
    /// waits that long: a query from another thread answers with the last committed rows instead.
    func testAQueryDoesNotWaitForAnotherThreadsTransaction() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).db").path
        defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) } }
        let db = try Db(path: path)
        try db.run("INSERT INTO note(id, topic, markdown, updated_at) VALUES ('a', 'kept', '', '')")
        let inside = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            try? db.transaction {
                try db.run("INSERT INTO note(id, topic, markdown, updated_at) VALUES ('b', 'not yet', '', '')")
                inside.signal()
                release.wait()
            }
            finished.signal()
        }
        inside.wait()
        XCTAssertEqual(try db.query("SELECT id FROM note ORDER BY id").map { $0.text("id") }, ["a"])
        release.signal()
        finished.wait()
        XCTAssertEqual(try db.query("SELECT id FROM note ORDER BY id").map { $0.text("id") }, ["a", "b"])
        db.close()
    }
}
