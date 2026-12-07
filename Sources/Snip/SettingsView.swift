import SwiftUI
import AppKit
import ServiceManagement
import SnipCore

struct SettingsView: View {
    @AppStorage(AppSettings.askOnClashKey) private var askOnClash = true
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

            Section {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: setLaunchAtLogin
                ))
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
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            // Fall through: show whatever macOS says the state really is.
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView())
            let window = NSWindow(contentViewController: host)
            window.title = "Snip Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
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
