import CoreMotion
import Foundation
import PhotographyCore

final class MotionService: @unchecked Sendable {
    private let manager = CMMotionManager()
    private let queue: OperationQueue = {
        let q = OperationQueue(); q.name = "ai.lenspilot.motion"; q.maxConcurrentOperationCount = 1; return q
    }()
    private let lock = NSLock()
    private var value: StabilityMetrics?
    private var updated: TimeInterval = 0
    private var scores: [Double] = []
    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1 / 30
        manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: queue) { [weak self] data, _ in
            guard let self, let data else { return }
            let rate = data.rotationRate, acceleration = data.userAcceleration
            let angular = sqrt(rate.x * rate.x + rate.y * rate.y + rate.z * rate.z)
            let shake = sqrt(acceleration.x * acceleration.x + acceleration.y * acceleration.y + acceleration.z * acceleration.z)
            self.lock.lock(); defer { self.lock.unlock() }
            self.scores.append(unit(1 - angular * 0.8 - shake * 2))
            if self.scores.count > 21 { self.scores.removeFirst() }
            self.value = StabilityMetrics(score: self.scores.reduce(0, +) / Double(self.scores.count),
                roll: data.attitude.roll, pitch: data.attitude.pitch, yaw: data.attitude.yaw, angularSpeed: angular)
            self.value?.levelRoll = HorizonEvidence.level(gravityX: data.gravity.x, gravityY: data.gravity.y)
            self.updated = ProcessInfo.processInfo.systemUptime
        }
    }
    func stop() { manager.stopDeviceMotionUpdates(); lock.lock(); value = nil; scores = []; lock.unlock() }
    func snapshot() -> StabilityMetrics? {
        lock.lock(); defer { lock.unlock() }
        return ProcessInfo.processInfo.systemUptime - updated < 0.5 ? value : nil
    }
}
