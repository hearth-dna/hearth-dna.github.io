import SwiftUI

/// What is still going on (OngoingBar.tsx): each illness with the symptoms that began during it, and
/// the symptoms of no illness, each with a Recovered button that records the recovery as of now. One
/// tap on the day it is over, no form; recovering from an illness ends its symptoms too. Another
/// day, or one symptom of an illness, goes through Add entry → Recovery; a mistaken tap is deleted
/// from the log like any entry. Shows nothing when nothing is ongoing.
struct OngoingBar: View {
    let ongoing: [Ongoing]
    /// Nil when there is only one person.
    let personName: ((String) -> String)?
    let onRecovered: (Ongoing) -> Void

    private func title(_ o: Ongoing) -> String { HealthPresets.entryTitle(o.last) { t($0) } }

    private func detail(_ o: Ongoing) -> String {
        let since = t("recovery.since", ["date": o.since])
        return o.symptoms.isEmpty ? since : "\(since) · \(o.symptoms.map(title).joined(separator: ", "))"
    }

    var body: some View {
        if !ongoing.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(t("recovery.ongoing")).font(.subheadline).foregroundStyle(.secondary)
                ForEach(ongoing) { o in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text((personName.map { "\($0(o.last.personId)): " } ?? "") + title(o))
                                .fontWeight(o.last.kind == .illness ? .semibold : .regular)
                            Text(detail(o)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Button(t("recovery.recovered")) { onRecovered(o) }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("\(t("recovery.recovered")): \(title(o))")
                    }
                }
            }
            .padding(12)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
    }
}
