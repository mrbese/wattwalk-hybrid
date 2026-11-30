import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import Foundation
import Network
import Observation
import OSLog

/// Dual-persistence store: atomic local JSON + media files in Documents/ paired with
/// Firestore offline persistence, live snapshot metadata tracking, and automatic Wi-Fi queue upgrades.
@MainActor
@Observable
final class BenchmarkStore {
    var buildings: [EBEWEBuilding] = []
    var lastTelemetry: InferenceTelemetry?
    var systemOnline: Bool = true
    var isOnWiFi: Bool = true
    var wifiOnlyCloudMode: Bool = UserDefaults.standard.bool(forKey: "wattwalk.wifiOnlyCloudMode")
    var simulateBasementOffline: Bool = false
    var hasPendingFirestoreWrites: Bool = false
    var activeWorkspaceCode: String = "la-ebewe-demo"
    var isProcessingQueue: Bool = false
    var statusMessage: String?

    var isBlockedByWiFiOnly: Bool {
        systemOnline && !simulateBasementOffline && wifiOnlyCloudMode && !isOnWiFi
    }

    var isOnline: Bool {
        systemOnline && !simulateBasementOffline && (!wifiOnlyCloudMode || isOnWiFi)
    }

    var totalQueuedItemsCount: Int {
        buildings.reduce(0) { sum, building in
            let queuedScans = building.meterScans.filter { $0.status != .done }.count
            let queuedEquipment = building.equipmentInventory.filter { $0.captureStatus != .done }.count
            let queuedPDFs = building.queuedPDFs.filter { $0.status != .done }.count
            let queuedVideo = building.pendingVideoCrossCheck ? 1 : 0
            return sum + queuedScans + queuedEquipment + queuedPDFs + queuedVideo
        }
    }

