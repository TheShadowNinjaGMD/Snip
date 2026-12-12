import Foundation

public enum Shortcut { case cut, copy, paste }

public struct KeyContext {
    public let frontmostIsFinder: Bool
    public let isEditingText: Bool
    public let shelfIsEmpty: Bool
    /// Setting: pasting a copy in another app also cancels the cut.
    public let otherAppsCancelCut: Bool

    public init(frontmostIsFinder: Bool, isEditingText: Bool, shelfIsEmpty: Bool,
                otherAppsCancelCut: Bool = false) {
        self.frontmostIsFinder = frontmostIsFinder
        self.isEditingText = isEditingText
        self.shelfIsEmpty = shelfIsEmpty
        self.otherAppsCancelCut = otherAppsCancelCut
    }
}

public enum KeyAction: Equatable {
    case swallowAndCut
    case swallowAndPaste
    /// A copy was pressed while files were waiting: cancel the cut, let the copy happen.
    case clearShelfAndPassThrough
    /// ⌘V in another app with "cancel the cut" on: the app pastes the clipboard copy,
    /// so the shelf is cleared but the clipboard is left alone.
    case clearShelfKeepClipboard
    case passThrough
}

/// What Snip does with a key press. Pure, so it can be tested without a keyboard.
public func decide(_ shortcut: Shortcut, _ context: KeyContext) -> KeyAction {
    // Any other app: the keys always go through, so it pastes a copy from the clipboard.
    // Snip never moves or deletes anything there; at most it cancels the cut (a setting).
    guard context.frontmostIsFinder else {
        if shortcut == .paste, context.otherAppsCancelCut, !context.shelfIsEmpty {
            return .clearShelfKeepClipboard
        }
        return .passThrough
    }
    guard !context.isEditingText else { return .passThrough }
    switch shortcut {
    case .cut:
        return .swallowAndCut
    case .paste:
        return context.shelfIsEmpty ? .passThrough : .swallowAndPaste
    case .copy:
        return context.shelfIsEmpty ? .passThrough : .clearShelfAndPassThrough
    }
}
