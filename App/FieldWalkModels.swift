import Foundation

// MARK: - LA EBEWE Phase II (A/RCx) & ASHRAE Level II Field Capture Models

enum EquipmentCategory: String, Codable, CaseIterable, Equatable, Sendable {
    case rooftopUnit = "rooftop_unit"
    case chiller = "chiller"
    case boiler = "boiler"
    case splitHeatPump = "split_system_heat_pump"
    case waterHeater = "water_heater"
    case fanPumpMotor = "fan_pump_motor"
    case lightingFixture = "lighting_fixture"
    case bmsControls = "bms_controls"
    case electricalPanel = "electrical_panel"

    var displayName: String {
        switch self {
        case .rooftopUnit: return "Rooftop Unit (RTU)"
        case .chiller: return "Chiller"
        case .boiler: return "Boiler"
        case .splitHeatPump: return "Split / Heat Pump"
        case .waterHeater: return "Water Heater (DHW)"
        case .fanPumpMotor: return "Fan / Pump Motor"
        case .lightingFixture: return "Lighting Fixture"
        case .bmsControls: return "Controls / BMS"
        case .electricalPanel: return "Main Electrical Panel"
        }
    }

    var shortTag: String {
        switch self {
        case .rooftopUnit: return "HVAC"
        case .chiller: return "CHILLER"
        case .boiler: return "BOILER"
        case .splitHeatPump: return "HEAT PUMP"
        case .waterHeater: return "DHW"
        case .fanPumpMotor: return "MOTOR / VFD"
        case .lightingFixture: return "LIGHTING"
        case .bmsControls: return "BMS"
        case .electricalPanel: return "SWITCHGEAR"
        }
    }

    var systemImage: String {
        switch self {
        case .rooftopUnit, .splitHeatPump: return "wind"
        case .chiller: return "snowflake"
        case .boiler, .waterHeater: return "flame.fill"
        case .fanPumpMotor: return "fanblades.fill"
        case .lightingFixture: return "lightbulb.fill"
        case .bmsControls: return "slider.horizontal.3"
        case .electricalPanel: return "bolt.shield.fill"
        }
    }
}

struct EquipmentItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var category: EquipmentCategory
    var tagName: String
    var roomOrZone: String
    var manufacturer: String
    var modelNumber: String
    var serialNumber: String
    var capacityLabel: String
    var fuelType: String
    var voltagePhase: String
    var ratedKW: Double
    var quantity: Int = 1
    var hasVFD: Bool = false
    var qualityFlag: String?
    var qualitySuggestedValues: [String] = []
    var walkTimestamp: String
    var confirmed: Bool = false
    var platePhotoFilename: String? = nil
    var captureStatus: MeterCaptureStatus = .done
    var telemetry: InferenceTelemetry
}

extension EquipmentItem {
    enum CodingKeys: String, CodingKey {
        case id, createdAt, category, tagName, roomOrZone, manufacturer, modelNumber, serialNumber
        case capacityLabel, fuelType, voltagePhase, ratedKW, quantity, hasVFD
        case qualityFlag, qualitySuggestedValues, walkTimestamp, confirmed
        case platePhotoFilename, captureStatus, telemetry
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        category = try c.decodeIfPresent(EquipmentCategory.self, forKey: .category) ?? .rooftopUnit
        tagName = try c.decodeIfPresent(String.self, forKey: .tagName) ?? "Equipment"
        roomOrZone = try c.decodeIfPresent(String.self, forKey: .roomOrZone) ?? "Mechanical Room B1"
        manufacturer = try c.decodeIfPresent(String.self, forKey: .manufacturer) ?? "Verify on nameplate"
        modelNumber = try c.decodeIfPresent(String.self, forKey: .modelNumber) ?? "Pending nameplate photo"
        serialNumber = try c.decodeIfPresent(String.self, forKey: .serialNumber) ?? "Pending nameplate photo"
        capacityLabel = try c.decodeIfPresent(String.self, forKey: .capacityLabel) ?? "Verify capacity"
        fuelType = try c.decodeIfPresent(String.self, forKey: .fuelType) ?? "Electric"
        voltagePhase = try c.decodeIfPresent(String.self, forKey: .voltagePhase) ?? "Verify voltage"
        ratedKW = try c.decodeIfPresent(Double.self, forKey: .ratedKW) ?? 0
        quantity = try c.decodeIfPresent(Int.self, forKey: .quantity) ?? 1
        hasVFD = try c.decodeIfPresent(Bool.self, forKey: .hasVFD) ?? false
        qualityFlag = try c.decodeIfPresent(String.self, forKey: .qualityFlag)
        qualitySuggestedValues = try c.decodeIfPresent([String].self, forKey: .qualitySuggestedValues) ?? []
        walkTimestamp = try c.decodeIfPresent(String.self, forKey: .walkTimestamp) ?? "00:00"
        confirmed = try c.decodeIfPresent(Bool.self, forKey: .confirmed) ?? false
        platePhotoFilename = try c.decodeIfPresent(String.self, forKey: .platePhotoFilename)
        captureStatus = try c.decodeIfPresent(MeterCaptureStatus.self, forKey: .captureStatus) ?? .done
        telemetry = try c.decode(InferenceTelemetry.self, forKey: .telemetry)
    }
}

