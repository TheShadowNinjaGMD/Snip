import Foundation

public final class AppSettings {
    private let defaults: UserDefaults
    public static let askOnClashKey = "askOnClash"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Self.askOnClashKey: true])
    }

    /// Show the Keep both / Replace / Skip popup when a file with the same name exists.
    public var askOnClash: Bool {
        get { defaults.bool(forKey: Self.askOnClashKey) }
        set { defaults.set(newValue, forKey: Self.askOnClashKey) }
    }
}

public struct ClashAnswer {
    public let choice: ClashChoice
    public let dontAskAgain: Bool

    public init(choice: ClashChoice, dontAskAgain: Bool) {
        self.choice = choice
        self.dontAskAgain = dontAskAgain
    }
}

@MainActor
public protocol ClashPrompting {
    func ask(name: String) async -> ClashAnswer
}

/// The shelf panel: shows itself when the shelf has files, hides when it's empty.
@MainActor
public protocol ShelfPresenting {
    func shelfChanged()
}

/// Something went wrong that the user should hear about.
public struct Problem: Equatable {
    public let text: String
    /// True when the fix is allowing Snip to control Finder in System Settings.
    public let needsAutomation: Bool

    public init(text: String, needsAutomation: Bool = false) {
        self.text = text
        self.needsAutomation = needsAutomation
    }
}

@MainActor
public final class AppController {
    private let shelf: Shelf
    private let bridge: FinderBridge
    private let mover: FileMover
    private let panel: ShelfPresenting
    private let prompter: ClashPrompting
    private let settings: AppSettings

    public private(set) var lastMove: [MovedFile] = []
    public var canUndo: Bool { !lastMove.isEmpty }

    /// Called when Finder can't be reached or files couldn't be moved. The app shows an alert.
    public var onProblem: (Problem) -> Void = { _ in }

    public init(shelf: Shelf, bridge: FinderBridge, mover: FileMover,
                panel: ShelfPresenting, prompter: ClashPrompting, settings: AppSettings) {
        self.shelf = shelf
        self.bridge = bridge
        self.mover = mover
        self.panel = panel
        self.prompter = prompter
        self.settings = settings
    }

    public func handle(_ action: KeyAction) async {
        switch action {
        case .passThrough: break
        case .clearShelfAndPassThrough: clearShelf()
        case .swallowAndCut: await cut()
        case .swallowAndPaste: await paste()
        }
    }

    public func clearShelf() {
        shelf.clear()
        panel.shelfChanged()
    }

    public func undoLastMove() {
        guard canUndo else { return }
        _ = mover.undo(lastMove)
        lastMove = []
    }

    private func cut() async {
        let urls: [URL]
        do {
            urls = try await bridge.selection()
        } catch {
            onProblem(Self.problem(for: error))   // the shelf stays as it was
            return
        }
        guard !urls.isEmpty else { return }       // nothing selected: not a problem
        shelf.replace(with: urls)
        panel.shelfChanged()
    }

    private func paste() async {
        shelf.prune()
        let sources = shelf.items.map(\.url)
        guard !sources.isEmpty else {
            panel.shelfChanged()
            return
        }
        let destination: URL
        do {
            destination = try await bridge.frontWindowFolder()
        } catch {
            onProblem(Self.problem(for: error))
            return
        }

        let outcome = await mover.move(sources, into: destination) { [self] name in
            guard settings.askOnClash else { return .keepBoth }
            let answer = await prompter.ask(name: name)
            if answer.dontAskAgain { settings.askOnClash = false }
            return answer.choice
        }

        if !outcome.moved.isEmpty { lastMove = outcome.moved }
        // Only files that failed to move stay on the shelf.
        shelf.replace(with: outcome.failed.map(\.url))
        panel.shelfChanged()

        if let first = outcome.failed.first {
            let count = outcome.failed.count
            let what = count == 1 ? "1 item" : "\(count) items"
            onProblem(Problem(text: "Couldn’t move \(what): \(first.reason)"))
        }
    }

    private static func problem(for error: Error) -> Problem {
        switch error as? FinderBridgeError {
        case .automationDenied:
            return Problem(text: "Snip needs permission to control Finder. Allow Snip under System Settings → Privacy & Security → Automation.",
                           needsAutomation: true)
        case .scriptFailed(let message):
            return Problem(text: "Finder couldn’t answer: \(message)")
        case nil:
            return Problem(text: error.localizedDescription)
        }
    }
}
