@preconcurrency import AVFoundation
import FirebaseAILogic
import FirebaseCore
import Foundation
import Observation
import OSLog
import UIKit

/// Bidirectional Gemini Live API coordinator for hands-free rooftop and mechanical-room walks.
/// Streams 16 kHz mono PCM mic input + 1 fps 768px camera frames, plays 24 kHz Float32 audio
/// with hardware voice-chat AEC + barge-in support, and routes tool calls to LiveLadderToolRouter.
@MainActor
@Observable
final class LiveLadderSessionService {
    enum ConnectionState: Equatable {
        case idle
        case connecting
        case live
        case error(String)
    }

    var connectionState: ConnectionState = .idle
    var activeModelName: String = RemoteConfigService.defaultLiveModelName
    var activeRoom: String = "Mechanical Room B1"
    var isMuted: Bool = false
    var isCameraPaused: Bool = false
    var isCameraStreaming: Bool = false
    var liveUserTranscript: String = ""
    var liveModelTranscript: String = ""
    var loggedToasts: [String] = []
    var elapsedSeconds: Int = 0

    var formattedClock: String {
        String(format: "%02d:%02d", elapsedSeconds / 60, elapsedSeconds % 60)
    }

    private let logger = Logger(subsystem: "co.wattwalk", category: "live-ladder")
    private let fallbackLiveModelName = "gemini-2.5-flash-native-audio-preview-12-2025"

    private let audioEngine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let playbackFormat = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!

    private var liveSession: LiveSession?
    private var receiveTask: Task<Void, Never>?
    private var micStreamTask: Task<Void, Never>?
    private var videoStreamTask: Task<Void, Never>?
    private var clockTask: Task<Void, Never>?
    private var didInstallMicTap = false
    private var shouldResetUserTranscript = false
    private var shouldResetModelTranscript = false
    private let cameraStreamer = LadderCameraStreamer()

    private(set) var previewSession: AVCaptureSession?