enum WaterFixtureKind: String, Codable, CaseIterable, Equatable, Sendable {
    case toilet = "toilet"
    case urinal = "urinal"
    case restroomFaucet = "restroom_faucet"
    case showerhead = "showerhead"
    case kitchenFaucet = "kitchen_faucet"
    case coolingTower = "cooling_tower"
    case irrigationController = "irrigation_controller"

    var displayName: String {
        switch self {
        case .toilet: return "Toilet"
        case .urinal: return "Urinal"
        case .restroomFaucet: return "Restroom Faucet"
        case .showerhead: return "Showerhead"
        case .kitchenFaucet: return "Breakroom Faucet"
        case .coolingTower: return "Cooling Tower Make-Up"
        case .irrigationController: return "Irrigation Controller"
        }
    }

    var defaultUnit: String {
        switch self {
        case .toilet, .urinal: return "gpf"
        case .restroomFaucet, .showerhead, .kitchenFaucet: return "gpm"
        case .coolingTower, .irrigationController: return "cycles/zones"
        }
    }
}

struct WaterFixtureGroup: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var kind: WaterFixtureKind
    var roomOrZone: String
    var quantity: Int
    var flowRateValue: Double
    var flowRateUnit: String
    var leakObserved: Bool = false
    var walkTimestamp: String
    var sourceNote: String
}

struct RCxFinding: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var roomOrZone: String
    var title: String
    var observation: String
    var categoryTag: String
    var walkTimestamp: String
    var linkedEquipmentTag: String?
    var resolvedOnSite: Bool = false
}

enum ConditioningType: String, Codable, CaseIterable, Equatable, Sendable {
    case heatedAndCooled = "heated_and_cooled"
    case heatedOnly = "heated_only"
    case cooledOnly = "cooled_only"
    case unconditioned = "unconditioned"
    case enclosedParking = "enclosed_parking"

    var displayName: String {
        switch self {
        case .heatedAndCooled: return "Heated & Cooled"
        case .heatedOnly: return "Heated Only"
        case .cooledOnly: return "Cooled Only"
        case .unconditioned: return "Unconditioned"
        case .enclosedParking: return "Enclosed Parking (Carved Out)"
        }
    }

    var isHeated: Bool {
        self == .heatedAndCooled || self == .heatedOnly
    }

    var isCooled: Bool {
        self == .heatedAndCooled || self == .cooledOnly
    }

    var isParkingCarveOut: Bool {
        self == .enclosedParking
    }
}

enum SpatialMeasurementSource: String, Codable, Equatable, Sendable {
    case lidarRoomPlan = "lidar_roomplan"
    case arkitMesh = "arkit_mesh"
    case mapkitFootprint = "mapkit_footprint"
    case geminiClassified = "gemini_classified"
    case auditorEntered = "auditor_entered"

    var badgeLabel: String {
        switch self {
        case .lidarRoomPlan: return "LiDAR RoomPlan"
        case .arkitMesh: return "ARKit Mesh"
        case .mapkitFootprint: return "MapKit Footprint"
        case .geminiClassified: return "Gemini 4 Classified"
        case .auditorEntered: return "Auditor Entry"
        }
    }
}

struct SpatialZoneRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var zoneName: String
    var spaceUseLabel: String
    var areaSqFt: Int
    var conditioning: ConditioningType
    var windowToWallRatioPercent: Int
    var measurementSource: SpatialMeasurementSource
    var hvacVisualEvidence: String
    var walkTimestamp: String?
}

struct VoiceWalkNote: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var walkTimestamp: String
    var roomOrZone: String
    var transcript: String
    var extractedSummary: String
    var linkedTags: [String]
}

enum ConservationMeasureTrack: String, Codable, Equatable, Sendable {
    case rcxNoLowCost = "rcx_no_low_cost"
    case capitalEnergyRetrofit = "capital_energy_retrofit"
    case waterRetrofit = "water_retrofit"

