import SwiftUI

/// Cards, the table, or the body map over cards; the choice is remembered, under the key the web
/// uses for the same thing.
enum HealthLayout: String {
    case cards, table, body
}

/// The Health log (docs/architecture/native-apps.md, "Health log screen"), the native twin of the
/// web's HealthPage + HealthTable: person scope, search, kind chips with counts, a Filters sheet,
/// removable filter chips, a sort menu, and the log as day-grouped cards or a table.
struct HealthLogScreen: View {
    @ObservedObject var store: HealthStore
    @ObservedObject var backups: Backups
    /// A person id to scope the log to, set when a person's report opens their health log; taken
    /// (and cleared) as the tab shows it.
    @Binding var scopeRequest: String?

    @State private var filter = HealthFilter()
    @State private var sortKey: HealthSortKey = .date
    @State private var sortDir: SortDir = HealthSortKey.date.defaultDir
    @AppStorage("hearth.healthView") private var layout: HealthLayout = .cards
    @State private var showingFilters = false
    @State private var adding = false
    @State private var opened: HealthEntry?
    @State private var editing: HealthEntry?
    @State private var pendingEdit: HealthEntry?
    @State private var reading = false
    @State private var charting = false
    /// A draft from the document reader, waiting for its sheet to close before the form opens.
    @State private var pendingDraft: Drafted?
    @State private var drafted: Drafted?
    /// A message for an alert: a failure, or what a restore did.
    @State private var notice: String?
    /// Ticked entry ids: what Ask AI takes from this screen.
    @State private var picked: Set<String> = []
    /// The last entry ticked or unticked: where a long press's range starts.
    @State private var lastPicked: String?
    @State private var labelling = false
    @State private var label = ""
    @EnvironmentObject private var basket: AskBasket
    @Environment(\.openAsk) private var openAsk

    /// The ticked entries as record keys; one deleted since is no longer among them.
    private var ticked: [String] {
        store.entries.filter { picked.contains($0.id) }.map { AskKey.health($0.personId, $0.id) }
    }

    private func pick(_ entry: HealthEntry) {
        if picked.contains(entry.id) { picked.remove(entry.id) } else { picked.insert(entry.id) }
        lastPicked = entry.id
    }

    private func applyLabel(_ on: Bool) {
        guard !label.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        do {
            try store.label(store.entries.filter { picked.contains($0.id) }, label, on: on)
        } catch {
            notice = t("native.error", ["error": error.localizedDescription])
        }
    }

    /// A long press on a tick: everything shown from the last one ticked to this one follows it.
    private func pickRange(_ entry: HealthEntry) {
        picked = HealthLog.pickRange(shown.map(\.id), picked, last: lastPicked, entry.id)
        lastPicked = entry.id
    }

