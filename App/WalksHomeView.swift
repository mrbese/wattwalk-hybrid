import SwiftUI

struct WalksHomeView: View {
    let store: WalkStore

    @State private var showNewWalk = false
    @State private var showAbout = false

    var body: some View {
        NavigationStack {
            List {
                if store.walks.isEmpty {
                    ContentUnavailableView(
                        "No building walks",
                        systemImage: "building.2",
                        description: Text("Start an LA EBEWE building walk to capture equipment nameplates and audit notes.")
                    )
                } else {
                    ForEach(store.walks) { walk in
                        NavigationLink {
                            WalkDetailView(store: store, walkID: walk.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(walk.buildingName)
                                    .font(.headline)
                                if !walk.address.isEmpty {
                                    Text(walk.address)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                HStack(spacing: 12) {
                                    Text("\(walk.items.count) items")
                                    let queued = walk.items.filter { $0.state != .done }.count
                                    if queued > 0 {
                                        Text("\(queued) queued")
                                            .foregroundStyle(.orange)
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .onDelete(perform: store.deleteWalks)
                }
            }
            .navigationTitle("Wattwalk")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showAbout = true
                    } label: {
                        Label("About", systemImage: "info.circle")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showNewWalk = true
                    } label: {
                        Label("New walk", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showNewWalk) {
                NewWalkSheet(store: store)
            }
            .sheet(isPresented: $showAbout) {
                AboutView()
            }
        }
    }
}

private struct NewWalkSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: WalkStore

    @State private var buildingName = ""
    @State private var address = ""
    @State private var privateSiteNotes = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Building") {
                    TextField("Building name (e.g. Figueroa Tower)", text: $buildingName)
                    TextField("Address (optional)", text: $address)
                }
                Section("Private site notes (stays on device)") {
                    TextField("Tenant contact, access code, or site notes", text: $privateSiteNotes, axis: .vertical)
                        .lineLimit(3...5)
                }
            }
            .navigationTitle("New Building Walk")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        store.createWalk(
                            buildingName: buildingName,
                            address: address,
                            privateSiteNotes: privateSiteNotes
                        )
                        dismiss()
                    }
                    .disabled(buildingName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Wattwalk") {
                    Text("Field capture for commercial energy auditors doing Los Angeles EBEWE building walks.")
                        .font(.callout)
                    LabeledContent("On-device model", value: HybridAI.onDeviceUnavailableReason ?? "Available")
                    LabeledContent("Cloud model", value: HybridAI.cloudModelName)
                }

                Section("Hybrid AI routing") {
                    Text("Notes, site details, and walk summaries run on device first with Apple Foundation Models so private details stay on your phone. Nameplate photos use Gemini in the cloud via Firebase AI Logic when online, and fall back to local Vision OCR + on-device extraction when offline, queuing for cloud upgrade when signal returns.")
                        .font(.callout)
                }

                Section("Open source license") {
                    Text("GNU Affero General Public License v3.0 (AGPL-3.0). Full license text is in LICENSE in the repository.")
                        .font(.callout)
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
