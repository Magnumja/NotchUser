import AppKit
import CoreServices

/// Files by name, through Spotlight, onto the shelf. Nothing is opened, read, moved or sent.
enum NusyFiles {
    struct Found: Equatable { let path: String; let modified: Date?; let isFolder: Bool
        var name: String { (path as NSString).lastPathComponent }
        var folder: String { ((path as NSString).deletingLastPathComponent as NSString).abbreviatingWithTildeInPath }
    }
    private static var home: String { FileManager.default.homeDirectoryForCurrentUser.path }
    private static let queue = DispatchQueue(label: "nusy.files", qos: .userInitiated)
    private static var generation = UUID()

    private static let known: [String: FileManager.SearchPathDirectory] = [
        "downloads": .downloadsDirectory, "transferencias": .downloadsDirectory, "descargas": .downloadsDirectory,
        "documentos": .documentDirectory, "documents": .documentDirectory,
        "desktop": .desktopDirectory, "mesa": .desktopDirectory, "area de trabalho": .desktopDirectory, "escritorio": .desktopDirectory,
        "imagens": .picturesDirectory, "fotos": .picturesDirectory, "pictures": .picturesDirectory,
        "filmes": .moviesDirectory, "videos": .moviesDirectory, "movies": .moviesDirectory,
        "musicas": .musicDirectory, "musica": .musicDirectory, "music": .musicDirectory,
    ]
    private static func knownFolder(_ name: String) -> String? {
        (known[CommandReader.fold(name)] ?? NusyFileIntent.known(name).flatMap { known[$0] }).flatMap { FileManager.default.urls(for: $0, in: .userDomainMask).first?.path }
    }

    private static func size(_ path: String) -> Int64? {
        ((try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber)?.int64Value
    }
    private static func mdfind(_ query: String, in folder: String) -> [String] {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        p.arguments = ["-0", "-onlyin", folder, query]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let stop = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: stop)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit(); stop.cancel()
        return String(decoding: data, as: UTF8.self).split(separator: "\0").map(String.init)
    }