    /// Charts' "Ask AI about these charts": its readings join the pack and Ask opens over the sheets.
    private func askCharts(_ keys: [String]) {
        basket.keys = AskBasket.merge(basket.keys, keys)
        charting = false
        opened = nil
        openAsk()
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.persons.isEmpty {
                    RestoreBackupView(repo: store.repo) { message in
                        try? store.reload()
                        notice = message
                    }
                } else {
                    log
                }
            }
            .navigationTitle(t("healthPage.title"))
            .toolbar { toolbar }
            .sheet(isPresented: $showingFilters) {
                HealthFiltersSheet(store: store, filter: $filter, shownCount: shown.count)
            }
            .sheet(isPresented: $adding) {
                AddEntrySheet(store: store, personId: defaultPerson, onSaved: reportFailures)
            }
            .sheet(isPresented: $reading, onDismiss: {
                drafted = pendingDraft
                pendingDraft = nil
            }) {
                ReadDocumentSheet(repo: store.repo, persons: store.persons, initialPerson: defaultPerson) { person, draft, source, files in
                    pendingDraft = Drafted(personId: person.id, draft: draft, source: source, files: files)
                    reading = false
                }
            }
            .sheet(item: $drafted) { d in
                AddEntrySheet(
                    store: store, personId: d.personId, draft: d.draft, source: d.source, initialFiles: d.files,
                    onSaved: reportFailures
                )
            }
            .sheet(isPresented: $charting) {
                ChartsScreen(kb: Kb.bundled, persons: store.persons, entries: store.entries, focus: ChartsFocus(), onAsk: askCharts)
            }
            .sheet(item: $editing) { entry in
                AddEntrySheet(store: store, personId: entry.personId, edit: entry, onSaved: reportFailures)
            }
            // The form opens once the entry's own sheet has gone: one sheet at a time.
            .sheet(item: $opened, onDismiss: {
                editing = pendingEdit
                pendingEdit = nil
            }) { entry in
                EntryDetailSheet(
                    entry: entry,
                    personName: store.personName(entry.personId),
                    attachments: store.attachments[entry.id] ?? [],
                    hasBytes: store.hasAttachmentData,
                    bytes: store.attachmentData,
                    onRemoveAttachment: { a in
                        do {
                            try store.removeAttachment(a)
                        } catch {
                            notice = t("native.error", ["error": error.localizedDescription])
                        }
                    },
                    charts: charts(for: entry),
                    onEdit: {
                        pendingEdit = entry
                        opened = nil
                    }
                ) {
                    opened = nil
                    do {
                        try store.delete(entry)
                    } catch {
                        notice = t("native.error", ["error": error.localizedDescription])
                    }
                }
            }
            // A label groups the ticked entries under a name of the person's own; it is a tag, so
            // the tag filter finds them again.
            .alert(t("healthTable.addLabel"), isPresented: $labelling) {
                TextField(t("healthTable.label"), text: $label)
                Button(t("healthTable.addLabel")) { applyLabel(true) }
                Button(t("healthTable.removeLabel"), role: .destructive) { applyLabel(false) }
                Button(t("common.cancel"), role: .cancel) {}
            }
            .alert(notice ?? "", isPresented: noticeShown) {
                Button(t("common.close"), role: .cancel) {}
            }
        }
        // People may have been added, renamed or deleted on the People tab meanwhile.
        .onAppear {
            do {
                try store.reload()
            } catch {
                notice = t("native.error", ["error": error.localizedDescription])
            }
        }
        .onChange(of: ticked, initial: true) { _, keys in basket.offer("health", keys) }
        .onChange(of: scopeRequest, initial: true) { _, requested in
            guard let requested else { return }
            filter = HealthFilter(person: requested)
            scopeRequest = nil
        }
    }

    // MARK: - Derived state

    /// Charts opened on an entry's metric for its person, when that leads to numbers to draw: an
    /// unrated symptom still leads to the ratings of the same symptom.
    private func charts(for entry: HealthEntry) -> ChartsScreen? {
        let mine = store.entries.filter { $0.personId == entry.personId }
        let charted = Set(mine.flatMap { ChartSeries.readings($0).map(\.key) })
        let keys = ChartSeries.entryMetricKeys(entry).filter { charted.contains($0) }
        if keys.isEmpty { return nil }
        return ChartsScreen(
            kb: Kb.bundled, persons: store.persons, entries: store.entries,
            focus: ChartsFocus(person: entry.personId, metrics: keys), onAsk: askCharts
        )
    }

    /// The person column and the person on each card only mean something in the Everyone scope.
    private var showPerson: Bool { filter.person.isEmpty }

    private var shown: [HealthEntry] {
        let title = { (e: HealthEntry) in HealthPresets.entryTitle(e) { t($0) } }
        return HealthLog.sort(HealthLog.filter(store.entries, filter, title: title), sortKey, sortDir, personName: store.personName, title: title)
    }

    /// Counts per kind within the person scope, as on the web: the chips say what each would show.
    private var scoped: [HealthEntry] {
        HealthLog.filter(store.entries, HealthFilter(person: filter.person))
    }

    /// Whose entry a new one is: the person in scope, or the only person there is.
    private var defaultPerson: String {
        if !filter.person.isEmpty { return filter.person }
        return store.persons.count == 1 ? store.persons[0].id : ""
    }

    private var noticeShown: Binding<Bool> {
        Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })
    }

    /// The body map, coloured by what every filter but the body part leaves, drawn for the shown
    /// person's sex and age: the one filtered to, or the only one.
    private var bodyMap: some View {
        var rest = filter
        rest.bodyPart = ""
        rest.side = ""
        rest.tooth = nil
        let counted = HealthLog.filter(store.entries, rest, title: { (e: HealthEntry) in HealthPresets.entryTitle(e) { t($0) } })
        let one = store.persons.first { $0.id == filter.person } ?? (store.persons.count == 1 ? store.persons[0] : nil)
        return BodyMapView(
            heat: Anatomy.heat(counted),
            teeth: Anatomy.teethHeat(counted),
            sex: one?.sex == "female" ? "female" : "male",
            stage: Anatomy.stage(Anatomy.age(birthYear: one?.birthYear)),
            part: filter.bodyPart,
            side: filter.side,
            tooth: filter.tooth,
            onPick: { part, side in
                filter.bodyPart = part
                filter.side = side
                filter.tooth = nil
            },
            onTooth: { filter.tooth = $0 }
        )
    }

    private var sortKeys: [HealthSortKey] {
        HealthSortKey.allCases.filter { showPerson || $0 != .person }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if !store.persons.isEmpty {
            ToolbarItem(placement: .topBarLeading) {
                let count = filter.panelCount
                Button {
                    showingFilters = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: count > 0
                              ? "line.3.horizontal.decrease.circle.fill"
                              : "line.3.horizontal.decrease.circle")
                        if count > 0 {
                            Text(String(count)).font(.caption.weight(.bold)).monospacedDigit()
                        }
                    }
                }
                .accessibilityLabel(t("healthTable.filters"))
                .accessibilityValue(count > 0 ? String(count) : "")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                AskAiButton()
                SyncButton(backups: backups)
                Button {
                    charting = true
                } label: {
                    Label(t("charts.title"), systemImage: "chart.xyaxis.line")
                }
                displayMenu
                Button {
                    adding = true
                } label: {
                    Label(t("healthLog.addEntry"), systemImage: "plus")
                }
            }
        }
    }

    /// Sort key, direction and layout in one menu. Picking a new key starts it in its default
    /// direction (`HEALTH_SORT_DEFAULT_DIR`), as the web's select does.
    private var displayMenu: some View {
        Menu {
            Picker(t("healthTable.sortBy"), selection: Binding(
                get: { sortKey },
                set: { key in
                    sortKey = key
                    sortDir = key.defaultDir
                }
            )) {
                ForEach(sortKeys) { key in
                    Text(sortLabel(key)).tag(key)
                }
            }
            Picker(t("healthTable.sortBy"), selection: $sortDir) {
                Label(t("healthTable.sortAsc"), systemImage: "arrow.up").tag(SortDir.asc)
                Label(t("healthTable.sortDesc"), systemImage: "arrow.down").tag(SortDir.desc)
            }
            Picker(t("healthTable.viewCards"), selection: $layout) {
                Label(t("healthTable.viewCards"), systemImage: "rectangle.grid.1x2").tag(HealthLayout.cards)
                Label(t("healthTable.viewTable"), systemImage: "tablecells").tag(HealthLayout.table)
                Label(t("healthTable.viewBody"), systemImage: "figure.stand").tag(HealthLayout.body)
            }
            Section {
                Button {
                    reading = true
                } label: {
                    Label(t("healthLog.readDocument"), systemImage: "doc.text.viewfinder")
                }
            }
        } label: {
            Label(t("healthTable.sortBy"), systemImage: "arrow.up.arrow.down.circle")
        }
    }

    // MARK: - Log

    private var log: some View {
        let shown = self.shown
        let courses = Recovery.courses(store.entries, today: HealthLog.localDate())
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12, pinnedViews: [.sectionHeaders]) {
                scopeChips
                OngoingBar(
                    ongoing: courses.ongoing.filter { filter.person.isEmpty || $0.last.personId == filter.person },
                    personName: store.persons.count > 1 ? store.personName : nil,
                    onRecovered: recover
                )
                .padding(.horizontal)
                QuickMeasurement(store: store, initialPerson: defaultPerson)
                    .padding(.horizontal)
                QuickSymptom(store: store, initialPerson: defaultPerson)
                    .padding(.horizontal)
                if store.entries.isEmpty {
                    Text(t("healthTable.empty"))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                } else {
                    kindChips
                    statusRow(shownCount: shown.count)
                    if !ticked.isEmpty { selectionRow }
                    if layout == .body { bodyMap }
                    if shown.isEmpty {
                        Text(t("healthLog.nothingMatches"))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                    } else if layout == .table {
                        HealthTableView(
                            entries: shown,
                            showPerson: showPerson,
                            personName: store.personName,
                            attachments: store.attachments,
                            sortKey: sortKey,
                            sortDir: sortDir,
                            activeTag: filter.tag,
                            picked: picked,
                            onPick: pick,
                            onRange: pickRange,
                            onSort: toggleSort,
                            onOpen: { opened = $0 },
                            onTag: toggleTag
                        )
                    } else if sortKey == .date {
                        ForEach(HealthLog.groupByDate(shown)) { group in
                            Section {
                                ForEach(group.entries) { entry in card(entry, grouped: true, lasted: courses.lasted[entry.id]) }
                            } header: {
                                dayHeader(group)
                            }
                        }
                    } else {
                        ForEach(shown) { entry in card(entry, grouped: false, lasted: courses.lasted[entry.id]) }
                    }
                }
            }
            .padding(.vertical, 8)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .searchable(text: $filter.text, prompt: Text(t("healthLog.searchText")))
    }

    /// How many entries are ticked, Ask AI about them, tick all that are shown, and untick all (HealthTable.tsx `hl-selection`).
    private var selectionRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text(t("healthTable.selected", ["n": ticked.count])).font(.subheadline)
                Spacer()
                Button(t("app.askAi"), action: openAsk).buttonStyle(.borderedProminent)
            }
            HStack(spacing: 16) {
                Button(t("healthTable.selectAll")) { picked.formUnion(shown.map(\.id)) }
                Button(t("healthTable.clearSelection")) { picked = [] }
            }
            .buttonStyle(.borderless)
            Button(t("healthTable.addLabel")) {
                label = ""
                labelling = true
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal)
    }

    /// "Everyone" and then each person: the web's person tabs.
    private var scopeChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(label: t("healthPage.everyone"), selected: filter.person.isEmpty) {
                    filter.person = ""
                }
                ForEach(store.persons) { person in
                    Chip(label: person.displayName, selected: filter.person == person.id) {
                        filter.person = person.id
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    private var kindChips: some View {
        let scoped = self.scoped
        var counts: [HealthKind: Int] = [:]
        for entry in scoped { counts[entry.kind, default: 0] += 1 }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(label: t("healthTable.allKinds"), count: scoped.count, selected: filter.kind == nil) {
                    filter.kind = nil
                }
                ForEach(HealthKind.allCases.filter { counts[$0] != nil }) { kind in
                    Chip(
                        label: t("kind.\(kind.rawValue)"),
                        count: counts[kind],
                        dot: kind.color,
                        selected: filter.kind == kind
                    ) {
                        filter.kind = filter.kind == kind ? nil : kind
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    /// The active panel filters as removable chips, so a closed sheet still says what is hidden;
    /// then "n of m" and clear.
    private func statusRow(shownCount: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if !filter.person.isEmpty {
                    removable(store.personName(filter.person)) { filter.person = "" }
                }
                if !filter.bodyPart.isEmpty {
                    removable(filter.side.isEmpty ? filter.bodyPart : "\(filter.bodyPart) · \(t("side.\(filter.side)"))") {
                        filter.bodyPart = ""
                        filter.side = ""
                        filter.tooth = nil
                    }
                }
                if let tooth = filter.tooth {
                    removable(t("bodyMap.tooth", ["n": tooth])) { filter.tooth = nil }
                }
                if !filter.tag.isEmpty {
                    removable("#" + filter.tag) { filter.tag = "" }
                }
                if let least = filter.minSeverity {
                    removable(t("healthTable.severityAtLeast", ["n": least])) { filter.minSeverity = nil }
                }
                if !filter.from.isEmpty || !filter.to.isEmpty {
                    removable(periodLabel) {
                        filter.from = ""
                        filter.to = ""
                    }
                }
                Text(t("healthLog.shownOf", ["n": shownCount, "m": store.entries.count]))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if filter.isFiltering {
                    Button(t("common.clear")) { filter = HealthFilter() }
                        .font(.subheadline)
                }
            }
            .padding(.horizontal)
        }
    }

    private var periodLabel: String {
        let from = filter.from.isEmpty ? "…" : filter.from
        let to = filter.to.isEmpty ? "…" : filter.to
        return "\(from) – \(to)"
    }

    private func removable(_ label: String, clear: @escaping () -> Void) -> some View {
        Chip(label: label, selected: true, trailingSymbol: "xmark", action: clear)
            .accessibilityLabel(t("healthTable.removeFilter", ["label": label]))
    }

    private func dayHeader(_ group: DayGroup) -> some View {
        HStack(spacing: 4) {
            Text(dayHeading(group.date)).font(.headline)
            Text(verbatim: "· \(group.entries.count)").foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func card(_ entry: HealthEntry, grouped: Bool, lasted: Int?) -> some View {
        EntryCard(
            entry: entry,
            personName: showPerson ? store.personName(entry.personId) : nil,
            grouped: grouped,
            lasted: lasted ?? 0,
            attachmentCount: store.attachments[entry.id]?.count ?? 0,
            activeTag: filter.tag,
            onTag: toggleTag,
            picked: picked.contains(entry.id),
            onPick: { pick(entry) },
            onRange: { pickRange(entry) }
        )
        .padding(.horizontal)
        .onTapGesture { opened = entry }
    }

    // MARK: - Actions

    private func recover(_ o: Ongoing) {
        do {
            try store.recover(o)
        } catch {
            notice = t("native.error", ["error": error.localizedDescription])
        }
    }

    /// A table header: the same key flips direction, another starts in its default.
    private func toggleSort(_ key: HealthSortKey) {
        if sortKey == key {
            sortDir = sortDir.flipped
        } else {
            sortKey = key
            sortDir = key.defaultDir
        }
    }

    private func toggleTag(_ tag: String) {
        filter.tag = filter.tag == tag ? "" : tag
    }

    private func sortLabel(_ key: HealthSortKey) -> String {
        switch key {
        case .date: return t("healthTable.colDate")
        case .person: return t("healthPage.colPerson")
        case .kind: return t("healthLog.kind")
        case .title: return t("healthLog.titleField")
        case .value: return t("healthLog.value")
        case .bodyPart: return t("healthLog.bodyPart")
        case .severity: return t("healthLog.severity")
        }
    }

    /// "Today", "Yesterday", or the date in the app's language, with the year only when it is not
    /// this year's: the web's day headings.
    private func dayHeading(_ date: String) -> String {
        let today = HealthLog.localDate()
        if date == today { return t("healthTable.today") }
        if date == HealthLog.daysBefore(today, 1) { return t("healthTable.yesterday") }
        guard let day = HealthLog.parseDate(date) else { return date }
        var style = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated)
        if date.prefix(4) != today.prefix(4) { style = style.year() }
        return day.formatted(style.locale(Locale(identifier: Strings.shared.language)))
    }

    /// Files that could not be kept with a saved entry, one line each.
    private func reportFailures(_ failures: [String]) {
        guard !failures.isEmpty else { return }
        // After the form's sheet has gone: an alert cannot show over a sheet that is closing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { notice = failures.joined(separator: "\n") }
    }
}

/// One entry as a card: its tick, kind, person, time, title with the value large at the trailing edge, then
/// body part, severity, a text marker and the attachment count, and the tags, each of which filters.
struct EntryCard: View {
    let entry: HealthEntry
    /// Nil when the log is scoped to one person.
    let personName: String?
    /// Under a day heading, which already says the date.
    let grouped: Bool
    /// Days what a recovery ended had lasted; 0 for any other entry, or one gone the day it began.
    let lasted: Int
    let attachmentCount: Int
    let activeTag: String
    let onTag: (String) -> Void
    let picked: Bool
    let onPick: () -> Void
    let onRange: () -> Void

    /// Body part, side and teeth: "knees · left", "mouth · Teeth 16, 26".
    private var place: String {
        let side = entry.bodyPart.isEmpty || entry.side.isEmpty ? "" : t("side.\(entry.side)")
        return [entry.bodyPart, side, Teeth.text(Teeth.of(entry.details))].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                PickMark(entry: entry, picked: picked, onPick: onPick, onRange: onRange)
                KindBadge(kind: entry.kind)
                if let personName {
                    Text(personName).font(.subheadline.weight(.semibold))
                }
                Spacer(minLength: 0)
                Text(grouped ? entry.time : HealthLog.when(entry))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(HealthPresets.entryTitle(entry) { t($0) })
                    .frame(maxWidth: .infinity, alignment: .leading)
                if entry.value != nil {
                    Text(HealthLog.formatValue(entry))
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                }
            }
            if lasted > 0 || !place.isEmpty || entry.severity != nil || !entry.body.isEmpty || attachmentCount > 0 {
                HStack(spacing: 12) {
                    if lasted > 0 {
                        Text(t("recovery.lasted", ["n": lasted]))
                    }
                    if !place.isEmpty {
                        Text(place)
                    }
                    if let severity = entry.severity {
                        HStack(spacing: 4) {
                            Text(t("healthLog.severity"))
                            Text(verbatim: "\(severity)/10")
                                .fontWeight(.semibold)
                                .foregroundStyle(severityColor(severity))
                        }
                    }
                    if !entry.body.isEmpty {
                        Image(systemName: "text.alignleft")
                    }
                    if attachmentCount > 0 {
                        Label(String(attachmentCount), systemImage: "paperclip")
                            .accessibilityLabel(t("healthTable.hasAttachments", ["n": attachmentCount]))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            if !entry.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(entry.tags, id: \.self) { tag in
                            Chip(label: tag, selected: tag == activeTag) { onTag(tag) }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityAddTraits(.isButton)
    }
}

/// The table: the web's columns in a grid that scrolls sideways. A header sorts by its column, a
/// row's tick selects it.
struct HealthTableView: View {
    let entries: [HealthEntry]
    let showPerson: Bool
    let personName: (String) -> String
    let attachments: [String: [Attachment]]
    let sortKey: HealthSortKey
    let sortDir: SortDir
    let activeTag: String
    let picked: Set<String>
    let onPick: (HealthEntry) -> Void
    let onRange: (HealthEntry) -> Void
    let onSort: (HealthSortKey) -> Void
    let onOpen: (HealthEntry) -> Void
    let onTag: (String) -> Void

    private static let pickWidth: CGFloat = 32

    private struct Column: Identifiable {
        let id: String
        /// Nil for the tags column, which does not sort (as on the web).
        let key: HealthSortKey?
        let title: String
        let width: CGFloat
    }

    private var columns: [Column] {
        var all = [Column(id: "date", key: .date, title: t("healthTable.colDate"), width: 130)]
        if showPerson {
            all.append(Column(id: "person", key: .person, title: t("healthPage.colPerson"), width: 110))
        }
        all += [
            Column(id: "kind", key: .kind, title: t("healthLog.kind"), width: 140),
            Column(id: "title", key: .title, title: t("healthLog.titleField"), width: 220),
            Column(id: "value", key: .value, title: t("healthLog.value"), width: 120),
            Column(id: "bodyPart", key: .bodyPart, title: t("healthLog.bodyPart"), width: 120),
            Column(id: "severity", key: .severity, title: t("healthLog.severity"), width: 90),
            Column(id: "tags", key: nil, title: t("healthTable.colTags"), width: 200),
        ]
        return all
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Color.clear.frame(width: HealthTableView.pickWidth, height: 1)
                    ForEach(columns) { column in header(column) }
                }
                Divider()
                ForEach(entries) { entry in
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        PickMark(entry: entry, picked: picked.contains(entry.id), onPick: { onPick(entry) }, onRange: { onRange(entry) })
                            .frame(width: HealthTableView.pickWidth, alignment: .leading)
                        ForEach(columns) { column in
                            cell(column.id, entry)
                                .frame(width: column.width, alignment: .leading)
                                .padding(.horizontal, 6)
                        }
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                    .onTapGesture { onOpen(entry) }
                    Divider()
                }
            }
            .padding(.horizontal)
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground))
    }

    @ViewBuilder
    private func header(_ column: Column) -> some View {
        Group {
            if let key = column.key {
                Button {
                    onSort(key)
                } label: {
                    HStack(spacing: 4) {
                        Text(column.title)
                        Image(systemName: sortKey == key
                              ? (sortDir == .asc ? "chevron.up" : "chevron.down")
                              : "chevron.up.chevron.down")
                            .imageScale(.small)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            } else {
                Text(column.title)
            }
        }
        .font(.subheadline.weight(.semibold))
        .frame(width: column.width, alignment: .leading)
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func cell(_ id: String, _ entry: HealthEntry) -> some View {
        switch id {
        case "date":
            HStack(spacing: 4) {
                Text(entry.date)
                if !entry.time.isEmpty { Text(entry.time).foregroundStyle(.secondary) }
            }
            .monospacedDigit()
        case "person":
            Text(personName(entry.personId))
        case "kind":
            KindBadge(kind: entry.kind)
        case "title":
            HStack(spacing: 4) {
                Text(HealthPresets.entryTitle(entry) { t($0) })
                if !entry.body.isEmpty { Image(systemName: "text.alignleft").foregroundStyle(.secondary) }
                if let count = attachments[entry.id]?.count, count > 0 {
                    Label(String(count), systemImage: "paperclip")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        case "value":
            Text(HealthLog.formatValue(entry)).monospacedDigit()
        case "bodyPart":
            Text(entry.bodyPart)
        case "severity":
            if let severity = entry.severity {
                Text(verbatim: "\(severity)/10")
                    .fontWeight(.semibold)
                    .foregroundStyle(severityColor(severity))
            }
        default:
            HStack(spacing: 4) {
                ForEach(entry.tags, id: \.self) { tag in
                    Chip(label: tag, selected: tag == activeTag) { onTag(tag) }
                }
            }
        }
    }
}

/// What the document reader handed to the add form.
struct Drafted: Identifiable {
    let id = UUID()
    let personId: String
    let draft: HealthDraft
    let source: String
    let files: [PickedFile]
}
