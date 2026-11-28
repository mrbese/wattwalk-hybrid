import Foundation

/// Structured equipment fields extracted by either Apple's on-device model or Gemini in the cloud.
struct EquipmentFields: Codable, Equatable, Sendable {
    var type: String
    var make: String
    var model: String
    var size: String
    var condition: String
    var auditNote: String

    static let empty = EquipmentFields(
        type: "Unknown",
        make: "Unknown",
        model: "Unknown",
        size: "Unknown",
        condition: "Unknown",
        auditNote: ""
    )
}

enum CaptureState: String, Codable, Equatable, Sendable {
    /// Captured offline with an on-device first pass; waiting for network to upgrade in the cloud.
    case queued
    /// Currently upgrading through Gemini in the cloud.
    case upgrading
    /// Finalized (either answered on device by policy, or answered/upgraded in the cloud).
    case done
}

struct InferenceRecord: Codable, Equatable, Sendable {
    var source: HybridAI.Source
    var fallbackReason: String?
    var upgradedFromOnDevice: Bool
    var policy: String
    var updatedAt: Date
}

struct EquipmentItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var createdAt: Date
    var auditorNote: String
    var photoFilename: String?
    var ocrText: String?
    var fields: EquipmentFields
    var state: CaptureState
    var inference: InferenceRecord
    var lastError: String?

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        auditorNote: String,
        photoFilename: String? = nil,
        ocrText: String? = nil,
        fields: EquipmentFields = .empty,
        state: CaptureState = .done,
        inference: InferenceRecord,
        lastError: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.auditorNote = auditorNote
        self.photoFilename = photoFilename
        self.ocrText = ocrText
        self.fields = fields
        self.state = state
        self.inference = inference
        self.lastError = lastError
    }
}

struct WalkSummary: Codable, Equatable, Sendable {
    var text: String
    var inference: InferenceRecord
}

struct BuildingWalk: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var buildingName: String
    var address: String
    /// Private site and tenant details. Processed on device only by policy.
    var privateSiteNotes: String
    var createdAt: Date
    var items: [EquipmentItem]
    var summary: WalkSummary?

    init(
        id: UUID = UUID(),
        buildingName: String,
        address: String = "",
        privateSiteNotes: String = "",
        createdAt: Date = Date(),
        items: [EquipmentItem] = [],
        summary: WalkSummary? = nil
    ) {
        self.id = id
        self.buildingName = buildingName
        self.address = address
        self.privateSiteNotes = privateSiteNotes
        self.createdAt = createdAt
        self.items = items
        self.summary = summary
    }
}
