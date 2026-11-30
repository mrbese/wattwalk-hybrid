/**
 * Shared TypeScript schema for LA EBEWE Phase I/II buildings, hybrid AI inference telemetry,
 * append-only 0B PII privacy receipts, spatial zones, ASHRAE 211 ECMs, and rooftop solar data.
 */

export type EBEWERoutingMode =
  | 'ONLY_ON_DEVICE'
  | 'PREFER_ON_DEVICE'
  | 'PREFER_IN_CLOUD'
  | 'ONLY_IN_CLOUD';

export type ExecutionEngine =
  | 'apple_fm'
  | 'local_vision_rules'
  | 'cloud_gemini'
  | 'server_template'
  | 'queued_offline';

export interface InferenceTelemetry {
  taskName: string;
  routingMode: EBEWERoutingMode;
  engine: ExecutionEngine;
  modelName: string;
  latencyMs: number;
  costLabel: string;
  fallbackReason?: string | null;
  upgradedFromLocal: boolean;
}

export interface PhysicalMeterScan {
  id: string;
  createdAt: string;
  provider: 'LADWP_ELECTRIC' | 'LADWP_WATER' | 'SOCALGAS' | 'SOLAR_PV';
  meterSerialNumber: string;
  locationNote: string;
  photoFilename?: string | null;
  ocrText?: string | null;
  confidencePercent: number;
  status: 'done' | 'queued_for_cloud' | 'upgrading';
  telemetry: InferenceTelemetry;
}

export interface PropertyUseDetails {
  weeklyOperatingHours: number;
  numberOfComputers: number;
  workersOnMainShift: number;
  percentCooled: number;
  percentHeated: number;
  lowRiseUnits: number;
  midRiseUnits: number;
  highRiseUnits: number;
  bedrooms: number;
  laundryHookupsCommon: number;
  irrigatedAreaSqFt: number;
  commercialRefrigerationUnits: number;
  walkInCoolerCount: number;
  hasCookingFacilities: boolean;
  coldStoragePercent: number;
  hotelRoomCount: number;
  openParkingSqFt: number;
  partiallyEnclosedParkingSqFt: number;
  completelyEnclosedParkingSqFt: number;
  hasSupplementalParkingHeat: boolean;
  vacantGrossSqFt: number;
  walkthroughNote: string;
  confirmedByUser: boolean;
}

export interface ReconciliationFinding {
  id: string;
  category: 'verified' | 'upgraded' | 'go_back_and_verify';
  title: string;
  detail: string;
  videoTimestamp?: string | null;
  recommendedFieldKey?: string | null;
  recommendedValue?: string | null;
  applied: boolean;
}

export interface CrossCheckAudit {
  ranAt: string;
  snapshotsReviewedCount: number;
  videoReviewed: boolean;
  tenantDocsKeptOnDeviceCount: number;
  overallSummary: string;
  findings: ReconciliationFinding[];
  telemetry: InferenceTelemetry;
}

export interface PrivacyReceipt {
  id: string;
  buildingId: string;
  workspaceCode: string;
  createdAt: string;
  documentLabel: string;
  redactedSummary: string;
  hasUtilityDisclosureLeaseClause: boolean;
  cisrEPABenchmarkingChecked: boolean;
  scrubbedNamesCount: number;
  scrubbedPhonesCount: number;
  scrubbedEmailsCount: number;
  scrubbedAccountDigitsCount: number;
  bytesSentToCloud: number;
  platform: string;
  telemetry: InferenceTelemetry;
}

export interface UtilityBillEntry {
  id: string;
  serviceAccountNumber: string;
  meterNumber: string;
  provider: 'LADWP_ELECTRIC' | 'LADWP_WATER' | 'SOCALGAS' | 'SOLAR_PV';
  startDate: string;
  endDate: string;
  daysInPeriod: number;
  usage: number;
  unit: string;
  multiplier: number;
  costUSD: number;
  isEstimated: boolean;
  isExcludedSewerOrFire: boolean;
  sourcePDFName: string;
}

export interface DQCAIRemediation {
  generatedAt: string;
  usedServerTemplate: boolean;
  templateID: string;
  text: string;
  telemetry: InferenceTelemetry;
}

