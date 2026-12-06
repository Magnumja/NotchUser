#!/usr/bin/env python3
"""Undoing a tidy: real files in a temporary folder. What came back leaves the history, what couldn't stays
for another try, an older operation is never lost, and two quick "desfaz" never work on the same thing."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
let fm = FileManager.default, home = (CommandLine.arguments[1] as NSString).resolvingSymlinksInPath + "/home", dir = home + "/box"
try! fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
let old = Date().addingTimeInterval(-9000)
func put(_ p: String, _ text: String) { try! Data(text.utf8).write(to: URL(fileURLWithPath: p)) }
func read(_ p: String) -> String? { try? String(contentsOfFile: p, encoding: .utf8) }

// The history, kept in memory the way the app keeps it in its defaults (encoded as JSON).
var stored = Data("[]".utf8)
let ledger = NusyTidy.Ledger(load: { (try? JSONDecoder().decode([NusyTidy.Record].self, from: stored)) ?? [] },
                             save: { stored = try! JSONEncoder().encode($0) })

// An older operation: a folder made, still empty. It must outlive everything below.
let olderRun = NusyTidy.run({ var p = NusyTidy.Plan(); p.makes = [home + "/Antiga"]; return p }(), home: home)
ledger.append(.init(moves: olderRun.done, made: olderRun.made, date: Date().addingTimeInterval(-60)))

// Organize two files.
put(dir + "/nota.txt", "minha nota"); put(dir + "/conta.pdf", "minha conta")
let entries = ["nota.txt", "conta.pdf"].map { NusyOrganizer.Entry(name: $0, isFile: true, modified: old) }
let plan = NusyTidy.organize(dir, entries, by: [], language: "pt")
let r = NusyTidy.run(plan, home: home)
check(r.done.count == 2 && fm.fileExists(atPath: dir + "/PDFs/conta.pdf") && fm.fileExists(atPath: dir + "/Textos/nota.txt"), "organized \(r)")
ledger.append(.init(moves: r.done, made: r.made, date: Date()))
check(ledger.records.count == 2, "two operations kept")

// Someone puts another file where conta.pdf was.
put(dir + "/conta.pdf", "outro arquivo")
guard case .done(let j1, let u1) = ledger.undoLatest() else { check(false, "first undo ran"); exit(1) }
check(j1.moves.count == 2, "the newest operation first")
check(u1.restored.map { ($0.from as NSString).lastPathComponent } == ["nota.txt"] && read(dir + "/nota.txt") == "minha nota", "the free one came back \(u1)")
check(u1.pending.map { ($0.from as NSString).lastPathComponent } == ["conta.pdf"], "the blocked one is pending \(u1)")
check(read(dir + "/conta.pdf") == "outro arquivo" && read(dir + "/PDFs/conta.pdf") == "minha conta", "the other file is untouched, ours is still put away")
check(u1.removed == [dir + "/Textos"] && u1.kept == [dir + "/PDFs"] && !u1.finished, "empty folder gone, the one holding a file stays \(u1)")
var all = ledger.records
check(all.count == 2 && all.last!.moves == u1.pending && all.last!.made == [dir + "/PDFs"] && all.last!.date == j1.date, "the record keeps only what is left \(all)")
check(all.first!.made == [home + "/Antiga"], "the older operation is still there")

// The place is free again: the second "desfaz" brings back only what was pending.
try! fm.removeItem(atPath: dir + "/conta.pdf")
guard case .done(_, let u2) = ledger.undoLatest() else { check(false, "second undo ran"); exit(1) }
check(u2.restored.map { ($0.from as NSString).lastPathComponent } == ["conta.pdf"] && u2.pending.isEmpty && u2.finished, "only the pending one \(u2)")
check(read(dir + "/conta.pdf") == "minha conta" && read(dir + "/nota.txt") == "minha nota" && !fm.fileExists(atPath: dir + "/PDFs"), "all back, folder gone")
all = ledger.records
check(all.count == 1 && all[0].made == [home + "/Antiga"], "done, it leaves; the older one stays \(all)")

// A folder the Nusy made that now holds a file of the person's: it stays, with the file, and stays undoable.
let mk = NusyTidy.run({ var p = NusyTidy.Plan(); p.makes = [home + "/Faculdade/LFA"]; return p }(), home: home)
ledger.append(.init(moves: [], made: mk.made, date: Date()))
put(home + "/Faculdade/LFA/prova.pdf", "do cliente")
guard case .done(_, let u3) = ledger.undoLatest() else { check(false, "folder undo ran"); exit(1) }
check(u3.kept == [home + "/Faculdade", home + "/Faculdade/LFA"] && u3.removed.isEmpty, "both folders stay \(u3)")
check(read(home + "/Faculdade/LFA/prova.pdf") == "do cliente", "the person's file is untouched")
check(ledger.records.count == 2 && ledger.records.last!.made == u3.kept, "and they stay for another try")
try! fm.removeItem(atPath: home + "/Faculdade/LFA/prova.pdf")
guard case .done(_, let u4) = ledger.undoLatest() else { check(false, "folder retry ran"); exit(1) }
check(u4.removed.count == 2 && !fm.fileExists(atPath: home + "/Faculdade") && ledger.records.count == 1, "emptied, they go \(u4)")

// Moved away by someone since: nothing to bring back, and it doesn't stay pending forever.
put(dir + "/foto.png", "x")
let lost = NusyTidy.run({ var p = NusyTidy.Plan(); p.moves = [.init(from: dir + "/foto.png", to: dir + "/Imagens/foto.png")]; return p }(), home: home)
ledger.append(.init(moves: lost.done, made: lost.made, date: Date()))
try! fm.removeItem(atPath: dir + "/Imagens/foto.png")
guard case .done(_, let u5) = ledger.undoLatest() else { check(false, "lost undo ran"); exit(1) }
check(u5.missing.count == 1 && u5.finished && ledger.records.count == 1, "missing is settled \(u5)")

// Two quick "desfaz" at the same time: one does it, the other is told it's busy; the history agrees.
put(dir + "/a.txt", "a"); put(dir + "/b.txt", "b")
for n in ["a.txt", "b.txt"] {
    let x = NusyTidy.run({ var p = NusyTidy.Plan(); p.moves = [.init(from: dir + "/" + n, to: dir + "/Q/" + n)]; return p }(), home: home)
    ledger.append(.init(moves: x.done, made: x.made, date: Date().addingTimeInterval(n == "a.txt" ? 1 : 2)))
}
var outcomes: [NusyTidy.Ledger.Outcome] = []
let gate = NSLock(), group = DispatchGroup()
for _ in 0..<2 {
    DispatchQueue.global().async(group: group) {
        let o = ledger.undoLatest { m, d in Thread.sleep(forTimeInterval: 0.3); return NusyTidy.restore(m, made: d) }
        gate.lock(); outcomes.append(o); gate.unlock()
    }
}
group.wait()
let did = outcomes.filter { if case .done = $0 { return true }; return false }
check(did.count == 1 && outcomes.contains(.busy), "one does it, one is busy \(outcomes)")
check(read(dir + "/b.txt") == "b" && fm.fileExists(atPath: dir + "/Q/a.txt") && ledger.records.count == 2, "only the newest was undone")
// One after the other (the app's own serial queue): each takes the next one, never the same twice.
let q = DispatchQueue(label: "serial"); var seq: [Int] = []
for _ in 0..<2 { q.async { if case .done(let j, _) = ledger.undoLatest() { seq.append(j.made.count + j.moves.count) } } }
q.sync {}
check(seq.count == 2 && read(dir + "/a.txt") == "a" && ledger.records.isEmpty, "serial undos take one each \(seq)")
check(ledger.undoLatest() == .nothing, "nothing left")

// The history saved before this change still reads, and appends keep only the last ten.
let saved = #"[{"moves":[{"from":"/h/a.pdf","to":"/h/PDFs/a.pdf"}],"made":["/h/PDFs"],"date":786000000.5}]"#
stored = Data(saved.utf8)
check(ledger.records == [.init(moves: [.init(from: "/h/a.pdf", to: "/h/PDFs/a.pdf")], made: ["/h/PDFs"], date: Date(timeIntervalSinceReferenceDate: 786000000.5))], "old history reads")
for i in 0..<12 { ledger.append(.init(moves: [], made: ["/x\(i)"], date: Date().addingTimeInterval(Double(i)))) }
check(ledger.records.count == 10 && ledger.records.last!.made == ["/x11"], "ten kept")
print("PASS: undo restores what it can, keeps what's left for another try, never loses an older operation")
'''
with tempfile.TemporaryDirectory(prefix='nusy-undo-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 'tests'
    subprocess.run(['swiftc', '-swift-version', '5', str(root/'NusyOrganizer.swift'), str(root/'NusyTidy.swift'), str(root/'NusyDuplicates.swift'), str(root/'NusyFileIntent.swift'), str(root/'NusyFileMatch.swift'), str(p), '-o', str(exe)], check=True)
    subprocess.run([str(exe), tmp], check=True)
