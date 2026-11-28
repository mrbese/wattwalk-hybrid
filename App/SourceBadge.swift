import SwiftUI

/// Displays which model answered (on device or in the cloud), queue state, and any fallback reason.
struct SourceBadge: View {
    let inference: InferenceRecord
    let state: CaptureState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Label(title, systemImage: iconName)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(tint.opacity(0.14), in: Capsule())
                    .foregroundStyle(tint)

                if state == .upgrading {
                    ProgressView()
                        .controlSize(.mini)
                }
            }

            if let reason = inference.fallbackReason, !reason.isEmpty {
                Text("Fallback: \(reason)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var title: String {
        switch state {
        case .queued:
            return "On device (queued for cloud)"
        case .upgrading:
            return "Upgrading in cloud..."
        case .done:
            switch inference.source {
            case .onDevice:
                return "Answered on device"
            case .cloud:
                return inference.upgradedFromOnDevice ? "Upgraded in cloud" : "Answered in cloud"
            }
        }
    }

    private var iconName: String {
        switch state {
        case .queued:
            return "iphone.and.arrow.forward"
        case .upgrading:
            return "arrow.triangle.2.circlepath"
        case .done:
            switch inference.source {
            case .onDevice:
                return "iphone"
            case .cloud:
                return "cloud"
            }
        }
    }

    private var tint: Color {
        switch state {
        case .queued:
            return .orange
        case .upgrading:
            return .blue
        case .done:
            switch inference.source {
            case .onDevice:
                return .green
            case .cloud:
                return .blue
            }
        }
    }
}
