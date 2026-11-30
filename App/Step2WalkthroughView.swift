import AVFoundation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct Step2WalkthroughView: View {
    @Bindable var store: BenchmarkStore
    @Binding var building: EBEWEBuilding
    var onContinue: (() -> Void)? = nil

    @State private var meterLocationNote = "Basement Vault B2"
    @State private var selectedMeterPhotoItem: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var isScanningMeter = false

    @State private var walkthroughNote = ""
    @State private var isExtractingUseDetails = false
    @State private var showUseDetailsGrid = false

    @State private var rawTenantText = ""
    @State private var tenantDocLabel = "Suite 400 Tenant Lease Utility Clause"
    @State private var isRedacting = false
    @State private var showingPrivacyReceipts = false

    @State private var selectedVideoItem: PhotosPickerItem?
    @State private var showingVideoRecorder = false
    @State private var isGeneratingVideo = false
    @State private var isRunningCrossCheck = false

    @State private var activeCueIndex = 0
    @State private var scrollToHUDTrigger = 0
    @FocusState private var focusedField: FieldFocus?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum FieldFocus: Hashable {
        case meterLocation
        case walkthroughNote
        case tenantDocLabel
        case rawTenantText
        case useDetailNumeric
    }

    private var isAnyAIActive: Bool {
        isScanningMeter || isExtractingUseDetails || isRedacting || isRunningCrossCheck
    }

    private var hudCues: [WalkthroughHUDCue] {
        if let findings = building.crossCheckAudit?.findings, !findings.isEmpty {
            return findings.enumerated().map { idx, finding in
                let ts = (finding.videoTimestamp?.isEmpty == false) ? finding.videoTimestamp! : defaultTimestamp(for: idx)
                let shortTag = finding.title.split(separator: " ").prefix(2).joined(separator: " ")
                return WalkthroughHUDCue(
                    id: finding.id.uuidString,
                    timestamp: ts,
                    chipTitle: "\(ts) \(shortTag)",
                    calloutTitle: finding.title.uppercased(),
                    calloutDetail: finding.recommendedValue ?? finding.detail,
                    panOffset: panOffset(for: idx),
                    reticleNormalized: reticlePoint(for: idx)
                )
            }
        }
        return [
            WalkthroughHUDCue(
                id: "chiller",
                timestamp: "0:08",
                chipTitle: "0:08 Chiller",
                calloutTitle: "CHILLER PLANT #2",
                calloutDetail: "40x CT Multiplier · Verify Nameplate",
                panOffset: CGSize(width: -16, height: -4),
                reticleNormalized: CGPoint(x: 0.34, y: 0.46)
            ),
            WalkthroughHUDCue(
                id: "hvac",
                timestamp: "0:19",
                chipTitle: "0:19 HVAC",
                calloutTitle: "ROOFTOP AHU-04",
                calloutDetail: "70 hrs/wk Schedule · Lobby Cross-Check",
                panOffset: CGSize(width: 4, height: -8),
                reticleNormalized: CGPoint(x: 0.56, y: 0.42)
            ),
            WalkthroughHUDCue(
                id: "meter",
                timestamp: "0:34",
                chipTitle: "0:34 Meter",
                calloutTitle: "LADWP ELECTRIC VAULT",
                calloutDetail: "\(building.meterScans.first?.meterSerialNumber ?? "7784-019") · On-Device OCR",
                panOffset: CGSize(width: 18, height: 4),
                reticleNormalized: CGPoint(x: 0.68, y: 0.52)
            ),
        ]
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(spacing: 0) {
                    // Transparent Screen Optical Walkthrough HUD (Liquid Glass .clear strictly over dark media)
                    WalkthroughTransparentHUD(
                        cues: hudCues,
                        selectedIndex: $activeCueIndex,
                        cloudModelName: RemoteConfigService.shared.cloudModelName,
                        isOnline: store.isOnline,
                        isAnalyzing: isAnyAIActive,
                        hasVideoAttached: building.recordedVideoFilename != nil
                    )
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: colorScheme == .light ? 22 : 0,
                            style: .continuous
                        )
                    )
                    .padding(.horizontal, colorScheme == .light ? 16 : 0)
                    .padding(.top, colorScheme == .light ? 8 : 0)
                    .id("walkthrough-hud")

                    VStack(spacing: 16) {
                        // Live 3-Tier Hybrid Pipeline Telemetry Strip
                        HStack(spacing: 8) {
                            WWStatTile(
                                label: "On-Device",
                                value: "\(building.meterScans.count)",
                                accent: WWTheme.patina,
                                subtitle: "Meters ($0)"
                            )
                            WWStatTile(
                                label: "Privacy Lock",
                                value: "\(building.privacyReceipts.count)",
                                accent: WWTheme.enclave,
                                subtitle: "0B to Cloud"
                            )
                            WWStatTile(
                                label: "Cloud Audit",
                                value: "\(building.crossCheckAudit?.findings.count ?? 0)",
                                accent: WWTheme.silver,
                                subtitle: "Findings"
                            )
                        }

                        // 2A. Basement Meter & Lobby Scan (PREFER_ON_DEVICE)
                        section2AMeterCapture

                        // 2B. Sovereign Tenant Lease & CISR Privacy Gate (ONLY_ON_DEVICE)
                        section2BPrivacyGate

                        // 2C. Wi-Fi Walkthrough Video Cross-Check (ONLY_IN_CLOUD)
                        section2CCrossCheck

                        // 2D. Continuous Voice Walk, Glare Fix Banner, Live Inventory & Before-You-Leave A/RCx Gate
                        FieldWalkVoiceAndBeforeYouLeaveSection(building: $building, store: store)

                        if let onContinue {
                            Button {
                                WWHaptics.medium()
                                onContinue()
                            } label: {
                                HStack {
                                    Text("Continue to Bills & DQC")
                                    Spacer()
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 14, weight: .bold))
                                }
                            }
                            .buttonStyle(WWActionButtonStyle(variant: .copper))
                            .padding(.top, 2)
                        }

                        Color.clear
                            .frame(height: 44)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 8)
                }
            }
            .onChange(of: scrollToHUDTrigger) { _, _ in
                if reduceMotion {
                    scrollProxy.scrollTo("walkthrough-hud", anchor: .top)
                } else {
                    withAnimation(.spring(duration: 0.42, bounce: 0.1)) {
                        scrollProxy.scrollTo("walkthrough-hud", anchor: .top)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focusedField = nil
                }
                .fontWeight(.semibold)
            }
        }
        .onChange(of: hudCues.count) { _, newCount in
            if activeCueIndex >= newCount {
                activeCueIndex = 0
            }
        }
        .onChange(of: selectedMeterPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    isScanningMeter = true
                    await store.captureMeterScan(
                        buildingID: building.id,
                        imageData: data,
                        locationNote: meterLocationNote
                    )
                    isScanningMeter = false
                }
                selectedMeterPhotoItem = nil
            }
        }
        .onChange(of: selectedVideoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let movie = try? await newItem.loadTransferable(type: VideoTransferable.self) {
                    store.attachWalkthroughVideo(buildingID: building.id, sourceURL: movie.url)
                }
                selectedVideoItem = nil
            }
        }
        .sheet(isPresented: $showingCamera) {
            CameraCaptureSheet { imageData in
                Task {
                    isScanningMeter = true
                    await store.captureMeterScan(
                        buildingID: building.id,
                        imageData: imageData,
                        locationNote: meterLocationNote
                    )
                    isScanningMeter = false
                }
            }
        }
        .sheet(isPresented: $showingPrivacyReceipts) {
            PrivacyReceiptsSheet(receipts: building.privacyReceipts)
        }
        .fullScreenCover(isPresented: $showingVideoRecorder) {
            VideoRecorderSheet { videoURL in
                store.attachWalkthroughVideo(buildingID: building.id, sourceURL: videoURL)
            }
            .ignoresSafeArea()
        }
    }

    // MARK: - 2A. Basement Meter & Lobby Scan

    private var section2AMeterCapture: some View {
        WWCard(
            accentBorder: WWTheme.patina.opacity(0.36),
            scanningColor: isScanningMeter ? WWTheme.patina : nil
        ) {
            WWSectionHeader(
                eyebrow: "2A · Field Capture",
                title: "Basement Meter & Lobby Scan",
                systemImage: "viewfinder.circle.fill",
                policyTag: "PREFER_ON_DEVICE",
                policyColor: WWTheme.patina
            )

            WWFieldContainer(label: "Vault / Meter Location") {
                TextField("Basement Vault B2", text: $meterLocationNote)
                    .font(.system(size: 14, weight: .medium))
                    .focused($focusedField, equals: .meterLocation)
            }

            // Tactile Instrument Capture Deck (light haptics to avoid disrupting optical stabilization)
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        WWHaptics.light()
                        Task {
                            isScanningMeter = true
                            await store.captureMeterScan(
                                buildingID: building.id,
                                imageData: DemoFixtures.makeLADWPElectricPlateJPEG(),
                                locationNote: meterLocationNote
                            )
                            isScanningMeter = false
                        }
                    } label: {
                        Label("LADWP Electric", systemImage: "bolt.fill")
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.patina)))
                    .disabled(isScanningMeter)

                    Button {
                        WWHaptics.light()
                        Task {
                            isScanningMeter = true
                            await store.captureMeterScan(
                                buildingID: building.id,
                                imageData: DemoFixtures.makeSoCalGasPlateJPEG(),
                                locationNote: "Garage Gas Riser"
                            )
                            isScanningMeter = false
                        }
                    } label: {
                        Label("SoCalGas", systemImage: "flame.fill")
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.amber)))
                    .disabled(isScanningMeter)
                }

                HStack(spacing: 8) {
                    PhotosPicker(selection: $selectedMeterPhotoItem, matching: .images) {
                        HStack(spacing: 6) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Photo Library")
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
                            showingCamera = true
                        } label: {
                            Label("Camera", systemImage: "camera.fill")
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .outline))
                    }
                }
            }

            if isScanningMeter {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(WWTheme.patina)
                    Text("Running on-device Vision OCR + Apple FM...")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(WWTheme.inkSecondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WWTheme.patina.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if !building.meterScans.isEmpty {
                VStack(spacing: 8) {
                    ForEach(building.meterScans) { scan in
                        MeterScanRowCard(scan: scan)
                    }
                }
            }

            WWPerforatedDivider()

            // Lobby Hours & Property Use Details
            VStack(alignment: .leading, spacing: 10) {
                WWFieldContainer(label: "Walkthrough Observation Note", hint: "Lobby hours & equipment") {
                    TextField("Mon-Fri 7am-8pm, Sat 8am-1pm (70 hrs/wk)", text: $walkthroughNote, axis: .vertical)
                        .font(.system(size: 13.5))
                        .lineLimit(2...4)
                        .focused($focusedField, equals: .walkthroughNote)
                }

                Button {
                    WWHaptics.light()
                    Task {
                        isExtractingUseDetails = true
                        let trimmedNote = walkthroughNote.trimmingCharacters(in: .whitespacesAndNewlines)
                        let useSampleLobbyPhoto = trimmedNote.isEmpty
                        await store.extractUseDetails(
                            buildingID: building.id,
                            note: useSampleLobbyPhoto
                                ? "Lobby hours Mon-Fri 7am-8pm, Sat 8am-1pm (70 hrs/wk)"
                                : trimmedNote,
                            lobbyPhotoData: useSampleLobbyPhoto ? DemoFixtures.makeLobbyHoursSignJPEG() : nil
                        )
                        isExtractingUseDetails = false
                    }
                } label: {
                    HStack {
                        if isExtractingUseDetails {
                            ProgressView()
                                .tint(WWTheme.patina)
                                .scaleEffect(0.85)
                        } else {
                            Image(systemName: "clock.badge.checkmark.fill")
                        }
                        Text(isExtractingUseDetails ? "Extracting Use Details..." : "Extract Lobby Hours & Property Use")
                    }
                }
                .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.patina)))
                .disabled(isExtractingUseDetails)

                // Compact Live Use Summary + Expandable Editor
                Button {
                    WWHaptics.selection()
                    if reduceMotion {
                        showUseDetailsGrid.toggle()
                    } else {
                        withAnimation(.spring(duration: 0.30, bounce: 0.12)) {
                            showUseDetailsGrid.toggle()
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: building.useDetails.confirmedByUser ? "checkmark.circle.fill" : "slider.horizontal.3")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(building.useDetails.confirmedByUser ? WWTheme.patina : WWTheme.inkSecondary)
                        Text("\(Int(building.useDetails.weeklyOperatingHours)) hrs/wk · \(building.useDetails.numberOfComputers) PCs · \(building.useDetails.commercialRefrigerationUnits) refrig")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(WWTheme.inkPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(WWTheme.inkSecondary)
                            .rotationEffect(.degrees(showUseDetailsGrid ? 180 : 0))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(WWTheme.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                if showUseDetailsGrid {
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            compactNumericField("Weekly Hours", value: $building.useDetails.weeklyOperatingHours)
                            compactIntField("Computers", value: $building.useDetails.numberOfComputers)
                        }
                        HStack(spacing: 8) {
                            compactIntField("Workers (Main)", value: $building.useDetails.workersOnMainShift)
                            compactIntField("Comm. Refrig", value: $building.useDetails.commercialRefrigerationUnits)
                        }
                        HStack(spacing: 8) {
                            compactIntField("Walk-In Coolers", value: $building.useDetails.walkInCoolerCount)
                            compactIntField("Enclosed Park ft²", value: $building.useDetails.completelyEnclosedParkingSqFt)
                        }
                        compactIntField("Vacant Area (ft²)", value: $building.useDetails.vacantGrossSqFt)
                        Toggle("Confirmed by Auditor", isOn: $building.useDetails.confirmedByUser)
                            .font(.system(size: 13, weight: .semibold))
                            .tint(WWTheme.patina)
                            .padding(.top, 2)
                    }
                    .padding(10)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    // MARK: - 2B. Sovereign Tenant Lease & CISR Privacy Gate

    private var section2BPrivacyGate: some View {
        WWCard(
            accentBorder: WWTheme.borderStrong,
            tintFill: WWTheme.surface,
            scanningColor: isRedacting ? WWTheme.enclave : nil
        ) {
            WWSectionHeader(
                eyebrow: "2B · Hardware Privacy Lock",
                title: "Tenant Lease & CISR Redaction",
                systemImage: "lock.shield.fill",
                policyTag: "ONLY_ON_DEVICE",
                policyColor: WWTheme.enclave
            )

            WWSovereignSeal(label: "0B PII · APPLE SILICON ENCLAVE")

            HStack(spacing: 7) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11, weight: .bold))
                Text("Hard Boundary: Raw tenant names, phone numbers, emails, and account digits never leave this iPhone (0B to Cloud).")
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(WWTheme.inkSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(WWTheme.border, lineWidth: 0.8)
            )

            WWFieldContainer(label: "Document Label") {
                TextField("Suite 400 Tenant Lease Utility Clause", text: $tenantDocLabel)
                    .font(.system(size: 13.5, weight: .medium))
                    .focused($focusedField, equals: .tenantDocLabel)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Raw Tenant Lease / CISR Text")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WWTheme.inkSecondary)
                    Spacer()
                    Button("Load Sample Lease PII") {
                        WWHaptics.light()
                        rawTenantText = DemoFixtures.makeTenantLeaseSnippetText()
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(WWTheme.copperInk)
                }

                TextEditor(text: $rawTenantText)
                    .frame(minHeight: 104)
                    .font(.system(size: 12.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(WWTheme.border, lineWidth: 1)
                    )
                    .focused($focusedField, equals: .rawTenantText)
            }

            Button {
                WWHaptics.medium()
                focusedField = nil
                Task {
                    isRedacting = true
                    await store.redactTenantDocument(
                        buildingID: building.id,
                        rawText: rawTenantText.isEmpty ? DemoFixtures.makeTenantLeaseSnippetText() : rawTenantText,
                        documentLabel: tenantDocLabel
                    )
                    isRedacting = false
                }
            } label: {
                HStack {
                    if isRedacting {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.85)
                    } else {
                        Image(systemName: "lock.shield.fill")
                    }
                    Text(isRedacting ? "Redacting Strictly On-Device..." : "Redact On-Device (0B to Cloud)")
                }
            }
            .buttonStyle(WWActionButtonStyle(variant: .primary(WWTheme.violetSolid)))
            .disabled(isRedacting)

            if let latest = building.privacyReceipts.first {
                let totalScrubbed = latest.scrubbedNamesCount
                    + latest.scrubbedPhonesCount
                    + latest.scrubbedEmailsCount
                    + latest.scrubbedAccountDigitsCount

                VStack(alignment: .leading, spacing: 10) {
                    WWRedactionTapeStrip(
                        tokenCount: totalScrubbed,
                        localKB: String(format: "%.1f KB", max(1.2, Double(rawTenantText.utf8.count) / 1024.0)),
                        cloudKB: "0.0 KB"
                    )

                    HStack(spacing: 6) {
                        redactionMiniCounter("Names", count: latest.scrubbedNamesCount)
                        redactionMiniCounter("Phones", count: latest.scrubbedPhonesCount)
                        redactionMiniCounter("Emails", count: latest.scrubbedEmailsCount)
                        redactionMiniCounter("Accts", count: latest.scrubbedAccountDigitsCount)
                    }

                    Button {
                        WWHaptics.light()
                        showingPrivacyReceipts = true
                    } label: {
                        HStack {
                            Label("Inspect All Privacy Receipts (\(building.privacyReceipts.count))", systemImage: "doc.text.magnifyingglass")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                        }
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .outline))
                }
            }
        }
    }

    // MARK: - 2C. Wi-Fi Walkthrough Video Cross-Check

    private var section2CCrossCheck: some View {
        WWCard(
            accentBorder: WWTheme.silver.opacity(0.38),
            scanningColor: isRunningCrossCheck ? WWTheme.silver : nil
        ) {
            WWSectionHeader(
                eyebrow: "2C · Multimodal Cloud Audit",
                title: "Walkthrough Video Cross-Check",
                systemImage: "video.badge.waveform.fill",
                policyTag: RemoteConfigService.shared.cloudModelName,
                policyColor: WWTheme.silver
            )

            VStack(spacing: 8) {
                if VideoRecorderSheet.isVideoCameraAvailable {
                    Button {
                        WWHaptics.light()
                        showingVideoRecorder = true
                    } label: {
                        Label("Record Video", systemImage: "video.fill")
                            .lineLimit(1)
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .copper))
                }

                HStack(spacing: 8) {
                    Button {
                        WWHaptics.light()
                        Task {
                            isGeneratingVideo = true
                            if let url = try? await DemoFixtures.makeSampleWalkthroughVideoURL() {
                                store.attachWalkthroughVideo(buildingID: building.id, sourceURL: url)
                            }
                            isGeneratingVideo = false
                        }
                    } label: {
                        Label(isGeneratingVideo ? "Generating..." : "10s Demo Video", systemImage: "video.badge.plus")
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.silver)))
                    .disabled(isGeneratingVideo)

                    PhotosPicker(selection: $selectedVideoItem, matching: .videos) {
                        HStack(spacing: 6) {
                            Image(systemName: "film")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Pick Video")
                                .font(.system(size: 13.5, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(WWTheme.border, lineWidth: 1)
                        )
                        .foregroundStyle(WWTheme.inkPrimary)
                    }
                }
            }

            if let videoFile = building.recordedVideoFilename {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(WWTheme.patina)
                    Text("Video Ready: \(videoFile)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(WWTheme.inkPrimary)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(WWTheme.patina.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Button {
                WWHaptics.light()
                Task {
                    isRunningCrossCheck = true
                    await store.runWalkthroughCrossCheck(buildingID: building.id)
                    isRunningCrossCheck = false
                }
            } label: {
                HStack {
                    if isRunningCrossCheck {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.85)
                    } else {
                        Image(systemName: store.isOnline ? "cloud.fill" : "clock.arrow.circlepath")
                    }
                    Text(
                        isRunningCrossCheck
                            ? "Cross-Checking Video & Snapshots..."
                            : (store.isOnline
                                ? "Run \(RemoteConfigService.shared.cloudModelName) Cross-Check"
                                : (building.pendingVideoCrossCheck
                                    ? "Queued for Wi-Fi Cross-Check"
                                    : "Queue Cross-Check for Wi-Fi"))
                    )
                }
            }
            .buttonStyle(WWActionButtonStyle(variant: store.isOnline ? .primary(WWTheme.cobaltSolid) : .outline))
            .disabled(isRunningCrossCheck)

            if building.pendingVideoCrossCheck {
                HStack(spacing: 8) {
                    Image(systemName: "clock.badge.checkmark")
                        .foregroundStyle(WWTheme.copperInk)
                    Text("Full-resolution walkthrough is queued locally and will run automatically on \(RemoteConfigService.shared.cloudModelName) once Wi-Fi reconnects.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(WWTheme.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                }
                .padding(10)
                .background(WWTheme.copperInk.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            if !store.isOnline {
                HStack(spacing: 8) {
                    Image(systemName: store.isBlockedByWiFiOnly ? "antenna.radiowaves.left.and.right" : "wifi.slash")
                        .foregroundStyle(WWTheme.amber)
                    Text(
                        store.isBlockedByWiFiOnly
                            ? "On cellular with Wi-Fi-Only enabled: tap above to queue full-res video for Wi-Fi."
                            : "Offline: tap above to queue full-res video, or exit Basement Mode to run now."
                    )
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(WWTheme.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if store.simulateBasementOffline {
                        Button("Go Online") {
                            WWHaptics.medium()
                            Task { await store.setSimulateBasementOffline(false) }
                        }
                        .font(.system(size: 11.5, weight: .bold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(WWTheme.brassFill, in: Capsule())
                        .foregroundStyle(WWTheme.brassInk)
                    }
                }
                .padding(11)
                .background(WWTheme.amber.opacity(0.11), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(WWTheme.amber.opacity(0.28), lineWidth: 0.8)
                )
            }

            if let audit = building.crossCheckAudit {
                VStack(alignment: .leading, spacing: 10) {
                    TelemetryBadge(telemetry: audit.telemetry)

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            auditSummaryPills(audit)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            auditSummaryPills(audit)
                        }
                    }

                    Text(CloudComplianceService.sanitizeMarkdownProse(audit.overallSummary))
                        .font(.system(size: 12.5))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 8) {
                        ForEach(Array(audit.findings.enumerated()), id: \.element.id) { idx, finding in
                            CrossCheckFindingCard(
                                finding: finding,
                                onSelectTimestamp: {
                                    WWHaptics.selection()
                                    store.lastTelemetry = audit.telemetry
                                    if idx < hudCues.count {
                                        activeCueIndex = idx
                                        scrollToHUDTrigger += 1
                                    }
                                },
                                onApply: {
                                    WWHaptics.success()
                                    store.lastTelemetry = audit.telemetry
                                    store.applyCrossCheckFinding(buildingID: building.id, findingID: finding.id)
                                }
                            )
                        }
                    }
                    .onScrollVisibilityChange(threshold: 0.15) { isVisible in
                        if isVisible && store.isOnline && !isScanningMeter && !isRedacting && !isExtractingUseDetails {
                            store.lastTelemetry = audit.telemetry
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    @ViewBuilder
    private func auditSummaryPills(_ audit: CrossCheckAudit) -> some View {
        WWStatusPill(text: "\(audit.snapshotsReviewedCount) Snapshots", systemImage: "photo.fill", color: WWTheme.silver)
        WWStatusPill(text: audit.videoReviewed ? "1 Video" : "0 Videos", systemImage: "video.fill", color: WWTheme.silver)
        WWStatusPill(text: "\(audit.tenantDocsKeptOnDeviceCount) Local PII", systemImage: "lock.fill", color: WWTheme.enclave)
    }

    // MARK: - Helpers

    private func defaultTimestamp(for index: Int) -> String {
        switch index {
        case 0: return "0:08"
        case 1: return "0:19"
        default: return "0:34"
        }
    }

    private func panOffset(for index: Int) -> CGSize {
        switch index {
        case 0: return CGSize(width: -16, height: -4)
        case 1: return CGSize(width: 4, height: -8)
        default: return CGSize(width: 18, height: 4)
        }
    }

    private func reticlePoint(for index: Int) -> CGPoint {
        switch index {
        case 0: return CGPoint(x: 0.34, y: 0.46)
        case 1: return CGPoint(x: 0.56, y: 0.42)
        default: return CGPoint(x: 0.68, y: 0.52)
        }
    }

    private func compactNumericField(_ label: String, value: Binding<Double>) -> some View {
        WWFieldContainer(label: label) {
            TextField(label, value: value, format: .number)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .keyboardType(.decimalPad)
                .focused($focusedField, equals: .useDetailNumeric)
        }
    }

    private func compactIntField(_ label: String, value: Binding<Int>) -> some View {
        WWFieldContainer(label: label) {
            TextField(label, value: value, format: .number)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .keyboardType(.numberPad)
                .focused($focusedField, equals: .useDetailNumeric)
        }
    }

    private func redactionMiniCounter(_ label: String, count: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(count)")
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(WWTheme.enclave)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(WWTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(WWTheme.border, lineWidth: 0.7)
        )
    }
}

// MARK: - Transparent Screen Walkthrough Optical HUD

private struct WalkthroughHUDCue: Identifiable, Equatable {
    let id: String
    let timestamp: String
    let chipTitle: String
    let calloutTitle: String
    let calloutDetail: String
    let panOffset: CGSize
    let reticleNormalized: CGPoint
}

private struct WalkthroughTransparentHUD: View {
    let cues: [WalkthroughHUDCue]
    @Binding var selectedIndex: Int
    let cloudModelName: String
    let isOnline: Bool
    let isAnalyzing: Bool
    let hasVideoAttached: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var activeCue: WalkthroughHUDCue {
        let safeIdx = min(max(0, selectedIndex), max(0, cues.count - 1))
        return cues[safeIdx]
    }

    var body: some View {
        ZStack {
            // Fixed dark optical camera viewport (#0A0A09) so .clear Liquid Glass always has dark media behind it
            Color(red: 0.039, green: 0.039, blue: 0.035)

            // Architectural mechanical room optical stage (shifts gently on cue tap)
            MechanicalRoomOpticalCanvas()
                .offset(reduceMotion ? .zero : activeCue.panOffset)
                .animation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.12), value: activeCue.id)

            // Optical edge vignette + Dark Mode seamless feather dissolve into #111110
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.55), location: 0.00),
                    .init(color: Color.clear, location: 0.28),
                    .init(color: Color.black.opacity(0.28), location: 0.68),
                    .init(
                        color: colorScheme == .dark
                            ? WWTheme.basaltBase
                            : Color.black.opacity(0.76),
                        location: 1.00
                    ),
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // 4-Corner Optical Reticle + Hairline Leader + Event-Driven Murmuration Rings
            GeometryReader { geo in
                let rx = geo.size.width * activeCue.reticleNormalized.x
                let ry = geo.size.height * activeCue.reticleNormalized.y

                ZStack {
                    // Event-driven organic murmuration rings (mounts fresh when isAnalyzing flips true)
                    if !isOnline {
                        Circle()
                            .stroke(WWTheme.brassFill.opacity(0.65), style: StrokeStyle(lineWidth: 1.1, dash: [4, 4]))
                            .frame(width: 72, height: 72)
                    } else if isAnalyzing && !reduceMotion {
                        HUDMurmurationRings()
                    }

                    OpticalReticleCorners(color: isOnline ? Color(red: 0.851, green: 0.592, blue: 0.341) : WWTheme.brassFill)
                        .frame(width: 56, height: 56)

                    Circle()
                        .fill(isOnline ? WWTheme.patina : WWTheme.brassFill)
                        .frame(width: 5, height: 5)
                }
                .position(x: rx, y: ry)
                .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.14), value: activeCue.id)

                // Crisp hairline callout pill anchored near reticle
                VStack(alignment: .leading, spacing: 2) {
                    Text(activeCue.calloutTitle)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.965, green: 0.953, blue: 0.925))
                        .lineLimit(1)
                    Text(activeCue.calloutDetail)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color(red: 0.78, green: 0.76, blue: 0.72))
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .glassEffect(.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7)
                )
                .position(
                    x: min(max(118, rx + (rx > geo.size.width * 0.55 ? -92 : 96)), geo.size.width - 118),
                    y: max(76, min(ry + 44, geo.size.height - 96))
                )
                .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.14), value: activeCue.id)
            }

            // Top & Bottom .clear Liquid Glass HUD Bars
            VStack {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        WWPulseDot(
                            color: isOnline ? WWTheme.patina : WWTheme.brassFill,
                            size: 6,
                            active: isAnalyzing
                        )
                        Text(isOnline ? "\(cloudModelName) · \(activeCue.timestamp)" : "VAULT OFFLINE · \(activeCue.timestamp)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color(red: 0.965, green: 0.953, blue: 0.925))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glassEffect(.clear, in: Capsule())

                    Spacer(minLength: 4)

                    HStack(spacing: 5) {
                        Image(systemName: hasVideoAttached ? "video.fill" : "lock.shield")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(hasVideoAttached ? "VIDEO READY · 0B PII" : "0B PII LOCAL")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .lineLimit(1)
                    }
                    .foregroundStyle(Color(red: 0.965, green: 0.953, blue: 0.925))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glassEffect(.clear, in: Capsule())
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                Spacer()

                // Clickable timestamp chip strip with generous bottom clearance above Light Mode sheet curve
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(cues.enumerated()), id: \.element.id) { idx, cue in
                            let selected = idx == selectedIndex
                            Button {
                                WWHaptics.selection()
                                selectedIndex = idx
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(selected ? Color(red: 0.851, green: 0.592, blue: 0.341) : Color.white.opacity(0.35))
                                        .frame(width: 5, height: 5)
                                    Text(cue.chipTitle)
                                        .font(.system(size: 11.5, weight: selected ? .bold : .medium, design: .monospaced))
                                        .foregroundStyle(Color(red: 0.965, green: 0.953, blue: 0.925))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .glassEffect(
                                    selected ? .clear.tint(Color(red: 0.722, green: 0.451, blue: 0.200).opacity(0.38)) : .clear,
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            selected ? Color(red: 0.851, green: 0.592, blue: 0.341).opacity(0.65) : Color.white.opacity(0.14),
                                            lineWidth: 0.8
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 14)
            }
        }
        .frame(height: 256)
        .clipped()
    }
}

