import AppKit
import QuartzCore
import SwiftUI

/// What moves in Settings, and whether it may: macOS's Reduce Motion and the app's own minimal motion stop all of it.
enum SettingsMotion {
    static var on: Bool { !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && Settings.shared.motion != .minimal }
}

// MARK: - Nusy, alive

/// Nusy as she is in Settings: she blinks, looks at the mouse, wakes when she's turned on and falls asleep when
/// she's turned off. Apart from the one in the notch: nothing here changes what that one is doing.
final class NusyPortrait: NSView {
    enum Look: Equatable { case body(dark: Bool), eyes(NSColor) }
    var look: Look = .body(dark: true) { didSet { if look != oldValue { paint() } } }
    var onClick: (() -> Void)? { didSet { setAccessibilityElement(onClick != nil); setAccessibilityRole(.button); setAccessibilityLabel("Nusy") } }
    var follows = true
    private(set) var awake = true
    private let rig = CALayer(), act = CALayer(), body = CAShapeLayer(), eyes = CALayer(), left = CAShapeLayer(), right = CAShapeLayer()
    private var zs: [CATextLayer] = []
    private var nextBlink: DispatchWorkItem?, nextLife: DispatchWorkItem?, calm: DispatchWorkItem?
    private var monitor: Any?
    private var occlusion: NSObjectProtocol?
    private var gaze = CGPoint.zero
    private var happy = false { didSet { if happy != oldValue { paint() } } }

