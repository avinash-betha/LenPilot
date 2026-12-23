import Foundation
import SwiftData
import Photos
import PhotographyCore

@Model final class CaptureRecord {
    @Attribute(.unique) var id: UUID
    var created: Date
    var fileExtension: String
    var hasRAW: Bool
    var scoreData: Data?
    var adjustmentData: Data?
    var saved: Bool
    var originalExported: Bool
    var sessionID: UUID?
    var merged: Bool
    var sourceKey: String?
    var depthData: Data?
    init(id: UUID, fileExtension: String, hasRAW: Bool, score: PhotoQualityScore?, adjustment: PhotoAdjustment,
         sessionID: UUID? = nil, merged: Bool = false) {
        self.id = id; self.created = Date(); self.fileExtension = fileExtension; self.hasRAW = hasRAW
        self.scoreData = try? JSONEncoder().encode(score); self.adjustmentData = try? JSONEncoder().encode(adjustment)
        self.saved = false; self.originalExported = false; self.sessionID = sessionID; self.merged = merged
        self.sourceKey = nil; self.depthData = nil
    }
    var score: PhotoQualityScore? { scoreData.flatMap { try? JSONDecoder().decode(PhotoQualityScore.self, from: $0) } }
    var adjustment: PhotoAdjustment {
        get { adjustmentData.flatMap { try? decodePreservingDefaults(PhotoAdjustment.self,data:$0,defaults:PhotoAdjustment()) }?.validated() ?? PhotoAdjustment() }
        set { adjustmentData = try? JSONEncoder().encode(newValue.validated()) }
    }
}

@Model final class PreferenceRecord {
    @Attribute(.unique) var key: String
    var data: Data
    init(key: String = "photography", data: Data) { self.key = key; self.data = data }
}
@Model final class ShootRecord {
    var ended: Bool = false
    @Attribute(.unique) var id: UUID
    var created: Date
    var theme: String
    var stepsData: Data
    init(id: UUID, theme: String, stepsData: Data) { self.id = id; created = Date(); self.theme = theme; self.stepsData = stepsData }
}

struct StagedCapture: Sendable {
    var id: UUID
    var original: URL
    var fileExtension: String
    var raw: Bool
    var brackets: [URL]
}
enum CapturePaths {
    static let root: URL = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("Captures", isDirectory: true)
    }()
    static func directory(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    static func original(_ record: CaptureRecord) -> URL { directory(record.id).appendingPathComponent("original." + record.fileExtension) }
    static func thumbnail(_ id: UUID) -> URL { directory(id).appendingPathComponent("thumbnail.jpg") }
    static func derivative(_ id: UUID) -> URL { directory(id).appendingPathComponent("enhanced.jpg") }
    static func preview(_ id: UUID) -> URL { directory(id).appendingPathComponent("preview.jpg") }
    static func merged(_ id: UUID) -> URL { directory(id).appendingPathComponent("merged.jpg") }
}

actor CaptureFileStore {
    func preflight() throws {
        try FileManager.default.createDirectory(at: CapturePaths.root, withIntermediateDirectories: true)
        let values = try CapturePaths.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let available = values.volumeAvailableCapacityForImportantUsage, available < 300_000_000 { throw CameraError.storage }
    }
    func orphans(known: Set<UUID>) throws -> [StagedCapture] {
        guard FileManager.default.fileExists(atPath: CapturePaths.root.path) else { return [] }
        let directories = try FileManager.default.contentsOfDirectory(at: CapturePaths.root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
        return directories.compactMap { directory in
            guard let id = UUID(uuidString: directory.lastPathComponent), !known.contains(id) else { return nil }
            for ext in ["heic", "jpg", "jpeg", "png"] {
                let original = directory.appendingPathComponent("original." + ext)
                if FileManager.default.fileExists(atPath: original.path) {
                    return StagedCapture(id: id, original: original, fileExtension: ext,
                        raw: FileManager.default.fileExists(atPath: directory.appendingPathComponent("original.dng").path), brackets: [])
                }
            }
            return nil
        }
    }
    func stage(_ payload: PhotoPayload) throws -> StagedCapture {
        try FileManager.default.createDirectory(at: CapturePaths.root, withIntermediateDirectories: true)
        let values = try CapturePaths.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        let required = Int64(payload.processed.count + (payload.raw?.count ?? 0) + payload.brackets.reduce(0) { $0 + $1.count }) * 3
        if let available = values.volumeAvailableCapacityForImportantUsage, available < max(150_000_000, required) { throw CameraError.storage }
        let id = UUID(), directory = CapturePaths.directory(id)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var resource = URLResourceValues(); resource.isExcludedFromBackup = true
        var excluded = directory; try excluded.setResourceValues(resource)
        do {
            let original = directory.appendingPathComponent("original." + payload.processedExtension)
            try payload.processed.write(to: original, options: [.atomic, .completeFileProtectionUnlessOpen])
            if let raw = payload.raw { try raw.write(to: directory.appendingPathComponent("original.dng"), options: [.atomic, .completeFileProtectionUnlessOpen]) }
            var brackets: [URL] = []
            for (index, data) in payload.brackets.enumerated() {
                let url = directory.appendingPathComponent("bracket-\(index)." + payload.processedExtension)
                try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen]); brackets.append(url)
            }
            return StagedCapture(id: id, original: original, fileExtension: payload.processedExtension, raw: payload.raw != nil, brackets: brackets)
        } catch {
            let original = directory.appendingPathComponent("original." + payload.processedExtension)
            if !FileManager.default.fileExists(atPath:original.path) { try? FileManager.default.removeItem(at:directory) }
            throw error
        }
    }
    func remove(_ id: UUID) throws {
        let directory = CapturePaths.directory(id).standardizedFileURL
        guard directory.deletingLastPathComponent() == CapturePaths.root.standardizedFileURL else { throw CameraError.storage }
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }
    func importLocked(url: URL) throws -> StagedCapture {
        let data = try Data(contentsOf: url)
        return try stage(PhotoPayload(processed: data, processedExtension: url.pathExtension.lowercased() == "heic" ? "heic" : "jpg", metadata: [:]))
    }
}

enum PhotoLibraryExporter {
    static func save(urls: [URL], rawPair: URL? = nil) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw CameraError.capture("Photos access is off. Enable Add Photos in Settings, then try saving again.") }
        try await PHPhotoLibrary.shared().performChanges {
            for (index, url) in urls.enumerated() {
                let creation = PHAssetCreationRequest.forAsset()
                creation.addResource(with: .photo, fileURL: url, options: nil)
                if index == 0, let rawPair { creation.addResource(with: .alternatePhoto, fileURL: rawPair, options: nil) }
            }
        }
    }
}
