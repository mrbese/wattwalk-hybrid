import SwiftUI
import UIKit

struct Step4ExportView: View {
    @Binding var building: EBEWEBuilding
    @State private var copiedMessage: String?
    @State private var showXMLPreview = false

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

    private var propertyCSVURL: URL? {
        let csv = ESPMExporter.generatePropertySetupCSV(for: building)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ESPM_Property_\(building.normalizedBuildingID).csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private var checklistPDFURL: URL? {
        let pdf = ESPMExporter.generateLADBSChecklistPDF(for: building, issues: issues)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("LADBS_Checklist_\(building.normalizedBuildingID).pdf")
        try? pdf.write(to: url, options: [.atomic])
        return url
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let copiedMessage {
                    WWToastBanner(message: copiedMessage, systemImage: "doc.on.clipboard.fill")
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // LADBS Penalty Guard & 3-Gate Hero Card
                penaltyGuardHeroCard

                // Property ID Quick-Copy & CSV Card
                WWCard {
                    WWSectionHeader(
                        eyebrow: "EPA Portfolio Manager",
                        title: "Property Setup & Standard ID",
                        systemImage: "building.columns.fill",
                        policyColor: WWTheme.emeraldDeep
                    )

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("LOS ANGELES BUILDING ID")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(WWTheme.inkSecondary)
                            Text(building.normalizedBuildingID)
                                .font(.system(size: 20, weight: .bold, design: .monospaced))
                                .foregroundStyle(WWTheme.inkPrimary)
                        }
                        Spacer()
                        Button {
                            UIPasteboard.general.string = building.normalizedBuildingID
                            showCopied("Copied 12-digit Building ID \(building.normalizedBuildingID).")
                        } label: {
                            Label("Copy ID", systemImage: "doc.on.doc.fill")
                                .font(.system(size: 12.5, weight: .bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(WWTheme.volt, in: Capsule())
                                .foregroundStyle(WWTheme.voltInk)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    if let csvURL = propertyCSVURL {
                        ShareLink(item: csvURL) {
                            HStack {
                                Image(systemName: "square.and.arrow.up")
                                Text("Share ESPM Property Setup CSV")
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(WWTheme.emeraldDeep.opacity(0.13), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(WWTheme.emeraldDeep.opacity(0.28), lineWidth: 1)
                            )
                            .foregroundStyle(WWTheme.emeraldDeep)
                        }
                    }
                }

                // 1-Tap Copy-Paste TSV Grids
                WWCard {
                    WWSectionHeader(
                        eyebrow: "Manage Bills",
                        title: "1-Tap ESPM Copy-Paste TSV Grids",
                        systemImage: "tablecells.fill",
                        policyColor: WWTheme.cobalt
                    )

                    if meterTSVs.isEmpty {
                        Text("Import utility bills in Step 3 to generate meter-by-meter TSV copy-paste grids.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(WWTheme.inkSecondary)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(meterTSVs, id: \.meterTitle) { entry in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.meterTitle)
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(WWTheme.inkPrimary)
                                        Text("\(max(0, entry.tsv.split(separator: "\n").count - 1)) billing rows formatted for ESPM paste")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(WWTheme.inkSecondary)
                                    }
                                    Spacer(minLength: 8)
                                    Button {
                                        UIPasteboard.general.string = entry.tsv
                                        showCopied("Copied TSV for \(entry.meterTitle).")
                                    } label: {
                                        Text("Copy TSV")
                                            .font(.system(size: 12, weight: .bold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(WWTheme.emeraldSolid, in: Capsule())
                                            .foregroundStyle(.white)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(11)
                                .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(WWTheme.border, lineWidth: 1)
                                )
                            }
                        }
                    }
                }

                // Interactive 3-Gate LADBS Submission Checklist
                WWCard {
                    WWSectionHeader(
                        eyebrow: "LADBS Filing",
                        title: "3-Gate Compliance Checklist",
                        systemImage: "checklist.checked",
                        policyTag: "\(gatesCompleted)/3 GATES",
                        policyColor: gatesCompleted == 3 ? WWTheme.emeraldDeep : WWTheme.amber
                    )

                    WWFieldContainer(label: "Shared Corporate Portal Email") {
                        TextField("compliance@building.com", text: $building.checklist.sharedCorporatePortalEmail)
                            .font(.system(size: 13.5, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)
                    }

                    VStack(spacing: 10) {
                        // Gate 1
                        gateBox(
                            number: "GATE 1",
                            title: "LADBS Registration ($64.66)",
                            portal: "ladbsservices2.lacity.org/EBEWE",
                            completed: building.checklist.ladbsRegistrationFeePaid
                        ) {
                            Toggle("$64.66 LADBS Registration Paid", isOn: $building.checklist.ladbsRegistrationFeePaid)
                                .font(.system(size: 13, weight: .semibold))
                                .tint(WWTheme.emerald)

                            HStack(spacing: 8) {
                                WWFieldContainer(label: "Receipt #") {
                                    TextField("LADBS Receipt #", text: $building.checklist.ladbsRegistrationReceiptNumber)
                                        .font(.system(size: 13, design: .monospaced))
                                }
                                WWFieldContainer(label: "LADWP Admin ID") {
                                    TextField("Property Admin ID", text: $building.checklist.ladbsPropertyAdminID)
                                        .font(.system(size: 13, design: .monospaced))
                                }
                            }
                        }

                        // Gate 2
                        gateBox(
                            number: "GATE 2",
                            title: "EPA Portfolio Manager DQC",
                            portal: "portfoliomanager.energystar.gov",
                            completed: building.checklist.espmWholeBuildingMetersAssociated && building.checklist.espmDataQualityCheckerPassed
                        ) {
                            Toggle("Whole-Property Meters Associated", isOn: $building.checklist.espmWholeBuildingMetersAssociated)
                                .font(.system(size: 13, weight: .semibold))
                                .tint(WWTheme.emerald)
                            Toggle("ESPM 12/31 Data Quality Checker Passed", isOn: $building.checklist.espmDataQualityCheckerPassed)
                                .font(.system(size: 13, weight: .semibold))
                                .tint(WWTheme.emerald)
                        }

                        // Gate 3
                        gateBox(
                            number: "GATE 3",
                            title: "LADBS Data Request Transmission",
                            portal: "dbs.lacity.gov/benchmarking\(building.reportingYear)",
                            completed: building.checklist.ladbsDataRequestTransmitted
                        ) {
                            Toggle("Data Request Transmitted to LADBS", isOn: $building.checklist.ladbsDataRequestTransmitted)
                                .font(.system(size: 13, weight: .semibold))
                                .tint(WWTheme.emerald)
                        }
                    }

                    if let pdfURL = checklistPDFURL {
                        ShareLink(item: pdfURL) {
                            HStack {
                                Image(systemName: "doc.richtext.fill")
                                Text("Share LADBS 3-Gate Compliance PDF")
                                Spacer()
                                Image(systemName: "square.and.arrow.up")
                            }
                            .font(.system(size: 14, weight: .heavy))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(WWTheme.volt, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(WWTheme.voltInk)
                        }
                    }
                }

                // Collapsible ESPM v27.0 XML Preview
                WWCard {
                    Button {
                        WWHaptics.light()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            showXMLPreview.toggle()
                        }
                    } label: {
                        HStack {
                            WWSectionHeader(
                                eyebrow: "API Payload",
                                title: "ESPM Web Services v27.0 XML",
                                systemImage: "chevron.left.forwardslash.chevron.right",
                                policyColor: WWTheme.inkSecondary
                            )
                            Image(systemName: showXMLPreview ? "chevron.up" : "chevron.down")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(WWTheme.inkSecondary)
                        }
                    }
                    .buttonStyle(.plain)

                    if showXMLPreview {
                        let xml = ESPMExporter.generateESPMv27XMLPreview(for: building)
                        ScrollView(.horizontal, showsIndicators: true) {
                            Text(xml)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(WWTheme.inkPrimary)
                                .textSelection(.enabled)
                                .padding(10)
                        }
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        Button {
                            UIPasteboard.general.string = xml
                            showCopied("Copied ESPM v27.0 XML preview.")
                        } label: {
                            Label("Copy v27.0 XML", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(WWActionButtonStyle(variant: .outline))
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 20)
        }
        .scrollContentBackground(.hidden)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: copiedMessage)
    }

    private var penaltyGuardHeroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    WWPulseDot(color: gatesCompleted == 3 ? WWTheme.volt : WWTheme.crimson, size: 6)
                    Text("LADBS PENALTY GUARD · JUNE 1")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(1.0)
                        .foregroundStyle(gatesCompleted == 3 ? WWTheme.volt : WWTheme.crimson)
                }
                Spacer()
                Text("\(gatesCompleted)/3 GATES")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .contentTransition(.numericText())
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .foregroundStyle(.white)
            }

            // Segmented 3-Gate Glowing Progress Bar
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index < gatesCompleted ? WWTheme.volt : Color.white.opacity(0.14))
                        .shadow(color: index < gatesCompleted ? WWTheme.volt.opacity(0.55) : .clear, radius: 5)
                        .frame(height: 6)
                }
            }

            WWPerforatedDivider(color: Color.white.opacity(0.15))

            Text("Annual fee is $64.66 ($61 + 6% surcharge) due June 1. Missing the deadline triggers a $202 fine escalating +250% to $707 after 30 days plus building permit holds.")
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.082, green: 0.094, blue: 0.125),
                                Color(red: 0.043, green: 0.051, blue: 0.071),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                RadialGradient(
                    colors: [(gatesCompleted == 3 ? WWTheme.volt : WWTheme.crimson).opacity(0.16), .clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 180
                )
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    (gatesCompleted == 3 ? WWTheme.volt : WWTheme.crimson).opacity(0.42),
                    lineWidth: 1.25
                )
        )
    }

    private func gateBox<Content: View>(
        number: String,
        title: String,
        portal: String,
        completed: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(number)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background((completed ? WWTheme.emeraldDeep : WWTheme.brandNavy).opacity(0.12), in: Capsule())
                    .foregroundStyle(completed ? WWTheme.emeraldDeep : WWTheme.inkPrimary)

                Text(title)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(WWTheme.inkPrimary)

                Spacer()

                Image(systemName: completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(completed ? WWTheme.emerald : WWTheme.inkSecondary.opacity(0.45))
            }

            Text(portal)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(WWTheme.cobalt)

            content()
        }
        .padding(12)
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(completed ? WWTheme.emerald.opacity(0.35) : WWTheme.border, lineWidth: 1)
        )
    }

    private func showCopied(_ message: String) {
        WWHaptics.success()
        copiedMessage = message
        Task {
            try? await Task.sleep(for: .seconds(3))
            if copiedMessage == message {
                copiedMessage = nil
            }
        }
    }
}
