import SwiftUI

/// The presets that match what is being typed, to tap (PresetSearch.tsx): one found by another name
/// than the one shown says which beside it.
struct PresetSuggestions: View {
    let presets: [HealthPreset]
    let typed: String
    let shown: (HealthPreset) -> String
    let onPick: (HealthPreset) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(HealthPresets.search(presets, typed, shown)) { p in
                    Button {
                        onPick(p)
                    } label: {
                        HStack {
                            Text(shown(p)).foregroundStyle(.primary)
                            Text(HealthPresets.foundBy(p, typed, shown)).foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxHeight: 220)
    }
}

/// One line for how someone feels right now (QuickSymptom.tsx) — a runny nose, a cough, red eyes —
/// for a medicine they took (listed by ingredient; a typed brand counts as its ingredient), or for a
/// treatment or checkup they had: teeth cleaning, an eye exam; a rating of how something was (sleep
/// quality, mood) is found here too and saved as the measurement it is. Type to search the lists by any name
/// (the ones this person already records come first; a pick, or a whole name typed, decides symptom,
/// illness, medication or procedure; one found by another name than the one shown says which) or type
/// another and say which it is, optionally rate a symptom and add a note, save. Date and time are
/// now. The symptom's structured details and anything else (another date, the side of the body)
/// belong in the full form.
struct QuickSymptom: View {
    @ObservedObject var store: HealthStore
    /// The person in scope, or "" to pick one here.
    let initialPerson: String

    /// The kinds the row saves: its lists, in this order, and what typed text can be.
    private static let kinds: [HealthKind] = [.symptom, .illness, .medication, .procedure]

    @State private var personId = ""
    @State private var typed = ""
    @FocusState private var searching: Bool
    /// What typed text is saved as; a preset brings its own kind.
    @State private var custom = HealthKind.symptom
    @State private var severity: Int?
    @State private var rate: Int?
    @State private var note = ""
    @State private var teeth: [Int] = []
    @State private var asking = false
    @State private var ticked = ConsentChecks.unticked(.importDocument)
    @State private var saved: String?
    @State private var failure: String?

    private var order: [HealthPreset] {
        HealthPresets.presetOrder(
            QuickSymptom.kinds, store.entries.filter { personId.isEmpty || $0.personId == personId }, ratings: true
        )
    }

    private var typedName: String { typed.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A typed name that is a known one, or one of its synonyms, is saved as that preset.
    private var preset: HealthPreset? { HealthPresets.named(order, typed, shown) }

    private func shown(_ p: HealthPreset) -> String { t("preset.\(p.id)") }

    private var kind: HealthKind { preset?.kind ?? custom }

    private var finalTitle: String { preset?.title ?? typedName }
    private var shownName: String { preset.map(shown) ?? finalTitle }
    /// A rating (sleep quality, mood) is found here too and saved as the measurement it is.
    private var scale: [String]? { preset?.scale }
    private var valid: Bool { !personId.isEmpty && !finalTitle.isEmpty && (scale == nil || rate != nil) }

    var body: some View {
        QuickBar(label: t("quickSymptom.label")) {
            if store.persons.count > 1 {
                Picker(t("healthPage.colPerson"), selection: $personId) {
                    Text(t("healthForm.pickPerson")).tag("")
                    ForEach(store.persons) { p in Text(p.displayName).tag(p.id) }
                }
                .pickerStyle(.menu)
            }
            TextField(t("quickSymptom.placeholder"), text: $typed)
                .textFieldStyle(.roundedBorder)
                .focused($searching)
                .onChange(of: preset) { _, _ in
                    teeth = []
                    rate = nil
                }
            // The list under the box, until a whole name is in it.
            if searching, preset == nil {
                PresetSuggestions(presets: order, typed: typed, shown: shown) { typed = shown($0) }
            }
            if !typedName.isEmpty, preset == nil {
                Picker(t("healthLog.kind"), selection: $custom) {
                    ForEach(QuickSymptom.kinds) { k in Text(t("kind.\(k.rawValue)")).tag(k) }
                }
                .pickerStyle(.segmented)
            }
            HStack {
                if let scale {
                    Picker(t("healthLog.value"), selection: $rate) {
                        Text("—").tag(Int?.none)
                        ForEach(1...10, id: \.self) { n in
                            Text(HealthPresets.scaleStep(scale, n, outOfTen: { t("healthLog.outOfTen", ["n": $0]) }, { t($0) }))
                                .tag(Int?.some(n))
                        }
                    }
                    .pickerStyle(.menu)
                } else if kind == .symptom {
                    Picker(t("healthLog.severity"), selection: $severity) {
                        Text("—").tag(Int?.none)
                        ForEach(1...10, id: \.self) { n in
                            Text(t("healthLog.outOfTen", ["n": n])).tag(Int?.some(n))
                        }
                    }
                    .pickerStyle(.menu)
                }
                Spacer()
                Button(t("quick.save")) { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!valid)
            }
            if let preset, preset.teeth {
                ToothPicker(teeth: $teeth, milkFirst: preset.milkFirst).id(preset.id)
            }
            TextField(t("quick.note"), text: $note).textFieldStyle(.roundedBorder)
            if let saved {
                Text(t("quick.saved", ["what": saved])).font(.caption).foregroundStyle(.tint)
            }
            if let failure {
                Text(failure).font(.caption).foregroundStyle(.red)
            }
        }
        .onAppear { if personId.isEmpty { personId = initialPerson } }
        .onChange(of: initialPerson) { _, id in personId = id }
        .sheet(isPresented: $asking) { consentSheet }
    }

    /// The person's first entry asks for the document consent, as the full form does.
    private var consentSheet: some View {
        NavigationStack {
            Form {
                ConsentChecks(kind: .importDocument, ticked: $ticked, header: t(ConsentKind.importDocument.titleKey))
                Section {
                    Button(t("consentForm.confirm")) {
                        do {
                            try store.grantDocumentConsent(personId)
                            asking = false
                            save()
                        } catch {
                            failure = t("native.error", ["error": error.localizedDescription])
                        }
                    }
                    .disabled(!ConsentChecks.allTicked(ticked, .importDocument))
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("common.cancel")) { asking = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard valid else { return }
        do {
            guard try store.hasDocumentConsent(personId) else {
                ticked = ConsentChecks.unticked(.importDocument)
                asking = true
                return
            }
            let clock = Calendar.current.dateComponents([.hour, .minute], from: Date())
            try store.add(HealthEntry(
                id: "", personId: personId, date: HealthLog.localDate(),
                time: String(format: "%02ld:%02ld", clock.hour ?? 0, clock.minute ?? 0),
                kind: kind, title: finalTitle, body: note.trimmingCharacters(in: .whitespacesAndNewlines), source: "",
                bodyPart: preset?.bodyPart ?? "", severity: kind == .symptom ? severity : nil, tags: preset?.tags ?? [],
                value: scale == nil ? nil : rate.map { Double($0) }, value2: nil, unit: scale == nil ? "" : preset?.unit ?? "",
                createdAt: "", details: preset?.teeth == true ? Teeth.details(teeth) : ""
            ))
            saved = scale == nil ? shownName : "\(shownName) \(rate ?? 0)\(preset?.unit ?? "")"
            typed = ""
            severity = nil
            rate = nil
            note = ""
            teeth = []
            failure = nil
        } catch {
            failure = t("native.error", ["error": error.localizedDescription])
        }
    }
}
