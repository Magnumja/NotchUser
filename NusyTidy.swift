import Foundation

/// Putting things in order: folders, folders inside folders, moving, renaming. Everything is worked out
/// first and shown; nothing is replaced or deleted; and it can be undone.
enum NusyTidy {
    struct Plan {
        var title = ""
        var makes: [String] = []                 // folders that will exist
        var moves: [NusyOrganizer.Move] = []
        var counts: [(group: String, count: Int)] = []
        var made = Date()
        /// To the Trash, never deleted. With what stays of each one, when it's a copy of it.
        var trash: [(path: String, keeps: String?)] = []
        var bytes: Int64 = 0
        var isEmpty: Bool { makes.isEmpty && moves.isEmpty && trash.isEmpty }
    }
    static let maxMoves = NusyOrganizer.maxMoves, maxTrash = 200

    /// A name someone gave to a folder or file: one name, never a path, never hidden.
    static func name(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: CharacterSet(charactersIn: " ,;!?\"'“”‘’\t"))
        while s.hasSuffix(".") { s = String(s.dropLast()) }
        // A line break is never part of a name someone said; runs of spaces are just one.
        s = s.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
        guard !s.isEmpty, s.count <= 80, !s.hasPrefix("."), s != "..",
              !s.contains(where: { "/:\\\0".contains($0) || $0.isNewline }) else { return nil }
        return s
    }
    /// "LFA, Cálculo e Redes"
    static func names(_ list: String) -> [String] {
        list.replacingOccurrences(of: #"\s*,\s*(?:e|and|y)\s+|\s+(?:e|and|y)\s+|\s*[,;]\s*"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive])
            .split(separator: "\u{1}").compactMap { name(String($0)) }
    }
    /// "Faculdade/LFA" as its parts; nil if any of them isn't a plain name.
    static func parts(_ path: String) -> [String]? {
        let all = path.split(separator: "/").map(String.init)
        let ok = all.compactMap(name)
        return !all.isEmpty && ok.count == all.count && ok.count <= 6 ? ok : nil
    }

    /// Where things may be put or taken from: inside the home, never the Library, hidden, apps, or a code project.
    static func allowed(_ path: String, home: String) -> Bool {
        let clean = (path as NSString).standardizingPath
        guard clean == path, path.hasPrefix(home + "/"), NusyFileIntent.allowed(path, home: home) else { return false }
        return true
    }
    /// The folders the Mac itself needs, and the home: never moved or renamed.
    static func isFixed(_ path: String, home: String) -> Bool {
        path == home || (path as NSString).deletingLastPathComponent == home
            && ["Desktop", "Documents", "Downloads", "Library", "Movies", "Music", "Pictures", "Public", "Applications"].contains((path as NSString).lastPathComponent)
    }

    // MARK: Doing it

    /// Returns what was really done. A name already taken is left alone, never replaced.
    static func run(_ plan: Plan, home: String) -> (done: [NusyOrganizer.Move], made: [String], failed: Int) {
        let fm = FileManager.default
        var done: [NusyOrganizer.Move] = [], made: [String] = [], failed = 0
        func make(_ dir: String) -> Bool {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: dir, isDirectory: &isDir) { return isDir.boolValue && (try? fm.destinationOfSymbolicLink(atPath: dir)) == nil }
            guard allowed(dir, home: home) else { return false }
            let parent = (dir as NSString).deletingLastPathComponent
            guard parent == home || make(parent), (try? fm.createDirectory(atPath: dir, withIntermediateDirectories: false)) != nil else { return false }
            made.append(dir)
            return true
        }
        for d in plan.makes where !make(d) { failed += 1 }
        for m in plan.moves.prefix(maxMoves) {
            guard allowed(m.from, home: home), allowed(m.to, home: home), !isFixed(m.from, home: home), !m.to.hasPrefix(m.from + "/"),
                  make((m.to as NSString).deletingLastPathComponent) else { failed += 1; continue }
            // Only the letters' case changes ("lfa" to "LFA"): the same item, seen as taken.
            let sameName = m.from.lowercased() == m.to.lowercased() && m.from != m.to
            if sameName {
                let between = m.from + ".nusy-" + UUID().uuidString.prefix(6)
                guard (try? fm.moveItem(atPath: m.from, toPath: between)) != nil else { failed += 1; continue }
                if (try? fm.moveItem(atPath: between, toPath: m.to)) != nil { done.append(m) } else { try? fm.moveItem(atPath: between, toPath: m.from); failed += 1 }
                continue
            }
            // moveItem never replaces: it fails when the name is taken.
            if (try? fm.moveItem(atPath: m.from, toPath: m.to)) != nil { done.append(m) } else { failed += 1 }
        }
        for t in plan.trash.prefix(maxTrash) {
            var isDir: ObjCBool = false
            guard allowed(t.path, home: home), !isFixed(t.path, home: home), fm.fileExists(atPath: t.path, isDirectory: &isDir), !isDir.boolValue,
                  (try? fm.destinationOfSymbolicLink(atPath: t.path)) == nil else { failed += 1; continue }
            // Seen a while ago: a copy only goes if the other one is still there and still the same.
            if let k = t.keeps, k == t.path || !fm.fileExists(atPath: k) || !fm.contentsEqual(atPath: t.path, andPath: k) { failed += 1; continue }
            if let to = throwAway(t.path) { done.append(.init(from: t.path, to: to)) } else { failed += 1 }
        }
        return (done, made, failed)
    }
    /// To the Trash; where it is there. Another one in tests, so they never touch the real one.
    static var throwAway: (String) -> String? = { path in
        var to: NSURL?
        guard (try? FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: &to)) != nil else { return nil }
        return to?.path ?? ""
    }
    /// Back where each one was, if that place is still free. Folders it made go too, only if empty.
    static func undo(_ moves: [NusyOrganizer.Move], made: [String]) -> Int {
        let fm = FileManager.default
        let back = moves.reversed().filter { (try? fm.moveItem(atPath: $0.to, toPath: $0.from)) != nil }.count
        made.reversed().forEach { rmdir($0) }
        return back
    }

    // MARK: Ways of grouping

    enum Group: String, Equatable { case kind, month, year, subject }
    /// "por tipo e mês": one inside the other.
    static func groups(_ text: String) -> [Group] {
        let t = NusyFileMatch.fold(text)
        var found: [(Int, Group)] = []
        for (pattern, g) in [(#"\b(?:tipo|tipos|formato|extensao|type|kind)\b"#, Group.kind), (#"\b(?:mes|meses|data|month|date)\b"#, .month),
                             (#"\b(?:ano|anos|year)\b"#, .year), (#"\b(?:assunto|assuntos|materia|materias|tema|temas|nome|projeto|subject|topic)\b"#, .subject)] {
            if let r = t.range(of: pattern, options: .regularExpression) { found.append((t.distance(from: t.startIndex, to: r.lowerBound), g)) }
        }
        return found.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// The word several files share says what they're about: LFA_CC, p1_lfa_26a and "lista lfa" go to LFA.
    static func subjects(_ names: [String]) -> [String: String] {
        let common: Set<String> = ["pdf", "doc", "img", "image", "foto", "screenshot", "screen", "shot", "captura", "tela", "copy", "copia", "final", "novo", "nova", "new", "whatsapp", "download", "arquivo", "file", "document", "documento", "untitled", "sem", "titulo", "the", "and", "com", "para", "dos", "das", "video", "audio", "scan", "page", "pagina", "version", "versao", "lista", "listas", "unknown", "apresentacao", "trabalho", "atividade", "exercicio", "exercicios", "prova", "provas", "aula", "aulas", "slide", "slides", "resumo", "parte", "capitulo", "pacote", "package", "setup", "installer", "relatorio", "modelo", "anexo"]
        var count: [String: Int] = [:], words: [String: [String]] = [:], written: [String: String] = [:]
        for n in names {
            let stem = (n as NSString).deletingPathExtension
            let tokens = Array(Set(NusyFileMatch.tokens(stem).filter { $0.count >= 3 && $0.allSatisfy(\.isLetter) && !common.contains($0) }))
            words[n] = tokens
            for t in tokens {
                count[t, default: 0] += 1
                // As it's written in the names: "LFA", not "lfa".
                if let r = stem.range(of: t, options: [.caseInsensitive, .diacriticInsensitive]) {
                    let w = String(stem[r]); if written[t] == nil || w == w.uppercased() { written[t] = w }
                }
            }
        }
        var out: [String: String] = [:]
        for n in names {
            let best = (words[n] ?? []).filter { count[$0]! >= 3 }.max { (count[$0]!, $0.count, $0) < (count[$1]!, $1.count, $1) }
            if let best { let w = written[best] ?? best; out[n] = w == w.uppercased() ? w : w.prefix(1).uppercased() + w.dropFirst() }
        }
        return out
    }

    private static let months = ["pt": ["Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro"],
                                 "es": ["Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre"],
                                 "en": ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]]

    /// Loose files of one folder into subfolders, one level per way of grouping.
    static func organize(_ folder: String, _ entries: [NusyOrganizer.Entry], by: [Group], language: String, now: Date = Date()) -> Plan {
        let by = by.isEmpty ? [.kind] : Array(by.prefix(2))
        // Which ones are movable at all is the organizer's own rule (nothing hidden, arriving, linked or just changed).
        let movable = entries.filter { e in NusyOrganizer.movable(e, among: entries, now: now) }
        let subject = by.contains(.subject) ? subjects(movable.map(\.name)) : [:]
        var plan = Plan(), count: [String: Int] = [:]
        plan.title = folder; plan.made = now
        for e in movable.sorted(by: { $0.name < $1.name }) {
            var levels: [String] = []
            for g in by {
                let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: e.created)
                switch g {
                case .kind: if let k = NusyOrganizer.group(e.name, language: language) { levels.append(k) }
                case .year: levels.append(String(c.year ?? 0))
                case .month: levels.append(String(format: "%04d-%02d %@", c.year ?? 0, c.month ?? 1, (months[language] ?? months["en"]!)[max(0, min(11, (c.month ?? 1) - 1))]))
                case .subject: if let s = subject[e.name] { levels.append(s) }
                }
            }
            // All the levels, or it stays: half sorted is worse than not.
            guard levels.count == by.count, plan.moves.count < maxMoves else { continue }
            let sub = levels.joined(separator: "/")
            plan.moves.append(.init(from: folder + "/" + e.name, to: folder + "/" + sub + "/" + e.name))
            count[sub, default: 0] += 1
        }
        plan.counts = count.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { ($0.key, $0.value) }
        return plan
    }
}
