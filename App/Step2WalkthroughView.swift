import PhotosUI
import SwiftUI
import UIKit

struct Step2WalkthroughView: View {
    @Bindable var store: BenchmarkStore
    @Binding var building: EBEWEBuilding

    @State private var meterLocationNote = "Basement Vault B2"
    @State private var selectedMeterPhotoItem: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var isScanningMeter = false

    @State private var walkthroughNote = ""
    @State private var isExtractingUseDetails = false

    @State private var rawTenantText = ""
    @State private var tenantDocLabel = "Suite 400 Tenant Lease Utility Clause"
    @State private var isRedacting = false
    @State private var showingPrivacyReceipts = false

    @State private var selectedVideoItem: PhotosPickerItem?
    @State private var isGeneratingVideo = false
    @State private var isRunningCrossCheck = false

    var body: some View {
        Form {
            // MARK: - 2A. Basement Meter & Lobby Hours Scan
            Section("2A. Basement Meter & Lobby Scan (PREFER_ON_DEVICE)") {
                TextField("Vault / Meter Location Note", text: $meterLocationNote)

                HStack {
                    Button {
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
                        Label("Sample LADWP Plate", systemImage: "bolt.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isScanningMeter)

                    Button {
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
                        Label("Sample SoCalGas", systemImage: "flame.fill")
                    }
                    .buttonStyle(.bordered)
                    .disabled(isScanningMeter)
                }

                HStack {
                    PhotosPicker(selection: $selectedMeterPhotoItem, matching: .images) {
                        Label("Photo Library", systemImage: "photo")
                    }
                    .buttonStyle(.bordered)

                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            showingCamera = true
                        } label: {
                            Label("Camera", systemImage: "camera")
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if isScanningMeter {
                    ProgressView("Scanning meter plate locally...")
                }

                ForEach(building.meterScans) { scan in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(scan.provider.displayName)
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text(scan.meterSerialNumber)
                                .font(.subheadline.monospaced().bold())
                        }
                        Text("\(scan.locationNote) · Confidence: \(scan.confidencePercent)% · Status: \(scan.status.rawValue)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        TelemetryBadge(telemetry: scan.telemetry)
                    }
                    .padding(.vertical, 2)
                }

                Divider()

                TextField("Walkthrough Observation Note", text: $walkthroughNote, axis: .vertical)
                    .lineLimit(2...4)

                Button {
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
                    Label("Extract Lobby Hours & Property Use Details", systemImage: "clock.badge.checkmark")
                }
                .disabled(isExtractingUseDetails)

                DisclosureGroup("Confirmed Property Use Details") {
                    LabeledContent("Weekly Hours") {
                        TextField("Hours", value: $building.useDetails.weeklyOperatingHours, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Computers / PCs") {
                        TextField("PCs", value: $building.useDetails.numberOfComputers, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Workers on Main Shift") {
                        TextField("Workers", value: $building.useDetails.workersOnMainShift, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Commercial Refrigerators") {
                        TextField("Refrig", value: $building.useDetails.commercialRefrigerationUnits, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Walk-In Coolers") {
                        TextField("Coolers", value: $building.useDetails.walkInCoolerCount, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Enclosed Parking (sq ft)") {
                        TextField("Parking", value: $building.useDetails.completelyEnclosedParkingSqFt, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Vacant Area (sq ft)") {
                        TextField("Vacant", value: $building.useDetails.vacantGrossSqFt, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    Toggle("Use Details Confirmed by Auditor", isOn: $building.useDetails.confirmedByUser)
                }
            }

            // MARK: - 2B. Tenant Lease & CISR Privacy Gate (ONLY_ON_DEVICE)
            Section("2B. Tenant Lease & CISR Privacy Gate (ONLY_ON_DEVICE)") {
                TextField("Document Label", text: $tenantDocLabel)

                TextEditor(text: $rawTenantText)
                    .frame(minHeight: 110)
                    .font(.caption.monospaced())
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                    )

                HStack {
                    Button("Load Sample Lease PII") {
                        rawTenantText = DemoFixtures.makeTenantLeaseSnippetText()
                    }
                    .buttonStyle(.bordered)

                    Button {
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
                        Label("Redact On-Device", systemImage: "lock.shield.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)
                    .disabled(isRedacting)
                }

                if !building.privacyReceipts.isEmpty {
                    Button {
                        showingPrivacyReceipts = true
                    } label: {
                        Label("View Privacy Receipts (\(building.privacyReceipts.count) · 0B Raw PII to Cloud)", systemImage: "doc.text.magnifyingglass")
                    }
                }
            }

            // MARK: - 2C. Wi-Fi Walkthrough Video & Snapshot Cross-Check
            Section("2C. Wi-Fi Walkthrough Cross-Check (\(RemoteConfigService.shared.cloudModelName))") {
                HStack {
                    Button {
                        Task {
                            isGeneratingVideo = true
                            if let url = try? await DemoFixtures.makeSampleWalkthroughVideoURL() {
                                store.attachWalkthroughVideo(buildingID: building.id, sourceURL: url)
                            }
                            isGeneratingVideo = false
                        }
                    } label: {
                        Label("Generate 10s Demo Video", systemImage: "video.badge.plus")
                    }
                    .buttonStyle(.bordered)
                    .disabled(isGeneratingVideo)

                    PhotosPicker(selection: $selectedVideoItem, matching: .videos) {
                        Label("Pick Video", systemImage: "film")
                    }
                    .buttonStyle(.bordered)
                }

                if let videoFile = building.recordedVideoFilename {
                    Label("Attached: \(videoFile)", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }

                Button {
                    Task {
                        isRunningCrossCheck = true
                        await store.runWalkthroughCrossCheck(buildingID: building.id)
                        isRunningCrossCheck = false
                    }
                } label: {
                    Label("Run \(RemoteConfigService.shared.cloudModelName) Cross-Check", systemImage: "cloud.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!store.isOnline || isRunningCrossCheck)

                if !store.isOnline {
                    Text("Offline: turn off Simulated Basement Offline or reconnect to run cloud Cross-Check.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if isRunningCrossCheck {
                    ProgressView("Cross-checking walkthrough video and snapshots...")
                }

                if let audit = building.crossCheckAudit {
                    VStack(alignment: .leading, spacing: 6) {
                        TelemetryBadge(telemetry: audit.telemetry)
                        Text("\(audit.snapshotsReviewedCount) snapshots + \(audit.videoReviewed ? "1 video" : "0 videos") reviewed · \(audit.tenantDocsKeptOnDeviceCount) tenant docs kept strictly on-device")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(audit.overallSummary)
                            .font(.caption)
                    }

                    ForEach(audit.findings) { finding in
                        CrossCheckFindingCard(finding: finding) {
                            store.applyCrossCheckFinding(buildingID: building.id, findingID: finding.id)
                        }
                    }
                }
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
}

private struct CrossCheckFindingCard: View {
    let finding: ReconciliationFinding
    let onApply: () -> Void

    private var tint: Color {
        switch finding.category {
        case .verified: return .green
        case .upgraded: return .blue
        case .goBackAndVerify: return .orange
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
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(categoryLabel)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(tint.opacity(0.15), in: Capsule())
                    .foregroundStyle(tint)

                if let ts = finding.videoTimestamp, !ts.isEmpty {
                    Text("@ \(ts)")
                        .font(.caption2.monospaced().bold())
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Text(finding.title)
                .font(.subheadline.weight(.semibold))
            Text(finding.detail)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let key = finding.recommendedFieldKey, !key.isEmpty {
                if finding.applied {
                    Label("Applied to Building Record", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                } else {
                    Button("1-Tap Apply Fix (\(finding.recommendedValue ?? key))", action: onApply)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct PrivacyReceiptsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let receipts: [PrivacyReceipt]

    var body: some View {
        NavigationStack {
            List(receipts) { receipt in
                VStack(alignment: .leading, spacing: 6) {
                    Text(receipt.documentLabel)
                        .font(.headline)
                    TelemetryBadge(telemetry: receipt.telemetry)
                    Text(receipt.redactedSummary)
                        .font(.caption)
                    HStack(spacing: 12) {
                        Text("Names: \(receipt.scrubbedNamesCount)")
                        Text("Phones: \(receipt.scrubbedPhonesCount)")
                        Text("Emails: \(receipt.scrubbedEmailsCount)")
                        Text("Accts: \(receipt.scrubbedAccountDigitsCount)")
                    }
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    Text("Raw PII Sent to Cloud: \(receipt.bytesSentToCloud) bytes · Lease Clause: \(receipt.hasUtilityDisclosureLeaseClause ? "Yes" : "No") · CISR EPA: \(receipt.cisrEPABenchmarkingChecked ? "Checked" : "Unchecked")")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.purple)
                }
                .padding(.vertical, 4)
            }
            .navigationTitle("Privacy Receipts")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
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
