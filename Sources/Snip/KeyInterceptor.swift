import AppKit
import CoreGraphics
import SnipCore

/// Watches ⌘X, ⌘C and ⌘V and swallows ⌘X and ⌘V in Finder when Snip handles them.
/// Needs Accessibility and Input Monitoring; `start()` returns false until both are granted.
@MainActor
final class KeyInterceptor {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private let shelfIsEmpty: @MainActor () -> Bool
    private let perform: @MainActor (KeyAction) -> Void
    private let otherAppsCancelCut: @MainActor () -> Bool

    init(shelfIsEmpty: @escaping @MainActor () -> Bool,
         otherAppsCancelCut: @escaping @MainActor () -> Bool = { false },
         perform: @escaping @MainActor (KeyAction) -> Void) {
        self.shelfIsEmpty = shelfIsEmpty
        self.otherAppsCancelCut = otherAppsCancelCut
        self.perform = perform
    }

    func start() -> Bool {
        if tap != nil { return true }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let me = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let interceptor = Unmanaged<KeyInterceptor>.fromOpaque(refcon).takeUnretainedValue()
                // The tap runs on the main run loop, so this is already the main thread.
                let swallow = MainActor.assumeIsolated { interceptor.process(type: type, event: event) }
                return swallow ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: me
        ) else { return false }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
    }

    /// Returns true when the key press must not reach Finder.
    private func process(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard type == .keyDown else { return false }

        // Plain ⌘ only: ⌘⇧V, ⌥⌘V and friends always pass through.
        let modifiers: CGEventFlags = [.maskCommand, .maskShift, .maskAlternate, .maskControl]
        guard event.flags.intersection(modifiers) == .maskCommand else { return false }

        // The typed character, so it also works on non-QWERTY layouts.
        guard let character = NSEvent(cgEvent: event)?.charactersIgnoringModifiers?.lowercased() else { return false }
        let shortcut: Shortcut
        switch character {
        case "x": shortcut = .cut
        case "c": shortcut = .copy
        case "v": shortcut = .paste
        default: return false
        }

        // Other apps are decided too: their keys always pass through (a paste there is a copy
        // from the clipboard), but the setting may cancel the cut afterwards.
        let isFinder = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        let context = KeyContext(frontmostIsFinder: isFinder,
                                 isEditingText: isFinder && AccessibilityProbe.isEditingText(),
                                 shelfIsEmpty: shelfIsEmpty(),
                                 otherAppsCancelCut: otherAppsCancelCut())
        let action = decide(shortcut, context)
        if action == .passThrough { return false }

        let swallow = action == .swallowAndCut || action == .swallowAndPaste
        // Held-down key: swallow the repeats but only act once.
        if swallow && event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return true }

        perform(action)
        return swallow
    }
}
