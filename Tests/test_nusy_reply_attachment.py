#!/usr/bin/env python3
"""Measure the conversation inside the existing notch body."""
from pathlib import Path
import subprocess
import tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import AppKit
func check(_ yes: Bool, _ text: String) { if !yes { fatalError(text) } }
let screens = [NusyReplyLayout.Display(id: 1, hasNotch: true), NusyReplyLayout.Display(id: 2, hasNotch: false)]
check(NusyReplyLayout.preferredDisplay(screens, main: 2, showOnAllScreens: true) == 2, "reply follows main monitor when its notch is enabled")
check(NusyReplyLayout.preferredDisplay(screens, main: 2, showOnAllScreens: false) == 1, "hidden external notch is not selected")
let notch = CGSize(width: 185, height: 32)
let listening = NusyReplyLayout.measure("Ouvindo…", notch: notch)
let reply = NusyReplyLayout.measure("Não entendi muito bem.\nPoderia repetir?", notch: notch)
check(listening.size.width >= notch.width + 48, "body encloses hardware notch")
check(listening.size.width == reply.size.width, "short replies keep a stable centered body")
check(reply.size.height > listening.size.height, "two lines grow the same body downward")
check(listening.textTop > notch.height, "content stays below the camera")
let long = NusyReplyLayout.measure(String(repeating: "Uma resposta longa com várias palavras. ", count: 40), notch: notch)
check(long.textHeight > long.viewportHeight && long.viewportHeight <= 280, "long replies scroll within a bounded body")
let small = NusyReplyLayout.measure("Ouvindo…", notch: CGSize(width: 130, height: 28), availableWidth: 320)
check(small.size.width <= 304 && small.textWidth > 0, "narrow displays stay bounded")
print("PASS: single notch body, stable width, camera clearance, wrapping and bounded scrolling")
'''
with tempfile.TemporaryDirectory(prefix='nusy-body-') as tmp:
    path = Path(tmp) / 'main.swift'; path.write_text(code)
    binary = Path(tmp) / 'tests'
    subprocess.run(['swiftc', str(root / 'NusyBubbleLayout.swift'), str(root / 'NusyReplyLayout.swift'), str(path), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
