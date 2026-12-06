import Foundation

/// "Organiza a pasta Downloads": loose files into folders by kind. Nothing moves before the person
/// confirms, nothing is ever replaced or deleted, and it can be undone.
enum NusyOrganizer {
    struct Entry {
        let name: String; let isFile: Bool; let modified: Date
        var created = Date()
        init(name: String, isFile: Bool, modified: Date, created: Date? = nil) { self.name = name; self.isFile = isFile; self.modified = modified; self.created = created ?? modified }
    }
    struct Move: Codable, Equatable { let from: String; let to: String }
    static let validFor: TimeInterval = 180
    static let maxMoves = 500

    private static let kinds: [(key: String, ext: Set<String>)] = [
        ("images", ["png", "jpg", "jpeg", "heic", "heif", "gif", "webp", "tif", "tiff", "bmp", "svg", "avif", "raw", "dng"]),
        ("videos", ["mp4", "mov", "m4v", "mkv", "avi", "webm"]),
        ("audio", ["mp3", "m4a", "wav", "aac", "flac", "aiff", "ogg", "opus"]),
        ("pdf", ["pdf"]),
        ("docs", ["doc", "docx", "odt", "rtf", "txt", "md", "pages", "epub"]),
        ("sheets", ["xls", "xlsx", "csv", "tsv", "ods", "numbers"]),
        ("slides", ["ppt", "pptx", "odp"]),
        ("zips", ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz"]),
        ("installers", ["dmg", "pkg", "iso"]),
    ]
    private static let names: [String: [String: String]] = [
        "images": ["pt": "Imagens", "en": "Images", "es": "Imágenes"], "videos": ["pt": "Vídeos", "en": "Videos", "es": "Vídeos"],
        "audio": ["pt": "Áudios", "en": "Audio", "es": "Audios"], "pdf": ["pt": "PDFs", "en": "PDFs", "es": "PDFs"],
        "docs": ["pt": "Textos", "en": "Documents", "es": "Textos"], "sheets": ["pt": "Planilhas", "en": "Spreadsheets", "es": "Hojas de cálculo"],
        "slides": ["pt": "Apresentações", "en": "Presentations", "es": "Presentaciones"], "zips": ["pt": "Compactados", "en": "Archives", "es": "Comprimidos"],
        "installers": ["pt": "Instaladores", "en": "Installers", "es": "Instaladores"],
    ]
    /// Kinds it doesn't know stay where they are.
    static func group(_ name: String, language: String) -> String? {
        // ".key" isn't here: a Keynote file and a private key share it.
        let ext = (name.lowercased() as NSString).pathExtension
        return kinds.first { $0.ext.contains(ext) }.flatMap { names[$0.key]?[language] ?? names[$0.key]?["en"] }
    }
    /// A folder that is a project isn't tidied: moving its files would break it.
    static func looksLikeProject(_ names: [String]) -> Bool {
        let marks: Set<String> = [".git", ".hg", ".svn", "package.json", "Package.swift", "Cargo.toml", "go.mod", "pyproject.toml", "requirements.txt", "Makefile", "Gemfile", "pom.xml", "build.gradle", "index.html", "Podfile"]
        return names.contains { marks.contains($0) || $0.hasSuffix(".xcodeproj") || $0.hasSuffix(".xcworkspace") || $0.hasSuffix(".sln") }
    }

    /// What a download still in progress ends with: "video.mp4.part", "foto.jpg.crdownload".
    static let arrivingExtensions = ["crdownload", "download", "part", "partial", "opdownload"]

    /// The names still arriving in one folder, lowercased: "video.mp4" while "video.mp4.part" is there.
    /// Worked out once per folder, so each file is a lookup instead of another pass over all the others.
    static func arriving(in entries: [Entry]) -> Set<String> {
        var names = Set<String>()
        for o in entries {
            let lower = o.name.lowercased()
            for ext in arrivingExtensions where lower.hasSuffix("." + ext) {
                names.insert(String(lower.dropLast(ext.count + 1)))
            }
        }
        return names
    }

    /// Loose files only: no folders, links, hidden files, or ones still arriving or just changed.
    static func movable(_ e: Entry, arriving: Set<String>, now: Date) -> Bool {
        guard e.isFile, !e.name.hasPrefix("."), now.timeIntervalSince(e.modified) > 120 else { return false }
        if arrivingExtensions.contains((e.name as NSString).pathExtension.lowercased()) { return false }
        return !arriving.contains(e.name.lowercased())
    }
    /// One file on its own; for many, take `arriving(in:)` once and pass it.
    static func movable(_ e: Entry, among entries: [Entry], now: Date) -> Bool {
        movable(e, arriving: arriving(in: entries), now: now)
    }
    /// The ones that may move, the folder read once.
    static func movable(_ entries: [Entry], now: Date) -> [Entry] {
        let index = arriving(in: entries)
        return entries.filter { movable($0, arriving: index, now: now) }
    }

    static func read(_ folder: String) throws -> [Entry] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .addedToDirectoryDateKey, .creationDateKey]
        return try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: Array(keys)).map { u in
            let v = try? u.resourceValues(forKeys: keys)
            let changed = max(v?.contentModificationDate ?? .distantFuture, v?.addedToDirectoryDate ?? .distantPast)
            return Entry(name: u.lastPathComponent, isFile: v?.isRegularFile == true && v?.isSymbolicLink != true, modified: changed, created: v?.creationDate)
        }
    }
}