    /// Pure PCM conversion helper: converts Gemini Live 24 kHz little-endian Int16 PCM bytes into
    /// non-interleaved Float32 AVAudioPCMBuffer required by AVAudioPlayerNode.
    nonisolated static func makeFloat32PCMBuffer(from int16Data: Data, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sampleCount = int16Data.count / MemoryLayout<Int16>.size
        guard sampleCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sampleCount)),
              let channelData = buffer.floatChannelData?[0]
        else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(sampleCount)
        int16Data.withUnsafeBytes { rawBuffer in
            let samples = rawBuffer.bindMemory(to: Int16.self)
            for i in 0..<sampleCount {
                let s = Int16(littleEndian: samples[i])
                channelData[i] = Float(s) / 32_768.0
            }
        }
        return buffer
    }

    func startSession(
        buildingID: UUID,
        store: BenchmarkStore,
        initialRoom: String
    ) async {
        stopSession()
        activeRoom = initialRoom
        liveUserTranscript = ""
        liveModelTranscript = ""
        loggedToasts = []
        elapsedSeconds = 0

        guard FirebaseApp.app() != nil else {
            connectionState = .error("Firebase is not configured (missing GoogleService-Info.plist).")
            return
        }
        guard store.isOnline else {
            connectionState = .error("Offline or Wi-Fi-Only hold active. Use on-device Voice Walk ($0).")
            return
        }

        connectionState = .connecting

        let buildingName = store.buildings.first(where: { $0.id == buildingID })?.buildingName ?? "Commercial Building"
        let instructions = Prompts.liveLadderSystemInstructions(
            buildingName: buildingName,
            activeRoom: initialRoom
        )

        let liveConfig = LiveGenerationConfig(
            maxOutputTokens: nil,
            responseModalities: [.audio],
            speech: SpeechConfig(voiceName: "Kore"),
            inputAudioTranscription: AudioTranscriptionConfig(),
            outputAudioTranscription: AudioTranscriptionConfig(),
            contextWindowCompression: ContextWindowCompressionConfig(slidingWindow: SlidingWindow())
        )

        let primary = RemoteConfigService.shared.liveModelName
        let candidates = primary == fallbackLiveModelName ? [primary] : [primary, fallbackLiveModelName]
        let ai = FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)

        var connectedSession: LiveSession?
        var chosenModel = primary
        var lastError: Error?

        for candidate in candidates {
            do {
                let model = ai.liveModel(
                    modelName: candidate,
                    generationConfig: liveConfig,
                    tools: [.functionDeclarations(LiveLadderToolRouter.declarations)],
                    systemInstruction: ModelContent(role: "system", parts: [TextPart(instructions)])
                )
                let session = try await model.connect(sessionResumption: SessionResumptionConfig())
                if Task.isCancelled {
                    await session.close()
                    return
                }
                connectedSession = session
                chosenModel = candidate
                break
            } catch {
                if Task.isCancelled { return }
                lastError = error
                logger.info("Live connect failed on \(candidate, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }

        guard !Task.isCancelled else {
            if let connectedSession {
                await connectedSession.close()
            }
            return
        }

        guard let session = connectedSession else {
            connectionState = .error(lastError?.localizedDescription ?? "Could not connect to Gemini Live API.")
            return
        }

        liveSession = session
        activeModelName = chosenModel
        connectionState = .live

        startClock()
        await startAudioPipeline(session: session)
        await startCameraPipeline(session: session)
        guard !Task.isCancelled else {
            stopSession()
            return
        }
        startReceiveLoop(session: session, buildingID: buildingID, store: store)
    }

    func sendQuickLadderPrompt(_ text: String) async {
        guard let session = liveSession, connectionState == .live else { return }
        liveUserTranscript = text
        await session.sendTextRealtime(text)
    }

    func toggleMute() {
        isMuted.toggle()
    }

    func toggleCamera() {
        isCameraPaused.toggle()
    }

    func stopSession() {
        clockTask?.cancel()
        clockTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        micStreamTask?.cancel()
        micStreamTask = nil
        videoStreamTask?.cancel()
        videoStreamTask = nil

        if didInstallMicTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            didInstallMicTap = false
        }
        if audioEngine.attachedNodes.contains(playerNode) {
            if playerNode.isPlaying {
                playerNode.stop()
            }
            if audioEngine.isRunning {
                audioEngine.stop()
            }
            audioEngine.detach(playerNode)
        } else if audioEngine.isRunning {
            audioEngine.stop()
        }

        cameraStreamer.stop()
        previewSession = nil
        isCameraStreaming = false
        shouldResetUserTranscript = false
        shouldResetModelTranscript = false

        if let session = liveSession {
            liveSession = nil
            Task { await session.close() }
        }

        DispatchQueue.global(qos: .utility).async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        if connectionState != .idle {
            connectionState = .idle
        }
    }

    // MARK: - Audio Pipeline (P0-2 nonisolated tap + P0-3 Float32 24kHz player)

    private func startAudioPipeline(session: LiveSession) async {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try? audioSession.setPreferredSampleRate(16_000)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            logger.info("AVAudioSession configuration warning: \(error.localizedDescription, privacy: .public)")
        }

        if !audioEngine.attachedNodes.contains(playerNode) {
            audioEngine.attach(playerNode)
        }
        audioEngine.connect(playerNode, to: audioEngine.mainMixerNode, format: playbackFormat)

        let micGranted = await AVAudioApplication.requestRecordPermission()
        guard !Task.isCancelled else { return }
        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        var micStream: AsyncStream<Data>?

        if micGranted && inputFormat.sampleRate > 0 && inputFormat.channelCount > 0 {
            inputNode.removeTap(onBus: 0)
            micStream = Self.installMicPCM16kTap(on: inputNode, inputFormat: inputFormat)
            didInstallMicTap = true
        }

        do {
            audioEngine.prepare()
            try audioEngine.start()
            playerNode.play()
        } catch {
            logger.info("AVAudioEngine start failed: \(error.localizedDescription, privacy: .public)")
            stopSession()
            connectionState = .error("Audio engine failed to start: \(error.localizedDescription)")
            return
        }

        if let micStream {
            micStreamTask = Task.detached(priority: .userInitiated) { [weak self] in
                for await pcmChunk in micStream {
                    guard !Task.isCancelled else { break }
                    let muted = await MainActor.run { self?.isMuted ?? true }
                    if !muted {
                        await session.sendAudioRealtime(pcmChunk)
                    }
                }
            }
        }
    }

    // Installed outside @MainActor because AVAudioNodeTapBlock is NS_SWIFT_NONSENDABLE and called on IOThread.
    nonisolated private static func installMicPCM16kTap(
        on inputNode: AVAudioInputNode,
        inputFormat: AVAudioFormat
    ) -> AsyncStream<Data> {
        let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
        let converter = AVAudioConverter(from: inputFormat, to: targetFormat)

        return AsyncStream { continuation in
            continuation.onTermination = { _ in }
            inputNode.installTap(onBus: 0, bufferSize: 1600, format: inputFormat) { buffer, _ in
                guard let converter else { return }
                let ratio = 16_000.0 / max(1.0, inputFormat.sampleRate)
                let frameCapacity = max(320, AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64)
                guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: frameCapacity) else {
                    return
                }

                var error: NSError?
                var didProvideInput = false
                converter.convert(to: outputBuffer, error: &error) { _, outStatus in
                    if didProvideInput {
                        outStatus.pointee = .noDataNow
                        return nil
                    }
                    didProvideInput = true
                    outStatus.pointee = .haveData
                    return buffer
                }

                guard error == nil,
                      outputBuffer.frameLength > 0,
                      let int16Ptr = outputBuffer.int16ChannelData?[0]
                else { return }

                let byteCount = Int(outputBuffer.frameLength) * MemoryLayout<Int16>.size
                let data = Data(bytes: int16Ptr, count: byteCount)
                continuation.yield(data)
            }
        }
    }

    private func scheduleIncomingPCM(_ pcm24kInt16: Data) {
        guard audioEngine.isRunning,
              let buffer = Self.makeFloat32PCMBuffer(from: pcm24kInt16, format: playbackFormat)
        else { return }

        if !playerNode.isPlaying {
            playerNode.play()
        }
        playerNode.scheduleBuffer(buffer)
    }

    // MARK: - 1 fps Camera Pipeline

    private func startCameraPipeline(session: LiveSession) async {
        #if targetEnvironment(simulator)
        isCameraStreaming = false
        return
        #else
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        let granted: Bool
        if status == .authorized {
            granted = true
        } else if status == .notDetermined {
            granted = await AVCaptureDevice.requestAccess(for: .video)
            guard !Task.isCancelled else {
                isCameraStreaming = false
                return
            }
        } else {
            granted = false
        }
        guard granted else {
            isCameraStreaming = false
            return
        }

        let frameStream = cameraStreamer.start { [weak self] sessionBox in
            Task { @MainActor [weak self] in
                guard let self, self.connectionState == .live else { return }
                self.previewSession = sessionBox.session
                self.isCameraStreaming = (sessionBox.session != nil)
            }
        }
        videoStreamTask = Task.detached(priority: .utility) { [weak self] in
            for await jpegData in frameStream {
                guard !Task.isCancelled else { break }
                let paused = await MainActor.run { self?.isCameraPaused ?? true }
                if !paused {
                    await session.sendVideoRealtime(jpegData, mimeType: "image/jpeg")
                }
            }
        }
        #endif
    }

    /// Pure transcript accumulator for incremental Gemini Live STT/TTS deltas within a turn.
    nonisolated static func appendTranscriptChunk(
        existing: String,
        chunk: String,
        shouldReset: Bool
    ) -> String {
        let trimmedChunk = chunk.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedChunk.isEmpty else {
            return shouldReset ? "" : existing
        }
        if shouldReset || existing.isEmpty {
            return trimmedChunk
        }
        let needsSpace = existing.last.map { !$0.isWhitespace } ?? false
        let startsWithPunctuation = trimmedChunk.first.map { ",.!?;:".contains($0) } ?? false
        return needsSpace && !startsWithPunctuation ? "\(existing) \(trimmedChunk)" : "\(existing)\(trimmedChunk)"
    }

    // MARK: - Receive Loop

    private func startReceiveLoop(
        session: LiveSession,
        buildingID: UUID,
        store: BenchmarkStore
    ) {
        receiveTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await message in session.responses {
                    guard !Task.isCancelled else { break }
                    switch message.payload {
                    case let .content(content):
                        if content.wasInterrupted {
                            if self.playerNode.isPlaying {
                                self.playerNode.stop()
                            }
                            if self.audioEngine.isRunning {
                                self.playerNode.play()
                            }
                            self.shouldResetModelTranscript = true
                        }

                        if let inputText = content.inputAudioTranscription?.text, !inputText.isEmpty {
                            self.liveUserTranscript = Self.appendTranscriptChunk(
                                existing: self.liveUserTranscript,
                                chunk: inputText,
                                shouldReset: self.shouldResetUserTranscript
                            )
                            self.shouldResetUserTranscript = false
                        }
                        if let outputText = content.outputAudioTranscription?.text, !outputText.isEmpty {
                            self.liveModelTranscript = Self.appendTranscriptChunk(
                                existing: self.liveModelTranscript,
                                chunk: outputText,
                                shouldReset: self.shouldResetModelTranscript
                            )
                            self.shouldResetModelTranscript = false
                            self.shouldResetUserTranscript = true
                        }

                        if let parts = content.modelTurn?.parts {
                            for part in parts {
                                if let audioPart = part as? InlineDataPart,
                                   audioPart.mimeType.starts(with: "audio/pcm")
                                {
                                    self.scheduleIncomingPCM(audioPart.data)
                                } else if let textPart = part as? TextPart,
                                          !textPart.isThought,
                                          !textPart.text.isEmpty
                                {
                                    self.liveModelTranscript = Self.appendTranscriptChunk(
                                        existing: self.liveModelTranscript,
                                        chunk: textPart.text,
                                        shouldReset: self.shouldResetModelTranscript
                                    )
                                    self.shouldResetModelTranscript = false
                                    self.shouldResetUserTranscript = true
                                }
                            }
                        }

                        if content.isTurnComplete {
                            self.shouldResetUserTranscript = true
                            self.shouldResetModelTranscript = true
                        }

                    case let .toolCall(toolCall):
                        guard let calls = toolCall.functionCalls, !calls.isEmpty else { continue }
                        guard var building = store.buildings.first(where: { $0.id == buildingID }) else {
                            let errorResponses = calls.map { call in
                                FunctionResponsePart(
                                    name: call.name,
                                    response: ["status": .string("building_not_found")],
                                    functionId: call.functionId
                                )
                            }
                            await session.sendFunctionResponses(errorResponses)
                            continue
                        }
                        var responses: [FunctionResponsePart] = []
                        var didChangeBuilding = false

                        for call in calls {
                            let result = LiveLadderToolRouter.execute(
                                call: call,
                                building: &building,
                                defaultRoom: self.activeRoom,
                                walkTimestamp: self.formattedClock,
                                modelName: self.activeModelName
                            )
                            responses.append(result.response)
                            if result.didMutate {
                                didChangeBuilding = true
                            }
                            self.loggedToasts.insert(result.toastLabel, at: 0)
                            if self.loggedToasts.count > 6 {
                                self.loggedToasts = Array(self.loggedToasts.prefix(6))
                            }
                        }

                        if didChangeBuilding {
                            store.updateBuilding(building)
                            WWHaptics.success()
                        }
                        await session.sendFunctionResponses(responses)

                    case .toolCallCancellation, .sessionResumptionUpdate:
                        break

                    case .goingAwayNotice:
                        self.logger.info("Gemini Live server goingAwayNotice received")

                    @unknown default:
                        break
                    }
                }
            } catch {
                if !Task.isCancelled {
                    self.connectionState = .error("Live stream ended: \(error.localizedDescription)")
                }
            }
        }
    }

    private func startClock() {
        clockTask?.cancel()
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                self?.elapsedSeconds += 1
            }
        }
    }
}

