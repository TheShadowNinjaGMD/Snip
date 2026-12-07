import Foundation

public enum ClashChoice: Equatable { case keepBoth, replace, skip }

/// Asked once per file whose name is already taken in the destination.
public typealias ClashResolver = (_ name: String) async -> ClashChoice

public struct MovedFile: Equatable {
    public let from: URL
    public let to: URL
    /// Where the file that used to be at `to` went in the Trash (only after Replace).
    public let trashedExisting: URL?

    public init(from: URL, to: URL, trashedExisting: URL?) {
        self.from = from
        self.to = to
        self.trashedExisting = trashedExisting
    }
}

public struct FailedMove: Equatable {
    public let url: URL
    public let reason: String

    public init(url: URL, reason: String) {
        self.url = url
        self.reason = reason
    }
}

public struct MoveOutcome {
    public var moved: [MovedFile] = []
    /// Not moved, and nothing went wrong: the user chose Skip, the file was already
    /// in the destination, or it no longer exists.
    public var skipped: [URL] = []
    public var failed: [FailedMove] = []
    /// The files the user chose to Skip. (Also listed in `skipped`.)
    public var declined: [URL] = []

    public init() {}
}

public struct FileMover {
    private let fm: FileManager

    public init(fileManager: FileManager = .default) {
        self.fm = fileManager
    }

    /// `name` if free in `directory`, otherwise "name 2", "name 3" ... (number goes before the extension).
    /// Folders get the number at the very end; "a.tar.gz" becomes "a 2.tar.gz".
    public func uniqueURL(for name: String, in directory: URL, isDirectory: Bool = false) -> URL {
        let first = directory.appendingPathComponent(name)
        guard exists(first) else { return first }
        let (base, ext) = isDirectory ? (name, "") : Self.splitName(name)
        var n = 2
        while true {
            let candidate = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            let url = directory.appendingPathComponent(candidate)
            if !exists(url) { return url }
            n += 1
        }
    }

    private static func splitName(_ name: String) -> (base: String, ext: String) {
        let ns = name as NSString
        var ext = ns.pathExtension
        var base = ns.deletingPathExtension
        if !ext.isEmpty, (base as NSString).pathExtension.lowercased() == "tar" {
            ext = "tar." + ext
            base = (base as NSString).deletingPathExtension
        }
        return (base, ext)
    }

    public func move(_ sources: [URL], into destination: URL, resolve: ClashResolver) async -> MoveOutcome {
        var outcome = MoveOutcome()
        let dest = destination.standardizedFileURL

        for source in sources {
            let src = source.standardizedFileURL

            guard exists(src) else {
                outcome.skipped.append(source)
                continue
            }
            if dest.path == src.path || dest.path.hasPrefix(src.path + "/") {
                outcome.failed.append(FailedMove(url: source, reason: "A folder can't be moved into itself."))
                continue
            }
            if src.deletingLastPathComponent().standardizedFileURL.path == dest.path {
                outcome.skipped.append(source)
                continue
            }

            var target = dest.appendingPathComponent(src.lastPathComponent)
            var trashed: URL?

            if exists(target) {
                switch await resolve(src.lastPathComponent) {
                case .skip:
                    outcome.skipped.append(source)
                    outcome.declined.append(source)
                    continue
                case .keepBoth:
                    let isDirectory = (try? src.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
                    target = uniqueURL(for: src.lastPathComponent, in: dest, isDirectory: isDirectory)
                case .replace:
                    var resulting: NSURL?
                    do {
                        try fm.trashItem(at: target, resultingItemURL: &resulting)
                        trashed = resulting as URL?
                    } catch {
                        outcome.failed.append(FailedMove(url: source, reason: error.localizedDescription))
                        continue
                    }
                }
            }

            do {
                try fm.moveItem(at: src, to: target)
                outcome.moved.append(MovedFile(from: src, to: target, trashedExisting: trashed))
            } catch {
                if let trashed { try? fm.moveItem(at: trashed, to: target) }   // put the old file back
                outcome.failed.append(FailedMove(url: source, reason: error.localizedDescription))
            }
        }
        return outcome
    }

    /// Moves every file back (and restores any file Replace sent to the Trash).
    public func undo(_ moved: [MovedFile]) -> [FailedMove] {
        var failed: [FailedMove] = []
        for file in moved.reversed() {
            do {
                guard !exists(file.from) else {
                    failed.append(FailedMove(url: file.to, reason: "Something is already at the original location."))
                    continue
                }
                try fm.moveItem(at: file.to, to: file.from)
                if let trashed = file.trashedExisting {
                    try fm.moveItem(at: trashed, to: file.to)
                }
            } catch {
                failed.append(FailedMove(url: file.to, reason: error.localizedDescription))
            }
        }
        return failed
    }

    /// True for anything on disk, including broken symlinks.
    private func exists(_ url: URL) -> Bool {
        (try? fm.attributesOfItem(atPath: url.path)) != nil
    }
}