export interface LADBSChecklistState {
  sharedCorporatePortalEmail: string;
  ladbsRegistrationFeePaid: boolean;
  ladbsRegistrationReceiptNumber: string;
  ladbsPropertyAdminID: string;
  espmStandardBuildingIDConfigured: boolean;
  espmWholeBuildingMetersAssociated: boolean;
  espmDataQualityCheckerPassed: boolean;
  ladbsDataRequestTransmitted: boolean;
  espmSubmissionDateString: string;
  ladbsComplianceVerifiedPostIngestion: boolean;
}

export interface SpatialZoneRecord {
  id: string;
  zoneName: string;
  spaceUseLabel: string;
  areaSqFt: number;
  conditioning: 'heated_and_cooled' | 'heated_only' | 'cooled_only' | 'unconditioned' | 'enclosed_parking';
  windowToWallRatioPercent: number;
  measurementSource:
    | 'lidar_roomplan'
    | 'arkit_mesh'
    | 'mapkit_footprint'
    | 'gemini_classified'
    | 'auditor_entered'
    | 'parcel_cbc';
  hvacVisualEvidence: string;
}

export interface EquipmentItem {
  id: string;
  tagName: string;
  category: string;
  manufacturer: string;
  modelNumber: string;
  serialNumber?: string;
  capacityLabel: string;
  roomOrZone: string;
  voltagePhase?: string;
  hasVFD: boolean;
  qualityFlag?: string | null;
  captureStatus?: 'done' | 'queued_for_cloud' | 'upgrading';
  confirmed: boolean;
  telemetry?: InferenceTelemetry;
}

export interface SolarRooftopAssessment {
  assessedAt: string;
  roofGroundAreaSqFt: number;
  estimatedStories: number;
  cbcImpliedFootprintSqFt: number;
  usableSolarAreaSqFt: number;
  maxPanelCount: number;
  systemCapacityKWdc: number;
  annualEnergyAcKWh: number;
  annualCarbonOffsetMTCO2e: number;
  siteContextSummary: string;
  mapsCitationsCount: number;
  mapsPlaceTitles?: string[];
  mapsPlaceURLs?: string[];
  sourceLabel: string;
  telemetry: InferenceTelemetry;
}

export interface WaterFixtureGroup {
  id: string;
  kind: string;
  quantity: number;
  flowRateValue: number;
  flowRateUnit: string;
  roomOrZone: string;
}

export interface RCxFinding {
  id: string;
  title: string;
  roomOrZone: string;
  observation: string;
  walkTimestamp: string;
}

export interface ASHRAEConservationMeasure {
  id: string;
  code: string;
  track: 'rcx_no_low_cost' | 'capital_energy_retrofit' | 'water_retrofit';
  title: string;
  annualCostSavingsUSD: number;
  estimatedCapexUSD: number;
  simplePaybackYears: number;
  annualMTCO2eReduction: number;
}

export interface EBEWEBuilding {
  id: string;
  ownerUid: string;
  workspaceCode: string;
  isImmutableDemo: boolean;
  updatedByPlatform: string;
  createdAt: string;
  updatedAt: string;
  reportingYear: number;
  buildingName: string;
  rawBuildingID: string;
  normalizedBuildingID: string;
  address: string;
  postalCode: string;
  ownership: 'privately_owned' | 'local_state_agency' | 'city_of_la';
  primaryType: string;
  cbcGrossSqFt: number;
  espmGrossSqFt: number;
  yearBuilt: number;
  occupancyPercent: number;
  hasPhysicalGasMeter: boolean;
  residentialAccountCount: number;
  enrolledLADWPWholeBuildingWaterSync: boolean;
  solarMode: string;
  mistakenlyLoggedGrossSolarWithNetGrid: boolean;
  exemption: {
    selectedPathway: string;
    claimsLowOccupancyOnly: boolean;
    supportingNotes: string;
  };
  meterScans: PhysicalMeterScan[];
  useDetails: PropertyUseDetails;
  recordedVideoFilename?: string | null;
  crossCheckAudit?: CrossCheckAudit | null;
  privacyReceipts?: PrivacyReceipt[];
  billEntries: UtilityBillEntry[];
  dqcAIRemediation?: DQCAIRemediation | null;
  checklist: LADBSChecklistState;
  blockerCount: number;
  warningCount: number;
  pendingVideoCrossCheck?: boolean;
  spatialZones?: SpatialZoneRecord[];
  equipmentInventory?: EquipmentItem[];
  waterFixtures?: WaterFixtureGroup[];
  rcxFindings?: RCxFinding[];
  ashraeMeasures?: ASHRAEConservationMeasure[];
  solarAssessment?: SolarRooftopAssessment | null;
}
