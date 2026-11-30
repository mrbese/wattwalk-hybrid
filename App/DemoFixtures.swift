import AVFoundation
import CoreGraphics
import Foundation
import UIKit

/// Synthetic LA EBEWE Phase I demo fixtures: 1-tap Judge Demo building, nameplate & lobby JPEGs,
/// tenant lease PII snippet, 6-page LADWP+SoCalGas invoice PDF, and 10-second H.264 walkthrough MP4.
enum DemoFixtures {
    static func makeStarterZones() -> [SpatialZoneRecord] {
        [
            SpatialZoneRecord(
                zoneName: "Floors 1-4 Commercial Office",
                spaceUseLabel: "Office",
                areaSqFt: 66_800,
                conditioning: .heatedAndCooled,
                windowToWallRatioPercent: 36,
                measurementSource: .mapkitFootprint,
                hvacVisualEvidence: "VAV supply diffusers, perimeter thermostats, 2 rooftop units + central chiller loop.",
                walkTimestamp: "00:03"
            ),
            SpatialZoneRecord(
                zoneName: "Mechanical & Electrical Vaults (B1/B2)",
                spaceUseLabel: "Mechanical Room",
                areaSqFt: 5_200,
                conditioning: .unconditioned,
                windowToWallRatioPercent: 0,
                measurementSource: .lidarRoomPlan,
                hvacVisualEvidence: "LiDAR RoomPlan Shoelace scan: bare concrete walls, chiller plant & LADWP switchgear, exhaust only.",
                walkTimestamp: "00:00"
            ),
            SpatialZoneRecord(
                zoneName: "Subterranean Garage Levels B1-B2",
                spaceUseLabel: "Enclosed Parking",
                areaSqFt: 12_500,
                conditioning: .enclosedParking,
                windowToWallRatioPercent: 0,
                measurementSource: .lidarRoomPlan,
                hvacVisualEvidence: "CO jet exhaust fans only, no heating or cooling; carved out of ESPM Building GFA per LADBS/EPA rule.",
                walkTimestamp: "00:08"
            ),
        ]
    }

