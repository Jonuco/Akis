import Foundation

public struct FolderIndex: Sendable {
    public static let extensions: Set<String> = ["jpg", "jpeg", "jfif", "png", "webp", "avif", "bmp", "tga",
        "dng", "cr2", "cr3", "crw", "nef", "nrw", "arw", "srf", "sr2", "raf", "orf", "rw2", "rwl", "raw", "pef", "srw", "3fr", "fff", "iiq", "erf", "mrw", "mos", "kdc", "dcr"]
    public private(set) var files: [URL]
    public private(set) var position: Int
    public var current: URL { files[position] }
    public init(opening requested: URL) throws {
        var url = requested
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            // A folder opens at its first photo in natural order.
            let dir = requested.resolvingSymlinksInPath().standardizedFileURL
            let first = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
                .filter { Self.extensions.contains($0.pathExtension.lowercased()) && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
                .min { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            guard let first else { throw ViewerError.localized(.errorFolderHasNoPhotos) }
            url = first
        }
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        let selected = parent.appendingPathComponent(url.lastPathComponent)
        guard Self.extensions.contains(selected.pathExtension.lowercased()) else {
            throw ViewerError.localized(.errorUnsupportedFormat)
        }
        let siblings = try FileManager.default.contentsOfDirectory(
            at: selected.deletingLastPathComponent(), includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
        var files = siblings.map { URL(fileURLWithPath: $0.path).standardizedFileURL }.filter {
            Self.extensions.contains($0.pathExtension.lowercased()) &&
            (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
        // Preserve explicitly opened hidden files, but do not browse other hidden files.
        guard (try? selected.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { throw ViewerError.localized(.errorFileMissing) }
        if !files.contains(where: { $0.path == selected.path }) { files.append(selected) }
        files.sort { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        self.files = files
        position = files.firstIndex(where: { $0.path == selected.path })!
    }
    public mutating func move(_ offset: Int) {
        position = min(max(position + offset, 0), files.count - 1)
    }
    /// Drops a file (e.g. moved to Trash); position lands on the file that followed it, or the new last one.
    /// Returns false when the folder is now empty and `current` must not be read.
    public mutating func remove(at index: Int) -> Bool {
        guard files.indices.contains(index) else { return !files.isEmpty }
        files.remove(at: index)
        position = max(0, min(index, files.count - 1))
        return !files.isEmpty
    }
}
public enum ViewerError: LocalizedError, Sendable {
    case message(String)
    case localized(L10n.Key)
    public var errorDescription: String? {
        switch self {
        case .message(let text): return text
        case .localized(let key): return L10n.string(key)
        }
    }
}
