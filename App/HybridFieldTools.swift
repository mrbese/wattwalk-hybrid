import FirebaseAILogic
import FirebaseCore
import Foundation
import FoundationModels
import OSLog
import Synchronization

/// Thread-safe recorder for FoundationModels.Tool invocations across concurrent @concurrent tool calls.
nonisolated final class ToolCallRecorder: Sendable {
    private let mutex = Mutex<[String]>([])

    func record(_ name: String) {
        mutex.withLock { list in
            if !list.contains(name) {
                list.append(name)
            }
        }
    }

    var invokedNames: [String] {
        mutex.withLock { $0 }
    }
}

/// Strictly non-PII Sendable snapshot passed into shared Apple FM & Gemini LanguageModelSession tools.
nonisolated struct FieldAuditToolContext: Sendable {
    let buildingName: String
    let normalizedBuildingID: String
    let reportingYear: Int
    let cbcGrossSqFt: Int
    let espmGrossSqFt: Int
    let coveredChecklistCount: Int
    let totalChecklistCount: Int
    let missingChecklistItems: [String]
    let openGlareFlags: [String]
    let queuedItemsCount: Int
    let dqcBlockers: [String]
    let dqcWarnings: [String]
    let ladbsFeePaid: Bool
    let phaseIIDueDateLabel: String
    let siteEUI: Double
    let reconciliationPercent: Double
    let hasBilledData: Bool
    let annualElectricKWh: Double
    let annualGasTherms: Double
    let annualWaterHCF: Double
    let topMeasureSummaries: [String]
    let privacyReceiptsCount: Int

    @MainActor
    init(building: EBEWEBuilding, queuedCount: Int) {
        self.buildingName = building.buildingName
        self.normalizedBuildingID = building.normalizedBuildingID
        self.reportingYear = building.reportingYear
        self.cbcGrossSqFt = building.cbcGrossSqFt
        self.espmGrossSqFt = building.espmGrossSqFt

        let checklist = BeforeYouLeaveEvaluator.evaluate(building: building)
        self.coveredChecklistCount = checklist.filter(\.isCovered).count
        self.totalChecklistCount = checklist.count
        self.missingChecklistItems = checklist.filter { !$0.isCovered }.map { "[\($0.track)] \($0.title)" }

        self.openGlareFlags = building.equipmentInventory
            .filter { $0.qualityFlag != nil && !$0.confirmed }
            .map { "\($0.tagName): \($0.qualityFlag ?? "verify plate")" }
        self.queuedItemsCount = queuedCount

        let issues = EBEWERulesEngine.validateBuilding(building)
        self.dqcBlockers = issues.filter { $0.severity.isBlockerLike }.map { "\($0.ruleID): \($0.title)" }
        self.dqcWarnings = issues.filter { $0.severity == .warning }.map { "\($0.ruleID): \($0.title)" }
        self.ladbsFeePaid = building.checklist.ladbsRegistrationFeePaid
        self.phaseIIDueDateLabel = PhaseIIDueDateLookup.lookup(normalizedBuildingID: building.normalizedBuildingID)?.dueDateLabel ?? "Dec 1, 2026"

        let baseline = ASHRAE211Engine.computeBaseline(for: building)
        self.siteEUI = baseline.siteEUI
        self.reconciliationPercent = baseline.reconciliationPercent
        self.hasBilledData = baseline.hasBilledData
        self.annualElectricKWh = baseline.annualElectricKWh
        self.annualGasTherms = baseline.annualGasTherms
        self.annualWaterHCF = baseline.annualWaterHCF

        let measures = building.ashraeMeasures.isEmpty
            ? ASHRAE211Engine.generateDeterministicMeasures(for: building, baseline: baseline)
            : building.ashraeMeasures
        self.topMeasureSummaries = measures.prefix(3).map {
            "\($0.code) \($0.title): $\(Int($0.annualCostSavingsUSD.rounded()))/yr savings, \(String(format: "%.1f", $0.simplePaybackYears)) yr payback"
        }
        self.privacyReceiptsCount = building.privacyReceipts.count
    }
}

