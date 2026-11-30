import FirebaseAILogic
import Foundation

/// Pure, unit-testable tool declarations and execution router for Gemini Live Ladder Mode.
enum LiveLadderToolRouter {
    static var declarations: [FunctionDeclaration] {
        [
            FunctionDeclaration(
                name: "log_equipment",
                description: "Log a commercial HVAC, pump, DHW, lighting, BMS, or electrical equipment item observed during the walkthrough.",
                parameters: [
                    "tag_name": .string(description: "Short equipment tag like RTU-3, CH-2, B-1, or P-1."),
                    "category": .enumeration(
                        values: EquipmentCategory.allCases.map(\.rawValue),
                        description: "ASHRAE equipment category."
                    ),
                    "manufacturer": .string(description: "Manufacturer name, or Verify on nameplate if unseen."),
                    "model_number": .string(description: "Exact model number if spoken or clearly read; omit if unseen."),
                    "capacity_label": .string(description: "Capacity such as 20 Tons Packaged or 150 Tons Chiller."),
                    "room_or_zone": .string(description: "Mechanical room, roof zone, or floor."),
                    "has_vfd": .boolean(description: "Whether a Variable Frequency Drive (VFD) is installed."),
                    "voltage_phase": .string(description: "Voltage/phase such as 460V 3-Phase or Verify voltage."),
                ],
                optionalParameters: ["model_number", "room_or_zone", "has_vfd", "voltage_phase"]
            ),
            FunctionDeclaration(
                name: "log_water_fixture",
                description: "Log restroom, breakroom, cooling tower, or irrigation water fixtures counted during the walkthrough.",
                parameters: [
                    "kind": .enumeration(
                        values: WaterFixtureKind.allCases.map(\.rawValue),
                        description: "Water fixture type."
                    ),
                    "quantity": .integer(description: "Number of fixtures in this group."),
                    "flow_rate_value": .double(description: "Rated flow in gpf or gpm."),
                    "flow_rate_unit": .string(description: "Unit such as gpf or gpm."),
                    "room_or_zone": .string(description: "Restroom or zone name."),
                    "leak_observed": .boolean(description: "True if an active leak or running flushometer is observed."),
                ],
                optionalParameters: ["flow_rate_unit", "room_or_zone", "leak_observed"]
            ),
            FunctionDeclaration(
                name: "flag_rcx_issue",
                description: "Flag an ASHRAE Guideline 0.2 retro-commissioning defect such as a stuck economizer damper, worn belt, or 24/7 override.",
                parameters: [
                    "title": .string(description: "Short defect title."),
                    "observation": .string(description: "Detailed field observation."),
                    "room_or_zone": .string(description: "Location of the defect."),
                    "linked_equipment_tag": .string(description: "Optional related equipment tag like RTU-3."),
                ],
                optionalParameters: ["room_or_zone", "linked_equipment_tag"]
            ),
            FunctionDeclaration(
                name: "get_remaining_site_checks",
                description: "Check which of the 12 Before-You-Leave LA EBEWE A/RCx site checks are still missing.",
                parameters: [
                    "track_filter": .string(description: "Optional track filter like ENERGY, WATER, RCx, or SPATIAL."),
                ],
                optionalParameters: ["track_filter"]
            ),
        ]
    }

