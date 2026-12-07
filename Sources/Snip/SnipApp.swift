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
        img.size = NSSize(width: 16, height: 18)
        return img
    }
}

@main
struct SnipApp: App {
    var body: some Scene {
        MenuBarExtra {
            Button("Quit") { NSApp.terminate(nil) }
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
    }
}
