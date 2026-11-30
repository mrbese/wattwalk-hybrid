import SwiftUI
import UIKit

struct Step1IntakeView: View {
    let store: BenchmarkStore
    @Binding var building: EBEWEBuilding
    var onContinue: (() -> Void)? = nil

    @State private var copiedNotice: String?
    @State private var showExemptions = false
    @FocusState private var isNumericFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var idNorm: EBEWERulesEngine.BuildingIDNormalization {
        EBEWERulesEngine.normalizeBuildingID(building.rawBuildingID)
    }

    private var eligibility: EBEWERulesEngine.EligibilityReport {
        EBEWERulesEngine.evaluateEligibility(for: building)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                eligibilityHeroCard

                // LADBS Building ID & NTC Parity Card
                WWCard {
                    WWSectionHeader(
                        eyebrow: "01 · Notice to Comply",
                        title: "LADBS Building ID & Address",
                        systemImage: "number.square.fill",
                        policyTag: "LOCAL RULES",
                        policyColor: WWTheme.patina
                    )

                    WWFieldContainer(label: "Raw Building ID", hint: "12 digits or T00021") {
                        TextField("e.g. T00021", text: $building.rawBuildingID)
                            .font(.system(size: 15, weight: .semibold, design: .monospaced))
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled(true)
                    }

                    // Visual Normalization Preview
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("NORMALIZED 12-DIGIT ID")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .tracking(0.5)
                                .foregroundStyle(WWTheme.inkTertiary)

                            Text(idNorm.normalizedID.isEmpty ? "Invalid Building ID" : idNorm.normalizedID)
                                .font(.system(size: 18, weight: .bold, design: .monospaced))
                                .foregroundStyle(idNorm.isValid12Digit ? WWTheme.patina : WWTheme.crimson)
                        }

                        Spacer()

                        Image(systemName: idNorm.isValid12Digit ? "checkmark.seal.fill" : "xmark.octagon.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(idNorm.isValid12Digit ? WWTheme.patina : WWTheme.crimson)
                    }
                    .padding(12)
                    .background(
                        (idNorm.isValid12Digit ? WWTheme.patina : WWTheme.crimson).opacity(0.09),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder((idNorm.isValid12Digit ? WWTheme.patina : WWTheme.crimson).opacity(0.24), lineWidth: 0.9)
                    )

                    if idNorm.wasTemporaryID {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(WWTheme.patina)
                            Text("Legacy T-prefixed ID normalized to 999... per LADBS NTC rule.")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(WWTheme.patina)
                        }
                    }

