import Foundation
import simd
import SwiftUI

#if canImport(RoomPlan)
import RoomPlan
#endif

// MARK: - Deterministic Spatial & Conditioned Area Reconciliation

struct SpatialAreaSummary: Equatable, Sendable {
    let totalZoneSqFt: Int
    let heatedAndCooledSqFt: Int
    let heatedOnlySqFt: Int
    let cooledOnlySqFt: Int
    let unconditionedSqFt: Int
    let enclosedParkingSqFt: Int
    let espmBuildingZoneSqFt: Int
    let percentHeated: Int
    let percentCooled: Int
    let weightedWWRPercent: Int
    let reconciliationDeltaVsCBC: Int
    let reconciliationDeltaVsESPM: Int
    let parkingCarvedOutCleanly: Bool
}

enum RoomPlanSpatialService {
    /// Exact 2D Shoelace polygon area in square feet from 3D RoomPlan floor corners (X-Z ground plane).
    /// Avoids bounding-box overestimation on L-shaped commercial offices and mechanical rooms.
    static func shoelaceAreaSqFt(corners: [SIMD3<Float>]) -> Int {
        guard corners.count >= 3 else { return 0 }
        var sum: Double = 0
        for i in 0..<corners.count {
            let p1 = corners[i]
            let p2 = corners[(i + 1) % corners.count]
            sum += Double(p1.x) * Double(p2.z) - Double(p2.x) * Double(p1.z)
        }
        let areaSqMeters = abs(sum) * 0.5
        return max(0, Int((areaSqMeters * 10.7639).rounded()))
    }

    static var isLiDARRoomPlanSupported: Bool {
        #if canImport(RoomPlan) && !targetEnvironment(simulator)
        return RoomCaptureSession.isSupported
        #else
        return false
        #endif
    }

    /// Deterministically reconciles zone measurements (LiDAR RoomPlan, MapKit footprint, or Gemini-classified zones)
    /// against CBC Gross Floor Area (includes parking) and ESPM Building GFA (excludes enclosed parking).
    static func summarize(building: EBEWEBuilding) -> SpatialAreaSummary {
        let zones = building.spatialZones
        guard !zones.isEmpty else {
            let parking = building.useDetails.completelyEnclosedParkingSqFt
            let espm = max(1, building.espmGrossSqFt)
            return SpatialAreaSummary(
                totalZoneSqFt: building.cbcGrossSqFt,
                heatedAndCooledSqFt: Int(Double(espm) * Double(min(building.useDetails.percentCooled, building.useDetails.percentHeated)) / 100.0),
                heatedOnlySqFt: 0,
                cooledOnlySqFt: 0,
                unconditionedSqFt: max(0, espm - Int(Double(espm) * Double(max(building.useDetails.percentCooled, building.useDetails.percentHeated)) / 100.0)),
                enclosedParkingSqFt: parking,
                espmBuildingZoneSqFt: espm,
                percentHeated: building.useDetails.percentHeated,
                percentCooled: building.useDetails.percentCooled,
                weightedWWRPercent: 32,
                reconciliationDeltaVsCBC: 0,
                reconciliationDeltaVsESPM: 0,
                parkingCarvedOutCleanly: building.cbcGrossSqFt - building.espmGrossSqFt >= parking
            )
        }

        let hc = zones.filter { $0.conditioning == .heatedAndCooled }.reduce(0) { $0 + $1.areaSqFt }
        let ho = zones.filter { $0.conditioning == .heatedOnly }.reduce(0) { $0 + $1.areaSqFt }
        let co = zones.filter { $0.conditioning == .cooledOnly }.reduce(0) { $0 + $1.areaSqFt }
        let unc = zones.filter { $0.conditioning == .unconditioned }.reduce(0) { $0 + $1.areaSqFt }
        let pkg = zones.filter { $0.conditioning == .enclosedParking }.reduce(0) { $0 + $1.areaSqFt }

        let total = hc + ho + co + unc + pkg
        let espmZones = max(1, hc + ho + co + unc)
        let pctHeated = min(100, Int((Double(hc + ho) / Double(espmZones) * 100.0).rounded()))
        let pctCooled = min(100, Int((Double(hc + co) / Double(espmZones) * 100.0).rounded()))

        let nonParkingZones = zones.filter { !$0.conditioning.isParkingCarveOut && $0.areaSqFt > 0 }
        let wwrNumerator = nonParkingZones.reduce(0.0) { $0 + Double($1.areaSqFt * $1.windowToWallRatioPercent) }
        let wwrDenom = max(1.0, Double(nonParkingZones.reduce(0) { $0 + $1.areaSqFt }))
        let weightedWWR = Int((wwrNumerator / wwrDenom).rounded())

        return SpatialAreaSummary(
            totalZoneSqFt: total,
            heatedAndCooledSqFt: hc,
            heatedOnlySqFt: ho,
            cooledOnlySqFt: co,
            unconditionedSqFt: unc,
            enclosedParkingSqFt: pkg,
            espmBuildingZoneSqFt: hc + ho + co + unc,
            percentHeated: pctHeated,
            percentCooled: pctCooled,
            weightedWWRPercent: weightedWWR,
            reconciliationDeltaVsCBC: total - building.cbcGrossSqFt,
            reconciliationDeltaVsESPM: (hc + ho + co + unc) - building.espmGrossSqFt,
            parkingCarvedOutCleanly: abs((building.cbcGrossSqFt - building.espmGrossSqFt) - pkg) <= 500
        )
    }

