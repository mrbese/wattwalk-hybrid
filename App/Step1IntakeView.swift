import SwiftUI
import UIKit

struct Step1IntakeView: View {
    @Binding var building: EBEWEBuilding
    @State private var copiedNotice: String?

    private var idNorm: EBEWERulesEngine.BuildingIDNormalization {
        EBEWERulesEngine.normalizeBuildingID(building.rawBuildingID)
    }

    private var eligibility: EBEWERulesEngine.EligibilityReport {
        EBEWERulesEngine.evaluateEligibility(for: building)
    }

    var body: some View {
        Form {
            Section("LADBS Building ID & NTC Parity") {
                TextField("Raw Building ID (12 digits or T00021)", text: $building.rawBuildingID)
                    .textInputAutocapitalization(.characters)

                HStack {
                    Text("Normalized 12-Digit ID")
                    Spacer()
                    Text(idNorm.normalizedID.isEmpty ? "Invalid" : idNorm.normalizedID)
                        .font(.body.monospaced())
                        .foregroundStyle(idNorm.isValid12Digit ? .green : .red)
                }

                if idNorm.wasTemporaryID {
                    Label("Legacy T-prefixed ID normalized to 999... per LADBS rule", systemImage: "checkmark.seal.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }

                TextField("Street Address", text: $building.address)
                TextField("5-Digit ZIP (NTC Box 1)", text: $building.postalCode)
                    .keyboardType(.numberPad)
            }

            Section("CBC vs ESPM Floor Area & Scope") {
                Picker("Ownership", selection: $building.ownership) {
                    ForEach(OwnershipClassification.allCases, id: \.self) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                Picker("Primary Type", selection: $building.primaryType) {
                    ForEach(PrimaryPropertyType.allCases, id: \.self) { item in
                        Text(item.displayName).tag(item)
                    }
                }

                Stepper("Reporting Year: \(building.reportingYear)", value: $building.reportingYear, in: 2023...2027)
                LabeledContent("CBC Gross Sq Ft (incl. parking)") {
                    TextField("CBC GFA", value: $building.cbcGrossSqFt, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("ESPM Gross Sq Ft (excl. parking)") {
                    TextField("ESPM GFA", value: $building.espmGrossSqFt, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                Toggle("Has Physical Gas Meter", isOn: $building.hasPhysicalGasMeter)
                Stepper("Residential Accounts: \(building.residentialAccountCount)", value: $building.residentialAccountCount, in: 0...500)
                Toggle("Enrolled in LADWP Water Sync", isOn: $building.enrolledLADWPWholeBuildingWaterSync)
            }

            Section("Eligibility Verdict (On-Device Rules)") {
                Label(
                    eligibility.isCovered
                        ? "Covered under LA EBEWE (>= \(eligibility.thresholdSqFt) sq ft CBC GFA)"
                        : "Below \(eligibility.thresholdSqFt) sq ft CBC GFA threshold",
                    systemImage: eligibility.isCovered ? "checkmark.circle.fill" : "info.circle"
                )
                .foregroundStyle(eligibility.isCovered ? .green : .secondary)

                if eligibility.satisfiesAB802 {
                    Label("2026 CEC Rule: Filing LA EBEWE automatically satisfies California AB 802 (>= 50k sq ft).", systemImage: "checkmark.shield.fill")
                        .font(.caption)
                        .foregroundStyle(.blue)
                }

                if let parkingNote = eligibility.standaloneParkingNote {
                    Text(parkingNote)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                DisclosureGroup("Exemptions & Time Extensions (No PE Required)") {
                    Toggle("Owner believes <50% occupancy / 100% vacancy exempts building", isOn: $building.exemption.claimsLowOccupancyOnly)

                    if let warning = eligibility.lowOccupancyWarning {
                        Text(warning)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                    }

                    Picker("Pathway", selection: $building.exemption.selectedPathway) {
                        ForEach(ExemptionPathway.allCases, id: \.self) { pathway in
                            Text(pathway.displayName).tag(pathway)
                        }
                    }

                    Text("Basis: \(building.exemption.selectedPathway.codeBasis)")
                        .font(.caption.weight(.semibold))
                    Text(building.exemption.selectedPathway.requiredProof)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    TextField("Supporting Notes", text: $building.exemption.supportingNotes, axis: .vertical)
                        .lineLimit(2...4)

                    if let draft = eligibility.exemptionEmailBody {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(draft)
                                .font(.caption2.monospaced())
                                .padding(8)
                                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8))

                            Button("Copy ladbs.ebewe@lacity.org Email Draft") {
                                UIPasteboard.general.string = draft
                                copiedNotice = "Copied LADBS email draft."
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }

                if let copiedNotice {
                    Text(copiedNotice)
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
        }
    }
}
