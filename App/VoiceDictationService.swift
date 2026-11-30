import AVFoundation
import Foundation
import Observation
import Speech

/// Continuous hands-free walkthrough voice dictation service using Apple's on-device Speech framework
/// plus deterministic offline parsing into Equipment, Water Fixtures, and RCx Findings.
@MainActor
@Observable
final class VoiceDictationService {
    var isRecording = false
    var elapsedSeconds: Int = 0
    var liveTranscript: String = ""
    var statusMessage: String = "Ready for hands-free basement dictation (on-device)."
    var errorMessage: String?

    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var timerTask: Task<Void, Never>?
    private var isStarting = false

    var formattedWalkClock: String {
        String(format: "%02d:%02d", elapsedSeconds / 60, elapsedSeconds % 60)
    }

    func toggleRecording() async {
        if isRecording {
            stopRecording()
        } else {
            await startRecording()
        }
    }

    func startRecording() async {
        guard !isRecording, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        errorMessage = nil
        elapsedSeconds = 0
        liveTranscript = ""
        let speechStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }
        guard speechStatus == .authorized else {
            errorMessage = "Speech permission denied. Use Sample Dictation or enable Speech Recognition in Settings."
            return
        }

        let micGranted = await AVAudioApplication.requestRecordPermission()
        guard micGranted else {
            errorMessage = "Microphone permission denied. Enable Microphone in Settings."
            return
        }

        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable else {
            errorMessage = "On-device Speech recognizer unavailable on this device. Use Sample Dictation to test."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let inputNode = audioEngine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                errorMessage = "No active microphone input format detected on this device. Use Sample Dictation to test."
                return
            }

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }
            recognitionRequest = request

            inputNode.removeTap(onBus: 0)
            Self.installSpeechTap(on: inputNode, format: format, request: request)

            audioEngine.prepare()
            try audioEngine.start()

            isRecording = true
            statusMessage = recognizer.supportsOnDeviceRecognition
                ? "Listening strictly on-device (offline basement mode)..."
                : "Listening..."

            timerTask?.cancel()
            timerTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { break }
                    self?.elapsedSeconds += 1
                }
            }

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self, self.isRecording else { return }
                    if let result {
                        self.liveTranscript = result.bestTranscription.formattedString
                    }
                    if let error {
                        self.statusMessage = "Paused: \(error.localizedDescription)"
                    }
                }
            }
        } catch {
            errorMessage = "Could not start microphone: \(error.localizedDescription)"
            stopRecording()
        }
    }

    func stopRecording() {
        timerTask?.cancel()
        timerTask = nil
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        if isRecording {
            isRecording = false
            statusMessage = "Recording stopped at \(formattedWalkClock)."
        }
        DispatchQueue.global(qos: .utility).async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    // Install AVAudioNode tap outside @MainActor isolation because AVAudioNodeTapBlock is NS_SWIFT_NONSENDABLE
    // and CoreAudio invokes it on a real-time IOThread.
    nonisolated private static func installSpeechTap(
        on inputNode: AVAudioInputNode,
        format: AVAudioFormat,
        request: SFSpeechAudioBufferRecognitionRequest
    ) {
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] buffer, _ in
            request?.append(buffer)
        }
    }

    /// Parses spoken field narration offline ($0, instant) into structured Equipment, Water Fixtures,
    /// RCx observations, and a timeline VoiceWalkNote without fabricating model or serial numbers.
    static func parseDictationOffline(
        transcript: String,
        roomOrZone: String,
        walkTimestamp: String
    ) -> (note: VoiceWalkNote, equipment: [EquipmentItem], fixtures: [WaterFixtureGroup], rcx: [RCxFinding]) {
        let lower = transcript.lowercased()
        var equipment: [EquipmentItem] = []
        var fixtures: [WaterFixtureGroup] = []
        var rcx: [RCxFinding] = []
        var tags: [String] = []

        let telemetry = InferenceTelemetry(
            taskName: "Voice Walk Dictation Parser",
            routingMode: .preferOnDevice,
            engine: .localVisionAndRules,
            modelName: "Apple Speech + On-Device Rules",
            latencyMs: 14,
            costLabel: "$0",
            fallbackReason: nil,
            upgradedFromLocal: false
        )

        let detectedBrand = detectManufacturer(in: lower)

        if lower.contains("rtu") || lower.contains("rooftop") {
            let tons = firstNumber(near: "ton", in: lower) ?? 15
            equipment.append(
                EquipmentItem(
                    category: .rooftopUnit,
                    tagName: lower.contains("rtu-2") || lower.contains("rtu 2") ? "RTU-2" : "RTU-1",
                    roomOrZone: roomOrZone,
                    manufacturer: detectedBrand ?? "Verify on nameplate",
                    modelNumber: "Pending nameplate photo",
                    serialNumber: "Pending nameplate photo",
                    capacityLabel: "\(Int(tons)) Tons Cooling",
                    fuelType: "Electric / Gas",
                    voltagePhase: lower.contains("460") ? "460V 3-Phase" : (lower.contains("208") ? "208/230V 3-Phase" : "Verify voltage"),
                    ratedKW: tons * 1.15,
                    quantity: 1,
                    hasVFD: lower.contains("vfd") && !lower.contains("no vfd"),
                    qualityFlag: lower.contains("glare") ? "Voltage plate glare detected" : nil,
                    qualitySuggestedValues: lower.contains("glare") ? ["460V 3-Phase", "208/230V 3-Phase"] : [],
                    walkTimestamp: walkTimestamp,
                    confirmed: !lower.contains("glare"),
                    telemetry: telemetry
                )
            )
            tags.append("HVAC: RTU")
        }

        if lower.contains("chiller") {
            let tons = firstNumber(near: "ton", in: lower) ?? 150
            equipment.append(
                EquipmentItem(
                    category: .chiller,
                    tagName: "CH-1",
                    roomOrZone: roomOrZone,
                    manufacturer: detectedBrand ?? "Verify on nameplate",
                    modelNumber: "Pending nameplate photo",
                    serialNumber: "Pending nameplate photo",
                    capacityLabel: "\(Int(tons)) Tons Chiller",
                    fuelType: "Electric",
                    voltagePhase: lower.contains("480") ? "480V 3-Phase" : "Verify voltage",
                    ratedKW: tons * 0.68,
                    quantity: 1,
                    hasVFD: lower.contains("vfd") && !lower.contains("no vfd"),
                    walkTimestamp: walkTimestamp,
                    confirmed: true,
                    telemetry: telemetry
                )
            )
            tags.append("CHILLER")
        }

        if lower.contains("boiler") {
            let mbh = firstNumber(near: "mbh", in: lower) ?? 800
            equipment.append(
                EquipmentItem(
                    category: .boiler,
                    tagName: "B-1",
                    roomOrZone: roomOrZone,
                    manufacturer: detectedBrand ?? "Verify on nameplate",
                    modelNumber: "Pending nameplate photo",
                    serialNumber: "Pending nameplate photo",
                    capacityLabel: "\(Int(mbh)) MBH Boiler",
                    fuelType: "Natural Gas",
                    voltagePhase: "120V/208V",
                    ratedKW: 1.5,
                    quantity: 1,
                    hasVFD: false,
                    walkTimestamp: walkTimestamp,
                    confirmed: true,
                    telemetry: telemetry
                )
            )
            tags.append("BOILER")
        }

        if lower.contains("pump") || lower.contains("motor") {
            let hp = firstNumber(near: "hp", in: lower) ?? 25
            let qty = (lower.contains("two") || lower.contains("2 ") || lower.contains("dual")) ? 2 : 1
            equipment.append(
                EquipmentItem(
                    category: .fanPumpMotor,
                    tagName: qty > 1 ? "CHWP-1 / CHWP-2" : "P-1 Pump Motor",
                    roomOrZone: roomOrZone,
                    manufacturer: detectedBrand ?? "Verify on nameplate",
                    modelNumber: "Pending nameplate photo",
                    serialNumber: "Pending nameplate photo",
                    capacityLabel: "\(qty)x \(Int(hp)) HP (\(lower.contains("no vfd") ? "Constant Speed" : (lower.contains("vfd") ? "VFD" : "Check VFD")))",
                    fuelType: "Electric",
                    voltagePhase: "460V 3-Phase",
                    ratedKW: hp * 0.746 / 0.91,
                    quantity: qty,
                    hasVFD: lower.contains("vfd") && !lower.contains("no vfd"),
                    walkTimestamp: walkTimestamp,
                    confirmed: true,
                    telemetry: telemetry
                )
            )
            tags.append("PUMP / MOTOR")
        }

        if lower.contains("troffer") || lower.contains("fluorescent") || lower.contains("led") || lower.contains("lighting") {
            let count = Int(firstNumber(near: "troffer", in: lower) ?? firstNumber(near: "fixture", in: lower) ?? 48)
            let isLED = lower.contains("led")
            equipment.append(
                EquipmentItem(
                    category: .lightingFixture,
                    tagName: isLED ? "LED Panel Fixtures" : "2x4 Linear Troffers",
                    roomOrZone: roomOrZone,
                    manufacturer: detectedBrand ?? "Field Survey",
                    modelNumber: isLED ? "LED Panel (Dictated)" : "T8 Fluorescent (Dictated)",
                    serialNumber: "COUNTED-BY-VOICE",
                    capacityLabel: "\(count)x \(isLED ? "32W LED" : "88W T8")",
                    fuelType: "Electric",
                    voltagePhase: "277V",
                    ratedKW: isLED ? 0.032 : 0.088,
                    quantity: count,
                    hasVFD: false,
                    walkTimestamp: walkTimestamp,
                    confirmed: true,
                    telemetry: telemetry
                )
            )
            tags.append("LIGHTING x\(count)")
        }

        if lower.contains("toilet") {
            let qty = Int(firstNumber(before: "toilet", in: lower) ?? 6)
            let gpf = firstNumber(near: "gpf", in: lower) ?? 1.6
            fixtures.append(
                WaterFixtureGroup(
                    kind: .toilet,
                    roomOrZone: roomOrZone,
                    quantity: qty,
                    flowRateValue: gpf,
                    flowRateUnit: "gpf",
                    leakObserved: lower.contains("leak"),
                    walkTimestamp: walkTimestamp,
                    sourceNote: "Dictated at \(walkTimestamp)"
                )
            )
            tags.append("WATER: \(qty)x Toilets")
        }
        if lower.contains("urinal") {
            let qty = Int(firstNumber(before: "urinal", in: lower) ?? 4)
            fixtures.append(
                WaterFixtureGroup(
                    kind: .urinal,
                    roomOrZone: roomOrZone,
                    quantity: qty,
                    flowRateValue: 1.0,
                    flowRateUnit: "gpf",
                    leakObserved: false,
                    walkTimestamp: walkTimestamp,
                    sourceNote: "Dictated at \(walkTimestamp)"
                )
            )
            tags.append("WATER: \(qty)x Urinals")
        }

        if lower.contains("damper") || lower.contains("belt") || lower.contains("24/7") || lower.contains("override") || lower.contains("leak") || lower.contains("hand mode") {
            var rcxParts: [String] = []
            if lower.contains("damper") { rcxParts.append("Economizer damper stuck open") }
            if lower.contains("belt") { rcxParts.append("Drive belt worn / slipping") }
            if lower.contains("24/7") || lower.contains("override") || lower.contains("hand mode") {
                rcxParts.append("Schedule overridden in Hand / 24-7 operation")
            }
            if lower.contains("leak") { rcxParts.append("Active water/valve leak observed") }
            rcx.append(
                RCxFinding(
                    roomOrZone: roomOrZone,
                    title: rcxParts.joined(separator: " + "),
                    observation: transcript,
                    categoryTag: "ASHRAE 0.2 RCx",
                    walkTimestamp: walkTimestamp,
                    linkedEquipmentTag: equipment.first?.tagName
                )
            )
            tags.append("RCx FINDING")
        }

        let summary = tags.isEmpty
            ? "Field note logged to \(roomOrZone) at \(walkTimestamp)."
            : "Extracted \(tags.joined(separator: ", ")) at \(walkTimestamp)."

        let note = VoiceWalkNote(
            walkTimestamp: walkTimestamp,
            roomOrZone: roomOrZone,
            transcript: transcript,
            extractedSummary: summary,
            linkedTags: tags
        )
        return (note, equipment, fixtures, rcx)
    }

    private static func detectManufacturer(in lower: String) -> String? {
        let brands: [(String, String)] = [
            ("trane", "Trane"),
            ("carrier", "Carrier"),
            ("york", "York"),
            ("daikin", "Daikin"),
            ("lennox", "Lennox"),
            ("mcquay", "McQuay"),
            ("bell & gossett", "Bell & Gossett"),
            ("bell and gossett", "Bell & Gossett"),
            ("grundfos", "Grundfos"),
            ("lithonia", "Lithonia"),
            ("lochinvar", "Lochinvar"),
            ("a.o. smith", "A.O. Smith"),
        ]
        for (needle, display) in brands where lower.contains(needle) {
            return display
        }
        return nil
    }

    private static func firstNumber(near keyword: String, in text: String) -> Double? {
        let pattern = #"(\d+(?:\.\d+)?)\s*-?\s*"# + NSRegularExpression.escapedPattern(for: keyword)
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return Double(ns.substring(with: match.range(at: 1)))
    }

    private static func firstNumber(before keyword: String, in text: String) -> Double? {
        if let n = firstNumber(near: keyword, in: text) { return n }
        let words: [(String, Double)] = [("two", 2), ("three", 3), ("four", 4), ("five", 5), ("six", 6), ("eight", 8), ("ten", 10), ("twelve", 12)]
        for (word, val) in words where text.contains("\(word) \(keyword)") {
            return val
        }
        return nil
    }
}
