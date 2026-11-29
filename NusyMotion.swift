import AppKit
import QuartzCore

/// Springs with Framer Motion's own numbers (stiffness, damping, mass), run by Core Animation: the
/// window server does the drawing, and nothing runs in the app frame by frame.
struct NusySpring {
    var stiffness: Double, damping: Double, mass: Double = 1
    static let gentle = NusySpring(stiffness: 120, damping: 14)
    static let wobbly = NusySpring(stiffness: 180, damping: 12)
    static let stiff = NusySpring(stiffness: 400, damping: 28)
    static let bouncy = NusySpring(stiffness: 320, damping: 11)
    static let slow = NusySpring(stiffness: 60, damping: 13)

    func animation(_ keyPath: String, from: Any?, to: Any?) -> CASpringAnimation {
        let a = CASpringAnimation(keyPath: keyPath)
        a.fromValue = from; a.toValue = to
        a.stiffness = CGFloat(stiffness); a.damping = CGFloat(damping); a.mass = CGFloat(mass)
        a.duration = min(3, a.settlingDuration)
        return a
    }

    /// One continuous movement through several targets: the spring is pulled to each one at its time and
    /// keeps the speed it had, as chained keyframes do in Framer Motion. Ends once it has settled.
    func track(from start: Double = 0, _ targets: [(at: Double, to: Double)], limit: Double = 4) -> (values: [Double], duration: Double) {
        let step = 1.0 / 240
        var x = start, v = 0.0, t = 0.0, n = 0, values = [start]
        let last = targets.last?.at ?? 0, end = targets.last?.to ?? start
        let reach = max(1e-9, targets.map { abs($0.to - start) }.max() ?? 1)
        while t < limit {
            let goal = targets.last { $0.at <= t }?.to ?? start
            v += (-stiffness * (x - goal) - damping * v) / mass * step
            x += v * step
            t += step; n += 1
            if n % 4 == 0 { values.append(x) }
            if t > last, abs(x - end) < reach * 0.004, abs(v) < reach * 0.04 { break }
        }
        values.append(end)
        return (values, t)
    }
}

/// A gesture: several things moving together, each on its own spring and with its own delay (stagger).
struct NusyGesture {
    struct Part { let keyPath: String; let values: [Double]; let duration: Double; let delay: Double }
    private(set) var parts: [Part] = []

    func with(_ keyPath: String, rest: Double = 0, delay: Double = 0, _ spring: NusySpring, _ targets: [(at: Double, to: Double)]) -> NusyGesture {
        var g = self
        let t = spring.track(from: rest, targets)
        g.parts.append(Part(keyPath: keyPath, values: t.values, duration: t.duration, delay: delay))
        return g
    }
    var duration: Double { parts.map { $0.delay + $0.duration }.max() ?? 0 }

    func play(on layer: CALayer) {
        for p in parts {
            let a = CAKeyframeAnimation(keyPath: p.keyPath)
            a.values = p.values
            a.calculationMode = .linear
            a.duration = p.duration
            if p.delay > 0 { a.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + p.delay }
            layer.add(a, forKey: "act." + p.keyPath)
        }
    }

    // MARK: The whole body. `h` is its height; `k` is how much it may move (little in the notch, more when loose).

    private static let x = "transform.translation.x", y = "transform.translation.y"
    private static let sx = "transform.scale.x", sy = "transform.scale.y", r = "transform.rotation.z"

