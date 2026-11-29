import PhotosUI
import SwiftUI
import UIKit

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
    @State private var isGeneratingVideo = false
    @State private var isRunningCrossCheck = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Live 3-Tier Hybrid Pipeline Telemetry Strip
                HStack(spacing: 8) {
                    WWStatTile(
                        label: "On-Device",
                        value: "\(building.meterScans.count)",
                        accent: WWTheme.emerald,
                        subtitle: "Meters ($0)"
                    )
                    WWStatTile(
                        label: "Privacy Lock",
                        value: "\(building.privacyReceipts.count)",
                        accent: WWTheme.violet,
                        subtitle: "0B to Cloud"
                    )
                    WWStatTile(
                        label: "Cloud Audit",
                        value: "\(building.crossCheckAudit?.findings.count ?? 0)",
                        accent: WWTheme.cobalt,
                        subtitle: "Findings"
                    )
                }

                // 2A. Basement Meter & Lobby Scan (PREFER_ON_DEVICE)
                section2AMeterCapture

                // 2B. Sovereign Tenant Lease & CISR Privacy Gate (ONLY_ON_DEVICE)
                section2BPrivacyGate

                // 2C. Wi-Fi Walkthrough Video Cross-Check (ONLY_IN_CLOUD)
                section2CCrossCheck

                if let onContinue {
                    Button {
                        WWHaptics.medium()
                        onContinue()
                    } label: {
                        HStack {
                            Text("Continue to Bills & DQC")
                            Spacer()
                            Image(systemName: "arrow.right")
                        }
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .volt))
                    .padding(.top, 2)
                }
            }
            .padding(16)
            .padding(.bottom, 20)
        }
        .scrollContentBackground(.hidden)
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
            }
        }
        .onChange(of: selectedVideoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let movie = try? await newItem.loadTransferable(type: VideoTransferable.self) {
                    store.attachWalkthroughVideo(buildingID: building.id, sourceURL: movie.url)
                }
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
    }

    // MARK: - 2A. Basement Meter & Lobby Scan

    private var section2AMeterCapture: some View {
        WWCard(
            accentBorder: WWTheme.emerald.opacity(0.38),
            scanningColor: isScanningMeter ? WWTheme.volt : nil
        ) {
            WWSectionHeader(
                eyebrow: "2A · Field Capture",
                title: "Basement Meter & Lobby Scan",
                systemImage: "viewfinder.circle.fill",
                policyTag: "PREFER_ON_DEVICE",
                policyColor: WWTheme.emerald
            )

            WWFieldContainer(label: "Vault / Meter Location") {
                TextField("Basement Vault B2", text: $meterLocationNote)
                    .font(.system(size: 14, weight: .medium))
            }

            // Tactile Instrument Capture Deck
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        WWHaptics.medium()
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
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .primary(WWTheme.emeraldSolid)))
                    .disabled(isScanningMeter)

                    Button {
                        WWHaptics.medium()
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
                        .padding(.vertical, 10)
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
                        .tint(WWTheme.emeraldDeep)
                    Text("Running on-device Vision OCR + Apple FM...")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(WWTheme.inkSecondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WWTheme.emerald.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if !building.meterScans.isEmpty {
                VStack(spacing: 8) {
                    ForEach(building.meterScans) { scan in
                        MeterScanRowCard(scan: scan)
                    }
                }
            }

            Divider().overlay(WWTheme.border)

            // Lobby Hours & Property Use Details
            VStack(alignment: .leading, spacing: 10) {
                WWFieldContainer(label: "Walkthrough Observation Note", hint: "Lobby hours & equipment") {
                    TextField("Mon-Fri 7am-8pm, Sat 8am-1pm (70 hrs/wk)", text: $walkthroughNote, axis: .vertical)
                        .font(.system(size: 13.5))
                        .lineLimit(2...4)
                }

                Button {
                    WWHaptics.medium()
                    Task {
                        isExtractingUseDetails = true
                        await store.extractUseDetails(
                            buildingID: building.id,
                            note: walkthroughNote.isEmpty ? "Lobby hours Mon-Fri 7am-8pm, Sat 8am-1pm (70 hrs/wk)" : walkthroughNote,
                            lobbyPhotoData: DemoFixtures.makeLobbyHoursSignJPEG()
                        )
                        isExtractingUseDetails = false
                    }
                } label: {
                    HStack {
                        if isExtractingUseDetails {
                            ProgressView()
                                .tint(WWTheme.emeraldDeep)
                                .scaleEffect(0.85)
                        } else {
                            Image(systemName: "clock.badge.checkmark.fill")
                        }
                        Text(isExtractingUseDetails ? "Extracting Use Details..." : "Extract Lobby Hours & Property Use")
                    }
                }
                .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.emeraldDeep)))
                .disabled(isExtractingUseDetails)

                // Compact Live Use Summary + Expandable Editor
                Button {
                    WWHaptics.light()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        showUseDetailsGrid.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: building.useDetails.confirmedByUser ? "checkmark.circle.fill" : "slider.horizontal.3")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(building.useDetails.confirmedByUser ? WWTheme.emeraldDeep : WWTheme.inkSecondary)
                        Text("Property Use: \(Int(building.useDetails.weeklyOperatingHours)) hrs/wk · \(building.useDetails.numberOfComputers) PCs · \(building.useDetails.commercialRefrigerationUnits) refrig")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(WWTheme.inkPrimary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: showUseDetailsGrid ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(WWTheme.inkSecondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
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
                            compactIntField("Enclosed Park sf", value: $building.useDetails.completelyEnclosedParkingSqFt)
                        }
                        compactIntField("Vacant Area (sq ft)", value: $building.useDetails.vacantGrossSqFt)
                        Toggle("Confirmed by Auditor", isOn: $building.useDetails.confirmedByUser)
                            .font(.system(size: 13, weight: .semibold))
                            .tint(WWTheme.emerald)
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
            accentBorder: WWTheme.violet.opacity(0.48),
            tintFill: WWTheme.surface,
            scanningColor: isRedacting ? WWTheme.violet : nil
        ) {
            WWSectionHeader(
                eyebrow: "2B · Hardware Privacy Lock",
                title: "Tenant Lease & CISR Redaction",
                systemImage: "lock.shield.fill",
                policyTag: "ONLY_ON_DEVICE",
                policyColor: WWTheme.violet
            )

            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11, weight: .bold))
                Text("Hard Boundary: Raw tenant names, phone numbers, emails, and account digits never leave this iPhone (0B to Cloud).")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(WWTheme.violet)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WWTheme.violet.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            WWFieldContainer(label: "Document Label") {
                TextField("Suite 400 Tenant Lease Utility Clause", text: $tenantDocLabel)
                    .font(.system(size: 13.5, weight: .medium))
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Raw Tenant Lease / CISR Text")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WWTheme.inkSecondary)
                    Spacer()
                    Button("Load Sample Lease PII") {
                        WWHaptics.light()
                        rawTenantText = DemoFixtures.makeTenantLeaseSnippetText()
                    }
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(WWTheme.violet)
                }

                TextEditor(text: $rawTenantText)
                    .frame(minHeight: 104)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(WWTheme.violet.opacity(0.25), lineWidth: 1)
                    )
            }

            Button {
                WWHaptics.medium()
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
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("LATEST CRYPTOGRAPHIC RECEIPT")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(WWTheme.violet)
                        Spacer()
                        WWStatusPill(text: "\(latest.bytesSentToCloud)B Cloud", systemImage: "checkmark.shield.fill", color: WWTheme.violet)
                    }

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
                    .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.violet)))
                }
                .padding(12)
                .background(WWTheme.violet.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(WWTheme.violet.opacity(0.22), lineWidth: 1)
                )
            }
        }
    }

    // MARK: - 2C. Wi-Fi Walkthrough Video Cross-Check

    private var section2CCrossCheck: some View {
        WWCard(
            accentBorder: WWTheme.cobalt.opacity(0.40),
            scanningColor: isRunningCrossCheck ? WWTheme.cobalt : nil
        ) {
            WWSectionHeader(
                eyebrow: "2C · Multimodal Cloud Audit",
                title: "Walkthrough Video Cross-Check",
                systemImage: "video.badge.waveform.fill",
                policyTag: RemoteConfigService.shared.cloudModelName,
                policyColor: WWTheme.cobalt
            )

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
                }
                .buttonStyle(WWActionButtonStyle(variant: .subtle(WWTheme.cobalt)))
                .disabled(isGeneratingVideo)

                PhotosPicker(selection: $selectedVideoItem, matching: .videos) {
                    HStack(spacing: 6) {
                        Image(systemName: "film")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Pick Video")
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10.5)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(WWTheme.border, lineWidth: 1)
                    )
                    .foregroundStyle(WWTheme.inkPrimary)
                }
            }

            if let videoFile = building.recordedVideoFilename {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(WWTheme.emeraldDeep)
                    Text("Video Ready: \(videoFile)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(WWTheme.inkPrimary)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(WWTheme.emerald.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Button {
                WWHaptics.medium()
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
                        Image(systemName: "cloud.fill")
                    }
                    Text(isRunningCrossCheck ? "Cross-Checking Video & Snapshots..." : "Run \(RemoteConfigService.shared.cloudModelName) Cross-Check")
                }
            }
            .buttonStyle(WWActionButtonStyle(variant: .primary(WWTheme.cobaltSolid)))
            .disabled(!store.isOnline || isRunningCrossCheck)
            .opacity(!store.isOnline ? 0.55 : 1.0)

            if !store.isOnline {
                HStack(spacing: 8) {
                    Image(systemName: "wifi.slash")
                        .foregroundStyle(WWTheme.amber)
                    Text("Offline: reconnect Wi-Fi or turn off Basement Mode to run multimodal cloud Cross-Check.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(WWTheme.amber)
                    Spacer(minLength: 4)
                    if store.simulateBasementOffline {
                        Button("Go Online") {
                            WWHaptics.medium()
                            Task { await store.setSimulateBasementOffline(false) }
                        }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(WWTheme.amber, in: Capsule())
                        .foregroundStyle(.white)
                    }
                }
                .padding(10)
                .background(WWTheme.amber.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if let audit = building.crossCheckAudit {
                VStack(alignment: .leading, spacing: 10) {
                    TelemetryBadge(telemetry: audit.telemetry)

                    HStack(spacing: 6) {
                        WWStatusPill(text: "\(audit.snapshotsReviewedCount) Snapshots", systemImage: "photo.fill", color: WWTheme.cobalt)
                        WWStatusPill(text: audit.videoReviewed ? "1 Video" : "0 Videos", systemImage: "video.fill", color: WWTheme.cobalt)
                        WWStatusPill(text: "\(audit.tenantDocsKeptOnDeviceCount) Local PII", systemImage: "lock.fill", color: WWTheme.violet)
                    }

                    Text(audit.overallSummary)
                        .font(.system(size: 12.5))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 8) {
                        ForEach(audit.findings) { finding in
                            CrossCheckFindingCard(finding: finding) {
                                WWHaptics.success()
                                store.applyCrossCheckFinding(buildingID: building.id, findingID: finding.id)
                            }
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Helpers

    private func compactNumericField(_ label: String, value: Binding<Double>) -> some View {
        WWFieldContainer(label: label) {
            TextField(label, value: value, format: .number)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .keyboardType(.decimalPad)
        }
    }

    private func compactIntField(_ label: String, value: Binding<Int>) -> some View {
        WWFieldContainer(label: label) {
            TextField(label, value: value, format: .number)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .keyboardType(.numberPad)
        }
    }

    private func redactionMiniCounter(_ label: String, count: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(count)")
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(WWTheme.violet)
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(WWTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(WWTheme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - Meter Scan Instrument Card

private struct MeterScanRowCard: View {
    let scan: PhysicalMeterScan

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(scan.provider.accentColor)
                .frame(width: 4)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center) {
                    Label(scan.provider.displayName, systemImage: scan.provider.systemImage)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(scan.provider.accentColor)
                    Spacer()
                    WWStatusPill(
                        text: scan.status == .done ? "\(scan.confidencePercent)% Conf" : "Queued",
                        color: scan.status == .done ? WWTheme.emeraldDeep : WWTheme.amber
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
    let onApply: () -> Void

    private var tint: Color {
        switch finding.category {
        case .verified: return WWTheme.emeraldDeep
        case .upgraded: return WWTheme.cobalt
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
                        HStack(spacing: 3) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 8))
                            Text(ts)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(WWTheme.brandNavy.opacity(0.08), in: Capsule())
                        .foregroundStyle(WWTheme.inkPrimary)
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
                        .foregroundStyle(WWTheme.emeraldDeep)
                    } else {
                        Button(action: onApply) {
                            Label("1-Tap Apply Fix (\(finding.recommendedValue ?? key))", systemImage: "wand.and.stars")
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .volt))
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
                        WWCard(accentBorder: WWTheme.violet.opacity(0.35)) {
                            HStack(alignment: .top) {
                                Text(receipt.documentLabel)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Spacer()
                                WWStatusPill(text: "\(receipt.bytesSentToCloud)B Cloud", systemImage: "lock.shield.fill", color: WWTheme.violet)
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

                            HStack(spacing: 10) {
                                WWStatusPill(
                                    text: "Lease Clause: \(receipt.hasUtilityDisclosureLeaseClause ? "Yes" : "No")",
                                    color: receipt.hasUtilityDisclosureLeaseClause ? WWTheme.emeraldDeep : WWTheme.inkSecondary
                                )
                                WWStatusPill(
                                    text: "CISR EPA: \(receipt.cisrEPABenchmarkingChecked ? "Checked" : "Unchecked")",
                                    color: receipt.cisrEPABenchmarkingChecked ? WWTheme.cobalt : WWTheme.inkSecondary
                                )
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

    private func receiptStat(_ label: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(WWTheme.violet)
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(WWTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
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
