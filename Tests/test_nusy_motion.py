#!/usr/bin/env python3
"""Springs and gestures: they start and end at rest, never jump, and stay inside the room they have."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import AppKit
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
for s in [NusySpring.gentle, .wobbly, .stiff, .bouncy, .slow] {
    let t = s.track([(0, 1)])
    check(t.values.first == 0 && t.values.last == 1 && t.duration < 3.5, "ends at its target")
    check(zip(t.values, t.values.dropFirst()).allSatisfy { abs($0 - $1) < 0.36 }, "never jumps")
}
check(NusySpring.bouncy.track([(0, 1)]).values.max()! > 1.2 && NusySpring.stiff.track([(0, 1)]).values.max()! < 1.12, "bouncy overshoots, stiff hardly")
let chained = NusySpring.gentle.track([(0, 1), (0.2, 0)])
check(chained.values.last == 0 && chained.values.max()! < 1, "pulled back before it arrives, as chained keyframes")
let h = 30.0
for k in [0.0, 0.375, 0.5, 1, 1.15] {
    let all: [(String, NusyGesture)] = [("hop", .hop(h, k)), ("hop2", .hop(h, k, times: 2)), ("pop", .pop(k)), ("lean", .lean(1, h, k, hold: 1)), ("stretch", .stretch(h, k)), ("breath", .breath(k)), ("tell", .tell(h, k)), ("shake", .shake(h, k)), ("perk", .perk(h, k))]
    for (n, g) in all {
        check(g.duration < 5, n + " ends")
        for p in g.parts {
            let scale = p.keyPath.contains("scale"), rest = scale ? 1.0 : 0
            check(abs(p.values.last! - rest) < 1e-9, n + " ends at rest")
            let far = p.values.map { abs($0 - rest) }.max()!
            // The loose window leaves 12 points around a 30-point pill; the notch, about 3.
            if p.keyPath.hasSuffix("translation.y") { check(far <= (k <= 0.5 ? 8 : 16), n + " stays in its room: \(far)") }
            if scale && n != "pop" { check(far < 0.36, n + " keeps its shape: \(far)") }
            if k == 0 { check(far < 1e-9, n + " still when motion is off") }
        }
    }
    for e in NusyExpression.allCases { for (a, o, c) in [(false, false, false), (true, false, false), (false, true, true)] {
        let p = NusyPose.of(e, asleep: a, hover: o, pressed: c, height: h, amount: k)
        check(abs(p.scaleX - 1) < 0.25 && abs(p.scaleY - 1) < 0.25 && abs(p.tilt) < 0.2 && abs(p.y) < 4, "pose \(e)")
        if k == 0 { check(p == NusyPose(), "no pose when motion is off") }
    } }
}
// In the notch (a 16-point pill with 8 above it), the highest jump stays clear of the edge.
for (k, hover) in [(0.75, false), (0.6, true)] {
    let g = NusyGesture.hop(16, k, times: 2), pose = NusyPose.of(.happy, asleep: false, hover: hover, pressed: false, height: 16, amount: 1)
    let up = -g.parts[0].values.min()!
    // Both start together and are sampled alike: the top edge, moment by moment.
    let top = zip(g.parts[0].values, g.parts[1].values).map { -$0 * pose.scaleY + 16 * ($1 * pose.scaleY - 1) - pose.y }.max()!
    check(top < 8 && up > 3, "fits the notch: \(top)")
}
check(NusyGesture.blink(open: 1).parts[0].values.min()! < 0.15 && NusyGesture.blink(open: 1).duration < 0.6, "a blink shuts and is quick")
print("PASS: springs settle, gestures end at rest and stay in their room")
'''
with tempfile.TemporaryDirectory(prefix='nusy-motion-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 't'
    subprocess.run(['swiftc', '-swift-version', '5', str(root/'NusyExpression.swift'), str(root/'NusyMotion.swift'), str(p), '-o', str(exe)], check=True)
    subprocess.run([str(exe)], check=True)
