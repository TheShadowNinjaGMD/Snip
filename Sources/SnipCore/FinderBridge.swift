import Foundation

public enum FinderBridgeError: Error, Equatable {
    /// The user said no to (or hasn't granted) Automation access to Finder.
    case automationDenied
    case scriptFailed(String)
}

/// Asks Finder what is selected and which folder is open.
public protocol FinderBridge {
    func selection() async throws -> [URL]
    func frontWindowFolder() async throws -> URL
}

public struct AppleScriptFinderBridge: FinderBridge {
    public init() {}

    /// One POSIX path per line, as the scripts below print them.
    public static func parsePaths(_ output: String) -> [URL] {
        output
            .split(whereSeparator: \.isNewline)
            .map { URL(fileURLWithPath: String($0)) }
    }

    public func selection() async throws -> [URL] {
        let out = try await Self.run("""
        tell application "Finder"
            set theSelection to selection as alias list
            set out to ""
            repeat with f in theSelection
                set out to out & POSIX path of (f as alias) & linefeed
            end repeat
            return out
        end tell
        """)
        return Self.parsePaths(out)
    }

    public func frontWindowFolder() async throws -> URL {
        let out = try await Self.run("""
        tell application "Finder"
            if (count of windows) > 0 then
                set theFolder to target of front window
            else
                set theFolder to desktop
            end if
            return POSIX path of (theFolder as alias)
        end tell
        """)
        guard let folder = Self.parsePaths(out).first else {
            throw FinderBridgeError.scriptFailed("Finder returned no folder.")
        }
        return folder
    }

    /// NSAppleScript isn't thread-safe, so it runs on the main thread. Finder answers fast.
    @MainActor
    private static func run(_ source: String) throws -> String {
        guard let script = NSAppleScript(source: source) else {
            throw FinderBridgeError.scriptFailed("Couldn't compile the script.")
        }
        var errorInfo: NSDictionary?
        let result = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            // -1743: not allowed to send Apple events to Finder
            if (errorInfo[NSAppleScript.errorNumber] as? Int) == -1743 {
                throw FinderBridgeError.automationDenied
            }
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "Unknown error."
            throw FinderBridgeError.scriptFailed(message)
        }
        return result.stringValue ?? ""
    }
}
