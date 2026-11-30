import FirebaseCore
import SwiftUI

/// Floating iOS 27 Liquid Glass telemetry ribbon wrapped in GlassEffectContainer.
/// Enforces single-truth network/sync status (never shows VAULT OFFLINE next to SYNCED).
struct InferenceTelemetryBar: View {
    let store: BenchmarkStore
    var showBasementToggle: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var syncStatus: (label: String, icon: String, tint: Color, pulsing: Bool) {
        if store.isBlockedByWiFiOnly {
            return ("WI-FI ONLY", "wifi.exclamationmark", WWTheme.amber, false)
        }
        if !store.isOnline {
            return ("LOCAL CACHE", "internaldrive.fill", WWTheme.amber, false)
        }
        if FirebaseApp.app() == nil {
            return ("LOCAL ONLY", "iphone", WWTheme.inkSecondary, false)
        }
        if store.hasPendingFirestoreWrites {
            return ("SYNCING", "arrow.triangle.2.circlepath", WWTheme.copperInk, true)
        }
        return ("SYNCED", "checkmark.icloud.fill", WWTheme.silver, false)
    }

    private var onlinePillLabel: String {
        if store.isOnline {
            return store.wifiOnlyCloudMode ? "WI-FI" : "ONLINE"
        }
        if store.simulateBasementOffline {
            return "VAULT OFFLINE"
        }
        if store.isBlockedByWiFiOnly {
            return "CELLULAR HOLD"
        }
        return "OFFLINE"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if showBasementToggle {
                        Button {
                            WWHaptics.selection()
                            let nextState = !store.simulateBasementOffline
                            Task { await store.setSimulateBasementOffline(nextState) }
                        } label: {
                            HStack(spacing: 6) {
                                WWPulseDot(
                                    color: store.isOnline ? WWTheme.patina : WWTheme.brassInk,
                                    size: 6,
                                    active: store.isOnline
                                )
                                Text(onlinePillLabel)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .tracking(0.4)
                                Image(systemName: store.isOnline ? "wifi" : (store.isBlockedByWiFiOnly ? "antenna.radiowaves.left.and.right" : "wifi.slash"))
                                    .font(.system(size: 11, weight: .semibold))
                                    .contentTransition(.symbolEffect(.replace))
                            }
                            .padding(.horizontal, 11)
                            .frame(minHeight: 32)
                            .background {
                                if !store.isOnline {
                                    Capsule().fill(WWTheme.brassFill)
                                }
                            }
                            .glassEffect(
                                store.isOnline ? .regular.interactive() : .identity,
                                in: Capsule()
                            )
                            .foregroundStyle(store.isOnline ? WWTheme.patina : WWTheme.brassInk)
                            .contentShape(Rectangle())
                        }
                        .frame(minHeight: 44)
                        .buttonStyle(.plain)
                        .accessibilityLabel(store.isOnline ? "Online. Tap to simulate basement offline vault." : "Basement offline vault active. Tap to go online.")
                    } else {
                        HStack(spacing: 6) {
                            WWPulseDot(color: store.isOnline ? WWTheme.patina : WWTheme.brassInk, size: 6, active: store.isOnline)
                            Text(onlinePillLabel)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 32)
                        .background {
                            if !store.isOnline {
                                Capsule().fill(WWTheme.brassFill)
                            }
                        }
                        .glassEffect(store.isOnline ? .regular : .identity, in: Capsule())
                        .foregroundStyle(store.isOnline ? WWTheme.patina : WWTheme.brassInk)
                    }

                    // Single-truth sync status pill
                    let sync = syncStatus
                    HStack(spacing: 5) {
                        if sync.pulsing && !reduceMotion {
                            Image(systemName: sync.icon)
                                .font(.system(size: 11, weight: .semibold))
                                .symbolEffect(.pulse)
                        } else {
                            Image(systemName: sync.icon)
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(sync.label)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 32)
                    .glassEffect(.regular, in: Capsule())
                    .foregroundStyle(sync.tint)

                    if store.totalQueuedItemsCount > 0 {
                        HStack(spacing: 5) {
                            Image(systemName: store.isProcessingQueue ? "arrow.up.circle.fill" : "tray.full.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text("\(store.totalQueuedItemsCount) QUEUED")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .contentTransition(.numericText())
                        }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 32)
                        .background(WWTheme.brassFill, in: Capsule())
                        .foregroundStyle(WWTheme.brassInk)
                    }

                    Spacer(minLength: 0)
                }
            }

            if let telemetry = store.lastTelemetry {
                TelemetryBadge(telemetry: telemetry, compact: true)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.12), value: store.lastTelemetry)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: store.isOnline)
    }
}

/// Honest Hybrid AI provenance badge pairing color + SF Symbol + concise model/latency label.
struct TelemetryBadge: View {
    let telemetry: InferenceTelemetry
    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    badgePill
                    routingLabel
                }
                VStack(alignment: .leading, spacing: 4) {
                    badgePill
                    routingLabel
                }
            }

            if let reason = telemetry.fallbackReason, !reason.isEmpty {
                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .padding(.top, 1.5)
                    Text(reason)
                        .font(.system(size: 12))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var badgePill: some View {
        HStack(spacing: 5) {
            Image(systemName: iconName)
                .font(.system(size: 11, weight: .semibold))
            Text(telemetry.pillTitle)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(tint.opacity(0.28), lineWidth: 0.8)
        )
        .foregroundStyle(tint)
    }

    @ViewBuilder
    private var routingLabel: some View {
        if !compact {
            Text(telemetry.routingMode.rawValue)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(WWTheme.inkTertiary)
                .lineLimit(1)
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
            return telemetry.routingMode == .onlyOnDevice ? WWTheme.enclave : WWTheme.patina
        case .localVisionAndRules:
            return telemetry.routingMode == .onlyOnDevice ? WWTheme.enclave : WWTheme.patina
        case .cloudGemini, .serverPromptTemplate:
            return WWTheme.silver
        case .queuedOffline:
            return WWTheme.amber
        }
    }
}