// MARK: - Shared FoundationModels.Tool Implementations (Run Identically On-Device & in Cloud)

@available(iOS 27.0, *)
nonisolated struct CheckSiteReadinessTool: FoundationModels.Tool {
    let name = "check_site_readiness"
    let description = "Checks the 12-point Before-You-Leave field audit gate, glare flags, and offline queue."

    let context: FieldAuditToolContext
    let recorder: ToolCallRecorder

    @Generable(description: "No arguments required.")
    struct Arguments {}

    func call(arguments: Arguments) async throws -> String {
        recorder.record(name)
        let missing = context.missingChecklistItems.isEmpty
            ? "None (all 12 field checks covered)"
            : context.missingChecklistItems.prefix(6).joined(separator: "; ")
        let glare = context.openGlareFlags.isEmpty
            ? "0 open glare flags"
            : context.openGlareFlags.joined(separator: "; ")
        return """
        Site readiness for \(context.buildingName): \(context.coveredChecklistCount)/\(context.totalChecklistCount) checks covered. \
        Missing: \(missing). \
        Open glare flags: \(glare). \
        Queued offline items awaiting Wi-Fi cloud upgrade: \(context.queuedItemsCount). \
        Tenant PII docs locked strictly on device: \(context.privacyReceiptsCount) (0B sent to cloud).
        """
    }
}

@available(iOS 27.0, *)
nonisolated struct CheckDQCAndDeadlinesTool: FoundationModels.Tool {
    let name = "check_dqc_and_deadlines"
    let description = "Checks LA EBEWE Phase I DQC blockers, June 1 $64.66 vs $707 penalty, and Phase II due date."

    let context: FieldAuditToolContext
    let recorder: ToolCallRecorder

    @Generable(description: "No arguments required.")
    struct Arguments {}

    func call(arguments: Arguments) async throws -> String {
        recorder.record(name)
        let blockers = context.dqcBlockers.isEmpty
            ? "0 hard blockers"
            : context.dqcBlockers.prefix(5).joined(separator: "; ")
        let warnings = context.dqcWarnings.isEmpty
            ? "0 warnings"
            : context.dqcWarnings.prefix(3).joined(separator: "; ")
        let feeStatus = context.ladbsFeePaid
            ? "$64.66 LADBS fee marked paid"
            : "$64.66 LADBS fee unpaid (late penalty jumps $202 to $707 after 30 days past June 1)"
        return """
        Building ID \(context.normalizedBuildingID) (RY \(context.reportingYear)): \(blockers). \
        Warnings: \(warnings). \
        Registration fee: \(feeStatus). \
        Phase II ASHRAE Level II A/RCx due date (LAMC Table 91.9708.2): \(context.phaseIIDueDateLabel).
        """
    }
}

@available(iOS 27.0, *)
nonisolated struct CheckEnergyBaselineTool: FoundationModels.Tool {
    let name = "check_energy_baseline"
    let description = "Returns annualized Site EUI, ASHRAE 211 end-use reconciliation %, and top savings measures."

    let context: FieldAuditToolContext
    let recorder: ToolCallRecorder

    @Generable(description: "No arguments required.")
    struct Arguments {}

    func call(arguments: Arguments) async throws -> String {
        recorder.record(name)
        let topMeasures = context.topMeasureSummaries.isEmpty
            ? "No measures computed yet"
            : context.topMeasureSummaries.joined(separator: "; ")
        let billNote = context.hasBilledData
            ? "Annualized from utility bills: \(Int(context.annualElectricKWh.rounded())) kWh, \(Int(context.annualGasTherms.rounded())) therms, \(Int(context.annualWaterHCF.rounded())) HCF potable water"
            : "Screening baseline (no utility PDF imported yet)"
        return """
        \(context.buildingName) (CBC \(context.cbcGrossSqFt) ft2, ESPM \(context.espmGrossSqFt) ft2): \
        Site EUI \(String(format: "%.1f", context.siteEUI)) kBtu/ft2, \
        ASHRAE 211 reconciliation \(String(format: "%.1f", context.reconciliationPercent))%. \
        \(billNote). \
        Top measures: \(topMeasures).
        """
    }
}

