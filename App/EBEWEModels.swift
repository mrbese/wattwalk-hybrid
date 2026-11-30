import Foundation

enum EBEWERoutingMode: String, Codable, Equatable, Sendable {
    case onlyOnDevice = "ONLY_ON_DEVICE"
    case preferOnDevice = "PREFER_ON_DEVICE"
    case preferInCloud = "PREFER_IN_CLOUD"
    case onlyInCloud = "ONLY_IN_CLOUD"
}

enum ExecutionEngine: String, Codable, Equatable, Sendable {
    case appleFoundationModels = "apple_fm"
    case localVisionAndRules = "local_vision_rules"
    case cloudGemini = "cloud_gemini"
    case serverPromptTemplate = "server_template"
    case queuedOffline = "queued_offline"
}

struct InferenceTelemetry: Codable, Equatable, Sendable {
    var taskName: String
    var routingMode: EBEWERoutingMode
    var engine: ExecutionEngine
    var modelName: String
    var latencyMs: Int
    var costLabel: String
    var fallbackReason: String?
    var upgradedFromLocal: Bool

    var pillTitle: String {
        switch engine {
        case .appleFoundationModels:
            if routingMode == .onlyOnDevice {
                return "Privacy Lock · Apple FM · $0 · \(latencyMs)ms"
            }
            return "On-Device · Apple FM · $0 · \(latencyMs)ms"
        case .localVisionAndRules:
            if routingMode == .onlyOnDevice {
                return "Privacy Lock · Local Rules · 0B Raw PII · \(latencyMs)ms"
            }
            return "On-Device · Vision + Rules · $0 · \(latencyMs)ms"
        case .cloudGemini:
            let prefix = upgradedFromLocal ? "Cloud Upgraded" : "Cloud"
            return latencyMs > 0
                ? "\(prefix) · \(modelName) · \(latencyMs)ms"
                : "\(prefix) · \(modelName) · Active"
        case .serverPromptTemplate:
            return "Cloud Template · \(modelName) · \(latencyMs)ms"
        case .queuedOffline:
            return "Queued Offline · Auto-Upgrades Online"
        }
    }
}

enum OwnershipClassification: String, Codable, CaseIterable, Equatable, Sendable {
    case privatelyOwned = "privately_owned"
    case localStateAgency = "local_state_agency"
    case cityOfLA = "city_of_la"

    var displayName: String {
        switch self {
        case .privatelyOwned: return "Privately Owned"
        case .localStateAgency: return "Local State Agency"
        case .cityOfLA: return "City of Los Angeles"
        }
    }

    var minimumCBCSqFt: Int {
        switch self {
        case .privatelyOwned, .localStateAgency: return 20_000
        case .cityOfLA: return 7_500
        }
    }
}

enum PrimaryPropertyType: String, Codable, CaseIterable, Equatable, Sendable {
    case office = "office"
    case multifamily = "multifamily"
    case retail = "retail"
    case warehouse = "warehouse"
    case hotel = "hotel"
    case standaloneParking = "standalone_parking"
    case mixedUse = "mixed_use"

    var displayName: String {
        switch self {
        case .office: return "Office"
        case .multifamily: return "Multifamily Housing"
        case .retail: return "Retail Store"
        case .warehouse: return "Warehouse / Industrial"
        case .hotel: return "Hotel"
        case .standaloneParking: return "Standalone Parking Garage"
        case .mixedUse: return "Mixed-Use"
        }
    }
}

enum ExemptionPathway: String, Codable, CaseIterable, Equatable, Sendable {
    case none = "none"
    case noCofO = "no_cofo"
    case fullYearRenovation = "full_year_renovation"
    case demolitionCommenced = "demolition_commenced"
    case zeroUtilityService = "zero_utility_service"
    case offTheGrid = "off_the_grid"
    case soundStage = "sound_stage"
    case hcaiHealthcare = "hcai_healthcare"
    case declaredDisaster = "declared_disaster"
    case belowThreshold = "below_threshold"
    case timeExtension = "time_extension"