    static func makeJudgeDemoBuilding(
        ownerUid: String = "local",
        workspaceCode: String = "la-ebewe-demo"
    ) -> EBEWEBuilding {
        var useDetails = PropertyUseDetails()
        useDetails.weeklyOperatingHours = 70
        useDetails.numberOfComputers = 145
        useDetails.workersOnMainShift = 160
        useDetails.percentCooled = 100
        useDetails.percentHeated = 100
        useDetails.completelyEnclosedParkingSqFt = 12_500
        useDetails.vacantGrossSqFt = 4_200
        useDetails.commercialRefrigerationUnits = 0
        useDetails.walkInCoolerCount = 0
        useDetails.walkthroughNote = "Basement vault electric & gas meters logged; lobby hours 70 hrs/wk."
        useDetails.confirmedByUser = true

        var checklist = LADBSChecklistState()
        checklist.sharedCorporatePortalEmail = "compliance@wilshireplaza.example"
        checklist.espmStandardBuildingIDConfigured = true
        checklist.espmWholeBuildingMetersAssociated = true

        let starterTelemetry = InferenceTelemetry(
            taskName: "Starter Field Walk",
            routingMode: .preferOnDevice,
            engine: .appleFoundationModels,
            modelName: "SystemLanguageModel",
            latencyMs: 640,
            costLabel: "$0",
            fallbackReason: nil,
            upgradedFromLocal: false
        )

        let starterZones = makeStarterZones()

        let starterEquipment: [EquipmentItem] = [
            EquipmentItem(
                category: .chiller,
                tagName: "CH-1 Central Chiller",
                roomOrZone: "Mechanical Room B1",
                manufacturer: "Trane",
                modelNumber: "CVHE-150",
                serialNumber: "L18B04192",
                capacityLabel: "150 Tons Centrifugal",
                fuelType: "Electric",
                voltagePhase: "480V 3-Phase",
                ratedKW: 102.0,
                quantity: 1,
                hasVFD: true,
                walkTimestamp: "00:01",
                confirmed: true,
                telemetry: starterTelemetry
            ),
            EquipmentItem(
                category: .rooftopUnit,
                tagName: "RTU-2 East Wing",
                roomOrZone: "Roof Zone A",
                manufacturer: "Carrier",
                modelNumber: "48TCED16A2A5",
                serialNumber: "3418G20941",
                capacityLabel: "15 Tons Packaged",
                fuelType: "Electric / Gas",
                voltagePhase: "Unreadable (glare)",
                ratedKW: 17.2,
                quantity: 1,
                hasVFD: false,
                qualityFlag: "RTU-2 nameplate voltage obscured by sun glare",
                qualitySuggestedValues: ["460V 3-Phase", "208/230V 3-Phase"],
                walkTimestamp: "00:04",
                confirmed: false,
                telemetry: starterTelemetry
            ),
            EquipmentItem(
                category: .fanPumpMotor,
                tagName: "CHWP-1 & CHWP-2",
                roomOrZone: "Mechanical Room B1",
                manufacturer: "Bell & Gossett",
                modelNumber: "e-1510-25HP",
                serialNumber: "BG-90211",
                capacityLabel: "2x 25 HP (Constant Speed)",
                fuelType: "Electric",
                voltagePhase: "460V 3-Phase",
                ratedKW: 20.5,
                quantity: 2,
                hasVFD: false,
                walkTimestamp: "00:02",
                confirmed: true,
                telemetry: starterTelemetry
            ),
            EquipmentItem(
                category: .lightingFixture,
                tagName: "2x4 Linear T8 Troffers",
                roomOrZone: "Floors 1-4 Office",
                manufacturer: "Lithonia",
                modelNumber: "2GT8-332A",
                serialNumber: "ROOM-SURVEY",
                capacityLabel: "740x 3-Lamp T8 (88W) · Manual Switch",
                fuelType: "Electric",
                voltagePhase: "277V",
                ratedKW: 0.088,
                quantity: 740,
                hasVFD: false,
                walkTimestamp: "00:03",
                confirmed: true,
                telemetry: starterTelemetry
            ),
        ]

        let starterWater: [WaterFixtureGroup] = [
            WaterFixtureGroup(
                kind: .toilet,
                roomOrZone: "Restrooms Floors 1-4",
                quantity: 24,
                flowRateValue: 1.6,
                flowRateUnit: "gpf",
                leakObserved: false,
                walkTimestamp: "00:05",
                sourceNote: "Flushometer count from walkthrough"
            ),
            WaterFixtureGroup(
                kind: .urinal,
                roomOrZone: "Restrooms Floors 1-4",
                quantity: 12,
                flowRateValue: 1.0,
                flowRateUnit: "gpf",
                leakObserved: false,
                walkTimestamp: "00:05",
                sourceNote: "Flushometer count from walkthrough"
            ),
        ]

        let starterRCx: [RCxFinding] = [
            RCxFinding(
                roomOrZone: "Roof Zone A",
                title: "RTU-2 Economizer Damper Stuck 35% Open",
                observation: "Voice note at 00:04: actuator linkage slipped; cooling running against hot outside air.",
                categoryTag: "ASHRAE 0.2 RCx",
                walkTimestamp: "00:04",
                linkedEquipmentTag: "RTU-2 East Wing"
            ),
        ]

        var building = EBEWEBuilding(
            ownerUid: ownerUid,
            workspaceCode: workspaceCode,
            isImmutableDemo: false,
            updatedByPlatform: "ios",
            reportingYear: 2025,
            buildingName: "Wilshire Plaza Tower",
            rawBuildingID: "T00021",
            normalizedBuildingID: "999000000021",
            address: "3500 Wilshire Blvd",
            postalCode: "90010",
            ownership: .privatelyOwned,
            primaryType: .office,
            cbcGrossSqFt: 84_500,
            espmGrossSqFt: 72_000,
            yearBuilt: 1978,
            occupancyPercent: 91,
            hasPhysicalGasMeter: true,
            residentialAccountCount: 0,
            enrolledLADWPWholeBuildingWaterSync: false,
            solarMode: .none,
            mistakenlyLoggedGrossSolarWithNetGrid: false,
            exemption: ExemptionScreening(),
            meterScans: [],
            useDetails: useDetails,
            recordedVideoFilename: nil,
            crossCheckAudit: nil,
            privacyReceipts: [],
            billEntries: [],
            queuedPDFs: [],
            dqcAIRemediation: nil,
            checklist: checklist,
            equipmentInventory: starterEquipment,
            waterFixtures: starterWater,
            rcxFindings: starterRCx,
            spatialZones: starterZones
        )

        let spatial = RoomPlanSpatialService.summarize(building: building)
        building.useDetails.percentHeated = spatial.percentHeated
        building.useDetails.percentCooled = spatial.percentCooled

        let issues = EBEWERulesEngine.validateBuilding(building)
        building.blockerCount = issues.filter { $0.severity.isBlockerLike }.count
        building.warningCount = issues.filter { $0.severity == .warning }.count
        return building
    }

