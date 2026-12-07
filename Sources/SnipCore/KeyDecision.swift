import Foundation

public enum Shortcut { case cut, copy, paste }

public struct KeyContext {
    public let frontmostIsFinder: Bool
    public let isEditingText: Bool
    public let shelfIsEmpty: Bool

    public init(frontmostIsFinder: Bool, isEditingText: Bool, shelfIsEmpty: Bool) {
        self.frontmostIsFinder = frontmostIsFinder
        self.isEditingText = isEditingText
        self.shelfIsEmpty = shelfIsEmpty
    }
}

public enum KeyAction: Equatable {
    case swallowAndCut
    case swallowAndPaste
    /// A copy was pressed while files were waiting: cancel the cut, let the copy happen.
    case clearShelfAndPassThrough
    case passThrough
}

/// What Snip does with a key press. Pure, so it can be tested without a keyboard.
public func decide(_ shortcut: Shortcut, _ context: KeyContext) -> KeyAction {
    guard context.frontmostIsFinder, !context.isEditingText else { return .passThrough }
    switch shortcut {
    case .cut:
        return .swallowAndCut
    case .paste:
        return context.shelfIsEmpty ? .passThrough : .swallowAndPaste
    case .copy:
        return context.shelfIsEmpty ? .passThrough : .clearShelfAndPassThrough
    }
}
