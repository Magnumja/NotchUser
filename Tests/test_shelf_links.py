#!/usr/bin/env python3
"""Parked links are named by what they point to, offline, and are handed over exactly as they came.

Compiles ShelfLink and ShelfEntry from main.swift and checks: two issues of one repository read apart,
a site's home shows its domain once, encoded paths read as words, queries/fragments/tokens never reach
a label, a browser's page title wins when the drag brought one, entries saved before the optional
label decode and get the derived name, and copying/dragging/sharing gives back the original address.
Also the agents tab's number (AgentsBadge): requests waiting, in amber, else every activity.
"""
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
src = (root / 'main.swift').read_text()
failures = 0


def check(ok, name):
    global failures
    if not ok:
        print('FAIL: ' + name)
        failures += 1


links = src.split('// MARK: - Shelf link labels', 1)[1].split('// END Shelf link labels', 1)[0]
entry = src[src.find('struct ShelfEntry: Codable, Hashable, Identifiable {'):]
entry = entry[:entry.find('\n}\n') + 3]
badge = src.split('// MARK: - Agents badge', 1)[1].split('// END Agents badge', 1)[0]

# Wiring in the app.
item = src[src.find('struct ShelfItem: View {'):src.find('    @ViewBuilder private var preview: some View {')]
check('let site = big ? entry.subtitle : nil' in item, 'big shelf: the site on a second line')
check('.accessibilityLabel(entry.spokenName)' in item, 'VoiceOver names the link')
check('.lineLimit(big && site == nil ? 2 : 1)' in item, 'with a site line the name keeps one line')
check('Text(number).lineLimit(1).fixedSize()' in item, 'the issue number never gets cut, the name gives way')
check('ShelfItem.linkSymbol(ShelfLink.kind(entry.value))' in src, 'the link picture follows its kind')
check('fixedAccent.map(NotchInk.legible) ?? NotchInk.candle }' in item, 'shelf selection border lifted like the tabs')
accept = src[src.find('    func accept(_ providers: [NSItemProvider]) -> Bool {'):]
accept = accept[:accept.find('\n    }\n')]
check('Self.urlNameType' in accept and 'ShelfLink.cleanTitle(raw, for: value)' in accept, 'a dragged page title names the link')
check('static let urlNameType = "public.url-name"' in src, 'the title comes from public.url-name')
check('guard !items.contains(where: { $0.kind == e.kind && $0.value == e.value }) else { return }' in src, 'dedup still by address')
tabs = src[src.find('struct NotchTabs: View {'):src.find('/// An agent finished its turn')]
check('AgentsBadge.shown(total: activities, pending: pending)' in tabs, 'the tab shows AgentsBadge')
check('hand.raised.fill' in tabs, 'a hand beside the amber number')
check('.accessibilityLabel(spoken(p))' in tabs, 'the tab speaks total and waiting')
check('pending: activities.pendingCount' in src and 'var pendingCount: Int { AgentsBadge.pending(items) }' in src, 'counted from activities.items')
check('Settings.shared.fixedAccent.map(NotchInk.legible) ?? NotchInk.candle' in tabs, 'Files/Agents/Shortcuts: chosen color or candle')
check('case .main: return NotchInk.legible(mainIsFocus ? focusTint : musicTint)' in tabs, 'Music: the song; Foco alone: Foco')
for k in ['shelfLinkNamed', 'shelfLinkSite', 'agentsTotalOne', 'agentsTotalMany', 'agentsPendingOne', 'agentsPendingMany']:
    m = re.search(r'"%s": \[(.*?)\],' % k, src)
    check(m is not None and all('"%s":' % l in m.group(1) for l in ['en', 'pt', 'es']), 'copy in en/pt/es: ' + k)

table = {}
for k in ['shelfLinkNamed', 'shelfLinkSite', 'agentsTotalOne', 'agentsTotalMany', 'agentsPendingOne', 'agentsPendingMany', 'text', 'page.activities']:
    m = re.search(r'"%s": \[(.*?)\],' % re.escape(k), src)
    table[k] = dict(re.findall(r'"(en|pt|es)": "((?:[^"\\]|\\.)*)"', m.group(1))) if m else {}
strings = ',\n'.join('"%s": [%s]' % (k, ', '.join('"%s": "%s"' % (l, v.get(l, '')) for l in ['en', 'pt', 'es'])) for k, v in table.items())

