import PDFKit
import PhotosUI
import SwiftUI
import UIKit
import WebKit

// MARK: - 1. Step 1 Card: LAMC Phase II Due Date + Proportional Conditioned Area & LiDAR/Gemini Spatial Bar + Maps Grounding

struct PhaseIIDueDateAndSpatialBarCard: View {
    @Binding var building: EBEWEBuilding
    let store: BenchmarkStore

    @State private var showLiDARSheet = false
    @State private var isClassifyingCloud = false
    @State private var spatialStatusNote: String?
    @State private var spatialTelemetry: InferenceTelemetry?

    @State private var isVerifyingMaps = false
    @State private var mapsResult: CloudComplianceService.MapsVerificationResult?
    @State private var mapsError: String?

    @State private var isScreeningSolar = false
    @State private var addedSolarPV = false

    private var dueInfo: PhaseIIDueDateInfo? {
        PhaseIIDueDateLookup.lookup(normalizedBuildingID: building.normalizedBuildingID)
    }

    private var summary: SpatialAreaSummary {
        RoomPlanSpatialService.summarize(building: building)
    }

    var body: some View {
        VStack(spacing: 14) {
            if let due = dueInfo {
                WWCard {
                    WWSectionHeader(
                        eyebrow: "04 · LAMC TABLE 91.9708.2",
                        title: "Phase II A/RCx 5-Year Cycle",
                        systemImage: "calendar.badge.clock",
                        policyTag: due.isUrgentCycle ? "DUE \(due.dueDateLabel.uppercased())" : due.dueDateLabel.uppercased(),
                        policyColor: due.isUrgentCycle ? WWTheme.amber : WWTheme.patina
                    )

                    Text("Building ID \(building.normalizedBuildingID) ends in \(due.lastDigit). LA EBEWE Phase II (ASHRAE Level II Energy + Water Audit & Guideline 0.2 RCx, $193.98 LADBS fee) is due \(due.dueDateLabel).")
                        .font(.system(size: 13))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        Task { await runGoogleMapsVerification() }
                    } label: {
                        HStack(spacing: 6) {
                            if isVerifyingMaps {
                                ProgressView().tint(WWTheme.copperInk).scaleEffect(0.85)
                            } else {
                                Image(systemName: "map.fill")
                            }
                            Text(isVerifyingMaps ? "Verifying via Google Maps..." : "Verify Site via Google Maps")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 42)
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .outline))
                    .disabled(isVerifyingMaps || !store.isOnline)

                    if let mapsResult {
                        VStack(alignment: .leading, spacing: 8) {
                            TelemetryBadge(telemetry: mapsResult.telemetry)
                            Text(CloudComplianceService.sanitizeMarkdownProse(mapsResult.summary))
                                .font(.system(size: 12.5))
                                .foregroundStyle(WWTheme.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            if !mapsResult.places.isEmpty {
                                Text("SOURCES FROM GOOGLE MAPS")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkTertiary)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(mapsResult.places) { place in
                                            if let url = place.url {
                                                Link(destination: url) {
                                                    HStack(spacing: 4) {
                                                        Image(systemName: "mappin.and.ellipse")
                                                            .font(.system(size: 10.5))
                                                        Text(CloudComplianceService.formattedMapsChipLabel(place.title))
                                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                                            .lineLimit(1)
                                                        Image(systemName: "arrow.up.right")
                                                            .font(.system(size: 9.5))
                                                    }
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 6)
                                                    .background(WWTheme.patina.opacity(0.12), in: Capsule())
                                                    .foregroundStyle(WWTheme.patina)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(10)
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    } else if let mapsError {
                        Text(mapsError)
                            .font(.system(size: 11.5))
                            .foregroundStyle(WWTheme.amber)
                    }
                }
            }

            WWCard {
                WWSectionHeader(
                    eyebrow: "05 · HYBRID SPATIAL · LIDAR + GEMINI 4",
                    title: "Conditioned Area & Parking Split",
                    systemImage: "square.grid.3x1.below.line.grid.1x2.fill",
                    policyTag: "\(summary.percentCooled)% COOLED",
                    policyColor: WWTheme.patina
                )

                // iOS-Storage-style proportional stacked bar
                VStack(alignment: .leading, spacing: 8) {
                    GeometryReader { geo in
                        let total = max(1.0, Double(summary.totalZoneSqFt))
                        let hcW = geo.size.width * Double(summary.heatedAndCooledSqFt + summary.heatedOnlySqFt + summary.cooledOnlySqFt) / total
                        let uncW = geo.size.width * Double(summary.unconditionedSqFt) / total
                        let pkgW = max(0, geo.size.width - hcW - uncW)

                        HStack(spacing: 2) {
                            if hcW > 0 {
                                Rectangle().fill(WWTheme.patina).frame(width: hcW)
                            }
                            if uncW > 0 {
                                Rectangle().fill(WWTheme.silver).frame(width: uncW)
                            }
                            if pkgW > 0 {
                                Rectangle().fill(WWTheme.amber).frame(width: pkgW)
                            }
                        }
                        .clipShape(Capsule())
                    }
                    .frame(height: 12)

                    HStack(spacing: 12) {
                        let totalConditioned = summary.heatedAndCooledSqFt + summary.heatedOnlySqFt + summary.cooledOnlySqFt
                        legendDot(color: WWTheme.patina, text: "Conditioned \(totalConditioned.formatted()) ft²")
                        legendDot(color: WWTheme.silver, text: "Uncond. \(summary.unconditionedSqFt.formatted()) ft²")
                        legendDot(color: WWTheme.amber, text: "Parking \(summary.enclosedParkingSqFt.formatted()) ft²")
                    }
                }

                HStack(spacing: 8) {
                    spatialMetricCell(label: "HEATED / COOLED", value: "\(summary.percentHeated)% / \(summary.percentCooled)%", tint: WWTheme.patina)
                    spatialMetricCell(label: "WEIGHTED WWR", value: "\(summary.weightedWWRPercent)%", tint: WWTheme.copperInk)
                    spatialMetricCell(
                        label: "PARKING RULE",
                        value: summary.parkingCarvedOutCleanly ? "Carved Out" : "Check Delta",
                        tint: summary.parkingCarvedOutCleanly ? WWTheme.patina : WWTheme.amber
                    )
                }

                if summary.reconciliationDeltaVsCBC != 0 {
                    let delta = summary.reconciliationDeltaVsCBC
                    let sign = delta > 0 ? "+" : ""
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(WWTheme.amber)
                        Text("Zone sum (\(summary.totalZoneSqFt.formatted()) ft²) differs from CBC Gross (\(building.cbcGrossSqFt.formatted()) ft²) by \(sign)\(delta.formatted()) ft². Remove duplicate scans or reconcile with Gemini 4.")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(WWTheme.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .background(WWTheme.amber.opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                // Zone provenance list with per-row delete
                VStack(spacing: 8) {
                    ForEach(building.spatialZones) { zone in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(zone.zoneName)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                    Text(zone.measurementSource.badgeLabel)
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(WWTheme.surfaceSubtle, in: Capsule())
                                        .foregroundStyle(WWTheme.copperInk)
                                }
                                Text("\(zone.conditioning.displayName) · WWR \(zone.windowToWallRatioPercent)% · \(zone.hvacVisualEvidence)")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(WWTheme.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 6)
                            VStack(alignment: .trailing, spacing: 4) {
                                Text("\(zone.areaSqFt.formatted()) ft²")
                                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Button {
                                    WWHaptics.light()
                                    deleteSpatialZone(zone.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(WWTheme.inkTertiary)
                                        .frame(width: 28, height: 24)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Delete \(zone.zoneName)")
                            }
                        }
                        .padding(10)
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }

                if let telemetry = spatialTelemetry {
                    TelemetryBadge(telemetry: telemetry)
                }
                if let note = spatialStatusNote {
                    Text(note)
                        .font(.system(size: 12))
                        .foregroundStyle(WWTheme.inkSecondary)
                }

                HStack(spacing: 10) {
                    Button {
                        WWHaptics.light()
                        showLiDARSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "lidar.scanner")
                            Text("LiDAR Zone Scan")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .outline))

                    Button {
                        Task { await runGeminiSpatialClassification() }
                    } label: {
                        HStack(spacing: 6) {
                            if isClassifyingCloud {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(isClassifyingCloud ? "Classifying..." : "Gemini 4 Zones")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .copper))
                    .disabled(isClassifyingCloud || !store.isOnline)
                }

                Button {
                    Task { await runSolarScreening() }
                } label: {
                    HStack(spacing: 7) {
                        if isScreeningSolar {
                            ProgressView().tint(WWTheme.copperInk).scaleEffect(0.85)
                        } else {
                            Image(systemName: "sun.max.fill")
                        }
                        Text(isScreeningSolar ? "Screening Rooftop Solar..." : "Screen Rooftop Solar")
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer()
                        Text(store.isOnline ? "MAPS + PV" : "OFFLINE $0")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(WWTheme.amber.opacity(0.16), in: Capsule())
                            .foregroundStyle(WWTheme.amber)
                    }
                }
                .buttonStyle(WWActionButtonStyle(variant: .outline))
                .disabled(isScreeningSolar)

                if let solar = building.solarAssessment {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("ROOFTOP SOLAR & FOOTPRINT CHECK")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(WWTheme.amber)
                            Spacer()
                            Text("\(solar.maxPanelCount) PANELS")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(WWTheme.patina)
                        }

                        TelemetryBadge(telemetry: solar.telemetry, compact: true)

                        HStack(spacing: 8) {
                            spatialMetricCell(
                                label: "ROOF FOOTPRINT",
                                value: "\(solar.roofGroundAreaSqFt.formatted()) ft²",
                                tint: WWTheme.inkPrimary
                            )
                            spatialMetricCell(
                                label: "SOLAR CAPACITY",
                                value: String(format: "%.1f kWdc", solar.systemCapacityKWdc),
                                tint: WWTheme.copperInk
                            )
                            spatialMetricCell(
                                label: "ANNUAL YIELD",
                                value: "\(Int(solar.annualEnergyAcKWh / 1000).formatted()) MWh",
                                tint: WWTheme.patina
                            )
                        }

                        Text(CloudComplianceService.sanitizeMarkdownProse(solar.siteContextSummary))
                            .font(.system(size: 11.5))
                            .foregroundStyle(WWTheme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if !solar.mapsPlaceURLs.isEmpty {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("SOURCES FROM GOOGLE MAPS")
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkTertiary)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(Array(zip(solar.mapsPlaceTitles, solar.mapsPlaceURLs).enumerated()), id: \.offset) { _, pair in
                                            if let url = URL(string: pair.1) {
                                                Link(destination: url) {
                                                    HStack(spacing: 4) {
                                                        Image(systemName: "mappin.and.ellipse")
                                                            .font(.system(size: 10))
                                                        Text(CloudComplianceService.formattedMapsChipLabel(pair.0))
                                                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                                            .lineLimit(1)
                                                        Image(systemName: "arrow.up.right")
                                                            .font(.system(size: 9))
                                                    }
                                                    .padding(.horizontal, 9)
                                                    .padding(.vertical, 5)
                                                    .background(WWTheme.patina.opacity(0.12), in: Capsule())
                                                    .foregroundStyle(WWTheme.patina)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Button {
                            WWHaptics.success()
                            store.applyBuildingDelta(buildingID: building.id) { current in
                                SolarScreeningService.upsertSolarMeasure(into: &current, assessment: solar)
                            }
                            addedSolarPV = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: (addedSolarPV || building.ashraeMeasures.contains(where: { $0.code == "ECM-PV" })) ? "checkmark.circle.fill" : "plus.circle.fill")
                                Text((addedSolarPV || building.ashraeMeasures.contains(where: { $0.code == "ECM-PV" })) ? "Added Solar PV ECM to Step 3 (ECM-PV)" : "Add Solar PV ECM to Step 3")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.84)
                            }
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.patina)))
                    }
                    .padding(11)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(WWTheme.amber.opacity(0.32), lineWidth: 0.9)
                    )
                }
            }
        }
        .sheet(isPresented: $showLiDARSheet) {
            LiDARRoomScanSheet(defaultZoneName: "Scanned Office Zone") { newZone in
                store.applyBuildingDelta(buildingID: building.id) { current in
                    current.spatialZones.append(newZone)
                    let updated = RoomPlanSpatialService.summarize(building: current)
                    current.useDetails.percentHeated = updated.percentHeated
                    current.useDetails.percentCooled = updated.percentCooled
                }
            }
        }
    }

    private func deleteSpatialZone(_ id: UUID) {
        store.applyBuildingDelta(buildingID: building.id) { current in
            current.spatialZones.removeAll { $0.id == id }
            let updated = RoomPlanSpatialService.summarize(building: current)
            current.useDetails.percentHeated = updated.percentHeated
            current.useDetails.percentCooled = updated.percentCooled
        }
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(WWTheme.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func spatialMetricCell(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(WWTheme.inkTertiary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func runGoogleMapsVerification() async {
        isVerifyingMaps = true
        mapsError = nil
        defer { isVerifyingMaps = false }
        do {
            let result = try await CloudComplianceService.verifySiteWithGoogleMaps(building: building)
            mapsResult = result
            store.lastTelemetry = result.telemetry
            WWHaptics.success()
        } catch {
            mapsError = "Google Maps grounding unavailable: \(error.localizedDescription)"
        }
    }

    private func runGeminiSpatialClassification() async {
        isClassifyingCloud = true
        defer { isClassifyingCloud = false }
        do {
            let videoURL = building.recordedVideoFilename.map { store.mediaURL(filename: $0) }
            let capturedJPEGs = building.meterScans.compactMap { scan -> Data? in
                guard let name = scan.photoFilename else { return nil }
                return store.loadMediaData(filename: name)
            }
            let snapshots = capturedJPEGs.isEmpty ? [DemoFixtures.makeLobbyHoursSignJPEG()] : capturedJPEGs
            let result = try await CloudComplianceService.classifySpatialZonesWithGemini(
                building: building,
                videoURL: videoURL,
                snapshotJPEGs: snapshots
            )
            store.applyBuildingDelta(buildingID: building.id) { current in
                current.spatialZones = result.zones
                let updated = RoomPlanSpatialService.summarize(building: current)
                current.useDetails.percentHeated = updated.percentHeated
                current.useDetails.percentCooled = updated.percentCooled
            }
            spatialStatusNote = result.summaryNote
            spatialTelemetry = result.telemetry
            store.lastTelemetry = result.telemetry
            WWHaptics.success()
        } catch {
            spatialStatusNote = "Cloud zone classification unavailable: \(error.localizedDescription)"
        }
    }

    private func runSolarScreening() async {
        isScreeningSolar = true
        defer { isScreeningSolar = false }
        let snapshot = building
        let assessment = await SolarScreeningService.screenRooftop(
            building: snapshot,
            isOnline: store.isOnline
        )
        store.applyBuildingDelta(buildingID: snapshot.id) { current in
            current.solarAssessment = assessment
        }
        addedSolarPV = (store.buildings.first(where: { $0.id == snapshot.id }) ?? snapshot)
            .ashraeMeasures
            .contains(where: { $0.code == "ECM-PV" })
        store.lastTelemetry = assessment.telemetry
        WWHaptics.success()
    }
}

// MARK: - 2. Step 2 Card: Continuous Voice Dictation, Glare Fix Banner, Live Inventory + Search Rebates & Before-You-Leave Gate

struct FieldWalkVoiceAndBeforeYouLeaveSection: View {
    @Binding var building: EBEWEBuilding
    let store: BenchmarkStore

    @State private var voiceService = VoiceDictationService()
    @State private var currentRoom: String = "Mechanical Room B1"
    @State private var captureSubmode: FieldCaptureSubmode = .handsFreeWalk
    @State private var selectedFilter: String = "All"
    @State private var showBeforeYouLeave = false
    @State private var fixingEquipment: EquipmentItem?
    @State private var customFixValue: String = ""

    @State private var selectedPlatePhotoItem: PhotosPickerItem?
    @State private var showingPlateCamera = false
    @State private var isScanningPlate = false
    @State private var showingFieldCopilot = false
    @State private var showingLiveLadder = false

    @State private var lookingUpEquipmentID: UUID?
    @State private var rebateLookupTag: String?
    @State private var rebateResult: CloudComplianceService.EquipmentRebateLookupResult?
    @State private var rebateError: String?

    private enum FieldCaptureSubmode: String, CaseIterable {
        case handsFreeWalk = "Hands-Free Walk"
        case nameplateVision = "Nameplate Vision"
    }

    private let rooms = ["Mechanical Room B1", "Roof Zone A", "Floors 1-4 Office", "Restroom 2B", "Garage Vault B2"]
    private let filters = ["All", "HVAC", "Lighting", "Water", "RCx", "Needs Fix"]

    private var openFlaggedItems: [EquipmentItem] {
        building.equipmentInventory.filter { $0.qualityFlag != nil && !$0.confirmed }
    }

    private var checklistItems: [BeforeYouLeaveItem] {
        BeforeYouLeaveEvaluator.evaluate(building: building)
    }

    private var coveredCount: Int {
        checklistItems.filter(\.isCovered).count
    }

    var body: some View {
        VStack(spacing: 14) {
            // Non-blocking Nameplate Glare / Quality Banner
            if let flagged = openFlaggedItems.first {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(WWTheme.amber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("QUICK CHECK · \(flagged.tagName.uppercased())")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(WWTheme.amber)
                        Text(flagged.qualityFlag ?? "Field unreadable due to glare")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(WWTheme.inkPrimary)
                    }
                    Spacer()
                    Button("Fix") {
                        WWHaptics.light()
                        customFixValue = flagged.qualitySuggestedValues.first ?? "460V 3-Phase"
                        fixingEquipment = flagged
                    }
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(WWTheme.brassFill, in: Capsule())
                    .foregroundStyle(WWTheme.brassInk)
                }
                .padding(12)
                .background(WWTheme.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(WWTheme.amber.opacity(0.45), lineWidth: 1)
                )
            }

            // Continuous Walk-Clock Voice Dictation & Equipment Extractor
            WWCard {
                WWSectionHeader(
                    eyebrow: "2D · HANDS-FREE FIELD WALK",
                    title: "Voice Dictation & Live Inventory",
                    systemImage: "waveform.circle.fill",
                    policyTag: voiceService.isRecording ? "VOICE \(voiceService.formattedWalkClock)" : "ON-DEVICE $0",
                    policyColor: voiceService.isRecording ? WWTheme.crimson : WWTheme.patina
                )

                // Room selector chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(rooms, id: \.self) { room in
                            Button {
                                WWHaptics.selection()
                                currentRoom = room
                            } label: {
                                Text(room)
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 32)
                                    .background(
                                        currentRoom == room ? WWTheme.copperInk.opacity(0.18) : WWTheme.surfaceSubtle,
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(
                                            currentRoom == room ? WWTheme.copperInk : WWTheme.border,
                                            lineWidth: 0.9
                                        )
                                    )
                                    .foregroundStyle(currentRoom == room ? WWTheme.copperInk : WWTheme.inkSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Compact 2-Mode Switcher (avoids button soup while uniting Voice + Nameplate Vision)
                HStack(spacing: 6) {
                    ForEach(FieldCaptureSubmode.allCases, id: \.self) { mode in
                        Button {
                            WWHaptics.selection()
                            captureSubmode = mode
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mode == .handsFreeWalk ? "waveform" : "camera.viewfinder")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(mode.rawValue)
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 34)
                            .background(
                                captureSubmode == mode ? WWTheme.patina.opacity(0.16) : WWTheme.surfaceSubtle,
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(
                                        captureSubmode == mode ? WWTheme.patina : WWTheme.border,
                                        lineWidth: 0.9
                                    )
                            )
                            .foregroundStyle(captureSubmode == mode ? WWTheme.patina : WWTheme.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if captureSubmode == .handsFreeWalk {
                    // Live transcript panel
                    VStack(alignment: .leading, spacing: 6) {
                        Text(voiceService.statusMessage)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(voiceService.isRecording ? WWTheme.crimson : WWTheme.inkTertiary)

                        Text(
                            voiceService.liveTranscript.isEmpty
                                ? "Speak naturally while walking: \"Mechanical Room B1: 150-ton Trane chiller, dual 25 HP pumps no VFD, 48 2x4 T8 troffers; Restroom 2B: 6 toilets 1.6 gpf, 4 urinals 1.0 gpf; economizer damper stuck open.\""
                                : voiceService.liveTranscript
                        )
                        .font(.system(size: 13))
                        .foregroundStyle(voiceService.liveTranscript.isEmpty ? WWTheme.inkTertiary : WWTheme.inkPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(11)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    if let err = voiceService.errorMessage {
                        Text(err)
                            .font(.system(size: 11.5))
                            .foregroundStyle(WWTheme.crimson)
                    }

                    HStack(spacing: 10) {
                        Button {
                            Task {
                                let wasRecording = voiceService.isRecording
                                await voiceService.toggleRecording()
                                if wasRecording, !voiceService.liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    commitDictation(voiceService.liveTranscript)
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: voiceService.isRecording ? "stop.circle.fill" : "mic.fill")
                                Text(voiceService.isRecording ? "Stop & Parse" : "Voice Walk")
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .copper))

                        Button {
                            WWHaptics.light()
                            let sample = "Mechanical Room B1: 150-ton Trane chiller, dual 25 HP pumps no VFD, 48 2x4 T8 troffers; Restroom 2B: 6 toilets 1.6 gpf, 4 urinals 1.0 gpf; RTU-2 economizer damper stuck open and belt worn."
                            voiceService.liveTranscript = sample
                            commitDictation(sample)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "text.bubble.fill")
                                Text("Sample Dictation")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .outline))
                    }

                    Button {
                        WWHaptics.medium()
                        voiceService.stopRecording()
                        showingLiveLadder = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                            Text("Live Ladder Mode (Gemini Live)")
                                .lineLimit(1)
                                .minimumScaleFactor(0.84)
                            Spacer()
                            Text(store.isOnline ? "ONLY_IN_CLOUD" : "OFFLINE")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    (store.isOnline ? Color.white : WWTheme.amber).opacity(0.18),
                                    in: Capsule()
                                )
                                .foregroundStyle(store.isOnline ? Color.white.opacity(0.94) : WWTheme.amber)
                        }
                    }
                    .buttonStyle(WWActionButtonStyle(variant: store.isOnline ? .primary(WWTheme.cobaltSolid) : .outline))
                    .disabled(!store.isOnline)

                    if !store.isOnline {
                        Text("Offline or Wi-Fi-Only hold active: Live Ladder WebSocket requires cloud connectivity, so use $0 offline Voice Walk above.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(WWTheme.amber)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            Button {
                                WWHaptics.light()
                                Task {
                                    isScanningPlate = true
                                    await store.captureEquipmentPlate(
                                        buildingID: building.id,
                                        imageData: DemoFixtures.makeChillerPlateJPEG(),
                                        roomOrZone: currentRoom,
                                        walkTimestamp: voiceService.elapsedSeconds > 0 ? voiceService.formattedWalkClock : "00:11"
                                    )
                                    isScanningPlate = false
                                }
                            } label: {
                                Label("Sample Chiller Plate", systemImage: "snowflake")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.82)
                            }
                            .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.patina)))
                            .disabled(isScanningPlate)

                            Button {
                                WWHaptics.light()
                                Task {
                                    isScanningPlate = true
                                    await store.captureEquipmentPlate(
                                        buildingID: building.id,
                                        imageData: DemoFixtures.makeGlaredRTUPlateJPEG(),
                                        roomOrZone: "Roof Zone A",
                                        walkTimestamp: voiceService.elapsedSeconds > 0 ? voiceService.formattedWalkClock : "00:14"
                                    )
                                    isScanningPlate = false
                                }
                            } label: {
                                Label("Glared RTU Plate", systemImage: "sun.max.trianglebadge.exclamationmark.fill")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.82)
                            }
                            .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.amber)))
                            .disabled(isScanningPlate)
                        }

