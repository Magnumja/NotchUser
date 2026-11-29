#!/usr/bin/env python3
from pathlib import Path
import subprocess
import sys
import tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import AppKit
var failures = 0
func check(_ value: Bool, _ text: String) { if !value { print("FAIL: " + text); failures += 1 } }
let short = NusyBubbleLayout.measure("Abrir Spotify", availableWidth: 900)
let longer = NusyBubbleLayout.measure("Abrir Spotify e pesquisar The Weeknd", availableWidth: 900)
check(longer.size.width > short.size.width, "background grows with text")
let lines = NusyBubbleLayout.measure("Não entendi muito bem.\nPoderia repetir?", availableWidth: 900)
check(lines.size.height > short.size.height, "explicit line breaks grow background")
check(NusyBubbleLayout.font.pointSize >= 15, "larger readable font")
let bounded = NusyBubbleLayout.measure(String(repeating: "Uma frase longa para verificar quebra automática. ", count: 5), availableWidth: 320)
check(bounded.size.width <= 304 && bounded.size.height > lines.size.height, "narrow screen wraps without truncation")
check(NusyCommandIntent.parse("abrir o Google e pesquisar café & pão") == .webSearch("café & pão"), "compound Google query")
check(NusyCommandIntent.parse("Ah, abrir Spotify") == .openSpotify, "filler before open")
check(NusyCommandIntent.parse("abrir o Spotify e dar play na música") == .spotifyPlay, "open Spotify then play")
check(NusyCommandIntent.parse("abrir o Spotify e abrir na música do The Weeknd") == .music(.init(query: "The Weeknd", kind: .artist, opens: true)), "artist search")
check(NusyCommandIntent.parse("abrir Spotify e tocar Blinding Lights do The Weeknd") == .music(.init(query: "Blinding Lights do The Weeknd", kind: .any, opens: true)), "track query preserved")
check(NusyCommandIntent.parse("abrir Spotify e dar play na música do The Weeknd") == .music(.init(query: "The Weeknd", kind: .artist, opens: true)), "named play request opens explicit search")
check(NusyCommandIntent.parse("pesquisar Beyoncé no Spotify") == .spotifySearch("Beyoncé"), "Spotify suffix")
check(NusyCommandIntent.parse("abrir o Spotify e apagar meus arquivos") == .unsupported, "unknown compound does not launch partial request")
check(NusyCommandIntent.parse("não abrir Spotify") == nil, "negated request is not rewritten")
check(NusyCommandIntent.parse("abrir Spotify e pesquisar") == .unsupported, "unfinished compound never opens partial request")
check(NusyCommandIntent.parse("pesquisar Rock and Roll no Spotify") == .spotifySearch("Rock and Roll"), "conjunction inside query stays data")
let query = "Beyoncé / ao vivo? & café"
let web = NusyCommandIntent.webURL(query)
check(URLComponents(url: web, resolvingAgainstBaseURL: false)?.queryItems?.first?.value == query, "Google query safely encoded")
check(NusyCommandIntent.spotifyURL(query).absoluteString.contains("%2F"), "Spotify query cannot become a path")

if CommandLine.arguments.count > 1 {
 let context = CGContext(data: nil, width: 1200, height: 640, bitsPerComponent: 8, bytesPerRow: 0,
                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
 context.scaleBy(x: 2, y: 2)
 context.setFillColor(NSColor(white: 0.10, alpha: 1).cgColor)
 context.fill(CGRect(x: 0, y: 0, width: 600, height: 320))
 NSGraphicsContext.saveGraphicsState()
 NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
 let samples = ["Abrir Spotify", "Não entendi muito bem.\nPoderia repetir?", "Abrir o Spotify e pesquisar Beyoncé e The Weeknd"]
 var y: CGFloat = 275
 for text in samples {
  let measured = NusyBubbleLayout.measure(text, availableWidth: 600)
  y -= measured.size.height
  context.saveGState()
  context.translateBy(x: 24, y: y)
  context.setFillColor(NSColor.black.cgColor)
  context.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: measured.size), cornerWidth: 18, cornerHeight: 18, transform: nil))
  context.fillPath()
  context.setFillColor(NSColor.white.cgColor)
  for x in [CGFloat(18), 32] { context.fillEllipse(in: CGRect(x: x, y: measured.size.height - 27, width: 5, height: 10)) }
  let field = NSTextField(wrappingLabelWithString: text)
  field.font = NusyBubbleLayout.font
  field.maximumNumberOfLines = 0
  field.attributedStringValue = NusyBubbleLayout.attributed(text)
  field.cell!.draw(withFrame: measured.textFrame, in: NSView(frame: CGRect(origin: .zero, size: measured.size)))
  context.restoreGState()
  y -= 28
 }
 NSGraphicsContext.restoreGraphicsState()
 try NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}

if failures > 0 { exit(1) }
print("PASS: growing text bubble, line breaks, compound requests and encoded URLs")
'''
with tempfile.TemporaryDirectory(prefix='nusy-text-') as tmp:
    path = Path(tmp) / 'main.swift'; path.write_text(code)
    binary = Path(tmp) / 'tests'
    intent_path = root / 'NusyCommandIntent.swift'
    if '--mutate' in sys.argv:
        intent_path = Path(tmp) / 'Intent.swift'
        intent_path.write_text((root / 'NusyCommandIntent.swift').read_text().replace('return .unsupported', 'return .openSpotify'))
    subprocess.run(['swiftc', '-swift-version', '5', str(root / 'NusyBubbleLayout.swift'), str(root / 'NusyAIPlan.swift'), str(intent_path), str(root / "NusyUtilities.swift"), str(path), '-o', str(binary)], check=True)
    subprocess.run([str(binary)] + ([str(root / 'Reports/nusy-live-text.png')] if '--preview' in sys.argv else []), check=True)