// MARK: - Hybrid Streaming Copilot Router

@MainActor
enum HybridFieldCopilot {
    private static let logger = Logger(subsystem: "co.wattwalk", category: "hybrid-tools")

    struct CopilotReply: Sendable {
        let text: String
        let invokedTools: [String]
        let tokenCount: Int?
        let telemetry: InferenceTelemetry
    }

    static func streamAnswer(
        question: String,
        building: EBEWEBuilding,
        queuedCount: Int,
        routingMode: EBEWERoutingMode,
        isOnline: Bool,
        onPartial: @MainActor (String, [String]) -> Void
    ) async -> CopilotReply {
        let clock = ContinuousClock()
        let start = clock.now
        let context = FieldAuditToolContext(building: building, queuedCount: queuedCount)

        if #available(iOS 27.0, *) {
            let instructions = Prompts.fieldCopilotInstructions()
            let makeTools: (ToolCallRecorder) -> [any FoundationModels.Tool] = { rec in
                [
                    CheckSiteReadinessTool(context: context, recorder: rec),
                    CheckDQCAndDeadlinesTool(context: context, recorder: rec),
                    CheckEnergyBaselineTool(context: context, recorder: rec),
                ]
            }

            // 1. On-Device Apple FM with FoundationModels.Tool ($0, handles .preferOnDevice, .onlyOnDevice, and offline .preferInCloud)
            let tryOnDeviceFirst = (routingMode == .preferOnDevice || routingMode == .onlyOnDevice)
                || (routingMode == .preferInCloud && !isOnline)
            if tryOnDeviceFirst, HybridAI.onDeviceUnavailableReason == nil {
                let onDeviceRecorder = ToolCallRecorder()
                do {
                    let session = LanguageModelSession(
                        model: SystemLanguageModel.default,
                        tools: makeTools(onDeviceRecorder),
                        instructions: instructions
                    )
                    var latest = ""
                    var totalTokens = 0
                    let stream = session.streamResponse(to: question)
                    for try await snapshot in stream {
                        // FoundationModels snapshots are cumulative; assign, never append.
                        latest = snapshot.content
                        totalTokens = snapshot.usage.input.totalTokenCount + snapshot.usage.output.totalTokenCount
                        onPartial(latest, onDeviceRecorder.invokedNames)
                    }
                    let finalText = latest.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !finalText.isEmpty {
                        return CopilotReply(
                            text: finalText,
                            invokedTools: onDeviceRecorder.invokedNames,
                            tokenCount: totalTokens > 0 ? totalTokens : nil,
                            telemetry: InferenceTelemetry(
                                taskName: "Hybrid Tool Copilot",
                                routingMode: routingMode,
                                engine: .appleFoundationModels,
                                modelName: "SystemLanguageModel + Tools",
                                latencyMs: elapsedMs(since: start, clock: clock),
                                costLabel: "$0",
                                fallbackReason: nil,
                                upgradedFromLocal: false
                            )
                        )
                    }
                } catch {
                    logger.info("On-device tool streaming failed: \(String(describing: error), privacy: .public)")
                }
            }

            // 2. Cloud Gemini via Firebase AI Logic LanguageModelSession using the EXACT same FoundationModels.Tool array
            if routingMode != .onlyOnDevice, isOnline, FirebaseApp.app() != nil {
                let primary = HybridAI.cloudModelName
                let fallback = HybridAI.fallbackCloudModelName
                let candidates = primary == fallback ? [primary] : [primary, fallback]
                let fallbackReason = routingMode == .preferInCloud
                    ? "User selected cloud tool reasoning"
                    : (HybridAI.onDeviceUnavailableReason ?? "on-device tool session fallback")

                for candidateModel in candidates {
                    let cloudRecorder = ToolCallRecorder()
                    do {
                        let model = HybridAI.firebaseAI.geminiLanguageModel(name: candidateModel)
                        let session = LanguageModelSession(
                            model: model,
                            tools: makeTools(cloudRecorder),
                            instructions: instructions
                        )
                        var latest = ""
                        var totalTokens = 0
                        let stream = session.streamResponse(to: question)
                        for try await snapshot in stream {
                            latest = snapshot.content
                            totalTokens = snapshot.usage.input.totalTokenCount + snapshot.usage.output.totalTokenCount
                            onPartial(latest, cloudRecorder.invokedNames)
                        }
                        let finalText = latest.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !finalText.isEmpty {
                            return CopilotReply(
                                text: finalText,
                                invokedTools: cloudRecorder.invokedNames,
                                tokenCount: totalTokens > 0 ? totalTokens : nil,
                                telemetry: InferenceTelemetry(
                                    taskName: "Hybrid Tool Copilot",
                                    routingMode: routingMode,
                                    engine: .cloudGemini,
                                    modelName: "\(candidateModel) + Tools",
                                    latencyMs: elapsedMs(since: start, clock: clock),
                                    costLabel: "~$0.001",
                                    fallbackReason: fallbackReason,
                                    upgradedFromLocal: false
                                )
                            )
                        }
                    } catch {
                        logger.info("Cloud tool streaming failed on \(candidateModel, privacy: .public): \(String(describing: error), privacy: .public)")
                    }
                }
            }

            // 3. Deterministic local tool fallback when offline or unconfigured on Simulator
            let localRecorder = ToolCallRecorder()
            let readiness = (try? await CheckSiteReadinessTool(context: context, recorder: localRecorder).call(arguments: .init())) ?? ""
            let dqc = (try? await CheckDQCAndDeadlinesTool(context: context, recorder: localRecorder).call(arguments: .init())) ?? ""
            let energy = (try? await CheckEnergyBaselineTool(context: context, recorder: localRecorder).call(arguments: .init())) ?? ""
            let combined = [readiness, dqc, energy].filter { !$0.isEmpty }.joined(separator: "\n\n")
            onPartial(combined, localRecorder.invokedNames)
            return CopilotReply(
                text: combined,
                invokedTools: localRecorder.invokedNames,
                tokenCount: nil,
                telemetry: InferenceTelemetry(
                    taskName: "Hybrid Tool Copilot",
                    routingMode: routingMode,
                    engine: .localVisionAndRules,
                    modelName: "Deterministic Local Tools",
                    latencyMs: elapsedMs(since: start, clock: clock),
                    costLabel: "$0",
                    fallbackReason: isOnline ? (HybridAI.onDeviceUnavailableReason ?? "Firebase unavailable") : "offline; answered by local audit tools",
                    upgradedFromLocal: false
                )
            )
        }

        let fallbackText = "Requires iOS 27 or later for FoundationModels tool calling."
        onPartial(fallbackText, [])
        return CopilotReply(
            text: fallbackText,
            invokedTools: [],
            tokenCount: nil,
            telemetry: InferenceTelemetry(
                taskName: "Hybrid Tool Copilot",
                routingMode: routingMode,
                engine: .localVisionAndRules,
                modelName: "Local Fallback",
                latencyMs: elapsedMs(since: start, clock: clock),
                costLabel: "$0",
                fallbackReason: "iOS 27 required",
                upgradedFromLocal: false
            )
        )
    }

    private static func elapsedMs(
        since start: ContinuousClock.Instant,
        clock: ContinuousClock
    ) -> Int {
        let duration = start.duration(to: clock.now)
        let ms = Int(duration.components.seconds * 1_000)
            + Int(duration.components.attoseconds / 1_000_000_000_000_000)
        return max(1, ms)
    }
}
