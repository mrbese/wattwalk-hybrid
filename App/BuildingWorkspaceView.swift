import SwiftUI

struct BuildingWorkspaceView: View {
    @Bindable var store: BenchmarkStore
    let buildingID: UUID
    @State private var selectedStep: Int = 0
    @Namespace private var dockNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var buildingBinding: Binding<EBEWEBuilding>? {
        guard let initial = store.buildings.first(where: { $0.id == buildingID }) else { return nil }
        return Binding(
            get: { store.buildings.first(where: { $0.id == buildingID }) ?? initial },
            set: { store.updateBuilding($0) }
        )
    }

    var body: some View {
        if let binding = buildingBinding {
            let building = binding.wrappedValue

            ZStack(alignment: .bottom) {
                WWTheme.canvas.ignoresSafeArea()

                WWAmbientMesh(isOffline: !store.isOnline)
                    .frame(height: 300)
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

                    if store.simulateBasementOffline {
                        HStack(spacing: 10) {
                            Image(systemName: "wifi.slash")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Basement Vault Active: Apple FM + local rules only. Cloud & Firestore queued.")
                                .font(.system(size: 12, weight: .medium))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Button("Go Online") {
                                WWHaptics.selection()
                                Task { await store.setSimulateBasementOffline(false) }
                            }
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(WWTheme.brassFill, in: Capsule())
                            .foregroundStyle(WWTheme.brassInk)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(WWTheme.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(WWTheme.amber.opacity(0.32), lineWidth: 0.9)
                        )
                        .foregroundStyle(WWTheme.inkPrimary)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                        .transition(.opacity)
                    }

                    Group {
                        switch selectedStep {
                        case 0:
                            Step1IntakeView(store: store, building: binding) {
                                switchStep(to: 1)
                            }
                        case 1:
                            Step2WalkthroughView(store: store, building: binding) {
                                switchStep(to: 2)
                            }
                        case 2:
                            Step3BillsAndDQCView(store: store, building: binding) {
                                switchStep(to: 3)
                            }
                        default:
                            Step4ExportView(building: binding)
                        }
                    }
                    .id(selectedStep)
                    .transition(.opacity)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .overlay(alignment: .bottom) {
                        LinearGradient(
                            colors: [WWTheme.canvas.opacity(0), WWTheme.canvas],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 18)
                        .allowsHitTesting(false)
                    }
                }
                .padding(.bottom, 74)

                // Floating iOS 27 Native Liquid Glass Step Dock
                // Pinned behind software keyboard via .ignoresSafeArea(.keyboard, edges: .bottom)
                floatingLiquidGlassDock(for: building)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: store.simulateBasementOffline)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(building.buildingName)
                            .font(.system(size: 16, weight: .medium, design: .serif))
                            .foregroundStyle(WWTheme.inkPrimary)
                            .lineLimit(1)
                        Text("LADBS \(building.normalizedBuildingID.isEmpty ? building.rawBuildingID : building.normalizedBuildingID)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(WWTheme.copperInk)
                    }
                }
            }
        } else {
            ContentUnavailableView("Building Not Found", systemImage: "building.2.crop.circle")
        }
    }

    private func switchStep(to step: Int) {
        if reduceMotion {
            selectedStep = step
        } else {
            withAnimation(.spring(duration: 0.34, bounce: 0.14)) {
                selectedStep = step
            }
        }
    }

    private func floatingLiquidGlassDock(for building: EBEWEBuilding) -> some View {
        let steps: [(index: Int, number: String, title: String, completed: Bool)] = [
            (0, "01", "Intake", EBEWERulesEngine.normalizeBuildingID(building.rawBuildingID).isValid12Digit),
            (1, "02", "Walk", !building.meterScans.isEmpty && !building.privacyReceipts.isEmpty),
            (2, "03", "Bills", !building.billEntries.isEmpty),
            (3, "04", "Export", building.checklist.ladbsRegistrationFeePaid && building.checklist.ladbsDataRequestTransmitted),
        ]

        return GlassEffectContainer(spacing: 4) {
            HStack(spacing: 2) {
                ForEach(steps, id: \.index) { step in
                    let isSelected = selectedStep == step.index
                    Button {
                        WWHaptics.selection()
                        switchStep(to: step.index)
                    } label: {
                        VStack(spacing: 1.5) {
                            HStack(spacing: 3) {
                                Text(step.number)
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                if step.completed && !isSelected {
                                    Circle()
                                        .fill(WWTheme.patina)
                                        .frame(width: 5, height: 5)
                                }
                            }
                            Text(step.title)
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? WWTheme.copperInk : WWTheme.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(WWTheme.copperInk.opacity(0.16))
                                    .matchedGeometryEffect(id: "liquidDockLens", in: dockNamespace)
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Step \(step.number), \(step.title)\(step.completed ? ", completed" : "")")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(5)
            .glassEffect(.regular.interactive(), in: Capsule())
        }
    }
}