    private var moves: Bool { SettingsMotion.on && Settings.shared.nusyMotion != .off }
    private var seen: Bool { window?.isVisible == true && window?.occlusionState.contains(.visible) == true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.addSublayer(rig); rig.addSublayer(act); act.addSublayer(body); act.addSublayer(eyes)
        eyes.addSublayer(left); eyes.addSublayer(right)
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { if let monitor { NSEvent.removeMonitor(monitor) }; if let occlusion { NotificationCenter.default.removeObserver(occlusion) } }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { onClick == nil ? nil : super.hitTest(point) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { if onClick != nil { addCursorRect(bounds, cursor: .pointingHand) } }
    override func accessibilityPerformPress() -> Bool { guard let onClick else { return false }; onClick(); return true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        if let occlusion { NotificationCenter.default.removeObserver(occlusion); self.occlusion = nil }
        guard let window else { return rest() }
        window.acceptsMouseMovedEvents = true
        occlusion = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in self?.live() }
        if follows {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] e in
                if let self, e.window === self.window { self.see(self.convert(e.locationInWindow, from: nil)) }
                return e
            }
        }
        live()
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let s = window?.backingScaleFactor ?? 2
        ([rig, act, body, eyes, left, right] + zs).forEach { $0.contentsScale = s }
    }

    // MARK: Shape

    private var pill: CGRect {
        if case .eyes = look { return bounds }
        return bounds
    }
    private var eye: CGSize {
        if case .eyes = look { return CGSize(width: pill.height * 0.36, height: pill.height * 0.72) }
        return CGSize(width: pill.height * 0.22, height: pill.height * 0.42)
    }
    override func layout() {
        super.layout()
        guard bounds.width > 0 else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let b = pill
        for l in [rig, act] {
            l.anchorPoint = CGPoint(x: 0.5, y: 1)
            l.bounds = CGRect(origin: .zero, size: b.size)
        }
        rig.position = CGPoint(x: b.midX, y: b.maxY)
        act.position = CGPoint(x: b.width / 2, y: b.height)
        body.frame = CGRect(origin: .zero, size: b.size)
        body.path = CGPath(roundedRect: CGRect(origin: .zero, size: b.size).insetBy(dx: 0.5, dy: 0.5), cornerWidth: b.height / 2 - 0.5, cornerHeight: b.height / 2 - 0.5, transform: nil)
        eyes.frame = CGRect(origin: .zero, size: b.size)
        let e = eye
        let gap = { if case .eyes = look { return b.width * 0.25 } else { return b.height * 0.34 } }()
        for (l, x) in [(left, b.width / 2 - gap), (right, b.width / 2 + gap)] {
            l.bounds = CGRect(origin: .zero, size: e)
            l.position = CGPoint(x: x, y: b.height / 2)
        }
        CATransaction.commit()
        paint()
        settle(animated: false)
    }
    private func paint() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        var ink = NSColor.white
        switch look {
        case .body(let dark):
            body.isHidden = false
            body.fillColor = NSColor(white: dark ? 0.02 : 0.97, alpha: 1).cgColor
            body.strokeColor = NSColor(white: dark ? 1 : 0, alpha: dark ? 0.16 : 0.1).cgColor
            body.lineWidth = 0.8
            ink = dark ? .white : .black
        case .eyes(let c): body.isHidden = true; ink = c
        }
        let e = eye
        for l in [left, right] {
            if happy {
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: e.height * 0.62))
                p.addQuadCurve(to: CGPoint(x: e.width, y: e.height * 0.62), control: CGPoint(x: e.width / 2, y: e.height * 0.05))
                l.path = p; l.fillColor = nil; l.strokeColor = ink.cgColor; l.lineWidth = max(1.1, e.width * 0.42); l.lineCap = .round
            } else {
                l.path = CGPath(ellipseIn: CGRect(origin: .zero, size: e), transform: nil)
                l.fillColor = ink.cgColor; l.strokeColor = nil
            }
        }
        CATransaction.commit()
    }

    // MARK: Awake or asleep

    func set(awake on: Bool, animated: Bool) {
        guard on != awake else { return }
        awake = on
        calm?.cancel()
        happy = false
        settle(animated: animated)
        if on, animated, moves {
            // Wakes up glad to be there.
            NusyGesture.hop(Double(pill.height), 0.9, times: 2).play(on: act)
            happy = true
            let w = DispatchWorkItem { [weak self] in self?.happy = false; self?.blink() }
            calm = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.15, execute: w)
        }
        live()
    }
    private func settle(animated: Bool) {
        let lid: CGFloat = awake ? 1 : 0.1
        let pose = awake ? CATransform3DIdentity : CATransform3DMakeScale(1.035, 0.92, 1)
        func go(_ l: CALayer, _ t: CATransform3D, _ key: String) {
            let from = l.presentation()?.transform ?? l.transform
            CATransaction.begin(); CATransaction.setDisableActions(true); l.transform = t; CATransaction.commit()
            guard animated, moves, seen else { return l.removeAnimation(forKey: key) }
            let a: CABasicAnimation
            if awake { a = NusySpring.wobbly.animation("transform", from: NSValue(caTransform3D: from), to: NSValue(caTransform3D: t)) }
            else {
                a = CABasicAnimation(keyPath: "transform"); a.duration = 0.7; a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                a.fromValue = NSValue(caTransform3D: from); a.toValue = NSValue(caTransform3D: t)
            }
            l.add(a, forKey: key)
        }
        go(left, CATransform3DMakeScale(1, lid, 1), "lid"); go(right, CATransform3DMakeScale(1, lid, 1), "lid")
        go(rig, pose, "pose")
        if !awake { aim(.zero) }
        let dim: Float = awake ? 1 : 0.6
        CATransaction.begin(); CATransaction.setAnimationDuration(animated && moves ? 0.5 : 0); rig.opacity = dim; CATransaction.commit()
    }

    /// A press: she hops if she's up.
    func hop() {
        guard moves, seen else { return }
        NusyGesture.hop(Double(pill.height), 0.8).play(on: act)
        blink()
    }
    private func blink() {
        guard moves, seen, awake, !happy else { return }
        for (n, l) in [left, right].enumerated() {
            for p in NusyGesture.blink(open: 1).parts {
                let a = CAKeyframeAnimation(keyPath: p.keyPath)
                a.values = p.values; a.duration = p.duration
                if n == 1 { a.beginTime = l.convertTime(CACurrentMediaTime(), from: nil) + 0.012 }
                l.add(a, forKey: "blink")
            }
        }
    }
    private func rest() {
        nextBlink?.cancel(); nextLife?.cancel()
        nextBlink = nil; nextLife = nil
        zs.forEach { $0.removeFromSuperlayer() }
        zs = []
    }
    private func live() {
        rest()
        guard window != nil, seen, moves else { return }
        guard awake else { return dream() }
        func blinks() {
            let w = DispatchWorkItem { [weak self] in
                guard let self, self.awake else { return }
                self.blink()
                if Double.random(in: 0...1) < 0.2 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.blink() } }
                blinks()
            }
            nextBlink = w
            DispatchQueue.main.asyncAfter(deadline: .now() + .random(in: 2...4.6), execute: w)
        }
        func lives() {
            let w = DispatchWorkItem { [weak self] in
                guard let self, self.awake else { return }
                if self.seen, case .body = self.look {
                    let h = Double(self.pill.height), side: Double = Bool.random() ? 1 : -1
                    switch Int.random(in: 0..<4) {
                    case 0: NusyGesture.breath(1).play(on: self.act)
                    case 1: NusyGesture.stretch(h, 0.8).play(on: self.act)
                    default:
                        NusyGesture.lean(side, h, 0.9, hold: 1.1).play(on: self.act)
                        if self.gaze == .zero { NusyGesture.look(side * h * 0.08, 0, hold: 1.1).play(on: self.eyes) }
                    }
                }
                lives()
            }
            nextLife = w
            DispatchQueue.main.asyncAfter(deadline: .now() + .random(in: 5...9), execute: w)
        }
        blinks()
        lives()
    }
    /// Asleep: two small z's drifting up, drawn by Core Animation.
    private func dream() {
        guard case .body = look else { return }
        for n in 0..<2 {
            let z = CATextLayer()
            z.string = "z"
            z.font = NSFont.systemFont(ofSize: 10, weight: .bold)
            z.fontSize = pill.height * (n == 0 ? 0.3 : 0.22)
            z.foregroundColor = NSColor(white: 1, alpha: 0.75).cgColor
            z.contentsScale = window?.backingScaleFactor ?? 2
            z.frame = CGRect(x: pill.width * 0.9, y: -pill.height * 0.05, width: 14, height: 18)
            z.opacity = 0
            let up = CABasicAnimation(keyPath: "transform.translation.y"); up.fromValue = 4; up.toValue = -pill.height * 0.5
            let over = CABasicAnimation(keyPath: "transform.translation.x"); over.fromValue = 0; over.toValue = pill.height * 0.22
            let fade = CAKeyframeAnimation(keyPath: "opacity"); fade.values = [0, 0.9, 0.7, 0]; fade.keyTimes = [0, 0.25, 0.6, 1]
            let g = CAAnimationGroup()
            g.animations = [up, over, fade]; g.duration = 2.8; g.repeatCount = .infinity
            g.timeOffset = Double(n) * 1.4
            z.add(g, forKey: "dream")
            layer?.addSublayer(z)
            zs.append(z)
        }
    }

    // MARK: The mouse

    /// Her eyes go to it, wherever it is in the window.
    private func see(_ p: CGPoint) {
        guard moves, awake, seen else { return }
        let dx = p.x - bounds.midX, dy = p.y - bounds.midY, d = max(1, hypot(dx, dy))
        let reach = pill.height * 0.13 * min(1, d / 60)
        let step: (CGFloat) -> CGFloat = { ($0 * 3).rounded() / 3 }
        aim(CGPoint(x: step(dx / d * reach), y: step(dy / d * reach * 0.75)))
    }
    private func aim(_ to: CGPoint) {
        guard to != gaze else { return }
        gaze = to
        CATransaction.begin()
        CATransaction.setAnimationDuration(moves ? 0.22 : 0)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        eyes.transform = CATransform3DMakeTranslation(to.x, to.y, 0)
        CATransaction.commit()
    }
    override func mouseDown(with event: NSEvent) {
        guard moves else { return }
        let t = CATransform3DMakeScale(1.05, 0.9, 1)
        CATransaction.begin(); CATransaction.setAnimationDuration(0.1); rig.transform = t; CATransaction.commit()
    }
    override func mouseUp(with event: NSEvent) {
        settle(animated: true)
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onClick?()
    }
}