                        HStack(spacing: 8) {
                            PhotosPicker(selection: $selectedPlatePhotoItem, matching: .images) {
                                HStack(spacing: 6) {
                                    Image(systemName: "photo.on.rectangle")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("Pick Plate")
                                        .font(.system(size: 13.5, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 44)
                                .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(WWTheme.border, lineWidth: 1)
                                )
                                .foregroundStyle(WWTheme.inkPrimary)
                            }

                            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                Button {
                                    WWHaptics.light()
                                    showingPlateCamera = true
                                } label: {
                                    Label("Scan Plate", systemImage: "camera.viewfinder")
                                        .lineLimit(1)
                                }
                                .buttonStyle(WWActionButtonStyle(variant: .copper))
                                .disabled(isScanningPlate)
                            }
                        }

                        if isScanningPlate {
                            HStack(spacing: 10) {
                                ProgressView().tint(WWTheme.patina)
                                Text("Scanning equipment nameplate (Vision OCR + Hybrid AI)...")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(WWTheme.inkSecondary)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(WWTheme.patina.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }

                // Recent Voice Timeline Log
                if !building.voiceTimelineNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("LOGGED VOICE TIMELINE (\(building.voiceTimelineNotes.count))")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(WWTheme.inkTertiary)
                        ForEach(building.voiceTimelineNotes.prefix(3)) { note in
                            HStack(alignment: .top, spacing: 8) {
                                Text(note.walkTimestamp)
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.copperInk)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(note.roomOrZone)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                    Text(note.transcript)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                        .lineLimit(2)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(8)
                            .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                    }
                }

                // Filterable Live Equipment, Water & RCx Inventory
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(filters, id: \.self) { f in
                            Button {
                                selectedFilter = f
                            } label: {
                                Text(f)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 30)
                                    .background(selectedFilter == f ? WWTheme.patina.opacity(0.18) : WWTheme.surfaceSubtle, in: Capsule())
                                    .foregroundStyle(selectedFilter == f ? WWTheme.patina : WWTheme.inkSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(spacing: 7) {
                    if selectedFilter == "All" || selectedFilter == "HVAC" || selectedFilter == "Lighting" || selectedFilter == "Needs Fix" {
                        ForEach(filteredEquipment) { eq in
                            HStack(spacing: 10) {
                                Image(systemName: eq.category.systemImage)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(eq.confirmed ? WWTheme.patina : WWTheme.amber)
                                    .frame(width: 28, height: 28)
                                    .background((eq.confirmed ? WWTheme.patina : WWTheme.amber).opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text("\(eq.tagName) · \(eq.manufacturer)")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(WWTheme.inkPrimary)
                                        if eq.captureStatus != .done {
                                            Text("QUEUED")
                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(WWTheme.brassFill, in: Capsule())
                                                .foregroundStyle(WWTheme.brassInk)
                                        } else if eq.telemetry.upgradedFromLocal {
                                            Text("CLOUD UPGRADED")
                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(WWTheme.silver.opacity(0.18), in: Capsule())
                                                .foregroundStyle(WWTheme.silver)
                                        }
                                    }
                                    Text("\(eq.roomOrZone) · \(eq.capacityLabel) · \(eq.voltagePhase)")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                }
                                Spacer()
                                HStack(spacing: 6) {
                                    if store.isOnline {
                                        Button {
                                            Task { await runSpecAndRebateLookup(for: eq) }
                                        } label: {
                                            if lookingUpEquipmentID == eq.id {
                                                ProgressView().scaleEffect(0.7)
                                                    .frame(width: 28, height: 28)
                                            } else {
                                                Image(systemName: "magnifyingglass.circle.fill")
                                                    .font(.system(size: 18))
                                                    .foregroundStyle(WWTheme.copperInk)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(lookingUpEquipmentID != nil)
                                        .accessibilityLabel("Look up specs and LADWP rebates for \(eq.tagName)")
                                    }

                                    if eq.qualityFlag != nil && !eq.confirmed {
                                        Button("Fix") {
                                            customFixValue = eq.qualitySuggestedValues.first ?? "460V 3-Phase"
                                            fixingEquipment = eq
                                        }
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(WWTheme.brassFill, in: Capsule())
                                        .foregroundStyle(WWTheme.brassInk)
                                    } else {
                                        Text(eq.walkTimestamp)
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(WWTheme.inkTertiary)
                                    }
                                }
                            }
                            .padding(9)
                            .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }

                    if selectedFilter == "All" || selectedFilter == "Water" {
                        ForEach(building.waterFixtures) { wf in
                            HStack(spacing: 10) {
                                Image(systemName: "drop.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(WWTheme.copperInk)
                                    .frame(width: 28, height: 28)
                                    .background(WWTheme.copperInk.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(wf.kind.displayName) x\(wf.quantity) · \(String(format: "%.1f", wf.flowRateValue)) \(wf.flowRateUnit)")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                    Text("\(wf.roomOrZone) · \(wf.sourceNote)")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                }
                                Spacer()
                                Text("WATER")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.copperInk)
                            }
                            .padding(9)
                            .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }

                    if selectedFilter == "All" || selectedFilter == "RCx" {
                        ForEach(building.rcxFindings) { rcx in
                            HStack(spacing: 10) {
                                Image(systemName: "wrench.and.screwdriver.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(WWTheme.amber)
                                    .frame(width: 28, height: 28)
                                    .background(WWTheme.amber.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rcx.title)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                    Text("\(rcx.roomOrZone) · \(rcx.observation)")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                        .lineLimit(2)
                                }
                                Spacer()
                                Text(rcx.walkTimestamp)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(WWTheme.amber)
                            }
                            .padding(9)
                            .background(WWTheme.amber.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }

                // Live Google Search Grounded Spec & LADWP/SoCalGas Rebate Drawer
                if let rebateResult, let tag = rebateLookupTag {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("LIVE SPEC & REBATE SEARCH · \(tag.uppercased())")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(WWTheme.copperInk)
                            Spacer()
                            Button("Dismiss") {
                                self.rebateResult = nil
                                self.rebateLookupTag = nil
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(WWTheme.inkTertiary)
                        }
                        TelemetryBadge(telemetry: rebateResult.telemetry)
                        Text(CloudComplianceService.sanitizeMarkdownProse(rebateResult.summary))
                            .font(.system(size: 12.5))
                            .foregroundStyle(WWTheme.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let entryHTML = rebateResult.searchEntryPointHTML, !entryHTML.isEmpty {
                            SearchSuggestionsWebView(renderedHTML: entryHTML)
                                .frame(height: 54)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        if !rebateResult.sources.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(rebateResult.sources.prefix(5)) { source in
                                        if let url = source.url {
                                            Link(destination: url) {
                                                HStack(spacing: 4) {
                                                    Image(systemName: "safari")
                                                        .font(.system(size: 10))
                                                    Text(source.title)
                                                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                                        .lineLimit(1)
                                                    Image(systemName: "arrow.up.right")
                                                        .font(.system(size: 9))
                                                }
                                                .padding(.horizontal, 9)
                                                .padding(.vertical, 5)
                                                .background(WWTheme.copperInk.opacity(0.12), in: Capsule())
                                                .foregroundStyle(WWTheme.copperInk)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(10)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(WWTheme.copperInk.opacity(0.32), lineWidth: 0.9)
                    )
                } else if let rebateError {
                    Text(rebateError)
                        .font(.system(size: 11.5))
                        .foregroundStyle(WWTheme.amber)
                }
            }

            // Before-You-Leave 12-Point LA EBEWE A/RCx Completeness Gate
            WWCard {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        showBeforeYouLeave.toggle()
                    }
                } label: {
                    HStack {
                        WWSectionHeader(
                            eyebrow: "2E · BEFORE YOU LEAVE · A/RCx GATE",
                            title: "Site Completeness (\(coveredCount)/\(checklistItems.count))",
                            systemImage: "checklist.checked",
                            policyTag: coveredCount == checklistItems.count ? "READY" : "\(checklistItems.count - coveredCount) NEEDED",
                            policyColor: coveredCount == checklistItems.count ? WWTheme.patina : WWTheme.amber
                        )
                        Image(systemName: showBeforeYouLeave ? "chevron.up" : "chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(WWTheme.inkTertiary)
                    }
                }
                .buttonStyle(.plain)

                ProgressView(value: Double(coveredCount), total: Double(max(1, checklistItems.count)))
                    .tint(coveredCount == checklistItems.count ? WWTheme.patina : WWTheme.copperInk)

                Button {
                    WWHaptics.light()
                    showingFieldCopilot = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "wrench.and.screwdriver.fill")
                        Text("Ask Field Copilot (Hybrid Tools)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)
                        Spacer()
                        Text("STREAM")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(WWTheme.patina.opacity(0.16), in: Capsule())
                            .foregroundStyle(WWTheme.patina)
                    }
                }
                .buttonStyle(WWActionButtonStyle(variant: .outline))

                if showBeforeYouLeave {
                    VStack(spacing: 6) {
                        ForEach(checklistItems) { item in
                            HStack(spacing: 9) {
                                Image(systemName: item.isCovered ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                    .foregroundStyle(item.isCovered ? WWTheme.patina : WWTheme.amber)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("[\(item.track)] \(item.title)")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                    Text(item.detail)
                                        .font(.system(size: 11))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                }
                                Spacer()
                                Text(item.countLabel)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(item.isCovered ? WWTheme.patina : WWTheme.amber)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .onDisappear {
            voiceService.stopRecording()
        }
        .onChange(of: selectedPlatePhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    isScanningPlate = true
                    await store.captureEquipmentPlate(
                        buildingID: building.id,
                        imageData: data,
                        roomOrZone: currentRoom,
                        walkTimestamp: voiceService.elapsedSeconds > 0 ? voiceService.formattedWalkClock : "00:12"
                    )
                    isScanningPlate = false
                }
                selectedPlatePhotoItem = nil
            }
        }
        .sheet(isPresented: $showingPlateCamera) {
            EquipmentPlateCameraSheet { imageData in
                Task {
                    isScanningPlate = true
                    await store.captureEquipmentPlate(
                        buildingID: building.id,
                        imageData: imageData,
                        roomOrZone: currentRoom,
                        walkTimestamp: voiceService.elapsedSeconds > 0 ? voiceService.formattedWalkClock : "00:12"
                    )
                    isScanningPlate = false
                }
                selectedPlatePhotoItem = nil
            }
        }
        .sheet(isPresented: $showingFieldCopilot) {
            FieldCopilotSheet(building: building, store: store)
        }
        .fullScreenCover(isPresented: $showingLiveLadder) {
            LiveLadderSheet(
                buildingID: building.id,
                store: store,
                initialRoom: currentRoom,
                rooms: rooms
            )
        }
        .sheet(item: $fixingEquipment) { item in
            NavigationStack {
                VStack(alignment: .leading, spacing: 16) {
                    Text("QUICK CHECK · \(item.tagName.uppercased())")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(WWTheme.amber)
                    Text("Confirm Unreadable Nameplate Field")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(WWTheme.inkPrimary)
                    Text(item.qualityFlag ?? "Glare obscured voltage on plate. Pick a match or enter manually.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(WWTheme.inkSecondary)

                    VStack(spacing: 8) {
                        ForEach(item.qualitySuggestedValues, id: \.self) { option in
                            Button {
                                customFixValue = option
                            } label: {
                                HStack {
                                    Image(systemName: customFixValue == option ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(customFixValue == option ? WWTheme.patina : WWTheme.inkTertiary)
                                    Text(option)
                                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                    Spacer()
                                }
                                .padding(12)
                                .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    WWFieldContainer(label: "Voltage / Phase Value") {
                        TextField("460V 3-Phase", text: $customFixValue)
                            .font(.system(size: 15, weight: .semibold, design: .monospaced))
                            .autocorrectionDisabled(true)
                    }

                    Spacer()

                    Button {
                        let resolvedValue = customFixValue.isEmpty ? "460V 3-Phase" : customFixValue
                        store.applyBuildingDelta(buildingID: building.id) { current in
                            if let idx = current.equipmentInventory.firstIndex(where: { $0.id == item.id }) {
                                current.equipmentInventory[idx].voltagePhase = resolvedValue
                                current.equipmentInventory[idx].qualityFlag = nil
                                current.equipmentInventory[idx].confirmed = true
                            }
                        }
                        WWHaptics.success()
                        fixingEquipment = nil
                    } label: {
                        Text("Confirm & Clear Flag")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .copper))
                }
                .padding(20)
                .background(WWTheme.canvas.ignoresSafeArea())
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { fixingEquipment = nil }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private var filteredEquipment: [EquipmentItem] {
        switch selectedFilter {
        case "HVAC":
            return building.equipmentInventory.filter { [.rooftopUnit, .chiller, .boiler, .splitHeatPump, .fanPumpMotor, .waterHeater, .bmsControls].contains($0.category) }
        case "Lighting":
            return building.equipmentInventory.filter { $0.category == .lightingFixture }
        case "Needs Fix":
            return openFlaggedItems
        default:
            return building.equipmentInventory
        }
    }

    private func runSpecAndRebateLookup(for equipment: EquipmentItem) async {
        lookingUpEquipmentID = equipment.id
        rebateError = nil
        defer { lookingUpEquipmentID = nil }
        do {
            let result = try await CloudComplianceService.lookupEquipmentSpecsAndRebates(
                equipment: equipment,
                building: building
            )
            rebateLookupTag = equipment.tagName
            rebateResult = result
            store.lastTelemetry = result.telemetry
            WWHaptics.success()
        } catch {
            rebateError = "Spec & rebate search failed: \(error.localizedDescription)"
        }
    }

    private func commitDictation(_ text: String) {
        let parsed = VoiceDictationService.parseDictationOffline(
            transcript: text,
            roomOrZone: currentRoom,
            walkTimestamp: voiceService.elapsedSeconds > 0 ? voiceService.formattedWalkClock : "00:09"
        )
        store.applyBuildingDelta(buildingID: building.id) { current in
            current.voiceTimelineNotes.insert(parsed.note, at: 0)
            for eq in parsed.equipment where !current.equipmentInventory.contains(where: { $0.tagName == eq.tagName && $0.roomOrZone == eq.roomOrZone }) {
                current.equipmentInventory.append(eq)
            }
            for wf in parsed.fixtures where !current.waterFixtures.contains(where: { $0.kind == wf.kind && $0.roomOrZone == wf.roomOrZone }) {
                current.waterFixtures.append(wf)
            }
            for r in parsed.rcx where !current.rcxFindings.contains(where: { $0.title == r.title }) {
                current.rcxFindings.append(r)
            }
        }
        WWHaptics.success()
    }
}

// MARK: - 3. Step 3 Card: ASHRAE Std 211 End-Use Reconciliation (90-100%) + ECM & Python Math Verification

struct ASHRAE211ReconciliationAndECMCard: View {
    @Binding var building: EBEWEBuilding
    let store: BenchmarkStore

    @State private var isSynthesizingECMs = false
    @State private var ecmTelemetry: InferenceTelemetry?
    @State private var ecmNote: String?
    @State private var ecmThoughtSummary: String?

    @State private var isVerifyingPython = false
    @State private var pythonVerification: CloudComplianceService.PythonMathVerificationResult?
    @State private var showReasoningDrawer = false

    private var baseline: ASHRAE211BaselineReport {
        ASHRAE211Engine.computeBaseline(for: building)
    }

    private var measures: [ASHRAEConservationMeasure] {
        building.ashraeMeasures.isEmpty
            ? ASHRAE211Engine.generateDeterministicMeasures(for: building, baseline: baseline)
            : building.ashraeMeasures
    }

    var body: some View {
        VStack(spacing: 14) {
            WWCard {
                WWSectionHeader(
                    eyebrow: "04 · ASHRAE STD 211 · ON-DEVICE MATH",
                    title: "End-Use Balance & EUI Metrics",
                    systemImage: "chart.bar.doc.horizontal.fill",
                    policyTag: baseline.hasBilledData
                        ? String(format: "%.1f%% BALANCED", baseline.reconciliationPercent)
                        : "AWAITING BILLS",
                    policyColor: baseline.passesASHRAE211Balance ? WWTheme.patina : WWTheme.amber
                )

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    kpiCell("SITE EUI", String(format: "%.1f", baseline.siteEUI), "kBtu/ft²", WWTheme.copperInk)
                    kpiCell("SOURCE EUI", String(format: "%.1f", baseline.sourceEUI), "kBtu/ft²", WWTheme.inkPrimary)
                    kpiCell("ECI", String(format: "$%.2f", baseline.energyCostIndexUSDPerSqFt), "per ft²/yr", WWTheme.inkPrimary)
                    kpiCell("WUI", String(format: "%.1f", baseline.waterUseIntensityGalPerSqFt), "gal/ft²/yr", WWTheme.patina)
                    kpiCell("GHGI", String(format: "%.0f", baseline.annualMTCO2e), "MTCO2e/yr", WWTheme.amber)
                    kpiCell("LPD", String(format: "%.2f", baseline.lightingPowerDensityWPerSqFt), "W/ft² (T24: 0.65)", WWTheme.copperInk)
                }

                VStack(spacing: 7) {
                    ForEach(baseline.endUseSlices) { slice in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(slice.label)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Spacer()
                                Text(String(format: "%.0f%% · %@", slice.sharePercent, slice.fuelLabel))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkSecondary)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(WWTheme.surfaceSubtle)
                                    Capsule()
                                        .fill(slice.fuelLabel == "Natural Gas" ? WWTheme.amber : WWTheme.patina)
                                        .frame(width: max(6, geo.size.width * min(1.0, slice.sharePercent / 45.0)))
                                }
                            }
                            .frame(height: 6)
                        }
                    }
                }
                .padding(.top, 4)
            }

            WWCard {
                WWSectionHeader(
                    eyebrow: "05 · ASHRAE LEVEL II + GUIDELINE 0.2",
                    title: "ECM & RCx Financial Schedule",
                    systemImage: "dollarsign.arrow.circlepath",
                    policyTag: "\(measures.count) MEASURES",
                    policyColor: WWTheme.patina
                )

                let totalSavings = measures.reduce(0.0) { $0 + $1.annualCostSavingsUSD }
                let totalCapex = measures.reduce(0.0) { $0 + $1.estimatedCapexUSD }
                let blendedPayback = totalCapex / max(1, totalSavings)
                let totalCO2 = measures.reduce(0.0) { $0 + $1.annualMTCO2eReduction }

                HStack(spacing: 8) {
                    kpiCell("ANNUAL SAVINGS", "$\(Int(totalSavings).formatted())", "per year", WWTheme.patina)
                    kpiCell("EST. CAPEX", "$\(Int(totalCapex).formatted())", "before rebates", WWTheme.inkPrimary)
                    kpiCell("PAYBACK / GHG", String(format: "%.1f yr", blendedPayback), String(format: "-%.0f MTCO2e", totalCO2), WWTheme.copperInk)
                }

                VStack(spacing: 8) {
                    ForEach(measures) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(m.code) · \(m.track.displayName.uppercased())")
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(m.track == .rcxNoLowCost ? WWTheme.amber : WWTheme.patina)
                                Spacer()
                                Text(String(format: "$%@/yr · %.1f yr payback", Int(m.annualCostSavingsUSD).formatted(), m.simplePaybackYears))
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.copperInk)
                            }
                            Text(m.title)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(WWTheme.inkPrimary)
                            Text(m.proposedAction)
                                .font(.system(size: 12))
                                .foregroundStyle(WWTheme.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Interactive effect: \(m.interactiveEffectNote)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(WWTheme.inkTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }

                if let telemetry = ecmTelemetry {
                    TelemetryBadge(telemetry: telemetry)
                }
                if let ecmNote {
                    Text(ecmNote)
                        .font(.system(size: 11.5))
                        .foregroundStyle(WWTheme.inkSecondary)
                }

                // Collapsible Python-Verified Math & PE Reasoning Drawer
                if pythonVerification != nil || ecmThoughtSummary != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                showReasoningDrawer.toggle()
                            }
                        } label: {
                            HStack {
                                Image(systemName: "terminal.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(WWTheme.patina)
                                Text("Python-Verified Math & PE Reasoning")
                                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Spacer()
                                Image(systemName: showReasoningDrawer ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(WWTheme.inkTertiary)
                            }
                        }
                        .buttonStyle(.plain)

                        if let pv = pythonVerification {
                            TelemetryBadge(telemetry: pv.telemetry)
                            Text(CloudComplianceService.sanitizeMarkdownProse(pv.summary))
                                .font(.system(size: 12.5))
                                .foregroundStyle(WWTheme.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if showReasoningDrawer {
                            if let output = pythonVerification?.pythonOutput, !output.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("PYTHON SANDBOX OUTPUT")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(WWTheme.patina)
                                    ScrollView(.horizontal, showsIndicators: true) {
                                        Text(output)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(WWTheme.inkPrimary)
                                            .textSelection(.enabled)
                                    }
                                }
                                .padding(8)
                                .background(WWTheme.canvas, in: RoundedRectangle(cornerRadius: 8))
                            }

                            if let code = pythonVerification?.pythonCode, !code.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("EXECUTED PYTHON SCRIPT")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(WWTheme.inkTertiary)
                                    ScrollView(.horizontal, showsIndicators: true) {
                                        Text(code)
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(WWTheme.inkSecondary)
                                            .textSelection(.enabled)
                                    }
                                }
                                .padding(8)
                                .background(WWTheme.canvas, in: RoundedRectangle(cornerRadius: 8))
                            }

                            let thoughts = pythonVerification?.thoughtSummary ?? ecmThoughtSummary
                            if let thoughts, !thoughts.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("GEMINI 4 PE THOUGHT SUMMARY (THINKING HIGH)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(WWTheme.copperInk)
                                    Text(CloudComplianceService.sanitizeMarkdownProse(thoughts))
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(8)
                                .background(WWTheme.canvas, in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                    .padding(10)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(WWTheme.patina.opacity(0.32), lineWidth: 0.9)
                    )
                }

                VStack(spacing: 8) {
                    Button {
                        Task { await synthesizeCloudECMs() }
                    } label: {
                        HStack(spacing: 8) {
                            if isSynthesizingECMs {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(isSynthesizingECMs ? "Synthesizing ASHRAE Level II ECMs..." : "Synthesize ECMs (\(RemoteConfigService.shared.cloudModelName))")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .copper))
                    .disabled(isSynthesizingECMs || !store.isOnline)

                    Button {
                        Task { await runPythonMathVerification() }
                    } label: {
                        HStack(spacing: 8) {
                            if isVerifyingPython {
                                ProgressView().tint(WWTheme.copperInk).scaleEffect(0.85)
                            } else {
                                Image(systemName: "terminal")
                            }
                            Text(isVerifyingPython ? "Running Python Sandbox Audit..." : "Verify Math with Python Sandbox")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 42)
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .outline))
                    .disabled(isVerifyingPython || !store.isOnline)
                }
            }
        }
    }

    private func kpiCell(_ label: String, _ value: String, _ sub: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(WWTheme.inkTertiary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(sub)
                .font(.system(size: 10))
                .foregroundStyle(WWTheme.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func synthesizeCloudECMs() async {
        isSynthesizingECMs = true
        defer { isSynthesizingECMs = false }
        do {
            let snapshot = building
            let result = try await CloudComplianceService.synthesizeASHRAE211ECMsWithGemini(
                building: snapshot,
                baseline: baseline
            )
            store.applyBuildingDelta(buildingID: snapshot.id) { current in
                let existingPV = current.ashraeMeasures.first(where: { $0.code == "ECM-PV" })
                var updatedMeasures = result.measures
                if let existingPV, !updatedMeasures.contains(where: { $0.code == "ECM-PV" }) {
                    updatedMeasures.append(existingPV)
                }
                current.ashraeMeasures = updatedMeasures
            }
            ecmTelemetry = result.telemetry
            ecmThoughtSummary = result.thoughtSummary
            ecmNote = "Generated \(result.measures.count) ASHRAE Level II measures grounded in real utility tariffs and field captures."
            store.lastTelemetry = result.telemetry
            WWHaptics.success()
        } catch {
            ecmNote = "Cloud synthesis skipped (using deterministic ASHRAE 211 engine): \(error.localizedDescription)"
        }
    }

    private func runPythonMathVerification() async {
        isVerifyingPython = true
        defer { isVerifyingPython = false }
        do {
            let result = try await CloudComplianceService.verifyASHRAEMathWithPython(
                building: building,
                baseline: baseline,
                measures: measures
            )
            pythonVerification = result
            showReasoningDrawer = true
            store.lastTelemetry = result.telemetry
            WWHaptics.success()
        } catch {
            ecmNote = "Python sandbox audit unavailable: \(error.localizedDescription)"
        }
    }
}

// MARK: - 4. In-App 3-Page PDF Dossier Quick-Look Viewer (PDFKit)

struct PDFDossierPreviewSheet: View {
    let pdfData: Data
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PDFKitView(data: pdfData)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}

private struct PDFKitView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = PDFDocument(data: data)
        return view
    }

        func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document?.dataRepresentation() != data {
            uiView.document = PDFDocument(data: data)
        }
    }
}

private struct EquipmentPlateCameraSheet: UIViewControllerRepresentable {
    let onCapture: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: EquipmentPlateCameraSheet

        init(parent: EquipmentPlateCameraSheet) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage,
               let data = image.jpegData(compressionQuality: 0.85)
            {
                parent.onCapture(data)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

private struct FieldCopilotSheet: View {
    let building: EBEWEBuilding
    let store: BenchmarkStore

    @Environment(\.dismiss) private var dismiss
    @State private var routingMode: EBEWERoutingMode = .preferOnDevice
    @State private var question: String = "Can I leave the site yet?"
    @State private var streamedAnswer: String = ""
    @State private var invokedTools: [String] = []
    @State private var replyTelemetry: InferenceTelemetry?
    @State private var tokenCount: Int?
    @State private var isStreaming = false
    @FocusState private var isQuestionFocused: Bool

    private let quickPrompts = [
        "Can I leave the site yet?",
        "Why is DQC failing and what is the fine?",
        "Summarize Site EUI and top RCx savings.",
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    WWCard {
                        WWSectionHeader(
                            eyebrow: "FOUNDATIONMODELS.TOOL + GEMINI ADAPTER",
                            title: "Hybrid Field Audit Copilot",
                            systemImage: "sparkles.rectangle.stack.fill",
                            policyTag: routingMode == .preferOnDevice ? "PREFER_ON_DEVICE $0" : "PREFER_IN_CLOUD",
                            policyColor: routingMode == .preferOnDevice ? WWTheme.patina : WWTheme.silver
                        )

                        Text("Runs the exact same Swift FoundationModels.Tool definitions on Apple SystemLanguageModel ($0 offline) or Firebase AI Logic geminiLanguageModel in the cloud.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(WWTheme.inkSecondary)

                        HStack(spacing: 8) {
                            modePill("Prefer On-Device ($0)", mode: .preferOnDevice, tint: WWTheme.patina)
                            modePill("Prefer Cloud (Gemini)", mode: .preferInCloud, tint: WWTheme.silver)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(quickPrompts, id: \.self) { prompt in
                                    Button(prompt) {
                                        WWHaptics.selection()
                                        question = prompt
                                        Task { await runAsk(prompt) }
                                    }
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(WWTheme.surfaceSubtle, in: Capsule())
                                    .overlay(Capsule().strokeBorder(WWTheme.border, lineWidth: 0.9))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                    .buttonStyle(.plain)
                                    .disabled(isStreaming)
                                }
                            }
                        }

                        WWFieldContainer(label: "Auditor Question") {
                            TextField("Ask about site checks, DQC, or EUI...", text: $question, axis: .vertical)
                                .font(.system(size: 13.5))
                                .lineLimit(1...3)
                                .focused($isQuestionFocused)
                        }

                        Button {
                            isQuestionFocused = false
                            Task { await runAsk(question) }
                        } label: {
                            HStack(spacing: 8) {
                                if isStreaming {
                                    ProgressView().tint(.white).scaleEffect(0.85)
                                } else {
                                    Image(systemName: "paperplane.fill")
                                }
                                Text(isStreaming ? "Streaming Hybrid Tool Response..." : "Ask Field Copilot")
                            }
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .copper))
                        .disabled(isStreaming || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if !streamedAnswer.isEmpty || !invokedTools.isEmpty || replyTelemetry != nil {
                        WWCard {
                            if let telemetry = replyTelemetry {
                                TelemetryBadge(telemetry: telemetry)
                            }

                            if !invokedTools.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(invokedTools, id: \.self) { toolName in
                                            WWStatusPill(
                                                text: "Tool: \(toolName)",
                                                systemImage: "hammer.fill",
                                                color: WWTheme.patina
                                            )
                                        }
                                        if let tokenCount {
                                            WWStatusPill(
                                                text: "\(tokenCount) tok",
                                                systemImage: "number",
                                                color: WWTheme.silver
                                            )
                                        }
                                    }
                                }
                            }

                            Text(streamedAnswer)
                                .font(.system(size: 13.5))
                                .foregroundStyle(WWTheme.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(WWTheme.canvas.ignoresSafeArea())
            .navigationTitle("Field Copilot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func modePill(_ title: String, mode: EBEWERoutingMode, tint: Color) -> some View {
        Button {
            WWHaptics.selection()
            routingMode = mode
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(minHeight: 36)
                .background(routingMode == mode ? tint.opacity(0.16) : WWTheme.surfaceSubtle, in: Capsule())
                .overlay(Capsule().strokeBorder(routingMode == mode ? tint : WWTheme.border, lineWidth: 0.9))
                .foregroundStyle(routingMode == mode ? tint : WWTheme.inkSecondary)
        }
        .buttonStyle(.plain)
    }

    private func runAsk(_ prompt: String) async {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isStreaming = true
        streamedAnswer = ""
        invokedTools = []
        replyTelemetry = nil
        tokenCount = nil

        let reply = await HybridFieldCopilot.streamAnswer(
            question: trimmed,
            building: building,
            queuedCount: store.totalQueuedItemsCount,
            routingMode: routingMode,
            isOnline: store.isOnline
        ) { partialText, toolsUsed in
            streamedAnswer = partialText
            invokedTools = toolsUsed
        }

        streamedAnswer = reply.text
        invokedTools = reply.invokedTools
        tokenCount = reply.tokenCount
        replyTelemetry = reply.telemetry
        store.lastTelemetry = reply.telemetry
        isStreaming = false
        WWHaptics.success()
    }
}

/// Renders Google Search Grounding's required SearchEntryPoint HTML/CSS chip safely inside WKWebView
/// and opens tapped search links externally in Safari.
private struct SearchSuggestionsWebView: UIViewRepresentable {
    let renderedHTML: String

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = true
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        guard context.coordinator.lastLoadedHTML != renderedHTML else { return }
        context.coordinator.lastLoadedHTML = renderedHTML
        let wrapped = """
        <!doctype html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
        <style>body{margin:0;padding:4px 0;background:transparent;overflow-x:auto;overflow-y:hidden;}</style>
        </head>
        <body>\(renderedHTML)</body>
        </html>
        """
        uiView.loadHTMLString(wrapped, baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastLoadedHTML: String?

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url
            {
                let scheme = url.scheme?.lowercased()
                if scheme == "https" || scheme == "http" {
                    UIApplication.shared.open(url)
                }
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
