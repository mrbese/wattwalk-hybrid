import SwiftUI
import UIKit

struct Step4ExportView: View {
    @Binding var building: EBEWEBuilding
    @State private var copiedMessage: String?
    @State private var showXMLPreview = false
    @State private var showBuildingSyncPreview = false
    @State private var showPDFPreview = false
    @State private var cachedCSVURL: URL?
    @State private var cachedPDFURL: URL?
    @State private var cachedPDFData: Data?
    @FocusState private var isFieldFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var issues: [ValidationIssue] {
        EBEWERulesEngine.validateBuilding(building)
    }

    private var meterTSVs: [(meterTitle: String, tsv: String)] {
        ESPMExporter.generateMeterCopyPasteTSVs(for: building)
    }

    private var gatesCompleted: Int {
        var count = 0
        if building.checklist.ladbsRegistrationFeePaid { count += 1 }
        if building.checklist.espmWholeBuildingMetersAssociated && building.checklist.espmDataQualityCheckerPassed { count += 1 }
        if building.checklist.ladbsDataRequestTransmitted { count += 1 }
        return count
    }

    /// Complete fingerprint of every field embedded in the LADBS PDF and ESPM CSV so exports never go stale.
    private var exportDigest: String {
        let c = building.checklist
        return [
            building.id.uuidString,
            building.buildingName,
            building.normalizedBuildingID,
            building.address,
            building.postalCode,
            "\(building.cbcGrossSqFt)",
            "\(building.espmGrossSqFt)",
            "\(building.reportingYear)",
            "\(building.billEntries.count)",
            "\(building.privacyReceipts.count)",
            "\(building.equipmentInventory.count)",
            "\(building.waterFixtures.count)",
            "\(building.spatialZones.count)",
            "\(building.rcxFindings.count)",
            "\(building.ashraeMeasures.count)",
            "\(building.solarAssessment?.systemCapacityKWdc ?? 0)",
            "\(building.crossCheckAudit?.ranAt.timeIntervalSince1970 ?? 0)",
            "\(building.useDetails.weeklyOperatingHours)",
            "\(building.useDetails.commercialRefrigerationUnits)",
            "\(building.useDetails.walkInCoolerCount)",
            building.lpCertification.supervisingEngineerName,
            building.lpCertification.licenseNumber,
            "\(building.lpCertification.functionalPerformanceTestingDone)",
            "\(building.blockerCount)",
            "\(building.warningCount)",
            "\(gatesCompleted)",
            c.sharedCorporatePortalEmail,
            c.ladbsRegistrationReceiptNumber,
            c.ladbsPropertyAdminID,
            c.espmSubmissionDateString,
            "\(c.ladbsRegistrationFeePaid)",
            "\(c.espmStandardBuildingIDConfigured)",
            "\(c.espmWholeBuildingMetersAssociated)",
            "\(c.espmDataQualityCheckerPassed)",
            "\(c.ladbsDataRequestTransmitted)",
            "\(c.ladbsComplianceVerifiedPostIngestion)",
        ].joined(separator: "|")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // LADBS Penalty Guard & 3-Gate Hero Card
                penaltyGuardHeroCard

                // Property ID Quick-Copy & CSV Card
                WWCard {
                    HStack {
                        WWSectionHeader(
                            eyebrow: "01 · EPA Portfolio Manager",
                            title: "Property Setup & Standard ID",
                            systemImage: "building.columns.fill",
                            policyColor: WWTheme.patina
                        )
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("LOS ANGELES BUILDING ID")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(WWTheme.inkTertiary)
                            Text(building.normalizedBuildingID)
                                .font(.system(size: 20, weight: .bold, design: .monospaced))
                                .foregroundStyle(WWTheme.inkPrimary)
                        }
                        Spacer()
                        Button {
                            UIPasteboard.general.string = building.normalizedBuildingID
                            showCopied("Copied 12-digit Building ID \(building.normalizedBuildingID).")
                        } label: {
                            Label("Copy ID", systemImage: "doc.on.doc")
                                .font(.system(size: 12.5, weight: .semibold))
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(WWTheme.copperInk.opacity(0.14), in: Capsule())
                                .overlay(Capsule().strokeBorder(WWTheme.copperInk.opacity(0.32), lineWidth: 0.9))
                                .foregroundStyle(WWTheme.copperInk)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    if let csvURL = cachedCSVURL {
                        ShareLink(item: csvURL) {
                            HStack {
                                Image(systemName: "square.and.arrow.up")
                                Text("Share ESPM Property Setup CSV")
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(WWTheme.patina.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(WWTheme.patina.opacity(0.28), lineWidth: 0.9)
                            )
                            .foregroundStyle(WWTheme.patina)
                        }
                    }
                }

                // 1-Tap Copy-Paste TSV Grids
                WWCard {
                    WWSectionHeader(
                        eyebrow: "02 · Manage Bills",
                        title: "1-Tap ESPM Copy-Paste TSV Grids",
                        systemImage: "tablecells.fill",
                        policyColor: WWTheme.silver
                    )

                    if meterTSVs.isEmpty {
                        Text("Import utility bills in Step 3 to generate meter-by-meter TSV copy-paste grids.")
                            .font(.system(size: 13))
                            .foregroundStyle(WWTheme.inkSecondary)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(meterTSVs, id: \.meterTitle) { entry in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.meterTitle)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .foregroundStyle(WWTheme.inkPrimary)
                                        Text("\(max(0, entry.tsv.split(separator: "\n").count - 1)) billing rows formatted for ESPM paste")
                                            .font(.system(size: 12))
                                            .foregroundStyle(WWTheme.inkSecondary)
                                    }
                                    Spacer(minLength: 8)
                                    Button {
                                        UIPasteboard.general.string = entry.tsv
                                        showCopied("Copied TSV for \(entry.meterTitle).")
                                    } label: {
                                        Text("Copy TSV")
                                            .font(.system(size: 12, weight: .semibold))
                                            .padding(.horizontal, 14)
                                            .frame(minHeight: 44)
                                            .background(WWTheme.patina.opacity(0.14), in: Capsule())
                                            .overlay(Capsule().strokeBorder(WWTheme.patina.opacity(0.30), lineWidth: 0.8))
                                            .foregroundStyle(WWTheme.patina)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(11)
                                .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(WWTheme.border, lineWidth: 0.9)
                                )
                            }
                        }
                    }
                }