struct NusyAlive: NSViewRepresentable {
    var look: NusyPortrait.Look
    var awake = true
    /// Each change is a hop.
    var hop = 0
    var follows = true
    var onClick: (() -> Void)? = nil
    final class Memory { var hop: Int?, shown = false }
    func makeCoordinator() -> Memory { Memory() }
    func makeNSView(context: Context) -> NusyPortrait {
        let v = NusyPortrait(frame: .zero)
        v.follows = follows
        return v
    }
    func updateNSView(_ v: NusyPortrait, context: Context) {
        v.look = look
        if (v.onClick == nil) != (onClick == nil) || onClick != nil { v.onClick = onClick }
        v.set(awake: awake, animated: context.coordinator.shown)
        if let h = context.coordinator.hop, hop > h, awake { v.hop() }
        context.coordinator.hop = hop
        context.coordinator.shown = true
    }
}

// MARK: - Icons that answer

/// A symbol with a gesture of its own: the gear turns, the hand waves.
struct SettingsIcon: View {
    let pane: SettingsModel.Pane
    let on: Bool
    /// Each change is one gesture.
    let beat: Int
    private struct Pose { var angle = 0.0, scale = 1.0, y = 0.0 }
    /// One small gesture each, out and back: enough to feel alive, never a jump.
    private var peak: Pose {
        switch pane {
        case .general: return .init(angle: 40)
        case .appearance: return .init(angle: -10)
        case .motion: return .init(angle: -8, scale: 1.06)
        case .nusy: return .init(y: -1.5)
        case .agents: return .init(scale: 1.1)
        case .addons: return .init(angle: -7, scale: 1.03)
        case .permissions: return .init(angle: 9)
        }
    }
    var body: some View {
        let p = peak
        let color = on ? SettingsInk.accent : Color.white.opacity(0.6)
        KeyframeAnimator(initialValue: Pose(), trigger: beat) { p in
            Group {
                if pane == .nusy { NusyAlive(look: .eyes(NSColor(color)), hop: beat).frame(width: 22, height: 18) }
                else { Image(systemName: pane.icon).font(.system(size: 13, weight: .semibold)).foregroundColor(color) }
            }
            .rotationEffect(.degrees(p.angle), anchor: pane == .permissions ? .bottom : .center)
            .scaleEffect(p.scale).offset(y: p.y)
        } keyframes: { _ in
            KeyframeTrack(\.angle) { CubicKeyframe(p.angle, duration: 0.22); SpringKeyframe(0, duration: 0.55, spring: .smooth(duration: 0.5)) }
            KeyframeTrack(\.scale) { CubicKeyframe(p.scale, duration: 0.22); SpringKeyframe(1, duration: 0.55, spring: .smooth(duration: 0.5)) }
            KeyframeTrack(\.y) { CubicKeyframe(p.y, duration: 0.22); SpringKeyframe(0, duration: 0.55, spring: .smooth(duration: 0.5)) }
        }
        .frame(width: 22)
        .accessibilityHidden(true)
    }
}