    var displayName: String {
        switch self {
        case .rcxNoLowCost: return "RCx / No-Low Cost"
        case .capitalEnergyRetrofit: return "Energy Retrofit (ECM)"
        case .waterRetrofit: return "Water Retrofit (WCM)"
        }
    }
}

struct ASHRAEConservationMeasure: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var code: String
    var track: ConservationMeasureTrack
    var title: String
    var existingCondition: String
    var proposedAction: String
    var annualKWhSavings: Double
    var annualPeakKWSavings: Double
    var annualThermsSavings: Double
    var annualWaterGalSavings: Double
    var annualCostSavingsUSD: Double
    var estimatedCapexUSD: Double
    var simplePaybackYears: Double
    var annualMTCO2eReduction: Double
    var interactiveEffectNote: String
}

struct SolarRooftopAssessment: Codable, Equatable, Sendable {
    var assessedAt: Date = Date()
    var roofGroundAreaSqFt: Int
    var estimatedStories: Int
    var cbcImpliedFootprintSqFt: Int
    var usableSolarAreaSqFt: Int
    var maxPanelCount: Int
    var systemCapacityKWdc: Double
    var annualEnergyAcKWh: Double
    var annualCarbonOffsetMTCO2e: Double
    var siteContextSummary: String
    var mapsCitationsCount: Int
    var mapsPlaceTitles: [String] = []
    var mapsPlaceURLs: [String] = []
    var sourceLabel: String
    var telemetry: InferenceTelemetry

    enum CodingKeys: String, CodingKey {
        case assessedAt, roofGroundAreaSqFt, estimatedStories, cbcImpliedFootprintSqFt
        case usableSolarAreaSqFt, maxPanelCount, systemCapacityKWdc, annualEnergyAcKWh
        case annualCarbonOffsetMTCO2e, siteContextSummary, mapsCitationsCount
        case mapsPlaceTitles, mapsPlaceURLs, sourceLabel, telemetry
    }

    init(
        assessedAt: Date = Date(),
        roofGroundAreaSqFt: Int,
        estimatedStories: Int,
        cbcImpliedFootprintSqFt: Int,
        usableSolarAreaSqFt: Int,
        maxPanelCount: Int,
        systemCapacityKWdc: Double,
        annualEnergyAcKWh: Double,
        annualCarbonOffsetMTCO2e: Double,
        siteContextSummary: String,
        mapsCitationsCount: Int,
        mapsPlaceTitles: [String] = [],
        mapsPlaceURLs: [String] = [],
        sourceLabel: String,
        telemetry: InferenceTelemetry
    ) {
        self.assessedAt = assessedAt
        self.roofGroundAreaSqFt = roofGroundAreaSqFt
        self.estimatedStories = estimatedStories
        self.cbcImpliedFootprintSqFt = cbcImpliedFootprintSqFt
        self.usableSolarAreaSqFt = usableSolarAreaSqFt
        self.maxPanelCount = maxPanelCount
        self.systemCapacityKWdc = systemCapacityKWdc
        self.annualEnergyAcKWh = annualEnergyAcKWh
        self.annualCarbonOffsetMTCO2e = annualCarbonOffsetMTCO2e
        self.siteContextSummary = siteContextSummary
        self.mapsCitationsCount = mapsCitationsCount
        self.mapsPlaceTitles = mapsPlaceTitles
        self.mapsPlaceURLs = mapsPlaceURLs
        self.sourceLabel = sourceLabel
        self.telemetry = telemetry
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        assessedAt = try c.decodeIfPresent(Date.self, forKey: .assessedAt) ?? Date()
        roofGroundAreaSqFt = try c.decode(Int.self, forKey: .roofGroundAreaSqFt)
        estimatedStories = try c.decode(Int.self, forKey: .estimatedStories)
        cbcImpliedFootprintSqFt = try c.decode(Int.self, forKey: .cbcImpliedFootprintSqFt)
        usableSolarAreaSqFt = try c.decode(Int.self, forKey: .usableSolarAreaSqFt)
        maxPanelCount = try c.decode(Int.self, forKey: .maxPanelCount)
        systemCapacityKWdc = try c.decode(Double.self, forKey: .systemCapacityKWdc)
        annualEnergyAcKWh = try c.decode(Double.self, forKey: .annualEnergyAcKWh)
        annualCarbonOffsetMTCO2e = try c.decode(Double.self, forKey: .annualCarbonOffsetMTCO2e)
        siteContextSummary = try c.decode(String.self, forKey: .siteContextSummary)
        mapsCitationsCount = try c.decodeIfPresent(Int.self, forKey: .mapsCitationsCount) ?? 0
        mapsPlaceTitles = try c.decodeIfPresent([String].self, forKey: .mapsPlaceTitles) ?? []
        mapsPlaceURLs = try c.decodeIfPresent([String].self, forKey: .mapsPlaceURLs) ?? []
        sourceLabel = try c.decode(String.self, forKey: .sourceLabel)
        telemetry = try c.decode(InferenceTelemetry.self, forKey: .telemetry)
    }
}

