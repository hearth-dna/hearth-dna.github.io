import SwiftUI

private struct OpenAskKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    /// Switches to the Ask tab, taking the ticked records into the context pack.
    var openAsk: () -> Void {
        get { self[OpenAskKey.self] }
        set { self[OpenAskKey.self] = newValue }
    }
}

/// The navigation bars' Ask AI button (App.tsx): it counts the records it would take, those already
/// in the pack and those ticked on the screens, and opens Ask with them.
struct AskAiButton: View {
    @EnvironmentObject private var basket: AskBasket
    @Environment(\.openAsk) private var openAsk

    var body: some View {
        let n = basket.pending.count
        Button(action: openAsk) {
            HStack(spacing: 2) {
                Image(systemName: "sparkles")
                if n > 0 {
                    Text(String(n)).font(.caption.weight(.bold)).monospacedDigit()
                }
            }
        }
        .accessibilityLabel(n > 0 ? t("app.askAiSelected", ["n": n]) : t("app.askAi"))
    }
}

/// The tick that selects a health-log entry, for Ask AI to take (HealthTable.tsx `checkbox`).
struct PickMark: View {
    let entry: HealthEntry
    let picked: Bool
    let onPick: () -> Void

    var body: some View {
        Button(action: onPick) {
            Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(picked ? Color.accentColor : .secondary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(t("healthTable.selectRow", ["title": HealthPresets.entryTitle(entry) { t($0) }, "date": entry.date]))
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}
