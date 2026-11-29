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

    /// Loose files only: no folders, links, hidden files, or ones still arriving or just changed.
    static func movable(_ e: Entry, among entries: [Entry], now: Date) -> Bool {
        guard e.isFile, !e.name.hasPrefix("."), now.timeIntervalSince(e.modified) > 120 else { return false }
        // "video.mp4" while "video.mp4.part" is there is still arriving.
        let arriving = ["crdownload", "download", "part", "partial", "opdownload"]
        if arriving.contains((e.name as NSString).pathExtension.lowercased()) { return false }
        return !entries.contains { o in arriving.contains { o.name.lowercased() == e.name.lowercased() + "." + $0 } }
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
