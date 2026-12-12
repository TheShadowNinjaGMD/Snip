import Foundation

/// What happens to the cut after ⌘V in an app other than Finder (which pastes a copy).
public enum OtherAppPaste: String, CaseIterable {
    case keepCut, cancelCut
}

public final class AppSettings {
    private let defaults: UserDefaults
    public static let askOnClashKey = "askOnClash"
    public static let playCutSoundKey = "playCutSound"
    public static let hideMenuBarIconKey = "hideMenuBarIcon"
    public static let copyOnCutKey = "copyOnCut"
    public static let otherAppPasteKey = "otherAppPaste"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Self.askOnClashKey: true, Self.playCutSoundKey: true, Self.hideMenuBarIconKey: false,
            Self.copyOnCutKey: true, Self.otherAppPasteKey: OtherAppPaste.keepCut.rawValue])
    }

    /// Also put the cut files on the clipboard, so other apps can paste a copy.
    public var copyOnCut: Bool {
        get { defaults.bool(forKey: Self.copyOnCutKey) }
        set { defaults.set(newValue, forKey: Self.copyOnCutKey) }
    }

    /// After ⌘V in another app: keep the cut on the shelf, or cancel it.
    public var otherAppPaste: OtherAppPaste {
        get { OtherAppPaste(rawValue: defaults.string(forKey: Self.otherAppPasteKey) ?? "") ?? .keepCut }
        set { defaults.set(newValue.rawValue, forKey: Self.otherAppPasteKey) }
    }

    /// Hide Snip's menu bar icon. Open Snip again from Applications to get Settings back.
    public var hideMenuBarIcon: Bool {
        get { defaults.bool(forKey: Self.hideMenuBarIconKey) }
        set { defaults.set(newValue, forKey: Self.hideMenuBarIconKey) }
    }

    /// Play a short sound when files go on the shelf.
    public var playCutSound: Bool {
        get { defaults.bool(forKey: Self.playCutSoundKey) }
        set { defaults.set(newValue, forKey: Self.playCutSoundKey) }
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

    /// Called after files were put on the shelf (the app plays the cut sound here).
    public var onCut: () -> Void = {}

    /// Puts file URLs on the system clipboard (the app wires this to NSPasteboard).
    public var writeToClipboard: ([URL]) -> Void = { _ in }

    /// Empties the clipboard, only if it still holds what Snip put there.
    public var clearClipboard: () -> Void = {}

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
        case .clearShelfKeepClipboard: clearShelf(keepingClipboard: true)
        case .swallowAndCut: await cut()
        case .swallowAndPaste: await paste()
        }
    }

    public func clearShelf(keepingClipboard: Bool = false) {
        shelf.clear()
        if !keepingClipboard { clearClipboard() }
        panel.shelfChanged()
    }

    public func undoLastMove() {
        guard canUndo else { return }
        let failed = mover.undo(lastMove)
        // Keep the moves that couldn't be undone so Undo can be tried again.
        lastMove = lastMove.filter { move in failed.contains { $0.url == move.to } }
        if let first = failed.first {
            onProblem(Problem(text: "Couldn’t move a file back: \(first.reason)"))
        }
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
        if settings.copyOnCut { writeToClipboard(urls) }
        onCut()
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

        if !outcome.moved.isEmpty {
            lastMove = outcome.moved
            clearClipboard()   // the originals are gone, so a clipboard copy would point nowhere
        }
        // Files that failed to move, or that the user chose to skip, stay on the shelf.
        shelf.replace(with: outcome.failed.map(\.url) + outcome.declined)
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
