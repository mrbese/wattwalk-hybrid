import PDFKit
import SwiftUI

// MARK: - 1. Step 1 Card: LAMC Phase II Due Date + Proportional Conditioned Area & LiDAR/Gemini Spatial Bar

struct PhaseIIDueDateAndSpatialBarCard: View {
    @Binding var building: EBEWEBuilding
    let store: BenchmarkStore

    @State private var showLiDARSheet = false
    @State private var isClassifyingCloud = false
    @State private var spatialStatusNote: String?
    @State private var spatialTelemetry: InferenceTelemetry?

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
                        eyebrow: "LAMC TABLE 91.9708.2",
                        title: "Phase II A/RCx 5-Year Cycle",
                        systemImage: "calendar.badge.clock",
                        policyTag: due.isUrgentCycle ? "DUE \(due.dueDateLabel.uppercased())" : due.dueDateLabel.uppercased(),
                        policyColor: due.isUrgentCycle ? WWTheme.amber : WWTheme.patina
                    )

                    Text("Building ID \(building.normalizedBuildingID) ends in \(due.lastDigit). LA EBEWE Phase II (ASHRAE Level II Energy + Water Audit & Guideline 0.2 RCx, $193.98 LADBS fee) is due \(due.dueDateLabel).")
                        .font(.system(size: 13))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            WWCard {
                WWSectionHeader(
                    eyebrow: "HYBRID SPATIAL · LIDAR + GEMINI 4",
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
                        legendDot(color: WWTheme.patina, text: "Conditioned \(summary.heatedAndCooledSqFt.formatted()) ft²")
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

                // Zone provenance list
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
                            Text("\(zone.areaSqFt.formatted()) ft²")
                                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(WWTheme.inkPrimary)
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
            }
        }
        .sheet(isPresented: $showLiDARSheet) {
            LiDARRoomScanSheet(defaultZoneName: "Scanned Office Zone") { newZone in
                building.spatialZones.append(newZone)
                let updated = RoomPlanSpatialService.summarize(building: building)
                building.useDetails.percentHeated = updated.percentHeated
                building.useDetails.percentCooled = updated.percentCooled
                store.updateBuilding(building)
            }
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

    private func runGeminiSpatialClassification() async {
        isClassifyingCloud = true
        defer { isClassifyingCloud = false }
        do {
            let videoURL = building.recordedVideoFilename.map { store.mediaURL(filename: $0) }
            let result = try await CloudComplianceService.classifySpatialZonesWithGemini(
                building: building,
                videoURL: videoURL,
                snapshotJPEGs: [DemoFixtures.makeLobbyHoursSignJPEG()]
            )
            building.spatialZones = result.zones
            let updated = RoomPlanSpatialService.summarize(building: building)
            building.useDetails.percentHeated = updated.percentHeated
            building.useDetails.percentCooled = updated.percentCooled
            spatialStatusNote = result.summaryNote
            spatialTelemetry = result.telemetry
            store.updateBuilding(building)
            WWHaptics.success()
        } catch {
            spatialStatusNote = "Cloud zone classification unavailable: \(error.localizedDescription)"
        }
    }
}

// MARK: - 2. Step 2 Card: Continuous Voice Dictation, Glare Fix Banner, Live Inventory & Before-You-Leave Gate

struct FieldWalkVoiceAndBeforeYouLeaveSection: View {
    @Binding var building: EBEWEBuilding
    let store: BenchmarkStore

