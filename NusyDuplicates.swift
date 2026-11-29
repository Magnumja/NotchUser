import CryptoKit
import Foundation

/// Files with exactly the same contents in one folder and what's inside it. It only reads: which one stays is
/// worked out here, and nothing goes to the Trash before the person has seen it and confirmed.
enum NusyDuplicates {
    struct Copy: Equatable { let path: String, keeps: String, size: Int64 }
    /// How much it's willing to read, so a huge folder doesn't take minutes.
    /// A download with folders deep inside is something made to work together (a game, a site, a dataset): its
    /// parts repeat on purpose. Only what a person keeps, near the surface, counts.
    static let maxDepth = 3
    static let maxFiles = 30_000, maxBytes: Int64 = 12 << 30

    static func find(in folder: String, home: String, cancelled: () -> Bool = { false }) -> (copies: [Copy], partial: Bool) {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey, .isPackageKey, .fileSizeKey, .linkCountKey, .contentModificationDateKey, .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]
        guard let walk = fm.enumerator(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return ([], false) }
        var bySize: [Int64: [(path: String, changed: Date)]] = [:], seen = 0, partial = false
        while let u = walk.nextObject() as? URL {
            if cancelled() { return ([], true) }
            // As the folder was named, even when macOS gives it back another way ("/private/var").
            let v = try? u.resourceValues(forKeys: keys), path = folder + "/" + u.pathComponents.suffix(walk.level).joined(separator: "/")
            if v?.isDirectory == true {
                // A project's copies are there on purpose; so are an app's.
                if v?.isPackage == true || !NusyTidy.allowed(path, home: home) || u.lastPathComponent == "node_modules"
                    || walk.level >= maxDepth || NusyOrganizer.looksLikeProject((try? fm.contentsOfDirectory(atPath: path)) ?? []) { walk.skipDescendants() }
                continue
            }
            guard v?.isRegularFile == true, v?.isSymbolicLink != true, (v?.linkCount ?? 1) < 2, let size = v?.fileSize, size >= 1024,
                  NusyOrganizer.group(u.lastPathComponent, language: "en") != nil,
                  NusyTidy.allowed(path, home: home), Date().timeIntervalSince(v?.contentModificationDate ?? .distantFuture) > 120 else { continue }
            // Only in iCloud: reading it would download it.
            if v?.isUbiquitousItem == true, v?.ubiquitousItemDownloadingStatus != .current { continue }
            seen += 1
            if seen > maxFiles { partial = true; break }
            bySize[Int64(size), default: []].append((path, v?.contentModificationDate ?? .distantPast))
        }
        var copies: [Copy] = [], read: Int64 = 0
        for (size, files) in bySize.filter({ $0.value.count > 1 }).sorted(by: { $0.key > $1.key }) {
            // The beginning first: most files of one size already differ there.
            var byStart: [Data: [(path: String, changed: Date)]] = [:]
            for f in files { if cancelled() { return ([], true) }; if let h = hash(f.path, upTo: 65_536) { byStart[h, default: []].append(f) } }
            for group in byStart.values where group.count > 1 {
                guard read + size * Int64(group.count) <= maxBytes else { partial = true; continue }
                var same: [Data: [(path: String, changed: Date)]] = [:]
                for f in group {
                    if cancelled() { return ([], true) }
                    read += size
                    if let h = size <= 65_536 ? hash(f.path, upTo: 65_536) : hash(f.path, upTo: .max) { same[h, default: []].append(f) }
                }
                for g in same.values where g.count > 1 {
                    let order = g.sorted { rank($0) < rank($1) }
                    copies += order.dropFirst().map { Copy(path: $0.path, keeps: order[0].path, size: size) }
                }
            }
        }
        return (copies.sorted { ($1.size, $0.path) < ($0.size, $1.path) }, partial)
    }
    /// The one that stays: not called a copy, not buried, the oldest.
    private static func rank(_ f: (path: String, changed: Date)) -> (Int, Int, Date, String) {
        (isCopyName((f.path as NSString).lastPathComponent) ? 1 : 0, f.path.filter { $0 == "/" }.count, f.changed, f.path)
    }
    static func isCopyName(_ name: String) -> Bool {
        let stem = NusyFileMatch.fold((name as NSString).deletingPathExtension)
        return stem.range(of: #"(?:\(\d+\)|[ _-]copia(?: \d+)?|[ _-]copy(?: \d+)?|^(?:copia|copy) (?:de|of) .+|[ _]\d{1})$"#, options: .regularExpression) != nil
    }
    private static func hash(_ path: String, upTo limit: Int) -> Data? {
        guard let f = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? f.close() }
        var h = SHA256(), left = limit
        while left > 0 {
            guard let chunk = try? f.read(upToCount: min(1 << 20, left)), !chunk.isEmpty else { break }
            h.update(data: chunk)
            left -= chunk.count
        }
        return Data(h.finalize())
    }
}