    var displayName: String {
        switch self {
        case .none: return "None (Standard Phase I Filing)"
        case .noCofO: return "No CofO for Full Year (New Construction)"
        case .fullYearRenovation: return "Full-Year Unoccupied Renovation"
        case .demolitionCommenced: return "Demolition Permit & Work Commenced"
        case .zeroUtilityService: return "Zero Utility Service for Full Year"
        case .offTheGrid: return "Off the Grid (Zero Utility Meters)"
        case .soundStage: return "Sound Stage / Production (May 2 Cutoff)"
        case .hcaiHealthcare: return "HCAI / OSHPD Healthcare Facility"
        case .declaredDisaster: return "Declared Disaster (Red/Yellow Tag)"
        case .belowThreshold: return "Below Size Threshold / Non-Covered Scope"
        case .timeExtension: return "Time Extension (Utility Delay / Hardship)"
        }
    }

    var codeBasis: String {
        switch self {
        case .none: return "LAMC 91.9708.1"
        case .noCofO, .fullYearRenovation, .demolitionCommenced, .zeroUtilityService:
            return "LAMC 91.9705.3"
        case .offTheGrid: return "LADBS FAQ #14"
        case .soundStage, .hcaiHealthcare, .belowThreshold: return "LAMC 91.9703"
        case .declaredDisaster: return "LADBS Disaster Policy"
        case .timeExtension: return "LAMC 91.9708"
        }
    }

    var requiredProof: String {
        switch self {
        case .none:
            return "Standard annual LADBS registration ($64.66) + ESPM Data Request submission by June 1."
        case .noCofO:
            return "Copy of CofO or Temporary CofO issued after Jan 1 of the reporting year."
        case .fullYearRenovation:
            return "Issued LADBS renovation permit plus documentation of full-year unoccupancy."
        case .demolitionCommenced:
            return "Issued whole-building demolition permit plus confirmation work commenced on or before June 1."
        case .zeroUtilityService:
            return "Utility disconnect letters or zero-service statements covering Jan 1 through Dec 31."
        case .offTheGrid:
            return "Documentation confirming zero utility meter connections across all jurisdictions."
        case .soundStage:
            return "Executed sound stage / production lease agreement. Submit annually by May 2 (30 days before June 1)."
        case .hcaiHealthcare:
            return "Building ID, Address, HCAI Facility Name, License #, and BLD-XXXXX identifier."
        case .declaredDisaster:
            return "Building ID, LADBS Red/Yellow tag color, and inspection photos/records."
        case .belowThreshold:
            return "CofO, LA County Assessor record, or Architect/Engineer CBC GFA appraisal."
        case .timeExtension:
            return "Utility aggregation confirmation (LADWP/SoCalGas) or receivership/hardship documentation."
        }
    }
}

struct ExemptionScreening: Codable, Equatable, Sendable {
    var selectedPathway: ExemptionPathway = .none
    var claimsLowOccupancyOnly: Bool = false
    var supportingNotes: String = ""
}

enum MeterUtilityProvider: String, Codable, CaseIterable, Equatable, Sendable {
    case ladwpElectric = "LADWP_ELECTRIC"
    case ladwpWater = "LADWP_WATER"
    case socalGas = "SOCALGAS"
    case solarPV = "SOLAR_PV"

    var displayName: String {
        switch self {
        case .ladwpElectric: return "LADWP Electric"
        case .ladwpWater: return "LADWP Water"
        case .socalGas: return "SoCalGas"
        case .solarPV: return "On-Site Solar PV"
        }
    }

    var defaultUnit: String {
        switch self {
        case .ladwpElectric, .solarPV: return "kWh"
        case .ladwpWater: return "HCF"
        case .socalGas: return "therms"
        }
    }
}

enum MeterCaptureStatus: String, Codable, Equatable, Sendable {
    case done = "done"
    case queuedForCloud = "queued_for_cloud"
    case upgrading = "upgrading"
}

struct PhysicalMeterScan: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var provider: MeterUtilityProvider
    var meterSerialNumber: String
    var locationNote: String
    var photoFilename: String?
    var ocrText: String?
    var confidencePercent: Int
    var status: MeterCaptureStatus
    var telemetry: InferenceTelemetry
}

