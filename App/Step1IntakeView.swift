import SwiftUI
import UIKit

struct Step1IntakeView: View {
    @Binding var building: EBEWEBuilding
    var onContinue: (() -> Void)? = nil

    @State private var copiedNotice: String?
    @State private var showExemptions = false

    private var idNorm: EBEWERulesEngine.BuildingIDNormalization {
        EBEWERulesEngine.normalizeBuildingID(building.rawBuildingID)
    }

    private var eligibility: EBEWERulesEngine.EligibilityReport {
        EBEWERulesEngine.evaluateEligibility(for: building)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Live Eligibility Verdict Banner
                eligibilityHeroCard

                // LADBS Building ID & NTC Parity Card
                WWCard {
                    WWSectionHeader(
                        eyebrow: "Notice to Comply",
                        title: "LADBS Building ID & Address",
                        systemImage: "number.square.fill",
                        policyTag: "LOCAL RULES",
                        policyColor: WWTheme.emerald
                    )

                    WWFieldContainer(label: "Raw Building ID", hint: "12 digits or T00021") {
                        TextField("e.g. T00021", text: $building.rawBuildingID)
                            .font(.system(size: 15, weight: .semibold, design: .monospaced))
                            .textInputAutocapitalization(.characters)
                    }

                    // Visual Normalization Preview
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("NORMALIZED 12-DIGIT ID")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .tracking(0.6)
                                .foregroundStyle(WWTheme.inkSecondary)

                            Text(idNorm.normalizedID.isEmpty ? "Invalid Building ID" : idNorm.normalizedID)
                                .font(.system(size: 18, weight: .bold, design: .monospaced))
                                .foregroundStyle(idNorm.isValid12Digit ? WWTheme.emeraldDeep : WWTheme.crimson)
                        }

                        Spacer()

                        Image(systemName: idNorm.isValid12Digit ? "checkmark.seal.fill" : "xmark.octagon.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(idNorm.isValid12Digit ? WWTheme.emerald : WWTheme.crimson)
                    }
                    .padding(12)
                    .background(
                        (idNorm.isValid12Digit ? WWTheme.emerald : WWTheme.crimson).opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder((idNorm.isValid12Digit ? WWTheme.emerald : WWTheme.crimson).opacity(0.24), lineWidth: 1)
                    )

                    if idNorm.wasTemporaryID {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(WWTheme.emeraldDeep)
                            Text("Legacy T-prefixed ID normalized to 999... per LADBS NTC rule.")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(WWTheme.emeraldDeep)
                        }
                    }

