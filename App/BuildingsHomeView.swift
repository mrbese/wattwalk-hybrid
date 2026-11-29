import FirebaseCore
import SwiftUI

struct BuildingsHomeView: View {
    @Bindable var store: BenchmarkStore
    @State private var showingNewBuilding = false
    @State private var showingAbout = false
    @State private var selectedBuildingID: UUID?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                InferenceTelemetryBar(store: store)

                List {
                    Section {
                        Button {
                            let demo = store.loadJudgeDemoBuilding()
                            selectedBuildingID = demo.id
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("Load 1-Tap LA Judge Demo Building", systemImage: "sparkles")
                                    .font(.headline)
                                Text("Wilshire Plaza Tower (T00021 -> 999000000021, 84,500 CBC sq ft) ready for Airplane Mode meter scans, Privacy Gate, Walkthrough Cross-Check, and 6-page LADWP/SoCalGas PDF.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }

                    if let status = store.statusMessage {
                        Section {
                            Text(status)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section("Buildings (\(store.buildings.count))") {
                        if store.buildings.isEmpty {
                            ContentUnavailableView(
                                "No LA EBEWE Buildings Yet",
                                systemImage: "building.2",
                                description: Text("Tap 'Load 1-Tap LA Judge Demo Building' above or '+' to add a covered property.")
                            )
                        } else {
                            ForEach(store.buildings) { building in
                                NavigationLink(value: building.id) {
                                    BuildingRowView(building: building)
                                }
                            }
                            .onDelete(perform: store.deleteBuildings)
                        }
                    }
                }
            }
            .navigationTitle("Wattwalk EBEWE")
            .navigationDestination(for: UUID.self) { id in
                BuildingWorkspaceView(store: store, buildingID: id)
            }
            .navigationDestination(item: $selectedBuildingID) { id in
                BuildingWorkspaceView(store: store, buildingID: id)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingAbout = true
                    } label: {
                        Image(systemName: "info.circle")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewBuilding = true
                    } label: {
                        Label("New Building", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingNewBuilding) {
                NewBuildingSheet(store: store) { created in
                    selectedBuildingID = created.id
                }
            }
            .sheet(isPresented: $showingAbout) {
                AboutView(store: store)
            }
            .task {
                store.ensureFirebaseListenersAttached()
            }
        }
    }
}

private struct BuildingRowView: View {
    let building: EBEWEBuilding

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(building.buildingName)
                    .font(.headline)
                Spacer()
                Text(building.normalizedBuildingID.isEmpty ? building.rawBuildingID : building.normalizedBuildingID)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }

            Text("\(building.address), Los Angeles, CA \(building.postalCode) · \(building.primaryType.displayName)")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Label("\(building.blockerCount) blockers", systemImage: building.blockerCount == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(building.blockerCount == 0 ? .green : .red)

                if building.warningCount > 0 {
                    Text("\(building.warningCount) warnings")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }

                let queued = building.meterScans.filter { $0.status != .done }.count + building.queuedPDFs.filter { $0.status != .done }.count
                if queued > 0 {
                    Text("\(queued) queued")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

private struct NewBuildingSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: BenchmarkStore
    let onCreate: (EBEWEBuilding) -> Void

    @State private var name = ""
    @State private var rawID = ""
    @State private var address = ""
    @State private var postalCode = "90010"
    @State private var ownership: OwnershipClassification = .privatelyOwned
    @State private var primaryType: PrimaryPropertyType = .office
    @State private var cbcSqFt = "45000"
    @State private var espmSqFt = "45000"
    @State private var yearBuilt = "1982"
    @State private var hasGas = true

    var body: some View {
        NavigationStack {
            Form {
                Section("LADBS Notice to Comply (NTC)") {
                    TextField("Building Name", text: $name)
                    TextField("LADBS Building ID (12 digits or T00021)", text: $rawID)
                        .textInputAutocapitalization(.characters)
                    TextField("Street Address", text: $address)
                    TextField("5-Digit ZIP (NTC Box 1)", text: $postalCode)
                        .keyboardType(.numberPad)
                }

                Section("Classification & Area") {
                    Picker("Ownership", selection: $ownership) {
                        ForEach(OwnershipClassification.allCases, id: \.self) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    Picker("Primary Property Type", selection: $primaryType) {
                        ForEach(PrimaryPropertyType.allCases, id: \.self) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    TextField("CBC Gross Floor Area (incl. parking)", text: $cbcSqFt)
                        .keyboardType(.numberPad)
                    TextField("ESPM Gross Floor Area (excl. parking)", text: $espmSqFt)
                        .keyboardType(.numberPad)
                    TextField("Year Built", text: $yearBuilt)
                        .keyboardType(.numberPad)
                    Toggle("Has Physical Gas Meter", isOn: $hasGas)
                }
            }
            .navigationTitle("New EBEWE Building")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        let created = store.createBuilding(
                            name: name.isEmpty ? "Untitled LA Building" : name,
                            rawID: rawID.isEmpty ? "T00099" : rawID,
                            address: address.isEmpty ? "100 Main St" : address,
                            postalCode: postalCode,
                            ownership: ownership,
                            primaryType: primaryType,
                            cbcSqFt: Int(cbcSqFt) ?? 45_000,
                            espmSqFt: Int(espmSqFt) ?? 45_000,
                            yearBuilt: Int(yearBuilt) ?? 1982,
                            hasPhysicalGasMeter: hasGas
                        )
                        onCreate(created)
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BenchmarkStore

    var body: some View {
        NavigationStack {
            Form {
                Section("Hybrid AI Runtime") {
                    LabeledContent("Apple Foundation Models", value: HybridAI.onDeviceUnavailableReason ?? "Available")
                    LabeledContent("Cloud Model (Remote Config)", value: RemoteConfigService.shared.cloudModelName)
                    LabeledContent("DQC Server Template", value: RemoteConfigService.shared.dqcServerTemplateID)
                    LabeledContent("Firebase Configured", value: FirebaseApp.app() != nil ? "Yes (App Check Enabled)" : "No (Local Mode)")
                }

                Section("Firestore Sync Workspace") {
                    TextField("Workspace Code", text: Binding(
                        get: { store.activeWorkspaceCode },
                        set: { store.setWorkspaceCode($0) }
                    ))
                    .textInputAutocapitalization(.never)
                    Text("Matches the /judge web filing desk workspace filter.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Open Source License") {
                    Text("Wattwalk is licensed under the GNU Affero General Public License v3.0 (AGPL-3.0). See LICENSE in the repository.")
                        .font(.caption)
                }
            }
            .navigationTitle("About Wattwalk")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