struct PropertyUseDetails: Codable, Equatable, Sendable {
    var weeklyOperatingHours: Double = 65
    var numberOfComputers: Int = 0
    var workersOnMainShift: Int = 0
    var percentCooled: Int = 100
    var percentHeated: Int = 100
    var lowRiseUnits: Int = 0
    var midRiseUnits: Int = 0
    var highRiseUnits: Int = 0
    var bedrooms: Int = 0
    var laundryHookupsCommon: Int = 0
    var irrigatedAreaSqFt: Int = 0
    var commercialRefrigerationUnits: Int = 0
    var walkInCoolerCount: Int = 0
    var hasCookingFacilities: Bool = false
    var coldStoragePercent: Int = 0
    var hotelRoomCount: Int = 0
    var openParkingSqFt: Int = 0
    var partiallyEnclosedParkingSqFt: Int = 0
    var completelyEnclosedParkingSqFt: Int = 0
    var hasSupplementalParkingHeat: Bool = false
    var vacantGrossSqFt: Int = 0
    var walkthroughNote: String = ""
    var confirmedByUser: Bool = false

    var totalParkingSqFt: Int {
        openParkingSqFt + partiallyEnclosedParkingSqFt + completelyEnclosedParkingSqFt
    }
}

enum ReconciliationCategory: String, Codable, Equatable, Sendable {
    case verified = "verified"
    case upgraded = "upgraded"
    case goBackAndVerify = "go_back_and_verify"
}

struct ReconciliationFinding: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var category: ReconciliationCategory
    var title: String
    var detail: String
    var videoTimestamp: String?
    var recommendedFieldKey: String?
    var recommendedValue: String?
    var applied: Bool = false
}

struct CrossCheckAudit: Codable, Equatable, Sendable {
    var ranAt: Date
    var snapshotsReviewedCount: Int
    var videoReviewed: Bool
    var tenantDocsKeptOnDeviceCount: Int
    var overallSummary: String
    var findings: [ReconciliationFinding]
    var telemetry: InferenceTelemetry
}

struct PrivacyReceipt: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var buildingId: UUID
    var workspaceCode: String
    var createdAt: Date = Date()
    var documentLabel: String
    var redactedSummary: String
    var hasUtilityDisclosureLeaseClause: Bool
    var cisrEPABenchmarkingChecked: Bool
    var scrubbedNamesCount: Int
    var scrubbedPhonesCount: Int
    var scrubbedEmailsCount: Int
    var scrubbedAccountDigitsCount: Int
    var bytesSentToCloud: Int = 0
    var platform: String = "ios"
    var telemetry: InferenceTelemetry
}

enum SolarMeteringMode: String, Codable, CaseIterable, Equatable, Sendable {
    case none = "none"
    case standardDualMeter = "standard_dual_meter"
    case utilityNetMeterThreeMeter = "utility_net_meter_three_meter"
    case fallbackWithoutExport = "fallback_without_export"

    var displayName: String {
        switch self {
        case .none: return "No On-Site Solar PV"
        case .standardDualMeter: return "Standard Dual-Meter (G, Ru, Rex known)"
        case .utilityNetMeterThreeMeter: return "Utility Net Meter (EPA Part 4, 3 Meters)"
        case .fallbackWithoutExport: return "No Export Data (EPA Part 3a/3b Grid Fallback)"
        }
    }
}

struct UtilityBillEntry: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var serviceAccountNumber: String
    var meterNumber: String
    var provider: MeterUtilityProvider
    var startDate: String
    var endDate: String
    var daysInPeriod: Int
    var usage: Double
    var unit: String
    var multiplier: Double
    var costUSD: Double
    var isEstimated: Bool
    var isExcludedSewerOrFire: Bool
    var sourcePDFName: String
}

struct QueuedPDFImport: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var filename: String
    var localFilename: String
    var addedAt: Date = Date()
    var status: MeterCaptureStatus
    var lastError: String?
}

enum ValidationSeverity: String, Codable, Equatable, Sendable {
    case blocker = "blocker"
    case scoreBlocker = "score_blocker"
    case warning = "warning"
    case gate = "gate"

    var isBlockerLike: Bool {
        self == .blocker || self == .scoreBlocker || self == .gate
    }
}

struct ValidationIssue: Identifiable, Codable, Equatable, Sendable {
    var id: String { "\(ruleID)-\(title)-\(detail.prefix(40))" }
    var ruleID: String
    var layer: String
    var severity: ValidationSeverity
    var title: String
    var detail: String
    var remediation: String
}

struct DQCAIRemediation: Codable, Equatable, Sendable {
    var generatedAt: Date
    var usedServerTemplate: Bool
    var templateID: String
    var text: String
    var telemetry: InferenceTelemetry
}

