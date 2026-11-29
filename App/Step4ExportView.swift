import SwiftUI
import UIKit

struct Step4ExportView: View {
    @Binding var building: EBEWEBuilding
    @State private var copiedMessage: String?

    private var issues: [ValidationIssue] {
        EBEWERulesEngine.validateBuilding(building)
    }

    private var meterTSVs: [(meterTitle: String, tsv: String)] {
        ESPMExporter.generateMeterCopyPasteTSVs(for: building)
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
        Form {
            if let copiedMessage {
                Section {
                    Label(copiedMessage, systemImage: "doc.on.clipboard.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                }
            }

            Section("ESPM Property Setup & CSV Export") {
                HStack {
                    Text("Los Angeles Building ID")
                    Spacer()
                    Text(building.normalizedBuildingID)
                        .font(.body.monospaced().bold())
                    Button("Copy") {
                        UIPasteboard.general.string = building.normalizedBuildingID
                        copiedMessage = "Copied 12-digit Building ID \(building.normalizedBuildingID)."
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if let csvURL = propertyCSVURL {
                    ShareLink(item: csvURL) {
                        Label("Share ESPM Property Setup CSV", systemImage: "square.and.arrow.up")
                    }
                }
            }

            Section("ESPM Manage Bills: 1-Tap Copy-Paste TSV Grids") {
                if meterTSVs.isEmpty {
                    Text("Import utility bills in Step 3 to generate meter-by-meter TSV copy-paste grids.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(meterTSVs, id: \.meterTitle) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.meterTitle)
                                    .font(.caption.weight(.semibold))
                                Text("\(entry.tsv.split(separator: "\n").count - 1) billing rows ready for ESPM")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Copy TSV") {
                                UIPasteboard.general.string = entry.tsv
                                copiedMessage = "Copied TSV for \(entry.meterTitle)."
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
            }

            Section {
                DisclosureGroup("ESPM Web Services v27.0 XML Preview") {
                    let xml = ESPMExporter.generateESPMv27XMLPreview(for: building)
                    Text(xml)
                        .font(.caption2.monospaced())
                        .textSelection(.enabled)
                    Button("Copy v27.0 XML") {
                        UIPasteboard.general.string = xml
                        copiedMessage = "Copied ESPM v27.0 XML preview."
                    }
                    .buttonStyle(.bordered)
                }
            }

            Section("LADBS 3-Gate Submission & Penalty Guard") {
                Text("Fee: $64.66 ($61.00 + 6% surcharge) due June 1 at ladbsservices2.lacity.org/EBEWE. Missing June 1 triggers a flat $202 fine jumping +250% to $707 after 30 days plus building permit holds.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                TextField("Shared Corporate Portal Email", text: $building.checklist.sharedCorporatePortalEmail)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)

                Toggle("Gate 1: $64.66 LADBS Registration Paid", isOn: $building.checklist.ladbsRegistrationFeePaid)
                TextField("LADBS Receipt #", text: $building.checklist.ladbsRegistrationReceiptNumber)
                TextField("LADWP Property Admin ID", text: $building.checklist.ladbsPropertyAdminID)
                Toggle("Gate 2: ESPM Whole-Property Meters Associated", isOn: $building.checklist.espmWholeBuildingMetersAssociated)
                Toggle("Gate 2: ESPM 12/31 DQC Passed", isOn: $building.checklist.espmDataQualityCheckerPassed)
                Toggle("Gate 3: Data Request Transmitted (dbs.lacity.gov)", isOn: $building.checklist.ladbsDataRequestTransmitted)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Portal 1: ladbsservices2.lacity.org/EBEWE")
                    Text("Portal 2: portfoliomanager.energystar.gov")
                    Text("Portal 3: dbs.lacity.gov/benchmarking\(building.reportingYear)")
                }
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)

                if let pdfURL = checklistPDFURL {
                    ShareLink(item: pdfURL) {
                        Label("Share LADBS 3-Gate Compliance PDF", systemImage: "doc.richtext")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}
