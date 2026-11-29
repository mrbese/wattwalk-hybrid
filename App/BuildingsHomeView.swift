import FirebaseCore
import SwiftUI
import UIKit

struct BuildingsHomeView: View {
    @Bindable var store: BenchmarkStore
    @AppStorage("wattwalk.appearanceMode") private var appearanceMode: String = "dark"
    @State private var showingNewBuilding = false
    @State private var showingAbout = false
    @State private var selectedBuildingID: UUID?

    private var totalBlockers: Int {
        store.buildings.reduce(0) { $0 + $1.blockerCount }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                WWTheme.canvas.ignoresSafeArea()
                WWAmbientMesh(isOffline: !store.isOnline)
                    .frame(height: 440)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .mask(
                        LinearGradient(
                            colors: [.black, .black.opacity(0.65), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                VStack(spacing: 0) {
                    InferenceTelemetryBar(store: store, showBasementToggle: true)

                    ScrollView {
                        VStack(spacing: 18) {
                            // Editorial Neo-Industrial Masthead
                            HStack(alignment: .center, spacing: 12) {
                                WattwalkBrandMark(size: 42)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text("01 / LA EBEWE PHASE I")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .tracking(1.3)
                                        .foregroundStyle(WWTheme.emerald)
                                    Text("Wattwalk")
                                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                                        .tracking(-0.8)
                                        .foregroundStyle(WWTheme.inkPrimary)
                                }

                                Spacer()

                                Text(store.activeWorkspaceCode)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .glassEffect(.regular, in: Capsule())
                                    .foregroundStyle(WWTheme.inkSecondary)
                            }
                            .padding(.top, 4)
                            .wwStagger(0)

                            // Flighty-Style Mission Dossier Hero Card
                            judgeDemoDossierCard
                                .wwStagger(1)

                            // Bento KPI Telemetry Row (when properties exist)
                            if !store.buildings.isEmpty {
                                HStack(spacing: 10) {
                                    WWStatTile(
                                        label: "Properties",
                                        value: "\(store.buildings.count)",
                                        accent: WWTheme.inkPrimary
                                    )
                                    WWStatTile(
                                        label: "Blockers",
                                        value: "\(totalBlockers)",
                                        accent: totalBlockers == 0 ? WWTheme.emerald : WWTheme.crimson
                                    )
                                    WWStatTile(
                                        label: "Wi-Fi Queue",
                                        value: "\(store.totalQueuedItemsCount)",
                                        accent: store.totalQueuedItemsCount == 0 ? WWTheme.inkSecondary : WWTheme.amber
                                    )
                                }
                                .wwStagger(2)
                            }

                            // Live Instrument Status Readout
                            if let status = store.statusMessage {
                                HStack(spacing: 9) {
                                    Image(systemName: "waveform.path.ecg")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(WWTheme.cobalt)
                                        .symbolEffect(.pulse)
                                    Text(status)
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 13)
                                .padding(.vertical, 10)
                                .background(WWTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(WWTheme.cobalt.opacity(0.28), lineWidth: 1)
                                )
                            }

                            // Portfolio Dossier List
                            VStack(alignment: .leading, spacing: 11) {
                                HStack {
                                    Text("ACTIVE DOSSIERS")
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .tracking(1.2)
                                        .foregroundStyle(WWTheme.inkSecondary)
                                    Spacer()
                                    Text("\(store.buildings.count) FILED")
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                        .contentTransition(.numericText())
                                }
                                .padding(.horizontal, 2)

                                if store.buildings.isEmpty {
                                    emptyPortfolioCard
                                        .wwStagger(2)
                                } else {
                                    ForEach(Array(store.buildings.enumerated()), id: \.element.id) { idx, building in
                                        NavigationLink(value: building.id) {
                                            BuildingDossierCard(building: building)
                                        }
                                        .buttonStyle(.plain)
                                        .wwStagger(idx + 3)
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                if let match = store.buildings.firstIndex(where: { $0.id == building.id }) {
                                                    store.deleteBuildings(at: IndexSet(integer: match))
                                                }
                                            } label: {
                                                Label("Delete Property", systemImage: "trash")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 32)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UUID.self) { id in
                BuildingWorkspaceView(store: store, buildingID: id)
            }
            .navigationDestination(item: $selectedBuildingID) { id in
                BuildingWorkspaceView(store: store, buildingID: id)
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button {
                        WWHaptics.light()
                        showingAbout = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Runtime & Workspace Settings")

                    Button {
                        WWHaptics.light()
                        withAnimation(.easeInOut(duration: 0.3)) {
                            appearanceMode = appearanceMode == "dark" ? "light" : "dark"
                        }
                    } label: {
                        Image(systemName: appearanceMode == "dark" ? "sun.max.fill" : "moon.stars.fill")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .accessibilityLabel("Toggle Obsidian Vault or Ceramic Daylight")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        WWHaptics.light()
                        showingNewBuilding = true
                    } label: {
                        Label("Add Property", systemImage: "plus")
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
        .tint(WWTheme.emerald)
    }

    // MARK: - Flighty x Teenage Engineering Mission Dossier Hero

    private var judgeDemoDossierCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(WWTheme.volt)
                            .symbolEffect(.pulse)
                        Text("JUDGE DEMO MISSION")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(1.2)
                            .foregroundStyle(WWTheme.volt)
                    }

                    Text("Wilshire Plaza Tower")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .tracking(-0.5)
                        .foregroundStyle(.white)

                    Text("T00021 -> 999000000021  ·  84,500 SF")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.68))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    Text("LA 90010")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.10), in: Capsule())
                        .foregroundStyle(.white)
                    Text("RY 2025")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
            }

            WWPerforatedDivider(color: Color.white.opacity(0.16))

            // 3-Tier Hybrid Routing Pipeline Diagram
            HStack(spacing: 6) {
                pipelineNode("APPLE FM", detail: "$0 Local", color: WWTheme.volt)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.32))
                pipelineNode("0B LOCK", detail: "PII Gate", color: Color(red: 0.745, green: 0.518, blue: 0.996))
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.32))
                pipelineNode("GEMINI 4", detail: "Video+PDF", color: Color(red: 0.220, green: 0.741, blue: 0.973))
            }

            Button {
                WWHaptics.heavy()
                let demo = store.loadJudgeDemoBuilding()
                selectedBuildingID = demo.id
            } label: {
                HStack {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 13, weight: .black))
                    Text("Launch Field Walkthrough")
                        .font(.system(size: 14.5, weight: .heavy))
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .black))
                }
            }
            .buttonStyle(WWActionButtonStyle(variant: .volt))
        }
        .padding(18)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.082, green: 0.094, blue: 0.125),
                                Color(red: 0.043, green: 0.051, blue: 0.071),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                // Subtle corner Volt glow leak
                RadialGradient(
                    colors: [WWTheme.volt.opacity(0.16), .clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 200
                )
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [WWTheme.volt.opacity(0.55), Color.white.opacity(0.10), WWTheme.cobalt.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.25
                )
        )
        .shadow(color: WWTheme.volt.opacity(0.10), radius: 22, x: 0, y: 10)
    }

    private func pipelineNode(_ title: String, detail: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Circle()
                    .fill(color)
                    .frame(width: 5.5, height: 5.5)
                    .shadow(color: color.opacity(0.8), radius: 3)
                Text(title)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            Text(detail)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.58))
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(color.opacity(0.22), lineWidth: 0.8)
        )
    }

    private var emptyPortfolioCard: some View {
        WWCard(padding: 22) {
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(WWTheme.emerald.opacity(0.10))
                        .frame(width: 54, height: 54)
                    Image(systemName: "building.2.crop.circle")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(WWTheme.emerald)
                }
                Text("Ready for Field Capture")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(WWTheme.inkPrimary)
                Text("Launch Wilshire Plaza Tower above to walk through offline Apple FM scans, 0B PII redaction, video cross-check, and 6-page utility PDF parsing.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(WWTheme.inkSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Flighty-Style Building Dossier Card

private struct BuildingDossierCard: View {
    let building: EBEWEBuilding

    private var passedRules: Int {
        max(0, 17 - building.blockerCount - building.warningCount)
    }

    private var queuedCount: Int {
        building.meterScans.filter { $0.status != .done }.count + building.queuedPDFs.filter { $0.status != .done }.count
    }

    var body: some View {
        WWCard(padding: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(building.normalizedBuildingID.isEmpty ? building.rawBuildingID : building.normalizedBuildingID)
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(WWTheme.border, lineWidth: 0.8)
                            )
                            .foregroundStyle(WWTheme.emerald)

                        Text(building.primaryType.displayName.uppercased())
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(WWTheme.inkSecondary)
                            .lineLimit(1)
                    }

                    Text(building.buildingName)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .tracking(-0.3)
                        .foregroundStyle(WWTheme.inkPrimary)
                        .lineLimit(1)

                    Text("\(building.address) · LA \(building.postalCode) · \(building.cbcGrossSqFt.formatted()) SF")
                        .font(.system(size: 12))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                ComplianceRingView(passed: passedRules, total: 17, size: 50, lineWidth: 4.5)
            }

            WWPerforatedDivider()

            HStack(spacing: 6) {
                WWStatusPill(
                    text: building.blockerCount == 0 ? "0 BLOCKERS" : "\(building.blockerCount) BLOCKERS",
                    systemImage: building.blockerCount == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                    color: building.blockerCount == 0 ? WWTheme.emerald : WWTheme.crimson
                )

                if building.warningCount > 0 {
                    WWStatusPill(
                        text: "\(building.warningCount) WARN",
                        color: WWTheme.amber
                    )
                }

                if !building.privacyReceipts.isEmpty {
                    WWStatusPill(
                        text: "0B PII",
                        systemImage: "lock.shield.fill",
                        color: WWTheme.violet
                    )
                }

                if queuedCount > 0 {
                    WWStatusPill(
                        text: "\(queuedCount) QUEUED",
                        systemImage: "tray.full.fill",
                        color: WWTheme.amber
                    )
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(WWTheme.inkSecondary.opacity(0.6))
            }
        }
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
            .navigationTitle("New EBEWE Property")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        WWHaptics.success()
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
                    .fontWeight(.bold)
                }
            }
        }
    }
}

private struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BenchmarkStore
    @State private var copiedURL = false

    private let judgeURL = "https://fb-ailogic26vrt-3291.web.app/judge"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    WWCard {
                        HStack(spacing: 12) {
                            WattwalkBrandMark(size: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Wattwalk Hybrid AI")
                                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Text("Apple Foundation Models + Firebase AI Logic")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(WWTheme.inkSecondary)
                            }
                            Spacer()
                        }
                    }

                    WWCard {
                        WWSectionHeader(
                            eyebrow: "Runtime",
                            title: "Hybrid AI Engine Status",
                            systemImage: "cpu.fill",
                            policyColor: WWTheme.emerald
                        )

                        runtimeRow(
                            "Apple Foundation Models",
                            value: HybridAI.onDeviceUnavailableReason ?? "Ready ($0 On-Device)",
                            healthy: HybridAI.onDeviceUnavailableReason == nil
                        )
                        runtimeRow(
                            "Cloud Model (Remote Config)",
                            value: RemoteConfigService.shared.cloudModelName,
                            healthy: true
                        )
                        runtimeRow(
                            "DQC Server Template",
                            value: RemoteConfigService.shared.dqcServerTemplateID,
                            healthy: true
                        )
                        runtimeRow(
                            "Firebase + App Check",
                            value: FirebaseApp.app() != nil ? "Active" : "Local Mode Only",
                            healthy: FirebaseApp.app() != nil
                        )
                    }

                    WWCard {
                        WWSectionHeader(
                            eyebrow: "Cloud Sync",
                            title: "Firestore Workspace & Web Desk",
                            systemImage: "arrow.triangle.2.circlepath.icloud.fill",
                            policyColor: WWTheme.cobalt
                        )

                        WWFieldContainer(label: "Workspace Code", hint: "Matches /judge filter") {
                            TextField("Workspace Code", text: Binding(
                                get: { store.activeWorkspaceCode },
                                set: { store.setWorkspaceCode($0) }
                            ))
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .textInputAutocapitalization(.never)
                        }

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("DESKTOP COMPANION URL")
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkSecondary)
                                Text(judgeURL)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(WWTheme.cobalt)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button(copiedURL ? "Copied" : "Copy") {
                                UIPasteboard.general.string = judgeURL
                                WWHaptics.light()
                                copiedURL = true
                            }
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(WWTheme.cobalt.opacity(0.16), in: Capsule())
                            .foregroundStyle(WWTheme.cobalt)
                        }
                    }

                    WWCard {
                        Text("OPEN SOURCE LICENSE")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(0.8)
                            .foregroundStyle(WWTheme.inkSecondary)
                        Text("Wattwalk is licensed under the GNU Affero General Public License v3.0 (AGPL-3.0). See LICENSE in the repository.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(WWTheme.inkSecondary)
                    }
                }
                .padding(16)
            }
            .background(WWTheme.canvas)
            .navigationTitle("Runtime & Sync")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
    }

    private func runtimeRow(_ label: String, value: String, healthy: Bool) -> some View {
        HStack {
            HStack(spacing: 6) {
                WWPulseDot(color: healthy ? WWTheme.emerald : WWTheme.amber, size: 5.5, active: healthy)
                Text(label)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(WWTheme.inkPrimary)
            }
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(WWTheme.inkSecondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
    }
}
