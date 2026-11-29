import SwiftUI
import UniformTypeIdentifiers

struct Step3BillsAndDQCView: View {
    @Bindable var store: BenchmarkStore
    @Binding var building: EBEWEBuilding

    @State private var showingPDFImporter = false
    @State private var isImportingPDF = false
    @State private var isRunningRemediation = false
    @State private var importError: String?

    private var issues: [ValidationIssue] {
        EBEWERulesEngine.validateBuilding(building)
    }

    private var aggregation: EBEWERulesEngine.AggregationGuidance {
        EBEWERulesEngine.evaluateAggregationGuidance(for: building)
    }

    var body: some View {
        Form {
            Section("Multi-Page LADWP & SoCalGas Invoice PDF (ONLY_IN_CLOUD)") {
                HStack {
                    Button {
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
                        Label("Import Sample 6-Page PDF", systemImage: "doc.fill.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isImportingPDF)

                    Button {
                        showingPDFImporter = true
                    } label: {
                        Label("Pick PDF", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                }

                if isImportingPDF {
                    ProgressView("Sending PDF to \(RemoteConfigService.shared.cloudModelName)...")
                }

                if let importError {
                    Text(importError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if !building.queuedPDFs.isEmpty {
                    ForEach(building.queuedPDFs) { item in
                        HStack {
                            Label(item.filename, systemImage: "clock.arrow.circlepath")
                                .font(.caption)
                            Spacer()
                            Text(item.status.rawValue)
                                .font(.caption2.monospaced())
                                .foregroundStyle(item.status == .done ? .green : .orange)
                        }
                    }
                }
            }

            Section("Parsed Service Accounts (\(building.billEntries.count) Rows)") {
                if building.billEntries.isEmpty {
                    Text("No utility bill rows parsed yet. Import the 6-page sample PDF to test SA # parsing, 40x CT multiplier, SMALL+LARGE compound water dials, and LASAN Sewer/Fire exclusions.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    let included = building.billEntries.filter { !$0.isExcludedSewerOrFire }
                    let excluded = building.billEntries.filter(\.isExcludedSewerOrFire)
                    let meterGroups = Dictionary(grouping: included, by: { "\($0.provider.displayName) | \($0.meterNumber)" })

                    ForEach(meterGroups.keys.sorted(), id: \.self) { key in
                        let rows = meterGroups[key] ?? []
                        let totalUsage = rows.reduce(0.0) { $0 + $1.usage }
                        let unit = rows.first?.unit ?? ""
                        let mult = rows.first?.multiplier ?? 1

                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(key)
                                    .font(.caption.weight(.semibold))
                                Spacer()
                                Text("\(Int(totalUsage.rounded())) \(unit)")
                                    .font(.caption.monospaced().bold())
                            }
                            HStack(spacing: 8) {
                                Text("\(rows.count) periods")
                                if mult > 1 {
                                    Text("\(Int(mult))x CT Multiplier")
                                        .foregroundStyle(.blue)
                                }
                                if rows.first?.provider == .ladwpWater {
                                    Text("1 HCF = 1 ccf")
                                        .foregroundStyle(.teal)
                                }
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                    }

                    if !excluded.isEmpty {
                        Label("\(excluded.count) LASAN Sewer / Standby Fire row(s) excluded from ESPM totals", systemImage: "nosign")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section {
                DisclosureGroup("LA Multi-Tenant Aggregation & Solar PV Helper") {
                    Picker("Solar PV Mode", selection: $building.solarMode) {
                        ForEach(SolarMeteringMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    if building.solarMode != .none {
                        Toggle("Gross Solar (R) logged alongside Net Grid (N)", isOn: $building.mistakenlyLoggedGrossSolarWithNetGrid)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("LADWP (\(aggregation.ladwpMeterCount) meters detected)")
                            .font(.caption.weight(.bold))
                        Text(aggregation.ladwpSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Divider()

                        Text("SoCalGas (\(aggregation.socalGasMeterCount) meters detected)")
                            .font(.caption.weight(.bold))
                        Text(aggregation.socalGasSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Divider()

                        Text("Solar PV")
                            .font(.caption.weight(.bold))
                        Text(aggregation.solarSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("17-Rule LA + ESPM DQC Scorecard (\(issues.count) Items)") {
                if issues.isEmpty {
                    Label("All 17 LA EBEWE & ESPM DQC checks passed.", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    ForEach(issues) { issue in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(issue.ruleID)
                                    .font(.caption2.monospaced().bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background((issue.severity.isBlockerLike ? Color.red : Color.orange).opacity(0.15), in: Capsule())
                                    .foregroundStyle(issue.severity.isBlockerLike ? .red : .orange)
                                Text(issue.title)
                                    .font(.caption.weight(.semibold))
                            }
                            Text(issue.detail)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text("Fix: \(issue.remediation)")
                                .font(.caption2)
                                .foregroundStyle(.blue)
                        }
                        .padding(.vertical, 2)
                    }
                }

                Button {
                    Task {
                        isRunningRemediation = true
                        await store.runDQCRemediation(buildingID: building.id)
                        isRunningRemediation = false
                    }
                } label: {
                    Label("Run Server Template Remediation (\(RemoteConfigService.shared.cloudModelName))", systemImage: "server.rack")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!store.isOnline || isRunningRemediation)

                if isRunningRemediation {
                    ProgressView("Generating remediation plan...")
                }

                if let remediation = building.dqcAIRemediation {
                    VStack(alignment: .leading, spacing: 6) {
                        TelemetryBadge(telemetry: remediation.telemetry)
                        Text(remediation.text)
                            .font(.caption)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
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
}