private struct HUDMurmurationRings: View {
    @State private var expanded = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(WWTheme.patina.opacity(expanded ? 0.0 : 0.55), lineWidth: 1.2)
                .frame(width: 64, height: 64)
                .scaleEffect(expanded ? 1.65 : 0.95)
                .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false), value: expanded)

            Circle()
                .stroke(Color(red: 0.851, green: 0.592, blue: 0.341).opacity(expanded ? 0.0 : 0.40), lineWidth: 0.9)
                .frame(width: 82, height: 82)
                .scaleEffect(expanded ? 1.45 : 0.92)
                .animation(.easeOut(duration: 2.1).repeatForever(autoreverses: false), value: expanded)
        }
        .onAppear {
            expanded = true
        }
    }
}

private struct OpticalReticleCorners: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let leg: CGFloat = 11
            var path = Path()
            // Top-left
            path.move(to: CGPoint(x: 0, y: leg))
            path.addLine(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: leg, y: 0))
            // Top-right
            path.move(to: CGPoint(x: w - leg, y: 0))
            path.addLine(to: CGPoint(x: w, y: 0))
            path.addLine(to: CGPoint(x: w, y: leg))
            // Bottom-left
            path.move(to: CGPoint(x: 0, y: h - leg))
            path.addLine(to: CGPoint(x: 0, y: h))
            path.addLine(to: CGPoint(x: leg, y: h))
            // Bottom-right
            path.move(to: CGPoint(x: w - leg, y: h))
            path.addLine(to: CGPoint(x: w, y: h))
            path.addLine(to: CGPoint(x: w, y: h - leg))

            ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .square))
        }
    }
}

