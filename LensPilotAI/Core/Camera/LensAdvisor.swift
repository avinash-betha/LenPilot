import Foundation
import PhotographyCore

enum LensAdvisor {
    static func recommend(frame: FrameAnalysis, capabilities: CameraCapabilities) -> CameraLens? {
        let available = capabilities.lenses.filter { $0.front == capabilities.front }
        guard available.count > 1, !capabilities.front else { return nil }
        let desired: CameraLens?
        if frame.measurements.lighting.mean < 0.2 {
            // Field of view alone does not reveal sensor sensitivity; no confident low-light switch.
            return nil
        } else if frame.scene.mode.expectsPeople && (frame.primary?.region.width ?? 1) < 0.35 {
            desired = available.filter { $0.fieldOfView >= 25 && $0.fieldOfView <= 60 }.min { abs($0.fieldOfView - 45) < abs($1.fieldOfView - 45) }
        } else if [.landscape, .architecture, .group].contains(frame.scene.mode) && (frame.primary?.region.width ?? 0) > 0.7 {
            desired = available.max { $0.fieldOfView < $1.fieldOfView }
        } else { return nil }
        return desired?.id == capabilities.activeID ? nil : desired
    }
}