enum CALicenseType: String, Codable, CaseIterable, Equatable, Sendable {
    case mechanical = "M"
    case electrical = "E"
    case civil = "C"
    case structural = "S"
    case architect = "A"

    var displayName: String {
        switch self {
        case .mechanical: return "Mechanical PE (M)"
        case .electrical: return "Electrical PE (E)"
        case .civil: return "Civil PE (C)"
        case .structural: return "Structural PE (S)"
        case .architect: return "CA Architect (A)"
        }
    }
}

struct LPCertificationState: Codable, Equatable, Sendable {
    var supervisingEngineerName: String = ""
    var licenseType: CALicenseType = .mechanical
    var licenseNumber: String = ""
    var licenseExpiration: String = ""
    var functionalPerformanceTestingDone: Bool = false
    var operatorTrainingConducted: Bool = false
    var ashraeLevelIIAcknowledged: Bool = true
    var arcxRegistrationFeePaid: Bool = false
}

// MARK: - LAMC Table 91.9708.2 Phase II A/RCx Due-Date Lookup

struct PhaseIIDueDateInfo: Equatable, Sendable {
    let lastDigit: Int
    let dueDateLabel: String
    let filingWindowLabel: String
    let isUrgentCycle: Bool
}

enum PhaseIIDueDateLookup {
    static func lookup(normalizedBuildingID: String) -> PhaseIIDueDateInfo? {
        let digits = normalizedBuildingID.filter(\.isNumber)
        guard let lastChar = digits.last, let d = Int(String(lastChar)) else { return nil }
        switch d {
        case 0, 1:
            return PhaseIIDueDateInfo(
                lastDigit: d,
                dueDateLabel: "Dec 1, 2026",
                filingWindowLabel: "Aug 1 - Dec 1, 2026 (LAMC Table 91.9708.2)",
                isUrgentCycle: true
            )
        case 2, 3:
            return PhaseIIDueDateInfo(
                lastDigit: d,
                dueDateLabel: "Dec 1, 2027",
                filingWindowLabel: "Aug 1 - Dec 1, 2027 (LAMC Table 91.9708.2)",
                isUrgentCycle: false
            )
        case 4, 5:
            return PhaseIIDueDateInfo(
                lastDigit: d,
                dueDateLabel: "Dec 1, 2028",
                filingWindowLabel: "Aug 1 - Dec 1, 2028 (LAMC Table 91.9708.2)",
                isUrgentCycle: false
            )
        case 6, 7:
            return PhaseIIDueDateInfo(
                lastDigit: d,
                dueDateLabel: "Dec 1, 2029",
                filingWindowLabel: "Aug 1 - Dec 1, 2029 (LAMC Table 91.9708.2)",
                isUrgentCycle: false
            )
        default:
            return PhaseIIDueDateInfo(
                lastDigit: d,
                dueDateLabel: "Dec 1, 2030",
                filingWindowLabel: "Aug 1 - Dec 1, 2030 (LAMC Table 91.9708.2)",
                isUrgentCycle: false
            )
        }
    }
}

// MARK: - Before-You-Leave 12-Point LA EBEWE A/RCx Completeness Gate

struct BeforeYouLeaveItem: Identifiable, Equatable, Sendable {
    let id: String
    let track: String
    let title: String
    let detail: String
    let isCovered: Bool
    let countLabel: String
}

