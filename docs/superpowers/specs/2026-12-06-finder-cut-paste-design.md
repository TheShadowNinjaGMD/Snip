# Snip: design

Name: Snip (chosen by the user). Status: approved.

## Intent

Finder has no real cut and paste for files. The user wants Cmd+X on selected files and Cmd+V in another folder to move them, like Windows. Existing apps (Shear, Vorssaint) do this by rewriting the keystroke into Finder's own move shortcut, Option+Cmd+V. That shortcut is taken on the user's Mac by their pasteboard app (Sol), so this app must not use it.

## Goals

- Cmd+X in Finder puts the selected files on a shelf. Nothing moves yet.
- Cmd+V in a Finder folder moves the shelved files there with a plain move (`FileManager.moveItem`, the same as `mv`).
- A floating shelf panel shows what is waiting.
- Nothing is lost on a name clash. Moves can be undone.

## Non-goals

- No copy-then-delete (the user rejected it; a real move is instant on one disk).
- No use of Finder's Option+Cmd+V.
- Clipboard (updated): ⌘X also writes the cut files to the system pasteboard so other apps can paste a copy. Snip clears it only if it is unchanged since. ⌘V outside Finder always passes through; a setting decides whether the cut then stays on the shelf (default) or is cancelled. Originals are only ever moved in Finder.
- No App Store release, no sandbox.

## Anti-goals (failure even if it technically works)

- Silently overwriting a file that already exists at the destination.
- Cmd+V breaking normal paste when the shelf is empty.
- Cmd+X breaking text cut while renaming a file or typing in a Finder search field.

## Approaches considered

1. Keystroke rewrite to Finder's move shortcut (Shear style). Small, Finder does the work. Rejected by the user: Option+Cmd+V is already used by Sol.
2. Copy via Finder, then delete the originals after checking the copies. Safe but slow for big files and needs verification logic. Rejected by the user in favour of 3.
3. **Chosen:** shelf plus a direct move by the app. Instant on one disk, no verification needed. The cost is that the app owns clash handling and undo.

## Design

**Shelf panel** (from the user's screenshot): a small floating panel that appears under the menu bar when files are cut. Scissors icon and the title "Cut", an orange count badge, a close button, then one row per file (file icon plus name, long names shortened in the middle), and a hint line: "⌘ V in the destination folder to move". It disappears when the shelf is cleared or the move finishes.

**Cut (Cmd+X):** only when Finder is frontmost and no text field is being edited. The app reads the selected items from Finder through Automation, replaces the shelf with them and shows the panel. The key press is swallowed.

**Paste (Cmd+V):** only when Finder is frontmost, no text field is being edited, and the shelf is not empty. The app finds the folder of the front Finder window (the Desktop if no window is open), moves each shelved file there, swallows the key press and clears the shelf. Otherwise Cmd+V passes through untouched.

**Name clash:** when a file with the same name already exists at the destination, a small Liquid Glass popup lets the user choose what to do with that file: Keep both (the moved file becomes "name 2", "name 3" and so on), Replace, or Skip. The popup has a "Don't ask again" option, and Settings has a matching toggle, "Ask when a file already exists". When the toggle is off the popup never appears and the app always keeps both. That default is my call, since "always dismiss" can be read more than one way. Nothing is overwritten unless the user picks Replace. Replace sends the existing file to the Trash rather than deleting it.

**Undo:** the app remembers the last move and offers "Undo last move" from the menu bar item, which moves the files back to where they came from.

**Cancelling a cut:** Cmd+C, a second Cmd+X, or the panel's close button clears the shelf.

**Persistence:** the shelf survives quitting. Files that no longer exist are dropped when the app starts.

**Menu bar item:** the app is menu bar only, with no Dock icon. The item has Undo last move, Settings and Quit. Settings holds launch at login and the name-clash toggle.

**Menu bar icon:** just the scissors, the app icon drawing rotated by arctan(2) = 63.43 degrees counterclockwise so the blades point top right (changed on 2026-12-08; it was the tilted scissors in front of a clipboard). It is a template image (single colour), so macOS tints it for light, dark and the menu bar background. Settings has a "Hide Snip from the menu bar" switch; while hidden, opening Snip again from Applications shows Settings.

**Look:** all UI uses native Liquid Glass (SwiftUI `glassEffect`, glass buttons, and a glass container for the shelf panel and the name-clash popup), with system fonts, colours and spacing, so it follows light and dark mode and the user's accent colour.

## Constraints

- macOS 26 (Tahoe) or later, because Liquid Glass needs it. The user's Mac already runs it (their screenshots show it). Building needs Xcode 26. Swift and SwiftUI, with AppKit where needed (the floating panel and the event tap). This replaces my earlier macOS 14 call.
- Permissions: Input Monitoring and Accessibility for the key interception (an active event tap, since it must swallow keys), and Automation for Finder. Moving files in Desktop, Documents, Downloads or external drives may prompt once per location.
- Not sandboxed.
- Licence: MIT, unless the user prefers GPL.
- Written from scratch; code from Shear and Vorssaint (both GPL-3.0) is not copied.
- I can write the project here but can't compile or run it. The user builds it in Xcode and reports errors back.

## Left to the builder

- Exact panel size, placement and styling (follow the screenshot).
- How to read the Finder selection and front window (AppleScript or ScriptingBridge).
- How to detect that a text field is being edited (Accessibility focused element).
- Project layout: an Xcode project, since it's a menu bar app with permissions and an Info.plist.
