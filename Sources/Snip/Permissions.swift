import AppKit
import ApplicationServices
import CoreGraphics

/// Accessibility and Input Monitoring. (Automation for Finder is asked by macOS the first
/// time Snip talks to Finder.)
enum Permissions {
    static var accessibilityGranted: Bool { AXIsProcessTrusted() }
    static var inputMonitoringGranted: Bool { CGPreflightListenEventAccess() }
    static var allGranted: Bool { accessibilityGranted && inputMonitoringGranted }

    /// Shows the system prompts for whatever is still missing.
    static func requestAll() {
        if !accessibilityGranted {
            // "AXTrustedCheckOptionPrompt" is the value of kAXTrustedCheckOptionPrompt.
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        if !inputMonitoringGranted {
            _ = CGRequestListenEventAccess()
        }
    }

    static func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    static func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy") {
            NSWorkspace.shared.open(url)
        }
    }
}

enum FinderApp {
    /// Snip's popups take focus; give it back so ⌘X and ⌘V keep working straight away.
    static func activate() {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
    }
}