enum BeforeYouLeaveEvaluator {
    static func evaluate(building: EBEWEBuilding) -> [BeforeYouLeaveItem] {
        let eq = building.equipmentInventory
        let wf = building.waterFixtures
        let rcx = building.rcxFindings
        let hvacCount = eq.filter { [.rooftopUnit, .chiller, .boiler, .splitHeatPump].contains($0.category) }.count
        let motorCount = eq.filter { $0.category == .fanPumpMotor }.count
        let bmsCount = eq.filter { $0.category == .bmsControls }.count
        let lightingCount = eq.filter { $0.category == .lightingFixture }.count
        let dhwCount = eq.filter { $0.category == .waterHeater }.count
        let panelCount = eq.filter { $0.category == .electricalPanel }.count
        let meterCount = building.meterScans.count
        let restroomCount = wf.filter { [.toilet, .urinal, .restroomFaucet, .showerhead].contains($0.kind) }.count
        let kitchenOrCoolingWater = wf.filter { [.kitchenFaucet, .coolingTower, .irrigationController].contains($0.kind) }.count
        let openFlags = eq.filter { $0.qualityFlag != nil && !$0.confirmed }.count
        let conditionedZonesCovered = !building.spatialZones.isEmpty

        return [
            BeforeYouLeaveItem(
                id: "arcx-hvac",
                track: "ENERGY",
                title: "HVAC Central Plant & RTU Nameplates",
                detail: "Chillers, boilers, rooftop units, split/heat pumps",
                isCovered: hvacCount > 0,
                countLabel: "\(hvacCount) logged"
            ),
            BeforeYouLeaveItem(
                id: "arcx-motors",
                track: "ENERGY",
                title: "Distribution Pumps, Fans & VFDs",
                detail: "HP, efficiency, and variable frequency drive status",
                isCovered: motorCount > 0,
                countLabel: "\(motorCount) logged"
            ),
            BeforeYouLeaveItem(
                id: "arcx-bms",
                track: "ENERGY",
                title: "Controls / BMS Schedules & Setpoints",
                detail: "Occupied/unoccupied schedules or thermostat check",
                isCovered: bmsCount > 0 || building.useDetails.weeklyOperatingHours > 0,
                countLabel: bmsCount > 0 ? "\(bmsCount) BMS" : "\(Int(building.useDetails.weeklyOperatingHours)) hrs/wk"
            ),
            BeforeYouLeaveItem(
                id: "arcx-lighting",
                track: "ENERGY",
                title: "Lighting Inventory & Controls by Space",
                detail: "Office, corridor, parking fixtures and wattage density",
                isCovered: lightingCount > 0,
                countLabel: "\(lightingCount) zones"
            ),
            BeforeYouLeaveItem(
                id: "arcx-dhw",
                track: "ENERGY",
                title: "Domestic Hot Water (DHW) Nameplate",
                detail: "Water heater capacity, input Btu/h or kW, fuel",
                isCovered: dhwCount > 0,
                countLabel: "\(dhwCount) logged"
            ),
            BeforeYouLeaveItem(
                id: "arcx-panel",
                track: "ENERGY",
                title: "Main Electrical Panel / Switchgear",
                detail: "Main service rating and panel overview",
                isCovered: panelCount > 0,
                countLabel: panelCount > 0 ? "Captured" : "Missing"
            ),
            BeforeYouLeaveItem(
                id: "arcx-meters",
                track: "ENERGY",
                title: "Whole-Building Utility Meter Plates",
                detail: "LADWP electric, compound water, and SoCalGas meters",
                isCovered: meterCount > 0,
                countLabel: "\(meterCount) scanned"
            ),
            BeforeYouLeaveItem(
                id: "arcx-zones",
                track: "SPATIAL",
                title: "Conditioned Area & Parking Split",
                detail: "LiDAR / parcel zone areas, % heated/cooled, WWR",
                isCovered: conditionedZonesCovered,
                countLabel: conditionedZonesCovered ? "\(building.spatialZones.count) zones" : "Missing"
            ),
            BeforeYouLeaveItem(
                id: "arcx-restrooms",
                track: "WATER",
                title: "Restroom Water Fixtures (gpf / gpm)",
                detail: "Toilets, urinals, faucets counted per restroom type",
                isCovered: restroomCount > 0,
                countLabel: "\(restroomCount) groups"
            ),
            BeforeYouLeaveItem(
                id: "arcx-water-ext",
                track: "WATER",
                title: "Cooling Tower / Breakroom / Irrigation Water",
                detail: "Make-up water, breakroom faucets, irrigation zones",
                isCovered: kitchenOrCoolingWater > 0,
                countLabel: "\(kitchenOrCoolingWater) groups"
            ),
            BeforeYouLeaveItem(
                id: "arcx-rcx",
                track: "RCx",
                title: "Retro-Commissioning (ASHRAE 0.2) Observations",
                detail: "Stuck dampers, schedule overrides, worn belts, leaks",
                isCovered: !rcx.isEmpty,
                countLabel: "\(rcx.count) logged"
            ),
            BeforeYouLeaveItem(
                id: "arcx-flags",
                track: "QA",
                title: "Zero Unresolved Nameplate Glare Flags",
                detail: "Confirm or fix every flagged photo before leaving site",
                isCovered: openFlags == 0,
                countLabel: openFlags == 0 ? "All clear" : "\(openFlags) open"
            ),
        ]
    }
}
