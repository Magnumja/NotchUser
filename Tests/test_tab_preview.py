#!/usr/bin/env python3
"""Resting on a tab peeks at its page; only a click, ⌃n or VoiceOver choose where the notch opens next.

Compiles TabRest and NotchState's page methods (choose, peek, backToChosen, go) from main.swift with a
stand-in for UserDefaults, then plays: choose Music, rest on Files, close, reopen (Music again); rest
and leave, rest and close (both called off); click Files, close, reopen (Files stays).
Also the trash's tooltip and VoiceOver name in English, Portuguese and Spanish.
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


def member(start):
    i = src.find(start)
    if i < 0:
        check(False, 'found in main.swift: ' + start)
        return ''
    j = src.find('\n    }\n', i)
    return src[i:j + 7]


rest = src[src.find('final class TabRest: ObservableObject {'):]
rest = rest[:rest.find('\n}\n') + 3]
page_var = re.search(r'    @Published var page = Page\(rawValue: .*\n', src)
methods = ''.join(member(s) for s in ['    func choose(_ p: Page) {', '    func peek(_ p: Page) {',
                                      '    func backToChosen() {', '    func go(to p: Page) {'])

# Wiring: the tabs peek on rest and choose on click and VoiceOver; ⌃n chooses; closing goes back.
tabs = src[src.find('struct NotchTabs: View {'):src.find('/// An agent finished its turn')]
check('rest.enter { peek(p) }' in tabs, 'resting on a tab peeks')
check('.onTapGesture { rest.cancel(); select(p) }' in tabs, 'a click chooses')
check('.accessibilityAction { rest.cancel(); select(p) }' in tabs, 'VoiceOver chooses')
check('.onDisappear { rest.cancel() }' in tabs, 'the tabs going away call the peek off')
check(re.search(r'onHover \{ inside in\s*rest\.cancel\(\)', tabs) is not None, 'leaving a tab calls the peek off')
check('peek: { ui.peek($0) }) { ui.choose($0) }' in src, 'the notch passes peek and choose')
check('c.ui.choose(c.ui.pages[n])' in src, '⌃n chooses')
check('if !want { ui.backToChosen() }' in src, 'closing goes back to the chosen page')

# The trash says what it will do.
check('ControlButton(symbol: "trash", size: 12, color: .white.opacity(0.7), box: 28, label: shelf.trashTitle)' in src, 'trash VoiceOver name follows the selection')
check('.help(shelf.trashTitle)' in src, 'trash tooltip follows the selection')
check('.accessibilityLabel(label ?? Self.names[symbol].map { L($0) } ?? symbol)' in src, 'ControlButton takes the given name')
trash = member('    static func trashTitle(selected: Int) -> String {')
table = {}
for k in ['removeSelected', 'clearShelf']:
    m = re.search(r'"%s": \[(.*?)\],' % k, src)
    check(m is not None, 'copy exists: ' + k)
    table[k] = dict(re.findall(r'"(en|pt|es)": "((?:[^"\\]|\\.)*)"', m.group(1))) if m else {}

langs = ['en', 'pt', 'es']
strings = ',\n'.join('"%s": [%s]' % (k, ', '.join('"%s": "%s"' % (l, v.get(l, '')) for l in langs)) for k, v in table.items())

swift = r'''
import Foundation
final class UserDefaults {
    static let standard = UserDefaults()
    var stored: [String: String] = [:]
    func string(forKey k: String) -> String? { stored[k] }
    func set(_ v: String, forKey k: String) { stored[k] = v }
}
protocol ObservableObject: AnyObject {}
@propertyWrapper struct Published<V> { var wrappedValue: V; init(wrappedValue: V) { self.wrappedValue = wrappedValue } }
var lang = "pt"
let strings: [String: [String: String]] = [
''' + strings + r'''
]
func L(_ key: String, _ args: CVarArg...) -> String { String(format: strings[key]?[lang] ?? key, arguments: args) }
''' + rest + r'''
final class NotchState {
    enum Page: String { case main, shelf, activities, launcher }
    var expanded = false
    var pages: [Page] = [.main, .shelf, .activities]
    var pageForward = true
    var currentPage: Page { pages.contains(page) ? page : (pages.first ?? .main) }
''' + page_var.group(0) + methods + r'''
}
enum Shelf {
''' + trash + r'''
}
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); failures += 1 } }
func wait(_ s: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
let ui = NotchState()
let tabs = TabRest()
/// What happens when the notch closes: the tabs leave the screen, NotchController.tick goes back to the choice.
func close() { tabs.cancel(); ui.expanded = false; ui.backToChosen() }
func open() { ui.expanded = true }

open()
ui.choose(.main)                                       // click Music
check(ui.page == .main, "Music chosen")
tabs.enter { ui.peek(.shelf) }                         // rest on Files
wait(TabRest.delay + 0.2)
check(ui.page == .shelf, "resting on Files shows Files")
close(); open()
check(ui.page == .main, "reopened on Music: a peek is not a choice")

tabs.enter { ui.peek(.shelf) }                         // pass over Files and leave
wait(0.1); tabs.cancel()
wait(TabRest.delay + 0.2)
check(ui.page == .main, "leaving the tab calls the peek off")

tabs.enter { ui.peek(.shelf) }                         // rest, and the notch closes meanwhile
wait(0.1); close()
wait(TabRest.delay + 0.2)
check(ui.page == .main, "closing calls the peek off")
open()
check(ui.page == .main, "and it reopens on Music")

let late = TabRest()                                   // even a peek that fires after closing changes nothing
ui.expanded = false
late.enter(after: 0.05) { ui.peek(.shelf) }
wait(0.3)
check(ui.page == .main, "a peek on a closed notch does nothing")

open()
ui.choose(.shelf)                                      // click Files (⌃2 and VoiceOver take the same path)
close(); open()
check(ui.page == .shelf, "a clicked Files persists")
check(UserDefaults.standard.string(forKey: "notchPage") == "shelf", "stored as the chosen page")

let expected: [String: (String, String)] = [
    "en": ("Remove the 3 selected", "Clear shelf"),
    "pt": ("Tirar os 3 selecionados", "Limpar prateleira"),
    "es": ("Quitar los 3 seleccionados", "Vaciar estante"),
]
for (l, (some, none)) in expected {
    lang = l
    check(Shelf.trashTitle(selected: 3) == some, "trash with a selection (\(l)): \(Shelf.trashTitle(selected: 3))")
    check(Shelf.trashTitle(selected: 0) == none, "trash without a selection (\(l)): \(Shelf.trashTitle(selected: 0))")
}
if failures > 0 { exit(1) }
print("PASS: resting peeks, choosing persists; the trash says what it removes")
'''

with tempfile.TemporaryDirectory(prefix='tabs-') as tmp:
    p = Path(tmp) / 'main.swift'
    p.write_text(swift)
    exe = Path(tmp) / 't'
    r = subprocess.run(['swiftc', '-swift-version', '5', str(p), '-o', str(exe)])
    if r.returncode != 0:
        failures += 1
    else:
        failures += subprocess.run([str(exe)]).returncode != 0

sys.exit(1 if failures else 0)