    #if canImport(RoomPlan)
    static func extractZone(from room: CapturedRoom, zoneName: String) -> SpatialZoneRecord {
        let floorArea = room.floors.reduce(0) { partial, floor in
            let polyArea = shoelaceAreaSqFt(corners: floor.polygonCorners)
            if polyArea > 0 { return partial + polyArea }
            let bboxArea = Int((Double(floor.dimensions.x * floor.dimensions.y) * 10.7639).rounded())
            return partial + bboxArea
        }

        let totalWallArea = room.walls.reduce(0.0) { $0 + Double($1.dimensions.x * $1.dimensions.y) }
        let totalWindowArea = room.windows.reduce(0.0) { $0 + Double($1.dimensions.x * $1.dimensions.y) }
        let wwr = totalWallArea > 0.1
            ? min(95, max(0, Int((totalWindowArea / totalWallArea * 100.0).rounded())))
            : 0

        return SpatialZoneRecord(
            zoneName: zoneName,
            spaceUseLabel: "LiDAR Scanned Zone",
            areaSqFt: max(120, floorArea),
            conditioning: .heatedAndCooled,
            windowToWallRatioPercent: wwr,
            measurementSource: .lidarRoomPlan,
            hvacVisualEvidence: "Captured offline via Apple RoomPlan LiDAR (\(room.walls.count) walls, \(room.windows.count) windows).",
            walkTimestamp: nil
        )
    }
    #endif
}

// MARK: - Live LiDAR RoomPlan Sheet (Physical LiDAR iPhones) with Explicit Finish & Save Controls

struct LiDARRoomScanSheet: View {
    let defaultZoneName: String
    let onScanned: (SpatialZoneRecord) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var zoneName: String = ""
    @State private var scanError: String?
    @State private var stopRequested = false
    @State private var isProcessingScan = false

    private var resolvedZoneName: String {
        let trimmed = zoneName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? defaultZoneName : trimmed
    }

