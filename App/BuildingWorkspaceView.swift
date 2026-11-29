import SwiftUI

struct BuildingWorkspaceView: View {
    @Bindable var store: BenchmarkStore
    let buildingID: UUID
    @State private var selectedStep: Int = 0

    private var buildingBinding: Binding<EBEWEBuilding>? {
        guard let idx = store.buildings.firstIndex(where: { $0.id == buildingID }) else { return nil }
        return Binding(
            get: { store.buildings[idx] },
            set: { store.updateBuilding($0) }
        )
    }

    var body: some View {
        if let binding = buildingBinding {
            VStack(spacing: 0) {
                InferenceTelemetryBar(store: store)

                VStack(spacing: 8) {
                    Toggle(
                        "Simulate Basement Offline (Disables Cloud + Firestore Network)",
                        isOn: Binding(
                            get: { store.simulateBasementOffline },
                            set: { newValue in
                                Task { await store.setSimulateBasementOffline(newValue) }
                            }
                        )
                    )
                    .font(.caption.weight(.medium))
                    .tint(.orange)

                    Picker("Workflow Step", selection: $selectedStep) {
                        Text("1. Intake").tag(0)
                        Text("2. Walk").tag(1)
                        Text("3. Bills").tag(2)
                        Text("4. Export").tag(3)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemGroupedBackground))

                Group {
                    switch selectedStep {
                    case 0:
                        Step1IntakeView(building: binding)
                    case 1:
                        Step2WalkthroughView(store: store, building: binding)
                    case 2:
                        Step3BillsAndDQCView(store: store, building: binding)
                    default:
                        Step4ExportView(building: binding)
                    }
                }
            }
            .navigationTitle(binding.wrappedValue.buildingName)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("Building Not Found", systemImage: "building.2.crop.circle")
        }
    }
}
