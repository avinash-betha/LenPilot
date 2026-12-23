import Foundation

public struct Vector3: Codable, Sendable, Equatable {
    public var x: Double; public var y: Double; public var z: Double
    public init(x: Double, y: Double, z: Double) { self.x = x; self.y = y; self.z = z }
    public var length: Double { sqrt(x*x+y*y+z*z) }
    public var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
    public func dot(_ v: Vector3) -> Double { x*v.x+y*v.y+z*v.z }
    public static func - (a: Self, b: Self) -> Self { Self(x: a.x-b.x,y: a.y-b.y,z: a.z-b.z) }
}
public struct SpatialPose: Codable, Sendable {
    public var position: Vector3; public var right: Vector3; public var up: Vector3; public var backward: Vector3
    public var reliable: Bool
    public init(position: Vector3, right: Vector3, up: Vector3, backward: Vector3, reliable: Bool) {
        self.position = position; self.right = right; self.up = up; self.backward = backward; self.reliable = reliable
    }
    public func guidance(toward target: SpatialPose) -> String? {
        guard reliable, target.reliable, [position,right,up,backward,target.position,target.backward].allSatisfy(\.isFinite) else { return nil }
        let delta = target.position - position
        if delta.length > 0.12 {
            let x = delta.dot(right), y = delta.dot(up), z = delta.dot(backward)
            if abs(y) > max(abs(x),abs(z)) { return y > 0 ? "Raise the camera toward the saved position" : "Lower the camera toward the saved position" }
            if abs(x) > abs(z) { return x > 0 ? "Move right toward the saved position" : "Move left toward the saved position" }
            return z > 0 ? "Step backward toward the saved position" : "Step closer toward the saved position"
        }
        if backward.dot(target.backward) < cos(0.08) { return "Rotate to match the saved framing overlay" }
        return "Position and orientation match the observed viewpoint"
    }
}

public enum RadiometricBlend {
    /// Linear-light exposure-normalized weighting; confidence/registration are checked separately by the caller.
    public static func combine(samples: [Double], exposureEV: [Double]) -> Double? {
        guard samples.count == exposureEV.count, !samples.isEmpty, samples.allSatisfy(\.isFinite), exposureEV.allSatisfy(\.isFinite) else { return nil }
        var weighted = 0.0, weights = 0.0
        for (sample,ev) in zip(samples,exposureEV) {
            let s = unit(sample), w = max(0,1 - abs(2*s-1))
            let linear = s <= 0.04045 ? s/12.92 : pow((s+0.055)/1.055,2.4)
            weighted += linear / pow(2,bounded(ev,-8...8)) * w; weights += w
        }
        guard weights > 0.0001 else { return nil }
        return weighted / weights
    }
}
