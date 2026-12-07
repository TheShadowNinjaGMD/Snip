import ApplicationServices

enum AccessibilityProbe {
    private static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]

    /// True when the focused element, in any app, is somewhere you type text
    /// (renaming a file, the Finder search field). Snip then leaves ⌘X and ⌘V alone.
    static func isEditingText() -> Bool {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused else { return false }

        var role: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXRoleAttribute as CFString, &role) == .success,
              let roleName = role as? String else { return false }
        return textRoles.contains(roleName)
    }
}
