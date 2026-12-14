import SwiftUI

/// Everything about one entry: each field, the full text, the attached documents (opened in the
/// app, removable behind a confirmation, marked when only their metadata is on this phone), who
/// transcribed it, Edit (the add form, filled in) and Delete behind a confirmation.
struct EntryDetailSheet: View {
    let entry: HealthEntry
    let personName: String
    let attachments: [Attachment]
    /// Whether an attachment's bytes are on this device (cheap: no file is read).
    let hasBytes: (Attachment) -> Bool
    /// An attachment's bytes, read when it is opened; nil when they are not on this device.
    let bytes: (Attachment) -> Data?
    let onRemoveAttachment: (Attachment) -> Void
    /// Charts on this entry's metric for its person; nil when it has nothing to draw.
    var charts: ChartsScreen?
    /// Opens the form on this entry, to change it.
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false
    @State private var viewing: ViewedAttachment?
    @State private var removing: Attachment?
    @State private var charting = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent(t("healthPage.colPerson"), value: personName)
                    LabeledContent(t("healthLog.kind")) { KindBadge(kind: entry.kind) }
                    LabeledContent(t("healthLog.date"), value: entry.date)
                    if !entry.time.isEmpty {
                        LabeledContent(t("healthForm.time"), value: entry.time)
                    }
                    if entry.value != nil {
                        LabeledContent(t("healthLog.value"), value: HealthLog.formatValue(entry))
                    }
                    if !entry.bodyPart.isEmpty {
                        LabeledContent(
                            t("healthLog.bodyPart"),
                            value: entry.side.isEmpty ? entry.bodyPart : "\(entry.bodyPart) · \(t("side.\(entry.side)"))"
                        )
                    }
                    if !Teeth.of(entry.details).isEmpty {
                        LabeledContent(t("detail.teeth"), value: Teeth.text(Teeth.of(entry.details)))
                    }
                    if let severity = entry.severity {
                        LabeledContent(t("healthLog.severity")) {
                            Text(verbatim: "\(severity)/10")
                                .fontWeight(.semibold)
                                .foregroundStyle(severityColor(severity))
                        }
                    }
                    if !entry.tags.isEmpty {
                        LabeledContent(t("healthTable.colTags"), value: HealthLog.formatTags(entry.tags))
                    }
                }
                if let charts {
                    Section {
                        Button {
                            charting = true
                        } label: {
                            Label(t("charts.overTime"), systemImage: "chart.xyaxis.line")
                        }
                        .sheet(isPresented: $charting) { charts }
                    }
                }
                Section {
                    if entry.body.isEmpty {
                        Text(t("healthTable.noText")).foregroundStyle(.secondary)
                    } else {
                        Text(entry.body).textSelection(.enabled)
                    }
                }
                if !attachments.isEmpty {
                    Section {
                        ForEach(attachments) { attachment in
                            attachmentRow(attachment)
                        }
                    } header: {
                        Text(t("healthTable.hasAttachments", ["n": attachments.count]))
                    }
                }
                if !entry.source.isEmpty {
                    Section {
                        Text(t("healthLog.transcribedBy", ["model": model]))
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    Button(capitalisedFirst(t("common.edit")), action: onEdit)
                    Button(t("common.delete"), role: .destructive) { confirmingDelete = true }
                }
            }
            .navigationTitle(HealthPresets.entryTitle(entry) { t($0) })
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("common.close")) { dismiss() }
                }
            }
            .confirmationDialog(
                t("healthLog.confirmDelete", ["title": HealthPresets.entryTitle(entry) { t($0) }, "date": entry.date]),
                isPresented: $confirmingDelete,
                titleVisibility: .visible
            ) {
                Button(t("common.delete"), role: .destructive, action: onDelete)
                Button(t("common.cancel"), role: .cancel) {}
            }
            .confirmationDialog(
                removing.map { t("attachments.confirmDelete", ["name": $0.name]) } ?? "",
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                titleVisibility: .visible,
                presenting: removing
            ) { a in
                Button(t("attachments.remove"), role: .destructive) { onRemoveAttachment(a) }
                Button(t("common.cancel"), role: .cancel) {}
            }
            .sheet(item: $viewing) { v in AttachmentViewer(attachment: v.attachment, data: v.data) }
        }
        .presentationDetents([.medium, .large])
    }

    /// Opens in the app when the bytes are here; says so when only the metadata is.
    private func attachmentRow(_ a: Attachment) -> some View {
        let here = hasBytes(a)
        return HStack {
            Button {
                if let data = bytes(a) { viewing = ViewedAttachment(attachment: a, data: data) }
            } label: {
                Label(a.name, systemImage: a.mime == "application/pdf" ? "doc.richtext" : "photo")
                    .lineLimit(1)
            }
            .disabled(!here)
            .buttonStyle(.borderless)
            Spacer()
            if !here {
                Text(t("attachments.missingBytes")).font(.caption).foregroundStyle(.secondary)
            }
            Button {
                removing = a
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(t("attachments.remove"))
        }
    }

    /// The model from a `source` such as `gemini-2.5-flash:2026-07-01`, as the web shows it.
    private var model: String {
        entry.source.split(separator: ":").first.map { String($0) } ?? entry.source
    }
}