swift = r'''
import AppKit
var lang = "pt"
let strings: [String: [String: String]] = [
''' + strings + r'''
]
func L(_ key: String, _ args: CVarArg...) -> String { String(format: strings[key]?[lang] ?? key, arguments: args) }
struct Activity { enum State { case running, waiting, done, failed }; var state: State }
''' + links + entry + badge + r'''
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); failures += 1 } }
func link(_ v: String, _ label: String? = nil) -> ShelfEntry { ShelfEntry(kind: .link, value: v, label: label) }

let issue1 = "https://github.com/someone/NotchUser/issues/142"
let issue2 = "https://github.com/someone/NotchUser/issues/143"
let cases: [(String, String, String?)] = [
    (issue1, "NotchUser #142", "github.com"),
    (issue2, "NotchUser #143", "github.com"),
    ("https://github.com/someone/NotchUser/pull/150/files?w=1#diff-abc", "NotchUser #150", "github.com"),
    ("https://gitlab.com/group/tool/-/merge_requests/7", "tool #7", "gitlab.com"),
    ("https://github.com/someone/NotchUser", "someone/NotchUser", "github.com"),
    ("https://www.apple.com/", "apple.com", nil),
    ("https://example.com", "example.com", nil),
    ("https://example.com/docs/como%20instalar%20o%20app", "Como instalar o app", "example.com"),
    ("https://example.com/guia/configura%C3%A7%C3%A3o-avan%C3%A7ada", "Configuração avançada", "example.com"),
    ("https://example.com/blog/2024/05/how-to-bake-bread.html", "How to bake bread", "example.com"),
    ("https://example.com/s/8f3a9c2e7b1d4f60a2c9", "example.com", nil),
    ("https://drive.example.com/file/d/1AbCdEfGhIjKlMnOpQrStUvWxYz012345/view?usp=sharing", "drive.example.com", nil),
    ("https://example.com/r/550e8400-e29b-41d4-a716-446655440000", "example.com", nil),
    ("https://shop.example.com/search?q=private&token=abc123secret#top", "Search", "shop.example.com"),
]
for (url, title, site) in cases {
    let e = link(url)
    check(e.title == title, "label of \(url): got \(e.title)")
    check(e.subtitle == site, "site of \(url): got \(e.subtitle ?? "nil")")
}
check(link(issue1).title != link(issue2).title, "two issues of one repository read apart")
let s1 = ShelfLink.split(link(issue1).title), s2 = ShelfLink.split(link(issue2).title)
check(s1.head == "NotchUser" && s1.number == " #142", "split keeps the number apart: \(s1)")
check(s1.number != s2.number, "the whole numbers tell the two issues apart")
check(ShelfLink.split("example.com").number == nil && ShelfLink.split("#5").number == nil, "no number, nothing split off")
check(ShelfLink.split("Crash on launch · Issue #142").number == " #142", "a page title ending in a number keeps it whole")
check(ShelfLink.kind(issue1) == .issue, "issue kind")
check(ShelfLink.kind("https://github.com/someone/NotchUser/pull/150/files?w=1#diff-abc") == .pull, "pull request kind")
check(ShelfLink.kind("https://gitlab.com/group/tool/-/merge_requests/7") == .pull, "merge request kind")
check(ShelfLink.kind("https://github.com/someone/NotchUser") == .page, "repository home is a page")
check(ShelfLink.kind("https://example.com/issues/4") == .page, "other sites are pages")
for bad in ["token", "abc123", "secret", "private", "usp", "diff", "?", "#top", "%"] {
    check(!cases.map { link($0.0).title }.contains { $0.contains(bad) }, "no query, fragment or token in labels: \(bad)")
}

// A title the drag brought wins; one that is only the address, or blank, doesn't.
check(ShelfLink.cleanTitle("  Fix the crash\n on   launch ", for: issue1) == "Fix the crash on launch", "page title cleaned to one line")
check(ShelfLink.cleanTitle(issue1, for: issue1) == nil, "a title that is the address is no title")
check(ShelfLink.cleanTitle("   ", for: issue1) == nil, "a blank title is no title")
check(ShelfLink.cleanTitle(nil, for: issue1) == nil, "no title")
let titled = link(issue1, "Crash on launch · Issue #142")
check(titled.title == "Crash on launch · Issue #142" && titled.subtitle == "github.com", "a page title names the link")

// Entries saved before the optional label: they decode, keep their identity and get the derived name.
let id1 = UUID(), id2 = UUID(), id3 = UUID()
let old = """
[{"id":"\(id1.uuidString)","kind":"link","value":"\(issue1)"},
 {"id":"\(id2.uuidString)","kind":"file","value":"/tmp/report.pdf"},
 {"id":"\(id3.uuidString)","kind":"text","value":"hello\\nworld"}]
"""
do {
    let saved = try JSONDecoder().decode([ShelfEntry].self, from: Data(old.utf8))
    check(saved.map(\.id) == [id1, id2, id3], "old entries keep their ids and order")
    check(saved[0].label == nil && saved[0].title == "NotchUser #142", "an old link gets the derived name")
    check(saved[1].title == "report.pdf" && saved[2].title == "hello", "files and texts read as before")
    let again = try JSONDecoder().decode([ShelfEntry].self, from: JSONEncoder().encode(saved + [titled]))
    check(again.map(\.value) == saved.map(\.value) + [issue1] && again.last?.label == titled.label, "round trip keeps everything")
} catch { check(false, "old entries decode: \(error)") }

// What leaves the shelf is the address exactly as it came.
let board = NSPasteboard(name: NSPasteboard.Name("notchuser-test-\(UUID().uuidString)"))
for (url, _, _) in cases {
    let e = link(url, "Some title")
    board.clearContents()
    board.writeObjects([e.pasteboardWriter])
    let back = (board.readObjects(forClasses: [NSURL.self]) as? [URL])?.first?.absoluteString
    check(back == url, "copied/dragged link is the original address: \(url) -> \(back ?? "nil")")
    check(URL(string: e.value)?.absoluteString == url, "shared/opened link is the original address: \(url)")
}
board.releaseGlobally()

// VoiceOver.
lang = "pt"
check(link(issue1).spokenName == "Link: NotchUser #142, em github.com", "spoken: \(link(issue1).spokenName)")
check(link("https://www.apple.com/").spokenName == "Link: apple.com", "spoken site: \(link("https://www.apple.com/").spokenName)")

// The agents tab's number.
func acts(_ waiting: Int, of total: Int) -> [Activity] { (0..<total).map { Activity(state: $0 < waiting ? .waiting : .running) } }
func shown(_ a: [Activity]) -> (Int, Bool) { let s = AgentsBadge.shown(total: a.count, pending: AgentsBadge.pending(a)); return (s.count, s.urgent) }
check(shown(acts(0, of: 5)) == (5, false), "five, none waiting: 5, plain")
check(shown(acts(1, of: 5)) == (1, true), "five, one waiting: 1, amber")
check(shown(acts(2, of: 5)) == (2, true), "five, two waiting: 2, amber")
check(AgentsBadge.pending(acts(0, of: 5) + [Activity(state: .waiting)]) == 1, "a request below the rows in view counts")
var five = acts(1, of: 5); five[4].state = .done
check(shown(five) == (1, true), "one done: still the one waiting")
five[0].state = .done
check(shown(five) == (5, false), "answered: back to the plain total")
let expected: [String: [String]] = [
    "pt": ["Agentes, 5 atividades, 1 aguardando sua resposta", "Agentes, 1 atividade, 2 aguardando sua resposta", "Agentes, 5 atividades"],
    "en": ["Agents, 5 activities, 1 waiting for your answer", "Agents, 1 activity, 2 waiting for your answer", "Agents, 5 activities"],
    "es": ["Agentes, 5 actividades, 1 esperando tu respuesta", "Agentes, 1 actividad, 2 esperando tu respuesta", "Agentes, 5 actividades"],
]
for (l, want) in expected {
    lang = l
    let title = L("page.activities")
    let got = [AgentsBadge.spoken(title: title, total: 5, pending: 1), AgentsBadge.spoken(title: title, total: 1, pending: 2),
               AgentsBadge.spoken(title: title, total: 5, pending: 0)]
    check(got == want, "spoken (\(l)): \(got)")
}
if failures > 0 { exit(1) }
print("PASS: links named offline and handed over whole; the agents tab counts what waits")
'''

with tempfile.TemporaryDirectory(prefix='shelf-links-') as tmp:
    p = Path(tmp) / 'main.swift'
    p.write_text(swift)
    exe = Path(tmp) / 't'
    r = subprocess.run(['swiftc', '-swift-version', '5', str(p), '-o', str(exe)])
    if r.returncode != 0:
        failures += 1
    else:
        failures += subprocess.run([str(exe)]).returncode != 0

sys.exit(1 if failures else 0)
