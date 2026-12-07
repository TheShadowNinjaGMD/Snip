import SwiftUI
import AppKit
import SnipCore

/// "“name” already exists": Keep both, Replace or Skip. Native Liquid Glass.
struct ClashView: View {
    let name: String
    let onAnswer: (ClashAnswer) -> Void
    @State private var dontAskAgain = false

    var body: some View {
        GlassEffectContainer {
            VStack(spacing: 14) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 30))
                    .foregroundStyle(.orange)
                Text("“\(name)” already exists in this folder")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                Text("What should Snip do with the file you’re moving?")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button("Skip") { answer(.skip) }
                        .buttonStyle(.glass)
                        .keyboardShortcut(.cancelAction)
                    Button("Replace") { answer(.replace) }
                        .buttonStyle(.glass)
                        .help("The existing file goes to the Trash")
                    Button("Keep Both") { answer(.keepBoth) }
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                }
                .controlSize(.large)
                Toggle("Don’t ask again", isOn: $dontAskAgain)
                    .toggleStyle(.checkbox)
                    .font(.callout)
            }
            .padding(22)
            .frame(width: 400)
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
        }
    }

    private func answer(_ choice: ClashChoice) {
        onAnswer(ClashAnswer(choice: choice, dontAskAgain: dontAskAgain))
    }
}

/// A borderless panel that can still take keyboard focus (Return, Escape).
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class ClashPrompter: ClashPrompting {
    private var panel: NSPanel?
    private var continuation: CheckedContinuation<ClashAnswer, Never>?

    func ask(name: String) async -> ClashAnswer {
        await withCheckedContinuation { continuation in
            self.continuation = continuation

            let host = NSHostingView(rootView: ClashView(name: name) { [weak self] answer in
                self?.finish(with: answer)
            })
            let panel = KeyablePanel(contentRect: .zero,
                                     styleMask: [.borderless],
                                     backing: .buffered,
                                     defer: false)
            panel.contentView = host
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            host.layoutSubtreeIfNeeded()
            panel.setContentSize(host.fittingSize)
            panel.center()

            self.panel = panel
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
        }
    }

    private func finish(with answer: ClashAnswer) {
        guard let continuation else { return }
        self.continuation = nil
        panel?.orderOut(nil)
        panel = nil
        FinderApp.activate()
        continuation.resume(returning: answer)
    }
}

#if DEBUG
#Preview("Name clash") {
    ClashView(name: "photo.png", onAnswer: { _ in })
        .padding(40)
}
#endif