    private let logger = Logger(subsystem: "co.wattwalk", category: "benchmark-store")
    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "co.wattwalk.network-monitor")
    private var firestoreListener: ListenerRegistration?
    private var authStateHandle: AuthStateDidChangeListenerHandle?
    private var syncedReceiptIDs: Set<UUID> = []
    private var unsyncedBuildingIDs: Set<UUID> = []
    private var hasHandledInitialNetworkPath = false

    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()

    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    init(startMonitors: Bool = true) {
        loadLocalBuildings()
        if ProcessInfo.processInfo.arguments.contains("-WATTWALK_RESET_DEMO") {
            resetDemoState(syncToCloud: false)
        }
        if startMonitors {
            startNetworkMonitor()
            ensureFirebaseListenersAttached()
        }
    }

    func ensureFirebaseListenersAttached() {
        guard FirebaseApp.app() != nil else { return }
        if authStateHandle == nil {
            authStateHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if user != nil {
                        self.attachFirestoreListener()
                        self.syncPendingLocalRecordsToFirestore()
                    } else {
                        self.firestoreListener?.remove()
                        self.firestoreListener = nil
                    }
                }
            }
        }
        if Auth.auth().currentUser != nil {
            if firestoreListener == nil {
                attachFirestoreListener()
            }
            syncPendingLocalRecordsToFirestore()
        }
    }

    // MARK: - Connectivity & Basement Offline Simulation

    func setWiFiOnlyCloudMode(_ enabled: Bool) async {
        wifiOnlyCloudMode = enabled
        UserDefaults.standard.set(enabled, forKey: "wattwalk.wifiOnlyCloudMode")
        if enabled && !isOnWiFi {
            statusMessage = "Wi-Fi Only enabled on cellular: captures stay on-device ($0) and auto-upgrade when Wi-Fi connects."
        } else if isOnline {
            statusMessage = enabled
                ? "Wi-Fi Only active on Wi-Fi: processing queued cloud captures."
                : "Wi-Fi Only disabled: processing queued cloud captures."
            await processWiFiQueue()
        }
    }

    func setSimulateBasementOffline(_ offline: Bool) async {
        simulateBasementOffline = offline
        if FirebaseApp.app() != nil {
            if offline {
                try? await Firestore.firestore().disableNetwork()
                statusMessage = "Simulated Basement Offline: Apple FM + local rules active; Firestore writes queued."
            } else {
                try? await Firestore.firestore().enableNetwork()
                statusMessage = "Back online: syncing Firestore writes and upgrading queued captures."
                await processWiFiQueue()
            }
        } else if !offline {
            await processWiFiQueue()
        }
    }

    func setWorkspaceCode(_ code: String) {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != activeWorkspaceCode else { return }
        activeWorkspaceCode = trimmed
        attachFirestoreListener()
    }

    // MARK: - Building Lifecycle & Demo

    @discardableResult
    func loadJudgeDemoBuilding() -> EBEWEBuilding {
        let uid = FirebaseApp.app() != nil ? (Auth.auth().currentUser?.uid ?? "local") : "local"
        var demo = DemoFixtures.makeJudgeDemoBuilding(
            ownerUid: uid,
            workspaceCode: activeWorkspaceCode
        )
        recomputeCounts(for: &demo)

        if let idx = buildings.firstIndex(where: { $0.normalizedBuildingID == demo.normalizedBuildingID && $0.buildingName == demo.buildingName }) {
            let existing = buildings[idx]
            if existing.ownerUid == "local" || existing.ownerUid == uid {
                demo.id = existing.id
            }
            buildings[idx] = demo
        } else {
            buildings.insert(demo, at: 0)
        }
        saveLocalBuildings()
        syncBuildingToFirestore(demo)
        statusMessage = "Loaded Judge Demo: \(demo.buildingName) (\(demo.normalizedBuildingID))."
        return demo
    }

    @discardableResult
    func createBuilding(
        name: String,
        rawID: String,
        address: String,
        postalCode: String,
        ownership: OwnershipClassification,
        primaryType: PrimaryPropertyType,
        cbcSqFt: Int,
        espmSqFt: Int,
        yearBuilt: Int,
        hasPhysicalGasMeter: Bool
    ) -> EBEWEBuilding {
        let norm = EBEWERulesEngine.normalizeBuildingID(rawID)
        let uid = FirebaseApp.app() != nil ? (Auth.auth().currentUser?.uid ?? "local") : "local"
        var building = EBEWEBuilding(
            ownerUid: uid,
            workspaceCode: activeWorkspaceCode,
            reportingYear: 2025,
            buildingName: name.trimmingCharacters(in: .whitespacesAndNewlines),
            rawBuildingID: rawID.trimmingCharacters(in: .whitespacesAndNewlines),
            normalizedBuildingID: norm.normalizedID,
            address: address.trimmingCharacters(in: .whitespacesAndNewlines),
            postalCode: postalCode.trimmingCharacters(in: .whitespacesAndNewlines),
            ownership: ownership,
            primaryType: primaryType,
            cbcGrossSqFt: cbcSqFt,
            espmGrossSqFt: espmSqFt,
            yearBuilt: yearBuilt,
            hasPhysicalGasMeter: hasPhysicalGasMeter
        )
        recomputeCounts(for: &building)
        buildings.insert(building, at: 0)
        saveLocalBuildings()
        syncBuildingToFirestore(building)
        return building
    }

    func updateBuilding(_ building: EBEWEBuilding) {
        guard let idx = buildings.firstIndex(where: { $0.id == building.id }) else { return }
        var updated = building
        updated.updatedAt = Date()
        updated.updatedByPlatform = "ios"
        updated.workspaceCode = activeWorkspaceCode
        updated.normalizedBuildingID = EBEWERulesEngine.normalizeBuildingID(updated.rawBuildingID).normalizedID
        recomputeCounts(for: &updated)
        buildings[idx] = updated
        saveLocalBuildings()
        syncBuildingToFirestore(updated)
    }

    /// Safely mutates the latest version of a building after async work completes,
    /// avoiding stale value-copy overwrites across await boundaries.
    func applyBuildingDelta(buildingID: UUID, mutate: (inout EBEWEBuilding) -> Void) {
        guard let currentIdx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        var updated = buildings[currentIdx]
        mutate(&updated)
        updateBuilding(updated)
    }

    func deleteBuildings(at offsets: IndexSet) {
        let removed = offsets.map { buildings[$0] }
        buildings.remove(atOffsets: offsets)
        saveLocalBuildings()

        for building in removed {
            unsyncedBuildingIDs.remove(building.id)
        }
        guard FirebaseApp.app() != nil, let currentUID = Auth.auth().currentUser?.uid else { return }
        for building in removed where !building.isImmutableDemo && building.ownerUid == currentUID {
            Firestore.firestore()
                .collection("buildings")
                .document(building.id.uuidString)
                .delete { [weak self] error in
                    if let error {
                        Task { @MainActor in
                            self?.logger.info("Firestore building delete skipped: \(error.localizedDescription, privacy: .public)")
                        }
                    }
                }
        }
    }

    func validationIssues(for building: EBEWEBuilding) -> [ValidationIssue] {
        EBEWERulesEngine.validateBuilding(building)
    }

    // MARK: - Step 2A: Basement Meter Scan & Lobby Use Details

    func captureMeterScan(
        buildingID: UUID,
        imageData: Data,
        locationNote: String
    ) async {
        guard buildings.contains(where: { $0.id == buildingID }) else { return }
        let filename = "meter-\(UUID().uuidString).jpg"
        saveMediaData(imageData, filename: filename)

        let output = await HybridAI.scanMeterPlate(
            imageData: imageData,
            locationNote: locationNote,
            isOnline: isOnline
        )

        let scan = PhysicalMeterScan(
            provider: output.provider,
            meterSerialNumber: output.meterSerialNumber,
            locationNote: locationNote,
            photoFilename: filename,
            ocrText: output.ocrText,
            confidencePercent: output.confidencePercent,
            status: output.status,
            telemetry: output.telemetry
        )

        guard let currentIdx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        Self.upsertMeterScan(scan, into: &buildings[currentIdx].meterScans)
        lastTelemetry = output.telemetry
        updateBuilding(buildings[currentIdx])
    }

    func captureEquipmentPlate(
        buildingID: UUID,
        imageData: Data,
        roomOrZone: String,
        walkTimestamp: String
    ) async {
        guard buildings.contains(where: { $0.id == buildingID }) else { return }
        let filename = "plate-\(UUID().uuidString).jpg"
        saveMediaData(imageData, filename: filename)

        let output = await HybridAI.scanEquipmentPlate(
            imageData: imageData,
            roomOrZone: roomOrZone,
            walkTimestamp: walkTimestamp,
            isOnline: isOnline
        )
        var item = output.item
        item.platePhotoFilename = filename

        guard let currentIdx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        buildings[currentIdx].equipmentInventory.append(item)
        lastTelemetry = item.telemetry
        updateBuilding(buildings[currentIdx])
    }

    func extractUseDetails(
        buildingID: UUID,
        note: String,
        lobbyPhotoData: Data?
    ) async {
        guard let idx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        let propertyType = buildings[idx].primaryType
        let output = await HybridAI.extractWalkthroughUseDetails(
            note: note,
            lobbyPhotoData: lobbyPhotoData,
            propertyType: propertyType,
            isOnline: isOnline
        )

        guard let currentIdx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        var merged = buildings[currentIdx].useDetails
        if output.details.weeklyOperatingHours > 0 {
            merged.weeklyOperatingHours = output.details.weeklyOperatingHours
        }
        if output.details.numberOfComputers > 0 {
            merged.numberOfComputers = output.details.numberOfComputers
        }
        if output.details.workersOnMainShift > 0 {
            merged.workersOnMainShift = output.details.workersOnMainShift
        }
        if output.details.commercialRefrigerationUnits > 0 {
            merged.commercialRefrigerationUnits = output.details.commercialRefrigerationUnits
        }
        if output.details.walkInCoolerCount > 0 {
            merged.walkInCoolerCount = output.details.walkInCoolerCount
        }
        if output.details.vacantGrossSqFt > 0 {
            merged.vacantGrossSqFt = output.details.vacantGrossSqFt
        }
        if !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            merged.walkthroughNote = note
        }
        merged.confirmedByUser = true

        buildings[currentIdx].useDetails = merged
        lastTelemetry = output.telemetry
        updateBuilding(buildings[currentIdx])
    }

    // MARK: - Step 2B: Strict ONLY_ON_DEVICE Tenant Privacy Gate

    func redactTenantDocument(
        buildingID: UUID,
        rawText: String,
        documentLabel: String
    ) async {
        guard let idx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        let receipt = await PrivacyRedactor.redactAndSummarize(
            rawText: rawText,
            documentLabel: documentLabel,
            buildingId: buildingID,
            workspaceCode: buildings[idx].workspaceCode
        )

        guard let currentIdx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        Self.upsertPrivacyReceipt(receipt, into: &buildings[currentIdx].privacyReceipts)
        lastTelemetry = receipt.telemetry
        updateBuilding(buildings[currentIdx])
        syncPrivacyReceiptToFirestore(receipt)
    }

    // MARK: - Step 2C: Walkthrough Video & Snapshot Cloud Cross-Check

    func attachWalkthroughVideo(buildingID: UUID, sourceURL: URL) {
        guard let idx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        let filename = "walkthrough-\(UUID().uuidString).mp4"
        let destURL = mediaURL(filename: filename)
        do {
            try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destURL.path) {
                try? FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destURL)
            buildings[idx].recordedVideoFilename = filename
            updateBuilding(buildings[idx])
            statusMessage = "Attached walkthrough video (\(filename))."
        } catch {
            logger.error("Failed to copy walkthrough video: \(error.localizedDescription, privacy: .public)")
        }
    }

    func runWalkthroughCrossCheck(buildingID: UUID) async {
        guard let idx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        guard isOnline else {
            buildings[idx].pendingVideoCrossCheck = true
            let reason = isBlockedByWiFiOnly
                ? "On cellular with Wi-Fi-Only enabled; full-res walkthrough queued for Wi-Fi."
                : "Offline in basement; full-res walkthrough queued for Wi-Fi cloud verification."
            lastTelemetry = InferenceTelemetry(
                taskName: "Walkthrough Cross-Check",
                routingMode: .onlyInCloud,
                engine: .queuedOffline,
                modelName: RemoteConfigService.shared.cloudModelName,
                latencyMs: 1,
                costLabel: "$0",
                fallbackReason: reason,
                upgradedFromLocal: false
            )
            updateBuilding(buildings[idx])
            statusMessage = reason
            return
        }

        let building = buildings[idx]
        let videoURL = building.recordedVideoFilename.map { mediaURL(filename: $0) }
        let jpegs = snapshotJPEGsForCrossCheck(building: building)
        let activeCloudModel = RemoteConfigService.shared.cloudModelName

        lastTelemetry = InferenceTelemetry(
            taskName: "Walkthrough Cross-Check",
            routingMode: .onlyInCloud,
            engine: .cloudGemini,
            modelName: activeCloudModel,
            latencyMs: 0,
            costLabel: "Cloud",
            fallbackReason: "Analyzing walkthrough video & snapshots via Firebase AI Logic...",
            upgradedFromLocal: false
        )

        do {
            let audit = try await CloudComplianceService.runWalkthroughCrossCheck(
                building: building,
                videoURL: videoURL,
                snapshotJPEGs: jpegs
            )
            guard let currentIdx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
            buildings[currentIdx].crossCheckAudit = audit
            buildings[currentIdx].pendingVideoCrossCheck = false
            lastTelemetry = audit.telemetry
            updateBuilding(buildings[currentIdx])
        } catch {
            guard let currentIdx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
            buildings[currentIdx].pendingVideoCrossCheck = true
            lastTelemetry = InferenceTelemetry(
                taskName: "Walkthrough Cross-Check",
                routingMode: .onlyInCloud,
                engine: .queuedOffline,
                modelName: activeCloudModel,
                latencyMs: 1,
                costLabel: "$0",
                fallbackReason: "Cross-Check queued after error: \(error.localizedDescription)",
                upgradedFromLocal: false
            )
            updateBuilding(buildings[currentIdx])
            statusMessage = "Cross-Check queued after error: \(error.localizedDescription)"
        }
    }

    func applyCrossCheckFinding(buildingID: UUID, findingID: UUID) {
        guard let bIdx = buildings.firstIndex(where: { $0.id == buildingID }),
              var audit = buildings[bIdx].crossCheckAudit,
              let fIdx = audit.findings.firstIndex(where: { $0.id == findingID })
        else { return }

        let finding = audit.findings[fIdx]
        let key = finding.recommendedFieldKey ?? ""
        let val = finding.recommendedValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        switch key {
        case "add_water_meter", "add_electric_meter", "add_gas_meter":
            let provider: MeterUtilityProvider
            if key == "add_water_meter" {
                provider = .ladwpWater
            } else if key == "add_gas_meter" {
                provider = .socalGas
            } else {
                provider = .ladwpElectric
            }
            let serial = val.isEmpty ? "90126258" : val
            if !buildings[bIdx].meterScans.contains(where: { $0.meterSerialNumber == serial }) {
                let scan = PhysicalMeterScan(
                    provider: provider,
                    meterSerialNumber: serial,
                    locationNote: "Added from Walkthrough Cross-Check (\(finding.videoTimestamp ?? "video"))",
                    photoFilename: nil,
                    ocrText: nil,
                    confidencePercent: 95,
                    status: .done,
                    telemetry: audit.telemetry
                )
                buildings[bIdx].meterScans.append(scan)
            }
        case "weeklyOperatingHours":
            if let num = Double(val) {
                buildings[bIdx].useDetails.weeklyOperatingHours = num
            }
        case "numberOfComputers":
            if let num = Int(val) {
                buildings[bIdx].useDetails.numberOfComputers = max(buildings[bIdx].useDetails.numberOfComputers, num)
            }
        case "commercialRefrigerationUnits":
            if let num = Int(val) {
                buildings[bIdx].useDetails.commercialRefrigerationUnits = num
            }
        case "walkInCoolerCount":
            if let num = Int(val) {
                buildings[bIdx].useDetails.walkInCoolerCount = num
            }
        default:
            break
        }

        audit.findings[fIdx].applied = true
        buildings[bIdx].crossCheckAudit = audit
        lastTelemetry = audit.telemetry
        updateBuilding(buildings[bIdx])
    }

    // MARK: - Step 3: Multi-Page PDF Bills & DQC Remediation

    func importPDFBill(buildingID: UUID, pdfData: Data, filename: String) async {
        guard let idx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        let localName = "bill-\(UUID().uuidString)-\(filename)"
        saveMediaData(pdfData, filename: localName)

        if !isOnline || FirebaseApp.app() == nil {
            let cloudModel = RemoteConfigService.shared.cloudModelName
            let queued = QueuedPDFImport(
                filename: filename,
                localFilename: localName,
                status: .queuedForCloud,
                lastError: isOnline ? "Firebase not configured" : "Captured offline; queued for \(cloudModel) PDF OCR"
            )
            buildings[idx].queuedPDFs.append(queued)
            lastTelemetry = InferenceTelemetry(
                taskName: "Multi-Page Bill PDF OCR",
                routingMode: .onlyInCloud,
                engine: .queuedOffline,
                modelName: cloudModel,
                latencyMs: 1,
                costLabel: "$0",
                fallbackReason: queued.lastError,
                upgradedFromLocal: false
            )
            updateBuilding(buildings[idx])
            return
        }

        do {
            let result = try await CloudComplianceService.parseUtilityBillPDF(pdfData: pdfData, filename: filename)
            guard let currentIdx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
            buildings[currentIdx].billEntries.removeAll { $0.sourcePDFName == filename }
            buildings[currentIdx].billEntries.append(contentsOf: result.entries)
            lastTelemetry = result.telemetry
            updateBuilding(buildings[currentIdx])
        } catch {
            guard let currentIdx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
            let queued = QueuedPDFImport(
                filename: filename,
                localFilename: localName,
                status: .queuedForCloud,
                lastError: error.localizedDescription
            )
            buildings[currentIdx].queuedPDFs.append(queued)
            updateBuilding(buildings[currentIdx])
            statusMessage = "PDF queued after error: \(error.localizedDescription)"
        }
    }

    func runDQCRemediation(buildingID: UUID) async {
        guard let idx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        guard isOnline else {
            statusMessage = "Offline: DQC rules ran locally; reconnect to generate Server Template AI remediation."
            return
        }
        let building = buildings[idx]
        let issues = EBEWERulesEngine.validateBuilding(building)
        do {
            let remediation = try await CloudComplianceService.runDQCRemediationAudit(
                building: building,
                issues: issues
            )
            guard let currentIdx = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
            buildings[currentIdx].dqcAIRemediation = remediation
            lastTelemetry = remediation.telemetry
            updateBuilding(buildings[currentIdx])
        } catch {
            statusMessage = "DQC AI remediation failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Automatic Wi-Fi Queue Upgrade

    private func ensureSignedInIfOnline() async {
        guard isOnline, FirebaseApp.app() != nil, Auth.auth().currentUser == nil else { return }
        _ = try? await Auth.auth().signInAnonymously()
    }

    func processWiFiQueue() async {
        guard isOnline, FirebaseApp.app() != nil, !isProcessingQueue else { return }
        isProcessingQueue = true
        defer { isProcessingQueue = false }
        await ensureSignedInIfOnline()
        syncPendingLocalRecordsToFirestore()

        let buildingIDs = buildings.map(\.id)
        for buildingID in buildingIDs {
            var modified = false

            // 1. Upgrade queued meter scans
            let meterScanIDs = buildings.first(where: { $0.id == buildingID })?.meterScans.map(\.id) ?? []
            for scanID in meterScanIDs {
                guard let bIdx = buildings.firstIndex(where: { $0.id == buildingID }),
                      let sIdx = buildings[bIdx].meterScans.firstIndex(where: { $0.id == scanID }),
                      buildings[bIdx].meterScans[sIdx].status == .queuedForCloud,
                      let photoFilename = buildings[bIdx].meterScans[sIdx].photoFilename,
                      let jpegData = loadMediaData(filename: photoFilename)
                else { continue }

                buildings[bIdx].meterScans[sIdx].status = .upgrading
                let note = buildings[bIdx].meterScans[sIdx].locationNote
                let output = await HybridAI.scanMeterPlate(
                    imageData: jpegData,
                    locationNote: note,
                    isOnline: true,
                    forceCloudUpgrade: true
                )

                guard let bNow = buildings.firstIndex(where: { $0.id == buildingID }),
                      let sNow = buildings[bNow].meterScans.firstIndex(where: { $0.id == scanID })
                else { continue }

                if output.telemetry.engine == .cloudGemini {
                    var upgradedTelemetry = output.telemetry
                    upgradedTelemetry.upgradedFromLocal = true
                    buildings[bNow].meterScans[sNow].provider = output.provider
                    buildings[bNow].meterScans[sNow].meterSerialNumber = output.meterSerialNumber
                    buildings[bNow].meterScans[sNow].confidencePercent = output.confidencePercent
                    buildings[bNow].meterScans[sNow].status = .done
                    buildings[bNow].meterScans[sNow].telemetry = upgradedTelemetry
                    lastTelemetry = upgradedTelemetry
                    modified = true
                } else {
                    // Cloud upgrade did not succeed (e.g. App Check/network hiccup); keep queued for retry.
                    buildings[bNow].meterScans[sNow].status = .queuedForCloud
                    buildings[bNow].meterScans[sNow].telemetry = output.telemetry
                    lastTelemetry = output.telemetry
                }
            }

            // 1B. Upgrade queued equipment nameplate scans
            let equipmentIDs = buildings.first(where: { $0.id == buildingID })?.equipmentInventory.map(\.id) ?? []
            for eqID in equipmentIDs {
                guard let bIdx = buildings.firstIndex(where: { $0.id == buildingID }),
                      let eIdx = buildings[bIdx].equipmentInventory.firstIndex(where: { $0.id == eqID }),
                      buildings[bIdx].equipmentInventory[eIdx].captureStatus == .queuedForCloud,
                      let plateFilename = buildings[bIdx].equipmentInventory[eIdx].platePhotoFilename,
                      let jpegData = loadMediaData(filename: plateFilename)
                else { continue }

                buildings[bIdx].equipmentInventory[eIdx].captureStatus = .upgrading
                let room = buildings[bIdx].equipmentInventory[eIdx].roomOrZone
                let ts = buildings[bIdx].equipmentInventory[eIdx].walkTimestamp
                let output = await HybridAI.scanEquipmentPlate(
                    imageData: jpegData,
                    roomOrZone: room,
                    walkTimestamp: ts,
                    isOnline: true,
                    forceCloudUpgrade: true
                )

                guard let bNow = buildings.firstIndex(where: { $0.id == buildingID }),
                      let eNow = buildings[bNow].equipmentInventory.firstIndex(where: { $0.id == eqID })
                else { continue }

                if output.item.telemetry.engine == .cloudGemini {
                    var upgraded = output.item
                    upgraded.id = buildings[bNow].equipmentInventory[eNow].id
                    upgraded.createdAt = buildings[bNow].equipmentInventory[eNow].createdAt
                    upgraded.platePhotoFilename = plateFilename
                    upgraded.captureStatus = .done
                    upgraded.telemetry.upgradedFromLocal = true
                    buildings[bNow].equipmentInventory[eNow] = upgraded
                    lastTelemetry = upgraded.telemetry
                    modified = true
                } else {
                    buildings[bNow].equipmentInventory[eNow].captureStatus = .queuedForCloud
                    buildings[bNow].equipmentInventory[eNow].telemetry = output.item.telemetry
                    lastTelemetry = output.item.telemetry
                }
            }

            // 2. Process queued multi-page PDF bills
            let pdfIDs = buildings.first(where: { $0.id == buildingID })?.queuedPDFs.map(\.id) ?? []
            for pdfID in pdfIDs {
                guard let bIdx = buildings.firstIndex(where: { $0.id == buildingID }),
                      let pIdx = buildings[bIdx].queuedPDFs.firstIndex(where: { $0.id == pdfID }),
                      buildings[bIdx].queuedPDFs[pIdx].status == .queuedForCloud
                else { continue }
                let queued = buildings[bIdx].queuedPDFs[pIdx]
                guard let pdfData = loadMediaData(filename: queued.localFilename) else { continue }

                buildings[bIdx].queuedPDFs[pIdx].status = .upgrading
                do {
                    let result = try await CloudComplianceService.parseUtilityBillPDF(
                        pdfData: pdfData,
                        filename: queued.filename
                    )
                    guard let bNow = buildings.firstIndex(where: { $0.id == buildingID }),
                          let pNow = buildings[bNow].queuedPDFs.firstIndex(where: { $0.id == pdfID })
                    else { continue }
                    buildings[bNow].billEntries.removeAll { $0.sourcePDFName == queued.filename }
                    buildings[bNow].billEntries.append(contentsOf: result.entries)
                    buildings[bNow].queuedPDFs[pNow].status = .done
                    buildings[bNow].queuedPDFs[pNow].lastError = nil
                    lastTelemetry = result.telemetry
                    modified = true
                } catch {
                    if let bNow = buildings.firstIndex(where: { $0.id == buildingID }),
                       let pNow = buildings[bNow].queuedPDFs.firstIndex(where: { $0.id == pdfID })
                    {
                        buildings[bNow].queuedPDFs[pNow].status = .queuedForCloud
                        buildings[bNow].queuedPDFs[pNow].lastError = error.localizedDescription
                    }
                }
            }

            // 3. Process queued full-resolution walkthrough cross-check
            if let bIdx = buildings.firstIndex(where: { $0.id == buildingID }),
               buildings[bIdx].pendingVideoCrossCheck
            {
                let snapshotBuilding = buildings[bIdx]
                let videoURL = snapshotBuilding.recordedVideoFilename.map { mediaURL(filename: $0) }
                let jpegs = snapshotJPEGsForCrossCheck(building: snapshotBuilding)
                do {
                    var audit = try await CloudComplianceService.runWalkthroughCrossCheck(
                        building: snapshotBuilding,
                        videoURL: videoURL,
                        snapshotJPEGs: jpegs
                    )
                    guard let bNow = buildings.firstIndex(where: { $0.id == buildingID }) else { continue }
                    audit.telemetry.upgradedFromLocal = true
                    buildings[bNow].crossCheckAudit = audit
                    buildings[bNow].pendingVideoCrossCheck = false
                    lastTelemetry = audit.telemetry
                    modified = true
                } catch {
                    statusMessage = "Queued Cross-Check retry deferred: \(error.localizedDescription)"
                }
            }

            if modified, let bIdx = buildings.firstIndex(where: { $0.id == buildingID }) {
                updateBuilding(buildings[bIdx])
            }
        }
        syncPendingLocalRecordsToFirestore()
    }

    private func snapshotJPEGsForCrossCheck(building: EBEWEBuilding) -> [Data] {
        var jpegs: [Data] = []
        for scan in building.meterScans {
            if let name = scan.photoFilename, let data = loadMediaData(filename: name) {
                jpegs.append(data)
            }
            if jpegs.count >= 5 { return jpegs }
        }
        for eq in building.equipmentInventory {
            if let name = eq.platePhotoFilename, let data = loadMediaData(filename: name) {
                jpegs.append(data)
            }
            if jpegs.count >= 5 { return jpegs }
        }
        return jpegs
    }

    // MARK: - Media & Local File Persistence

    func mediaURL(filename: String) -> URL {
        mediaDirectory.appendingPathComponent(filename)
    }

    func loadMediaData(filename: String) -> Data? {
        try? Data(contentsOf: mediaURL(filename: filename))
    }

    private func saveMediaData(_ data: Data, filename: String) {
        do {
            try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
            try data.write(to: mediaURL(filename: filename), options: [.atomic])
        } catch {
            logger.error("Failed to save media \(filename, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    private var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var buildingsFileURL: URL {
        documentsDirectory.appendingPathComponent("ebewe_buildings.json")
    }

    private var mediaDirectory: URL {
        documentsDirectory.appendingPathComponent("media", isDirectory: true)
    }

    private func loadLocalBuildings() {
        guard FileManager.default.fileExists(atPath: buildingsFileURL.path) else { return }
        do {
            let data = try Data(contentsOf: buildingsFileURL)
            buildings = try decoder.decode([EBEWEBuilding].self, from: data)
            normalizeLoadedBuildings()
        } catch {
            logger.error("Failed to load local buildings: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Resets persisted demo state to a fresh Wilshire Plaza Tower with all 3 starter spatial zones
    /// and zero duplicate meter scans or privacy receipts. Triggered via `-WATTWALK_RESET_DEMO` or Settings.
    @discardableResult
    func resetDemoState(syncToCloud: Bool = true) -> EBEWEBuilding {
        let currentUID = FirebaseApp.app() != nil ? Auth.auth().currentUser?.uid : nil
        let preservedID: UUID? = buildings.first(where: {
            ($0.normalizedBuildingID == "999000000021" || $0.buildingName == "Wilshire Plaza Tower")
                && (currentUID == nil || $0.ownerUid == "local" || $0.ownerUid == currentUID)
        })?.id

        try? FileManager.default.removeItem(at: mediaDirectory)
        try? FileManager.default.removeItem(at: buildingsFileURL)

        buildings = []
        lastTelemetry = nil
        simulateBasementOffline = false
        syncedReceiptIDs = []
        unsyncedBuildingIDs = []

        var demo = DemoFixtures.makeJudgeDemoBuilding(
            ownerUid: currentUID ?? "local",
            workspaceCode: activeWorkspaceCode
        )
        if let preservedID {
            demo.id = preservedID
        }
        recomputeCounts(for: &demo)
        buildings = [demo]
        saveLocalBuildings()
        unsyncedBuildingIDs.insert(demo.id)
        if syncToCloud {
            syncBuildingToFirestore(demo)
        }
        statusMessage = "Reset Wilshire Plaza Tower demo state (3 spatial zones, 0 duplicate scans/receipts)."
        return demo
    }

    private func normalizeLoadedBuildings() {
        var changed = false
        for idx in buildings.indices {
            var b = buildings[idx]
            var buildingChanged = false

            let isWilshireDemo = b.normalizedBuildingID == "999000000021" || b.buildingName == "Wilshire Plaza Tower"
            if isWilshireDemo && b.spatialZones.isEmpty {
                b.spatialZones = DemoFixtures.makeStarterZones()
                let spatial = RoomPlanSpatialService.summarize(building: b)
                b.useDetails.percentHeated = spatial.percentHeated
                b.useDetails.percentCooled = spatial.percentCooled
                buildingChanged = true
            }

            let dedupedMeters = Self.deduplicatedMeterScans(b.meterScans)
            if dedupedMeters.count != b.meterScans.count {
                b.meterScans = dedupedMeters
                buildingChanged = true
            }

            let dedupedReceipts = Self.deduplicatedPrivacyReceipts(b.privacyReceipts)
            if dedupedReceipts.count != b.privacyReceipts.count {
                b.privacyReceipts = dedupedReceipts
                buildingChanged = true
            }

            if buildingChanged {
                recomputeCounts(for: &b)
                buildings[idx] = b
                unsyncedBuildingIDs.insert(b.id)
                changed = true
            }
        }
        if changed {
            saveLocalBuildings()
        }
    }

    private static func normalizedMeterSerialKey(_ serial: String) -> String? {
        let cleaned = serial.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !cleaned.isEmpty,
              cleaned != "UNKNOWN",
              cleaned != "UNREADABLE",
              cleaned != "PENDING",
              cleaned != "VERIFY ON METER"
        else {
            return nil
        }
        return cleaned
    }

    static func upsertMeterScan(_ scan: PhysicalMeterScan, into scans: inout [PhysicalMeterScan]) {
        if let key = normalizedMeterSerialKey(scan.meterSerialNumber),
           let existingIdx = scans.firstIndex(where: {
               $0.provider == scan.provider && normalizedMeterSerialKey($0.meterSerialNumber) == key
           })
        {
            scans[existingIdx] = scan
        } else {
            scans.append(scan)
        }
    }

    private static func deduplicatedMeterScans(_ scans: [PhysicalMeterScan]) -> [PhysicalMeterScan] {
        var result: [PhysicalMeterScan] = []
        for scan in scans {
            upsertMeterScan(scan, into: &result)
        }
        return result
    }

    private static func privacyReceiptDedupKey(_ receipt: PrivacyReceipt) -> String {
        let label = receipt.documentLabel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(label)|\(receipt.scrubbedNamesCount)|\(receipt.scrubbedPhonesCount)|\(receipt.scrubbedEmailsCount)|\(receipt.scrubbedAccountDigitsCount)|\(receipt.hasUtilityDisclosureLeaseClause)|\(receipt.cisrEPABenchmarkingChecked)"
    }

    static func upsertPrivacyReceipt(_ receipt: PrivacyReceipt, into receipts: inout [PrivacyReceipt]) {
        let key = privacyReceiptDedupKey(receipt)
        receipts.removeAll { privacyReceiptDedupKey($0) == key }
        receipts.insert(receipt, at: 0)
    }

    private static func deduplicatedPrivacyReceipts(_ receipts: [PrivacyReceipt]) -> [PrivacyReceipt] {
        var seen: Set<String> = []
        var result: [PrivacyReceipt] = []
        for receipt in receipts {
            let key = privacyReceiptDedupKey(receipt)
            if seen.insert(key).inserted {
                result.append(receipt)
            }
        }
        return result
    }

    private func saveLocalBuildings() {
        do {
            let data = try encoder.encode(buildings)
            try data.write(to: buildingsFileURL, options: [.atomic])
        } catch {
            logger.error("Failed to save local buildings: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func recomputeCounts(for building: inout EBEWEBuilding) {
        let issues = EBEWERulesEngine.validateBuilding(building)
        building.blockerCount = issues.filter { $0.severity.isBlockerLike }.count
        building.warningCount = issues.filter { $0.severity == .warning }.count
    }

    // MARK: - Firestore Sync & Real-Time Metadata

    func syncPendingLocalRecordsToFirestore() {
        guard FirebaseApp.app() != nil, Auth.auth().currentUser != nil else { return }
        for building in buildings where !building.isImmutableDemo {
            let needsBuildingSync = building.ownerUid == "local"
                || building.ownerUid.isEmpty
                || unsyncedBuildingIDs.contains(building.id)
            if needsBuildingSync {
                syncBuildingToFirestore(building)
            }
            for receipt in building.privacyReceipts where !syncedReceiptIDs.contains(receipt.id) {
                syncPrivacyReceiptToFirestore(receipt)
            }
        }
    }

    private func syncBuildingToFirestore(_ building: EBEWEBuilding) {
        guard FirebaseApp.app() != nil, !building.isImmutableDemo else { return }
        guard let currentUID = Auth.auth().currentUser?.uid else {
            unsyncedBuildingIDs.insert(building.id)
            return
        }

        var payloadBuilding = building
        if payloadBuilding.ownerUid == "local" || payloadBuilding.ownerUid.isEmpty {
            payloadBuilding.ownerUid = currentUID
            if let idx = buildings.firstIndex(where: { $0.id == building.id }) {
                buildings[idx].ownerUid = currentUID
                saveLocalBuildings()
            }
        }
        guard let dict = encodeDictionary(payloadBuilding) else { return }
        let buildingID = payloadBuilding.id
        unsyncedBuildingIDs.remove(buildingID)

        Firestore.firestore()
            .collection("buildings")
            .document(buildingID.uuidString)
            .setData(dict, merge: false) { [weak self] error in
                if let error {
                    Task { @MainActor in
                        self?.unsyncedBuildingIDs.insert(buildingID)
                        self?.logger.info("Firestore building sync queued/failed: \(error.localizedDescription, privacy: .public)")
                    }
                }
            }
    }

    private func syncPrivacyReceiptToFirestore(_ receipt: PrivacyReceipt) {
        guard FirebaseApp.app() != nil,
              Auth.auth().currentUser != nil,
              !syncedReceiptIDs.contains(receipt.id)
        else { return }
        guard let dict = encodeDictionary(receipt) else { return }
        syncedReceiptIDs.insert(receipt.id)

        Firestore.firestore()
            .collection("privacyReceipts")
            .document(receipt.id.uuidString)
            .setData(dict, merge: false) { [weak self] error in
                if let error {
                    Task { @MainActor in
                        self?.syncedReceiptIDs.remove(receipt.id)
                        self?.logger.info("Firestore privacy receipt sync failed: \(error.localizedDescription, privacy: .public)")
                    }
                }
            }
    }

    private func attachFirestoreListener() {
        firestoreListener?.remove()
        firestoreListener = nil
        guard FirebaseApp.app() != nil, Auth.auth().currentUser != nil else { return }

        firestoreListener = Firestore.firestore()
            .collection("buildings")
            .whereField("workspaceCode", isEqualTo: activeWorkspaceCode)
            .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                guard let self, let snapshot else {
                    if let error {
                        Task { @MainActor in
                            self?.logger.info("Firestore listener error: \(error.localizedDescription, privacy: .public)")
                        }
                    }
                    return
                }
                Task { @MainActor in
                    self.hasPendingFirestoreWrites = snapshot.metadata.hasPendingWrites
                }
            }
    }

    private func encodeDictionary<T: Encodable>(_ value: T) -> [String: Any]? {
        guard let data = try? encoder.encode(value),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return json
    }

    private func startNetworkMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let online = (path.status == .satisfied)
            // Treat Wi-Fi, Ethernet, and Simulator's non-cellular .other interface as Wi-Fi-eligible.
            let wifiEligible = online && (
                path.usesInterfaceType(.wifi)
                    || path.usesInterfaceType(.wiredEthernet)
                    || (!path.usesInterfaceType(.cellular) && path.usesInterfaceType(.other))
            )
            Task { @MainActor [weak self] in
                guard let self else { return }
                let wasEffectivelyOnline = self.isOnline
                self.systemOnline = online
                self.isOnWiFi = wifiEligible
                let isInitialSatisfied = !self.hasHandledInitialNetworkPath
                self.hasHandledInitialNetworkPath = true
                if self.isOnline && ((!wasEffectivelyOnline) || (isInitialSatisfied && self.totalQueuedItemsCount > 0)) {
                    await self.processWiFiQueue()
                }
            }
        }
        pathMonitor.start(queue: monitorQueue)
    }
}
