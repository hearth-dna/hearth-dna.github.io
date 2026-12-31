import Foundation
import SwiftUI

/// What the native screens show, read from the database and re-read after every change. The log
/// is loaded whole, as the web's Health page loads it: a family's log is thousands of rows at
/// most, and filtering and sorting in memory keeps them exactly the web's.
///
/// Used from the main thread only; the one slow operation, a restore, runs its work off it.
final class HealthStore: ObservableObject {
    @Published private(set) var persons: [Person] = []
    @Published private(set) var entries: [HealthEntry] = []
    @Published private(set) var attachments: [String: [Attachment]] = [:]

    let repo: Repo

    init(repo: Repo) throws {
        self.repo = repo
        try reload()
    }

    func reload() throws {
        persons = try repo.persons()
        entries = try repo.healthLog()
        attachments = try repo.attachments(entryIds: entries.map(\.id))
    }

    /// The display name for a person id; the id itself for a person who is not here (the web's
    /// fallback too).
    func personName(_ id: String) -> String {
        persons.first { $0.id == id }?.displayName ?? id
    }

    @discardableResult
    func add(_ entry: HealthEntry) throws -> HealthEntry {
        let saved = try repo.addHealthEntry(entry)
        try reload()
        return saved
    }

    /// Records that something still going on is over, as of now (OngoingBar.tsx `recover`).
    func recover(_ o: Ongoing) throws {
        let now = Date()
        let clock = Calendar.current.dateComponents([.hour, .minute], from: now)
        try add(HealthEntry(
            id: "", personId: o.last.personId, date: HealthLog.localDate(now),
            time: String(format: "%02ld:%02ld", clock.hour ?? 0, clock.minute ?? 0),
            kind: .recovery, title: o.last.title, body: "", source: "", bodyPart: "", severity: nil, tags: [],
            value: nil, value2: nil, unit: "", createdAt: ""
        ))
    }

    /// Saves an edited entry over the stored one and returns it as stored.
    @discardableResult
    func update(_ entry: HealthEntry) throws -> HealthEntry {
        try repo.updateHealthEntry(entry)
        try reload()
        return entries.first { $0.id == entry.id } ?? entry
    }

    /// Puts a label on several entries at once, or takes it off them.
    func label(_ entries: [HealthEntry], _ label: String, on: Bool) throws {
        try repo.labelHealthEntries(entries, label, on: on)
        try reload()
    }

    /// Keeps the files with a saved entry, each on its own: a file that cannot be kept is reported
    /// (one message each), never lost silently, and the entry stays saved either way.
    func attach(_ files: [PickedFile], to entry: HealthEntry) -> [String] {
        var failures: [String] = []
        let already = attachments[entry.id]?.count ?? 0
        for (i, f) in files.enumerated() {
            do {
                try Attachments.add(
                    repo, healthLogId: entry.id, personId: entry.personId, data: f.data, name: f.name, already: already + i
                )
            } catch {
                failures.append(Attachments.message(error, name: f.name))
            }
        }
        try? reload()
        return failures
    }

    /// The row, then the file when no other entry holds the same document.
    func removeAttachment(_ a: Attachment) throws {
        try repo.deleteAttachment(id: a.id)
        try reload()
    }

    /// Whether the file behind an attachment is on this phone, without reading it.
    func hasAttachmentData(_ a: Attachment) -> Bool {
        repo.blobs.list().contains(Repo.attachmentBlobName(a.sha256))
    }

    /// The bytes behind an attachment, or nil when only its metadata is on this phone.
    func attachmentData(_ a: Attachment) -> Data? {
        Attachments.bytes(repo, a)
    }

    func delete(_ entry: HealthEntry) throws {
        try repo.deleteHealthEntry(id: entry.id)
        try reload()
    }

    func hasDocumentConsent(_ personId: String) throws -> Bool {
        try repo.hasConsent(.importDocument, subject: personId)
    }

    func grantDocumentConsent(_ personId: String) throws {
        try repo.grantConsent(.importDocument, subject: personId)
    }
}