    /// Crouches, jumps, lands and settles (squash and stretch).
    static func hop(_ h: Double, _ k: Double, times: Int = 1) -> NusyGesture {
        var up: [(at: Double, to: Double)] = [], tall: [(at: Double, to: Double)] = [], wide: [(at: Double, to: Double)] = []
        for n in 0..<times {
            let t = Double(n) * 0.42, f = k * pow(0.62, Double(n))
            tall += [(t, 1 - 0.13 * f), (t + 0.1, 1 + 0.12 * f), (t + 0.27, 1 - 0.1 * f), (t + 0.36, 1)]
            wide += [(t, 1 + 0.09 * f), (t + 0.1, 1 - 0.07 * f), (t + 0.27, 1 + 0.08 * f), (t + 0.36, 1)]
            up += [(t + 0.1, -0.42 * h * f), (t + 0.22, 0)]
        }
        return NusyGesture().with(y, NusySpring(stiffness: 420, damping: 22), up)
            .with(sy, rest: 1, NusySpring(stiffness: 520, damping: 20), tall).with(sx, rest: 1, NusySpring(stiffness: 520, damping: 20), wide)
    }
    /// Pops into being.
    static func pop(_ k: Double) -> NusyGesture {
        NusyGesture().with(sx, rest: 1 - 0.55 * k, .bouncy, [(0, 1)]).with(sy, rest: 1 - 0.55 * k, delay: 0.03, .bouncy, [(0, 1)])
    }
    /// Leans to one side, curious, and comes back.
    static func lean(_ side: Double, _ h: Double, _ k: Double, hold: Double) -> NusyGesture {
        NusyGesture().with(r, .gentle, [(0, side * 0.09 * k), (hold, 0)]).with(x, .gentle, [(0, side * 0.07 * h * k), (hold, 0)])
            .with(sy, rest: 1, .gentle, [(0, 1 - 0.025 * k), (hold, 1)])
    }
    /// A good stretch: tall, wide, and back.
    static func stretch(_ h: Double, _ k: Double) -> NusyGesture {
        NusyGesture().with(sy, rest: 1, .wobbly, [(0, 1 - 0.07 * k), (0.22, 1 + 0.1 * k), (0.75, 1 - 0.03 * k), (0.95, 1)])
            .with(sx, rest: 1, .wobbly, [(0, 1 + 0.06 * k), (0.22, 1 - 0.05 * k), (0.75, 1 + 0.03 * k), (0.95, 1)])
            .with(r, .wobbly, [(0.3, 0.03 * k), (0.55, -0.03 * k), (0.8, 0)])
    }
    /// A slow breath.
    static func breath(_ k: Double) -> NusyGesture {
        NusyGesture().with(sy, rest: 1, .slow, [(0, 1 + 0.045 * k), (1.1, 1)]).with(sx, rest: 1, .slow, [(0, 1 + 0.02 * k), (1.1, 1)])
    }
    /// Says it: a few nods, each smaller.
    static func tell(_ h: Double, _ k: Double) -> NusyGesture {
        NusyGesture().with(y, .stiff, [(0, -0.12 * h * k), (0.12, 0.03 * h * k), (0.26, -0.07 * h * k), (0.4, 0)])
            .with(sy, rest: 1, .bouncy, [(0, 1 + 0.07 * k), (0.14, 1 - 0.04 * k), (0.28, 1 + 0.03 * k), (0.42, 1)])
            .with(sx, rest: 1, .bouncy, [(0, 1 - 0.04 * k), (0.14, 1 + 0.04 * k), (0.42, 1)])
    }
    /// Not quite: shakes its head.
    static func shake(_ h: Double, _ k: Double) -> NusyGesture {
        NusyGesture().with(x, NusySpring(stiffness: 520, damping: 18), [(0, -0.12 * h * k), (0.1, 0.12 * h * k), (0.2, -0.07 * h * k), (0.3, 0)])
            .with(r, .wobbly, [(0, -0.07 * k), (0.1, 0.07 * k), (0.3, 0)])
    }
    /// Called: perks up.
    static func perk(_ h: Double, _ k: Double) -> NusyGesture {
        NusyGesture().with(y, .bouncy, [(0, -0.16 * h * k), (0.14, 0)]).with(sy, rest: 1, .wobbly, [(0, 1 + 0.08 * k), (0.16, 1)])
            .with(sx, rest: 1, .bouncy, [(0, 1 - 0.06 * k), (0.16, 1)])
    }

    // MARK: The eyes

    static func look(_ dx: Double, _ dy: Double, hold: Double) -> NusyGesture {
        NusyGesture().with(x, NusySpring(stiffness: 260, damping: 20), [(0, dx), (hold, 0)]).with(y, NusySpring(stiffness: 260, damping: 20), [(0, dy), (hold, 0)])
    }
    static func around(_ d: Double) -> NusyGesture {
        NusyGesture().with(x, NusySpring(stiffness: 220, damping: 19), [(0, -d), (0.7, d), (1.5, 0)]).with(y, .gentle, [(0, -d * 0.25), (0.7, -d * 0.1), (1.5, 0)])
    }
    /// Lids: shut and open on a spring, from how open they are now.
    static func blink(open: Double) -> NusyGesture {
        NusyGesture().with(sy, rest: open, NusySpring(stiffness: 1100, damping: 46), [(0, open * 0.04), (0.085, open)])
    }
}

/// How the whole body rests in each state: the "variants".
struct NusyPose: Equatable {
    var x = 0.0, y = 0.0, scaleX = 1.0, scaleY = 1.0, tilt = 0.0

    static func of(_ e: NusyExpression, asleep: Bool, hover: Bool, pressed: Bool, height h: Double, amount k: Double) -> NusyPose {
        var p = NusyPose()
        switch e {
        case .idle: if asleep { p.scaleY = 1 - 0.08 * k; p.scaleX = 1 + 0.035 * k }
        case .listening: p.scaleX = 1 + 0.045 * k; p.scaleY = 1 + 0.06 * k; p.y = -0.03 * h * k
        case .thinking: p.tilt = -0.07 * k; p.y = -0.02 * h * k
        case .answering: p.scaleY = 1 + 0.02 * k
        case .happy: break
        case .confused: p.tilt = 0.13 * k
        }
        if hover { p.scaleX += 0.06 * k; p.scaleY += 0.06 * k; p.y -= 0.04 * h * k }
        if pressed { p.scaleX += 0.06 * k; p.scaleY -= 0.12 * k }
        return p
    }
    var transform: CATransform3D {
        var t = CATransform3DMakeTranslation(x, y, 0)
        t = CATransform3DRotate(t, tilt, 0, 0, 1)
        return CATransform3DScale(t, scaleX, scaleY, 1)
    }
}