    @MainActor
    static func execute(
        call: FunctionCallPart,
        building: inout EBEWEBuilding,
        defaultRoom: String,
        walkTimestamp: String,
        modelName: String
    ) -> (response: FunctionResponsePart, toastLabel: String, didMutate: Bool) {
        let telemetry = InferenceTelemetry(
            taskName: "Live Ladder Tool Call",
            routingMode: .onlyInCloud,
            engine: .cloudGemini,
            modelName: modelName,
            latencyMs: 1,
            costLabel: "Live API",
            fallbackReason: "Bidirectional Gemini Live tool call",
            upgradedFromLocal: false
        )

        switch call.name {
        case "log_equipment":
            let tag = nonEmptyString(call.args["tag_name"]) ?? "EQ-\(building.equipmentInventory.count + 1)"
            let catRaw = nonEmptyString(call.args["category"])?.lowercased() ?? "rooftop_unit"
            let category = EquipmentCategory(rawValue: catRaw) ?? .rooftopUnit
            let manufacturer = nonEmptyString(call.args["manufacturer"]) ?? "Verify on nameplate"
            let modelNumber = nonEmptyString(call.args["model_number"]) ?? "Pending nameplate photo"
            let capacity = nonEmptyString(call.args["capacity_label"]) ?? "Verify capacity"
            let room = nonEmptyString(call.args["room_or_zone"]) ?? defaultRoom
            let hasVFD = boolValue(call.args["has_vfd"]) ?? false
            let voltage = nonEmptyString(call.args["voltage_phase"]) ?? "Verify voltage"

            if let existingIdx = building.equipmentInventory.firstIndex(where: {
                $0.tagName.caseInsensitiveCompare(tag) == .orderedSame
                    && $0.roomOrZone.caseInsensitiveCompare(room) == .orderedSame
            }) {
                let upgradedVFD = hasVFD && !building.equipmentInventory[existingIdx].hasVFD
                if upgradedVFD {
                    building.equipmentInventory[existingIdx].hasVFD = true
                }
                let resp = FunctionResponsePart(
                    name: call.name,
                    response: [
                        "status": .string(upgradedVFD ? "updated_vfd" : "already_logged"),
                        "tag_name": .string(building.equipmentInventory[existingIdx].tagName),
                        "room_or_zone": .string(room),
                        "has_vfd": .bool(building.equipmentInventory[existingIdx].hasVFD),
                    ],
                    functionId: call.functionId
                )
                return (resp, upgradedVFD ? "Updated \(tag) VFD" : "Verified \(tag) in \(room)", upgradedVFD)
            }

            let item = EquipmentItem(
                category: category,
                tagName: tag,
                roomOrZone: room,
                manufacturer: manufacturer,
                modelNumber: modelNumber,
                serialNumber: "Pending nameplate photo",
                capacityLabel: capacity,
                fuelType: (category == .boiler || category == .waterHeater) ? "Natural Gas" : "Electric",
                voltagePhase: voltage,
                ratedKW: estimatedKW(for: category, capacity: capacity),
                quantity: 1,
                hasVFD: hasVFD,
                qualityFlag: nil,
                qualitySuggestedValues: [],
                walkTimestamp: walkTimestamp,
                confirmed: true,
                platePhotoFilename: nil,
                captureStatus: .done,
                telemetry: telemetry
            )
            building.equipmentInventory.append(item)

            let resp = FunctionResponsePart(
                name: call.name,
                response: [
                    "status": .string("logged"),
                    "tag_name": .string(tag),
                    "category": .string(category.displayName),
                    "room_or_zone": .string(room),
                    "total_equipment_count": .number(Double(building.equipmentInventory.count)),
                ],
                functionId: call.functionId
            )
            return (resp, "+ \(tag) · \(manufacturer)", true)

        case "log_water_fixture":
            let kindRaw = nonEmptyString(call.args["kind"])?.lowercased() ?? "toilet"
            let kind = WaterFixtureKind(rawValue: kindRaw) ?? .toilet
            let quantity = max(1, intValue(call.args["quantity"]) ?? 1)
            let flow = max(0.1, doubleValue(call.args["flow_rate_value"]) ?? (kind == .urinal ? 1.0 : 1.6))
            let unit = nonEmptyString(call.args["flow_rate_unit"]) ?? kind.defaultUnit
            let room = nonEmptyString(call.args["room_or_zone"]) ?? defaultRoom
            let leakObserved = boolValue(call.args["leak_observed"]) ?? false

            if building.waterFixtures.contains(where: {
                $0.kind == kind && $0.roomOrZone.caseInsensitiveCompare(room) == .orderedSame
            }) {
                let resp = FunctionResponsePart(
                    name: call.name,
                    response: [
                        "status": .string("already_logged"),
                        "kind": .string(kind.displayName),
                        "room_or_zone": .string(room),
                    ],
                    functionId: call.functionId
                )
                return (resp, "Verified \(quantity)x \(kind.displayName)", false)
            }

            let fixture = WaterFixtureGroup(
                kind: kind,
                roomOrZone: room,
                quantity: quantity,
                flowRateValue: flow,
                flowRateUnit: unit,
                leakObserved: leakObserved,
                walkTimestamp: walkTimestamp,
                sourceNote: "Gemini Live Ladder Mode at \(walkTimestamp)"
            )
            building.waterFixtures.append(fixture)

            let resp = FunctionResponsePart(
                name: call.name,
                response: [
                    "status": .string("logged"),
                    "kind": .string(kind.displayName),
                    "quantity": .number(Double(quantity)),
                    "room_or_zone": .string(room),
                ],
                functionId: call.functionId
            )
            return (resp, "+ \(quantity)x \(kind.displayName)", true)

        case "flag_rcx_issue":
            let title = nonEmptyString(call.args["title"]) ?? "Retro-Commissioning Defect"
            let observation = nonEmptyString(call.args["observation"]) ?? title
            let room = nonEmptyString(call.args["room_or_zone"]) ?? defaultRoom
            let linkedTag = nonEmptyString(call.args["linked_equipment_tag"])

            if building.rcxFindings.contains(where: { $0.title.caseInsensitiveCompare(title) == .orderedSame }) {
                let resp = FunctionResponsePart(
                    name: call.name,
                    response: [
                        "status": .string("already_flagged"),
                        "title": .string(title),
                    ],
                    functionId: call.functionId
                )
                return (resp, "Verified RCx · \(title)", false)
            }

            let finding = RCxFinding(
                roomOrZone: room,
                title: title,
                observation: observation,
                categoryTag: "ASHRAE 0.2 RCx (Live)",
                walkTimestamp: walkTimestamp,
                linkedEquipmentTag: linkedTag
            )
            building.rcxFindings.append(finding)

            let resp = FunctionResponsePart(
                name: call.name,
                response: [
                    "status": .string("flagged"),
                    "title": .string(title),
                    "room_or_zone": .string(room),
                    "total_rcx_count": .number(Double(building.rcxFindings.count)),
                ],
                functionId: call.functionId
            )
            return (resp, "+ RCx · \(title)", true)

        case "get_remaining_site_checks":
            let filter = nonEmptyString(call.args["track_filter"])?.uppercased()
            let allChecks = BeforeYouLeaveEvaluator.evaluate(building: building)
            let coveredCount = allChecks.filter(\.isCovered).count
            let missing = allChecks
                .filter { !$0.isCovered }
                .filter { filter == nil || $0.track.uppercased() == filter }
                .map { "[\($0.track)] \($0.title)" }

            let resp = FunctionResponsePart(
                name: call.name,
                response: [
                    "covered_count": .number(Double(coveredCount)),
                    "total_count": .number(Double(allChecks.count)),
                    "missing_items": .array(missing.map { .string($0) }),
                ],
                functionId: call.functionId
            )
            let label = missing.isEmpty ? "All 12 site checks covered" : "\(missing.count) site checks remaining"
            return (resp, label, false)

        default:
            let resp = FunctionResponsePart(
                name: call.name,
                response: ["status": .string("unsupported_tool")],
                functionId: call.functionId
            )
            return (resp, "Unknown tool \(call.name)", false)
        }
    }

