#!/usr/bin/env python3
"""Tidying a folder: real files in a temporary folder. And what is asked for, in words."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
func org(_ n: String, _ by: [NusyTidy.Group] = [], _ deep: Bool = false) -> NusyFileIntent { .organize(n, by: by, deep: deep) }
let fm = FileManager.default, home = (CommandLine.arguments[1] as NSString).resolvingSymlinksInPath + "/home", dir = home + "/box"
try! fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
let old = Date().addingTimeInterval(-9000)
func put(_ n: String, _ text: String = "x", age: Date = old) { try! Data(text.utf8).write(to: URL(fileURLWithPath: dir + "/" + n)); try! fm.setAttributes([.modificationDate: age, .creationDate: age], ofItemAtPath: dir + "/" + n) }
for n in ["a.png", "b.PDF", "c.zip", "strange.xyz", ".hidden.png", "film.mp4", "film.mp4.crdownload", "id.key", "noext"] { put(n) }
put("fresh.png", age: Date())
try! fm.createDirectory(atPath: dir + "/folder.png", withIntermediateDirectories: true)
try! fm.createSymbolicLink(atPath: dir + "/link.png", withDestinationPath: dir + "/a.png")
try! fm.createDirectory(atPath: dir + "/PDFs", withIntermediateDirectories: true)
put("PDFs/b.PDF", "already here")
// Files just added to a folder count as fresh: for this test, only the age on disk matters.
let entries = try! NusyOrganizer.read(dir).map { NusyOrganizer.Entry(name: $0.name, isFile: $0.isFile, modified: $0.name == "fresh.png" ? Date() : old) }
let plan = NusyTidy.organize(dir, entries, by: [], language: "pt")
check(plan.moves.map { ($0.from as NSString).lastPathComponent } == ["a.png", "b.PDF", "c.zip"], "plan \(plan.moves)")
check(fm.fileExists(atPath: dir + "/a.png") && !fm.fileExists(atPath: dir + "/Imagens"), "the plan moves nothing")
check(try! NusyOrganizer.read(dir).first { $0.name == "a.png" }!.modified.timeIntervalSinceNow > -60, "just added counts as fresh")
let r = NusyTidy.run(plan, home: home)
check(r.done.count == 2 && r.failed == 1, "done \(r)")
check(fm.fileExists(atPath: dir + "/Imagens/a.png") && fm.fileExists(atPath: dir + "/Compactados/c.zip"), "moved")
check(try! String(contentsOfFile: dir + "/PDFs/b.PDF", encoding: .utf8) == "already here" && fm.fileExists(atPath: dir + "/b.PDF"), "never replaces")
// Something took one place back meanwhile.
put("c.zip", "new one")
check(NusyTidy.undo(r.done, made: r.made) == 1, "undo")
check(fm.fileExists(atPath: dir + "/a.png") && !fm.fileExists(atPath: dir + "/Imagens"), "back, and the empty folder is gone")
check(try! String(contentsOfFile: dir + "/c.zip", encoding: .utf8) == "new one" && fm.fileExists(atPath: dir + "/Compactados/c.zip"), "undo never replaces")
check(NusyOrganizer.looksLikeProject(["a", "package.json"]) && NusyOrganizer.looksLikeProject([".git"]) && !NusyOrganizer.looksLikeProject(["a.png"]), "projects")
let many = (0..<700).map { NusyOrganizer.Entry(name: "\($0).png", isFile: true, modified: old) }
check(NusyTidy.organize("/x", many, by: [], language: "en").moves.count == 500, "ceiling")
// Subfolders, one level per way of grouping
func E(_ n: String, _ y: Int, _ m: Int) -> NusyOrganizer.Entry { .init(name: n, isFile: true, modified: old, created: DateComponents(calendar: Calendar(identifier: .gregorian), year: y, month: m, day: 10).date!) }
let dated = NusyTidy.organize("/x", [E("a.png", 2025, 3), E("b.png", 2026, 11), E("c.pdf", 2026, 11)], by: [.kind, .month], language: "pt")
check(dated.moves.map(\.to) == ["/x/Imagens/2025-03 Março/a.png", "/x/Imagens/2026-11 Novembro/b.png", "/x/PDFs/2026-11 Novembro/c.pdf"], "\(dated.moves)")
let about = NusyTidy.organize("/x", ["LFA_CC.pdf", "p1_lfa_26a.pdf", "lista LFA 2.docx", "calculo1.pdf", "Cálculo prova.pdf", "lista calculo.pdf", "boleto.pdf"].map { E($0, 2026, 1) }, by: [.subject], language: "pt")
check(Set(about.moves.filter { $0.to.hasPrefix("/x/LFA/") }.map { ($0.from as NSString).lastPathComponent }) == ["LFA_CC.pdf", "p1_lfa_26a.pdf", "lista LFA 2.docx"], "subject \(about.moves.map(\.to))")
check(!about.moves.contains { $0.from.hasSuffix("boleto.pdf") }, "alone, it stays")
// Making folders inside folders, all the way, and taking them back
var deep = NusyTidy.Plan(); deep.makes = [home + "/Docs/Faculdade", home + "/Docs/Faculdade/LFA/Provas"]
let made = NusyTidy.run(deep, home: home)
check(made.made == [home + "/Docs", home + "/Docs/Faculdade", home + "/Docs/Faculdade/LFA", home + "/Docs/Faculdade/LFA/Provas"], "\(made)")
put("keep.txt"); _ = try! fm.moveItem(atPath: dir + "/keep.txt", toPath: home + "/Docs/Faculdade/keep.txt")
_ = NusyTidy.undo([], made: made.made)
check(!fm.fileExists(atPath: home + "/Docs/Faculdade/LFA") && fm.fileExists(atPath: home + "/Docs/Faculdade/keep.txt"), "only the empty ones go")
// Renaming only the letters' case
put("lower.txt"); var ren = NusyTidy.Plan(); ren.moves = [.init(from: dir + "/lower.txt", to: dir + "/LOWER.txt")]
check(NusyTidy.run(ren, home: home).done.count == 1 && (try! fm.contentsOfDirectory(atPath: dir)).contains("LOWER.txt"), "case rename")
// What is never touched
try! fm.createDirectory(atPath: home + "/Documents", withIntermediateDirectories: true); try! fm.createDirectory(atPath: home + "/Library", withIntermediateDirectories: true)
for (f, t) in [(home + "/Documents", home + "/box/Documents"), (dir, dir + "/inside"), (dir + "/a.png", home + "/Library/a.png"), (dir + "/a.png", "/tmp/a.png"), (dir + "/a.png", home + "/../a.png"), (dir + "/a.png", home + "/.ssh/a.png"), ("/etc/hosts", dir + "/hosts"), (dir + "/id.key", dir + "/z/id.key"), (dir + "/a.png", dir + "/link.png/a.png")] {
    var p = NusyTidy.Plan(); p.moves = [.init(from: f, to: t)]
    let x = NusyTidy.run(p, home: home); check(x.done.isEmpty && x.failed == 1, "\(f) -> \(t)")
}
for n in ["..", ".", ".hidden", "a/b", "a:b", "", "  ", String(repeating: "x", count: 81), "a\nb"] { check(NusyTidy.name(n) == nil, "name \(n)") }
check(NusyTidy.parts("a/../b") == nil && NusyTidy.parts("Faculdade/LFA") == ["Faculdade", "LFA"] && NusyTidy.parts("/etc") == ["etc"], "parts")
check(NusyTidy.names("LFA, Cálculo e Redes") == ["LFA", "Cálculo", "Redes"] && NusyTidy.names("A, B, e C") == ["A", "B", "C"], "names")

for (t, want) in [("organiza a pasta Downloads", org("downloads")), ("Organize minha pasta de Documentos", org("documentos")),
    ("arruma a mesa", org("mesa")), ("organiza meus downloads", org("downloads")), ("tidy up my desktop", org("desktop")),
    ("confirma", .confirm), ("pode organizar", .confirm), ("desfaz", .undo), ("sim", .confirm), ("pode", .confirm),
    ("organizar a area de dowloads do meu mac", org("downloads")), ("organize a área de downloads do meu Mac", org("downloads")), ("Organiza a pasta de donwloads", org("downloads")),
    ("organiza o download", org("downloads")), ("dá uma organizada nos downloads", org("downloads")), ("dá uma arrumada na minha mesa", org("mesa")), ("quero que você organize minha pasta de downloads por favor", org("downloads")),
    ("organiza minha área de trabalho", org("area de trabalho")), ("consegue organizar meus documentos?", org("documentos")), ("arruma a pasta Trabalho", org("trabalho")), ("organiza os arquivos da pasta downloads", org("downloads")), ("organiza os arquivos de downloads", org("downloads")), ("desfazer a organização", .undo)] as [(String, NusyFileIntent)] {
    check(NusyFileIntent.parse(t) == want, "\(t) -> \(String(describing: NusyFileIntent.parse(t)))")
}
for t in ["não organiza a pasta downloads", "organiza minha semana", "organiza meu dia", "confirma a reunião", "desfaz o nó", "como organizar a pasta"] {
    check(NusyFileIntent.parse(t) == nil, "\(t) shouldn't be about files: \(String(describing: NusyFileIntent.parse(t)))")
}
// How to group, and the folders inside
for (t, want) in [("organiza a pasta Downloads por mês", org("downloads", [.month])), ("organiza downloads por tipo e ano", org("downloads", [.kind, .year])), ("arruma meus documentos por assunto", org("documentos", [.subject])),
    ("organiza a pasta Faculdade com subpastas por matéria", org("faculdade", [.subject])), ("organiza downloads e as subpastas", org("downloads", [], true)), ("organiza as subpastas da pasta Faculdade", org("faculdade", [], true)), ("organiza a pasta Downloads por mês incluindo as subpastas", org("downloads", [.month], true))] as [(String, NusyFileIntent)] {
    check(NusyFileIntent.parse(t) == want, "\(t) -> \(String(describing: NusyFileIntent.parse(t)))")
}
func C(_ n: [String], _ i: String? = nil, _ s: [String] = []) -> NusyFileIntent { .create(names: n, inside: i, subs: s) }
for (t, want) in [("cria a pasta Faculdade", C(["Faculdade"])), ("Crie uma pasta chamada Viagem Itália", C(["Viagem Itália"])), ("cria a pasta Provas dentro de Faculdade", C(["Provas"], "Faculdade")), ("cria a pasta Provas em Documentos", C(["Provas"], "Documentos")),
    ("cria a pasta Faculdade com subpastas LFA, Cálculo e Redes", C(["Faculdade"], nil, ["LFA", "Cálculo", "Redes"])), ("cria a pasta Faculdade em Documentos com as subpastas LFA e Cálculo", C(["Faculdade"], "Documentos", ["LFA", "Cálculo"])),
    ("cria as subpastas LFA e Redes na pasta Faculdade", C(["LFA", "Redes"], "Faculdade")), ("cria as pastas 2025 e 2026 em documentos", C(["2025", "2026"], "documentos")), ("você pode criar uma pasta Contas, por favor", C(["Contas"])), ("create a folder called Taxes in Documents", C(["Taxes"], "Documents")), ("cria a pasta Faculdade/LFA/Provas", C(["Faculdade/LFA/Provas"]))] as [(String, NusyFileIntent)] {
    check(NusyFileIntent.parse(t) == want, "\(t) -> \(String(describing: NusyFileIntent.parse(t)))")
}
func M(_ w: String, _ f: String?, _ to: String) -> NusyFileIntent { .move(what: w, from: f, to: to) }
for (t, want) in [("move os pdfs de LFA para a pasta Faculdade/LFA", M("pdfs de LFA", nil, "Faculdade/LFA")), ("move os pdfs de downloads para a pasta Documentos/PDFs", M("pdfs", "downloads", "Documentos/PDFs")), ("coloca o arquivo LFA_CC.pdf na pasta Faculdade", M("LFA_CC.pdf", nil, "Faculdade")),
    ("move tudo da pasta Antigos para a pasta Arquivo", M("", "Antigos", "Arquivo")), ("move as fotos que estão na mesa para Imagens", M("fotos", "mesa", "Imagens")), ("guarda o contrato em Documentos", M("contrato", nil, "Documentos")), ("move o LFA_CC para a pasta LFA dentro de Faculdade", M("LFA_CC", nil, "LFA dentro de Faculdade"))] as [(String, NusyFileIntent)] {
    check(NusyFileIntent.parse(t) == want, "\(t) -> \(String(describing: NusyFileIntent.parse(t)))")
}
for (t, want) in [("renomeia a pasta Facul para Faculdade", NusyFileIntent.rename(what: "Facul", to: "Faculdade", folder: true)), ("renomeia o arquivo LFA_CC para LFA Aula 1", .rename(what: "LFA_CC", to: "LFA Aula 1", folder: false)), ("muda o nome da pasta Teste para Provas Finais", .rename(what: "Teste", to: "Provas Finais", folder: true)),
    ("o que está ocupando espaço", .large(nil)), ("maiores arquivos em Downloads", .large("Downloads")), ("o que tem na pasta Faculdade", .list("Faculdade")), ("o que tem em downloads", .list("downloads"))] as [(String, NusyFileIntent)] {
    check(NusyFileIntent.parse(t) == want, "\(t) -> \(String(describing: NusyFileIntent.parse(t)))")
}
for t in ["cria um lembrete", "cria uma pasta", "move a janela para a direita", "coloca música", "coloca o volume no 30", "guarda isso", "renomeia", "não move os pdfs para a pasta X", "coloca o timer para 10 minutos", "o que tem na televisão", "passa a música", "bota a música para tocar", "faz um bolo com pasta", "leva o cachorro para passear"] {
    if let got = NusyFileIntent.parse(t) { check(false, "\(t) shouldn't be about folders: \(got)") }
}
// Copies and the Trash
for (t, want) in [("acha os arquivos repetidos em downloads", .duplicates("downloads")), ("apaga os duplicados de downloads", .duplicates("downloads")), ("tem arquivos duplicados na pasta Faculdade?", .duplicates("Faculdade")), ("acha duplicados", .duplicates("downloads")),
    ("manda pro lixo os duplicados da pasta Fotos", .duplicates("Fotos")), ("find duplicate files in downloads", .duplicates("downloads")),
    ("manda pro lixo os instaladores de downloads", .trash(what: "instaladores", from: "downloads")), ("joga os zips de downloads no lixo", .trash(what: "zips", from: "downloads")),
    ("apaga os pdfs de downloads", .trash(what: "pdfs", from: "downloads")), ("joga no lixo o arquivo contrato antigo", .trash(what: "contrato antigo", from: nil)), ("apaga os prints da mesa", .trash(what: "prints", from: "mesa"))] as [(String, NusyFileIntent)] {
    check(NusyFileIntent.parse(t) == want, "\(t) -> \(String(describing: NusyFileIntent.parse(t)))")
}
for t in ["apaga a luz", "apaga tudo", "manda tudo pro lixo", "apaga tudo de downloads", "esvazia o lixo", "limpa o lixo", "deleta minha conta", "remove o timer", "joga fora", "apaga a nota", "limpa a tela", "o que é lixo eletrônico"] {
    if let got = NusyFileIntent.parse(t) { switch got { case .trash, .duplicates: check(false, "\(t) must not throw anything away: \(got)"); default: break } }
}
do {
    let tmp = CommandLine.arguments[1], h = tmp + "/homeB", dl = h + "/Downloads", bin = tmp + "/bin"
    for p in [dl + "/sub", dl + "/proj", bin] { try! fm.createDirectory(atPath: p, withIntermediateDirectories: true) }
    func put(_ p: String, _ text: String, _ age: Double = 9999) { fm.createFile(atPath: p, contents: Data(text.utf8)); try! fm.setAttributes([.modificationDate: Date().addingTimeInterval(-age)], ofItemAtPath: p) }
    let big = String(repeating: "a", count: 90_000), other = String(repeating: "a", count: 89_999) + "b"
    put(dl + "/contrato.pdf", big); put(dl + "/contrato (1).pdf", big, 99999); put(dl + "/sub/outro.pdf", big); put(dl + "/parecido.pdf", other)
    put(dl + "/proj/package.json", big); put(dl + "/proj/copia.pdf", big); put(dl + "/agora.pdf", big, 5); put(dl + "/vazio1", ""); put(dl + "/vazio2", "")
    try! fm.createSymbolicLink(atPath: dl + "/link.pdf", withDestinationPath: dl + "/contrato.pdf"); try! fm.linkItem(atPath: dl + "/parecido.pdf", toPath: dl + "/duro.pdf")
    try! fm.createDirectory(atPath: dl + "/a/b/c/d", withIntermediateDirectories: true)
    put(dl + "/a/b/c/d/fundo.pdf", big); put(dl + "/peca.dat", big)
    let f = NusyDuplicates.find(in: dl, home: h)
    check(Set(f.copies.map { ($0.path as NSString).lastPathComponent }) == ["contrato (1).pdf", "outro.pdf"] && f.copies.allSatisfy { $0.keeps == dl + "/contrato.pdf" }, "copies \(f.copies)")
    NusyTidy.throwAway = { p in let to = bin + "/" + (p as NSString).lastPathComponent; return (try? fm.moveItem(atPath: p, toPath: to)) != nil ? to : nil }
    var plan = NusyTidy.Plan(); plan.trash = f.copies.map { ($0.path, $0.keeps) } + [(dl, nil), (h + "/Library/x", nil), (dl + "/link.pdf", nil), ("/etc/hosts", nil), (dl + "/parecido.pdf", dl + "/contrato.pdf")]
    let r = NusyTidy.run(plan, home: h)
    check(r.done.count == 2 && r.failed == 5 && fm.fileExists(atPath: dl + "/contrato.pdf") && fm.fileExists(atPath: dl + "/parecido.pdf"), "only true copies go \(r)")
    check(NusyTidy.undo(r.done, made: []) == 2 && fm.fileExists(atPath: dl + "/contrato (1).pdf"), "back from the Trash")
    // The one that would stay is gone meanwhile: the copy stays.
    try! fm.removeItem(atPath: dl + "/contrato.pdf")
    plan.trash = f.copies.map { ($0.path, $0.keeps) }
    check(NusyTidy.run(plan, home: h).done.isEmpty, "never the last one")
}
print("PASS: tidying previews, moves without replacing, undoes; projects, links and fresh files stay")
'''
with tempfile.TemporaryDirectory(prefix='nusy-organize-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 'tests'
    subprocess.run(['swiftc', '-swift-version', '5', str(root/'NusyOrganizer.swift'), str(root/'NusyTidy.swift'), str(root/'NusyDuplicates.swift'), str(root/'NusyFileIntent.swift'), str(root/'NusyFileMatch.swift'), str(p), '-o', str(exe)], check=True)
    subprocess.run([str(exe), tmp], check=True)
