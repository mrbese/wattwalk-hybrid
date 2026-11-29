import SwiftUI

/// Persistent top bar showing live network / Simulated Basement Offline status,
/// Firestore sync state, queued item count, and the most recent InferenceTelemetry pill.
struct InferenceTelemetryBar: View {
    let store: BenchmarkStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Label(
                    store.isOnline ? "Online" : (store.simulateBasementOffline ? "Basement Offline" : "Offline"),
                    systemImage: store.isOnline ? "wifi" : "wifi.slash"
                )
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background((store.isOnline ? Color.green : Color.orange).opacity(0.15), in: Capsule())
                .foregroundStyle(store.isOnline ? .green : .orange)

                Label(
                    store.hasPendingFirestoreWrites ? "Pending Sync" : "Synced",
                    systemImage: store.hasPendingFirestoreWrites ? "arrow.triangle.2.circlepath" : "checkmark.icloud"
                )
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background((store.hasPendingFirestoreWrites ? Color.orange : Color.blue).opacity(0.12), in: Capsule())
                .foregroundStyle(store.hasPendingFirestoreWrites ? .orange : .blue)

                if store.totalQueuedItemsCount > 0 {
                    Label("\(store.totalQueuedItemsCount) Queued", systemImage: "tray.full")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(0.18), in: Capsule())
                        .foregroundStyle(.orange)
                }

                Spacer()
            }

            if let telemetry = store.lastTelemetry {
                TelemetryBadge(telemetry: telemetry, compact: true)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }
}

/// Honest per-card inference badge color-coded by true execution engine.
struct TelemetryBadge: View {
    let telemetry: InferenceTelemetry
    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Label(telemetry.pillTitle, systemImage: iconName)
                    .font(compact ? .caption2.weight(.semibold) : .caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(tint.opacity(0.15), in: Capsule())
                    .foregroundStyle(tint)

                if !compact {
                    Text(telemetry.routingMode.rawValue)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
            }

            if let reason = telemetry.fallbackReason, !reason.isEmpty {
                Text("Note: \(reason)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var iconName: String {
        switch telemetry.engine {
        case .appleFoundationModels:
            return telemetry.routingMode == .onlyOnDevice ? "lock.shield.fill" : "iphone"
        case .localVisionAndRules:
            return telemetry.routingMode == .onlyOnDevice ? "lock.shield" : "cpu"
        case .cloudGemini:
            return "cloud.fill"
        case .serverPromptTemplate:
            return "server.rack"
        case .queuedOffline:
            return "clock.arrow.circlepath"
        }
    }

    private var tint: Color {
        switch telemetry.engine {
        case .appleFoundationModels:
            return telemetry.routingMode == .onlyOnDevice ? .purple : .green
        case .localVisionAndRules:
            return telemetry.routingMode == .onlyOnDevice ? .purple : .teal
        case .cloudGemini, .serverPromptTemplate:
            return .blue
        case .queuedOffline:
            return .orange
        }
    }
}
