import Foundation
import Observation

public enum SnipCoreInfo { public static let name = "SnipCore" }

public struct ShelfItem: Codable, Equatable, Hashable, Identifiable {
    public let url: URL
    public var id: URL { url }
    public init(url: URL) { self.url = url }
}

/// Saves the shelf as a JSON array of file paths.
public struct ShelfStore {
    public let fileURL: URL

    public init(fileURL: URL) { self.fileURL = fileURL }

    /// Returns an empty list when the file is missing or can't be read.
    public func load() -> [URL] {
        guard let data = try? Data(contentsOf: fileURL),
              let paths = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return paths.map { URL(fileURLWithPath: $0) }
    }

    public func save(_ urls: [URL]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(urls.map(\.path))
        try data.write(to: fileURL, options: .atomic)
    }
}

@MainActor
@Observable
public final class Shelf {
    public private(set) var items: [ShelfItem]
    @ObservationIgnored private let store: ShelfStore

    public init(store: ShelfStore) {
        self.store = store
        self.items = store.load().map(ShelfItem.init(url:))
    }

    /// Swaps the shelf's contents. Duplicates are dropped, first one wins.
    public func replace(with urls: [URL]) {
        var seen = Set<URL>()
        items = urls.filter { seen.insert($0).inserted }.map(ShelfItem.init(url:))
        persist()
    }

    public func clear() {
        items = []
        persist()
    }

    /// Drops files that no longer exist.
    public func prune() {
        let kept = items.filter { FileManager.default.fileExists(atPath: $0.url.path) }
        guard kept.count != items.count else { return }
        items = kept
        persist()
    }

    /// The first `limit` items, and how many more there are.
    public func preview(limit: Int) -> (shown: [ShelfItem], hidden: Int) {
        let shown = Array(items.prefix(limit))
        return (shown, items.count - shown.count)
    }

    private func persist() {
        try? store.save(items.map(\.url))
    }
}