private struct MechanicalRoomOpticalCanvas: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height

            // Perspective concrete mechanical vault lines
            var grid = Path()
            for i in 1...6 {
                let x = w * CGFloat(i) / 7.0
                grid.move(to: CGPoint(x: x, y: h * 0.14))
                grid.addLine(to: CGPoint(x: x, y: h * 0.88))
            }
            for j in 1...4 {
                let y = h * (0.18 + CGFloat(j) * 0.16)
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: w, y: y))
            }
            ctx.stroke(grid, with: .color(Color.white.opacity(0.045)), lineWidth: 0.7)

            // Chiller housing silhouette (left-center)
            let chillerRect = CGRect(x: w * 0.14, y: h * 0.28, width: w * 0.34, height: h * 0.44)
            ctx.fill(
                RoundedRectangle(cornerRadius: 6).path(in: chillerRect),
                with: .color(Color(red: 0.11, green: 0.11, blue: 0.10))
            )
            ctx.stroke(
                RoundedRectangle(cornerRadius: 6).path(in: chillerRect),
                with: .color(Color.white.opacity(0.11)),
                lineWidth: 0.9
            )

            // Louver fins on chiller
            var louvers = Path()
            for row in 0..<5 {
                let y = chillerRect.minY + 18 + CGFloat(row) * 14
                louvers.move(to: CGPoint(x: chillerRect.minX + 12, y: y))
                louvers.addLine(to: CGPoint(x: chillerRect.maxX - 12, y: y))
            }
            ctx.stroke(louvers, with: .color(Color.white.opacity(0.08)), lineWidth: 1.2)

            // Brushed copper condenser supply line across top
            var pipe = Path()
            pipe.move(to: CGPoint(x: 0, y: h * 0.24))
            pipe.addLine(to: CGPoint(x: w * 0.54, y: h * 0.24))
            pipe.addLine(to: CGPoint(x: w * 0.54, y: h * 0.50))
            pipe.addLine(to: CGPoint(x: w, y: h * 0.50))
            ctx.stroke(
                pipe,
                with: .color(Color(red: 0.722, green: 0.451, blue: 0.200).opacity(0.45)),
                style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round)
            )
            ctx.stroke(
                pipe,
                with: .color(Color(red: 0.94, green: 0.78, blue: 0.60).opacity(0.28)),
                style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
            )

            // Meter switchgear cabinet (right)
            let panelRect = CGRect(x: w * 0.60, y: h * 0.32, width: w * 0.26, height: h * 0.40)
            ctx.fill(
                RoundedRectangle(cornerRadius: 5).path(in: panelRect),
                with: .color(Color(red: 0.13, green: 0.13, blue: 0.12))
            )
            ctx.stroke(
                RoundedRectangle(cornerRadius: 5).path(in: panelRect),
                with: .color(Color.white.opacity(0.12)),
                lineWidth: 0.9
            )

            // Circular LADWP glass meter dome silhouette
            let domeRect = CGRect(x: panelRect.midX - 16, y: panelRect.midY - 16, width: 32, height: 32)
            ctx.stroke(
                Circle().path(in: domeRect),
                with: .color(Color(red: 0.478, green: 0.780, blue: 0.690).opacity(0.45)),
                lineWidth: 1.5
            )
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Meter Scan Instrument Card (Apple HIG GenAI Actionable Cue, Zero Raw % Conf)

