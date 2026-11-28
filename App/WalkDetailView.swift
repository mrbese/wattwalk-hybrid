import SwiftUI
import UIKit

struct WalkDetailView: View {
    let store: WalkStore
    let walkID: UUID

    @State private var showCapture = false
    @State private var selectedItem: EquipmentItem?
    @State private var isSummarizing = false
    @State private var summaryError: String?

    private var walk: BuildingWalk? {
        store.walk(for: walkID)
    }

    var body: some View {
        Group {
            if let walk {
                List {
                    connectionSection

                    if !walk.address.isEmpty || !walk.privateSiteNotes.isEmpty {
                        Section("Site details (stays on device)") {
                            if !walk.address.isEmpty {
                                LabeledContent("Address", value: walk.address)
                            }
                            if !walk.privateSiteNotes.isEmpty {
                                Text(walk.privateSiteNotes)
                                    .font(.callout)
                            }
                        }
                    }

                    Section {
                        if walk.items.isEmpty {
                            ContentUnavailableView(
                                "No equipment captured",
                                systemImage: "wrench.and.screwdriver",
                                description: Text("Tap Add equipment to log a nameplate photo or note.")
                            )
                        } else {
                            ForEach(walk.items) { item in
                                Button {
                                    selectedItem = item
                                } label: {
                                    EquipmentRow(item: item)
                                }
                                .buttonStyle(.plain)
                            }
                            .onDelete { offsets in
                                store.deleteItems(walkID: walk.id, at: offsets)
                            }
                        }
                    } header: {
                        Text("Equipment (\(walk.items.count))")
                    }

                    summarySection(for: walk)
                }
                .navigationTitle(walk.buildingName)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showCapture = true
                        } label: {
                            Label("Add equipment", systemImage: "plus")
                        }
                    }
                }
                .sheet(isPresented: $showCapture) {
                    CaptureSheet(store: store, walkID: walk.id)
                }
                .sheet(item: $selectedItem) { item in
                    EquipmentDetailSheet(store: store, item: item)
                }
            } else {
                ContentUnavailableView("Walk not found", systemImage: "building.2")
            }
        }
    }

    private var connectionSection: some View {
        Section {
            HStack {
                Label(
                    store.isOnline ? "Online" : "Offline",
                    systemImage: store.isOnline ? "wifi" : "wifi.slash"
                )
                .foregroundStyle(store.isOnline ? .green : .orange)
                .font(.subheadline.weight(.semibold))

                Spacer()

                if store.queuedCount > 0 {
                    Text("\(store.queuedCount) queued")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(0.15), in: Capsule())
                        .foregroundStyle(.orange)
                }
            }

            Toggle(
                "Simulate offline mode",
                isOn: Binding(
                    get: { store.simulateOffline },
                    set: { store.simulateOffline = $0 }
                )
            )
            .font(.subheadline)
        }
    }

    @ViewBuilder
    private func summarySection(for walk: BuildingWalk) -> some View {
        Section("Walk summary") {
            if let summary = walk.summary {
                Text(summary.text)
                    .font(.callout)
                SourceBadge(inference: summary.inference, state: .done)
            }

            if let summaryError {
                Text(summaryError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            Button {
                Task { await runSummary(walkID: walk.id) }
            } label: {
                if isSummarizing {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Generating summary...")
                    }
                } else {
                    Label(
                        walk.summary == nil ? "Generate walk summary" : "Refresh walk summary",
                        systemImage: "text.badge.checkmark"
                    )
                }
            }
            .disabled(isSummarizing || walk.items.isEmpty)
        }
    }

    private func runSummary(walkID: UUID) async {
        isSummarizing = true
        summaryError = nil
        defer { isSummarizing = false }
        do {
            try await store.generateSummary(for: walkID)
        } catch {
            summaryError = error.localizedDescription
        }
    }
}

private struct EquipmentRow: View {
    let item: EquipmentItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.fields.type)
                    .font(.headline)
                Spacer()
                Text(item.fields.condition)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Text("\(item.fields.make)  \(item.fields.model)  (\(item.fields.size))")
                .font(.subheadline)
                .foregroundStyle(.primary)

            if !item.fields.auditNote.isEmpty {
                Text(item.fields.auditNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            SourceBadge(inference: item.inference, state: item.state)
        }
        .padding(.vertical, 4)
    }
}

private struct EquipmentDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: WalkStore
    let item: EquipmentItem

    var body: some View {
        NavigationStack {
            List {
                if let filename = item.photoFilename,
                   let data = store.loadPhoto(filename: filename),
                   let image = UIImage(data: data) {
                    Section("Nameplate photo") {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 240)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }

                Section("Extracted fields") {
                    LabeledContent("Type", value: item.fields.type)
                    LabeledContent("Make", value: item.fields.make)
                    LabeledContent("Model", value: item.fields.model)
                    LabeledContent("Size", value: item.fields.size)
                    LabeledContent("Condition", value: item.fields.condition)
                    if !item.fields.auditNote.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Audit note").font(.caption).foregroundStyle(.secondary)
                            Text(item.fields.auditNote).font(.callout)
                        }
                    }
                }

                Section("Hybrid inference") {
                    SourceBadge(inference: item.inference, state: item.state)
                    LabeledContent("Policy", value: item.inference.policy)
                    if let error = item.lastError {
                        Text("Last upgrade error: \(error)")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                if !item.auditorNote.isEmpty {
                    Section("Auditor note") {
                        Text(item.auditorNote).font(.callout)
                    }
                }

                if let ocr = item.ocrText, !ocr.isEmpty {
                    Section("On-device OCR text") {
                        Text(ocr)
                            .font(.caption.monospaced())
                    }
                }
            }
            .navigationTitle(item.fields.type)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
