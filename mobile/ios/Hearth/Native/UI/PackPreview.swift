import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The system share sheet with the pack as text; `onDone` says whether anything was shared.
private struct ActivityView: UIViewControllerRepresentable {
    let text: String
    let onDone: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in onDone(completed) }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// The context pack as it will leave the phone (PackPreview.tsx): the exact text, then one tap to
/// copy it, hand it to the system share sheet, or open an assistant in the system browser with it
/// already typed in. Opening an assistant copies the pack as well, so it can be pasted where the
/// assistant takes no prefilled message, the pack is too long for an address, or the assistant's
/// own app opens and drops it. The tap is the confirmation: what leaves is the text above, and a
/// line under the buttons says how much of it there is. Each one is recorded in the sharing log and
/// the chat history. Hearth sends nothing itself: the text goes where the user's own action takes it.
struct PackPreviewSection: View {
    let repo: Repo
    let pack: String
    let stats: PackStats
    let packed: [PackPerson]
    let question: String
    let realNames: Bool

    @Environment(\.openURL) private var openURL
    @State private var sharing = false
    /// What the last tap did, said in the row itself: nothing to dismiss.
    @State private var status: String?

    var body: some View {
        Section {
            ScrollView([.horizontal, .vertical]) {
                Text(pack)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: true)
                    .padding(8)
            }
            .frame(maxHeight: 480)
            // Each a row of its own: a form row is one tap target.
            Button(t("askPage.copyButton")) {
                copy()
                finish("clipboard", t("askPage.copied", ["destination": "clipboard"]))
            }
            .disabled(packed.isEmpty)
            Button(t("askPage.shareButton")) { sharing = true }
                .disabled(packed.isEmpty)
                .sheet(isPresented: $sharing) {
                    ActivityView(text: pack) { completed in
                        sharing = false
                        if completed { finish("share", t("askPage.shared")) }
                    }
                }
            assistants
            notes
        } header: {
            Text(t("askPage.previewHeading", ["chars": grouped(stats.chars), "tokens": grouped(stats.tokens)]))
        }
    }

    private var assistants: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t("askPage.openIn")).font(.subheadline.weight(.semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Assistants.all) { a in
                        Chip(label: a.name, selected: false) { open(a) }
                            .disabled(packed.isEmpty)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var notes: some View {
        if let status {
            Text(status).font(.subheadline.weight(.semibold))
        }
        if !packed.isEmpty {
            let counts = t("askPage.confirmCounts", [
                "genotypes": stats.genotypes,
                "healthEntries": stats.healthEntries,
                "people": packed.count,
                "peopleWord": packed.count == 1 ? t("askPage.person") : t("askPage.peopleWord"),
                "naming": realNames ? t("askPage.withRealNames") : t("askPage.pseudonymised"),
            ])
            Text("\(counts). \(t("askPage.confirmLogged")).").font(.footnote).foregroundStyle(.secondary)
            if Assistants.all.contains(where: { $0.prefill != nil && Assistants.link($0, pack)?.paste != false }) {
                Text(t("askPage.tooLong", ["chars": grouped(stats.chars)])).font(.footnote).foregroundStyle(.secondary)
            }
        }
        Text(t("askPage.trainingNotice")).font(.footnote).foregroundStyle(.secondary)
    }

    /// On the clipboard for this device only and for ten minutes, so health data neither syncs to
    /// the user's other devices through Universal Clipboard nor lingers there.
    private func copy() {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: pack]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(10 * 60)]
        )
    }

    private func open(_ a: Assistant) {
        guard let link = Assistants.link(a, pack) else { return }
        copy()
        // The system browser opens it; the app opens no connection of its own.
        openURL(link.url)
        finish(a.id, t(link.paste ? "askPage.pasted" : "askPage.openedCopied", ["assistant": a.name]))
    }

    /// Records the send in the sharing log and the chat history, then says so.
    private func finish(_ destination: String, _ message: String) {
        do {
            try repo.recordCopyOut(destination: destination, personIds: packed.map(\.person.id), question: question, pack: pack)
            status = message
        } catch {
            status = t("native.error", ["error": error.localizedDescription])
        }
    }
}
