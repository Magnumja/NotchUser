import Foundation

/// How well a file's name answers a request. Pure: no disk, no Spotlight.
/// "pdf de LFA" is LFA_CC.pdf, and p1_lfa_26a.pdf a little less, and AbrilFatface.js not at all.
struct NusyFileMatch {
    /// Every one of these should be in the name, as a word of its own if possible.
    var words: [String] = []
    /// Asked for by its ending ("pdf", "xlsx"): nothing else will do.
    var only: Set<String> = []
    /// "Planilha", "foto": preferred, but the file may be called that and be something else.
    var prefer: Set<String> = []
    private(set) var hints: [String] = []
    /// "Os pdfs", "as planilhas": a kind and nothing else.
    var isOnlyKind: Bool { (!only.isEmpty && words.isEmpty) || (!prefer.isEmpty && words == hintsSaid) }
    private var hintsSaid: [String] = []
    private var phrase = ""

    static let sheets: Set<String> = ["xls", "xlsx", "xlsm", "csv", "numbers", "ods"], slides: Set<String> = ["ppt", "pptx", "key", "odp"]
    static let docs: Set<String> = ["doc", "docx", "pages", "odt", "rtf"], images: Set<String> = ["png", "jpg", "jpeg", "heic", "gif", "webp", "tiff", "svg"]
    static let videos: Set<String> = ["mp4", "mov", "m4v", "mkv", "avi", "webm"], audios: Set<String> = ["mp3", "m4a", "wav", "aac", "flac", "ogg"]
    static let zips: Set<String> = ["zip", "rar", "7z", "gz", "tar"], texts: Set<String> = ["txt", "md", "rtf"]
    private static let hard: [String: Set<String>] = [
        "pdf": ["pdf"], "pdfs": ["pdf"], "docx": ["doc", "docx"], "doc": ["doc", "docx"], "xlsx": ["xls", "xlsx"], "xls": ["xls", "xlsx"], "csv": ["csv"],
        "docs": ["doc", "docx"], "jpgs": ["jpg", "jpeg"], "pngs": ["png"], "zips": zips, "mp4s": ["mp4"], "excel": sheets, "pptx": ["ppt", "pptx"], "ppt": ["ppt", "pptx"], "powerpoint": ["ppt", "pptx"], "png": ["png"], "jpg": ["jpg", "jpeg"], "jpeg": ["jpg", "jpeg"],
        "mp4": ["mp4"], "mp3": ["mp3"], "zip": ["zip"], "txt": ["txt"],
    ]
    private static let soft: [String: Set<String>] = [
        "planilha": sheets, "planilhas": sheets, "spreadsheet": sheets, "apresentacao": slides.union(["pdf"]), "slides": slides.union(["pdf"]), "slide": slides.union(["pdf"]), "presentation": slides.union(["pdf"]),
        "word": docs, "foto": images, "fotos": images, "imagem": images, "imagens": images, "print": images, "captura": images, "photo": images, "image": images,
        "video": videos, "videos": videos, "audio": audios, "audios": audios, "apresentacoes": slides.union(["pdf"]), "prints": images, "capturas": images, "compactados": zips, "instaladores": ["dmg", "pkg"], "documentos": docs.union(["pdf", "txt"]), "gravacao": audios.union(videos), "compactado": zips, "documento": docs.union(["pdf", "txt"]), "document": docs.union(["pdf", "txt"]),
    ]
    /// Never in the way of a document when nobody asked for code.
    private static let code: Set<String> = ["js", "mjs", "cjs", "ts", "tsx", "jsx", "swift", "py", "java", "c", "h", "cpp", "rs", "go", "rb", "php", "css", "scss", "html", "json", "map", "lock", "yml", "yaml", "toml", "xml", "plist", "sh", "log", "d", "o", "a", "dylib", "bin", "rmeta", "pyc", "class"]
    /// Documents that just show something: only these are ever opened on request.
    static let opens: Set<String> = sheets.union(slides).union(docs).union(images).union(videos).union(audios).union(texts).union(["pdf"]).subtracting(["svg"])

