import SwiftUI
import AppKit
import SnipCore

/// The shelf panel: "Cut", a count, the files waiting, and a hint. Native Liquid Glass.
struct ShelfView: View {
    let shelf: Shelf
    let onClose: () -> Void

    var body: some View {
        let preview = shelf.preview(limit: 5)

        GlassEffectContainer {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "scissors")
                        .font(.title3)
                        .foregroundStyle(.orange)
                    Text("Cut")
                        .font(.headline)
                    Spacer()
                    Text("\(shelf.items.count)")
                        .font(.caption.bold())
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(.orange.opacity(0.22), in: .capsule)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
                    .help("Cancel the cut")
                    .accessibilityLabel("Cancel the cut")
                }

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(preview.shown) { item in
                        HStack(spacing: 8) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                                .resizable()
                                .frame(width: 18, height: 18)
                            Text(item.url.lastPathComponent)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    if preview.hidden > 0 {
                        Text("+\(preview.hidden) more")
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 6) {
                    keycap("⌘")
                    keycap("V")
                    Text("in the destination folder to move")
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
            }
            .padding(16)
            .frame(width: 360, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
        }
    }

    private func keycap(_ symbol: String) -> some View {
        Text(symbol)
            .font(.callout.weight(.semibold))
            .frame(minWidth: 26, minHeight: 22)
            .glassEffect(.regular, in: .rect(cornerRadius: 7))
    }
}

/// Floating, non-activating panel under the menu bar. Shows when the shelf has files, hides when empty.
@MainActor
final class ShelfPanelController: ShelfPresenting {
    private let shelf: Shelf
    private let panel: NSPanel
    private let host: NSHostingView<ShelfView>

    init(shelf: Shelf, onClose: @escaping () -> Void) {
        self.shelf = shelf
        host = NSHostingView(rootView: ShelfView(shelf: shelf, onClose: onClose))
        panel = NSPanel(contentRect: .zero,
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered,
                        defer: false)
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    }

    func shelfChanged() {
        guard !shelf.items.isEmpty else {
            panel.orderOut(nil)
            return
        }
        refit()
        panel.orderFrontRegardless()
        // SwiftUI redraws the rows on the next turn of the run loop; size again after that.
        Task { @MainActor [weak self] in self?.refit() }
    }

    private func refit() {
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        guard let screen = NSScreen.main else { return }
        let area = screen.visibleFrame
        let origin = NSPoint(x: area.midX - size.width / 2, y: area.maxY - size.height - 8)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }
}

#if DEBUG
@MainActor
private func previewShelf(count: Int) -> Shelf {
    let store = ShelfStore(fileURL: FileManager.default.temporaryDirectory
        .appendingPathComponent("snip-preview-\(UUID().uuidString).json"))
    let shelf = Shelf(store: store)
    let names = ["Hennessey F5 Venom Evolution Evo copy.png", "rimacnevera.jpeg", "tuff.pages"]
    shelf.replace(with: (0..<count).map {
        URL(fileURLWithPath: "/tmp/\($0 < names.count ? names[$0] : "File \($0).txt")")
    })
    return shelf
}

#Preview("Two files") {
    ShelfView(shelf: previewShelf(count: 2), onClose: {})
        .padding(40)
}

#Preview("300 files") {
    ShelfView(shelf: previewShelf(count: 300), onClose: {})
        .padding(40)
}
#endif
