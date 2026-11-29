import SwiftUI

/// Compact precision telemetry strip showing live connectivity (or Basement Offline mode),
/// Firestore sync state, queued capture count, and the most recent Hybrid AI execution badge.
struct InferenceTelemetryBar: View {
    let store: BenchmarkStore
    var showBasementToggle: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if showBasementToggle {
                    Button {
                        WWHaptics.medium()
                        let nextState = !store.simulateBasementOffline
                        Task { await store.setSimulateBasementOffline(nextState) }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(store.isOnline ? WWTheme.emerald : WWTheme.amber)
                                .frame(width: 7, height: 7)
                            Text(store.isOnline ? "Online" : (store.simulateBasementOffline ? "Basement Mode" : "Offline"))
                                .font(.system(size: 11, weight: .bold))
                            Image(systemName: store.isOnline ? "wifi" : "wifi.slash")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            (store.isOnline ? WWTheme.emerald : WWTheme.amber).opacity(store.isOnline ? 0.13 : 0.20),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder((store.isOnline ? WWTheme.emerald : WWTheme.amber).opacity(0.32), lineWidth: 1)
                        )
                        .foregroundStyle(store.isOnline ? WWTheme.emeraldDeep : WWTheme.amber)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Toggle Simulated Basement Offline Mode")
                } else {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(store.isOnline ? WWTheme.emerald : WWTheme.amber)
                            .frame(width: 7, height: 7)
                        Text(store.isOnline ? "Online" : (store.simulateBasementOffline ? "Basement Mode" : "Offline"))
                            .font(.system(size: 11, weight: .bold))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background((store.isOnline ? WWTheme.emerald : WWTheme.amber).opacity(0.13), in: Capsule())
                    .foregroundStyle(store.isOnline ? WWTheme.emeraldDeep : WWTheme.amber)
                }

                HStack(spacing: 4) {
                    Image(systemName: store.hasPendingFirestoreWrites ? "arrow.triangle.2.circlepath" : "checkmark.icloud.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text(store.hasPendingFirestoreWrites ? "Pending Sync" : "Synced")
                        .font(.system(size: 11, weight: .semibold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background((store.hasPendingFirestoreWrites ? WWTheme.amber : WWTheme.cobalt).opacity(0.12), in: Capsule())
                .foregroundStyle(store.hasPendingFirestoreWrites ? WWTheme.amber : WWTheme.cobalt)

                if store.totalQueuedItemsCount > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: store.isProcessingQueue ? "arrow.up.circle.fill" : "tray.full.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text("\(store.totalQueuedItemsCount) Queued")
                            .font(.system(size: 11, weight: .bold))
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(WWTheme.amber.opacity(0.18), in: Capsule())
                    .foregroundStyle(WWTheme.amber)
                }

                Spacer(minLength: 0)
            }

            if let telemetry = store.lastTelemetry {
                TelemetryBadge(telemetry: telemetry, compact: true)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(WWTheme.surface)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(WWTheme.border)
                .frame(height: 1)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: store.lastTelemetry)
        .animation(.easeInOut(duration: 0.2), value: store.isOnline)
    }
}

/// Signature Hybrid AI telemetry pill color-coded by true execution engine and privacy boundary.
struct TelemetryBadge: View {
    let telemetry: InferenceTelemetry
    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: iconName)
                        .font(.system(size: compact ? 10 : 11, weight: .bold))
                    Text(telemetry.pillTitle)
                        .font(.system(size: compact ? 11 : 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .padding(.horizontal, compact ? 9 : 10)
                .padding(.vertical, compact ? 4 : 5)
                .background(tint.opacity(0.13), in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(tint.opacity(0.28), lineWidth: 1)
                )
                .foregroundStyle(tint)

                if !compact {
                    Text(telemetry.routingMode.rawValue)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .lineLimit(1)
                }
            }

            if let reason = telemetry.fallbackReason, !reason.isEmpty {
                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .padding(.top, 1.5)
                    Text(reason)
                        .font(.system(size: 11))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var iconName: String {
        switch telemetry.engine {
        case .appleFoundationModels:
            return telemetry.routingMode == .onlyOnDevice ? "lock.shield.fill" : "cpu.fill"
        case .localVisionAndRules:
            return telemetry.routingMode == .onlyOnDevice ? "lock.shield.fill" : "viewfinder"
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
            return telemetry.routingMode == .onlyOnDevice ? WWTheme.violet : WWTheme.emeraldDeep
        case .localVisionAndRules:
            return telemetry.routingMode == .onlyOnDevice ? WWTheme.violet : WWTheme.cyan
        case .cloudGemini, .serverPromptTemplate:
            return WWTheme.cobalt
        case .queuedOffline:
            return WWTheme.amber
        }
    }
}
