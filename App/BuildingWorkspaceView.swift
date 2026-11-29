import SwiftUI

struct BuildingWorkspaceView: View {
    @Bindable var store: BenchmarkStore
    let buildingID: UUID
    @State private var selectedStep: Int = 0
    @Namespace private var stepIndicatorNamespace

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

            VStack(spacing: 0) {
                InferenceTelemetryBar(store: store, showBasementToggle: true)

                if store.simulateBasementOffline {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.shield.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("Basement Offline Active: Apple FM + local rules only. Cloud and Firestore writes queue automatically.")
                            .font(.system(size: 11.5, weight: .semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button("Go Online") {
                            WWHaptics.medium()
                            Task { await store.setSimulateBasementOffline(false) }
                        }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.white, in: Capsule())
                        .foregroundStyle(WWTheme.amber)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(WWTheme.amber.opacity(0.16))
                    .foregroundStyle(WWTheme.amber)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                // 4-Stage Precision Workflow Rail
                workflowStepRail(for: building)

                Group {
                    switch selectedStep {
                    case 0:
                        Step1IntakeView(building: binding) {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                selectedStep = 1
                            }
                        }
                    case 1:
                        Step2WalkthroughView(store: store, building: binding) {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                selectedStep = 2
                            }
                        }
                    case 2:
                        Step3BillsAndDQCView(store: store, building: binding) {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                selectedStep = 3
                            }
                        }
                    default:
                        Step4ExportView(building: binding)
                    }
                }
                .background(WWTheme.canvas)
            }
            .animation(.easeInOut(duration: 0.22), value: store.simulateBasementOffline)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(building.buildingName)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(WWTheme.inkPrimary)
                            .lineLimit(1)
                        Text("LADBS \(building.normalizedBuildingID.isEmpty ? building.rawBuildingID : building.normalizedBuildingID)")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(WWTheme.inkSecondary)
                    }
                }
            }
        } else {
            ContentUnavailableView("Building Not Found", systemImage: "building.2.crop.circle")
        }
    }

    private func workflowStepRail(for building: EBEWEBuilding) -> some View {
        let steps: [(index: Int, number: String, title: String, completed: Bool)] = [
            (0, "1", "Intake", EBEWERulesEngine.normalizeBuildingID(building.rawBuildingID).isValid12Digit),
            (1, "2", "Walk", !building.meterScans.isEmpty && !building.privacyReceipts.isEmpty),
            (2, "3", "Bills", !building.billEntries.isEmpty),
            (3, "4", "Filing", building.checklist.ladbsRegistrationFeePaid && building.checklist.ladbsDataRequestTransmitted),
        ]

        return HStack(spacing: 6) {
            ForEach(steps, id: \.index) { step in
                let isSelected = selectedStep == step.index
                Button {
                    WWHaptics.light()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        selectedStep = step.index
                    }
                } label: {
                    HStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(
                                    isSelected
                                        ? WWTheme.emerald
                                        : (step.completed ? WWTheme.emerald.opacity(0.20) : WWTheme.inkSecondary.opacity(0.15))
                                )
                                .frame(width: 18, height: 18)

                            if step.completed && !isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .black))
                                    .foregroundStyle(WWTheme.emeraldDeep)
                            } else {
                                Text(step.number)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(isSelected ? WWTheme.brandNavyDeep : WWTheme.inkSecondary)
                            }
                        }

                        Text(step.title)
                            .font(.system(size: 12, weight: isSelected ? .bold : .semibold))
                            .foregroundStyle(isSelected ? Color.white : WWTheme.inkSecondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(WWTheme.stepSelectedFill)
                                .matchedGeometryEffect(id: "activeStepPill", in: stepIndicatorNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(WWTheme.border, lineWidth: 1)
        )
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(WWTheme.surface)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(WWTheme.border)
                .frame(height: 1)
        }
    }
}
