#!/usr/bin/env python3
"""⌃⌥↩ / ⌃⌥⌫ answer the request the notch presents, never another one.

Compiles ApprovalTarget and ActivityBrowse from main.swift with a small Activity stub and drives
simulated notches through the cases that used to go wrong: a request B arriving while the pointer
holds A in place, switching to the Files tab, the request disappearing, a multiple-choice question
taking over, two screens, and paging past the rows while a request waits.
The few lines of NotchController.tick that pick the overlay and the rows on screen are mirrored in
`Notch.present` below; the source checks at the top keep them in step with main.swift.
"""
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
src = (root / 'main.swift').read_text()
block = src.split('// MARK: - Approval keys', 1)[1].split('// END Approval keys', 1)[0]

failures = 0


def check(ok, name):
    global failures
    if not ok:
        print('FAIL: ' + name)
        failures += 1


# The app wires the pure pieces where the notch is drawn and where the keys are handled.
tick = src[src.find('    func tick(fileDrag: Bool, np: NowPlaying'):src.find('enum QuitRequest {')]
check('let listed = ApprovalTarget.listed(held: ui.held, items: activities.items)' in tick, 'tick lists through ApprovalTarget.listed')
check('ApprovalTarget.incoming(held: ui.held, heldAsked: ui.heldAsked, items: activities.items, inPlace: inPlace)' in tick, 'tick cards through ApprovalTarget.incoming')
check('let rowsOnScreen = question == nil && result == nil && plan == nil && (!ui.paged || ui.currentPage == .activities)' in tick, 'rows on screen only on the agents page, no overlay')
check('ApprovalTarget.track(&ui.approval, expanded: ui.expanded, order: order, now: now)' in tick, 'every tick tracks what is presented')
check('hidden: ui.mirrorOn || ui.toast != nil || ui.nusyReply != nil' in tick, 'mirror, notice and reply hide the requests')
check('ActivityBrowse.rows(listed, rows: rows, page: $0' in tick, 'browsing pages present their own rows')
key = src[src.find('    private func answerByKey(_ reply: String) {'):]
key = key[:key.find('\n    }\n')]
check('tick()' in key and 'ApprovalTarget.target(controllers.map(\\.ui.approval)' in key, 'the keys tick first, then ask every screen')
check('activities.items.prefix' not in key, 'the keys no longer pick from the raw list')
check('HotKey(keyCode: kVK_Return, modifiers: controlKey | optionKey) { [weak self] in self?.answerByKey("allow") }' in src, '⌃⌥↩ still allows')
check('HotKey(keyCode: kVK_Delete, modifiers: controlKey | optionKey) { [weak self] in self?.answerByKey("deny") }' in src, '⌃⌥⌫ still denies')
check('if !want { ui.browse = nil }' in src, 'closing the notch ends browsing')
view = src[src.find('    private var activitySection: some View {'):src.find('    /// One page at a time, sliding sideways')]
check('ActivityBrowse.rows(all, rows: rows, page: $0, pinned: isRequest)' in view, 'the rows page around the request')
check('ui.browse = nil' in view and 'L("back")' in view, 'Back restores the usual rows')
check('if extra > 0 {' in view and 'seeAllActivities' in view, '+N shows with a request waiting too')
line = re.search(r'"seeAllActivities": \[(.*?)\],', src)
check(line is not None and all('"%s":' % l in line.group(1) for l in ['en', 'pt', 'es']), 'copy in en/pt/es: seeAllActivities')