/// The native app's root (ADR 0010, staging step 1): its own database, which starts empty until a
/// backup is restored into it. Reached from a debug build only; see HearthApp.
struct NativeRootView: View {
    @StateObject private var database = NativeDatabase()
    @State private var consented = false
    /// Bumped when the language changes, so every screen is built again in it.
    @State private var language = Strings.shared.language
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let damaged = database.damaged {
                // The database file is damaged, at start-up or since: the repair screen replaces the app.
                RepairView(error: damaged) { database.reopen() }
            } else if database.converting {
                ProgressView(t("app.opening"))
            } else {
                content
            }
        }
        .id(language)
        .environment(\.layoutDirection, Strings.shared.rightToLeft ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: language))
    }

    @ViewBuilder
    private var content: some View {
        Group {
            switch database.opened {
            case .success(let opened):
                if consented || ((try? opened.repo.hasConsent(.firstLaunch)) ?? false) {
                    NativeTabs(
                        health: opened.health, people: opened.people, backups: opened.backups,
                        onLanguage: { code in
                            Strings.choose(code)
                            language = Strings.shared.language
                        },
                        onErased: {
                            // Erased, or the first-launch consent withdrawn: back behind the gate.
                            consented = false
                            try? opened.health.reload()
                            try? opened.people.reload()
                        }
                    )
                    .onChange(of: scenePhase) { _, phase in
                        // Back in the foreground: another device may have written to the backup meanwhile.
                        if phase == .active { opened.backups.refreshSoon() }
                        // Leaving: a change still waiting out its quiet period is backed up now.
                        if phase == .background { opened.backups.flush() }
                    }
                } else {
                    FirstLaunchView {
                        try opened.repo.grantConsent(.firstLaunch)
                        consented = true
                    }
                }
            case .failure(let error):
                Text(t("app.startFailed", ["error": error.localizedDescription]))
                    .multilineTextAlignment(.center)
                    .padding(32)
            }
        }
    }
}

/// Opens the database once for the life of the scene: a `@StateObject` is created once, where a
/// view's own properties are rebuilt on every update.
private final class NativeDatabase: ObservableObject {
    typealias Opened = (repo: Repo, health: HealthStore, people: PeopleStore, backups: Backups)

    @Published private(set) var opened: Result<Opened, Error>
    /// The database file turned out damaged, at start-up or since; the message is SQLite's own.
    @Published private(set) var damaged: String?
    /// An older database is being converted to the small genotype tables, before it opens.
    @Published private(set) var converting = false

    init() {
        opened = .failure(DbError(message: ""))
        reopen()
    }

    /// Opens the database again, after a repair. Whatever held the old one is let go first, so
    /// nothing keeps writing to (or backing up from) a file that is being replaced.
    func reopen() {
        damaged = nil
        opened = .failure(DbError(message: ""))
        guard let path = try? Db.defaultFile().path, Db.needsCompacting(path: path) else { return open() }
        converting = true
        DispatchQueue.global(qos: .userInitiated).async {
            // Failing (a full disk) is no reason to keep the app shut: it opens on the old table,
            // and the next launch tries again. Damage shows itself when the app reads the file.
            if let db = try? Db(path: path) {
                try? db.compactGenotypes()
                db.close()
            }
            DispatchQueue.main.async {
                self.open()
                self.converting = false
            }
        }
    }

    private func open() {
        let result = Result { () throws -> Opened in
            let db = try Db.openDefault()
            db.onCorrupt = { [weak self] message in DispatchQueue.main.async { self?.markDamaged(message) } }
            let repo = Repo(db: db, blobs: try Blobs.openDefault())
            return (repo, try HealthStore(repo: repo), PeopleStore(repo: repo), Backups(repo: repo, cloud: Cloud()))
        }
        if case .failure(let error) = result, Db.isCorrupt(error) {
            damaged = (error as? DbError)?.message ?? error.localizedDescription
        } else {
            opened = result
        }
    }

    private func markDamaged(_ message: String) {
        guard damaged == nil else { return }
        damaged = message
        opened = .failure(DbError(message: message))
    }
}

/// In place of the app when the database file is damaged (RepairScreen.tsx): what happened, and a
/// repair that keeps whatever can still be read, rebuilds genotypes from the genome files kept on
/// the phone, and then opens the app again. Anything still missing comes back from a backup.
private struct RepairView: View {
    let error: String
    let onDone: () -> Void

    private enum Step { case ask, working, done, failed }

    @State private var step = Step.ask
    @State private var progress: String?
    @State private var message = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(t("repair.intro"))
                    Text(error).font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    switch step {
                    case .ask:
                        Button(t("repair.button"), action: repair)
                    case .working:
                        HStack {
                            Text(progress ?? t("repair.working")).foregroundStyle(.secondary)
                            Spacer()
                            ProgressView()
                        }
                    case .done, .failed:
                        Text(message).foregroundStyle(step == .done ? Color.primary : Color.red)
                        Button(t("repair.reload"), action: onDone)
                    }
                }
            }
            .navigationTitle(t("native.repairTitle"))
        }
    }

    private func repair() {
        step = .working
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { () throws -> String in
                let path = try Db.defaultFile().path
                let kept = try Db.repair(path: path)
                let db = try Db(path: path)
                defer { db.close() }
                let repo = Repo(db: db, blobs: try Blobs.openDefault())
                let genomes = try Restore.rebuildGenomesFromCache(repo) { key, params in
                    let text = t(key, params)
                    DispatchQueue.main.async { progress = text }
                }
                return [
                    t("repair.done", ["people": kept.rows["person"] ?? 0, "entries": kept.rows["health_log"] ?? 0, "genomes": genomes]),
                    kept.lost.isEmpty ? "" : t("repair.lost", ["tables": kept.lost.joined(separator: ", ")]),
                ].filter { !$0.isEmpty }.joined(separator: " ")
            }
            DispatchQueue.main.async {
                switch result {
                case .success(let text):
                    message = text
                    step = .done
                case .failure(let error):
                    message = t("repair.failed", ["error": error.localizedDescription])
                    step = .failed
                }
            }
        }
    }
}

