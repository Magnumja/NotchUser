import AppKit
import EventKit
import SwiftUI

/// Reminders and the calendar, with macOS's own store. What's in them is read here, shown in the bubble and
/// goes nowhere else: never into a conversation with a model.
enum NusyAgenda {
    private static let store = EKEventStore()
    /// The last thing added, for the Undo button. An identifier, never a copy.
    private static var added: (id: String, event: Bool, date: Date)?
    /// The last reminder checked off, for the same Undo button.
    private static var finished: String?
    private static var latest = UUID()

    /// When the agenda was last read, so "e amanhã?" right after it means that day's agenda. Only for three minutes.
    private(set) static var readAt: Date?
    static func following(_ input: String) -> NotchCommand? {
        guard let readAt, Date().timeIntervalSince(readAt) < 180, let intent = NusyAgendaIntent.follow(input) else { return nil }
        return command(for: intent)
    }

    static func register() { NusyAI.keepsOut = { NusyAgendaIntent.parse(NusyCommandIntent.prepared($0)) != nil } }

    static func command(for intent: NusyAgendaIntent) -> NotchCommand {
        switch intent {
        case .remind(let title, let when):
            let shown = title.isEmpty ? L("agendaReminder") : title
            return later(L("agendaRemind", shown + (when.map { " · " + spoken($0) } ?? "")), icon: "bell.badge", needs: .reminder) {
                do {
                    try add(reminder: shown, when: when)
                    return (.init(icon: "bell.badge", title: shown, detail: when.map { L("agendaRemindAt", spoken($0)) } ?? L("agendaRemindKept"), ok: true), true)
                } catch { return (.init(icon: "bell.badge", title: L("agendaFailed"), detail: nil, ok: false), false) }
            }
        case .confirmRemind(let title, let when):
            let question = L("agendaConfirmRemind", title + (when.map { " · " + spoken($0) } ?? ""))
            return NotchCommand(title: L("agendaReminder"), icon: "bell.badge", answers: true) {
                // After the question is on screen: nothing is made until the button is pressed.
                DispatchQueue.main.async {
                    guard NusyBubble.shared.isPresented, NusyBubble.shared.displayedText == question else { return }
                    NusyBubble.shared.offer([
                        NusyAction(kind: .confirm, title: L("agendaCreateReminder")) { CommandBar.shared.perform(command(for: .remind(title, when))) },
                        NusyAction(kind: .cancel, title: L("actCancel")) { NusyBubble.shared.dismiss("button") }], wait: 15)
                }
                return .init(icon: "bell.badge", title: question, detail: nil, ok: true)
            }
        case .event(let title, let when):
            return later(L("agendaEvent", title + " · " + spoken(when)), icon: "calendar.badge.plus", needs: .event) {
                do {
                    try add(event: title, when: when)
                    return (.init(icon: "calendar.badge.plus", title: title, detail: L("agendaEventAt", spoken(when)), ok: true), true)
                } catch { return (.init(icon: "calendar", title: L("agendaFailed"), detail: nil, ok: false), false) }
            }
        case .agenda(let from, let to):
            return later(L("agendaRead"), icon: "calendar", needs: .event) { readAt = Date(); return (day(from, to), false) }
        case .next:
            return later(L("agendaRead"), icon: "calendar", needs: .event) {
                readAt = Date()
                let now = Date()
                let e = events(now, now.addingTimeInterval(30 * 86400)).first { !$0.isAllDay && $0.startDate > now }
                guard let e else { return (.init(icon: "calendar", title: L("agendaNoNext"), detail: nil, ok: true), false) }
                return (.init(icon: "calendar", title: e.title ?? "", detail: spoken(.init(date: e.startDate, hasTime: true)), ok: true), false)
            }
        case .join:
            return NotchCommand(title: L("cmd.joinCall"), icon: "video", answers: true, completionIsDeferred: true) {
                begin("video", .event) { done in
                    guard let c = call(at: Date()), let url = c.link else {
                        return done(.init(icon: "video", title: L("agendaNoCall"), detail: nil, ok: false), false)
                    }
                    // An invitation you haven't answered may come from a stranger: seen first, opened only by the button.
                    if c.unanswered {
                        let title = L("joinUnanswered"), detail = ["“" + MeetingLink.plain(c.title, max: 60) + "”", c.from.map { L("joinFrom", $0) }, L("joinOpens", url.host ?? "")].compactMap { $0 }.joined(separator: "\n")
                        done(.init(icon: "video", title: title, detail: detail, ok: true), false)
                        guard NusyBubble.shared.isPresented, NusyBubble.shared.displayedText == title + "\n" + detail else { return }
                        return NusyBubble.shared.offer([
                            NusyAction(kind: .confirm, title: L("joinCall")) { UpcomingEvent.open(url); NusyBubble.shared.dismiss("button") },
                            NusyAction(kind: .cancel, title: L("actCancel")) { NusyBubble.shared.dismiss("button") }], wait: 20)
                    }
                    guard UpcomingEvent.open(url) else { return done(.init(icon: "video", title: L("agendaNoCall"), detail: nil, ok: false), false) }
                    done(.init(icon: "video.fill", title: L("joiningCall"), detail: c.title, ok: true), false)
                }
            }
        case .cancelEvent(let which): return change(which, nil)
        case .moveEvent(let which, let move?): return change(which, move)
        case .moveEvent(_, nil):
            return NotchCommand(title: L("agendaChange"), icon: "calendar", answers: true) { .init(icon: "calendar", title: L("agendaMoveWhen"), detail: nil, ok: false) }
        case .complete(let name):
            return NotchCommand(title: L("agendaReminders"), icon: "checkmark.circle", answers: true, completionIsDeferred: true) {
                begin("checkmark.circle", .reminder) { done in
                    store.fetchReminders(matching: store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)) { list in
                        let all = list ?? []
                        let found = NusyAgendaIntent.pick(name, among: all.map { $0.title ?? "" }).map { all[$0] }
                        DispatchQueue.main.async {
                            guard found.count == 1, let r = found.first else {
                                let lines = found.prefix(4).map { "• " + String(($0.title ?? "").prefix(60)) }
                                return done(.init(icon: "checklist", title: found.isEmpty ? L("agendaNoSuchReminder", name) : L("agendaWhichReminder"),
                                                  detail: lines.isEmpty ? nil : lines.joined(separator: "\n"), ok: false), false)
                            }
                            r.isCompleted = true
                            do {
                                try store.save(r, commit: true)
                                added = nil; finished = r.calendarItemIdentifier
                                done(.init(icon: "checkmark.circle.fill", title: L("agendaCompleted"), detail: r.title, ok: true), true)
                            } catch { done(.init(icon: "checklist", title: L("agendaFailed"), detail: nil, ok: false), false) }
                        }
                    }
                }
            }
        case .tooOften:
            return NotchCommand(title: L("agendaReminder"), icon: "bell.badge", answers: true) { .init(icon: "bell.badge", title: L("agendaTooOften"), detail: nil, ok: false) }
        case .reminders:
            return NotchCommand(title: L("agendaReminders"), icon: "checklist", answers: true, completionIsDeferred: true) {
                begin("checklist", .reminder) { done in
                    store.fetchReminders(matching: store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)) { list in
                        let all = (list ?? []).sorted { (due($0) ?? .distantFuture) < (due($1) ?? .distantFuture) }
                        let lines = all.prefix(6).map { r in "• " + String((r.title ?? "").prefix(60)) + (due(r).map { " · " + spoken(.init(date: $0, hasTime: r.dueDateComponents?.hour != nil)) } ?? "") }
                        let toast = NotchState.Toast(icon: "checklist", title: all.isEmpty ? L("agendaNoReminders") : L("agendaRemindersTitle", all.count),
                                                     detail: lines.isEmpty ? nil : lines.joined(separator: "\n") + (all.count > 6 ? "\n…" : ""), ok: true)
                        DispatchQueue.main.async { done(toast, false) }
                    }
                }
            }
        }
    }

    // MARK: Cancelling and moving an event

    /// Found, then asked about: nothing changes until the button is pressed, and it can be taken back.
    private static func change(_ which: NusyAgendaIntent.Which, _ move: NusyAgendaIntent.Move?) -> NotchCommand {
        NotchCommand(title: L("agendaChange"), icon: "calendar", answers: true, completionIsDeferred: true) {
            begin("calendar", .event) { done in
                let now = Date()
                func say(_ title: String, _ detail: String? = nil, _ buttons: [NusyAction] = []) {
                    done(.init(icon: "calendar", title: title, detail: detail, ok: !buttons.isEmpty), false)
                    guard !buttons.isEmpty, NusyBubble.shared.isPresented, NusyBubble.shared.displayedText == title + (detail.map { "\n" + $0 } ?? "") else { return }
                    NusyBubble.shared.offer(buttons, wait: 20)
                }
                let found = named(which, now)
                guard let e = found.first else { return say(L("agendaNoSuchEvent")) }
                guard found.count == 1 else {
                    return say(L("agendaWhichEvent"), found.prefix(4).map { "• " + label($0) }.joined(separator: "\n") + (found.count > 4 ? "\n…" : ""))
                }
                // Others are in it, or it isn't yours to change: they could be told at once, with no taking it back.
                guard !e.hasAttendees, e.calendar?.allowsContentModifications == true else {
                    return say(L(e.hasAttendees ? "agendaHasGuests" : "agendaReadOnly"), label(e), [NusyAction(kind: .open, title: L("agendaOpenCalendar")) {
                        if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") { NSWorkspace.shared.openApplication(at: u, configuration: .init()) }
                        NusyBubble.shared.dismiss("button")
                    }])
                }
                let once = e.hasRecurrenceRules ? "\n" + L("agendaOnlyThis") : ""
                guard let move else {
                    return say(L("agendaCancelAsk"), label(e) + once, [
                        NusyAction(kind: .confirm, title: L("agendaCancelEvent")) { cancel(e) },
                        NusyAction(kind: .cancel, title: L("agendaKeep")) { NusyBubble.shared.dismiss("button") }])
                }
                guard let to = move.applied(to: e.startDate, now: now, calendar: .current) else { return say(L("agendaMovePast")) }
                guard to != e.startDate else { return say(L("agendaMoveSame"), label(e)) }
                say(L("agendaMoveAsk", e.title ?? ""), spoken(.init(date: e.startDate, hasTime: !e.isAllDay)) + " → " + spoken(.init(date: to, hasTime: !e.isAllDay)) + once, [
                    NusyAction(kind: .confirm, title: L("agendaMoveEvent")) { shift(e, to) },
                    NusyAction(kind: .cancel, title: L("agendaKeep")) { NusyBubble.shared.dismiss("button") }])
            }
        }
    }
    private static func label(_ e: EKEvent) -> String { String((e.title ?? "").prefix(60)) + " · " + spoken(.init(date: e.startDate, hasTime: !e.isAllDay)) }
    /// The events it could be, in the next two months or on the day that was said. Of a repeating one, only its next time.
    private static func named(_ w: NusyAgendaIntent.Which, _ now: Date) -> [EKEvent] {
        let c = Calendar.current
        let from = max(now, w.day ?? now), to = w.day.flatMap { c.date(byAdding: .day, value: 1, to: $0) } ?? now.addingTimeInterval(60 * 86400)
        guard to > from else { return [] }
        let near = events(from, to).filter { w.fits($0.startDate, calendar: c) && (w.minutes == nil || !$0.isAllDay) }.sorted { $0.startDate < $1.startDate }
        var series = Set<String>()
        return NusyAgendaIntent.choose(w.name, among: near.map { $0.title ?? "" }).map { near[$0] }.filter { series.insert($0.calendarItemIdentifier).inserted }
    }
    /// The result, with Undo when it worked.
    private static func changed(_ ok: Bool, _ title: String, _ e: EKEvent, undo: @escaping () -> Bool) {
        refreshUpcoming()
        let text = ok ? title + "\n" + label(e) : L("agendaFailed")
        NusyBubble.shared.done(text, linger: NusyBubble.reading(text), expression: ok ? .happy : .confused)
        guard ok else { return }
        NusyBubble.shared.offer([NusyAction(kind: .undo, title: L("actUndo")) {
            let back = undo()
            refreshUpcoming()
            NusyBubble.shared.done(L(back ? "agendaUndone" : "agendaFailed"), linger: 4, expression: back ? .happy : .confused)
        }], wait: 15)
    }
    private static func cancel(_ e: EKEvent) {
        // Changed or gone since it was asked about: `refresh` says so.
        guard e.refresh() else { return changed(false, "", e) { false } }
        let copy = duplicate(e)
        let ok = (try? store.remove(e, span: .thisEvent, commit: true)) != nil
        changed(ok, L("agendaCancelled"), copy) { (try? store.save(copy, span: .thisEvent, commit: true)) != nil }
    }
    private static func shift(_ e: EKEvent, _ to: Date) {
        guard e.refresh() else { return changed(false, "", e) { false } }
        let start: Date = e.startDate, end: Date = e.endDate
        func put(_ s: Date) -> Bool {
            e.startDate = s; e.endDate = s.addingTimeInterval(end.timeIntervalSince(start))
            if (try? store.save(e, span: .thisEvent, commit: true)) != nil { return true }
            e.rollback()
            return false
        }
        changed(put(to), L("agendaMoved"), e) { put(start) }
    }
    /// What Undo puts back: macOS can't bring a removed event back, so it's made again, the same. Not saved until then.
    private static func duplicate(_ e: EKEvent) -> EKEvent {
        let n = EKEvent(eventStore: store)
        n.calendar = e.calendar; n.title = e.title
        n.isAllDay = e.isAllDay; n.timeZone = e.timeZone
        n.startDate = e.startDate; n.endDate = e.endDate
        n.location = e.location; n.structuredLocation = e.structuredLocation.map { $0.copy() as! EKStructuredLocation }
        n.notes = e.notes; n.url = e.url; n.availability = e.availability
        n.alarms = e.alarms?.map { $0.copy() as! EKAlarm }
        return n
    }

    // MARK: Asking macOS, doing it, saying it

    static func allowed(_ type: EKEntityType) -> Bool { EKEventStore.authorizationStatus(for: type) == .fullAccess }
    static func ask(_ type: EKEntityType, _ done: @escaping (Bool) -> Void) {
        // Opened before the permission, the store would still show itself empty.
        let end: (Bool, Error?) -> Void = { ok, _ in DispatchQueue.main.async { if ok { store.reset() }; done(ok) } }
        if type == .reminder { store.requestFullAccessToReminders(completion: end) } else { store.requestFullAccessToEvents(completion: end) }
    }
    private static func later(_ title: String, icon: String, needs: EKEntityType, _ work: @escaping () -> (NotchState.Toast, Bool)) -> NotchCommand {
        NotchCommand(title: title, icon: icon, answers: true, completionIsDeferred: true) {
            begin(icon, needs) { done in let r = work(); done(r.0, r.1) }
        }
    }
    /// macOS may be asking for permission meanwhile: what was asked for is still done, and said if its reply is still the one shown.
    private static func begin(_ icon: String, _ type: EKEntityType, _ work: @escaping (@escaping (NotchState.Toast, Bool) -> Void) -> Void) -> NotchState.Toast {
        let id = UUID(), starting = L("agendaLooking")
        latest = id
        DispatchQueue.main.async {
            let shown = NusyBubble.shared.isPresented && NusyBubble.shared.displayedText == starting
            let ticket = NusyBubble.shared.presentationToken
            func say(_ t: NotchState.Toast, _ undo: Bool, _ buttons: [NusyAction] = []) {
                guard id == latest, shown, NusyBubble.shared.isPresented, ticket == NusyBubble.shared.presentationToken else { return }
                let text = t.detail.map { t.title + "\n" + $0 } ?? t.title
                NusyBubble.shared.done(text, linger: NusyBubble.reading(text), expression: t.ok ? .answering : .confused)
                let all = buttons + (undo ? [undoButton] : [])
                if !all.isEmpty { NusyBubble.shared.offer(all, wait: 10) }
            }
            func go() { work { t, undo in say(t, undo) } }
            if allowed(type) { return go() }
            ask(type) { ok in
                if ok { return go() }
                let pane = type == .reminder ? "Privacy_Reminders" : "Privacy_Calendars"
                say(.init(icon: icon, title: L(type == .reminder ? "agendaNeedsReminders" : "agendaNeedsCalendar"), detail: nil, ok: false), false,
                    [NusyAction(kind: .open, title: L("openSettings")) { NusyPermissions.open(pane); NusyBubble.shared.dismiss("button") }])
            }
        }
        return .init(icon: icon, title: starting, detail: nil, ok: true)
    }

    // MARK: Adding and taking back

    private enum Problem: Error { case nowhere }
    static func add(reminder title: String, when: NusyAgendaIntent.When?) throws {
        guard let list = store.defaultCalendarForNewReminders() else { throw Problem.nowhere }
        let r = EKReminder(eventStore: store)
        r.title = title; r.calendar = list
        if let when {
            let units: Set<Calendar.Component> = when.hasTime ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day]
            r.dueDateComponents = Calendar.current.dateComponents(units, from: when.date)
            if when.hasTime { r.addAlarm(EKAlarm(absoluteDate: when.date)) }
            if let rule = rule(when.repeats) { r.addRecurrenceRule(rule) }
        }
        try store.save(r, commit: true)
        added = (r.calendarItemIdentifier, false, Date()); finished = nil
    }
    static func add(event title: String, when: NusyAgendaIntent.When) throws {
        guard let calendar = store.defaultCalendarForNewEvents else { throw Problem.nowhere }
        let e = EKEvent(eventStore: store)
        e.title = title; e.calendar = calendar
        e.startDate = when.date
        e.isAllDay = !when.hasTime
        e.endDate = when.hasTime ? when.ends ?? when.date.addingTimeInterval(3600) : when.date
        if when.hasTime { e.addAlarm(EKAlarm(relativeOffset: -900)) }
        if let rule = rule(when.repeats) { e.addRecurrenceRule(rule) }
        try store.save(e, span: .thisEvent, commit: true)
        added = (e.calendarItemIdentifier, true, Date()); finished = nil
    }
    private static func rule(_ r: NusyAgendaIntent.Repeat?) -> EKRecurrenceRule? {
        switch r {
        case nil: return nil
        case .days(let n): return EKRecurrenceRule(recurrenceWith: .daily, interval: n, end: nil)
        case .weeks(let n): return EKRecurrenceRule(recurrenceWith: .weekly, interval: n, end: nil)
        case .months(let n): return EKRecurrenceRule(recurrenceWith: .monthly, interval: n, end: nil)
        case .workdays:
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: [.monday, .tuesday, .wednesday, .thursday, .friday].map { EKRecurrenceDayOfWeek($0) },
                                    daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil)
        }
    }
    private static var undoButton: NusyAction { NusyAction(kind: .undo, title: L("actUndo"), run: undo) }
    private static func undo() {
        // A reminder just checked off goes back on the list.
        if let id = finished {
            finished = nil
            let r = store.calendarItem(withIdentifier: id) as? EKReminder
            r?.isCompleted = false
            let ok = r != nil && (try? store.save(r!, commit: true)) != nil
            NusyBubble.shared.done(L(ok ? "agendaUndone" : "agendaFailed"), linger: 4, expression: ok ? .happy : .confused)
            return
        }
        guard let a = added, let item = store.calendarItem(withIdentifier: a.id) else { NusyBubble.shared.dismiss("button"); return }
        added = nil
        let ok: Bool
        if let e = item as? EKEvent { ok = (try? store.remove(e, span: e.hasRecurrenceRules ? .futureEvents : .thisEvent, commit: true)) != nil }
        else if let r = item as? EKReminder { ok = (try? store.remove(r, commit: true)) != nil }
        else { ok = false }
        NusyBubble.shared.done(L(ok ? "agendaUndone" : "agendaFailed"), linger: 4, expression: ok ? .happy : .confused)
    }
    /// After a model's answer that added one.
    static func offerUndo() {
        if let a = added, Date().timeIntervalSince(a.date) < 4 { NusyBubble.shared.offer([undoButton], wait: 10) }
    }
    /// For a cloud model's tool, only when a reminder was asked for. Says what was really kept.
    static func fromModel(title: String, when: String, asked: String) async -> String {
        let title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        guard asked.range(of: #"lembr|avis|anota|remind|recu[eé]rda"#, options: [.regularExpression, .caseInsensitive]) != nil, !title.isEmpty else { return "The user didn't ask for a reminder." }
        var moment: NusyAgendaIntent.When?
        if !when.isEmpty {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = when.count > 10 ? "yyyy-MM-dd'T'HH:mm" : "yyyy-MM-dd"
            guard let d = f.date(from: String(when.prefix(16))), d > (when.count > 10 ? Date().addingTimeInterval(-60) : Calendar.current.startOfDay(for: Date()).addingTimeInterval(-1)) else { return "That moment isn't valid or has passed. Use YYYY-MM-DDTHH:MM." }
            moment = .init(date: d, hasTime: when.count > 10)
        }
        let ok = await withCheckedContinuation { c in DispatchQueue.main.async { allowed(.reminder) ? c.resume(returning: true) : ask(.reminder) { c.resume(returning: $0) } } }
        guard ok else { return "macOS didn't allow reminders. The user can allow them in System Settings, Privacy, Reminders." }
        let at = moment
        return await MainActor.run { (try? add(reminder: title, when: at)) != nil ? "Kept: \(title)" + (at.map { ", " + spoken($0) } ?? ", with no time") : "It couldn't be saved." }
    }

    // MARK: The next event, in the notch

    private static var watch: Timer?
    private static var announced: [String: Date] = [:]
    /// Once a minute: an event starting in the next ten minutes is shown once. Nothing is asked for, nothing kept.
    static func watchNextEvent(_ show: @escaping (NotchState.Toast) -> Void) {
        watch?.invalidate()
        let t = Timer(timeInterval: 60, repeats: true) { _ in
            if refreshUpcoming(), let e = nextEvent(at: Date()) { show(e) }
        }
        t.tolerance = 15
        RunLoop.main.add(t, forMode: .common)
        watch = t
        // Already right at launch, and as soon as an event is moved or cancelled, not a minute later.
        refreshUpcoming()
        if changes == nil {
            changes = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in refreshUpcoming() }
        }
    }
    private static var changes: NSObjectProtocol?
    @discardableResult private static func refreshUpcoming() -> Bool {
        guard Settings.shared.nextEventEnabled, allowed(.event) else { UpcomingEvent.shared.set(nil, call: nil); return false }
        let now = Date()
        UpcomingEvent.shared.set(soonest(at: now), call: call(at: now))
        return true
    }
    static func nextEvent(at now: Date) -> NotchState.Toast? {
        announced = announced.filter { $0.value > now.addingTimeInterval(-3600) }
        guard let e = events(now.addingTimeInterval(-60), now.addingTimeInterval(10.5 * 60))
                .first(where: { !$0.isAllDay && $0.startDate > now.addingTimeInterval(-60) && announced[key($0)] == nil }) else { return nil }
        announced[key(e)] = e.startDate
        let minutes = Int((e.startDate.timeIntervalSince(now) / 60).rounded())
        let at = DateFormatter.localizedString(from: e.startDate, dateStyle: .none, timeStyle: .short)
        return .init(icon: "calendar", title: e.title ?? L("agendaRead"), detail: minutes >= 1 ? L("nextEventIn", minutes, at) : L("nextEventNow", at), ok: true,
                     tint: e.calendar?.color.map { Color(nsColor: $0) }, link: link(e))
    }
    /// The timed event starting in the next ten minutes, for the countdown in the closed notch.
    static func soonest(at now: Date) -> UpcomingEvent.Soon? {
        guard let e = events(now, now.addingTimeInterval(10.5 * 60)).first(where: { !$0.isAllDay && $0.startDate > now }) else { return nil }
        return soon(e)
    }
    /// The call that is on now or starts within a quarter of an hour: joining late is still joining.
    static func call(at now: Date) -> UpcomingEvent.Soon? {
        let calls = events(now, now.addingTimeInterval(15 * 60)).filter { !$0.isAllDay && link($0) != nil }
        let invited = Set(calls.indices.filter { unanswered(calls[$0]) })
        return MeetingLink.pick(calls.map { ($0.startDate, $0.endDate) }, invited: invited, now: now).map { soon(calls[$0]) }
    }
    private static func soon(_ e: EKEvent) -> UpcomingEvent.Soon {
        .init(id: key(e), title: e.title ?? L("agendaRead"), start: e.startDate, end: e.endDate,
              color: e.calendar?.color.map { Color(nsColor: $0) }, link: link(e),
              unanswered: unanswered(e), from: e.organizer.flatMap(sender))
    }
    /// The address, not the name: the name is whatever the sender typed.
    private static func sender(_ p: EKParticipant) -> String? {
        let url = p.url.absoluteString
        let address = url.lowercased().hasPrefix("mailto:") ? String(url.dropFirst(7)) : p.name ?? ""
        let line = MeetingLink.plain(address.removingPercentEncoding ?? address, max: 60)
        return line.isEmpty ? nil : line
    }
    /// Someone else's event that you haven't said yes or maybe to.
    private static func unanswered(_ e: EKEvent) -> Bool {
        guard let organizer = e.organizer, !organizer.isCurrentUser else { return false }
        return !(e.attendees?.contains { $0.isCurrentUser && [.accepted, .tentative].contains($0.participantStatus) } ?? false)
    }
    private static func link(_ e: EKEvent) -> URL? { MeetingLink.find(in: [e.url?.absoluteString, e.location, e.notes]) }
    /// A repeating event has one identifier for all its days: the start tells them apart.
    private static func key(_ e: EKEvent) -> String { (e.eventIdentifier ?? e.title ?? "") + "@" + String(Int(e.startDate.timeIntervalSince1970)) }

    // MARK: Reading

    private static func due(_ r: EKReminder) -> Date? { r.dueDateComponents.flatMap { Calendar.current.date(from: $0) } }
    /// An invitation you said no to isn't on your agenda: no countdown to it, no call to join.
    private static func declined(_ e: EKEvent) -> Bool { e.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false }
    private static func events(_ from: Date, _ to: Date) -> [EKEvent] {
        store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: nil))
            .filter { $0.status != .canceled && !declined($0) }.sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
    }
    private static func day(_ from: Date, _ to: Date) -> NotchState.Toast {
        let many = to.timeIntervalSince(from) > 26 * 3600
        // The list of a week goes by its days; a day's, all-day first.
        let all = many ? events(from, to).sorted { $0.startDate < $1.startDate } : events(from, to)
        let when = many ? (from.timeIntervalSinceNow < 60 ? L("agendaWeek") : spoken(.init(date: from, hasTime: false)) + " – " + spoken(.init(date: to.addingTimeInterval(-43200), hasTime: false))) : spoken(.init(date: from, hasTime: false))
        guard !all.isEmpty else { return .init(icon: "calendar", title: L("agendaFree", when), detail: nil, ok: true) }
        let time = DateFormatter(); time.locale = locale; time.timeStyle = .short; time.dateStyle = .none
        let lines = all.prefix(6).map { e -> String in
            let t = e.isAllDay ? L("agendaAllDay") : time.string(from: e.startDate)
            return "• " + (many ? spoken(.init(date: e.startDate, hasTime: false)) + ", " : "") + t + " · " + String((e.title ?? "").prefix(60))
        }
        return .init(icon: "calendar", title: L("agendaTitle", when, all.count), detail: lines.joined(separator: "\n") + (all.count > 6 ? "\n…" : ""), ok: true)
    }
    private static var locale: Locale {
        switch Settings.shared.resolved { case "pt": return Locale(identifier: "pt_BR"); case "es": return Locale(identifier: "es"); default: return Locale(identifier: "en_US") }
    }
    /// "hoje, 15:00", "sexta-feira, 27 de novembro".
    static func spoken(_ w: NusyAgendaIntent.When) -> String {
        let c = Calendar.current, time = DateFormatter(), dayF = DateFormatter()
        time.locale = locale; time.timeStyle = .short; time.dateStyle = .none
        dayF.locale = locale; dayF.setLocalizedDateFormatFromTemplate(c.isDate(w.date, equalTo: Date(), toGranularity: .year) ? "EEEdMMM" : "dMMMyyyy")
        let day = c.isDateInToday(w.date) ? L("agendaToday") : c.isDateInTomorrow(w.date) ? L("agendaTomorrow") : dayF.string(from: w.date)
        let base = w.hasTime ? day + ", " + time.string(from: w.date) + (w.ends.map { "–" + time.string(from: $0) } ?? "") : day
        switch w.repeats {
        case nil: return base
        case .days(1): return base + " · " + L("agendaEveryDay")
        case .weeks(1): return base + " · " + L("agendaEveryWeek")
        case .months(1): return base + " · " + L("agendaEveryMonth")
        case .workdays: return base + " · " + L("agendaWorkdays")
        case .days(let n): return base + " · " + L("agendaEveryDays", n)
        case .weeks(let n): return base + " · " + L("agendaEveryWeeks", n)
        case .months(let n): return base + " · " + L("agendaEveryMonths", n)
        }
    }
}

/// The next timed event, while it is ten minutes away or less: the closed notch counts down to it.
final class UpcomingEvent: ObservableObject {
    static let shared = UpcomingEvent()
    struct Soon: Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let color: Color?
        let link: URL?
        var unanswered = false
        var from: String?
    }
    @Published private(set) var soon: Soon?
    /// The call that can be joined, also after it began.
    private(set) var call: Soon?
    func set(_ s: Soon?, call: Soon?) {
        self.call = call
        guard soon != s else { return }
        soon = s
        // At its start the countdown goes, without waiting for the next check.
        if let s {
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, s.start.timeIntervalSinceNow)) { [weak self] in
                if self?.soon == s { self?.soon = nil }
            }
        }
    }
    func current(at now: Date) -> Soon? { soon.flatMap { $0.start > now ? $0 : nil } }
    func callNow(at now: Date) -> Soon? { call.flatMap { $0.end > now ? $0 : nil } }
    func join() { if let url = call?.link { Self.open(url) } }
    @discardableResult static func open(_ url: URL) -> Bool { MeetingLink.trusted(url) && NSWorkspace.shared.open(url) }
}