    /// Slow part, off the main thread. Dates and kinds come from Spotlight, so no folder has to be opened.
    /// From strict to loose, stopping as soon as something answers well.
    static func search(_ query: String, place: String?, folders: Bool = false, limit: Int = 8) -> [Found] {
        ranked(query, place: place, folders: folders, limit: limit).map(\.file)
    }
    static func ranked(_ query: String, place: String?, folders: Bool = false, limit: Int = 8) -> [(file: Found, score: Double)] {
        let match = NusyFileMatch(query)
        var root = home
        if let place, !place.isEmpty {
            if let k = knownFolder(place) { root = k }
            else if let f = search(place, place: nil, folders: true, limit: 1).first { root = f.path }
            else { return [] }
        }
        var scores: [String: Double] = [:]
        func add(_ paths: [String], folderCounts: Bool = false, flat: Double? = nil) {
            for p in paths.lazy.filter({ NusyFileIntent.allowed($0, home: home) }).prefix(4000) {
                let name = (p as NSString).lastPathComponent, parent = folderCounts ? ((p as NSString).deletingLastPathComponent as NSString).lastPathComponent : ""
                let s = match.score(name, folder: parent)
                // What a build leaves behind comes after what a person made.
                let built = s > 0 && p.range(of: #"/(?:target|build|dist|DerivedData|Pods|venv|site-packages|__pycache__|vendor|out)/"#, options: .regularExpression) != nil
                scores[p] = max(scores[p] ?? 0, s > 0 ? max(0.1, s - (built ? 3 : 0)) : flat ?? 0)
            }
        }
        func best() -> Double { scores.values.max() ?? 0 }
        if folders {
            if let q = match.folders { add(mdfind(q, in: root)) }
        } else {
            let files = " && kMDItemContentType != \"public.folder\""
            if let q = match.exact { add(mdfind("(" + q + ")" + files, in: root)) }
            if best() < 9, let q = match.loose { add(mdfind("(" + q + ")" + files, in: root)) }
            if best() < 9, let q = match.folders {
                // Its folder has the name: whatever it holds of that kind.
                let inside = mdfind(q, in: root).filter { NusyFileIntent.allowed($0, home: home) && NusyFileMatch(query).score(($0 as NSString).lastPathComponent + (match.only.first.map { "." + $0 } ?? "")) > 6 }.prefix(3)
                for f in inside { add(Array(mdfind(match.kind, in: f).prefix(300)), folderCounts: true) }
            }
            // Written inside the document (Spotlight's own index, nothing is opened).
            if best() < 5, let q = match.inside {
                // Documents only: code mentions everything.
                let kinds = !match.only.isEmpty ? match.only : !match.prefer.isEmpty ? match.prefer : NusyFileMatch.opens
                add(Array(mdfind("(" + q + ")" + files, in: root).filter { kinds.contains(($0 as NSString).pathExtension.lowercased()) }.prefix(200)), flat: 3)
            }
        }
        let top = scores.filter { $0.value > 0 }.sorted { $0.value > $1.value }.prefix(60)
        let dated: [(Found, Double)] = top.map { path, s in
            let item = MDItemCreate(nil, path as CFString)
            let date = item.flatMap { (MDItemCopyAttribute($0, kMDItemLastUsedDate) ?? MDItemCopyAttribute($0, kMDItemFSContentChangeDate)) as? Date }
            // Between two equally good, the one used lately.
            let days = date.map { Date().timeIntervalSince($0) / 86400 } ?? 9999
            return (Found(path: path, modified: date, isFolder: folders), s + (days < 7 ? 0.4 : days < 60 ? 0.2 : 0))
        }
        return dated.sorted { ($0.1, $0.0.modified ?? .distantPast) > ($1.1, $1.0.modified ?? .distantPast) }.prefix(limit).map { (file: $0.0, score: $0.1) }
    }

    /// Main thread: onto the shelf, as a reference to the file where it already is.
    @discardableResult
    static func bring(_ files: [Found]) -> Bool {
        guard let shelf = Shelf.current, !files.isEmpty else { return false }
        files.forEach { shelf.add(ShelfEntry(kind: .file, value: $0.path)) }
        return true
    }

    // MARK: Tidying a folder

    private static var pending: NusyTidy.Plan?
    /// Good matches that stayed behind last time, for "traz o outro".
    private static var leftOut: [Found] = []
    /// The last ten things done, newest last: each "desfaz" takes one back, or what was left of it.
    /// Saved as it always was (moves, made, date), so the history from before still reads.
    static let ledger = NusyTidy.Ledger(load: {
        guard let d = UserDefaults.standard.data(forKey: "nusyTidyUndo"), let all = try? JSONDecoder().decode([NusyTidy.Record].self, from: d) else { return [] }
        return all.filter { Date().timeIntervalSince($0.date) < 7 * 86400 }
    }, save: { UserDefaults.standard.set(try? JSONEncoder().encode($0), forKey: "nusyTidyUndo") })
    /// "Cancela": a plan that was waiting to be confirmed.
    static func forgetPending() { pending = nil }
    private static var ready: NusyTidy.Plan? { pending.flatMap { Date().timeIntervalSince($0.made) < NusyOrganizer.validFor ? $0 : nil } }
    /// "Confirma" and "desfaz" only mean this while there's something to confirm or undo.
    static func applies(_ intent: NusyFileIntent) -> Bool {
        switch intent {
        case .confirm: return ready != nil
        case .undo: return !ledger.isEmpty
        case .others: return !leftOut.isEmpty
        default: return true
        }
    }

    enum Prepared { case ready(NusyTidy.Plan), failed(String, String) }

    /// "Faculdade/LFA", "LFA dentro de Faculdade", "Documentos": where that is, existing or not. Off the main thread.
    static func resolve(_ spec: String, mustExist: Bool) -> String? {
        var text = spec
        // "LFA dentro de Faculdade" is Faculdade/LFA.
        if let r = text.range(of: #" (?:dentro d[aeo]s?|que (?:está|esta|fica) (?:em|na|no)|d[ae] pasta|inside) (?:a |o )?(?:pasta )?(?:d[aeo]s? )?"#, options: [.regularExpression, .caseInsensitive]) {
            text = String(text[r.upperBound...]) + "/" + String(text[..<r.lowerBound])
        }
        guard let parts = NusyTidy.parts(text) else { return nil }
        var path: String
        if let k = knownFolder(parts[0]) { path = k }
        else if let f = ranked(parts[0], place: nil, folders: true, limit: 1).first, f.score >= 7 { path = f.file.path }
        else if mustExist { return nil }
        else { path = (knownFolder("documentos") ?? home + "/Documents") + "/" + parts[0] }
        for p in parts.dropFirst() {
            // An existing one with that name, however it's written.
            let there = (try? FileManager.default.contentsOfDirectory(atPath: path))?.first { NusyFileMatch.fold($0) == NusyFileMatch.fold(p) }
            path += "/" + (there ?? p)
        }
        guard NusyTidy.allowed(path, home: home), !mustExist || FileManager.default.fileExists(atPath: path) else { return nil }
        return path
    }
    /// Inside a code project (moving things there would break it).
    private static func inProject(_ path: String) -> Bool {
        var p = path
        while p.hasPrefix(home + "/") {
            if let names = try? FileManager.default.contentsOfDirectory(atPath: p), NusyOrganizer.looksLikeProject(names) { return true }
            p = (p as NSString).deletingLastPathComponent
        }
        return false
    }

    /// Slow part, off the main thread. Moves nothing.
    static func prepare(_ name: String, by: [NusyTidy.Group] = [], deep: Bool = false) -> Prepared {
        guard let path = resolve(name, mustExist: true) ?? search(name, place: nil, folders: true, limit: 1).first?.path else { return .failed("filesNoFolder", name) }
        guard let entries = try? NusyOrganizer.read(path) else { return .failed("filesOrganizeDenied", name) }
        guard !NusyOrganizer.looksLikeProject(entries.map(\.name)), !inProject(path) else { return .failed("filesOrganizeProject", shown(path)) }
        let language = Settings.shared.resolved
        var plan = NusyTidy.organize(path, entries, by: by, language: language)
        if deep {
            // Each of its folders in order on its own; what's deeper, packages and projects stay as they are.
            for e in entries where !e.isFile && !e.name.hasPrefix(".") && (e.name as NSString).pathExtension.isEmpty {
                let sub = path + "/" + e.name
                guard NusyTidy.allowed(sub, home: home), let inner = try? NusyOrganizer.read(sub), !NusyOrganizer.looksLikeProject(inner.map(\.name)) else { continue }
                let p = NusyTidy.organize(sub, inner, by: by, language: language)
                plan.moves += p.moves
                if !p.moves.isEmpty { plan.counts.append((e.name, p.moves.count)) }
            }
            plan.moves = Array(plan.moves.prefix(NusyTidy.maxMoves))
        }
        plan.title = shown(path)
        return .ready(plan)
    }
    /// "Os pdfs de LFA", from a folder or from anywhere, to another.
    /// The files someone named or described, for moving or throwing away: or why not.
    private static func sources(_ what: String, from: String?, careful: Bool = false) -> (paths: [String]?, why: Prepared) {
        var sources: [String] = []
        let match = NusyFileMatch(what)
        if let from {
            guard let folder = resolve(from, mustExist: true) else { return (nil, .failed("filesNoFolder", from)) }
            guard !inProject(folder) else { return (nil, .failed("filesOrganizeProject", shown(folder))) }
            guard let entries = try? NusyOrganizer.read(folder) else { return (nil, .failed("filesOrganizeDenied", from)) }
            // In bulk, what has just arrived is left alone; asked for by its name, it's what was meant (never while still arriving).
            let named = !what.isEmpty && !match.isOnlyKind
            sources = NusyOrganizer.movable(entries, now: named ? .distantFuture : Date()).map(\.name).filter { n in
                let ext = (n as NSString).pathExtension.lowercased(), kinds = match.only.union(match.prefer)
                if what.isEmpty { return true }
                return match.isOnlyKind ? kinds.contains(ext) : match.score(n) >= 6
            }
            // A whole name is that file and no other ("contrato (1).pdf" isn't "contrato.pdf").
            let exact = sources.filter { NusyFileMatch.fold($0) == NusyFileMatch.fold(what) }
            if !exact.isEmpty { sources = exact }
            else if careful, named, sources.count > 1, what.range(of: #"\b\w{3,}s\b"#, options: .regularExpression) == nil {
                // Said of one: the one that answers best.
                sources = sources.max { match.score($0) < match.score($1) }.map { [$0] } ?? []
            }
            sources = sources.map { folder + "/" + $0 }
        } else {
            guard !match.isOnlyKind, !match.words.isEmpty else { return (nil, .failed("filesWhich", what)) }
            let found = ranked(what, place: nil, limit: 60)
            let best = found.first?.score ?? 0
            // Named in the plural ("os pdfs de…"), all the good ones; otherwise the clear one.
            let many = what.range(of: #"\b\w{3,}s\b"#, options: .regularExpression) != nil
            sources = (many ? found.filter { $0.score >= 8 } : found.prefix(1).filter { $0.score >= 6 }).map(\.file.path)
            if let exact = found.first(where: { NusyFileMatch.fold($0.file.name) == NusyFileMatch.fold(what) }) { sources = [exact.file.path] }
            if sources.isEmpty, best < 6, let f = ranked(what, place: nil, folders: true, limit: 1).first, f.score >= 8 { sources = [f.file.path] }
        }
        return (sources, .failed("filesNone", what.isEmpty ? (from ?? "") : what))
    }
    /// Named or described files, to the Trash. Files only, and never all of a folder.
    static func prepareTrash(_ what: String, from: String?) -> Prepared {
        let picked = sources(what, from: from, careful: true)
        guard var paths = picked.paths else { return picked.why }
        // "Os prints" are the screen's captures, not every picture.
        if NusyFileMatch.fold(what).range(of: #"\b(?:prints?|capturas?|screenshots?)\b"#, options: .regularExpression) != nil, NusyFileMatch(what).isOnlyKind {
            paths = paths.filter { NusyFileMatch.fold(($0 as NSString).lastPathComponent).range(of: #"^(?:captura de |screenshot|screen shot|print)"#, options: .regularExpression) != nil }
        }
        paths = paths.filter { p in
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: p, isDirectory: &isDir) && !isDir.boolValue && NusyTidy.allowed(p, home: home) && !inProject((p as NSString).deletingLastPathComponent)
        }
        guard !paths.isEmpty else { return .failed("filesNone", what) }
        guard paths.count <= NusyTidy.maxTrash else { return .failed("filesTrashMany", what) }
        var plan = NusyTidy.Plan()
        plan.title = what
        plan.trash = paths.map { ($0, nil) }
        plan.bytes = paths.compactMap(size).reduce(0, +)
        return .ready(plan)
    }
    static func prepareDuplicates(_ place: String) -> Prepared {
        guard let folder = resolve(place, mustExist: true) else { return .failed("filesNoFolder", place) }
        guard !inProject(folder) else { return .failed("filesOrganizeProject", shown(folder)) }
        guard (try? NusyOrganizer.read(folder)) != nil else { return .failed("filesOrganizeDenied", place) }
        let id = generation
        let found = NusyDuplicates.find(in: folder, home: home) { id != generation }
        var plan = NusyTidy.Plan()
        plan.title = shown(folder)
        plan.trash = found.copies.prefix(NusyTidy.maxTrash).map { ($0.path, $0.keeps) }
        plan.bytes = found.copies.prefix(NusyTidy.maxTrash).map(\.size).reduce(0, +)
        return .ready(plan)
    }
    static func prepareMove(_ what: String, from: String?, to: String) -> Prepared {
        guard let target = resolve(to, mustExist: false) else { return .failed("filesBadName", to) }
        guard !inProject(target) else { return .failed("filesOrganizeProject", shown(target)) }
        let picked = sources(what, from: from)
        guard var sources = picked.paths else { return picked.why }
        sources = sources.filter { NusyTidy.allowed($0, home: home) && !inProject(($0 as NSString).deletingLastPathComponent) && ($0 as NSString).deletingLastPathComponent != target }
        guard !sources.isEmpty else { return .failed("filesNone", what.isEmpty ? (from ?? "") : what) }
        var plan = NusyTidy.Plan()
        plan.title = short(target)
        if !FileManager.default.fileExists(atPath: target) { plan.makes = [target] }
        plan.moves = sources.prefix(NusyTidy.maxMoves).map { .init(from: $0, to: target + "/" + ($0 as NSString).lastPathComponent) }
        return .ready(plan)
    }
    static func prepareMove(paths: [String], to: String) -> Prepared {
        guard let target = resolve(to, mustExist: false) else { return .failed("filesBadName", to) }
        guard !inProject(target) else { return .failed("filesOrganizeProject", shown(target)) }
        let ok = paths.filter { p in
            NusyTidy.allowed(p, home: home) && !NusyTidy.isFixed(p, home: home) && FileManager.default.fileExists(atPath: p) && !target.hasPrefix(p + "/")
                && target != p && (p as NSString).deletingLastPathComponent != target && !inProject((p as NSString).deletingLastPathComponent)
        }
        guard !ok.isEmpty else { return .failed("filesNone", to) }
        var plan = NusyTidy.Plan()
        plan.title = short(target)
        if !FileManager.default.fileExists(atPath: target) { plan.makes = [target] }
        plan.moves = ok.prefix(NusyTidy.maxMoves).map { .init(from: $0, to: target + "/" + ($0 as NSString).lastPathComponent) }
        return .ready(plan)
    }
    static func prepareRename(_ what: String, to: String, folder: Bool) -> Prepared {
        guard let best = ranked(what, place: nil, folders: folder, limit: 2).first, best.score >= 7 else { return .failed(folder ? "filesNoFolder" : "filesNone", what) }
        return prepareRename(path: best.file.path, to: to)
    }
    static func prepareRename(path: String, to: String) -> Prepared {
        guard let clean = NusyTidy.name(to) else { return .failed("filesBadName", to) }
        let dir = (path as NSString).deletingLastPathComponent, ext = (path as NSString).pathExtension
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { return .failed("filesNone", (path as NSString).lastPathComponent) }
        guard !NusyTidy.isFixed(path, home: home), !inProject(dir), !(isDir.boolValue && !ext.isEmpty) else { return .failed("filesOrganizeProject", shown(path)) }
        // A file keeps its ending.
        let name = isDir.boolValue || ext.isEmpty || clean.lowercased().hasSuffix("." + ext.lowercased()) ? clean : clean + "." + ext
        let target = dir + "/" + name
        guard target != path else { return .failed("filesBadName", to) }
        if FileManager.default.fileExists(atPath: target), target.lowercased() != path.lowercased() { return .failed("filesTaken", name) }
        var plan = NusyTidy.Plan()
        plan.title = (path as NSString).lastPathComponent + " → " + name
        plan.moves = [.init(from: path, to: target)]
        return .ready(plan)
    }
    static func prepareCreate(_ names: [String], inside: String?, subs: [String]) -> Prepared {
        var base = (knownFolder("documentos") ?? home + "/Documents")
        if let inside {
            guard let b = resolve(inside, mustExist: false) else { return .failed("filesBadName", inside) }
            base = b
        }
        guard !inProject(base) else { return .failed("filesOrganizeProject", shown(base)) }
        var plan = NusyTidy.Plan()
        for n in names {
            guard let parts = NusyTidy.parts(n) else { return .failed("filesBadName", n) }
            let path = base + "/" + parts.joined(separator: "/")
            plan.makes.append(path)
            plan.makes += subs.map { path + "/" + $0 }
        }
        guard plan.makes.allSatisfy({ NusyTidy.allowed($0, home: home) }) else { return .failed("filesBadName", names.joined(separator: ", ")) }
        plan.makes = plan.makes.filter { !FileManager.default.fileExists(atPath: $0) }
        guard !plan.makes.isEmpty else { return .failed("filesTaken", names.joined(separator: ", ")) }
        plan.title = short(base)
        return .ready(plan)
    }
    static func short(_ path: String) -> String {
        let p = (path as NSString).abbreviatingWithTildeInPath.split(separator: "/").map(String.init)
        let inside = p.first == "~" ? Array(p.dropFirst()) : p
        // Enough of it to see where it really is.
        return inside.count > 3 ? "…/" + inside.suffix(3).joined(separator: "/") : inside.joined(separator: "/")
    }

    // MARK: Buttons under the answer

    private static func press(_ intent: NusyFileIntent) -> () -> Void { { if applies(intent) { CommandBar.shared.perform(command(for: intent)) } else { NusyBubble.shared.dismiss("button") } } }
    /// For what is waiting now: a plan to confirm, something just done, files left behind.
    static func offerButtons(undo: Bool = false) {
        if let plan = ready, Date().timeIntervalSince(plan.made) < 4 {
            NusyBubble.shared.offer([NusyAction(kind: .confirm, title: L("actConfirm"), run: press(.confirm)),
                                     NusyAction(kind: .cancel, title: L("actCancel")) { pending = nil; NusyBubble.shared.dismiss("button") }], wait: 30)
        } else if undo, !ledger.isEmpty {
            NusyBubble.shared.offer([NusyAction(kind: .undo, title: L("actUndo"), run: press(.undo))], wait: 10)
        }
    }

    /// Main thread: waits for "confirma". What it would do in words, or nil when there's nothing to do.
    static func offer(_ plan: NusyTidy.Plan) -> String? {
        guard !plan.isEmpty else { pending = nil; return nil }
        var p = plan
        p.made = Date()
        pending = p
        return describe(p)
    }
    static func describe(_ plan: NusyTidy.Plan) -> String {
        var lines: [String] = []
        if !plan.makes.isEmpty { lines.append(L("filesNewFolders", plan.makes.prefix(4).map(short).joined(separator: ", ") + (plan.makes.count > 4 ? "…" : ""))) }
        if !plan.trash.isEmpty {
            // Where each one is, when they're copies of something elsewhere.
            let names = plan.trash.prefix(5).map { t in
                String((t.path as NSString).lastPathComponent.prefix(38)) + (t.keeps == nil ? "" : " · " + String(shown((t.path as NSString).deletingLastPathComponent).prefix(20)))
            }
            lines.append(names.joined(separator: "\n") + (plan.trash.count > 5 ? "\n" + L("filesAndMore", plan.trash.count - 5).trimmingCharacters(in: .whitespaces) : ""))
        }
        if !plan.counts.isEmpty { lines.append(plan.counts.prefix(8).map { "\($0.group) \($0.count)" }.joined(separator: " · ") + (plan.counts.count > 8 ? " …" : "")) }
        else if !plan.moves.isEmpty {
            let names = plan.moves.prefix(4).map { ($0.from as NSString).lastPathComponent }
            lines.append(names.joined(separator: ", ") + (plan.moves.count > 4 ? L("filesAndMore", plan.moves.count - 4) : ""))
        }
        return lines.joined(separator: "\n")
    }
    private static func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
    private static func previewing(_ title: String, icon: String, starting: String, _ work: @escaping () -> Prepared, heading: @escaping (NusyTidy.Plan) -> String, nothing: @escaping (NusyTidy.Plan) -> String) -> NotchCommand {
        var prepared: Prepared = .failed("filesNoFolder", "")
        return deferred(title, icon: icon, starting: starting, linger: 14, buttons: .plan) { prepared = work(); return [] } finish: { _ in
            switch prepared {
            case .failed(let why, let about): return .init(icon: icon, title: L(why, about), detail: nil, ok: false)
            case .ready(let plan):
                guard let list = offer(plan) else { return .init(icon: icon, title: nothing(plan), detail: nil, ok: true) }
                return .init(icon: icon, title: heading(plan), detail: list + "\n" + L("filesOrganizeAsk"), ok: true)
            }
        }
    }
    /// Off the main thread. Kept for "desfaz" from here, even if the bubble was closed meanwhile.
    private static func carryOut(_ plan: NusyTidy.Plan) -> (done: [NusyOrganizer.Move], made: [String], failed: Int) {
        let r = NusyTidy.run(plan, home: home)
        if !r.done.isEmpty || !r.made.isEmpty { ledger.append(.init(moves: r.done, made: r.made, date: Date())) }
        return r
    }
    /// What came back and what is still waiting, and why.
    static func undoReport(_ outcome: NusyTidy.Ledger.Outcome) -> NotchState.Toast {
        let icon = "arrow.uturn.backward"
        guard case .done(let j, let u) = outcome else {
            return .init(icon: icon, title: L(outcome == .busy ? "filesUndoBusy" : "filesUndoNothing"), detail: nil, ok: false)
        }
        var lines: [String] = []
        if !u.pending.isEmpty { lines.append((u.pending.count == 1 ? L("filesUndoPending1") : L("filesUndoPending", u.pending.count))); lines += u.pending.prefix(4).map { "· " + short($0.from) } }
        if !u.kept.isEmpty { lines.append((u.kept.count == 1 ? L("filesUndoKept1") : L("filesUndoKept", u.kept.count))); lines += u.kept.prefix(4).map { "· " + short($0) } }
        if !u.missing.isEmpty { lines.append((u.missing.count == 1 ? L("filesUndoMissing1") : L("filesUndoMissing", u.missing.count))) }
        if !u.finished { lines.append(L("filesUndoAgain")) }
        let detail = lines.isEmpty ? nil : lines.joined(separator: "\n")
        if j.moves.isEmpty { return .init(icon: icon, title: L("filesUncreated", u.removed.count, j.made.count), detail: detail, ok: !u.removed.isEmpty) }
        // macOS may keep apps from taking things out of the Trash: there, "Put Back" does it.
        if u.restored.isEmpty, j.moves.first?.to.contains("/.Trash") == true { return .init(icon: "trash", title: L("filesTrashBack"), detail: detail, ok: false) }
        return .init(icon: icon, title: L("filesUndone", u.restored.count, j.moves.count), detail: detail, ok: !u.restored.isEmpty)
    }
    private static func shown(_ path: String) -> String { FileManager.default.displayName(atPath: path) }

    static func command(for intent: NusyFileIntent) -> NotchCommand {
        switch intent {
        case .organize(let name, let by, let deep):
            return previewing(L("filesOrganize", name), icon: "folder.badge.gearshape", starting: L("filesLooking", name)) { prepare(name, by: by, deep: deep) }
                heading: { L("filesOrganizePlan", $0.title, $0.moves.count) } nothing: { L("filesOrganizeNothing", $0.title) }
        case .move(let what, let from, let to):
            return previewing(L("filesMove", what.isEmpty ? (from ?? "") : what, to), icon: "folder", starting: L("filesLooking", what.isEmpty ? (from ?? "") : what)) { prepareMove(what, from: from, to: to) }
                heading: { L("filesMovePlan", $0.moves.count, $0.title) } nothing: { L("filesOrganizeNothing", $0.title) }
        case .rename(let what, let to, let folder):
            return previewing(L("filesRename", what, to), icon: "pencil", starting: L("filesLooking", what)) { prepareRename(what, to: to, folder: folder) }
                heading: { L("filesRenamePlan", $0.title) } nothing: { L("filesOrganizeNothing", $0.title) }
        case .create(let names, let inside, let subs):
            // Empty folders harm nothing: made at once, and "desfaz" takes them away.
            var prepared: Prepared = .failed("filesBadName", ""), made: [String] = []
            let list = names.joined(separator: ", ")
            return deferred(L("filesCreate", list), icon: "folder.badge.plus", starting: L("filesCreating", list), buttons: .done) {
                prepared = prepareCreate(names, inside: inside, subs: subs)
                if case .ready(let plan) = prepared { made = carryOut(plan).made }
                return []
            } finish: { _ in
                if case .failed(let why, let about) = prepared { return .init(icon: "folder", title: L(why, about), detail: nil, ok: false) }
                guard !made.isEmpty else { return .init(icon: "folder", title: L("filesOrganizeDenied", list), detail: nil, ok: false) }
                return .init(icon: "folder.badge.plus", title: L("filesCreated", made.count), detail: made.prefix(6).map(short).joined(separator: "\n") + "\n" + L("filesOrganizeUndoHint"), ok: true)
            }
        case .confirm:
            var result: (done: [NusyOrganizer.Move], made: [String], failed: Int) = ([], [], 0)
            let plan = ready
            return deferred(L("filesOrganizeDo"), icon: "folder.badge.gearshape", starting: L("filesOrganizing"), buttons: .done) {
                if let plan { result = carryOut(plan) }
                return []
            } finish: { _ in
                guard plan != nil, !result.done.isEmpty || !result.made.isEmpty else { return .init(icon: "folder", title: L("filesOrganizeFailed"), detail: nil, ok: false) }
                if plan?.trash.isEmpty == false {
                    return .init(icon: "trash", title: L("filesTrashed", result.done.count), detail: (result.failed > 0 ? L("filesTrashLeft", result.failed) + "\n" : "") + L("filesOrganizeUndoHint"), ok: true)
                }
                return .init(icon: "folder", title: result.done.isEmpty ? L("filesCreated", result.made.count) : L("filesOrganized", result.done.count),
                             detail: (result.failed > 0 ? L("filesOrganizeLeft", result.failed) + "\n" : "") + L("filesOrganizeUndoHint"), ok: true)
            } starts: { pending = nil }
        case .undo:
            // What it works on is chosen when it starts, not when it was asked: a second quick "desfaz"
            // waits its turn on the same queue and takes what the first one left. The record is settled
            // there too, so closing the bubble meanwhile loses nothing.
            var outcome = NusyTidy.Ledger.Outcome.nothing
            return deferred(L("filesUndo"), icon: "arrow.uturn.backward", starting: L("filesUndoing")) {
                outcome = ledger.undoLatest()
                return []
            } finish: { _ in undoReport(outcome) }
        case .duplicates(let place):
            return previewing(L("filesDuplicates", place), icon: "doc.on.doc", starting: L("filesLooking", place)) { prepareDuplicates(place) }
                heading: { L("filesDuplicatesPlan", $0.trash.count, bytes($0.bytes), $0.title) } nothing: { L("filesDuplicatesNone", $0.title) }
        case .trash(let what, let from):
            return previewing(L("filesTrash", what), icon: "trash", starting: L("filesLooking", what)) { prepareTrash(what, from: from) }
                heading: { L("filesTrashPlan", $0.trash.count, bytes($0.bytes)) } nothing: { L("filesNone", $0.title) }
        case .large(let place):
            return deferred(L("filesLarge"), icon: "internaldrive", starting: L("filesLooking", place ?? "Mac"), buttons: .others) {
                let root = place.flatMap { resolve($0, mustExist: true) } ?? home
                return mdfind("kMDItemFSSize > 200000000 && kMDItemContentType != \"public.folder\"", in: root)
                    .filter { NusyFileIntent.allowed($0, home: home) }
                    .compactMap { p in size(p).map { (p, $0) } }.sorted { $0.1 > $1.1 }.prefix(5).map { Found(path: $0.0, modified: nil, isFolder: false) }
            } finish: { found in
                guard !found.isEmpty else { return .init(icon: "internaldrive", title: L("filesLargeNone"), detail: nil, ok: true) }
                leftOut = found
                let lines = found.map { $0.name + " · " + ByteCountFormatter.string(fromByteCount: size($0.path) ?? 0, countStyle: .file) }
                return .init(icon: "internaldrive", title: L("filesLargeTitle"), detail: lines.joined(separator: "\n") + "\n" + L("filesInsideAsk"), ok: true)
            }
        case .list(let name):
            var text = "", total = 0
            return deferred(L("filesList", name), icon: "folder", starting: L("filesLooking", name)) {
                guard let path = resolve(name, mustExist: true), let entries = try? NusyOrganizer.read(path) else { return [] }
                let seen = entries.filter { !$0.name.hasPrefix(".") }
                let folders = seen.filter { !$0.isFile }.map(\.name).sorted()
                total = seen.count
                let files = NusyTidy.organize(path, seen.map { .init(name: $0.name, isFile: $0.isFile, modified: .distantPast) }, by: [.kind], language: Settings.shared.resolved)
                text = [folders.isEmpty ? "" : L("filesListFolders", folders.count, folders.prefix(5).joined(separator: ", ") + (folders.count > 5 ? "…" : "")), describe(files)].filter { !$0.isEmpty }.joined(separator: "\n")
                return [Found(path: path, modified: nil, isFolder: true)]
            } finish: { found in
                guard let f = found.first else { return .init(icon: "folder", title: L("filesNoFolder", name), detail: nil, ok: false) }
                return .init(icon: "folder", title: L("filesListTitle", short(f.path), total), detail: text.isEmpty ? nil : text, ok: true)
            }
        case .terminal:
            return NotchCommand(title: L("filesTerminal"), icon: "terminal", answers: true) { terminalReport() }
        case .openFolder(let name):
            return deferred(L("filesOpenFolder", name), icon: "folder", starting: L("filesLooking", name)) {
                if let k = knownFolder(name) { return [Found(path: k, modified: nil, isFolder: true)] }
                return search(name, place: nil, folders: true, limit: 1)
            } finish: { found in
                guard let f = found.first else { return .init(icon: "folder", title: L("filesNoFolder", name), detail: nil, ok: false) }
                let ok = NSWorkspace.shared.open(URL(fileURLWithPath: f.path))
                return .init(icon: "folder", title: L(ok ? "commandOpened" : "commandOpenFailed", f.name), detail: nil, ok: ok)
            }
        case .others:
            let rest = leftOut
            return NotchCommand(title: L("filesOthers"), icon: "tray.and.arrow.down", answers: true) {
                guard bring(rest) else { return .init(icon: "tray", title: L("filesNoShelf"), detail: nil, ok: false) }
                leftOut = []
                return .init(icon: "tray.full", title: L("filesBrought", rest.count), detail: rest.map(\.name).joined(separator: "\n"), ok: true)
            }
        case .bring(let query, let place), .openFile(let query, let place):
            var opens = false
            if case .openFile = intent { opens = true }
            var found: [(file: Found, score: Double)] = []
            let match = NusyFileMatch(query)
            let shownName = (match.words + match.only.sorted().prefix(1)).joined(separator: " ")
            return deferred(L(opens ? "filesOpen" : "filesBring", shownName), icon: opens ? "doc" : "tray.and.arrow.down", starting: L("filesLooking", shownName), buttons: .others) {
                found = ranked(query, place: place?.name)
                return []
            } finish: { _ in
                guard let best = found.first else { return .init(icon: "tray", title: L("filesNone", shownName), detail: L("filesNoneHint"), ok: false) }
                // Only written inside: shown first, brought if asked for.
                if best.score < 4 {
                    leftOut = Array(found.prefix(3).map(\.file))
                    return .init(icon: "doc.text.magnifyingglass", title: L("filesInside"), detail: leftOut.map(\.name).joined(separator: "\n") + "\n" + L("filesInsideAsk"), ok: true)
                }
                // A clear answer comes alone; close ones come together, up to three.
                let close = Array(found.filter { $0.score > best.score - 1 }.prefix(3)).map(\.file)
                let chosen = close.count > 1 && found.count > 1 && found[1].score > best.score - 0.6 ? close : [best.file]
                leftOut = Array(found.map(\.file).filter { !chosen.contains($0) }.prefix(5)).filter { f in found.contains { $0.file == f && $0.score > best.score - 4 } }
                let more = leftOut.isEmpty ? "" : "\n" + L("filesMore", leftOut.prefix(2).map(\.name).joined(separator: ", "))
                if opens, chosen.count == 1, NusyFileMatch.opens.contains((best.file.name as NSString).pathExtension.lowercased()) {
                    let ok = NSWorkspace.shared.open(URL(fileURLWithPath: best.file.path))
                    return .init(icon: "doc", title: L(ok ? "commandOpened" : "commandOpenFailed", best.file.name), detail: nil, ok: ok)
                }
                guard bring(chosen) else { return .init(icon: "tray", title: L("filesNoShelf"), detail: nil, ok: false) }
                return .init(icon: "tray.full", title: L("filesBrought", chosen.count), detail: chosen.map(\.name).joined(separator: "\n") + more, ok: true)
            }
        }
    }

    private enum Buttons { case none, plan, done, others }
    private static func deferred(_ title: String, icon: String, starting: String, linger: TimeInterval? = nil, buttons: Buttons = .none, find: @escaping () -> [Found],
                                 finish: @escaping ([Found]) -> NotchState.Toast, starts: @escaping () -> Void = {}) -> NotchCommand {
        NotchCommand(title: title, icon: icon, answers: true, completionIsDeferred: true) {
            generation = UUID()
            let id = generation
            // Bound to this command's own reply: a newer one never gets overwritten.
            DispatchQueue.main.async {
                guard id == generation, NusyBubble.shared.isPresented, NusyBubble.shared.displayedText == starting else { return }
                let ticket = NusyBubble.shared.presentationToken
                starts()
                queue.async {
                    let found = find()
                    DispatchQueue.main.async {
                        guard id == generation, NusyBubble.shared.isPresented, ticket == NusyBubble.shared.presentationToken else { return }
                        let t = finish(found)
                        let text = t.detail.map { t.title + "\n" + $0 } ?? t.title
                        NusyBubble.shared.done(text, linger: t.ok ? linger ?? NusyBubble.reading(text) : NusyBubble.reading(text), expression: t.ok ? .answering : .confused)
                        guard t.ok else { return }
                        switch buttons {
                        case .plan: offerButtons()
                        case .done: offerButtons(undo: true)
                        case .others: if !leftOut.isEmpty { NusyBubble.shared.offer([NusyAction(kind: .others, title: L("actOthers"), run: press(.others))], wait: 9) }
                        case .none: break
                        }
                    }
                }
            }
            return .init(icon: icon, title: starting, detail: nil, ok: true)
        }
    }

    // MARK: Terminal and agents: what the notch already follows

    static func terminalReport() -> NotchState.Toast {
        let items = (Activities.current?.items ?? []).filter { !$0.isUpdate }
        guard !items.isEmpty else { return .init(icon: "terminal", title: L("filesTerminalIdle"), detail: nil, ok: true) }
        let lines = items.prefix(6).map { $0.title + ": " + $0.subtitle(at: Date()) }
        return .init(icon: "terminal", title: L("filesTerminalNow", items.count), detail: lines.joined(separator: "\n"),
                     ok: !items.contains { $0.state == .failed })
    }

    /// For a cloud model: names, states and times only. Never commands, prompts, output or errors.
    static func terminalSummary() -> [[String: Any]] {
        (Activities.current?.items ?? []).filter { !$0.isUpdate }.prefix(8).map { a in
            var d: [String: Any] = ["name": Settings.shared.privateAgents ? (a.agent?.name ?? "task") : a.title,
                                    "state": a.state.rawValue, "seconds": Int(a.elapsed(at: Date()))]
            if a.hasPlan { d["stepsDone"] = a.stepsDone; d["steps"] = a.steps?.count ?? 0 }
            return d
        }
    }
}
