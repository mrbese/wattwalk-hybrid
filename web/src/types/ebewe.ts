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
}
