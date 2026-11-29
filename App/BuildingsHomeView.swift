import FirebaseCore
import SwiftUI
import UIKit

struct BuildingsHomeView: View {
    @Bindable var store: BenchmarkStore
    @State private var showingNewBuilding = false
    @State private var showingAbout = false
    @State private var selectedBuildingID: UUID?

    private var totalBlockers: Int {
        store.buildings.reduce(0) { $0 + $1.blockerCount }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                InferenceTelemetryBar(store: store, showBasementToggle: true)

                ScrollView {
                    VStack(spacing: 16) {
                        // Brand Identity Header
                        HStack(spacing: 12) {
                            WattwalkBrandMark(size: 40)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("LA EBEWE PHASE I")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .tracking(1.1)
                                    .foregroundStyle(WWTheme.emeraldDeep)
                                Text("Wattwalk")
                                    .font(.system(size: 26, weight: .bold, design: .rounded))
                                    .foregroundStyle(WWTheme.inkPrimary)
                            }

                            Spacer()

                            Text(store.activeWorkspaceCode)
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(WWTheme.surface, in: Capsule())
                                .overlay(
                                    Capsule().strokeBorder(WWTheme.border, lineWidth: 1)
                                )
                                .foregroundStyle(WWTheme.inkSecondary)
                        }
                        .padding(.top, 4)

                        // Judge Demo Spotlight Card
                        judgeDemoSpotlightCard

                        // Portfolio KPI Strip (when properties exist)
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
                                    accent: totalBlockers == 0 ? WWTheme.emeraldDeep : WWTheme.crimson
                                )
                                WWStatTile(
                                    label: "Wi-Fi Queue",
                                    value: "\(store.totalQueuedItemsCount)",
                                    accent: store.totalQueuedItemsCount == 0 ? WWTheme.inkSecondary : WWTheme.amber
                                )
                            }
                        }

                        // Live Status Callout
                        if let status = store.statusMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "waveform.path.ecg")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(WWTheme.cobalt)
                                Text(status)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(WWTheme.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(WWTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(WWTheme.cobalt.opacity(0.22), lineWidth: 1)
                            )
                        }

                        // Buildings Section
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("BENCHMARKING PORTFOLIO")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .tracking(0.8)
                                    .foregroundStyle(WWTheme.inkSecondary)
                                Spacer()
                                Text("\(store.buildings.count) total")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkSecondary)
                            }
                            .padding(.horizontal, 2)

                            if store.buildings.isEmpty {
                                emptyPortfolioCard
                            } else {
                                ForEach(store.buildings) { building in
                                    NavigationLink(value: building.id) {
                                        BuildingCardView(building: building)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            if let idx = store.buildings.firstIndex(where: { $0.id == building.id }) {
                                                store.deleteBuildings(at: IndexSet(integer: idx))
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
                    .padding(.vertical, 12)
                    .padding(.bottom, 24)
                }
                .background(WWTheme.canvas)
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
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(WWTheme.inkPrimary)
                    }
                    .accessibilityLabel("Runtime & Workspace Settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        WWHaptics.light()
                        showingNewBuilding = true
                    } label: {
                        Label("Add Property", systemImage: "plus")
                    }
                    .tint(WWTheme.inkPrimary)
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
        .tint(WWTheme.emeraldDeep)
    }

    private var judgeDemoSpotlightCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(WWTheme.emerald)
                        Text("1-TAP JUDGE DEMO")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(1.0)
                            .foregroundStyle(WWTheme.emerald)
                    }

                    Text("Wilshire Plaza Tower")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text("T00021 -> 999000000021 · 84,500 sq ft")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }

                Spacer()

                Text("LA 90010")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.12), in: Capsule())
                    .foregroundStyle(Color.white.opacity(0.9))
            }

            // Balanced 2x2 Capability Grid (all 4 visible without clipping)
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 7),
                    GridItem(.flexible(), spacing: 7),
                ],
                spacing: 7
            ) {
                demoCapabilityChip("Apple FM $0", icon: "cpu.fill")
                demoCapabilityChip("0B PII Lock", icon: "lock.shield.fill")
                demoCapabilityChip("Video Audit", icon: "video.fill")
                demoCapabilityChip("6-Page PDF", icon: "doc.text.fill")
            }

            Button {
                WWHaptics.medium()
                let demo = store.loadJudgeDemoBuilding()
                selectedBuildingID = demo.id
            } label: {
                HStack {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("Launch Demo Walkthrough")
                        .font(.system(size: 14, weight: .bold))
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .bold))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(WWTheme.emerald, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(WWTheme.brandNavyDeep)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(WWTheme.heroGradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(WWTheme.emerald.opacity(0.38), lineWidth: 1.2)
        )
        .shadow(color: WWTheme.brandNavy.opacity(0.22), radius: 14, x: 0, y: 6)
    }

    private func demoCapabilityChip(_ text: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(WWTheme.emerald)
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.92))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private var emptyPortfolioCard: some View {
        WWCard {
            VStack(spacing: 10) {
                Image(systemName: "building.2.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(WWTheme.inkSecondary.opacity(0.55))
                Text("No LA EBEWE Properties Yet")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(WWTheme.inkPrimary)
                Text("Launch the 1-Tap Judge Demo above or tap Add to register a covered Los Angeles building.")
                    .font(.system(size: 13))
                    .foregroundStyle(WWTheme.inkSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
    }
}

private struct BuildingCardView: View {
    let building: EBEWEBuilding

    private var passedRules: Int {
        max(0, 17 - building.blockerCount - building.warningCount)
    }

    private var queuedCount: Int {
        building.meterScans.filter { $0.status != .done }.count + building.queuedPDFs.filter { $0.status != .done }.count
    }

    var body: some View {
        WWCard(padding: 15) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(building.normalizedBuildingID.isEmpty ? building.rawBuildingID : building.normalizedBuildingID)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .foregroundStyle(WWTheme.inkPrimary)

                        Text(building.primaryType.displayName)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(WWTheme.inkSecondary)
                            .lineLimit(1)
                    }

                    Text(building.buildingName)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(WWTheme.inkPrimary)
                        .lineLimit(1)

                    Text("\(building.address), Los Angeles, CA \(building.postalCode)")
                        .font(.system(size: 12.5))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                ComplianceRingView(passed: passedRules, total: 17, size: 48, lineWidth: 4.5)
            }

            Divider()
                .overlay(WWTheme.border)

            HStack(spacing: 6) {
                WWStatusPill(
                    text: building.blockerCount == 0 ? "0 Blockers" : "\(building.blockerCount) Blockers",
                    systemImage: building.blockerCount == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                    color: building.blockerCount == 0 ? WWTheme.emeraldDeep : WWTheme.crimson
                )

                if building.warningCount > 0 {
                    WWStatusPill(
                        text: "\(building.warningCount) Warn",
                        systemImage: "exclamationmark.circle.fill",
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
                        text: "\(queuedCount) Queued",
                        systemImage: "tray.full.fill",
                        color: WWTheme.amber
                    )
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(WWTheme.inkSecondary.opacity(0.55))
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
            .navigationTitle("New EBEWE Building")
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
                            WattwalkBrandMark(size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Wattwalk Hybrid AI")
                                    .font(.system(size: 18, weight: .bold, design: .rounded))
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
                                Text("Desktop Companion URL")
                                    .font(.system(size: 11, weight: .semibold))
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
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(WWTheme.cobalt.opacity(0.14), in: Capsule())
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
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func runtimeRow(_ label: String, value: String, healthy: Bool) -> some View {
        HStack {
            HStack(spacing: 6) {
                Circle()
                    .fill(healthy ? WWTheme.emerald : WWTheme.amber)
                    .frame(width: 7, height: 7)
                Text(label)
                    .font(.system(size: 13, weight: .medium))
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
