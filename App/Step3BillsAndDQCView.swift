import SwiftUI
import UniformTypeIdentifiers

struct Step3BillsAndDQCView: View {
    @Bindable var store: BenchmarkStore
    @Binding var building: EBEWEBuilding
    var onContinue: (() -> Void)? = nil

    @State private var showingPDFImporter = false
    @State private var isImportingPDF = false
    @State private var isRunningRemediation = false
    @State private var importError: String?
    @State private var showAggregationHelper = false
    @State private var issueFilter: IssueFilter = .all
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum IssueFilter: String, CaseIterable {
        case all = "All"
        case blockers = "Blockers"
        case warnings = "Warnings"
    }

    private var issues: [ValidationIssue] {
        EBEWERulesEngine.validateBuilding(building)
    }

    private var filteredIssues: [ValidationIssue] {
        switch issueFilter {
        case .all: return issues
        case .blockers: return issues.filter { $0.severity.isBlockerLike }
        case .warnings: return issues.filter { !$0.severity.isBlockerLike }
        }
    }

    private var blockerCount: Int {
        issues.filter { $0.severity.isBlockerLike }.count
    }

    private var warningCount: Int {
        issues.filter { !$0.severity.isBlockerLike }.count
    }

    private var passedCount: Int {
        max(0, 17 - issues.count)
    }

    private var aggregation: EBEWERulesEngine.AggregationGuidance {
        EBEWERulesEngine.evaluateAggregationGuidance(for: building)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                pdfIngestionCard
                parsedMetersCard
                dqcScorecardCard
                ASHRAE211ReconciliationAndECMCard(building: $building, store: store)
                aggregationHelperCard

                if let onContinue {
                    Button {
                        WWHaptics.medium()
                        onContinue()
                    } label: {
                        HStack {
                            Text("Continue to 3-Gate Filing")
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.system(size: 14, weight: .semibold))
                        }
                    }
                    .buttonStyle(WWActionButtonStyle(variant: .copper))
                    .padding(.top, 2)
                }

