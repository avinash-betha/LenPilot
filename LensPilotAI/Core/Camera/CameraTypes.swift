import AVFoundation
import Foundation
import PhotographyCore

enum CameraError: LocalizedError {
    case permission, unavailable, configuration, busy, capture(String), format, storage, inactive
    var errorDescription: String? {
        switch self {
        case .permission: return "Camera access is off. Enable it in Settings to use LensPilot."
        case .unavailable: return "No camera is available. Try again after closing other camera apps."
        case .configuration: return "The camera could not be configured. Try restarting the session."
        case .busy: return "A photograph is already being captured."
        case .capture(let message): return message
        case .format: return "This capture format is unavailable on the selected lens."
        case .storage: return "Not enough storage for a full-resolution photograph."
        case .inactive: return "Return to the camera before taking a photograph."
        }
    }
}

struct CameraLens: Identifiable, Sendable {
    var id: String
    var name: String
    var front: Bool
    var fieldOfView: Float
}
struct CameraCapabilities: Sendable {
    var lenses: [CameraLens] = []
    var activeID = ""
    var front = false
    var formats: [CaptureFormat] = [.jpeg]
    var dimensions: [String] = []
    var maxZoom: Double = 1
    var minISO: Double = 0; var maxISO: Double = 0
    var minShutter: Double = 0; var maxShutter: Double = 0
    var flash = false; var torch = false; var depth = false; var bracketing = false
    var manualExposure = false; var manualWhiteBalance = false
    var iso: Double = 0; var shutter: Double = 0
}
struct CaptureRequest: Sendable {
    var format: CaptureFormat = .heif
    var flash = false
    var depth = true
    var maximumResolution = false
    var lowLight = false
    var moving = false
    var bracket = false
}
struct PhotoPayload: @unchecked Sendable {
    var warning: String? = nil
    var processed: Data
    var processedExtension: String
    var raw: Data?
    var depth: AVDepthData?
    var metadata: [String: Any]
    var brackets: [Data] = []
}

protocol CameraServicing: AnyObject {
    var session: AVCaptureSession { get }
    func start() async throws
    func stop() async
    func capture(_ request: CaptureRequest) async throws -> PhotoPayload
}