    // MARK: - JSONValue Extractors

    private static func nonEmptyString(_ val: JSONValue?) -> String? {
        guard case let .string(str) = val else { return nil }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func boolValue(_ val: JSONValue?) -> Bool? {
        if case let .bool(b) = val { return b }
        if case let .string(s) = val {
            let lower = s.lowercased()
            if lower == "true" || lower == "yes" { return true }
            if lower == "false" || lower == "no" { return false }
        }
        return nil
    }

    private static func intValue(_ val: JSONValue?) -> Int? {
        if case let .number(n) = val { return Int(n.rounded()) }
        if case let .string(s) = val { return Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func doubleValue(_ val: JSONValue?) -> Double? {
        if case let .number(n) = val { return n }
        if case let .string(s) = val { return Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func estimatedKW(for category: EquipmentCategory, capacity: String) -> Double {
        let lower = capacity.lowercased()
        let firstNum: Double? = {
            let pattern = #"(\d+(?:\.\d+)?)"#
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
                  let range = Range(match.range(at: 1), in: lower)
            else { return nil }
            return Double(lower[range])
        }()
        if let n = firstNum {
            if lower.contains("ton") {
                return n * (category == .chiller ? 0.68 : 1.15)
            }
            if lower.contains("hp") {
                return n * 0.82
            }
            if lower.contains("kw") {
                return n
            }
        }
        switch category {
        case .chiller: return 95.0
        case .rooftopUnit: return 18.0
        case .fanPumpMotor: return 15.0
        case .boiler, .waterHeater: return 2.0
        default: return 8.0
        }
    }
}
