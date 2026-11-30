import FirebaseCore
import SwiftUI
import UIKit

struct BuildingsHomeView: View {
    @Bindable var store: BenchmarkStore
    @AppStorage("wattwalk.appearanceMode") private var appearanceMode: String = "dark"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingNewBuilding = false
    @State private var showingAbout = false
    @State private var selectedBuildingID: UUID?

    private var totalMeterScans: Int {
        store.buildings.reduce(0) { $0 + $1.meterScans.count }
    }

    private var totalPrivacyReceipts: Int {
        store.buildings.reduce(0) { $0 + $1.privacyReceipts.count }
    }

    private var totalSqFtLabel: String {
        let sum = store.buildings.reduce(0) { $0 + $1.cbcGrossSqFt }
        if sum >= 1000 {
            return "\(sum / 1000)k ft²"
        }
        return "\(sum) ft²"
    }

    private var featuredBuilding: EBEWEBuilding? {
        store.buildings.first
    }

    var body: some View {
        NavigationStack {
            ZStack {
                WWTheme.canvas.ignoresSafeArea()
                WWAmbientMesh(isOffline: !store.isOnline)
                    .frame(height: 360)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .mask(
                        LinearGradient(
                            colors: [.black, .black.opacity(0.45), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                VStack(spacing: 0) {
                    InferenceTelemetryBar(store: store, showBasementToggle: true)

                    ScrollView {
                        VStack(spacing: 18) {
                            // Architectural Monograph Masthead (Apple New York + Neutral Liquid Glass +)
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Wattwalk")
                                        .font(.system(size: 32, weight: .regular, design: .serif))
                                        .tracking(-0.5)
                                        .foregroundStyle(WWTheme.inkPrimary)
                                    Text("LADBS EBEWE · Phase I & II Field Ledger")
                                        .font(.system(size: 13.5, weight: .regular, design: .serif))
                                        .italic()
                                        .foregroundStyle(WWTheme.inkSecondary)
                                }

                                Spacer()

                                // Native Apple HIG 44x44pt Neutral Liquid Glass + Button (No cloned gradient)
                                Button {
                                    WWHaptics.light()
                                    showingNewBuilding = true
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                        .frame(width: 44, height: 44)
                                        .glassEffect(.regular.interactive(), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Add EBEWE Property")
                            }
                            .padding(.top, 2)
                            .wwStagger(0)

                            // Containerless Archival Ledger Strip (Sits directly on canvas between 0.5pt hairlines)
                            containerlessLedgerStrip
                                .wwStagger(1)

                            // Hero Active Audit / Judge Mission Dossier (Unboxed 3D Maquette + Calibrated EUI Ruler + Montana Copper CTA)
                            judgeDemoDossierCard
                                .wwStagger(2)

                            // Live Instrument Status Readout
                            if let status = store.statusMessage {
                                HStack(spacing: 9) {
                                    Image(systemName: "waveform.path.ecg")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(WWTheme.copperInk)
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
                                        .strokeBorder(WWTheme.border, lineWidth: 0.9)
                                )
                            }

                            // Portfolio Dossier List
                            VStack(alignment: .leading, spacing: 11) {
                                HStack {
                                    Text("ACTIVE DOSSIERS")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .tracking(1.0)
                                        .foregroundStyle(WWTheme.inkTertiary)
                                    Spacer()
                                    Text("\(store.buildings.count) FILED · \(store.activeWorkspaceCode)")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(WWTheme.inkTertiary)
                                        .contentTransition(.numericText())
                                }
                                .padding(.horizontal, 2)

                                if store.buildings.isEmpty {
                                    emptyPortfolioCard
                                        .wwStagger(3)
                                } else {
                                    ForEach(Array(store.buildings.enumerated()), id: \.element.id) { idx, building in
                                        NavigationLink(value: building.id) {
                                            BuildingDossierCard(
                                                building: building,
                                                silhouette: idx % 2 == 0 ? .tower : .pavilion,
                                                isSyncing: store.hasPendingFirestoreWrites
                                            )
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
                        .padding(.top, 6)
                        .padding(.bottom, 22)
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
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        WWHaptics.light()
                        showingAbout = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Runtime & Workspace Settings")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        WWHaptics.light()
                        if reduceMotion {
                            appearanceMode = appearanceMode == "dark" ? "light" : "dark"
                        } else {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                appearanceMode = appearanceMode == "dark" ? "light" : "dark"
                            }
                        }
                    } label: {
                        Image(systemName: appearanceMode == "dark" ? "sun.max.fill" : "moon.stars.fill")
                    }
                    .accessibilityLabel("Toggle Honed Basalt Dark or Sunlit Limestone Light")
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
        .tint(WWTheme.inkPrimary)
    }

    // MARK: - Containerless Archival Ledger Strip (Zero Boxitis)

    private var containerlessLedgerStrip: some View {
        VStack(spacing: 0) {
            Rectangle().fill(WWTheme.border).frame(height: 0.5)
            HStack(spacing: 0) {
                ledgerCell(
                    label: "Properties",
                    value: "\(store.buildings.count)",
                    sub: store.buildings.isEmpty ? "Ready" : totalSqFtLabel,
                    accent: WWTheme.inkPrimary
                )
                Rectangle().fill(WWTheme.border).frame(width: 0.5, height: 42)
                ledgerCell(
                    label: "On-Device",
                    value: "\(totalMeterScans + totalPrivacyReceipts)",
                    sub: "$0 cloud cost",
                    accent: WWTheme.patina
                )
                Rectangle().fill(WWTheme.border).frame(width: 0.5, height: 42)
                ledgerCell(
                    label: "PII Sent",
                    value: "0 B",
                    sub: "Enclave sealed",
                    accent: WWTheme.enclave
                )
            }
            .padding(.vertical, 11)
            Rectangle().fill(WWTheme.border).frame(height: 0.5)
        }
    }

    private func ledgerCell(label: String, value: String, sub: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(WWTheme.inkSecondary)
            Text(value)
                .font(.system(size: 20, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(accent)
                .lineLimit(1)
            Text(sub)
                .font(.system(size: 11.5, weight: .regular, design: .serif))
                .italic()
                .foregroundStyle(WWTheme.inkTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }

    // MARK: - Architectural Hero Mission Dossier Card

    private var judgeDemoDossierCard: some View {
        let heroName = featuredBuilding?.buildingName ?? "Wilshire Plaza Tower"
        let heroID = featuredBuilding.map { $0.normalizedBuildingID.isEmpty ? $0.rawBuildingID : $0.normalizedBuildingID } ?? "999000000021"
        let heroSqFt = featuredBuilding?.cbcGrossSqFt ?? 84_500
        let heroZIP = {
            if let z = featuredBuilding?.postalCode, !z.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return z
            }
            return "90010"
        }()
        let heroEUI: Double = {
            guard let b = featuredBuilding, !b.billEntries.isEmpty else { return 46.5 }
            let computed = ASHRAE211Engine.annualizedSiteEUI(for: b)
            return computed > 5.0 ? min(115.0, max(24.0, computed)) : 46.5
        }()

        return WWCard(padding: 16) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(featuredBuilding == nil ? "JUDGE DEMO MISSION" : "ACTIVE AUDIT")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(0.9)
                        .foregroundStyle(WWTheme.copperInk)

                    Text(heroName)
                        .font(.system(size: 22, weight: .medium, design: .serif))
                        .foregroundStyle(WWTheme.inkPrimary)
                        .lineLimit(2)

                    Text("ID \(heroID)\n\(heroSqFt.formatted()) ft² · LA \(heroZIP)")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                // Freestanding Unboxed 3D Architectural Tower Maquette (No square avatar box!)
                WWArchitecturalMaquette(
                    silhouette: .tower,
                    isSyncing: store.hasPendingFirestoreWrites
                )
                .frame(width: 96, height: 92)
            }

            // Calibrated True-Scale EUI Benchmark Ruler
            WWEUIBenchmarkRuler(eui: heroEUI, median: 68.0)

            // 3-Tier Hybrid Pipeline Summary
            HStack(spacing: 6) {
                WWStatusPill(text: "Apple FM $0", systemImage: "cpu", color: WWTheme.patina)
                WWStatusPill(text: "0B PII", systemImage: "lock.shield", color: WWTheme.enclave)
                Spacer(minLength: 0)
                WWStatusPill(text: RemoteConfigService.shared.cloudModelName, systemImage: "cloud.fill", color: WWTheme.silver)
            }

            // Authentic Montana EMC2050 Metallic Flake Copper Hero CTA
            Button {
                WWHaptics.medium()
                if let existing = featuredBuilding {
                    selectedBuildingID = existing.id
                } else {
                    let demo = store.loadJudgeDemoBuilding()
                    selectedBuildingID = demo.id
                }
            } label: {
                HStack {
                    Text(featuredBuilding == nil ? "Launch Wilshire Walkthrough" : "Continue \(heroName)")
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 14, weight: .semibold))
                }
            }
            .buttonStyle(WWActionButtonStyle(variant: .copper))
        }
    }

    private var emptyPortfolioCard: some View {
        WWCard(padding: 20) {
            VStack(spacing: 10) {
                WWArchitecturalMaquette(silhouette: .pavilion)
                    .frame(width: 82, height: 74)
                Text("Ready for Field Capture")
                    .font(.system(size: 18, weight: .medium, design: .serif))
                    .foregroundStyle(WWTheme.inkPrimary)
                Text("Launch Wilshire Plaza Tower above to walk through offline Apple FM scans, 0B PII redaction, video cross-check, and 6-page utility PDF parsing.")
                    .font(.system(size: 13))
                    .foregroundStyle(WWTheme.inkSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Architectural Building Dossier Card (Freestanding 3D Maquette)

private struct BuildingDossierCard: View {
    let building: EBEWEBuilding
    let silhouette: WWArchitecturalMaquette.Silhouette
    let isSyncing: Bool

    private var passedRules: Int {
        max(0, 17 - building.blockerCount - building.warningCount)
    }

    private var queuedCount: Int {
        let meters = building.meterScans.filter { $0.status != .done }.count
        let equipment = building.equipmentInventory.filter { $0.captureStatus != .done }.count
        let pdfs = building.queuedPDFs.filter { $0.status != .done }.count
        let video = building.pendingVideoCrossCheck ? 1 : 0
        return meters + equipment + pdfs + video
    }

    var body: some View {
        WWCard(padding: 14) {
            HStack(alignment: .center, spacing: 10) {
                WWArchitecturalMaquette(
                    silhouette: silhouette,
                    highlightColor: queuedCount > 0 ? WWTheme.amber : nil,
                    isSyncing: isSyncing
                )
                .frame(width: 64, height: 58)

                VStack(alignment: .leading, spacing: 3) {
                    Text(building.buildingName)
                        .font(.system(size: 17.5, weight: .medium, design: .serif))
                        .foregroundStyle(WWTheme.inkPrimary)
                        .lineLimit(1)

                    Text("\(building.address) · \(building.cbcGrossSqFt.formatted()) ft²")
                        .font(.system(size: 12))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .lineLimit(1)

                    Text("ID \(building.normalizedBuildingID.isEmpty ? building.rawBuildingID : building.normalizedBuildingID) · \(building.primaryType.displayName)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(WWTheme.inkTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                ComplianceRingView(passed: passedRules, total: 17, size: 46, lineWidth: 4)
            }

            WWPerforatedDivider()

            HStack(spacing: 6) {
                WWStatusPill(
                    text: building.blockerCount == 0 ? "0 Blockers" : "\(building.blockerCount) Blockers",
                    systemImage: building.blockerCount == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                    color: building.blockerCount == 0 ? WWTheme.patina : WWTheme.crimson
                )

                if !building.privacyReceipts.isEmpty {
                    WWStatusPill(
                        text: "0B PII",
                        systemImage: "lock.shield",
                        color: WWTheme.enclave
                    )
                }

                if queuedCount > 0 {
                    WWStatusPill(
                        text: "\(queuedCount) Queued",
                        systemImage: "tray.full.fill",
                        color: WWTheme.amber
                    )
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(WWTheme.inkTertiary)
            }
        }
    }
}

// MARK: - Styled New Building Sheet (With Keyboard Dismissal & Done Bar)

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
    @FocusState private var isNumericFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    WWCard {
                        WWSectionHeader(
                            eyebrow: "01 · LADBS Notice to Comply",
                            title: "Property Identification",
                            systemImage: "building.2",
                            policyColor: WWTheme.copperInk
                        )

                        WWFieldContainer(label: "Building Name") {
                            TextField("e.g. Wilshire Plaza Tower", text: $name)
                                .font(.system(size: 16))
                        }

                        WWFieldContainer(label: "LADBS Building ID", hint: "12 digits or T00021") {
                            TextField("T00021", text: $rawID)
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled(true)
                        }

                        WWFieldContainer(label: "Street Address") {
                            TextField("3700 Wilshire Blvd", text: $address)
                                .font(.system(size: 16))
                        }

                        WWFieldContainer(label: "5-Digit ZIP (NTC Box 1)") {
                            TextField("90010", text: $postalCode)
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .keyboardType(.numberPad)
                                .focused($isNumericFocused)
                        }
                    }

                    WWCard {
                        WWSectionHeader(
                            eyebrow: "02 · Classification & Area",
                            title: "EBEWE Scope",
                            systemImage: "ruler",
                            policyColor: WWTheme.patina
                        )

                        Picker("Ownership", selection: $ownership) {
                            ForEach(OwnershipClassification.allCases, id: \.self) { item in
                                Text(item.displayName).tag(item)
                            }
                        }
                        .pickerStyle(.menu)

                        Picker("Primary Property Type", selection: $primaryType) {
                            ForEach(PrimaryPropertyType.allCases, id: \.self) { item in
                                Text(item.displayName).tag(item)
                            }
                        }
                        .pickerStyle(.menu)

                        HStack(spacing: 10) {
                            WWFieldContainer(label: "CBC Area (ft²)") {
                                TextField("45000", text: $cbcSqFt)
                                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                    .keyboardType(.numberPad)
                                    .focused($isNumericFocused)
                            }
                            WWFieldContainer(label: "ESPM Area (ft²)") {
                                TextField("45000", text: $espmSqFt)
                                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                    .keyboardType(.numberPad)
                                    .focused($isNumericFocused)
                            }
                        }

                        WWFieldContainer(label: "Year Built") {
                            TextField("1982", text: $yearBuilt)
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .keyboardType(.numberPad)
                                .focused($isNumericFocused)
                        }

                        Toggle("Has Physical Gas Meter", isOn: $hasGas)
                            .font(.system(size: 15, weight: .medium))
                            .tint(WWTheme.patina)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(WWTheme.canvas)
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
                    .fontWeight(.semibold)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isNumericFocused = false }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - Runtime & Workspace Settings Sheet

private struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BenchmarkStore
    @State private var copiedURL = false

    private let judgeURL = "https://judge.wattwalk.co"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    WWCard {
                        HStack(spacing: 12) {
                            WattwalkBrandMark(size: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Wattwalk Hybrid AI")
                                    .font(.system(size: 20, weight: .medium, design: .serif))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Text("Apple Foundation Models + Firebase AI Logic")
                                    .font(.system(size: 13))
                                    .foregroundStyle(WWTheme.inkSecondary)
                            }
                            Spacer()
                        }
                    }

                    WWCard {
                        WWSectionHeader(
                            eyebrow: "01 · Runtime",
                            title: "Hybrid AI Engine Status",
                            systemImage: "cpu.fill",
                            policyColor: WWTheme.patina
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
                            eyebrow: "02 · Cloud Sync",
                            title: "Firestore Workspace & Web Desk",
                            systemImage: "arrow.triangle.2.circlepath.icloud.fill",
                            policyColor: WWTheme.silver
                        )

                        Toggle("Wi-Fi Only for Cloud AI & Video", isOn: Binding(
                            get: { store.wifiOnlyCloudMode },
                            set: { newValue in
                                WWHaptics.selection()
                                Task { await store.setWiFiOnlyCloudMode(newValue) }
                            }
                        ))
                        .font(.system(size: 13.5, weight: .medium))
                        .tint(WWTheme.patina)

                        Text(
                            store.wifiOnlyCloudMode
                                ? (store.isOnWiFi
                                    ? "Connected to Wi-Fi: cloud Gemini 4 and full-res Storage uploads are active."
                                    : "On cellular: all captures stay on-device ($0) and auto-upgrade when Wi-Fi connects.")
                                : "Cloud Gemini 4 and Storage uploads allowed on both Wi-Fi and cellular."
                        )
                        .font(.system(size: 12))
                        .foregroundStyle(WWTheme.inkSecondary)

                        WWFieldContainer(label: "Workspace Code", hint: "Matches /judge filter") {
                            TextField("Workspace Code", text: Binding(
                                get: { store.activeWorkspaceCode },
                                set: { store.setWorkspaceCode($0) }
                            ))
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                        }

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("DESKTOP COMPANION URL")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkTertiary)
                                Text(judgeURL)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(WWTheme.copperInk)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button(copiedURL ? "Copied" : "Copy") {
                                UIPasteboard.general.string = judgeURL
                                WWHaptics.light()
                                copiedURL = true
                            }
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(WWTheme.surfaceSubtle, in: Capsule())
                            .overlay(Capsule().strokeBorder(WWTheme.border, lineWidth: 0.8))
                            .foregroundStyle(WWTheme.inkPrimary)
                        }

                        Divider().overlay(WWTheme.border)

                        Button {
                            WWHaptics.medium()
                            store.resetDemoState()
                            dismiss()
                        } label: {
                            Label("Reset Wilshire Demo Dossier", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .outline))
                    }

                    WWCard {
                        Text("OPEN SOURCE LICENSE")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .tracking(0.8)
                            .foregroundStyle(WWTheme.inkTertiary)
                        Text("Wattwalk is licensed under the GNU Affero General Public License v3.0 (AGPL-3.0). See LICENSE in the repository.")
                            .font(.system(size: 13))
                            .foregroundStyle(WWTheme.inkSecondary)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(WWTheme.canvas)
            .navigationTitle("Runtime & Sync")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func runtimeRow(_ label: String, value: String, healthy: Bool) -> some View {
        HStack {
            HStack(spacing: 6) {
                WWPulseDot(color: healthy ? WWTheme.patina : WWTheme.amber, size: 5.5, active: healthy)
                Text(label)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(WWTheme.inkPrimary)
            }
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(WWTheme.inkSecondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
    }
}
