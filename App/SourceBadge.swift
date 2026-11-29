import SwiftUI

/// Floating Liquid Glass telemetry ribbon with live radar pulse, 1-tap Vault Offline toggle,
/// Firestore sync status, offline queue pill, and kinetic Hybrid AI inference ticker.
struct InferenceTelemetryBar: View {
    let store: BenchmarkStore
    var showBasementToggle: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if showBasementToggle {
                    Button {
                        WWHaptics.heavy()
                        let nextState = !store.simulateBasementOffline
                        Task { await store.setSimulateBasementOffline(nextState) }
                    } label: {
                        HStack(spacing: 5) {
                            WWPulseDot(color: store.isOnline ? WWTheme.emerald : WWTheme.amber, size: 6)
                            Text(store.isOnline ? "ONLINE" : (store.simulateBasementOffline ? "VAULT OFFLINE" : "OFFLINE"))
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .tracking(0.5)
                            Image(systemName: store.isOnline ? "wifi" : "wifi.slash")
                                .font(.system(size: 10, weight: .bold))
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .glassEffect(.regular.interactive(), in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder((store.isOnline ? WWTheme.emerald : WWTheme.amber).opacity(0.40), lineWidth: 1)
                        )
                        .foregroundStyle(store.isOnline ? WWTheme.emerald : WWTheme.amber)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Toggle Simulated Basement Offline Mode")
                } else {
                    HStack(spacing: 5) {
                        WWPulseDot(color: store.isOnline ? WWTheme.emerald : WWTheme.amber, size: 6)
                        Text(store.isOnline ? "ONLINE" : "OFFLINE")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .glassEffect(.regular, in: Capsule())
                    .foregroundStyle(store.isOnline ? WWTheme.emerald : WWTheme.amber)
                }

                HStack(spacing: 4) {
                    Image(systemName: store.hasPendingFirestoreWrites ? "arrow.triangle.2.circlepath" : "checkmark.icloud.fill")
                        .font(.system(size: 10, weight: .bold))
                        .symbolEffect(.pulse, isActive: store.hasPendingFirestoreWrites)
                    Text(store.hasPendingFirestoreWrites ? "SYNCING" : "SYNCED")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .glassEffect(.regular, in: Capsule())
                .foregroundStyle(store.hasPendingFirestoreWrites ? WWTheme.amber : WWTheme.cobalt)

                if store.totalQueuedItemsCount > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: store.isProcessingQueue ? "arrow.up.circle.fill" : "tray.full.fill")
                            .font(.system(size: 10, weight: .bold))
                            .symbolEffect(.pulse, isActive: true)
                        Text("\(store.totalQueuedItemsCount) QUEUED")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .contentTransition(.numericText())
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(WWTheme.amber.opacity(0.22), in: Capsule())
                    .overlay(Capsule().strokeBorder(WWTheme.amber.opacity(0.45), lineWidth: 1))
                    .foregroundStyle(WWTheme.amber)
                }

                Spacer(minLength: 0)
            }

            if let telemetry = store.lastTelemetry {
                TelemetryBadge(telemetry: telemetry, compact: true)
                    .transition(.asymmetric(
                        insertion: .move(edge: .top).combined(with: .opacity),
                        removal: .opacity
                    ))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: store.lastTelemetry)
        .animation(.easeInOut(duration: 0.25), value: store.isOnline)
    }
}

/// Signature kinetic Hybrid AI telemetry badge color-coded by true hardware/cloud engine.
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
                        .font(.system(size: compact ? 10.5 : 11, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
                .padding(.horizontal, compact ? 10 : 11)
                .padding(.vertical, compact ? 4.5 : 5.5)
                .background(tint.opacity(0.14), in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(tint.opacity(0.35), lineWidth: 1)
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
            return telemetry.routingMode == .onlyOnDevice ? WWTheme.violet : WWTheme.emerald
        case .localVisionAndRules:
            return telemetry.routingMode == .onlyOnDevice ? WWTheme.violet : WWTheme.cobalt
        case .cloudGemini, .serverPromptTemplate:
            return WWTheme.cobalt
        case .queuedOffline:
            return WWTheme.amber
        }
    }
}