    static func makeTenantLeaseSnippetText() -> String {
        """
        COMMERCIAL OFFICE LEASE - SUITE 400 ADDENDUM
        Tenant: Jane Doe
        Contact Phone: (213) 555-0199
        Email: jdoe@tenant-example.com
        LADWP Account #573-685-9912

        Section 14.3 Utility Benchmarking Disclosure:
        Owner and its authorized energy benchmarking agent are granted annual utility consumption \
        disclosure rights for City of Los Angeles EBEWE (LAMC 91.9701) and California AB 802 reporting.

        SoCalGas CISR Authorization:
        Customer of Record: Jane Doe
        [X] EPA Benchmarking (Authorized for Portfolio Manager whole-building reporting)
        """
    }

    static func makeLADWPElectricPlateJPEG() -> Data {
        renderPlateJPEG(
            header: "LADWP COMMERCIAL ELECTRIC METER",
            accent: UIColor(red: 0.08, green: 0.34, blue: 0.68, alpha: 1),
            lines: [
                "METER NO: PM00209-00042119",
                "SA #: 5736850334",
                "CT MULTIPLIER: 40",
                "480Y/277V 3-PHASE 4-WIRE",
                "LOCATION: BASEMENT VAULT B2",
            ]
        )
    }

    static func makeSoCalGasPlateJPEG() -> Data {
        renderPlateJPEG(
            header: "SOCALGAS NATURAL GAS METER",
            accent: UIColor(red: 0.06, green: 0.48, blue: 0.36, alpha: 1),
            lines: [
                "SERIAL: 48291037",
                "UNITS: THERMS (CCF ADJUSTED)",
                "SA #: 9001122334",
                "MAX PRESSURE: 5 PSI",
                "LOCATION: GARAGE RISER ROOM",
            ]
        )
    }

    static func makeLobbyHoursSignJPEG() -> Data {
        renderPlateJPEG(
            header: "WILSHIRE PLAZA BUILDING HOURS",
            accent: UIColor(red: 0.22, green: 0.25, blue: 0.32, alpha: 1),
            lines: [
                "3500 WILSHIRE BLVD, LOS ANGELES 90010",
                "MON-FRI: 7:00 AM - 8:00 PM",
                "SAT: 8:00 AM - 1:00 PM",
                "SUN: CLOSED (70 HRS/WK TOTAL)",
                "MAIN SHIFT STAFF: ~160",
            ]
        )
    }

    static func makeChillerPlateJPEG() -> Data {
        renderPlateJPEG(
            header: "TRANE CENTRAVAC  NAMEPLATE",
            accent: UIColor(red: 0.14, green: 0.42, blue: 0.35, alpha: 1.0),
            lines: [
                "TAG: CH-2  |  CENTRIFUGAL CHILLER",
                "MODEL: CVHE-150  |  SERIAL: L24K08912",
                "CAPACITY: 150 TONS  |  460V 3-PHASE 60HZ",
                "RATED INPUT: 98.5 KW  |  VFD EQUIPPED",
                "REFRIGERANT: R-1233ZD(E)  |  MECH ROOM B1",
            ]
        )
    }