swift = r'''
import Foundation
struct Activity: Equatable, Identifiable {
    enum State { case running, waiting, done, failed }
    struct Option: Equatable { var label: String }
    var id: String
    var state: State
    var question: String?
    var options: [Option]? = nil
    var started: Double = 0
    var isChoice: Bool { state == .waiting && !(options ?? []).isEmpty }
    var risky: Bool { state == .waiting && (question ?? "").hasPrefix("sudo") }
    var armDelay: TimeInterval { risky ? 1.5 : 0.6 }
}
''' + block + r'''
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); failures += 1 } }
func ask(_ id: String, _ q: String = "npm test", started: Double) -> Activity { Activity(id: id, state: .waiting, question: q, started: started) }
func run(_ id: String, started: Double) -> Activity { Activity(id: id, state: .running, started: started) }
/// Activities.reload's order: waiting first, then by start.
func sorted(_ a: [Activity]) -> [Activity] {
    func rank(_ x: Activity) -> Int { x.state == .waiting ? 0 : x.state == .running ? 1 : 2 }
    return a.sorted { (rank($0), $0.started) < (rank($1), $1.started) }
}
let t0 = Date(timeIntervalSince1970: 1_000_000)
func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

/// One screen's notch, as NotchController.tick sees it.
final class Notch {
    var expanded = false
    var held: [String]?
    var heldAsked: Set<String> = []
    var paged = false
    var page = "activities"
    var mirror = false
    var browse: Int?
    var panel = ApprovalTarget.Panel()
    /// The pointer comes into the open notch: hold what is listed.
    func hold(_ items: [Activity]) {
        held = items.map(\.id)
        heldAsked = Set(items.filter { $0.state == .waiting }.map(ApprovalTarget.key))
    }
    func close() { expanded = false; held = nil; heldAsked = []; browse = nil }
    @discardableResult func present(_ items: [Activity], now: Date) -> [String] {
        let isHeld = held != nil
        let listed = ApprovalTarget.listed(held: held, items: items)
        let question = listed.first { $0.isChoice && (!isHeld || heldAsked.contains(ApprovalTarget.key($0))) }
        let rows = min(listed.count, 3)
        let rowsOnScreen = question == nil && (!paged || page == "activities")
        let inPlace = rowsOnScreen ? Set(listed.prefix(rows).map(\.id)) : []
        let incoming = ApprovalTarget.incoming(held: held, heldAsked: heldAsked, items: items, inPlace: inPlace)
        let shownRows = browse.map { ActivityBrowse.rows(listed, rows: rows, page: $0, pinned: { $0.state == .waiting }).compactMap { $0 } }
            ?? Array(listed.prefix(rows))
        let order = ApprovalTarget.presented(expanded: expanded, hidden: mirror, rowsOnScreen: rowsOnScreen,
                                             rows: shownRows, incoming: incoming, closedTop: items.first)
        ApprovalTarget.track(&panel, expanded: expanded, order: order, now: now)
        return order
    }
}
func target(_ notches: [Notch], _ items: [Activity], _ now: Date) -> Activity? {
    // answerByKey ticks every screen first, then asks.
    notches.forEach { $0.present(items, now: now) }
    return ApprovalTarget.target(notches.map(\.panel), items: items, now: now)
}

// 1. The decisive case: A on screen, the pointer on its row, B arrives while the rows are held.
do {
    let a = ask("claude-A", started: 50)
    let n = Notch()
    var items = [a]
    n.expanded = true
    n.present(items, now: at(0))
    n.hold(items)                                   // pointer over A's row
    check(target([n], items, at(0.3)) == nil, "A not armed before its delay")
    check(target([n], items, at(0.7))?.id == "claude-A", "A answered once armed")
    // B's agent started earlier, so the raw list puts B first.
    let b = ask("codex-B", "rm build", started: 10)
    items = sorted([a, b])
    check(items.first?.id == "codex-B", "setup: B sorts ahead of A in Activities.items")
    let oldRule = items.prefix(3).first { $0.state == .waiting && !$0.isChoice }
    check(oldRule?.id == "codex-B", "setup: the old rule would have answered B")
    let order = n.present(items, now: at(1))
    check(order == [ApprovalTarget.key(a), ApprovalTarget.key(b)], "A stays first, B waits in the cards below")
    for s in [1.0, 1.01, 1.5, 3, 30] {
        let t = target([n], items, at(s))
        check(t?.id == "claude-A", "key answers A, never B (t=\(s))")
    }
    // A disappears (answered in the terminal): B moves up, and isn't answered by a key meant for A.
    items = [b]
    check(target([n], items, at(31)) == nil, "B just became first: the key does nothing")
    check(target([n], items, at(31.3)) == nil, "still not armed")
    check(target([n], items, at(31.7))?.id == "codex-B", "B answered once it has been first for its delay")
}

// 2. Switching to the Files tab: the request isn't presented there; coming back re-arms it.
do {
    let a = ask("claude-A", started: 1)
    let items = [a, run("build", started: 2)]
    let n = Notch()
    n.expanded = true; n.paged = true
    n.present(items, now: at(0)); n.hold(items)
    check(target([n], items, at(1))?.id == "claude-A", "on the agents page, A is answered")
    n.page = "shelf"
    check(target([n], items, at(2)) == nil, "on Files, nothing is answered")
    check(target([n], items, at(9)) == nil, "...however long it stays there")
    n.page = "activities"
    check(target([n], items, at(10)) == nil, "back on the agents page: not armed yet")
    check(target([n], items, at(10.7))?.id == "claude-A", "armed again after its delay")
}

// 3. A multiple-choice question takes the notch: no allow/deny is presented behind it.
do {
    let q = Activity(id: "claude-Q", state: .waiting, question: "Which?", options: [.init(label: "x")], started: 1)
    let a = ask("codex-A", started: 2)
    let items = [q, a]
    let n = Notch(); n.expanded = true
    n.present(items, now: at(0))
    check(target([n], items, at(5)) == nil, "question up: the keys answer nothing")
    let closed = Notch()
    closed.present(items, now: at(0))
    check(target([closed], items, at(5)) == nil, "closed on a question: nothing either")
}

// 4. Two screens.
do {
    let a = ask("claude-A", started: 50)
    let b = ask("codex-B", started: 10)
    let one = Notch(), two = Notch()
    one.expanded = true; two.expanded = true
    var items = [a]
    one.present(items, now: at(0)); one.hold(items)
    two.present(items, now: at(0))
    check(target([one, two], items, at(1))?.id == "claude-A", "both screens show A: answered")
    items = sorted([a, b])                       // B arrives: held screen keeps A, the other shows B on top
    check(target([one, two], items, at(2)) == nil, "screens disagree (A here, B there): nothing answered")
    check(target([one, two], items, at(9)) == nil, "...and it stays pending")
    two.close()
    check(target([one, two], items, at(9.1))?.id == "claude-A", "the closed screen's badge doesn't count while one is open")
    one.close()
    check(target([one, two], items, at(10)) == nil, "both closed: B is the badge now, not armed yet")
    check(target([one, two], items, at(10.7))?.id == "codex-B", "both closed: the badge they agree on")
    two.expanded = true; two.mirror = true
    check(target([one, two], items, at(11)) == nil, "the mirror hides the rows")
}

// 5. A risky command keeps its longer delay.
do {
    let a = ask("claude-A", "sudo rm -rf /tmp/x", started: 1)
    let n = Notch(); n.expanded = true
    n.present([a], now: at(0))
    check(target([n], [a], at(1)) == nil, "risky: not armed at 1 s")
    check(target([n], [a], at(1.6))?.id == "claude-A", "risky: armed at 1.5 s")
}

// 6. Five activities and a request: the fifth can be seen without touching the request.
do {
    let a = ask("claude-A", started: 0)
    let others = (2...5).map { run("job-\($0)", started: Double($0)) }
    let all = [a] + others
    let pin: (Activity) -> Bool = { $0.state == .waiting }
    let page0 = ActivityBrowse.rows(all, rows: 3, page: 0, pinned: pin).map { $0?.id }
    check(page0 == ["claude-A", "job-2", "job-3"], "page 0 is the usual composition")
    check(ActivityBrowse.pageCount(all, rows: 3, pinned: pin) == 2, "two pages")
    let page1 = ActivityBrowse.rows(all, rows: 3, page: 1, pinned: pin).map { $0?.id }
    check(page1 == ["claude-A", "job-4", "job-5"], "page 1: the request in its place, the fifth in view")
    check(ActivityBrowse.remaining(all, rows: 3, page: 0, pinned: pin) == 2, "+2 after page 0")
    check(ActivityBrowse.remaining(all, rows: 3, page: 1, pinned: pin) == 0, "nothing after page 1")
    let n = Notch(); n.expanded = true
    n.present(all, now: at(0)); n.hold(all)
    n.browse = 1
    check(target([n], all, at(1))?.id == "claude-A", "browsing keeps A first and armed")
    n.browse = nil
    check(target([n], all, at(1.1))?.id == "claude-A", "Back: same composition, A still armed")
    // A request in the middle keeps its slot; the short last page leaves an empty slot.
    let mid = [run("r1", started: 0), ask("w", started: 1), run("r2", started: 2), run("r3", started: 3)]
    let p1 = ActivityBrowse.rows(mid, rows: 3, page: 1, pinned: pin).map { $0?.id }
    check(p1 == ["r3", "w", nil], "a request in the second row stays in the second row")
    // Requests in every row: the pages go through everything.
    let busy = (1...4).map { ask("w\($0)", started: Double($0)) }
    check(ActivityBrowse.rows(busy, rows: 3, page: 1, pinned: pin).map { $0?.id } == ["w4", nil, nil], "all rows requests: plain pages")
    check(ActivityBrowse.rows(Array(all.prefix(2)), rows: 2, page: 0, pinned: pin).count == 2, "fits: no paging")
}

if failures > 0 { exit(1) }
print("PASS: the keys answer only the request presented, on every screen and page")
'''

with tempfile.TemporaryDirectory(prefix='approval-') as tmp:
    p = Path(tmp) / 'main.swift'
    p.write_text(swift)
    exe = Path(tmp) / 't'
    r = subprocess.run(['swiftc', '-swift-version', '5', str(p), '-o', str(exe)])
    if r.returncode != 0:
        failures += 1
    else:
        failures += subprocess.run([str(exe)]).returncode != 0

sys.exit(1 if failures else 0)
