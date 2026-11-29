#!/usr/bin/env python3
"""Actual reply cancellation without creating a window or opening audio."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
s = (root / 'main.swift').read_text()
bubble = s.split('final class NusyBubble {',1)[1].split('/// "Nusy, open Spotify"',1)[0]
code = '''import AppKit
import SwiftUI
struct NusyAction: Equatable { var title="" }
struct NusyActionRow: View { let actions:[NusyAction]; var body: some View { EmptyView() } }
import os
struct NusySource: Equatable { var host=""; var url=URL(string:"https://a.com")! }
final class NotchState { var nusyReply: String?; var nusySources: [NusySource] = []; var nusyActions: [NusyAction] = []; var nusyHearing = false; struct L { var size = CGSize.zero }; var replyLayout = L() }
final class NusySimpleWake { static let shared=NusySimpleWake();var forgotten=0;func forgetCall() { forgotten+=1 };func answered() {} }
final class Settings {
 static let shared = Settings(); enum NusyTheme { case dark }; enum NusyMotion { case off, soft }
 var showOnAllScreens = true; var nusyInNotch = true; var nusyMotion: NusyMotion = .soft
}
final class NusyFloat { static let shared=NusyFloat();var bodyFrame:CGRect? { nil } }
final class NusyLayerView: NSView {
 func configure(theme: Settings.NusyTheme, motion: Settings.NusyMotion, follow: Bool) {}
}
final class NusyAI { static let shared=NusyAI();func cancel() {} }
final class NusyBrain {
 static let shared = NusyBrain(); var notchFrame: NSRect?
 func express(_ expression: NusyExpression) {}; func endListening() {}
}
func L(_ k: String) -> String { k }
enum NusyCue { case clarify, complete }
enum NusySounds { static func play(_ cue: NusyCue) {} }
extension NSScreen { var displayID: CGDirectDisplayID { 0 }; var hasNotch: Bool { false } }
final class NusyBubble {
''' + bubble + '''
extension NusyBubble {
 func exercise() {
  active = true
  isProcessing = true
  let ticket = presentationToken
  dismiss()
  guard !isPresented && !isProcessing && ticket != presentationToken else { fatalError("dismissed reply must invalidate asynchronous completions") }
  // A click puts it away too, and stops waiting for a command; a click on nothing does nothing.
  closeByClick()
  guard NusySimpleWake.shared.forgotten == 0 else { fatalError("nothing to close") }
  active = true; closeByClick()
  guard !isPresented && NusySimpleWake.shared.forgotten == 1 else { fatalError("click must close") }
  // Long answers no longer stay half a minute.
  let long = String(repeating: "palavra ", count: 90)
  guard NusyBubble.reading("18:42") == 3, NusyBubble.reading(long) <= 9, NusyBubble.reading(String(repeating: "a", count: 120)) < 6 else { fatalError("reading time") }
 }
}
NusyBubble.shared.exercise()
print("PASS: dismissed replies invalidate pending weather and playback completions")
'''
with tempfile.TemporaryDirectory(prefix='nusy-reply-life-') as tmp:
 p = Path(tmp) / 'main.swift'; p.write_text(code)
 exe = Path(tmp) / 'tests'
 subprocess.run(['swiftc',str(root/'NusyExpression.swift'),str(root/'NusyBubbleLayout.swift'),str(root/'NusyThoughtBubble.swift'),str(root/'NusyReplyLayout.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
