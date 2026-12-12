import SwiftUI
import AppKit
import ServiceManagement
import SnipCore

struct SettingsView: View {
    @AppStorage(AppSettings.askOnClashKey) private var askOnClash = true
    @AppStorage(AppSettings.playCutSoundKey) private var playCutSound = true
    @AppStorage(AppSettings.copyOnCutKey) private var copyOnCut = true
    @AppStorage(AppSettings.otherAppPasteKey) private var otherAppPaste = OtherAppPaste.keepCut.rawValue
    @AppStorage(AppSettings.hideMenuBarIconKey) private var hideMenuBarIcon = false
    @State private var loginError: String?
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var accessibility = Permissions.accessibilityGranted
    @State private var inputMonitoring = Permissions.inputMonitoringGranted

    var body: some View {
        Form {
            Section {
                Toggle("Ask when a file already exists", isOn: $askOnClash)
                Text("When this is off, Snip keeps both files and names the moved one “name 2”.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Clipboard") {
                Toggle("Also copy the files to the clipboard when you cut", isOn: $copyOnCut)
                Picker("When you press ⌘V in another app", selection: $otherAppPaste) {
                    Text("Paste a copy and keep the cut").tag(OtherAppPaste.keepCut.rawValue)
                    Text("Paste a copy and cancel the cut").tag(OtherAppPaste.cancelCut.rawValue)
                }
                Text("Other apps get a copy of the files. Snip only moves files in Finder, and never touches the originals anywhere else.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Play a sound when you cut", isOn: $playCutSound)
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: setLaunchAtLogin
                ))
                if let loginError {
                    Text(loginError)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                Toggle("Show Snip in the menu bar", isOn: Binding(
                    get: { !hideMenuBarIcon },
                    set: { hideMenuBarIcon = !$0 }
                ))
                Text("Cut and paste keep working when the icon is hidden. To bring the icon or these settings back, open Snip again from your Applications folder.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Permissions") {
                permissionRow("Accessibility", granted: accessibility)
                permissionRow("Input Monitoring", granted: inputMonitoring)
                Button("Open System Settings…") { Permissions.openSystemSettings() }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .onAppear(perform: refreshPermissions)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
        }
    }

    private func permissionRow(_ title: String, granted: Bool) -> some View {
        HStack {
            Text(title)
            Spacer()
            Label(granted ? "Allowed" : "Not allowed",
                  systemImage: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(granted ? .green : .orange)
        }
    }

    private func refreshPermissions() {
        accessibility = Permissions.accessibilityGranted
        inputMonitoring = Permissions.inputMonitoringGranted
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        loginError = nil
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = "Couldn’t change this: \(error.localizedDescription) (Builds signed with “-” can’t be login items; sign with your own certificate.)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private var previousApp: NSRunningApplication?
    private var closeObserver: NSObjectProtocol?

    func show() {
        let frontmost = NSWorkspace.shared.frontmostApplication
        if frontmost != NSRunningApplication.current { previousApp = frontmost }
        if window == nil {
            let host = NSHostingController(rootView: SettingsView())
            let window = NSWindow(contentViewController: host)
            window.title = "Snip Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
            // Hand focus back to the app you came from, so ⌘X and ⌘V work again in Finder.
            closeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.previousApp?.activate() }
            }
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

#if DEBUG
#Preview("Settings") {
    SettingsView()
}
#endif