    static func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased() }
    private static let fillers: Set<String> = ["o", "a", "os", "as", "de", "do", "da", "dos", "das", "the", "of", "el", "la", "del", "e", "que", "um", "uma", "em", "no", "na", "meu", "minha", "meus", "minhas", "my", "aquele", "aquela", "esse", "essa", "sobre", "formato", "arquivo", "file", "com", "para", "pra", "por", "favor"]

    init(_ query: String) {
        let raw = Self.fold(query).split { !$0.isLetter && !$0.isNumber && $0 != "." }.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".")) }.filter { !$0.isEmpty }
        var kept: [String] = []
        for w in raw {
            if let k = Self.hard[w] { only.formUnion(k); continue }
            let parts = w.split(separator: ".").map(String.init)
            // "relatorio.pdf": the name and its ending.
            if parts.count > 1, let last = parts.last, let k = Self.hard[last] ?? ((last.count <= 4 && last.contains(where: \.isLetter)) || Self.code.contains(last) || Self.opens.contains(last) ? [last] : nil) {
                only.formUnion(k); kept += parts.dropLast()
            } else if let k = Self.soft[w] { prefer.formUnion(k); hints.append(w) }
            else { kept += parts }
        }
        kept = Self.spelled(kept)
        let useful = kept.filter { !Self.fillers.contains($0) }
        words = Array((useful.isEmpty ? (hints.isEmpty ? kept : hints) : useful).prefix(8))
        if useful.isEmpty { hintsSaid = hints; hints = [] }
        phrase = words.joined()
    }

    /// "l f a", as dictation writes spelled letters, is "lfa".
    static func spelled(_ w: [String]) -> [String] {
        var out: [String] = [], letters = ""
        // "e o" between two words isn't spelling.
        func flush() {
            if letters.contains(where: { !"aeiou".contains($0) }) { out.append(letters) } else { out += letters.map(String.init) }
            letters = ""
        }
        for x in w { if x.count == 1, x.first!.isLetter { letters += x } else { flush(); out.append(x) } }
        flush()
        return out
    }

    /// "LFA_CC", "relatorioFinal", "p1-lfa 26a": its words, whole and split where letters and numbers meet.
    static func tokens(_ stem: String) -> [String] {
        let spaced = stem.replacingOccurrences(of: #"(?<=[\p{Ll}\d])(?=\p{Lu})|(?<=\p{Lu})(?=\p{Lu}\p{Ll})"#, with: " ", options: .regularExpression)
        var out: [String] = []
        for part in fold(spaced).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) {
            out.append(part)
            let split = part.replacingOccurrences(of: #"(?<=\p{L})(?=\d)|(?<=\d)(?=\p{L})"#, with: " ", options: .regularExpression).split(separator: " ").map(String.init)
            if split.count > 1 { out += split }
        }
        // Also as it was written: "iPhone", "LaTeX".
        for part in fold(stem).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) where !out.contains(part) { out.append(part) }
        return out
    }

    private static func distance(_ a: [Character], _ b: [Character], limit: Int) -> Int {
        if abs(a.count - b.count) > limit { return limit + 1 }
        var before: [Int] = [], row = Array(0...b.count)
        for i in 0..<a.count {
            var next = [i + 1] + Array(repeating: 0, count: b.count)
            for j in 0..<b.count {
                next[j + 1] = min(next[j] + 1, row[j + 1] + 1, row[j] + (a[i] == b[j] ? 0 : 1))
                // Two letters swapped is one slip.
                if i > 0, j > 0, a[i] == b[j - 1], a[i - 1] == b[j] { next[j + 1] = min(next[j + 1], before[j - 1] + 1) }
            }
            before = row; row = next
        }
        return row[b.count]
    }

    /// 0 to 10: how well one word is in the name.
    private static func word(_ w: String, in tokens: [String], whole: String) -> Double {
        if tokens.contains(w) { return 10 }
        // Singular and plural.
        if w.count >= 4, tokens.contains(w + "s") || (w.hasSuffix("s") && tokens.contains(String(w.dropLast()))) { return 9.5 }
        if w.allSatisfy(\.isNumber) { return tokens.contains { $0.allSatisfy(\.isNumber) && Int($0) == Int(w) } ? 9 : 0 }
        if w.count >= 3, tokens.contains(where: { $0.hasPrefix(w) }) { return 7 }
        if w.count >= 5 {
            let limit = w.count >= 8 ? 2 : 1, letters = Array(w)
            if tokens.contains(where: { $0.count >= 4 && distance(letters, Array($0), limit: limit) <= limit }) { return 6 }
        }
        if w.count >= 4, whole.contains(w) { return 4 }
        return 0
    }

    /// How well a file answers; 0 is not at all. `folder` is the name of the folder it's in.
    func score(_ name: String, folder: String = "") -> Double {
        guard !words.isEmpty else { return 0 }
        let ext = Self.fold((name as NSString).pathExtension), stem = (name as NSString).deletingPathExtension
        if !only.isEmpty && !only.contains(ext) { return 0 }
        let tokens = Self.tokens(stem), whole = Self.fold(stem).filter { $0.isLetter || $0.isNumber }
        var points = words.map { Self.word($0, in: tokens, whole: whole) }
        // Said in full, saved by its initials ("linguagens formais e autômatos" is LFA), or the other way around.
        var shortened = false
        if words.count >= 3, words.allSatisfy({ $0.count > 1 }), tokens.contains(String(words.compactMap(\.first))) { points = points.map { max($0, tokens.first == String(words.compactMap(\.first)) ? 9 : 8.5) }; shortened = true }
        if words.count == 1, (2...6).contains(words[0].count), points[0] < 8 {
            let initials = String(Self.tokens(stem).filter { !Self.fillers.contains($0) && $0.first!.isLetter }.compactMap(\.first))
            if initials.hasPrefix(words[0]) { points[0] = 8; shortened = true }
        }
        // In a folder with that name: the file may be just "prova 1".
        let around = Self.tokens(folder)
        if !around.isEmpty { points = zip(words, points).map { w, p in p >= 6 ? p : max(p, Self.word(w, in: around, whole: "") * 0.75) } }
        let missing = points.filter { $0 < 4 }.count
        // One word of several may be wrong; more than that is another file.
        guard missing == 0 || (words.count >= 3 && missing == 1) else { return 0 }
        var s = points.reduce(0, +) / Double(words.count)
        if !shortened {
            let used = words.filter { w in tokens.contains { $0 == w || $0.hasPrefix(w) } }.count
            s += 2 * Double(used) / Double(max(1, Set(Self.fold(stem).split { !$0.isLetter && !$0.isNumber }).count))
        }
        if whole == phrase { s += 3 } else if whole.hasPrefix(phrase) { s += 1.5 }
        if !prefer.isEmpty { s += prefer.contains(ext) ? 2 : -1 }
        if hints.contains(where: tokens.contains) { s += 1 }
        if only.isEmpty && Self.code.contains(ext) { s -= 6 }
        return max(0, s)
    }

    // MARK: Spotlight

    private static func has(_ w: String) -> String { "kMDItemFSName == \"*\(w)*\"cd" }
    private var endings: String? {
        only.isEmpty ? nil : "(" + only.sorted().map { "kMDItemFSName == \"*.\($0)\"cd" }.joined(separator: " || ") + ")"
    }
    private func with(_ q: String) -> String { endings.map { "(\(q)) && \($0)" } ?? q }
    /// Only letters and numbers are in `words`, so nothing can close the quotes.
    private var safe: [String] { words.filter { $0.allSatisfy { $0.isLetter || $0.isNumber } } }

    /// All the words in the name.
    var exact: String? { safe.isEmpty ? nil : with(safe.map(Self.has).joined(separator: " && ")) }
    /// Any of them, how they begin, their initials, or the title inside the document.
    var loose: String? {
        guard !safe.isEmpty else { return nil }
        var parts = safe.filter { $0.count >= 3 }.map(Self.has)
        parts += safe.filter { $0.count >= 5 }.flatMap { w in [Self.has(String(w.prefix(3))), Self.has(String(w.suffix(4)))] }
        if safe.count >= 3 { parts.append(Self.has(String(safe.compactMap(\.first)))) }
        if safe.count == 1, (2...6).contains(safe[0].count) { parts.append("kMDItemFSName == \"" + safe[0].map { "\($0)*" }.joined() + "\"cd") }
        if parts.isEmpty { parts = safe.map(Self.has) }
        return with(parts.joined(separator: " || "))
    }
    /// What's written inside (Spotlight's index, on this Mac): the last resort.
    var inside: String? {
        guard !safe.isEmpty, safe.joined().count >= 3 else { return nil }
        return with(safe.map { "(kMDItemTextContent == \"\($0)\"cdw || kMDItemTitle == \"*\($0)*\"cd)" }.joined(separator: " && "))
    }
    /// Folders called that.
    var folders: String? { safe.isEmpty ? nil : "kMDItemContentType == \"public.folder\" && " + safe.map(Self.has).joined(separator: " && ") }
    /// Everything of that kind, for looking inside a folder.
    var kind: String { endings ?? "kMDItemContentType != \"public.folder\"" }
}