                // Interactive 3-Gate LADBS Submission Checklist
                WWCard {
                    WWSectionHeader(
                        eyebrow: "03 · LADBS Filing",
                        title: "3-Gate Compliance Checklist",
                        systemImage: "checklist.checked",
                        policyTag: "\(gatesCompleted)/3 GATES",
                        policyColor: gatesCompleted == 3 ? WWTheme.patina : WWTheme.amber
                    )

                    WWFieldContainer(label: "Shared Corporate Portal Email") {
                        TextField("compliance@building.com", text: $building.checklist.sharedCorporatePortalEmail)
                            .font(.system(size: 14, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .keyboardType(.emailAddress)
                            .focused($isFieldFocused)
                    }

                    VStack(spacing: 10) {
                        gateBox(
                            number: "GATE 1",
                            title: "LADBS Registration ($64.66)",
                            portalDisplay: "ladbsservices2.lacity.org/EBEWE",
                            portalURL: URL(string: "https://ladbsservices2.lacity.org/EBEWE")!,
                            completed: building.checklist.ladbsRegistrationFeePaid
                        ) {
                            Toggle("$64.66 LADBS Registration Paid", isOn: $building.checklist.ladbsRegistrationFeePaid)
                                .font(.system(size: 13.5, weight: .semibold))
                                .tint(WWTheme.patina)

                            HStack(spacing: 8) {
                                WWFieldContainer(label: "Receipt #") {
                                    TextField("Receipt #", text: $building.checklist.ladbsRegistrationReceiptNumber)
                                        .font(.system(size: 13.5, design: .monospaced))
                                        .textInputAutocapitalization(.characters)
                                        .autocorrectionDisabled(true)
                                        .focused($isFieldFocused)
                                }
                                WWFieldContainer(label: "LADWP Admin ID") {
                                    TextField("Admin ID", text: $building.checklist.ladbsPropertyAdminID)
                                        .font(.system(size: 13.5, design: .monospaced))
                                        .textInputAutocapitalization(.characters)
                                        .autocorrectionDisabled(true)
                                        .focused($isFieldFocused)
                                }
                            }
                        }

                        gateBox(
                            number: "GATE 2",
                            title: "EPA Portfolio Manager DQC",
                            portalDisplay: "portfoliomanager.energystar.gov",
                            portalURL: URL(string: "https://portfoliomanager.energystar.gov")!,
                            completed: building.checklist.espmWholeBuildingMetersAssociated && building.checklist.espmDataQualityCheckerPassed
                        ) {
                            Toggle("Whole-Property Meters Associated", isOn: $building.checklist.espmWholeBuildingMetersAssociated)
                                .font(.system(size: 13.5, weight: .semibold))
                                .tint(WWTheme.patina)
                            Toggle("ESPM 12/31 Data Quality Checker Passed", isOn: $building.checklist.espmDataQualityCheckerPassed)
                                .font(.system(size: 13.5, weight: .semibold))
                                .tint(WWTheme.patina)
                        }

                        gateBox(
                            number: "GATE 3",
                            title: "LADBS Data Request Transmission",
                            portalDisplay: "dbs.lacity.gov/benchmarking\(building.reportingYear)",
                            portalURL: URL(string: "https://dbs.lacity.gov/benchmarking\(building.reportingYear)")!,
                            completed: building.checklist.ladbsDataRequestTransmitted
                        ) {
                            Toggle("Data Request Transmitted to LADBS", isOn: $building.checklist.ladbsDataRequestTransmitted)
                                .font(.system(size: 13.5, weight: .semibold))
                                .tint(WWTheme.patina)
                        }
                    }

                    // Authentic Montana EMC2050 Metallic Flake Copper Share CTA + In-App 3-Page PDF Preview
                    if let pdfURL = cachedPDFURL {
                        VStack(spacing: 10) {
                            if cachedPDFData != nil {
                                Button {
                                    WWHaptics.light()
                                    showPDFPreview = true
                                } label: {
                                    HStack {
                                        Image(systemName: "doc.text.magnifyingglass")
                                        Text("Preview 3-Page Audit & Compliance PDF")
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.85)
                                        Spacer()
                                        Text("3 PAGES")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(WWTheme.copperInk)
                                    }
                                }
                                .buttonStyle(WWActionButtonStyle(variant: .outline))
                            }

                            ShareLink(item: pdfURL) {
                                HStack {
                                    Image(systemName: "doc.richtext.fill")
                                    Text("Share LADBS Compliance PDF")
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.88)
                                    Spacer()
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.system(size: 14, weight: .semibold))
                                }
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .shadow(color: Color(red: 0.11, green: 0.047, blue: 0.012).opacity(0.55), radius: 1.5, x: 0, y: 1)
                                .padding(.horizontal, 16)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(WWMontanaCopperBackground())
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: [
                                                    Color(red: 0.984, green: 0.894, blue: 0.765).opacity(0.40),
                                                    Color.clear,
                                                    Color(red: 0.141, green: 0.071, blue: 0.024).opacity(0.45)
                                                ],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            ),
                                            lineWidth: 1
                                        )
                                )
                            }
                        }
                    }
                }

                // Collapsible ESPM v27.0 XML Preview
                WWCard {
                    Button {
                        WWHaptics.light()
                        if reduceMotion {
                            showXMLPreview.toggle()
                        } else {
                            withAnimation(.spring(duration: 0.3, bounce: 0.12)) {
                                showXMLPreview.toggle()
                            }
                        }
                    } label: {
                        HStack {
                            WWSectionHeader(
                                eyebrow: "04 · API Payload",
                                title: "ESPM Web Services v27.0 XML",
                                systemImage: "chevron.left.forwardslash.chevron.right",
                                policyColor: WWTheme.inkSecondary
                            )
                            Image(systemName: "chevron.down")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(WWTheme.inkSecondary)
                                .rotationEffect(.degrees(showXMLPreview ? 180 : 0))
                        }
                    }
                    .buttonStyle(.plain)

                    if showXMLPreview {
                        let xml = ESPMExporter.generateESPMv27XMLPreview(for: building)
                        ScrollView(.horizontal, showsIndicators: true) {
                            Text(xml)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(WWTheme.inkPrimary)
                                .textSelection(.enabled)
                                .padding(10)
                        }
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        Button {
                            UIPasteboard.general.string = xml
                            showCopied("Copied complete ESPM v27.0 XML.")
                        } label: {
                            Label("Copy v27.0 XML", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .outline))
                    }
                }

                // Collapsible DOE BuildingSync v2.5 XML (ASHRAE Std 211)
                WWCard {
                    Button {
                        WWHaptics.light()
                        if reduceMotion {
                            showBuildingSyncPreview.toggle()
                        } else {
                            withAnimation(.spring(duration: 0.3, bounce: 0.12)) {
                                showBuildingSyncPreview.toggle()
                            }
                        }
                    } label: {
                        HStack {
                            WWSectionHeader(
                                eyebrow: "05 · ASHRAE STD 211 XML",
                                title: "DOE BuildingSync v2.5 Export",
                                systemImage: "building.columns.fill",
                                policyColor: WWTheme.patina
                            )
                            Image(systemName: "chevron.down")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(WWTheme.inkSecondary)
                                .rotationEffect(.degrees(showBuildingSyncPreview ? 180 : 0))
                        }
                    }
                    .buttonStyle(.plain)

                    if showBuildingSyncPreview {
                        let bsXML = ESPMExporter.generateBuildingSyncXML(for: building)
                        ScrollView(.horizontal, showsIndicators: true) {
                            Text(bsXML)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(WWTheme.inkPrimary)
                                .textSelection(.enabled)
                                .padding(10)
                        }
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        Button {
                            UIPasteboard.general.string = bsXML
                            showCopied("Copied DOE BuildingSync v2.5 XML.")
                        } label: {
                            Label("Copy BuildingSync XML", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .outline))
                    }
                }

                Color.clear
                    .frame(height: 44)
                    .accessibilityHidden(true)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollContentBackground(.hidden)
        .overlay(alignment: .top) {
            if let copiedMessage {
                WWToastBanner(message: copiedMessage, systemImage: "doc.on.clipboard.fill", tint: WWTheme.patina)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .transition(.opacity)
            }
        }
        .task(id: exportDigest) {
            if cachedPDFURL != nil {
                try? await Task.sleep(for: .milliseconds(300))
                if Task.isCancelled { return }
            }
            let snapshot = building
            let currentIssues = EBEWERulesEngine.validateBuilding(snapshot)
            let cloudModel = RemoteConfigService.shared.cloudModelName
            let result: (URL?, URL?, Data?) = await Task.detached(priority: .utility) {
                let csv = ESPMExporter.generatePropertySetupCSV(for: snapshot)
                let csvURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent("ESPM_Property_\(snapshot.normalizedBuildingID).csv")
                try? csv.write(to: csvURL, atomically: true, encoding: .utf8)

                let pdf = ESPMExporter.generateLADBSChecklistPDF(
                    for: snapshot,
                    issues: currentIssues,
                    cloudModelName: cloudModel
                )
                let pdfURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent("Wattwalk_Compliance_ASHRAE211_\(snapshot.normalizedBuildingID).pdf")
                try? pdf.write(to: pdfURL, options: [.atomic])
                return (csvURL, pdfURL, pdf)
            }.value
            if !Task.isCancelled {
                cachedCSVURL = result.0
                cachedPDFURL = result.1
                cachedPDFData = result.2
            }
        }
        .sheet(isPresented: $showPDFPreview) {
            if let data = cachedPDFData {
                PDFDossierPreviewSheet(pdfData: data, title: "Compliance & ASHRAE II Dossier")
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { isFieldFocused = false }
                    .fontWeight(.semibold)
            }
        }
    }

    private var penaltyGuardHeroCard: some View {
        WWCard(accentBorder: (gatesCompleted == 3 ? WWTheme.patina : WWTheme.crimson).opacity(0.42)) {
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    WWPulseDot(color: gatesCompleted == 3 ? WWTheme.patina : WWTheme.crimson, size: 6)
                    Text("LADBS PENALTY GUARD · JUNE 1")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(0.6)
                        .foregroundStyle(gatesCompleted == 3 ? WWTheme.patina : WWTheme.crimson)
                }
                Spacer()
                Text("\(gatesCompleted)/3 GATES")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .contentTransition(.numericText())
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(WWTheme.surfaceSubtle, in: Capsule())
                    .foregroundStyle(WWTheme.inkPrimary)
            }

            // Segmented 3-Gate Calibrated Bar
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index < gatesCompleted ? WWTheme.patina : WWTheme.borderStrong.opacity(0.45))
                        .frame(height: 6)
                }
            }

            WWSovereignSeal(label: "0B PII · READY FOR FILING")

            WWPerforatedDivider()

            Text("Annual fee is $64.66 ($61 + 6% surcharge) due June 1. Missing the deadline triggers a $202 fine escalating +250% to $707 after 30 days plus building permit holds.")
                .font(.system(size: 12.5))
                .foregroundStyle(WWTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func gateBox<Content: View>(
        number: String,
        title: String,
        portalDisplay: String,
        portalURL: URL,
        completed: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(number)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(completed ? WWTheme.patina.opacity(0.14) : WWTheme.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(completed ? WWTheme.patina.opacity(0.32) : WWTheme.border, lineWidth: 0.8))
                    .foregroundStyle(completed ? WWTheme.patina : WWTheme.inkPrimary)

                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(WWTheme.inkPrimary)

                Spacer()

                Image(systemName: completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(completed ? WWTheme.patina : WWTheme.inkTertiary)
            }

            Link(destination: portalURL) {
                HStack(spacing: 5) {
                    Text(portalDisplay)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .underline()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .semibold))
                }
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .foregroundStyle(WWTheme.copperInk)
            }
            .accessibilityLabel("Open \(portalDisplay) in Safari")

            content()
        }
        .padding(12)
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(completed ? WWTheme.patina.opacity(0.32) : WWTheme.border, lineWidth: 0.9)
        )
    }

    private func showCopied(_ message: String) {
        WWHaptics.success()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
            copiedMessage = message
        }
        Task {
            try? await Task.sleep(for: .seconds(3))
            if copiedMessage == message {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                    copiedMessage = nil
                }
            }
        }
    }
}
