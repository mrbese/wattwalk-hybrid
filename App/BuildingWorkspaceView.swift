import SwiftUI

struct BuildingWorkspaceView: View {
    @Bindable var store: BenchmarkStore
    let buildingID: UUID
    @State private var selectedStep: Int = 0
    @Namespace private var dockNamespace

    private var buildingBinding: Binding<EBEWEBuilding>? {
        guard let idx = store.buildings.firstIndex(where: { $0.id == buildingID }) else { return nil }
        return Binding(
            get: { store.buildings[idx] },
            set: { store.updateBuilding($0) }
        )
    }

    var body: some View {
        if let binding = buildingBinding {
            let building = binding.wrappedValue

            ZStack {
                WWTheme.canvas.ignoresSafeArea()

                // Ambient Mesh shifts live from Electric Volt (Online) to Tungsten Vault (Basement Offline)
                WWAmbientMesh(isOffline: !store.isOnline)
                    .frame(height: 360)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .mask(
                        LinearGradient(
                            colors: [.black, .black.opacity(0.55), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                VStack(spacing: 0) {
                    InferenceTelemetryBar(store: store, showBasementToggle: true)

                    if store.simulateBasementOffline {
                        HStack(spacing: 8) {
                            Image(systemName: "bolt.shield.fill")
                                .font(.system(size: 12, weight: .bold))
                                .symbolEffect(.pulse)
                            Text("Basement Vault Active: Apple FM + local rules only. Cloud & Firestore queued.")
                                .font(.system(size: 11.5, weight: .semibold))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Button("Online") {
                                WWHaptics.heavy()
                                Task { await store.setSimulateBasementOffline(false) }
                            }
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(WWTheme.amber, in: Capsule())
                            .foregroundStyle(WWTheme.voltInk)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(WWTheme.amber.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(WWTheme.amber.opacity(0.35), lineWidth: 1)
                        )
                        .foregroundStyle(WWTheme.amber)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    Group {
                        switch selectedStep {
                        case 0:
                            Step1IntakeView(building: binding) {
                                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                                    selectedStep = 1
                                }
                            }
                        case 1:
                            Step2WalkthroughView(store: store, building: binding) {
                                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                                    selectedStep = 2
                                }
                            }
                        case 2:
                            Step3BillsAndDQCView(store: store, building: binding) {
                                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                                    selectedStep = 3
                                }
                            }
                        default:
                            Step4ExportView(building: binding)
                        }
                    }
                    .id(selectedStep)
                    .transition(.opacity.combined(with: .scale(scale: 0.99)))
                }
            }
            // Floating Thumb-Reach iOS 27 Liquid Glass Step Dock
            .safeAreaInset(edge: .bottom) {
                floatingLiquidGlassDock(for: building)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.84), value: store.simulateBasementOffline)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(building.buildingName)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(WWTheme.inkPrimary)
                            .lineLimit(1)
                        Text("LADBS \(building.normalizedBuildingID.isEmpty ? building.rawBuildingID : building.normalizedBuildingID)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(WWTheme.emerald)
                    }
                }
            }
        } else {
            ContentUnavailableView("Building Not Found", systemImage: "building.2.crop.circle")
        }
    }

    private func floatingLiquidGlassDock(for building: EBEWEBuilding) -> some View {
        let steps: [(index: Int, icon: String, title: String, completed: Bool)] = [
            (0, "building.2.fill", "Intake", EBEWERulesEngine.normalizeBuildingID(building.rawBuildingID).isValid12Digit),
            (1, "viewfinder", "Walk", !building.meterScans.isEmpty && !building.privacyReceipts.isEmpty),
            (2, "doc.text.fill", "Bills", !building.billEntries.isEmpty),
            (3, "checkmark.seal.fill", "Filing", building.checklist.ladbsRegistrationFeePaid && building.checklist.ladbsDataRequestTransmitted),
        ]

        return HStack(spacing: 4) {
            ForEach(steps, id: \.index) { step in
                let isSelected = selectedStep == step.index
                Button {
                    WWHaptics.light()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                        selectedStep = step.index
                    }
                } label: {
                    HStack(spacing: 5) {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: step.icon)
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(isSelected ? WWTheme.voltInk : WWTheme.inkPrimary.opacity(0.8))

                            if step.completed && !isSelected {
                                Circle()
                                    .fill(WWTheme.emerald)
                                    .frame(width: 6, height: 6)
                                    .offset(x: 4, y: -3)
                            }
                        }

                        Text(step.title)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(isSelected ? WWTheme.voltInk : WWTheme.inkSecondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(WWTheme.volt)
                                .matchedGeometryEffect(id: "liquidDockPill", in: dockNamespace)
                                .shadow(color: WWTheme.volt.opacity(0.35), radius: 8, x: 0, y: 2)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .glassEffect(.regular.interactive(), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(WWTheme.specularTop.opacity(0.75), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.32), radius: 18, x: 0, y: 8)
    }
}