// MARK: - 1 fps Throttled Camera Capture (Off-Main Serial Queue)

/// Transfers an already-configured `AVCaptureSession` to `AVCaptureVideoPreviewLayer` on `@MainActor`.
private struct UncheckedCaptureSessionBox: @unchecked Sendable {
    let session: AVCaptureSession?
}

private final class LadderCameraStreamer: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "co.wattwalk.live-camera")
    private let ciContext = CIContext()
    private var captureSession: AVCaptureSession?
    private var continuation: AsyncStream<Data>.Continuation?
    private var lastFrameTimestamp: CFTimeInterval = 0
    private var activeGeneration: Int = 0

    func start(onSessionReady: @escaping @Sendable (UncheckedCaptureSessionBox) -> Void) -> AsyncStream<Data> {
        AsyncStream { cont in
            self.queue.async { [weak self] in
                guard let self else {
                    cont.finish()
                    return
                }
                self.activeGeneration &+= 1
                let gen = self.activeGeneration
                cont.onTermination = { [weak self] _ in
                    self?.stop(generation: gen)
                }

                self.captureSession?.stopRunning()
                self.captureSession = nil
                self.continuation = cont
                self.lastFrameTimestamp = 0

                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                      let input = try? AVCaptureDeviceInput(device: device)
                else {
                    onSessionReady(UncheckedCaptureSessionBox(session: nil))
                    cont.finish()
                    return
                }

                let session = AVCaptureSession()
                session.sessionPreset = .medium
                if session.canAddInput(input) {
                    session.addInput(input)
                }

                let output = AVCaptureVideoDataOutput()
                output.alwaysDiscardsLateVideoFrames = true
                output.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                ]
                output.setSampleBufferDelegate(self, queue: self.queue)
                if session.canAddOutput(output) {
                    session.addOutput(output)
                }

                self.captureSession = session
                session.startRunning()
                onSessionReady(UncheckedCaptureSessionBox(session: session))
            }
        }
    }

    func stop(generation: Int? = nil) {
        queue.async {
            if let generation, generation != self.activeGeneration {
                return
            }
            if generation == nil {
                self.activeGeneration &+= 1
            }
            self.captureSession?.stopRunning()
            self.captureSession = nil
            self.continuation?.finish()
            self.continuation = nil
        }
    }

    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // Check 1 fps throttle BEFORE converting pixel buffer to JPEG.
        let now = CACurrentMediaTime()
        guard now - lastFrameTimestamp >= 1.0 else { return }
        lastFrameTimestamp = now

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let extent = ciImage.extent
        let maxEdge = max(extent.width, extent.height)
        let scale = maxEdge > 768 ? (768.0 / maxEdge) : 1.0
        let scaledImage = scale < 1.0
            ? ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            : ciImage

        guard let cgImage = ciContext.createCGImage(scaledImage, from: scaledImage.extent) else { return }
        let uiImage = UIImage(cgImage: cgImage)
        if let jpeg = uiImage.jpegData(compressionQuality: 0.70) {
            continuation?.yield(jpeg)
        }
    }
}
