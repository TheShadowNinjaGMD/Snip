import AppKit
import ApplicationServices

enum AccessibilityProbe {
    private static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]

    /// True when the focused element in Finder is somewhere you type text (renaming a file,
    /// the search field). Snip then leaves ⌘X and ⌘V alone.
    ///
    /// If Accessibility can't answer, this says true: passing the key through (no cut)
    /// is better than swallowing it while the user is typing.
    static func isEditingText() -> Bool {
        let element: AXUIElement
        if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first {
            element = AXUIElementCreateApplication(finder.processIdentifier)
        } else {
            element = AXUIElementCreateSystemWide()
        }
        // This runs inside the key event tap: never wait long.
        AXUIElementSetMessagingTimeout(element, 0.25)

        var focused: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &focused) {
        case .success: break
        case .noValue: return false      // nothing is focused
        default: return true             // can't tell
        }
        guard let focused else { return false }

        var role: CFTypeRef?
        switch AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXRoleAttribute as CFString, &role) {
        case .success: break
        case .noValue: return false
        default: return true
        }
        guard let roleName = role as? String else { return false }
        return textRoles.contains(roleName)
    }
}