    static func makeGlaredRTUPlateJPEG() -> Data {
        let size = CGSize(width: 960, height: 540)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            UIColor(white: 0.92, alpha: 1.0).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let plateRect = CGRect(x: 24, y: 24, width: size.width - 48, height: size.height - 48)
            UIColor.white.setFill()
            ctx.fill(plateRect)
            UIColor(red: 0.53, green: 0.29, blue: 0.09, alpha: 1.0).setStroke()
            ctx.cgContext.setLineWidth(6)
            ctx.cgContext.stroke(plateRect)

            UIColor(red: 0.53, green: 0.29, blue: 0.09, alpha: 1.0).setFill()
            ctx.fill(CGRect(x: 36, y: 36, width: size.width - 72, height: 84))

            let headerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 28, weight: .bold),
                .foregroundColor: UIColor.white,
            ]
            "CARRIER WEATHERMASTER  ROOFTOP UNIT".draw(
                in: CGRect(x: 64, y: 58, width: size.width - 128, height: 48),
                withAttributes: headerAttrs
            )

            let bodyAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 25, weight: .semibold),
                .foregroundColor: UIColor.black,
            ]
            let lines = [
                "TAG: RTU-3 WEST  |  ROOF ZONE A",
                "CAPACITY: 20 TONS PACKAGED  |  208/230V 3-PH",
                "MODEL: [SUN GLARE]  |  SERIAL: [OBSCURED]",
                "ECONOMIZER DAMPER: CHECK ACTUATOR",
                "RATED COOLING INPUT: 22.8 KW  |  NO VFD",
            ]
            for (index, line) in lines.enumerated() {
                let y = 152 + CGFloat(index) * 58
                line.draw(in: CGRect(x: 64, y: y, width: size.width - 128, height: 44), withAttributes: bodyAttrs)
            }

            // Diagonal white sun-glare reflection across the middle serial region.
            ctx.cgContext.saveGState()
            ctx.cgContext.translateBy(x: 420, y: 270)
            ctx.cgContext.rotate(by: -0.22)
            UIColor.white.withAlphaComponent(0.76).setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: -240, y: -42, width: 480, height: 84))
            ctx.cgContext.restoreGState()
        }
        return image.jpegData(compressionQuality: 0.88) ?? Data()
    }

    static func makeSampleLADWPAndSoCalGasPDF() -> Data {
        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)
        return renderer.pdfData { ctx in
            // Page 1: Master Account Summary
            ctx.beginPage()
            drawPDFPage(
                title: "LADWP CONSOLIDATED COMMERCIAL STATEMENT (PAGE 1 OF 6)",
                subtitle: "ACCOUNT NUMBER: 573 685 0000 | 3500 WILSHIRE BLVD, LOS ANGELES, CA 90010",
                rows: [
                    "NOTE: Master Account spans Electric, Water, and LASAN Sewer/Fire SAs.",
                    "Parse individual Service Account (SA #) blocks on Pages 2-6.",
                    "",
                    "INCLUDED SERVICE ACCOUNTS:",
                    "  SA #: 5736850334  Main Building Electric (Meter PM00209-00042119, 40x CT)",
                    "  SA #: 5736850411  Garage Lighting Electric (Meter M00019-00008761)",
                    "  SA #: 5736850502  Compound Potable Water (Meter 90126258, SMALL + LARGE)",
                    "  SA #: 5736850998  LASAN Bureau of Sanitation Sewer (EXCLUDE FROM ESPM)",
                    "  SA #: 5736850999  Standby Fire Service (EXCLUDE FROM ESPM)",
                    "  SA #: 9001122334  SoCalGas Natural Gas (Meter 48291037)",
                ]
            )

            // Page 2: SA 5736850334 Main Electric with intentional 12-day July gap
            ctx.beginPage()
            drawPDFPage(
                title: "LADWP ELECTRIC SERVICE ACCOUNT (PAGE 2 OF 6)",
                subtitle: "SA #: 5736850334 | METER NUMBER: PM00209-00042119 | MULTIPLIER: 40",
                rows: [
                    "BILLING PERIOD         DAYS   KWH (X40 APPLIED)   AMOUNT USD   STATUS",
                    "2025-01-01 to 2025-02-06  36    48,400 kWh         $9,680.00   Actual",
                    "2025-02-06 to 2025-03-06  28    44,120 kWh         $8,824.00   Actual",
                    "2025-03-06 to 2025-04-06  31    45,600 kWh         $9,120.00   Actual",
                    "2025-04-06 to 2025-05-06  30    46,800 kWh         $9,360.00   Actual",
                    "2025-05-06 to 2025-06-06  31    49,200 kWh         $9,840.00   Actual",
                    "2025-06-06 to 2025-07-15  39    58,000 kWh        $11,600.00   Actual",
                    "2025-07-27 to 2025-08-15  19    31,200 kWh         $6,240.00   Actual",
                    "2025-08-15 to 2025-09-15  31    54,400 kWh        $10,880.00   Actual",
                    "2025-09-15 to 2025-10-15  30    47,900 kWh         $9,580.00   Actual",
                    "2025-10-15 to 2025-11-15  31    45,200 kWh         $9,040.00   Actual",
                    "2025-11-15 to 2025-12-31  46    63,100 kWh        $12,620.00   Actual",
                ]
            )

            // Page 3: SA 5736850411 Garage Electric
            ctx.beginPage()
            drawPDFPage(
                title: "LADWP GARAGE ELECTRIC SERVICE ACCOUNT (PAGE 3 OF 6)",
                subtitle: "SA #: 5736850411 | METER NUMBER: M00019-00008761 | MULTIPLIER: 1",
                rows: [
                    "BILLING PERIOD         DAYS   KWH      AMOUNT USD   STATUS",
                    "2025-01-01 to 2025-02-06  36    5,200    $1,040.00   Actual",
                    "2025-02-06 to 2025-03-06  28    4,100      $820.00   Actual",
                    "2025-03-06 to 2025-04-06  31    4,350      $870.00   Actual",
                    "2025-04-06 to 2025-05-06  30    4,200      $840.00   Actual",
                    "2025-05-06 to 2025-06-06  31    4,400      $880.00   Actual",
                    "2025-06-06 to 2025-07-06  30    4,300      $860.00   Actual",
                    "2025-07-06 to 2025-08-06  31    4,500      $900.00   Actual",
                    "2025-08-06 to 2025-09-06  31    4,450      $890.00   Actual",
                    "2025-09-06 to 2025-10-06  30    4,250      $850.00   Actual",
                    "2025-10-06 to 2025-11-06  31    4,380      $876.00   Actual",
                    "2025-11-06 to 2025-12-31  55    7,420    $1,484.00   Actual",
                ]
            )

            // Page 4: SA 5736850502 Compound Potable Water (SMALL + LARGE dials summed)
            ctx.beginPage()
            drawPDFPage(
                title: "LADWP COMPOUND POTABLE WATER (PAGE 4 OF 6)",
                subtitle: "SA #: 5736850502 | METER NUMBER: 90126258 | MIXED INDOOR/OUTDOOR (1 HCF = 1 CCF)",
                rows: [
                    "BILLING PERIOD         SMALL   LARGE   TOTAL HCF   AMOUNT USD",
                    "2025-01-01 to 2025-02-06  373     177     550 HCF     $3,850.00",
                    "2025-02-06 to 2025-03-06  310     140     450 HCF     $3,150.00",
                    "2025-03-06 to 2025-04-06  340     160     500 HCF     $3,500.00",
                    "2025-04-06 to 2025-05-06  355     165     520 HCF     $3,640.00",
                    "2025-05-06 to 2025-06-06  390     190     580 HCF     $4,060.00",
                    "2025-06-06 to 2025-07-06  410     210     620 HCF     $4,340.00",
                    "2025-07-06 to 2025-08-06  430     220     650 HCF     $4,550.00",
                    "2025-08-06 to 2025-09-06  425     215     640 HCF     $4,480.00",
                    "2025-09-06 to 2025-10-06  380     180     560 HCF     $3,920.00",
                    "2025-10-06 to 2025-11-06  360     165     525 HCF     $3,675.00",
                    "2025-11-06 to 2025-12-31  510     240     750 HCF     $5,250.00",
                ]
            )

            // Page 5: LASAN Sewer & Standby Fire (Excluded)
            ctx.beginPage()
            drawPDFPage(
                title: "NON-BENCHMARK MUNICIPAL CHARGES (PAGE 5 OF 6)",
                subtitle: "EXCLUDE FROM ESPM ENERGY & WATER TOTALS",
                rows: [
                    "SA #: 5736850998  LASAN Bureau of Sanitation Sewer Charges",
                    "  2025 Annual Sewer Service Charge Total: $18,420.00 (Excluded_Sewer_Fire)",
                    "",
                    "SA #: 5736850999  LADWP Standby Fire Service",
                    "  Meter: FIRE-90126259  Annual Standby Fire Line Fee: $2,160.00 (Excluded_Sewer_Fire)",
                ]
            )

            // Page 6: SoCalGas Commercial Statement
            ctx.beginPage()
            drawPDFPage(
                title: "SOCALGAS COMMERCIAL NATURAL GAS STATEMENT (PAGE 6 OF 6)",
                subtitle: "SA #: 9001122334 | METER NUMBER: 48291037 | UNIT: THERMS",
                rows: [
                    "BILLING PERIOD         DAYS   THERMS    AMOUNT USD   STATUS",
                    "2025-01-01 to 2025-02-01  31    1,420    $2,130.00   Actual",
                    "2025-02-01 to 2025-03-01  28    1,280    $1,920.00   Actual",
                    "2025-03-01 to 2025-04-01  31    1,050    $1,575.00   Actual",
                    "2025-04-01 to 2025-05-01  30      840    $1,260.00   Actual",
                    "2025-05-01 to 2025-06-01  31      620      $930.00   Actual",
                    "2025-06-01 to 2025-07-01  30      480      $720.00   Actual",
                    "2025-07-01 to 2025-08-01  31      440      $660.00   Actual",
                    "2025-08-01 to 2025-09-01  31      450      $675.00   Actual",
                    "2025-09-01 to 2025-10-01  30      540      $810.00   Actual",
                    "2025-10-01 to 2025-11-01  31      780    $1,170.00   Actual",
                    "2025-11-01 to 2025-12-01  30    1,150    $1,725.00   Actual",
                    "2025-12-01 to 2025-12-31  30    1,390    $2,085.00   Actual",
                ]
            )
        }
    }

    static func makeSampleWalkthroughVideoURL() async throws -> URL {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("wattwalk-demo-\(UUID().uuidString).mp4")
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        let width = 720
        let height = 480
        let fps: Int32 = 2
        let totalSeconds = 10
        let totalFrames = totalSeconds * Int(fps)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        input.expectsMediaDataInRealTime = false

        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32ARGB),
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: attrs
        )

        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let scenes: [(startSec: Int, badge: String, title: String, detail: String, color: UIColor)] = [
            (
                0,
                "00:00 | LOBBY HOURS PLAQUE",
                "WILSHIRE PLAZA TOWER",
                "MON-FRI 7:00 AM - 8:00 PM | SAT 8:00 AM - 1:00 PM\nTOTAL: 70 HRS/WK | 160 MAIN SHIFT WORKERS",
                UIColor(red: 0.12, green: 0.24, blue: 0.42, alpha: 1)
            ),
            (
                3,
                "00:03 | FLOOR 4 OFFICE SWEEP",
                "WORKSTATION & PC AUDIT",
                "18 ACTIVE WORKSTATIONS + MONITORS OBSERVED\nOPEN OFFICE COOLING / LIGHTING CONFIRMED",
                UIColor(red: 0.14, green: 0.34, blue: 0.36, alpha: 1)
            ),
            (
                6,
                "00:06 | FLOOR 4 BREAKROOM & PANTRY",
                "REFRIGERATION EQUIPMENT DETECTED",
                "2 COMMERCIAL REFRIGERATORS + 1 WALK-IN COOLER\n(NOT YET LOGGED IN ON-DEVICE INVENTORY)",
                UIColor(red: 0.56, green: 0.30, blue: 0.08, alpha: 1)
            ),
            (
                8,
                "00:08 | SUBTERRANEAN GARAGE VAULT",
                "3RD COMPOUND WATER METER FOUND",
                "LADWP WATER METER #90126258\nSMALL + LARGE COMPOUND DIALS (UNLOGGED ON DEVICE)",
                UIColor(red: 0.52, green: 0.14, blue: 0.18, alpha: 1)
            ),
        ]

        for frameIdx in 0..<totalFrames {
            let second = frameIdx / Int(fps)
            let scene = scenes.last(where: { second >= $0.startSec }) ?? scenes[0]
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(5))
            }
            if let buffer = makeScenePixelBuffer(
                width: width,
                height: height,
                timestamp: String(format: "00:%02d", second),
                badge: scene.badge,
                title: scene.title,
                detail: scene.detail,
                background: scene.color
            ) {
                let time = CMTime(value: CMTimeValue(frameIdx), timescale: fps)
                adaptor.append(buffer, withPresentationTime: time)
            }
        }

        input.markAsFinished()
        await writer.finishWriting()
        if let error = writer.error {
            throw error
        }
        return outputURL
    }

    // MARK: - Drawing Helpers

    private static func renderPlateJPEG(header: String, accent: UIColor, lines: [String]) -> Data {
        let size = CGSize(width: 900, height: 540)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.jpegData(withCompressionQuality: 0.88) { ctx in
            UIColor(white: 0.94, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let plateRect = CGRect(x: 36, y: 36, width: size.width - 72, height: size.height - 72)
            UIColor.white.setFill()
            ctx.fill(plateRect)
            accent.setStroke()
            ctx.cgContext.setLineWidth(6)
            ctx.cgContext.stroke(plateRect)

            accent.setFill()
            ctx.fill(CGRect(x: 36, y: 36, width: size.width - 72, height: 84))

            let headerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 28, weight: .bold),
                .foregroundColor: UIColor.white,
            ]
            header.draw(in: CGRect(x: 64, y: 58, width: size.width - 128, height: 48), withAttributes: headerAttrs)

            let bodyAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 26, weight: .semibold),
                .foregroundColor: UIColor.black,
            ]
            for (index, line) in lines.enumerated() {
                let y = 152 + CGFloat(index) * 58
                line.draw(in: CGRect(x: 64, y: y, width: size.width - 128, height: 44), withAttributes: bodyAttrs)
            }
        }
    }

    private static func drawPDFPage(title: String, subtitle: String, rows: [String]) {
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 15, weight: .bold),
            .foregroundColor: UIColor.black,
        ]
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: UIColor.darkGray,
        ]
        let rowAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: 10, weight: .regular),
            .foregroundColor: UIColor.black,
        ]

        title.draw(in: CGRect(x: 40, y: 42, width: 532, height: 24), withAttributes: titleAttrs)
        subtitle.draw(in: CGRect(x: 40, y: 68, width: 532, height: 20), withAttributes: subAttrs)

        var y: CGFloat = 108
        for row in rows {
            row.draw(in: CGRect(x: 40, y: y, width: 532, height: 18), withAttributes: rowAttrs)
            y += 20
        }
    }

    private static func makeScenePixelBuffer(
        width: Int,
        height: Int,
        timestamp: String,
        badge: String,
        title: String,
        detail: String,
        background: UIColor
    ) -> CVPixelBuffer? {
        var pixelBuffer: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32ARGB,
            attrs as CFDictionary,
            &pixelBuffer
        )
        guard status == kCVReturnSuccess, let buffer = pixelBuffer else { return nil }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { return nil }

        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }

        // Flip UIKit coordinate system for CoreGraphics buffer
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)

        background.setFill()
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let timeAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: 22, weight: .bold),
            .foregroundColor: UIColor.systemYellow,
        ]
        "REC \(timestamp)  \(badge)".draw(in: CGRect(x: 40, y: 40, width: 640, height: 34), withAttributes: timeAttrs)

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 32, weight: .bold),
            .foregroundColor: UIColor.white,
        ]
        title.draw(in: CGRect(x: 40, y: 120, width: 640, height: 80), withAttributes: titleAttrs)

        let detailAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: 20, weight: .medium),
            .foregroundColor: UIColor(white: 0.92, alpha: 1),
        ]
        detail.draw(in: CGRect(x: 40, y: 230, width: 640, height: 180), withAttributes: detailAttrs)

        return buffer
    }
}