/// The web's top-level pages that fit a phone's tab bar, in the web's order (People, Health, DNA,
/// Ask, Settings; App.tsx), each tab with its own navigation stack. The family lookup, a "More"
/// page on the web, opens from a marker on the DNA tab instead of having a tab. Health is where
/// the app opens, as on Android. A person's report is pushed on People; its health-log row
/// switches to Health scoped to that person.
private struct NativeTabs: View {
    @ObservedObject var health: HealthStore
    @ObservedObject var people: PeopleStore
    @ObservedObject var backups: Backups
    let onLanguage: (String) -> Void
    let onErased: () -> Void

    private enum Tab: Hashable {
        case people, health, dna, ask, settings
    }

    @State private var tab = Tab.health
    @State private var healthScope: String?
    @StateObject private var basket = AskBasket()
    /// The tab Ask AI was pressed on, for Ask's Back button; forgotten when Ask is left.
    @State private var askedFrom: Tab?

    /// The place data is being loaded from right now (a cloud drive, a folder, a file), if any.
    private var loadingFrom: String? {
        if case .writing(let name, "loading") = backups.status { return name }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            // On every tab: the lists are empty or old until the load finishes, and only two
            // screens have the sync button that says so.
            if let name = loadingFrom {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(t("backupCard.loading", ["name": name])).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(.bar)
                .accessibilityElement(children: .combine)
            }
            tabs
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            PeopleScreen(store: people, kb: Kb.bundled, backups: backups) { personId in
                healthScope = personId
                tab = .health
            }
            .tabItem { Label(t("app.navPeople"), systemImage: "person.2") }
            .tag(Tab.people)
            HealthLogScreen(store: health, backups: backups, scopeRequest: $healthScope)
                .tabItem { Label(t("app.navHealth"), systemImage: "heart.text.square") }
                .tag(Tab.health)
            DnaScreen(repo: people.repo, kb: Kb.bundled)
                .tabItem { Label(t("app.navDna"), systemImage: "circle.hexagongrid") }
                .tag(Tab.dna)
            AskScreen(repo: people.repo, kb: Kb.bundled, basket: basket, onBack: askedFrom == nil ? nil : { if let from = askedFrom { tab = from } })
                .tabItem { Label(t("app.navAsk"), systemImage: "bubble.left.and.bubble.right") }
                .tag(Tab.ask)
            SettingsScreen(repo: people.repo, kb: Kb.bundled, backups: backups, onLanguage: onLanguage, onErased: onErased)
                .tabItem { Label(t("app.tabSettings"), systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        // Opening Ask, from the bar or a screen's Ask AI button, takes the ticked records.
        .onChange(of: tab) { _, next in
            if next == .ask { basket.take() } else { askedFrom = nil }
        }
        .environmentObject(basket)
        .environment(\.openAsk) {
            if tab != .ask { askedFrom = tab }
            tab = .ask
        }
        // Data loaded from the backup place: the lists read again.
        .onChange(of: backups.pulled) {
            try? health.reload()
            try? people.reload()
        }
    }
}

/// The web's consent gate: every statement confirmed before anything is stored (design §13.1).
/// Statement 1 is about where data lives, which on a phone is not a browser, so it has its own text.
struct FirstLaunchView: View {
    let onAgree: () throws -> Void
    @State private var ticked = ConsentChecks.unticked(.firstLaunch)
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(t("native.intro")).foregroundStyle(.secondary)
                }
                ConsentChecks(kind: .firstLaunch, ticked: $ticked, statementKey: key)
                Section {
                    Button(t("consentGate.start")) {
                        do { try onAgree() } catch { failure = t("native.error", ["error": error.localizedDescription]) }
                    }
                    .disabled(!ConsentChecks.allTicked(ticked, .firstLaunch))
                }
                if let failure {
                    Section { Text(failure).foregroundStyle(.red) }
                }
            }
            .navigationTitle(t("consent.first_launch.title"))
        }
    }

    /// Statement 1 is about where data lives, which on a phone is not a browser.
    private func key(_ i: Int, _ key: String) -> String {
        i == 0 ? "native.firstLaunchStorage" : key
    }
}
