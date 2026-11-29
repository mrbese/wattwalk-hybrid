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
                // Multi-Page PDF Ingestion Card
                pdfIngestionCard

                // Parsed Service Accounts Card
                parsedMetersCard

                // 17-Rule LA + ESPM DQC Scorecard
                dqcScorecardCard

                // Multi-Tenant Aggregation & Solar PV Helper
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
            accentBorder: WWTheme.cobalt.opacity(0.38),
            scanningColor: isImportingPDF ? WWTheme.cobalt : nil
        ) {
            WWSectionHeader(
                eyebrow: "Utility Ingestion",
                title: "LADWP & SoCalGas Multi-Page PDF",
                systemImage: "doc.text.magnifyingglass",
                policyTag: "ONLY_IN_CLOUD",
                policyColor: WWTheme.cobalt
            )

            Text("Extracts SA #s, 40x CT electric multipliers, SMALL+LARGE compound water dials (HCF = ccf), and excludes LASAN Sewer/Fire charges.")
                .font(.system(size: 12.5))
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
                }
                .buttonStyle(WWActionButtonStyle(variant: .primary(WWTheme.cobaltSolid)))
                .disabled(isImportingPDF)

                Button {
                    WWHaptics.light()
                    showingPDFImporter = true
                } label: {
                    Label("Pick PDF", systemImage: "folder.fill")
                }
                .buttonStyle(WWActionButtonStyle(variant: .outline))
                .frame(width: 120)
            }

            if isImportingPDF {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(WWTheme.cobalt)
                    Text("Parsing multi-page invoice via \(RemoteConfigService.shared.cloudModelName)...")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(WWTheme.inkSecondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WWTheme.cobalt.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if let importError {
                Text(importError)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(WWTheme.crimson)
            }

            if !building.queuedPDFs.isEmpty {
                VStack(spacing: 6) {
                    ForEach(building.queuedPDFs) { item in
                        HStack {
                            Image(systemName: item.status == .done ? "checkmark.circle.fill" : "clock.arrow.circlepath")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(item.status == .done ? WWTheme.emeraldDeep : WWTheme.amber)
                            Text(item.filename)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(WWTheme.inkPrimary)
                                .lineLimit(1)
                            Spacer()
                            WWStatusPill(
                                text: item.status == .done ? "Parsed" : "Queued",
                                color: item.status == .done ? WWTheme.emeraldDeep : WWTheme.amber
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
                eyebrow: "Utility Ledger",
                title: "Parsed Service Accounts (\(building.billEntries.count) Rows)",
                systemImage: "bolt.batteryblock.fill",
                policyColor: WWTheme.emeraldDeep
            )

            if building.billEntries.isEmpty {
                Text("No utility bill rows parsed yet. Import the 6-page sample PDF above to populate electric, compound water, and gas meters.")
                    .font(.system(size: 12.5))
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
                                    .fill(provider.accentColor.opacity(0.14))
                                    .frame(width: 36, height: 36)
                                Image(systemName: provider.systemImage)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(provider.accentColor)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text(rows.first?.meterNumber ?? key)
                                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                                    .foregroundStyle(WWTheme.inkPrimary)

                                HStack(spacing: 6) {
                                    Text(provider.displayName)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                    Text("· \(rows.count) periods")
                                        .font(.system(size: 11))
                                        .foregroundStyle(WWTheme.inkSecondary)
                                }

                                HStack(spacing: 6) {
                                    if mult > 1 {
                                        WWStatusPill(text: "\(Int(mult))x CT", color: WWTheme.cobalt)
                                    }
                                    if provider == .ladwpWater {
                                        WWStatusPill(text: "1 HCF = 1 ccf", color: WWTheme.cyan)
                                    }
                                }
                            }

                            Spacer(minLength: 4)

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(Int(totalUsage.rounded()).formatted())
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(WWTheme.inkPrimary)
                                Text(unit)
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(provider.accentColor)
                            }
                        }
                        .padding(11)
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(WWTheme.border, lineWidth: 1)
                        )
                    }
                }

                if !excluded.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "nosign")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(WWTheme.amber)
                        Text("\(excluded.count) LASAN Sewer / Standby Fire row(s) cleanly excluded from ESPM totals.")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(WWTheme.amber)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WWTheme.amber.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    // MARK: - 17-Rule DQC Scorecard

    private var dqcScorecardCard: some View {
        WWCard {
            HStack(alignment: .center, spacing: 12) {
                ComplianceRingView(passed: passedCount, total: 17, size: 54, lineWidth: 5.5)

                VStack(alignment: .leading, spacing: 4) {
                    Text("17-RULE LA + ESPM DQC")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(WWTheme.inkSecondary)

                    Text(issues.isEmpty ? "All 17 Checks Passing" : "\(blockerCount) Blockers · \(warningCount) Warnings")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(issues.isEmpty ? WWTheme.emeraldDeep : WWTheme.inkPrimary)

                    Text("Evaluated instantly on-device with zero network wait.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(WWTheme.inkSecondary)
                }
                Spacer(minLength: 0)
            }

            if !issues.isEmpty {
                // Filter Chips
                HStack(spacing: 6) {
                    ForEach(IssueFilter.allCases, id: \.self) { filter in
                        let selected = issueFilter == filter
                        Button {
                            WWHaptics.light()
                            issueFilter = filter
                        } label: {
                            Text(filter.rawValue)
                                .font(.system(size: 11.5, weight: .bold))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(
                                    selected ? WWTheme.brandNavy : WWTheme.surfaceSubtle,
                                    in: Capsule()
                                )
                                .foregroundStyle(selected ? Color.white : WWTheme.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }

                VStack(spacing: 8) {
                    ForEach(filteredIssues) { issue in
                        let tint = issue.severity.isBlockerLike ? WWTheme.crimson : WWTheme.amber
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(tint)
                                .frame(width: 4)

                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Text(issue.ruleID)
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        .foregroundStyle(tint)

                                    Text(issue.title)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(WWTheme.inkPrimary)
                                }

                                Text(issue.detail)
                                    .font(.system(size: 12))
                                    .foregroundStyle(WWTheme.inkSecondary)

                                HStack(alignment: .top, spacing: 5) {
                                    Image(systemName: "wrench.and.screwdriver.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(WWTheme.cobalt)
                                        .padding(.top, 2)
                                    Text(issue.remediation)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(WWTheme.cobalt)
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(WWTheme.cobalt.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .padding(11)
                        }
                        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(tint.opacity(0.22), lineWidth: 1)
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

            if let remediation = building.dqcAIRemediation {
                VStack(alignment: .leading, spacing: 8) {
                    TelemetryBadge(telemetry: remediation.telemetry)
                    Text(remediation.text)
                        .font(.system(size: 12.5))
                        .foregroundStyle(WWTheme.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .background(WWTheme.cobalt.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(WWTheme.cobalt.opacity(0.24), lineWidth: 1)
                )
            }
        }
    }

    // MARK: - Aggregation & Solar Helper

    private var aggregationHelperCard: some View {
        WWCard {
            Button {
                WWHaptics.light()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    showAggregationHelper.toggle()
                }
            } label: {
                HStack {
                    WWSectionHeader(
                        eyebrow: "Utility Rules",
                        title: "Multi-Tenant Aggregation & Solar PV",
                        systemImage: "sun.max.trianglebadge.exclamationmark.fill",
                        policyColor: WWTheme.amber
                    )
                    Image(systemName: showAggregationHelper ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(WWTheme.inkSecondary)
                }
            }
            .buttonStyle(.plain)

            if showAggregationHelper {
                Divider().overlay(WWTheme.border)

                HStack {
                    Text("Solar PV Mode")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(WWTheme.inkPrimary)
                    Spacer()
                    Picker("Solar PV Mode", selection: $building.solarMode) {
                        ForEach(SolarMeteringMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(WWTheme.cobalt)
                }

                if building.solarMode != .none {
                    Toggle("Gross Solar (R) logged alongside Net Grid (N)", isOn: $building.mistakenlyLoggedGrossSolarWithNetGrid)
                        .font(.system(size: 13, weight: .medium))
                        .tint(WWTheme.amber)
                }

                VStack(alignment: .leading, spacing: 8) {
                    guidanceBlock("LADWP (\(aggregation.ladwpMeterCount) meters)", body: aggregation.ladwpSummary, color: WWTheme.cobalt)
                    guidanceBlock("SoCalGas (\(aggregation.socalGasMeterCount) meters)", body: aggregation.socalGasSummary, color: WWTheme.amber)
                    guidanceBlock("Solar PV", body: aggregation.solarSummary, color: WWTheme.emeraldDeep)
                }
            }
        }
    }

    private func guidanceBlock(_ title: String, body: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
            Text(body)
                .font(.system(size: 12))
                .foregroundStyle(WWTheme.inkSecondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
