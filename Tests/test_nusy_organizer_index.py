#!/usr/bin/env python3
"""What may move when a folder is tidied, worked out with the per-folder index of downloads still arriving:
the same files the old one-by-one scan picked (kept here as the reference), on the same data."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
// The rule as it was before the index: every file looked through all the others.
func reference(_ e: NusyOrganizer.Entry, among entries: [NusyOrganizer.Entry], now: Date) -> Bool {
    guard e.isFile, !e.name.hasPrefix("."), now.timeIntervalSince(e.modified) > 120 else { return false }
    let arriving = ["crdownload", "download", "part", "partial", "opdownload"]
    if arriving.contains((e.name as NSString).pathExtension.lowercased()) { return false }
    return !entries.contains { o in arriving.contains { o.name.lowercased() == e.name.lowercased() + "." + $0 } }
}
let now = Date(), old = now.addingTimeInterval(-9000), fresh = now.addingTimeInterval(-30)
func F(_ n: String, file: Bool = true, at: Date = old) -> NusyOrganizer.Entry { .init(name: n, isFile: file, modified: at) }

// The cases by name.
let cases = [F("vídeo.mp4"), F("vídeo.mp4.part"), F("Foto.JPG"), F("foto.jpg.CRDOWNLOAD"), F("livro.pdf"), F("livro.pdf.Download"),
             F("plano.docx"), F("plano.docx.partial"), F("app.dmg"), F("app.dmg.opdownload"), F("solto.zip"), F(".oculto.png"),
             F("novo.png", at: fresh), F("pasta.png", file: false), F("link.pdf", file: false), F("só.part"), F("x.part.pdf"),
             F("y.pdf"), F(".y.pdf.part"), F("Z.TXT"), F("z.txt.part", file: false), F("nota.txt.part.part")]
let picked = Set(NusyOrganizer.movable(cases, now: now).map(\.name))
check(picked == ["solto.zip", "x.part.pdf", "y.pdf"], "picked \(picked.sorted())")
check(!picked.contains("vídeo.mp4"), "vídeo.mp4 waits for vídeo.mp4.part")
check(!picked.contains("Foto.JPG") && !picked.contains("livro.pdf"), "case doesn't matter, either side")
check(!picked.contains("Z.TXT") && picked.contains("y.pdf"), "a partial that is a folder still counts; .y.pdf.part is another name")
for e in cases { check(NusyOrganizer.movable(e, among: cases, now: now) == reference(e, among: cases, now: now), "one by one: \(e.name)") }

// Many folders, at random, against the reference: the same answer for every file.
var rng = SystemRandomNumberGenerator()
let stems = ["vídeo", "Foto", "relatório", "ÁUDIO", "a", "nota final", "x.part"], exts = ["mp4", "PDF", "jpg", "txt", "part", "zip"]
let tails = ["", "", "", ".part", ".PART", ".crdownload", ".download", ".partial", ".opdownload", ".tmp"]
for round in 0..<40 {
    var all: [NusyOrganizer.Entry] = []
    for i in 0..<(50 + round * 10) {
        let s = stems.randomElement(using: &rng)!, x = exts.randomElement(using: &rng)!, t = tails.randomElement(using: &rng)!
        let hidden = Int.random(in: 0...6, using: &rng) == 0 ? "." : ""
        let name = "\(hidden)\(s) \(i % 7).\(x)\(t)"
        let caseFlip = Int.random(in: 0...3, using: &rng)
        all.append(F(caseFlip == 0 ? name.uppercased() : caseFlip == 1 ? name.lowercased() : name,
                     file: Int.random(in: 0...9, using: &rng) > 0, at: Bool.random(using: &rng) ? old : fresh))
    }
    let want = all.filter { reference($0, among: all, now: now) }.map(\.name)
    check(NusyOrganizer.movable(all, now: now).map(\.name) == want, "round \(round)")
    let plan = NusyTidy.organize("/x", all, by: [.kind], language: "pt", now: now)
    check(plan.moves.allSatisfy { m in want.contains((m.from as NSString).lastPathComponent) }, "organize uses the same rule, round \(round)")
}
print("PASS: the per-folder index picks exactly what the old scan picked")
'''
with tempfile.TemporaryDirectory(prefix='nusy-organize-index-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 'tests'
    subprocess.run(['swiftc', '-swift-version', '5', str(root/'NusyOrganizer.swift'), str(root/'NusyTidy.swift'), str(root/'NusyDuplicates.swift'), str(root/'NusyFileIntent.swift'), str(root/'NusyFileMatch.swift'), str(p), '-o', str(exe)], check=True)
    subprocess.run([str(exe)], check=True)