/// Comes in from a little below, the ones further down a moment later.
struct SettingsRise: ViewModifier {
    @StateObject private var shown = Box(false)
    func body(content: Content) -> some View {
        content
            .opacity(shown.value ? 1 : 0)
            .offset(y: shown.value ? 0 : 12)
            .background(GeometryReader { g in
                Color.clear.onAppear {
                    guard SettingsMotion.on else { shown.value = true; return }
                    let wait = min(0.28, max(0, Double(g.frame(in: .global).minY - 100)) / 2400)
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.82).delay(wait)) { shown.value = true }
                }
            })
    }
}

// MARK: - The black, alive

extension Settings {
    /// What's behind the Settings window.
    enum Scene: String, CaseIterable, Identifiable {
        case aurora, black
        var id: String { rawValue }
        var title: String {
            switch self {
            case .black: return SettingsCopy.text("Preto puro", "Pure black", "Negro puro")
            case .aurora: return "Aurora"
            }
        }
    }
}

struct SettingsBackdrop: View {
    @ObservedObject private var settings = Settings.shared
    var scene: Settings.Scene
    var small = false
    var body: some View {
        ZStack {
            Color.black
            switch scene {
            case .black: EmptyView()
            case .aurora:
                let tint = settings.fixedAccent ?? SettingsInk.accent
                if SettingsMotion.on { Aurora(color: tint).opacity(small ? 0.75 : 0.42) }
                else { RadialGradient(colors: [tint.opacity(small ? 0.6 : 0.3), .clear], center: .init(x: 0.7, y: 0.6), startRadius: 0, endRadius: small ? 120 : 620) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Small windows onto each background.
struct SettingsScenePicker: View {
    @ObservedObject private var settings = Settings.shared
    var body: some View {
        HStack(spacing: 10) {
            ForEach(Settings.Scene.allCases) { s in
                let on = settings.settingsScene == s
                Button { withAnimation(.easeInOut(duration: 0.35)) { settings.settingsScene = s } } label: {
                    VStack(spacing: 8) {
                        SettingsBackdrop(scene: s, small: true).frame(height: 58)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.8))
                        Text(s.title).font(.system(size: 12, weight: on ? .semibold : .medium)).foregroundColor(.white.opacity(on ? 1 : 0.7))
                    }
                    .padding(7).frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.white.opacity(on ? 0.1 : 0.03)))
                    .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(SettingsInk.accent.opacity(on ? 0.95 : 0), lineWidth: 1.5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(s.title).accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
    }
}
