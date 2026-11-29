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
            return "\(prefix) · \(modelName) · \(latencyMs)ms"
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
    var id: String { "\(ruleID)-\(title)" }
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
    var crossCheckAudit: CrossCheckAudit?
    var privacyReceipts: [PrivacyReceipt] = []
    var billEntries: [UtilityBillEntry] = []
    var queuedPDFs: [QueuedPDFImport] = []
    var dqcAIRemediation: DQCAIRemediation?
    var checklist: LADBSChecklistState = LADBSChecklistState()
    var blockerCount: Int = 0
    var warningCount: Int = 0
}