                Color.clear
                    .frame(height: 44)
                    .accessibilityHidden(true)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollContentBackground(.hidden)
        .fileImporter(
            isPresented: $showingPDFImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer {
                    if accessing { url.stopAccessingSecurityScopedResource() }
                }
                do {
                    let data = try Data(contentsOf: url)
                    let name = url.lastPathComponent
                    Task {
                        isImportingPDF = true
                        await store.importPDFBill(buildingID: building.id, pdfData: data, filename: name)
                        isImportingPDF = false
                    }
                } catch {
                    importError = error.localizedDescription
                }
            case .failure(let error):
                importError = error.localizedDescription
            }
        }
    }

    // MARK: - PDF Ingestion

    private var pdfIngestionCard: some View {
        WWCard(
            accentBorder: WWTheme.borderStrong,
            scanningColor: isImportingPDF ? WWTheme.copperInk : nil
        ) {
            WWSectionHeader(
                eyebrow: "01 · Utility Ingestion",
                title: "LADWP & SoCalGas Multi-Page PDF",
                systemImage: "doc.text.magnifyingglass",
                policyTag: "ONLY_IN_CLOUD",
                policyColor: WWTheme.silver
            )

            Text("Extracts SA numbers, 40x CT electric multipliers, SMALL+LARGE compound water dials (HCF = ccf), and excludes LASAN Sewer and Fire charges.")
                .font(.system(size: 13))
                .foregroundStyle(WWTheme.inkSecondary)

            HStack(spacing: 8) {
                Button {
                    WWHaptics.medium()
                    Task {
                        isImportingPDF = true
                        let pdfData = DemoFixtures.makeSampleLADWPAndSoCalGasPDF()
                        await store.importPDFBill(
                            buildingID: building.id,
                            pdfData: pdfData,
                            filename: "LADWP_SoCalGas_2025_6Page.pdf"
                        )
                        isImportingPDF = false
                    }
                } label: {
                    Label("Sample 6-Page PDF", systemImage: "doc.fill.badge.plus")
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
                .buttonStyle(WWActionButtonStyle(variant: .primary(WWTheme.cobaltSolid)))
                .disabled(isImportingPDF)

                Button {
                    WWHaptics.light()
                    showingPDFImporter = true
                } label: {
                    Label("Pick PDF", systemImage: "folder")
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                }
                .buttonStyle(WWActionButtonStyle(variant: .outline))
                .frame(width: 124)
            }

            if isImportingPDF {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(WWTheme.copperInk)
                    Text("Parsing multi-page invoice via \(RemoteConfigService.shared.cloudModelName)...")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(WWTheme.inkSecondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if let importError {
                Text(importError)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(WWTheme.crimson)
            }

            if !building.queuedPDFs.isEmpty {
                VStack(spacing: 6) {
                    ForEach(building.queuedPDFs) { item in
                        HStack {
                            Image(systemName: item.status == .done ? "checkmark.circle.fill" : "clock.arrow.circlepath")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(item.status == .done ? WWTheme.patina : WWTheme.amber)
                            Text(item.filename)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(WWTheme.inkPrimary)
                                .lineLimit(1)
                            Spacer()
                            WWStatusPill(
                                text: item.status == .done ? "Parsed" : "Queued",
                                color: item.status == .done ? WWTheme.patina : WWTheme.amber
                            )
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
    }

    // MARK: - Parsed Service Accounts

    private var parsedMetersCard: some View {
        WWCard {
            WWSectionHeader(
                eyebrow: "02 · Utility Ledger",
                title: "Parsed Service Accounts (\(building.billEntries.count) Rows)",
                systemImage: "bolt.batteryblock.fill",
                policyColor: WWTheme.patina
            )

            if building.billEntries.isEmpty {
                Text("No utility bill rows parsed yet. Import the 6-page sample PDF above to populate electric, compound water, and gas meters.")
                    .font(.system(size: 13))
                    .foregroundStyle(WWTheme.inkSecondary)
            } else {
                let included = building.billEntries.filter { !$0.isExcludedSewerOrFire }
                let excluded = building.billEntries.filter(\.isExcludedSewerOrFire)
                let meterGroups = Dictionary(grouping: included, by: { "\($0.provider.displayName) | \($0.meterNumber)" })

                VStack(spacing: 8) {
                    ForEach(meterGroups.keys.sorted(), id: \.self) { key in
                        let rows = meterGroups[key] ?? []
                        let totalUsage = rows.reduce(0.0) { $0 + $1.usage }
                        let unit = rows.first?.unit ?? ""
                        let mult = rows.first?.multiplier ?? 1
                        let provider = rows.first?.provider ?? .ladwpElectric

                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(provider.accentColor.opacity(0.13))
                                    .frame(width: 36, height: 36)
                                Image(systemName: provider.systemImage)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(provider.accentColor)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text(rows.first?.meterNumber ?? key)
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkPrimary)

                                HStack(spacing: 6) {
                                    Text(provider.displayName)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                    Text("· \(rows.count) periods")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(WWTheme.inkTertiary)
                                }

                                HStack(spacing: 6) {
                                    if mult > 1 {
                                        WWStatusPill(text: "\(Int(mult))x CT", color: WWTheme.silver)
                                    }
                                    if provider == .ladwpWater {
                                        WWStatusPill(text: "1 HCF = 1 ccf", color: WWTheme.silver)
                                    }
                                }
                            }

                            Spacer(minLength: 4)

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(Int(totalUsage.rounded()).formatted())
                                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Text(unit)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(provider.accentColor)
                            }
                        }
                        .padding(11)
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(WWTheme.border, lineWidth: 0.9)
                        )
                    }
                }

                if !excluded.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "nosign")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(WWTheme.amber)
                        Text("\(excluded.count) LASAN Sewer / Standby Fire row(s) cleanly excluded from ESPM totals.")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(WWTheme.amber)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WWTheme.amber.opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    // MARK: - 17-Rule DQC Scorecard

    private var dqcScorecardCard: some View {
        WWCard {
            HStack(alignment: .center, spacing: 12) {
                ComplianceRingView(passed: passedCount, total: 17, size: 54, lineWidth: 5)

                VStack(alignment: .leading, spacing: 4) {
                    Text("03 · 17-RULE LA + ESPM DQC")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(0.6)
                        .foregroundStyle(WWTheme.copperInk)

                    Text(issues.isEmpty ? "All 17 Checks Passing" : "\(blockerCount) Blockers · \(warningCount) Warnings")
                        .font(.system(size: 17, weight: .medium, design: .serif))
                        .foregroundStyle(issues.isEmpty ? WWTheme.patina : WWTheme.inkPrimary)

                    Text("Evaluated instantly on-device with zero network wait.")
                        .font(.system(size: 12))
                        .foregroundStyle(WWTheme.inkSecondary)
                }
                Spacer(minLength: 0)
            }

            if !issues.isEmpty {
                // High-contrast Filter Chips (Fixed dark-on-dark brandNavy bug)
                HStack(spacing: 6) {
                    ForEach(IssueFilter.allCases, id: \.self) { filter in
                        let selected = issueFilter == filter
                        Button {
                            WWHaptics.selection()
                            issueFilter = filter
                        } label: {
                            Text(filter.rawValue)
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(
                                    selected ? WWTheme.copperInk.opacity(0.16) : WWTheme.surfaceSubtle,
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(selected ? WWTheme.copperInk.opacity(0.55) : WWTheme.border, lineWidth: 0.9)
                                )
                                .foregroundStyle(selected ? WWTheme.copperInk : WWTheme.inkSecondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                    Spacer()
                }

                VStack(spacing: 8) {
                    ForEach(filteredIssues) { issue in
                        let tint = issue.severity.isBlockerLike ? WWTheme.crimson : WWTheme.amber
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(tint)
                                .frame(width: 3.5)

                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Text(issue.ruleID)
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        .foregroundStyle(tint)

                                    Text(issue.title)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                }

                                Text(issue.detail)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(WWTheme.inkSecondary)

                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: "wrench.and.screwdriver")
                                        .font(.system(size: 11))
                                        .foregroundStyle(WWTheme.silver)
                                        .padding(.top, 2)
                                    Text(issue.remediation)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(WWTheme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .padding(11)
                        }
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(tint.opacity(0.24), lineWidth: 0.9)
                        )
                    }
                }
            }

            Divider().overlay(WWTheme.border)

            Button {
                WWHaptics.medium()
                Task {
                    isRunningRemediation = true
                    await store.runDQCRemediation(buildingID: building.id)
                    isRunningRemediation = false
                }
            } label: {
                HStack {
                    if isRunningRemediation {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.85)
                    } else {
                        Image(systemName: "server.rack")
                    }
                    Text(isRunningRemediation ? "Generating Remediation Plan..." : "Run Server Template Remediation")
                }
            }
            .buttonStyle(WWActionButtonStyle(variant: .primary(WWTheme.cobaltSolid)))
            .disabled(!store.isOnline || isRunningRemediation)
            .opacity(!store.isOnline ? 0.55 : 1.0)

            if !store.isOnline {
                HStack(spacing: 7) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(WWTheme.amber)
                    Text("Offline: reconnect Wi-Fi or exit Basement Vault to run server prompt remediation.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(WWTheme.inkSecondary)
                }
                .padding(.top, 2)
            }

            if let remediation = building.dqcAIRemediation {
                VStack(alignment: .leading, spacing: 8) {
                    TelemetryBadge(telemetry: remediation.telemetry)
                    Text(CloudComplianceService.sanitizeMarkdownProse(remediation.text))
                        .font(.system(size: 13))
                        .foregroundStyle(WWTheme.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(WWTheme.border, lineWidth: 0.9)
                )
            }
        }
    }

    // MARK: - Aggregation & Solar Helper

    private var aggregationHelperCard: some View {
        WWCard {
            Button {
                WWHaptics.light()
                if reduceMotion {
                    showAggregationHelper.toggle()
                } else {
                    withAnimation(.spring(duration: 0.3, bounce: 0.12)) {
                        showAggregationHelper.toggle()
                    }
                }
            } label: {
                HStack {
                    WWSectionHeader(
                        eyebrow: "06 · Utility Rules",
                        title: "Multi-Tenant Aggregation & Solar PV",
                        systemImage: "sun.max.trianglebadge.exclamationmark.fill",
                        policyColor: WWTheme.amber
                    )
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(WWTheme.inkSecondary)
                        .rotationEffect(.degrees(showAggregationHelper ? 180 : 0))
                }
            }
            .buttonStyle(.plain)

            if showAggregationHelper {
                Divider().overlay(WWTheme.border)

                HStack {
                    Text("Solar PV Mode")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(WWTheme.inkPrimary)
                    Spacer()
                    Picker("Solar PV Mode", selection: $building.solarMode) {
                        ForEach(SolarMeteringMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(WWTheme.copperInk)
                }

                if building.solarMode != .none {
                    Toggle("Gross Solar (R) logged alongside Net Grid (N)", isOn: $building.mistakenlyLoggedGrossSolarWithNetGrid)
                        .font(.system(size: 13.5, weight: .medium))
                        .tint(WWTheme.amber)
                }

                VStack(alignment: .leading, spacing: 8) {
                    guidanceBlock("LADWP (\(aggregation.ladwpMeterCount) meters)", body: aggregation.ladwpSummary, color: WWTheme.copperInk)
                    guidanceBlock("SoCalGas (\(aggregation.socalGasMeterCount) meters)", body: aggregation.socalGasSummary, color: WWTheme.amber)
                    guidanceBlock("Solar PV", body: aggregation.solarSummary, color: WWTheme.patina)
                }
            }
        }
    }

    private func guidanceBlock(_ title: String, body: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
            Text(body)
                .font(.system(size: 12.5))
                .foregroundStyle(WWTheme.inkSecondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