private struct MeterScanRowCard: View {
    let scan: PhysicalMeterScan

    private var statusCue: (label: String, color: Color) {
        guard scan.status == .done else {
            return ("Queued", WWTheme.amber)
        }
        if scan.confidencePercent >= 85 {
            return ("Verified", WWTheme.patina)
        }
        return ("Verify Serial #", WWTheme.amber)
    }

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(scan.provider.accentColor)
                .frame(width: 4)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center) {
                    Label(scan.provider.displayName, systemImage: scan.provider.systemImage)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(scan.provider.accentColor)
                    Spacer()
                    WWStatusPill(
                        text: statusCue.label,
                        systemImage: scan.status == .done && scan.confidencePercent >= 85 ? "checkmark" : "exclamationmark.triangle",
                        color: statusCue.color
                    )
                }

                Text(scan.meterSerialNumber)
                    .font(.system(size: 17, weight: .bold, design: .monospaced))
                    .foregroundStyle(WWTheme.inkPrimary)

                Text(scan.locationNote)
                    .font(.system(size: 12))
                    .foregroundStyle(WWTheme.inkSecondary)

                TelemetryBadge(telemetry: scan.telemetry)
            }
            .padding(11)
        }
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(WWTheme.border, lineWidth: 1)
        )
    }
}