    @State private var voiceService = VoiceDictationService()
    @State private var currentRoom: String = "Mechanical Room B1"
    @State private var selectedFilter: String = "All"
    @State private var showBeforeYouLeave = false
    @State private var fixingEquipment: EquipmentItem?
    @State private var customFixValue: String = ""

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
            // Non-blocking Nameplate Glare / Quality Banner (from Wattwalk Capture UX)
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
                    .background(WWTheme.amber, in: Capsule())
                    .foregroundStyle(.white)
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
                                    Text("\(eq.tagName) · \(eq.manufacturer)")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                    Text("\(eq.roomOrZone) · \(eq.capacityLabel) · \(eq.voltagePhase)")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                }
                                Spacer()
                                if eq.qualityFlag != nil && !eq.confirmed {
                                    Button("Fix") {
                                        customFixValue = eq.qualitySuggestedValues.first ?? "460V 3-Phase"
                                        fixingEquipment = eq
                                    }
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(WWTheme.amber, in: Capsule())
                                    .foregroundStyle(.white)
                                } else {
                                    Text(eq.walkTimestamp)
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(WWTheme.inkTertiary)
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
                            eyebrow: "BEFORE YOU LEAVE · A/RCx GATE",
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
                        if let idx = building.equipmentInventory.firstIndex(where: { $0.id == item.id }) {
                            building.equipmentInventory[idx].voltagePhase = customFixValue.isEmpty ? "460V 3-Phase" : customFixValue
                            building.equipmentInventory[idx].qualityFlag = nil
                            building.equipmentInventory[idx].confirmed = true
                            store.updateBuilding(building)
                            WWHaptics.success()
                        }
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

    private func commitDictation(_ text: String) {
        let parsed = VoiceDictationService.parseDictationOffline(
            transcript: text,
            roomOrZone: currentRoom,
            walkTimestamp: voiceService.elapsedSeconds > 0 ? voiceService.formattedWalkClock : "00:09"
        )
        building.voiceTimelineNotes.insert(parsed.note, at: 0)
        for eq in parsed.equipment where !building.equipmentInventory.contains(where: { $0.tagName == eq.tagName && $0.roomOrZone == eq.roomOrZone }) {
            building.equipmentInventory.append(eq)
        }
        for wf in parsed.fixtures where !building.waterFixtures.contains(where: { $0.kind == wf.kind && $0.roomOrZone == wf.roomOrZone }) {
            building.waterFixtures.append(wf)
        }
        for r in parsed.rcx where !building.rcxFindings.contains(where: { $0.title == r.title }) {
            building.rcxFindings.append(r)
        }
        store.updateBuilding(building)
        WWHaptics.success()
    }
}

// MARK: - 3. Step 3 Card: ASHRAE Std 211 End-Use Reconciliation (90-100%) + ECM & RCx Financial Synthesizer

struct ASHRAE211ReconciliationAndECMCard: View {
    @Binding var building: EBEWEBuilding
    let store: BenchmarkStore

    @State private var isSynthesizingECMs = false
    @State private var ecmTelemetry: InferenceTelemetry?
    @State private var ecmNote: String?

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
                    eyebrow: "ASHRAE STD 211 · ON-DEVICE MATH",
                    title: "End-Use Balance & EUI Metrics",
                    systemImage: "chart.bar.doc.horizontal.fill",
                    policyTag: baseline.siteKBtuTotal > 0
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
                    eyebrow: "ASHRAE LEVEL II + GUIDELINE 0.2",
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

                Button {
                    Task { await synthesizeCloudECMs() }
                } label: {
                    HStack(spacing: 8) {
                        if isSynthesizingECMs {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "sparkles")
                        }
                        Text(isSynthesizingECMs ? "Synthesizing ASHRAE Level II ECMs..." : "Synthesize ECMs with gemini-4-neon")
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                }
                .buttonStyle(WWActionButtonStyle(variant: .copper))
                .disabled(isSynthesizingECMs || !store.isOnline)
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
            let result = try await CloudComplianceService.synthesizeASHRAE211ECMsWithGemini(
                building: building,
                baseline: baseline
            )
            building.ashraeMeasures = result.measures
            ecmTelemetry = result.telemetry
            ecmNote = "Generated \(result.measures.count) ASHRAE Level II measures grounded in real utility tariffs and field captures."
            store.updateBuilding(building)
            WWHaptics.success()
        } catch {
            ecmNote = "Cloud synthesis skipped (using deterministic ASHRAE 211 engine): \(error.localizedDescription)"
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