                    HStack(spacing: 10) {
                        WWFieldContainer(label: "Street Address") {
                            TextField("Street Address", text: $building.address)
                                .font(.system(size: 15, weight: .medium))
                        }
                        .layoutPriority(1)

                        WWFieldContainer(label: "5-Digit ZIP") {
                            TextField("90010", text: $building.postalCode)
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .keyboardType(.numberPad)
                                .focused($isNumericFocused)
                        }
                        .frame(minWidth: 96, idealWidth: 116, maxWidth: 132)
                    }
                }

                // CBC vs ESPM Floor Area & Scope
                WWCard {
                    WWSectionHeader(
                        eyebrow: "02 · Property Scope",
                        title: "CBC vs ESPM Area & Meters",
                        systemImage: "square.split.2x2.fill",
                        policyColor: WWTheme.silver
                    )

                    HStack(spacing: 10) {
                        WWFieldContainer(label: "CBC (ft²)", hint: "+ Parking") {
                            TextField("84500", value: $building.cbcGrossSqFt, format: .number)
                                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                .keyboardType(.numberPad)
                                .focused($isNumericFocused)
                        }

                        WWFieldContainer(label: "ESPM (ft²)", hint: "No Parking") {
                            TextField("72000", value: $building.espmGrossSqFt, format: .number)
                                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                .keyboardType(.numberPad)
                                .focused($isNumericFocused)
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
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Spacer()
                                Text(String(building.reportingYear))
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkPrimary)
                            }
                        }
                        .padding(.vertical, 8)

                        Divider().overlay(WWTheme.border)

                        Stepper(value: $building.residentialAccountCount, in: 0...500) {
                            HStack {
                                Text("Residential Accounts")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Spacer()
                                Text("\(building.residentialAccountCount)")
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkPrimary)
                            }
                        }
                        .padding(.vertical, 8)

                        Divider().overlay(WWTheme.border)

                        Toggle("Has Physical Gas Meter", isOn: $building.hasPhysicalGasMeter)
                            .font(.system(size: 14, weight: .medium))
                            .tint(WWTheme.patina)
                            .padding(.vertical, 8)

                        Divider().overlay(WWTheme.border)

                        Toggle("Enrolled in LADWP Water Sync", isOn: $building.enrolledLADWPWholeBuildingWaterSync)
                            .font(.system(size: 14, weight: .medium))
                            .tint(WWTheme.patina)
                            .padding(.vertical, 8)
                    }
                }

                // Exemptions & Time Extensions Card
                WWCard {
                    Button {
                        WWHaptics.light()
                        if reduceMotion {
                            showExemptions.toggle()
                        } else {
                            withAnimation(.spring(duration: 0.3, bounce: 0.12)) {
                                showExemptions.toggle()
                            }
                        }
                    } label: {
                        HStack {
                            WWSectionHeader(
                                eyebrow: "03 · Special Pathways",
                                title: "Exemptions & Time Extensions",
                                systemImage: "doc.badge.gearshape.fill",
                                policyColor: WWTheme.amber
                            )
                            Image(systemName: "chevron.down")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(WWTheme.inkSecondary)
                                .rotationEffect(.degrees(showExemptions ? 180 : 0))
                        }
                    }
                    .buttonStyle(.plain)

                    if showExemptions {
                        Divider().overlay(WWTheme.border)

                        Toggle("Owner believes <50% occupancy / 100% vacancy exempts building", isOn: $building.exemption.claimsLowOccupancyOnly)
                            .font(.system(size: 13.5, weight: .medium))
                            .tint(WWTheme.crimson)

                        if let warning = eligibility.lowOccupancyWarning {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(WWTheme.crimson)
                                    .padding(.top, 1)
                                Text(warning)
                                    .font(.system(size: 12.5, weight: .semibold))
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
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(WWTheme.amber)
                            Text(building.exemption.selectedPathway.requiredProof)
                                .font(.system(size: 12.5))
                                .foregroundStyle(WWTheme.inkSecondary)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        WWFieldContainer(label: "Supporting Notes") {
                            TextField("Add permit numbers or documentation notes", text: $building.exemption.supportingNotes, axis: .vertical)
                                .font(.system(size: 14))
                                .lineLimit(2...4)
                        }

                        if let draft = eligibility.exemptionEmailBody {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("LADBS EMAIL DRAFT")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkTertiary)

                                Text(draft)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkPrimary)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(WWTheme.border, lineWidth: 0.9)
                                    )

                                Button {
                                    UIPasteboard.general.string = draft
                                    showCopied("Copied ladbs.ebewe@lacity.org email draft.")
                                } label: {
                                    Label("Copy LADBS Email Draft", systemImage: "doc.on.doc")
                                }
                                .buttonStyle(WWActionButtonStyle(variant: .outline))
                            }
                        }
                    }
                }

                // Phase II A/RCx 5-Year Due Date + Hybrid LiDAR/Gemini Conditioned Area Bar
                PhaseIIDueDateAndSpatialBarCard(building: $building, store: store)

                if let onContinue {
                    Button {
                        WWHaptics.medium()
                        onContinue()
                    } label: {
                        HStack {
                            Text("Continue to Field Walk")
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.system(size: 14, weight: .semibold))
                        }
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .copper))
                    .padding(.top, 4)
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
            if let copiedNotice {
                WWToastBanner(message: copiedNotice, systemImage: "doc.on.clipboard.fill", tint: WWTheme.patina)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .transition(.opacity)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { isNumericFocused = false }
                    .fontWeight(.semibold)
            }
        }
    }

    private func showCopied(_ message: String) {
        WWHaptics.success()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
            copiedNotice = message
        }
        Task {
            try? await Task.sleep(for: .seconds(3))
            if copiedNotice == message {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                    copiedNotice = nil
                }
            }
        }
    }

    private var eligibilityHeroCard: some View {
        WWCard(accentBorder: (eligibility.isCovered ? WWTheme.patina : WWTheme.border).opacity(0.45)) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    Circle()
                        .fill((eligibility.isCovered ? WWTheme.patina : WWTheme.inkSecondary).opacity(0.14))
                        .frame(width: 38, height: 38)
                    Image(systemName: eligibility.isCovered ? "checkmark.shield.fill" : "info.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(eligibility.isCovered ? WWTheme.patina : WWTheme.inkSecondary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("ON-DEVICE ELIGIBILITY VERDICT")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(0.6)
                        .foregroundStyle(WWTheme.copperInk)

                    Text(
                        eligibility.isCovered
                            ? "Covered under LA EBEWE (>= \(eligibility.thresholdSqFt.formatted()) ft² CBC)"
                            : "Below \(eligibility.thresholdSqFt.formatted()) ft² CBC threshold"
                    )
                    .font(.system(size: 16, weight: .medium, design: .serif))
                    .foregroundStyle(WWTheme.inkPrimary)
                }
                Spacer(minLength: 0)
            }

            if eligibility.satisfiesAB802 {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(WWTheme.silver)
                    Text("2026 CEC Rule: Filing LA EBEWE automatically satisfies California AB 802 (>= 50k ft²).")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(WWTheme.inkSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if let parkingNote = eligibility.standaloneParkingNote {
                HStack(spacing: 6) {
                    Image(systemName: "car.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(WWTheme.amber)
                    Text(parkingNote)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(WWTheme.amber)
                }
            }
        }
    }

    private func labeledPickerRow<P: View>(_ title: String, @ViewBuilder picker: () -> P) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(WWTheme.inkPrimary)
            Spacer()
            picker()
                .tint(WWTheme.copperInk)
        }
        .padding(.vertical, 6)
    }
}
