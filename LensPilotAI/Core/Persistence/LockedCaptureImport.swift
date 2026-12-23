import Foundation
import LockedCameraCapture
import PhotographyCore

extension CameraViewModel {
    func importLockedDirectory(_ directory: URL) async {
        do {
            let entries = try await files.lockedEntries(directory)
            for entry in entries {
                // Filename tokens are random capture UUIDs, not identities; this makes handoff idempotent.
                if records.contains(where: { $0.sourceKey == entry.lastPathComponent }) { continue }
                let staged = try await files.importLocked(url: entry)
                let score = try? await processing.score(url: staged.original, mode: .generic, style: settings.values.composition)
                let record = CaptureRecord(id: staged.id, fileExtension: staged.fileExtension, hasRAW: false, score: score, adjustment: PhotoAdjustment())
                record.sourceKey = entry.lastPathComponent
                context.insert(record); try context.save(); loadRecords()
                try? await processing.thumbnail(original: staged.original, output: CapturePaths.thumbnail(record.id))
            }
            try await LockedCameraCaptureManager.shared.invalidateSessionContent(at: directory)
            loadRecords()
        } catch { issue = "Locked-camera photographs are awaiting import. Free storage and reopen LensPilot to retry." }
    }
}

extension CaptureFileStore {
    func lockedEntries(_ directory: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
            .filter { ["jpg", "jpeg", "heic"].contains($0.pathExtension.lowercased()) && ((try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