    var body: some View {
        NavigationStack {
            ZStack {
                WWTheme.canvas.ignoresSafeArea()
                #if canImport(RoomPlan) && !targetEnvironment(simulator)
                if RoomCaptureSession.isSupported {
                    ZStack(alignment: .bottom) {
                        RoomPlanRepresentableView(
                            zoneName: resolvedZoneName,
                            stopRequested: stopRequested,
                            onComplete: { zone in
                                isProcessingScan = false
                                onScanned(zone)
                                dismiss()
                            },
                            onError: { err in
                                isProcessingScan = false
                                stopRequested = false
                                scanError = err
                            }
                        )
                        .ignoresSafeArea(edges: .bottom)

                        VStack(spacing: 10) {
                            // Top floating zone label field + any scan error
                            VStack(spacing: 8) {
                                TextField("Zone name (e.g. Mechanical Room B1)", text: $zoneName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .autocorrectionDisabled(true)

                                if let scanError {
                                    Text(scanError)
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(WWTheme.crimson.opacity(0.92), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 10)

                            Spacer()

                            // Bottom explicit Finish & Save Scan button so captureSession.stop() fires didPresent
                            VStack(spacing: 8) {
                                Text("Pan slowly within 4m of walls and windows, then tap Finish & Save Scan.")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.black.opacity(0.62), in: Capsule())

                                Button {
                                    WWHaptics.medium()
                                    scanError = nil
                                    isProcessingScan = true
                                    stopRequested = true
                                } label: {
                                    HStack(spacing: 8) {
                                        if isProcessingScan {
                                            ProgressView().tint(.white)
                                        } else {
                                            Image(systemName: "checkmark.circle.fill")
                                        }
                                        Text(isProcessingScan ? "Processing LiDAR Polygon..." : "Finish & Save Scan")
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(WWActionButtonStyle(variant: .copper))
                                .disabled(isProcessingScan)
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 20)
                        }
                    }
                } else {
                    unsupportedFallback
                }
                #else
                unsupportedFallback
                #endif
            }
            .navigationTitle("LiDAR Zone Measure")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                if zoneName.isEmpty { zoneName = defaultZoneName }
            }
        }
    }

    private var unsupportedFallback: some View {
        VStack(spacing: 16) {
            Image(systemName: "lidar.scanner")
                .font(.system(size: 42))
                .foregroundStyle(WWTheme.copperInk)
            Text("LiDAR RoomPlan Scanner")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(WWTheme.inkPrimary)
            Text("On a LiDAR iPhone Pro, Apple RoomPlan measures room polygons (Shoelace sq ft) and per-wall Window-to-Wall Ratio offline. On non-LiDAR devices or Simulator, insert a calibrated sample zone scan to test Gemini 4 conditioning reconciliation.")
                .font(.system(size: 13.5))
                .multilineTextAlignment(.center)
                .foregroundStyle(WWTheme.inkSecondary)
                .padding(.horizontal, 24)

            WWFieldContainer(label: "Zone Name") {
                TextField("Floor 4 Representative Suite", text: $zoneName)
                    .font(.system(size: 15, weight: .medium))
                    .autocorrectionDisabled(true)
            }
            .padding(.horizontal, 24)

            if let scanError {
                Text(scanError)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(WWTheme.crimson)
            }

            Button {
                onScanned(
                    SpatialZoneRecord(
                        zoneName: resolvedZoneName,
                        spaceUseLabel: "Conditioned Office Suite",
                        areaSqFt: 4_850,
                        conditioning: .heatedAndCooled,
                        windowToWallRatioPercent: 38,
                        measurementSource: .lidarRoomPlan,
                        hvacVisualEvidence: "LiDAR RoomPlan Shoelace polygon (4,850 ft², 38% WWR) with supply diffusers.",
                        walkTimestamp: "00:03"
                    )
                )
                dismiss()
            } label: {
                Text("Insert Sample LiDAR Zone (4,850 ft² · 38% WWR)")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(WWActionButtonStyle(variant: .copper))
            .padding(.horizontal, 24)
        }
    }
}

#if canImport(RoomPlan) && !targetEnvironment(simulator)
@objc(WattwalkRoomPlanCoordinator)
private final class WattwalkRoomPlanCoordinator: NSObject, RoomCaptureViewDelegate, RoomCaptureSessionDelegate, @unchecked Sendable {
    var zoneName: String
    var didTriggerStop = false
    let onComplete: (SpatialZoneRecord) -> Void
    let onError: (String) -> Void

    init(zoneName: String, onComplete: @escaping (SpatialZoneRecord) -> Void, onError: @escaping (String) -> Void) {
        self.zoneName = zoneName
        self.onComplete = onComplete
        self.onError = onError
        super.init()
    }

    required init?(coder: NSCoder) {
        self.zoneName = "Scanned Zone"
        self.onComplete = { _ in }
        self.onError = { _ in }
        super.init()
    }

    func encode(with coder: NSCoder) {}

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: (any Error)?) -> Bool {
        if let error {
            DispatchQueue.main.async { self.onError(error.localizedDescription) }
            return false
        }
        return true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {
        if let error {
            DispatchQueue.main.async { self.onError(error.localizedDescription) }
            return
        }
        let zone = RoomPlanSpatialService.extractZone(from: processedResult, zoneName: zoneName)
        DispatchQueue.main.async { self.onComplete(zone) }
    }
}

private struct RoomPlanRepresentableView: UIViewRepresentable {
    let zoneName: String
    let stopRequested: Bool
    let onComplete: (SpatialZoneRecord) -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> WattwalkRoomPlanCoordinator {
        WattwalkRoomPlanCoordinator(zoneName: zoneName, onComplete: onComplete, onError: onError)
    }

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        view.captureSession.delegate = context.coordinator
        view.delegate = context.coordinator
        view.captureSession.run(configuration: RoomCaptureSession.Configuration())
        return view
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {
        context.coordinator.zoneName = zoneName
        if !stopRequested {
            context.coordinator.didTriggerStop = false
        } else if !context.coordinator.didTriggerStop {
            context.coordinator.didTriggerStop = true
            uiView.captureSession.stop()
        }
    }

    static func dismantleUIView(_ uiView: RoomCaptureView, coordinator: WattwalkRoomPlanCoordinator) {
        if !coordinator.didTriggerStop {
            coordinator.didTriggerStop = true
            uiView.captureSession.stop()
        }
    }
}
#endif