                    HStack(spacing: 10) {
                        WWFieldContainer(label: "Street Address") {
                            TextField("Street Address", text: $building.address)
                                .font(.system(size: 14, weight: .medium))
                        }

                        WWFieldContainer(label: "5-Digit ZIP") {
                            TextField("90010", text: $building.postalCode)
                                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                .keyboardType(.numberPad)
                        }
                        .frame(width: 112)
                    }
                }

                // CBC vs ESPM Floor Area & Scope
                WWCard {
                    WWSectionHeader(
                        eyebrow: "Property Scope",
                        title: "CBC vs ESPM Area & Meters",
                        systemImage: "square.split.2x2.fill",
                        policyColor: WWTheme.cobalt
                    )

                    // Side-by-side Floor Area Comparison
                    HStack(spacing: 10) {
                        WWFieldContainer(label: "CBC Gross Sq Ft", hint: "Incl. parking") {
                            TextField("84500", value: $building.cbcGrossSqFt, format: .number)
                                .font(.system(size: 16, weight: .bold, design: .monospaced))
                                .keyboardType(.numberPad)
                        }

                        WWFieldContainer(label: "ESPM Gross Sq Ft", hint: "Excl. parking") {
                            TextField("72000", value: $building.espmGrossSqFt, format: .number)
                                .font(.system(size: 16, weight: .bold, design: .monospaced))
                                .keyboardType(.numberPad)
                        }
                    }

                    VStack(spacing: 0) {
                        labeledPickerRow("Ownership") {
                            Picker("Ownership", selection: $building.ownership) {
                                ForEach(OwnershipClassification.allCases, id: \.self) { item in
                                    Text(item.displayName).tag(item)
                                }
                            }
                            .pickerStyle(.menu)
                        }

                        Divider().overlay(WWTheme.border)

                        labeledPickerRow("Primary Type") {
                            Picker("Primary Type", selection: $building.primaryType) {
                                ForEach(PrimaryPropertyType.allCases, id: \.self) { item in
                                    Text(item.displayName).tag(item)
                                }
                            }
                            .pickerStyle(.menu)
                        }

                        Divider().overlay(WWTheme.border)

                        Stepper(value: $building.reportingYear, in: 2023...2027) {
                            HStack {
                                Text("Reporting Year")
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Spacer()
                                Text(String(building.reportingYear))
                                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkPrimary)
                            }
                        }
                        .padding(.vertical, 8)

                        Divider().overlay(WWTheme.border)

                        Stepper(value: $building.residentialAccountCount, in: 0...500) {
                            HStack {
                                Text("Residential Accounts")
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Spacer()
                                Text("\(building.residentialAccountCount)")
                                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkPrimary)
                            }
                        }
                        .padding(.vertical, 8)

                        Divider().overlay(WWTheme.border)

                        Toggle("Has Physical Gas Meter", isOn: $building.hasPhysicalGasMeter)
                            .font(.system(size: 13.5, weight: .medium))
                            .tint(WWTheme.emerald)
                            .padding(.vertical, 8)

                        Divider().overlay(WWTheme.border)

                        Toggle("Enrolled in LADWP Water Sync", isOn: $building.enrolledLADWPWholeBuildingWaterSync)
                            .font(.system(size: 13.5, weight: .medium))
                            .tint(WWTheme.emerald)
                            .padding(.vertical, 8)
                    }
                }

                // Exemptions & Time Extensions Card
                WWCard {
                    Button {
                        WWHaptics.light()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            showExemptions.toggle()
                        }
                    } label: {
                        HStack {
                            WWSectionHeader(
                                eyebrow: "Special Pathways",
                                title: "Exemptions & Time Extensions",
                                systemImage: "doc.badge.gearshape.fill",
                                policyColor: WWTheme.amber
                            )
                            Image(systemName: showExemptions ? "chevron.up" : "chevron.down")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(WWTheme.inkSecondary)
                        }
                    }
                    .buttonStyle(.plain)

                    if showExemptions {
                        Divider().overlay(WWTheme.border)

                        Toggle("Owner believes <50% occupancy / 100% vacancy exempts building", isOn: $building.exemption.claimsLowOccupancyOnly)
                            .font(.system(size: 13, weight: .medium))
                            .tint(WWTheme.crimson)

                        if let warning = eligibility.lowOccupancyWarning {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(WWTheme.crimson)
                                    .padding(.top, 1)
                                Text(warning)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(WWTheme.crimson)
                            }
                            .padding(10)
                            .background(WWTheme.crimson.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        labeledPickerRow("Pathway") {
                            Picker("Pathway", selection: $building.exemption.selectedPathway) {
                                ForEach(ExemptionPathway.allCases, id: \.self) { pathway in
                                    Text(pathway.displayName).tag(pathway)
                                }
                            }
                            .pickerStyle(.menu)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("BASIS: \(building.exemption.selectedPathway.codeBasis)")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(WWTheme.amber)
                            Text(building.exemption.selectedPathway.requiredProof)
                                .font(.system(size: 12))
                                .foregroundStyle(WWTheme.inkSecondary)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        WWFieldContainer(label: "Supporting Notes") {
                            TextField("Add permit numbers or documentation notes", text: $building.exemption.supportingNotes, axis: .vertical)
                                .font(.system(size: 13))
                                .lineLimit(2...4)
                        }

                        if let draft = eligibility.exemptionEmailBody {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("LADBS EMAIL DRAFT")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkSecondary)

                                Text(draft)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(WWTheme.border, lineWidth: 1)
                                    )

                                Button {
                                    UIPasteboard.general.string = draft
                                    WWHaptics.success()
                                    copiedNotice = "Copied ladbs.ebewe@lacity.org email draft."
                                } label: {
                                    Label("Copy LADBS Email Draft", systemImage: "doc.on.doc.fill")
                                }
                                .buttonStyle(WWActionButtonStyle(variant: .primary(WWTheme.brandNavy)))
                            }
                        }
                    }
                }

                if let copiedNotice {
                    WWToastBanner(message: copiedNotice)
                }

                if let onContinue {
                    Button {
                        WWHaptics.light()
                        onContinue()
                    } label: {
                        HStack {
                            Text("Continue to Step 2: Field Walk")
                            Spacer()
                            Image(systemName: "arrow.right")
                        }
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .primary(WWTheme.brandNavy)))
                    .padding(.top, 4)
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(WWTheme.canvas)
    }

    private var eligibilityHeroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    Circle()
                        .fill((eligibility.isCovered ? WWTheme.emerald : WWTheme.inkSecondary).opacity(0.16))
                        .frame(width: 38, height: 38)
                    Image(systemName: eligibility.isCovered ? "checkmark.shield.fill" : "info.circle.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(eligibility.isCovered ? WWTheme.emeraldDeep : WWTheme.inkSecondary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("ON-DEVICE ELIGIBILITY VERDICT")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(WWTheme.inkSecondary)

                    Text(
                        eligibility.isCovered
                            ? "Covered under LA EBEWE (>= \(eligibility.thresholdSqFt.formatted()) sq ft CBC)"
                            : "Below \(eligibility.thresholdSqFt.formatted()) sq ft CBC threshold"
                    )
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(WWTheme.inkPrimary)
                }
                Spacer(minLength: 0)
            }

            if eligibility.satisfiesAB802 {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(WWTheme.cobalt)
                    Text("2026 CEC Rule: Filing LA EBEWE automatically satisfies California AB 802 (>= 50k sq ft).")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(WWTheme.cobalt)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WWTheme.cobalt.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if let parkingNote = eligibility.standaloneParkingNote {
                HStack(spacing: 6) {
                    Image(systemName: "car.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(WWTheme.amber)
                    Text(parkingNote)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(WWTheme.amber)
                }
            }
        }
        .padding(16)
        .background(WWTheme.surface, in: RoundedRectangle(cornerRadius: WWTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: WWTheme.cardRadius, style: .continuous)
                .strokeBorder((eligibility.isCovered ? WWTheme.emerald : WWTheme.border).opacity(0.35), lineWidth: 1.2)
        )
    }

    private func labeledPickerRow<P: View>(_ title: String, @ViewBuilder picker: () -> P) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(WWTheme.inkPrimary)
            Spacer()
            picker()
                .tint(WWTheme.cobalt)
        }
        .padding(.vertical, 6)
    }
}
