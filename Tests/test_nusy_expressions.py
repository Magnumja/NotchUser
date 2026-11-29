#!/usr/bin/env python3
"""Verify the production expression state, drawing and motion lifecycle without opening windows."""
from pathlib import Path
import subprocess
import sys
import tempfile
root = Path(__file__).resolve().parents[1]
source = (root / 'main.swift').read_text()
brain = source.split('final class NusyBrain {', 1)[1].split('/// Nusy in SwiftUI:', 1)[0]
view = source.split('final class NusyLayerView: NSView {', 1)[1].split('/// "Ensinar meu jeito', 1)[0]
if '--mutate' in sys.argv:
    view = view.replace('guard expression == .idle, on != asleep', 'guard expression != .idle, on != asleep', 1)
code = '''import AppKit
import QuartzCore
func L(_ s: String) -> String { s }
final class Settings {
 static let shared = Settings()
 enum NusyTheme { case dark, light }
 enum NusyMotion { case off, soft, normal }
 enum Motion { case minimal, normal, calm, fluid, lively }
 var motion: Motion = .normal
}
final class CommandBar { static let shared = CommandBar(); func show() {} }
final class NusyBrain {
''' + brain + 'final class NusyLayerView: NSView {' + view + '''
var failures = 0
func check(_ yes: Bool, _ text: String) { if !yes { print("FAIL: " + text); failures += 1 } }
extension NusyLayerView {
 func exercise() {
  configure(theme: .dark, motion: .off, follow: true)
  layout()
  var presses=0
  onClick = { presses += 1 }
  check(isAccessibilityElement() && accessibilityRole() == .button,"interactive Nusy is exposed as an accessible button")
  check(accessibilityPerformPress() && presses == 1,"accessibility activation invokes the same action once")
  onClick = nil
  check(!isAccessibilityElement() && !accessibilityPerformPress(),"decorative faces do not offer an empty action")
  setExpression(.listening)
  check(left.transform.m22 > 1, "listening eyes open attentively")
  setExpression(.thinking)
  check(eyeOffset.x > 0 && eyeOffset.y < 0, "thinking looks upward")
  setExpression(.happy)
  check(left.path!.boundingBox.height < eyeSize.height * 0.7, "happy eyes close into arcs")
  setExpression(.confused)
  check(left.transform.m22 != right.transform.m22, "confused eyes are asymmetric")
  setExpression(.idle)
  check(eyeOffset == .zero, "idle centers gaze")
  check(eyes.animationKeys() == nil && left.animationKeys() == nil, "motion-off has no gesture animations")
  reactToSoundTap(.call, index: 0)
  check(body.animation(forKey: "soundTap") == nil, "sound taps respect motion-off")
  let squeeze = makeSoundSqueeze(strength: 0.024)
  let scales = (squeeze.values ?? []).compactMap { ($0 as? NSNumber)?.doubleValue }
  check(scales.count == 3, "three numeric tap keyframes")
  check(scales.min()! >= 0.97 && scales.first == 1 && scales.last == 1, "taps are a tiny squeeze and return to rest")
  check(squeeze.duration <= 0.2, "visual tap follows short tactile impact")
  setSleepy(true)
  check(left.transform.m22 == 0 && right.transform.m22 == 0, "idle closes both eyes completely")
  blink()
  check(left.animation(forKey: "blink") == nil, "sleeping eyes never blink back open")
  setSleepy(false)
  check(left.transform.m22 == 1, "returning input opens eyes")
  setExpression(.listening)
  check(!asleep && left.transform.m22 > 1, "listening wakes sleepy eyes")
  setExpression(.idle)
  configure(theme: .dark, motion: .soft, follow: true)
  setSleepy(true)
  setSleepy(false)
  if canAnimate {
   check((left.animation(forKey: "restLids")?.duration ?? 0) >= 1.2, "eyes reopen gradually over a second")
   blink()
   check(left.animation(forKey: "blink") == nil, "a greeting blink cannot interrupt reopening")
  }
 }
}
let view = NusyLayerView(frame: NSRect(x: 0, y: 0, width: 148, height: 80))
view.exercise()
NusyBrain.shared.express(.happy)
NusyBrain.shared.express(.listening)
RunLoop.main.run(until: Date().addingTimeInterval(1.7))
check(NusyBrain.shared.expression == .listening, "expired success cannot replace a new listening state")
NusyBrain.shared.express(.idle)
check(NusyBrain.sleepAfter == 120, "sleep threshold is two minutes")
extension NusyBrain {
 func exerciseInactivity() {
  var seconds: TimeInterval = 119
  idleSeconds = { seconds }
  checkSleep()
  check(!sleepy, "still awake just before two minutes")
  seconds = 120
  checkSleep()
  check(sleepy, "sleep at two minutes anywhere on the Mac")
  poke()
  check(sleepy, "background activity cannot postpone sleep")
  happy()
  check(sleepy && expression == .idle, "background completion cannot reopen sleeping eyes")
  inputDidResume()
  check(!sleepy, "a click wakes immediately even without cursor movement")
  seconds = 0
  checkSleep()
  check(!sleepy, "keyboard input keeps eyes open")
  seconds = 150
  express(.listening)
  checkSleep()
  check(!sleepy, "voice interaction can wake eyes without mouse input")
  express(.idle)
  check(sleepy, "after voice interaction idle Mac can rest again")
  seconds = .infinity
  checkSleep()
  check(!sleepy, "unavailable idle reading cannot leave eyes shut")
 }
}
NusyBrain.shared.exerciseInactivity()

if CommandLine.arguments.count > 1 {
 let width = 1040, height = 160
 let context = CGContext(data: nil, width: width * 2, height: height * 2, bitsPerComponent: 8, bytesPerRow: 0,
                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
 context.scaleBy(x: 2, y: 2)
 context.setFillColor(NSColor(white: 0.075, alpha: 1).cgColor)
 context.fill(CGRect(x: 0, y: 0, width: width, height: height))
 NSGraphicsContext.saveGraphicsState()
 NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
 let names = ["Repouso", "Ouvindo", "Pensando", "Respondendo", "Feliz", "Não entendi"]
 for (i, expression) in NusyExpression.allCases.enumerated() {
  let card = NusyLayerView(frame: NSRect(x: 0, y: 0, width: 148, height: 80))
  card.configure(theme: .dark, motion: .off, follow: false)
  card.layout()
  card.setExpression(expression)
  context.saveGState()
  context.translateBy(x: CGFloat(20 + i * 170), y: 132)
  context.scaleBy(x: 1, y: -1)
  card.layer?.render(in: context)
  context.restoreGState()
  (names[i] as NSString).draw(at: CGPoint(x: 24 + i * 170, y: 20), withAttributes: [.font: NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: NSColor.white])
 }
 NSGraphicsContext.restoreGraphicsState()
 let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
 try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}

if failures > 0 { exit(1) }
print("PASS: expression drawing, gaze, reduced motion and stale transitions")
'''
with tempfile.TemporaryDirectory(prefix='nusy-expressions-') as tmp:
    path = Path(tmp) / 'main.swift'; path.write_text(code)
    binary = Path(tmp) / 'tests'
    subprocess.run(['swiftc', '-swift-version', '5', str(root / 'NusyExpression.swift'), str(root / 'NusyMotion.swift'), str(root / 'NusySound.swift'), str(path), '-o', str(binary)], check=True)
    subprocess.run([str(binary)] + ([str(root / 'Reports/nusy-expressions.png')] if '--preview' in sys.argv else []), check=True)