// MARK: - Cross-Check Finding Card

private struct CrossCheckFindingCard: View {
    let finding: ReconciliationFinding
    let onSelectTimestamp: () -> Void
    let onApply: () -> Void

    private var tint: Color {
        switch finding.category {
        case .verified: return WWTheme.patina
        case .upgraded: return WWTheme.silver
        case .goBackAndVerify: return WWTheme.amber
        }
    }

    private var categoryLabel: String {
        switch finding.category {
        case .verified: return "Verified"
        case .upgraded: return "Upgraded"
        case .goBackAndVerify: return "Go Back & Verify"
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(tint)
                .frame(width: 4)

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    WWStatusPill(text: categoryLabel, color: tint)

                    if let ts = finding.videoTimestamp, !ts.isEmpty {
                        Button(action: onSelectTimestamp) {
                            HStack(spacing: 4) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 10))
                                Text(ts)
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(WWTheme.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(WWTheme.border, lineWidth: 0.8))
                            .foregroundStyle(WWTheme.inkPrimary)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }

                Text(finding.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(WWTheme.inkPrimary)

                Text(finding.detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(WWTheme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let key = finding.recommendedFieldKey, !key.isEmpty {
                    if finding.applied {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Applied to Building Record")
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(WWTheme.patina)
                    } else {
                        Button(action: onApply) {
                            Label("1-Tap Apply Fix (\(finding.recommendedValue ?? key))", systemImage: "wand.and.stars")
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.copperInk)))
                    }
                }
            }
            .padding(12)
        }
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(0.24), lineWidth: 1)
        )
    }
}

