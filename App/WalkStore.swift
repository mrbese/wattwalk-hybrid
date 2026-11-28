import Foundation
import Network
import Observation
import OSLog
import UIKit

/// Stores building walks locally, tracks network availability, and upgrades queued offline
/// captures through Firebase AI Logic when connectivity returns.
@MainActor
@Observable
final class WalkStore {
    var walks: [BuildingWalk] = []
    private(set) var systemOnline = true
    /// Lets the auditor (or demo) simulate a basement/mechanical-room dead zone in one tap.
    var simulateOffline = false {
        didSet {
            if !simulateOffline && systemOnline {
                Task { await processUpgradeQueue() }
            }
        }
    }

    var isOnline: Bool {
        systemOnline && !simulateOffline
    }

    var queuedCount: Int {
        walks.reduce(0) { partial, walk in
            partial + walk.items.filter { $0.state == .queued || $0.state == .upgrading }.count
        }
    }

    private let logger = Logger(subsystem: "co.wattwalk", category: "walk-store")
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "co.wattwalk.network-monitor")
    private var isProcessingQueue = false

    private var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var walksFileURL: URL {
        documentsDirectory.appendingPathComponent("walks.json")
    }

    private var photosDirectoryURL: URL {
        documentsDirectory.appendingPathComponent("photos", isDirectory: true)
    }

    init() {
        load()
        startNetworkMonitor()
    }

    // MARK: - Walk management

    @discardableResult
    func createWalk(buildingName: String, address: String, privateSiteNotes: String) -> BuildingWalk {
        let walk = BuildingWalk(
            buildingName: buildingName.trimmingCharacters(in: .whitespacesAndNewlines),
            address: address.trimmingCharacters(in: .whitespacesAndNewlines),
            privateSiteNotes: privateSiteNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        walks.insert(walk, at: 0)
        save()
        return walk
    }

    func deleteWalks(at offsets: IndexSet) {
        for index in offsets {
            for item in walks[index].items {
                deletePhoto(filename: item.photoFilename)
            }
        }
        walks.remove(atOffsets: offsets)
        save()
    }

    func walk(for id: UUID) -> BuildingWalk? {
        walks.first { $0.id == id }
    }

    // MARK: - Equipment capture

    func captureEquipment(
        walkID: UUID,
        note: String,
        photoData: Data?
    ) async throws {
        var photoFilename: String?
        if let photoData {
            photoFilename = savePhoto(photoData)
        }

        let result: HybridAI.StructuredEquipmentResult
        let policy: String
        if let photoData {
            policy = "Photo: cloud first, on-device OCR fallback"
            result = try await HybridAI.extractFromPhoto(
                imageData: photoData,
                note: note,
                isOnline: isOnline
            )
        } else {
            policy = "Note: on device first (private)"
            result = try await HybridAI.extractFromNote(
                note: note,
                forceOffline: !isOnline
            )
        }

        let item = EquipmentItem(
            auditorNote: note,
            photoFilename: photoFilename,
            ocrText: result.ocrText,
            fields: result.fields,
            state: result.needsCloudUpgrade ? .queued : .done,
            inference: InferenceRecord(
                source: result.source,
                fallbackReason: result.fallbackReason,
                upgradedFromOnDevice: false,
                policy: policy,
                updatedAt: Date()
            )
        )

        guard let walkIndex = walks.firstIndex(where: { $0.id == walkID }) else { return }
        walks[walkIndex].items.insert(item, at: 0)
        walks[walkIndex].summary = nil
        save()
    }

    func deleteItems(walkID: UUID, at offsets: IndexSet) {
        guard let walkIndex = walks.firstIndex(where: { $0.id == walkID }) else { return }
        for index in offsets {
            deletePhoto(filename: walks[walkIndex].items[index].photoFilename)
        }
        walks[walkIndex].items.remove(atOffsets: offsets)
        walks[walkIndex].summary = nil
        save()
    }

    // MARK: - Walk summary

    func generateSummary(for walkID: UUID) async throws {
        guard let walkIndex = walks.firstIndex(where: { $0.id == walkID }) else { return }
        let reply = try await HybridAI.summarizeWalk(walks[walkIndex], forceOffline: !isOnline)
        walks[walkIndex].summary = WalkSummary(
            text: reply.text,
            inference: InferenceRecord(
                source: reply.source,
                fallbackReason: reply.fallbackReason,
                upgradedFromOnDevice: false,
                policy: "Summary: on device first (private)",
                updatedAt: Date()
            )
        )
        save()
    }

    // MARK: - Offline upgrade queue

    func processUpgradeQueue() async {
        guard isOnline, !isProcessingQueue else { return }
        isProcessingQueue = true
        defer { isProcessingQueue = false }

        for walkIndex in walks.indices {
            for itemIndex in walks[walkIndex].items.indices {
                guard isOnline else { return }
                guard walks[walkIndex].items[itemIndex].state == .queued else { continue }
                guard let filename = walks[walkIndex].items[itemIndex].photoFilename,
                      let photoData = loadPhoto(filename: filename)
                else {
                    walks[walkIndex].items[itemIndex].state = .done
                    save()
                    continue
                }

                walks[walkIndex].items[itemIndex].state = .upgrading
                walks[walkIndex].items[itemIndex].lastError = nil
                save()

                let note = walks[walkIndex].items[itemIndex].auditorNote
                do {
                    let upgraded = try await HybridAI.upgradeQueuedPhoto(
                        imageData: photoData,
                        note: note
                    )
                    walks[walkIndex].items[itemIndex].fields = upgraded
                    walks[walkIndex].items[itemIndex].state = .done
                    walks[walkIndex].items[itemIndex].inference = InferenceRecord(
                        source: .cloud,
                        fallbackReason: nil,
                        upgradedFromOnDevice: true,
                        policy: "Photo: cloud first, on-device OCR fallback",
                        updatedAt: Date()
                    )
                    walks[walkIndex].summary = nil
                    save()
                } catch {
                    logger.info(
                        "Queue upgrade failed for item: \(error.localizedDescription, privacy: .public)"
                    )
                    walks[walkIndex].items[itemIndex].state = .queued
                    walks[walkIndex].items[itemIndex].lastError = error.localizedDescription
                    save()
                }
            }
        }
    }

    // MARK: - Photo & JSON persistence

    func loadPhoto(filename: String) -> Data? {
        let url = photosDirectoryURL.appendingPathComponent(filename)
        return try? Data(contentsOf: url)
    }

    private func savePhoto(_ data: Data) -> String? {
        do {
            try FileManager.default.createDirectory(
                at: photosDirectoryURL, withIntermediateDirectories: true
            )
            let filename = "\(UUID().uuidString).jpg"
            let url = photosDirectoryURL.appendingPathComponent(filename)
            try data.write(to: url, options: .atomic)
            return filename
        } catch {
            logger.error("Failed to save photo: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func deletePhoto(filename: String?) {
        guard let filename else { return }
        let url = photosDirectoryURL.appendingPathComponent(filename)
        try? FileManager.default.removeItem(at: url)
    }

    private func load() {
        guard let data = try? Data(contentsOf: walksFileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([BuildingWalk].self, from: data) {
            walks = decoded
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(walks) else { return }
        try? data.write(to: walksFileURL, options: .atomic)
    }

    private func startNetworkMonitor() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor [weak self] in
                guard let self else { return }
                let changed = self.systemOnline != online
                self.systemOnline = online
                if changed && self.isOnline {
                    await self.processUpgradeQueue()
                }
            }
        }
        monitor.start(queue: monitorQueue)
    }
}