struct LADBSChecklistState: Codable, Equatable, Sendable {
    var sharedCorporatePortalEmail: String = ""
    var ladbsRegistrationFeePaid: Bool = false
    var ladbsRegistrationReceiptNumber: String = ""
    var ladbsPropertyAdminID: String = ""
    var espmStandardBuildingIDConfigured: Bool = false
    var espmWholeBuildingMetersAssociated: Bool = false
    var espmDataQualityCheckerPassed: Bool = false
    var ladbsDataRequestTransmitted: Bool = false
    var espmSubmissionDateString: String = ""
    var ladbsComplianceVerifiedPostIngestion: Bool = false
}

struct EBEWEBuilding: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var ownerUid: String = "local"
    var workspaceCode: String = "la-ebewe-demo"
    var isImmutableDemo: Bool = false
    var updatedByPlatform: String = "ios"
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var reportingYear: Int = 2025
    var buildingName: String
    var rawBuildingID: String
    var normalizedBuildingID: String
    var address: String
    var postalCode: String
    var ownership: OwnershipClassification = .privatelyOwned
    var primaryType: PrimaryPropertyType = .office
    var cbcGrossSqFt: Int
    var espmGrossSqFt: Int
    var yearBuilt: Int = 1978
    var occupancyPercent: Int = 90
    var hasPhysicalGasMeter: Bool = true
    var residentialAccountCount: Int = 0
    var enrolledLADWPWholeBuildingWaterSync: Bool = false
    var solarMode: SolarMeteringMode = .none
    var mistakenlyLoggedGrossSolarWithNetGrid: Bool = false
    var exemption: ExemptionScreening = ExemptionScreening()
    var meterScans: [PhysicalMeterScan] = []
    var useDetails: PropertyUseDetails = PropertyUseDetails()
    var recordedVideoFilename: String?
    var pendingVideoCrossCheck: Bool = false
    var crossCheckAudit: CrossCheckAudit?
    var privacyReceipts: [PrivacyReceipt] = []
    var billEntries: [UtilityBillEntry] = []
    var queuedPDFs: [QueuedPDFImport] = []
    var dqcAIRemediation: DQCAIRemediation?
    var checklist: LADBSChecklistState = LADBSChecklistState()
    var blockerCount: Int = 0
    var warningCount: Int = 0

    // Phase II (ASHRAE Level II / LA EBEWE A/RCx) & Hybrid Spatial Extensions
    var equipmentInventory: [EquipmentItem] = []
    var waterFixtures: [WaterFixtureGroup] = []
    var rcxFindings: [RCxFinding] = []
    var spatialZones: [SpatialZoneRecord] = []
    var voiceTimelineNotes: [VoiceWalkNote] = []
    var ashraeMeasures: [ASHRAEConservationMeasure] = []
    var lpCertification: LPCertificationState = LPCertificationState()
    var solarAssessment: SolarRooftopAssessment? = nil

    enum CodingKeys: String, CodingKey {
        case id, ownerUid, workspaceCode, isImmutableDemo, updatedByPlatform
        case createdAt, updatedAt, reportingYear, buildingName, rawBuildingID, normalizedBuildingID
        case address, postalCode, ownership, primaryType, cbcGrossSqFt, espmGrossSqFt
        case yearBuilt, occupancyPercent, hasPhysicalGasMeter, residentialAccountCount
        case enrolledLADWPWholeBuildingWaterSync, solarMode, mistakenlyLoggedGrossSolarWithNetGrid
        case exemption, meterScans, useDetails, recordedVideoFilename, pendingVideoCrossCheck, crossCheckAudit
        case privacyReceipts, billEntries, queuedPDFs, dqcAIRemediation, checklist
        case blockerCount, warningCount
        case equipmentInventory, waterFixtures, rcxFindings, spatialZones
        case voiceTimelineNotes, ashraeMeasures, lpCertification, solarAssessment
    }

    init(
        id: UUID = UUID(),
        ownerUid: String = "local",
        workspaceCode: String = "la-ebewe-demo",
        isImmutableDemo: Bool = false,
        updatedByPlatform: String = "ios",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        reportingYear: Int = 2025,
        buildingName: String,
        rawBuildingID: String,
        normalizedBuildingID: String,
        address: String,
        postalCode: String,
        ownership: OwnershipClassification = .privatelyOwned,
        primaryType: PrimaryPropertyType = .office,
        cbcGrossSqFt: Int,
        espmGrossSqFt: Int,
        yearBuilt: Int = 1978,
        occupancyPercent: Int = 90,
        hasPhysicalGasMeter: Bool = true,
        residentialAccountCount: Int = 0,
        enrolledLADWPWholeBuildingWaterSync: Bool = false,
        solarMode: SolarMeteringMode = .none,
        mistakenlyLoggedGrossSolarWithNetGrid: Bool = false,
        exemption: ExemptionScreening = ExemptionScreening(),
        meterScans: [PhysicalMeterScan] = [],
        useDetails: PropertyUseDetails = PropertyUseDetails(),
        recordedVideoFilename: String? = nil,
        pendingVideoCrossCheck: Bool = false,
        crossCheckAudit: CrossCheckAudit? = nil,
        privacyReceipts: [PrivacyReceipt] = [],
        billEntries: [UtilityBillEntry] = [],
        queuedPDFs: [QueuedPDFImport] = [],
        dqcAIRemediation: DQCAIRemediation? = nil,
        checklist: LADBSChecklistState = LADBSChecklistState(),
        blockerCount: Int = 0,
        warningCount: Int = 0,
        equipmentInventory: [EquipmentItem] = [],
        waterFixtures: [WaterFixtureGroup] = [],
        rcxFindings: [RCxFinding] = [],
        spatialZones: [SpatialZoneRecord] = [],
        voiceTimelineNotes: [VoiceWalkNote] = [],
        ashraeMeasures: [ASHRAEConservationMeasure] = [],
        lpCertification: LPCertificationState = LPCertificationState(),
        solarAssessment: SolarRooftopAssessment? = nil
    ) {
        self.id = id
        self.ownerUid = ownerUid
        self.workspaceCode = workspaceCode
        self.isImmutableDemo = isImmutableDemo
        self.updatedByPlatform = updatedByPlatform
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.reportingYear = reportingYear
        self.buildingName = buildingName
        self.rawBuildingID = rawBuildingID
        self.normalizedBuildingID = normalizedBuildingID
        self.address = address
        self.postalCode = postalCode
        self.ownership = ownership
        self.primaryType = primaryType
        self.cbcGrossSqFt = cbcGrossSqFt
        self.espmGrossSqFt = espmGrossSqFt
        self.yearBuilt = yearBuilt
        self.occupancyPercent = occupancyPercent
        self.hasPhysicalGasMeter = hasPhysicalGasMeter
        self.residentialAccountCount = residentialAccountCount
        self.enrolledLADWPWholeBuildingWaterSync = enrolledLADWPWholeBuildingWaterSync
        self.solarMode = solarMode
        self.mistakenlyLoggedGrossSolarWithNetGrid = mistakenlyLoggedGrossSolarWithNetGrid
        self.exemption = exemption
        self.meterScans = meterScans
        self.useDetails = useDetails
        self.recordedVideoFilename = recordedVideoFilename
        self.pendingVideoCrossCheck = pendingVideoCrossCheck
        self.crossCheckAudit = crossCheckAudit
        self.privacyReceipts = privacyReceipts
        self.billEntries = billEntries
        self.queuedPDFs = queuedPDFs
        self.dqcAIRemediation = dqcAIRemediation
        self.checklist = checklist
        self.blockerCount = blockerCount
        self.warningCount = warningCount
        self.equipmentInventory = equipmentInventory
        self.waterFixtures = waterFixtures
        self.rcxFindings = rcxFindings
        self.spatialZones = spatialZones
        self.voiceTimelineNotes = voiceTimelineNotes
        self.ashraeMeasures = ashraeMeasures
        self.lpCertification = lpCertification
        self.solarAssessment = solarAssessment
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        ownerUid = try c.decodeIfPresent(String.self, forKey: .ownerUid) ?? "local"
        workspaceCode = try c.decodeIfPresent(String.self, forKey: .workspaceCode) ?? "la-ebewe-demo"
        isImmutableDemo = try c.decodeIfPresent(Bool.self, forKey: .isImmutableDemo) ?? false
        updatedByPlatform = try c.decodeIfPresent(String.self, forKey: .updatedByPlatform) ?? "ios"
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        reportingYear = try c.decodeIfPresent(Int.self, forKey: .reportingYear) ?? 2025
        buildingName = try c.decode(String.self, forKey: .buildingName)
        rawBuildingID = try c.decodeIfPresent(String.self, forKey: .rawBuildingID) ?? ""
        normalizedBuildingID = try c.decodeIfPresent(String.self, forKey: .normalizedBuildingID) ?? ""
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        postalCode = try c.decodeIfPresent(String.self, forKey: .postalCode) ?? "90010"
        ownership = try c.decodeIfPresent(OwnershipClassification.self, forKey: .ownership) ?? .privatelyOwned
        primaryType = try c.decodeIfPresent(PrimaryPropertyType.self, forKey: .primaryType) ?? .office
        cbcGrossSqFt = try c.decodeIfPresent(Int.self, forKey: .cbcGrossSqFt) ?? 0
        espmGrossSqFt = try c.decodeIfPresent(Int.self, forKey: .espmGrossSqFt) ?? 0
        yearBuilt = try c.decodeIfPresent(Int.self, forKey: .yearBuilt) ?? 1978
        occupancyPercent = try c.decodeIfPresent(Int.self, forKey: .occupancyPercent) ?? 90
        hasPhysicalGasMeter = try c.decodeIfPresent(Bool.self, forKey: .hasPhysicalGasMeter) ?? true
        residentialAccountCount = try c.decodeIfPresent(Int.self, forKey: .residentialAccountCount) ?? 0
        enrolledLADWPWholeBuildingWaterSync = try c.decodeIfPresent(Bool.self, forKey: .enrolledLADWPWholeBuildingWaterSync) ?? false
        solarMode = try c.decodeIfPresent(SolarMeteringMode.self, forKey: .solarMode) ?? .none
        mistakenlyLoggedGrossSolarWithNetGrid = try c.decodeIfPresent(Bool.self, forKey: .mistakenlyLoggedGrossSolarWithNetGrid) ?? false
        exemption = try c.decodeIfPresent(ExemptionScreening.self, forKey: .exemption) ?? ExemptionScreening()
        meterScans = try c.decodeIfPresent([PhysicalMeterScan].self, forKey: .meterScans) ?? []
        useDetails = try c.decodeIfPresent(PropertyUseDetails.self, forKey: .useDetails) ?? PropertyUseDetails()
        recordedVideoFilename = try c.decodeIfPresent(String.self, forKey: .recordedVideoFilename)
        pendingVideoCrossCheck = try c.decodeIfPresent(Bool.self, forKey: .pendingVideoCrossCheck) ?? false
        crossCheckAudit = try c.decodeIfPresent(CrossCheckAudit.self, forKey: .crossCheckAudit)
        privacyReceipts = try c.decodeIfPresent([PrivacyReceipt].self, forKey: .privacyReceipts) ?? []
        billEntries = try c.decodeIfPresent([UtilityBillEntry].self, forKey: .billEntries) ?? []
        queuedPDFs = try c.decodeIfPresent([QueuedPDFImport].self, forKey: .queuedPDFs) ?? []
        dqcAIRemediation = try c.decodeIfPresent(DQCAIRemediation.self, forKey: .dqcAIRemediation)
        checklist = try c.decodeIfPresent(LADBSChecklistState.self, forKey: .checklist) ?? LADBSChecklistState()
        blockerCount = try c.decodeIfPresent(Int.self, forKey: .blockerCount) ?? 0
        warningCount = try c.decodeIfPresent(Int.self, forKey: .warningCount) ?? 0
        equipmentInventory = try c.decodeIfPresent([EquipmentItem].self, forKey: .equipmentInventory) ?? []
        waterFixtures = try c.decodeIfPresent([WaterFixtureGroup].self, forKey: .waterFixtures) ?? []
        rcxFindings = try c.decodeIfPresent([RCxFinding].self, forKey: .rcxFindings) ?? []
        spatialZones = try c.decodeIfPresent([SpatialZoneRecord].self, forKey: .spatialZones) ?? []
        voiceTimelineNotes = try c.decodeIfPresent([VoiceWalkNote].self, forKey: .voiceTimelineNotes) ?? []
        ashraeMeasures = try c.decodeIfPresent([ASHRAEConservationMeasure].self, forKey: .ashraeMeasures) ?? []
        lpCertification = try c.decodeIfPresent(LPCertificationState.self, forKey: .lpCertification) ?? LPCertificationState()
        solarAssessment = try c.decodeIfPresent(SolarRooftopAssessment.self, forKey: .solarAssessment)
    }
}