// MARK: - Privacy Receipts Audit Sheet

private struct PrivacyReceiptsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let receipts: [PrivacyReceipt]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(receipts) { receipt in
                        WWCard(accentBorder: WWTheme.borderStrong) {
                            HStack(alignment: .top) {
                                Text(receipt.documentLabel)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Spacer()
                                WWStatusPill(text: "\(receipt.bytesSentToCloud)B Cloud", systemImage: "lock.shield.fill", color: WWTheme.enclave)
                            }

                            TelemetryBadge(telemetry: receipt.telemetry)

                            Text(receipt.redactedSummary)
                                .font(.system(size: 12.5))
                                .foregroundStyle(WWTheme.inkSecondary)

                            HStack(spacing: 8) {
                                receiptStat("Names", receipt.scrubbedNamesCount)
                                receiptStat("Phones", receipt.scrubbedPhonesCount)
                                receiptStat("Emails", receipt.scrubbedEmailsCount)
                                receiptStat("Accts", receipt.scrubbedAccountDigitsCount)
                            }

                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 8) {
                                    leaseClausePills(receipt)
                                }
                                VStack(alignment: .leading, spacing: 6) {
                                    leaseClausePills(receipt)
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(WWTheme.canvas)
            .navigationTitle("Privacy Audit Receipts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    @ViewBuilder
    private func leaseClausePills(_ receipt: PrivacyReceipt) -> some View {
        WWStatusPill(
            text: "Lease Clause: \(receipt.hasUtilityDisclosureLeaseClause ? "Yes" : "No")",
            color: receipt.hasUtilityDisclosureLeaseClause ? WWTheme.patina : WWTheme.inkSecondary
        )
        WWStatusPill(
            text: "CISR EPA: \(receipt.cisrEPABenchmarkingChecked ? "Checked" : "Unchecked")",
            color: receipt.cisrEPABenchmarkingChecked ? WWTheme.silver : WWTheme.inkSecondary
        )
    }

    private func receiptStat(_ label: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(WWTheme.enclave)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(WWTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct VideoTransferable: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { item in
            SentTransferredFile(item.url)
        } importing: { received in
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent("picked-\(UUID().uuidString).mp4")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return Self(url: copy)
        }
    }
}

private struct CameraCaptureSheet: UIViewControllerRepresentable {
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
        let parent: CameraCaptureSheet

        init(parent: CameraCaptureSheet) {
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

private struct VideoRecorderSheet: UIViewControllerRepresentable {
    let onVideoCaptured: (URL) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isVideoCameraAvailable: Bool {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else { return false }
        let mediaTypes = UIImagePickerController.availableMediaTypes(for: .camera) ?? []
        return mediaTypes.contains(UTType.movie.identifier)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        // Set mediaTypes BEFORE cameraCaptureMode = .video to prevent NSInvalidArgumentException.
        picker.mediaTypes = [UTType.movie.identifier]
        picker.cameraCaptureMode = .video
        picker.videoQuality = .typeIFrame1280x720
        picker.videoMaximumDuration = 30
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: VideoRecorderSheet

        init(parent: VideoRecorderSheet) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            guard let sourceURL = info[.mediaURL] as? URL else {
                parent.dismiss()
                return
            }
            // Synchronously copy out of picker sandbox before dismissing so iOS cleanup cannot delete it.
            let rawCopy = FileManager.default.temporaryDirectory
                .appendingPathComponent("raw-walk-\(UUID().uuidString).\(sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension)")
            try? FileManager.default.copyItem(at: sourceURL, to: rawCopy)

            let mp4Output = FileManager.default.temporaryDirectory
                .appendingPathComponent("walk-\(UUID().uuidString).mp4")
            let asset = AVURLAsset(url: rawCopy)
            if let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetMediumQuality) {
                exporter.shouldOptimizeForNetworkUse = true
                Task { @MainActor in
                    try? await exporter.export(to: mp4Output, as: .mp4)
                    if FileManager.default.fileExists(atPath: mp4Output.path) {
                        parent.onVideoCaptured(mp4Output)
                        try? FileManager.default.removeItem(at: rawCopy)
                    } else {
                        parent.onVideoCaptured(rawCopy)
                    }
                    parent.dismiss()
                }
            } else {
                parent.onVideoCaptured(rawCopy)
                parent.dismiss()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
