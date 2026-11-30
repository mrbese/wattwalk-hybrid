import AVFoundation
import SwiftUI

/// Full-screen dark optical HUD for Gemini Live API hands-free ladder & rooftop walks.
struct LiveLadderSheet: View {
    let buildingID: UUID
    let store: BenchmarkStore
    let initialRoom: String
    let rooms: [String]

    @Environment(\.dismiss) private var dismiss
    @State private var service = LiveLadderSessionService()

    var body: some View {
        ZStack {
            Color(red: 0.051, green: 0.051, blue: 0.047)
                .ignoresSafeArea()

            if let session = service.previewSession, !service.isCameraPaused {
                LiveCameraPreview(session: session)
                    .ignoresSafeArea()
                    .overlay(
                        LinearGradient(
                            colors: [.black.opacity(0.62), .clear, .black.opacity(0.78)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea()
                    )
            } else {
                // Architectural optical grid HUD when camera is paused or running on Simulator
                opticalGridBackdrop
            }

            VStack(spacing: 12) {
                topHUDBar

                roomSelectorStrip

                Spacer(minLength: 8)

                if !service.loggedToasts.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(service.loggedToasts.prefix(4), id: \.self) { toast in
                            HStack(spacing: 7) {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(WWTheme.patina)
                                Text(toast)
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.white)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(WWTheme.patina.opacity(0.45), lineWidth: 0.9)
                            )
                        }
                    }
                }

                quickPromptStrip

                bottomTranscriptAndControls
            }
            .padding(16)
        }
        .task {
            await service.startSession(
                buildingID: buildingID,
                store: store,
                initialRoom: initialRoom
            )
        }
        .onChange(of: service.connectionState) { _, newState in
            if newState == .live {
                store.lastTelemetry = InferenceTelemetry(
                    taskName: "Gemini Live Ladder",
                    routingMode: .onlyInCloud,
                    engine: .cloudGemini,
                    modelName: service.activeModelName,
                    latencyMs: 0,
                    costLabel: "Cloud",
                    fallbackReason: "Bidirectional Live audio + 1 fps camera session.",
                    upgradedFromLocal: false
                )
            }
        }
        .onDisappear {
            if service.connectionState == .live || service.elapsedSeconds > 0 {
                store.lastTelemetry = InferenceTelemetry(
                    taskName: "Gemini Live Ladder",
                    routingMode: .onlyInCloud,
                    engine: .cloudGemini,
                    modelName: service.activeModelName,
                    latencyMs: max(1, service.elapsedSeconds * 1_000),
                    costLabel: "Cloud",
                    fallbackReason: "Completed Live audio + 1 fps camera walk (\(service.loggedToasts.count) tool log\(service.loggedToasts.count == 1 ? "" : "s")).",
                    upgradedFromLocal: false
                )
            }
            service.stopSession()
        }
        .environment(\.colorScheme, .dark)
    }

    private var topHUDBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                WWPulseDot(
                    color: statusColor,
                    size: 7,
                    active: service.connectionState == .live
                )
                Text(statusLabel)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .frame(minHeight: 34)
            .glassEffect(.clear, in: Capsule())

            Text(service.formattedClock)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(WWTheme.copperInk)
                .padding(.horizontal, 10)
                .frame(minHeight: 34)
                .glassEffect(.clear, in: Capsule())

            Spacer(minLength: 4)

            Button {
                WWHaptics.medium()
                service.stopSession()
                dismiss()
            } label: {
                Text("End & Save")
                    .font(.system(size: 12.5, weight: .bold))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 34)
                    .background(WWTheme.crimson, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
    }

    private var roomSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(rooms, id: \.self) { room in
                    Button {
                        WWHaptics.selection()
                        service.activeRoom = room
                    } label: {
                        Text(room)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .frame(minHeight: 30)
                            .background(
                                service.activeRoom == room ? WWTheme.copperInk : Color.white.opacity(0.12),
                                in: Capsule()
                            )
                            .foregroundStyle(service.activeRoom == room ? WWTheme.voltInk : .white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var quickPromptStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                quickChip("Log rooftop RTU-3 & damper fault") {
                    await service.sendQuickLadderPrompt(
                        "In \(service.activeRoom), log Carrier RTU-3, 20 tons packaged, no VFD, and flag a stuck economizer damper."
                    )
                }
                quickChip("What site checks are missing?") {
                    await service.sendQuickLadderPrompt(
                        "Check remaining site checks before I climb down from the ladder."
                    )
                }
            }
        }
    }

    private func quickChip(_ title: String, action: @escaping () async -> Void) -> some View {
        Button {
            WWHaptics.light()
            Task { await action() }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "bolt.horizontal.circle.fill")
                    .font(.system(size: 11))
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(.black.opacity(0.65), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.9))
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .disabled(service.connectionState != .live)
    }

    private var bottomTranscriptAndControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                if case let .error(msg) = service.connectionState {
                    Text(msg)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WWTheme.crimsonLuminous)
                }

                if !service.liveUserTranscript.isEmpty {
                    Text("YOU: \(service.liveUserTranscript)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(2)
                }

                Text(
                    service.liveModelTranscript.isEmpty
                        ? (service.connectionState == .live
                            ? "Listening hands-free. Describe equipment, water fixtures, or RCx defects."
                            : "Connecting bidirectional WebSocket to \(service.activeModelName)...")
                        : "GEMINI LIVE: \(service.liveModelTranscript)"
                )
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.9)
            )

            HStack(spacing: 10) {
                Button {
                    WWHaptics.light()
                    service.toggleMute()
                } label: {
                    Label(service.isMuted ? "Unmute Mic" : "Mute Mic", systemImage: service.isMuted ? "mic.slash.fill" : "mic.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(service.isMuted ? WWTheme.amber.opacity(0.25) : Color.white.opacity(0.14), in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    WWHaptics.light()
                    service.toggleCamera()
                } label: {
                    Label(service.isCameraPaused ? "Resume 1fps Cam" : "Pause 1fps Cam", systemImage: service.isCameraPaused ? "video.slash.fill" : "video.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(Color.white.opacity(0.14), in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var opticalGridBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.11, blue: 0.10),
                    Color(red: 0.05, green: 0.05, blue: 0.05),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 8) {
                Image(systemName: "waveform.and.magnifyingglass")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(WWTheme.patina.opacity(0.7))
                Text(service.isCameraStreaming ? "Camera Paused" : "Hands-Free Live Audio + Tool Calling")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private var statusLabel: String {
        switch service.connectionState {
        case .idle: return "IDLE"
        case .connecting: return "CONNECTING"
        case .live: return "LIVE · \(service.activeModelName.uppercased())"
        case .error: return "DISCONNECTED"
        }
    }

    private var statusColor: Color {
        switch service.connectionState {
        case .live: return WWTheme.patina
        case .connecting: return WWTheme.amber
        case .error: return WWTheme.crimson
        case .idle: return WWTheme.silver
        }
    }
}

private struct LiveCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        if uiView.previewLayer.session !== session {
            uiView.previewLayer.session = session
        }
    }
}
