import SwiftUI
import AppKit
import SnipCore

enum MenuBarIcon {
    /// Template image built from Resources/MenuBarIcon.pdf (falls back to a system scissors).
    static var image: NSImage {
        let img: NSImage
        if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf"),
           let loaded = NSImage(contentsOf: url) {
            img = loaded
        } else {
            img = NSImage(systemSymbolName: "scissors", accessibilityDescription: "Snip") ?? NSImage()
        }
        img.isTemplate = true
        let ratio = img.size.height > 0 ? img.size.width / img.size.height : 1
        img.size = NSSize(width: 18 * ratio, height: 18)
        return img
    }
}

/// Lets the shelf panel's close button reach the controller, which is created after the panel.
@MainActor
private final class ActionBox {
    var action: () -> Void = {}
}

/// Remembers the pasteboard change count of Snip's own clipboard write.
final class ClipboardMarker { var changeCount: Int? }

/// Owns everything and wires it together.
@MainActor
@Observable
final class AppModel {
    private(set) var canUndo = false
    private(set) var permissionsMissing = false

    private let shelf: Shelf
    private let panel: ShelfPanelController
    private let controller: AppController
    private let settings: AppSettings
    private let settingsWindow = SettingsWindowController()
    private var interceptor: KeyInterceptor?
    private var busy = false

    init() {
        let supportDirectory = URL.applicationSupportDirectory.appending(path: "Snip", directoryHint: .isDirectory)
        let shelf = Shelf(store: ShelfStore(fileURL: supportDirectory.appending(path: "shelf.json")))
        shelf.prune()

        let settings = AppSettings()
        let closeBox = ActionBox()
        let panel = ShelfPanelController(shelf: shelf, onClose: { closeBox.action() })
        let controller = AppController(shelf: shelf,
                                       bridge: AppleScriptFinderBridge(),
                                       mover: FileMover(),
                                       panel: panel,
                                       prompter: ClashPrompter(),
                                       settings: settings)
        closeBox.action = { [controller] in controller.clearShelf() }
        controller.onProblem = { problem in AppModel.show(problem) }
        controller.onCut = {
            if settings.playCutSound { NSSound(named: "Pop")?.play() }
        }

        // Clipboard: ⌘X also copies the files so other apps can paste a copy. The change count
        // is remembered so a clipboard that has since been replaced is never cleared.
        let clipboard = ClipboardMarker()
        controller.writeToClipboard = { urls in
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects(urls.map { $0 as NSURL } as [NSPasteboardWriting])
            clipboard.changeCount = pasteboard.changeCount
        }
        controller.clearClipboard = {
            guard let count = clipboard.changeCount else { return }
            clipboard.changeCount = nil
            if NSPasteboard.general.changeCount == count { NSPasteboard.general.clearContents() }
        }

        self.shelf = shelf
        self.panel = panel
        self.controller = controller
        self.settings = settings
    }

    func start() {
        panel.shelfChanged()   // bring back a shelf left over from last time
        if !Permissions.allGranted { Permissions.requestAll() }

        interceptor = KeyInterceptor(
            shelfIsEmpty: { [shelf] in
                shelf.prune()   // files deleted since the cut must not hijack a normal ⌘V
                return shelf.items.isEmpty
            },
            otherAppsCancelCut: { [settings] in settings.otherAppPaste == .cancelCut },
            perform: { [weak self] action in self?.perform(action) }
        )
        if interceptor?.start() == true { return }

        // Permissions aren't granted yet: keep trying until they are.
        permissionsMissing = true
        Task {
            while interceptor?.start() != true {
                try? await Task.sleep(for: .seconds(2))
            }
            permissionsMissing = false
        }
    }

    func undo() {
        controller.undoLastMove()
        canUndo = controller.canUndo
    }

    func grantPermissions() {
        Permissions.requestAll()
        Permissions.openSystemSettings()
    }

    func showSettings() {
        settingsWindow.show()
    }

    private static func show(_ problem: Problem) {
        NSSound.beep()
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Snip couldn’t finish"
        alert.informativeText = problem.text
        if problem.needsAutomation {
            alert.addButton(withTitle: "Open Settings")
            alert.addButton(withTitle: "Cancel")
        }
        let response = alert.runModal()
        if problem.needsAutomation && response == .alertFirstButtonReturn {
            Permissions.openAutomationSettings()
        } else {
            FinderApp.activate()
        }
    }

    private func perform(_ action: KeyAction) {
        guard !busy else { return }   // one cut or paste at a time (the clash popup may be open)
        busy = true
        Task {
            await controller.handle(action)
            canUndo = controller.canUndo
            busy = false
        }
    }
}

@MainActor
private let model = AppModel()

/// Opening Snip again (from Applications or Spotlight) shows Settings, which is the way back
/// when the menu bar icon is hidden.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Task { @MainActor in model.showSettings() }
        return false
    }
}

@main
struct SnipApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(AppSettings.hideMenuBarIconKey) private var hideMenuBarIcon = false

    init() {
        // `Snip --print-selection` checks that Automation access to Finder works.
        if CommandLine.arguments.contains("--print-selection") {
            Task {
                do {
                    let urls = try await AppleScriptFinderBridge().selection()
                    urls.forEach { print($0.path) }
                    exit(0)
                } catch {
                    FileHandle.standardError.write(Data("Error: \(error)\n".utf8))
                    exit(1)
                }
            }
            return
        }
        Task { @MainActor in model.start() }
    }

    var body: some Scene {
        MenuBarExtra(isInserted: Binding(get: { !hideMenuBarIcon }, set: { hideMenuBarIcon = !$0 })) {
            Button("Undo Last Move") { model.undo() }
                .disabled(!model.canUndo)
            if model.permissionsMissing {
                Button("Grant Permissions…") { model.grantPermissions() }
            }
            Divider()
            Button("Settings…") { model.showSettings() }
                .keyboardShortcut(",")
            Button("Quit Snip") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
    }
}
