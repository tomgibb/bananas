import simd

enum Math {
    static func clamp(_ v: Float, _ lo: Float, _ hi: Float) -> Float {
        min(max(v, lo), hi)
    }

    static func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
        a + (b - a) * t
    }

    static func wrapAngle(_ a: Float) -> Float {
        var x = a
        while x > .pi { x -= 2 * .pi }
        while x < -.pi { x += 2 * .pi }
        return x
    }

    static func forwardXZ(yaw: Float) -> SIMD3<Float> {
        SIMD3(sin(yaw), 0, cos(yaw))
    }

    static func approach(_ current: Float, _ target: Float, maxDelta: Float) -> Float {
        let delta = target - current
        if abs(delta) <= maxDelta { return target }
        return current + maxDelta * (delta > 0 ? 1 : -1)
    }

    static func approach(_ current: SIMD3<Float>, _ target: SIMD3<Float>, maxDelta: Float) -> SIMD3<Float> {
        let delta = target - current
        let dist = length(delta)
        if dist <= maxDelta || dist < 0.0001 { return target }
        return current + delta * (maxDelta / dist)
    }
}
