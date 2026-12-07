# Snip Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A menu bar Mac app that makes Cmd+X and Cmd+V move files in Finder, using a shelf panel and a plain move instead of Finder's Option+Cmd+V.

**Architecture:** A Swift package with two targets. `SnipCore` holds everything testable without a UI (shelf, file mover, key decision table, Finder bridge, settings, the controller that ties them together). `Snip` holds the AppKit and SwiftUI parts (event tap, permissions, Liquid Glass panels, menu bar item). `build.sh` assembles the `.app` bundle, so no `.xcodeproj` is needed.

**Tech Stack:** Swift 6.2 toolchain in Swift 5 language mode, SwiftUI and AppKit, XCTest, `NSAppleScript` for Finder, `CGEventTap` for keys, `SMAppService` for launch at login. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-12-06-finder-cut-paste-design.md`

## Global Constraints

- macOS 26 (Tahoe) or later, because Liquid Glass needs it. Building needs Xcode 26.
- Swift and SwiftUI, with AppKit where needed (the floating panel and the event tap).
- Not sandboxed.
- Licence: MIT.
- Written from scratch; code from Shear and Vorssaint (both GPL-3.0) is not copied.
- Permissions: Input Monitoring and Accessibility for the key interception (an active event tap, since it must swallow keys), and Automation for Finder.
- The system pasteboard is never touched. Finder's Option+Cmd+V is never used.
- Nothing is overwritten unless the user picks Replace. Replace sends the existing file to the Trash.
- Cmd+X and Cmd+V pass through when a text field is being edited. Cmd+V passes through when the shelf is empty.
- Menu bar only, no Dock icon.
- All UI uses native Liquid Glass (SwiftUI `glassEffect`, glass buttons, a glass container for the shelf panel and the name-clash popup), with system fonts, colours and spacing.
- The menu bar icon is a single-colour template image, built from `Resources/MenuBarIcon.svg`.
- Claude can write the project but can't compile or run it in this workspace. Every "Run" step is run by the user in Terminal on their Mac, and the output is pasted back.

## Review Focus

Inputs the spec implies but doesn't spell out. Each has a test in the task that owns the code.

1. Cmd+X with nothing selected in Finder: the shelf and panel stay as they were (Task 6).
2. A shelved file deleted or moved by something else before paste: skipped, no crash, shelf pruned (Tasks 2, 3).
3. Pasting into the folder the files are already in: nothing moves and no "name 2" copies appear (Task 3).
4. A very large selection (hundreds of files): the panel shows a few rows and "+N more", and the badge shows the total (Task 2).
5. A move that can't happen (read-only destination, a folder moved into itself): the original stays put, the item stays on the shelf, and nothing is lost (Tasks 3, 6).

## File Structure

```
Package.swift
build.sh                     assembles build/Snip.app
LICENSE  README.md
Resources/Info.plist         LSUIElement, Automation usage text
Resources/MenuBarIcon.svg    (exists)  MenuBarIcon.pdf (generated)
Sources/SnipCore/
  Shelf.swift                ShelfItem, ShelfStore, Shelf
  FileMover.swift            ClashChoice, MovedFile, FailedMove, MoveOutcome, FileMover
  KeyDecision.swift          Shortcut, KeyContext, KeyAction, decide(_:_:)
  FinderBridge.swift         FinderBridge, AppleScriptFinderBridge
  AppController.swift        AppSettings, ClashAnswer, ClashPrompting, ShelfPresenting, AppController
Sources/Snip/
  SnipApp.swift         @main, menu bar item, wiring
  Permissions.swift          Accessibility, Input Monitoring, Automation checks
  AccessibilityProbe.swift   is a text field being edited?
  KeyInterceptor.swift       the CGEventTap
  ShelfView.swift            Liquid Glass shelf panel + ShelfPanelController
  ClashView.swift            Liquid Glass popup + ClashPrompter
  SettingsView.swift         settings window
Tests/SnipCoreTests/    one test file per core file
```

---

### Task 1: Package skeleton, bundle script and menu bar icon

**Files:**
- Create: `Package.swift`, `build.sh`, `LICENSE`, `README.md`, `Resources/Info.plist`, `Resources/MenuBarIcon.pdf`, `Sources/Snip/SnipApp.swift`, `Sources/SnipCore/Shelf.swift` (empty placeholder `import Foundation`), `Tests/SnipCoreTests/SmokeTests.swift`

**Interfaces:**
- Produces: targets `SnipCore` (library), `Snip` (executable, depends on core), `SnipCoreTests`; `enum MenuBarIcon { static var image: NSImage }` in `SnipApp.swift` (template, 18 pt tall).

- [ ] **Step 1: Write the failing test** in `SmokeTests.swift`: `func testCoreModuleLoads() { XCTAssertEqual(SnipCoreInfo.name, "SnipCore") }`
- [ ] **Step 2: Run** `swift test` — expected: FAIL, `SnipCoreInfo` not found.
- [ ] **Step 3: Write `Package.swift`**: tools version 6.2, `platforms: [.macOS(.v26)]`, `swiftLanguageModes: [.v5]`, the three targets above. Add `public enum SnipCoreInfo { public static let name = "SnipCore" }` to `Shelf.swift`.
- [ ] **Step 4: Run** `swift test` — expected: PASS.
- [ ] **Step 5: Generate the icon PDF** with `rsvg-convert -f pdf Resources/MenuBarIcon.svg -o Resources/MenuBarIcon.pdf`. Keep `make_icon.py` in `Resources/`.
- [ ] **Step 6: Write `Resources/Info.plist`** with `CFBundleIdentifier` `io.github.theshadowninjagmd.snip` (my call), `CFBundleName` and `CFBundleExecutable` `Snip`, `CFBundlePackageType` `APPL`, `CFBundleShortVersionString` `1.0`, `LSUIElement` true, `LSMinimumSystemVersion` `26.0`, and `NSAppleEventsUsageDescription` "Snip asks Finder which files are selected and which folder is open."
- [ ] **Step 7: Write `build.sh`**: `swift build -c release`, create `build/Snip.app/Contents/{MacOS,Resources}`, copy the binary, `Info.plist` and `MenuBarIcon.pdf`, then `codesign --force --sign "${CODESIGN_IDENTITY:--}" build/Snip.app`. Ad-hoc signing (`-`) gives each build a new identity, so macOS forgets granted permissions after a rebuild; README tells the user to set `CODESIGN_IDENTITY` to their Apple Development certificate to keep them.
- [ ] **Step 8: Write `SnipApp.swift`**: `@main struct SnipApp: App` with `MenuBarExtra { Button("Quit") { NSApp.terminate(nil) } } label: { Image(nsImage: MenuBarIcon.image) }`. `MenuBarIcon.image` loads `MenuBarIcon.pdf` from `Bundle.main`, sets `isTemplate = true` and `size = NSSize(width: 16, height: 18)`.
- [ ] **Step 9: Write `LICENSE`** (MIT, "TheShadowNinjaGMD") and a short `README.md` (what it does, `./build.sh`, the three permissions, the signing note).
- [ ] **Step 10: Run** `chmod +x build.sh && ./build.sh && open build/Snip.app` — expected: the scissors-and-clipboard icon appears in the menu bar, no Dock icon, Quit works.
- [ ] **Step 11: Commit**: `git init`, then `git add -A && git commit -m "feat: package skeleton, bundle script and menu bar icon"`.

---

### Task 2: Shelf and its persistence

**Files:**
- Modify: `Sources/SnipCore/Shelf.swift`
- Test: `Tests/SnipCoreTests/ShelfTests.swift`

**Interfaces:**
- Produces:
  - `public struct ShelfItem: Codable, Equatable, Hashable, Identifiable { public let url: URL; public var id: URL { url } }`
  - `public struct ShelfStore { public init(fileURL: URL); public func load() -> [URL]; public func save(_ urls: [URL]) throws }`
  - `@MainActor @Observable public final class Shelf { public private(set) var items: [ShelfItem]; public init(store: ShelfStore); public func replace(with urls: [URL]); public func clear(); public func prune(); public func preview(limit: Int) -> (shown: [ShelfItem], hidden: Int) }`

- [ ] **Step 1: Write the failing tests** (`makeShelf()` helper uses a temp file for the store):
  - `testReplaceSwapsItems`: `replace(with: [a, b])`, then `replace(with: [c])` → `items.map(\.url) == [c]`.
  - `testReplaceDropsDuplicatesKeepingOrder`: `[a, a, b]` → `[a, b]`.
  - `testPersistsAcrossInstances`: replace on one `Shelf`, a new `Shelf` on the same store has the same urls.
  - `testPruneDropsMissingFiles`: with real file `a` and a deleted `b`, `prune()` → `[a]`.
  - `testCorruptStoreLoadsEmpty`: write `"not json"` to the store file, `load()` → `[]`.
  - `testPreviewCapsRows`: 300 items, `preview(limit: 5)` → `shown.count == 5`, `hidden == 295`; 3 items, limit 5 → `hidden == 0`.
  - `testClearEmptiesAndPersists`.
- [ ] **Step 2: Run** `swift test --filter ShelfTests` — expected: FAIL, types not found.
- [ ] **Step 3: Implement** the types above. The store writes JSON (an array of file paths) atomically; `replace`, `clear` and `prune` save after changing. `Shelf.init` loads whatever the store holds without pruning.
- [ ] **Step 4: Run** `swift test --filter ShelfTests` — expected: PASS.
- [ ] **Step 5: Commit**: `git commit -am "feat: shelf with persistence"`.

---

### Task 3: FileMover

**Files:**
- Create: `Sources/SnipCore/FileMover.swift`
- Test: `Tests/SnipCoreTests/FileMoverTests.swift`

**Interfaces:**
- Produces:
  - `public enum ClashChoice: Equatable { case keepBoth, replace, skip }`
  - `public typealias ClashResolver = (_ name: String) async -> ClashChoice`
  - `public struct MovedFile: Equatable { public let from: URL; public let to: URL; public let trashedExisting: URL? }`
  - `public struct FailedMove: Equatable { public let url: URL; public let reason: String }`
  - `public struct MoveOutcome { public var moved: [MovedFile]; public var skipped: [URL]; public var failed: [FailedMove] }`
  - `public struct FileMover { public init(fileManager: FileManager = .default); public func move(_ sources: [URL], into destination: URL, resolve: ClashResolver) async -> MoveOutcome; public func undo(_ moved: [MovedFile]) -> [FailedMove]; public func uniqueURL(for name: String, in directory: URL) -> URL }`
- `skipped` means "not moved, nothing wrong": the user chose Skip, the file is already in the destination, or it no longer exists.

- [ ] **Step 1: Write the failing tests** (temp directories `src`, `dst`; a `touch(_:in:)` helper writes a small file):
  - `testMovesFileAndRemovesSource`: `moved.count == 1`, source gone, `dst/photo.png` exists, resolver never called.
  - `testUniqueURLAddsNumberBeforeExtension`: with `photo.png` present → `photo 2.png`; with `photo.png` and `photo 2.png` → `photo 3.png`; `notes` → `notes 2`; `.env` → `.env 2`.
  - `testKeepBothRenames`: existing `photo.png`, resolver returns `.keepBoth` → `moved[0].to.lastPathComponent == "photo 2.png"`, both files exist.
  - `testReplaceTrashesExisting`: resolver returns `.replace`, `dst/photo.png` holds the new content, `moved[0].trashedExisting` is non-nil and exists.
  - `testSkipLeavesSource`: `.skip` → `skipped == [source]`, source still exists, `moved.isEmpty`.
  - `testSameNameInOneBatch`: `a/x.txt` and `b/x.txt`, resolver `.keepBoth` → `dst` has `x.txt` and `x 2.txt`.
  - `testPasteIntoSameFolderIsNoOp`: source already in `dst` → `skipped == [source]`, resolver not called, no `… 2` file.
  - `testMissingSourceIsSkipped`: deleted source → `skipped`, no crash.
  - `testFolderIntoItselfFails`: folder `D` into `D/sub` → `failed[0].url == D`, `D` intact.
  - `testReadOnlyDestinationFails`: `chmod 0o555` on `dst` → `failed[0].url == source`, source intact (restore permissions in `tearDown`).
  - `testUndoMovesBack`: move, then `undo` → source path exists again, destination gone. With `.replace`, undo also puts the trashed original back at `to`.
- [ ] **Step 2: Run** `swift test --filter FileMoverTests` — expected: FAIL.
- [ ] **Step 3: Implement.** For each source in order: not existing → `skipped`; parent equals destination → `skipped`; destination path inside the source (a folder into itself) → `failed`; target name taken → ask the resolver and act on the answer (`keepBoth` uses `uniqueURL`, `replace` calls `trashItem(at:resultingItemURL:)` on the existing file, `skip` → `skipped`); then `moveItem(at:to:)`, catching errors into `failed`. `moveItem` already copies across disks. Undo moves each file back and restores `trashedExisting` to `to`.
- [ ] **Step 4: Run** `swift test --filter FileMoverTests` — expected: PASS.
- [ ] **Step 5: Commit**: `git add -A && git commit -m "feat: file mover with name-clash handling and undo"`.

---

### Task 4: Key decision table

**Files:**
- Create: `Sources/SnipCore/KeyDecision.swift`
- Test: `Tests/SnipCoreTests/KeyDecisionTests.swift`

**Interfaces:**
- Produces:
  - `public enum Shortcut { case cut, copy, paste }`
  - `public struct KeyContext { public init(frontmostIsFinder: Bool, isEditingText: Bool, shelfIsEmpty: Bool) }`
  - `public enum KeyAction: Equatable { case swallowAndCut, swallowAndPaste, clearShelfAndPassThrough, passThrough }`
  - `public func decide(_ shortcut: Shortcut, _ context: KeyContext) -> KeyAction`

- [ ] **Step 1: Write the failing tests** (a `ctx(finder:editing:empty:)` helper):
  - `testNothingHappensOutsideFinder`: all three shortcuts with `finder: false` → `.passThrough`.
  - `testCut`: Finder, not editing → `.swallowAndCut` (shelf empty or not); editing → `.passThrough`.
  - `testPaste`: shelf empty → `.passThrough`; editing → `.passThrough`; otherwise `.swallowAndPaste`.
  - `testCopy`: shelf not empty and not editing → `.clearShelfAndPassThrough`; shelf empty → `.passThrough`; editing → `.passThrough`.
- [ ] **Step 2: Run** `swift test --filter KeyDecisionTests` — expected: FAIL.
- [ ] **Step 3: Implement** `decide` as a plain `switch`.
- [ ] **Step 4: Run** it again — expected: PASS.
- [ ] **Step 5: Commit**: `git add -A && git commit -m "feat: key decision table"`.

---

### Task 5: Finder bridge

**Files:**
- Create: `Sources/SnipCore/FinderBridge.swift`
- Test: `Tests/SnipCoreTests/FinderBridgeTests.swift`

**Interfaces:**
- Produces:
  - `public enum FinderBridgeError: Error, Equatable { case automationDenied, scriptFailed(String) }`
  - `public protocol FinderBridge { func selection() async throws -> [URL]; func frontWindowFolder() async throws -> URL }`
  - `public struct AppleScriptFinderBridge: FinderBridge { public init(); public static func parsePaths(_ output: String) -> [URL] }`

- [ ] **Step 1: Write the failing tests**:
  - `testParsePathsSplitsLines`: `"/Users/a/b.png\n/Users/a/c d.txt\n"` → two file URLs with paths `/Users/a/b.png` and `/Users/a/c d.txt`.
  - `testParsePathsEmpty`: `""` → `[]`.
  - `testParsePathsStripsTrailingSlash`: `"/Users/a/Folder/"` → path `/Users/a/Folder`, `hasDirectoryPath == true`.
- [ ] **Step 2: Run** `swift test --filter FinderBridgeTests` — expected: FAIL.
- [ ] **Step 3: Implement** `parsePaths`, and the two protocol methods with `NSAppleScript` run off the main thread. `selection()` returns the POSIX paths of Finder's selection joined by newlines (empty when nothing is selected). `frontWindowFolder()` returns the target of the front Finder window, or the Desktop when no window is open. AppleScript error `-1743` maps to `.automationDenied`; any other error to `.scriptFailed(message)`.
- [ ] **Step 4: Run** `swift test --filter FinderBridgeTests` — expected: PASS.
- [ ] **Step 5: Run by hand** after `swift build`: select a file in Finder, run the tiny `swift run` check from the README's "Developing" section (`Snip --print-selection`). Expected: the file's path is printed, and macOS asks once for Automation permission. Add that flag to `SnipApp.swift`.
- [ ] **Step 6: Commit**: `git add -A && git commit -m "feat: Finder bridge via AppleScript"`.

---

### Task 6: Settings and AppController

**Files:**
- Create: `Sources/SnipCore/AppController.swift`
- Test: `Tests/SnipCoreTests/AppControllerTests.swift`

**Interfaces:**
- Consumes: `Shelf`, `FileMover`, `ClashChoice`, `MovedFile`, `FinderBridge`, `KeyAction` from Tasks 2 to 5.
- Produces:
  - `public final class AppSettings { public init(defaults: UserDefaults = .standard); public var askOnClash: Bool }` (default `true`, key `askOnClash`)
  - `public struct ClashAnswer { public init(choice: ClashChoice, dontAskAgain: Bool) }`
  - `@MainActor public protocol ClashPrompting { func ask(name: String) async -> ClashAnswer }`
  - `@MainActor public protocol ShelfPresenting { func shelfChanged() }` (the panel shows itself when the shelf is non-empty and hides when empty)
  - `@MainActor public final class AppController { public init(shelf: Shelf, bridge: FinderBridge, mover: FileMover, panel: ShelfPresenting, prompter: ClashPrompting, settings: AppSettings); public private(set) var lastMove: [MovedFile]; public var canUndo: Bool; public func handle(_ action: KeyAction) async; public func clearShelf(); public func undoLastMove() }`

- [ ] **Step 1: Write the failing tests** (a fake bridge, a fake prompter that records calls, a fake panel that counts `shelfChanged()`; real `FileMover` on temp directories):
  - `testAskOnClashDefaultsTrueAndPersists`: new `AppSettings(defaults:)` on a throwaway suite → `true`; set `false`, a second instance reads `false`.
  - `testCutPutsSelectionOnShelf`: bridge selection `[a, b]`, `handle(.swallowAndCut)` → shelf urls `[a, b]`, panel notified.
  - `testCutWithEmptySelectionLeavesShelfAlone`: shelf already `[a]`, selection `[]` → shelf still `[a]`, panel not notified.
  - `testCutWhenFinderFailsLeavesShelfAlone`: bridge throws `.automationDenied` → shelf unchanged, no crash.
  - `testPasteMovesFilesAndClearsShelf`: shelf `[a]`, destination `dst` → `a` is in `dst`, shelf empty, `canUndo == true`.
  - `testPasteWithEmptyShelfDoesNothing`: no prompter call, `canUndo == false`.
  - `testPasteKeepsFailedItemsOnShelf`: read-only `dst` → shelf still holds the source, file intact.
  - `testClashAsksThenHonoursAnswer`: existing file in `dst`, prompter answers `.replace` → replaced, prompter called once with the file name.
  - `testAskOnClashOffNeverPromptsAndKeepsBoth`: `settings.askOnClash = false` → prompter not called, `photo 2.png` exists.
  - `testDontAskAgainTurnsSettingOff`: prompter answers `(.keepBoth, dontAskAgain: true)` → `settings.askOnClash == false`.
  - `testCopyClearsShelf`: `handle(.clearShelfAndPassThrough)` → shelf empty, panel notified.
  - `testUndoMovesBack`: after a paste, `undoLastMove()` → file back at its source, `canUndo == false`.
  - `testPastePrunesVanishedFiles`: shelf `[a]` with `a` deleted → no crash, shelf empty.
- [ ] **Step 2: Run** `swift test --filter AppControllerTests` — expected: FAIL.
- [ ] **Step 3: Implement.** `handle` does nothing for `.passThrough`; for `.swallowAndCut` it asks the bridge for the selection (ignoring an empty result or a thrown error) and replaces the shelf; for `.swallowAndPaste` it prunes, gets the front window folder, moves the shelf's files with a resolver that returns `.keepBoth` when `settings.askOnClash` is false and otherwise asks the prompter (setting `askOnClash = false` when the answer has `dontAskAgain`), then replaces the shelf with the `failed` urls only and stores `outcome.moved` in `lastMove`. Every shelf change ends with `panel.shelfChanged()`.
- [ ] **Step 4: Run** `swift test` — expected: all core tests PASS.
- [ ] **Step 5: Commit**: `git add -A && git commit -m "feat: app controller and settings"`.

---

### Task 7: Permissions, text-field probe and key interceptor

**Files:**
- Create: `Sources/Snip/Permissions.swift`, `Sources/Snip/AccessibilityProbe.swift`, `Sources/Snip/KeyInterceptor.swift`

**Interfaces:**
- Consumes: `Shortcut`, `KeyContext`, `KeyAction`, `decide(_:_:)` from Task 4.
- Produces:
  - `enum Permissions { static var accessibilityGranted: Bool; static var inputMonitoringGranted: Bool; static func requestAll(); static func openSystemSettings() }`
  - `enum AccessibilityProbe { static func isEditingText() -> Bool }` — true when the system-wide focused element's role is `AXTextField`, `AXTextArea`, `AXComboBox` or `AXSearchField`.
  - `@MainActor final class KeyInterceptor { init(shelfIsEmpty: @escaping @MainActor () -> Bool, perform: @escaping @MainActor (KeyAction) -> Void); func start() -> Bool; func stop() }` — `start()` returns false when the tap can't be created (permissions missing).

- [ ] **Step 1: Implement `Permissions`** with `AXIsProcessTrustedWithOptions` (prompting) and `CGPreflightListenEventAccess` / `CGRequestListenEventAccess`. `openSystemSettings()` opens the Privacy & Security pane.
- [ ] **Step 2: Implement `AccessibilityProbe`** with `AXUIElementCreateSystemWide` and `kAXFocusedUIElementAttribute`.
- [ ] **Step 3: Implement `KeyInterceptor`.** An active tap (`.cgSessionEventTap`, `.headInsertEventTap`, `.defaultTap`) on key-down events, added to the main run loop. The key is read with `NSEvent(cgEvent:)?.charactersIgnoringModifiers` (so non-QWERTY layouts work) and only `x`, `c` or `v` count. The shortcut only counts when Command is the only modifier held among Command, Shift, Option and Control (so Cmd+Shift+V and Option+Cmd+V always pass through). It builds a `KeyContext` from `NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"`, `AccessibilityProbe.isEditingText()` and `shelfIsEmpty()`, calls `decide`, calls `perform`, and returns `nil` (swallow) only for `.swallowAndCut` and `.swallowAndPaste`. It re-enables the tap when macOS sends `tapDisabledByTimeout`.
- [ ] **Step 4: Run** `swift build` — expected: builds with no errors.
- [ ] **Step 5: Run by hand** with a temporary `print` in `perform`, via `./build.sh && open build/Snip.app` after granting Accessibility and Input Monitoring. Expected: Cmd+X on a selected file in Finder prints `swallowAndCut` and Finder does not cut; Cmd+X while renaming a file or typing in the search field does not print; Cmd+X in another app does not print; Cmd+V with an empty shelf passes through and still pastes a copied file. Remove the `print`.
- [ ] **Step 6: Commit**: `git add -A && git commit -m "feat: permissions, text-field probe and key interceptor"`.

---

### Task 8: Liquid Glass UI

**Files:**
- Create: `Sources/Snip/ShelfView.swift`, `Sources/Snip/ClashView.swift`, `Sources/Snip/SettingsView.swift`

**Interfaces:**
- Consumes: `Shelf`, `ShelfPresenting`, `ClashPrompting`, `ClashAnswer`, `ClashChoice`, `AppSettings`.
- Produces:
  - `struct ShelfView: View { init(shelf: Shelf, onClose: @escaping () -> Void) }`
  - `@MainActor final class ShelfPanelController: ShelfPresenting { init(shelf: Shelf, onClose: @escaping () -> Void) }`
  - `struct ClashView: View { init(name: String, onAnswer: @escaping (ClashAnswer) -> Void) }`
  - `@MainActor final class ClashPrompter: ClashPrompting`
  - `struct SettingsView: View { init(settings: AppSettings) }` and `@MainActor final class SettingsWindowController { init(settings: AppSettings); func show() }`

- [ ] **Step 1: Write `ShelfView`** to match the user's screenshot: a header with an orange scissors symbol, the title "Cut", an orange count badge showing `shelf.items.count`, and a close button (`xmark`); up to five rows from `shelf.preview(limit: 5)` (the file's icon from `NSWorkspace.shared.icon(forFile:)` plus the name, one line, shortened in the middle), then "+N more" when `hidden > 0`; a footer with ⌘ and V in keycaps followed by "in the destination folder to move". The whole panel sits in a `GlassEffectContainer` with `.glassEffect(.regular, in: .rect(cornerRadius: 28))`.
- [ ] **Step 2: Write `ShelfPanelController`**: a borderless, non-activating `NSPanel` (floating level, joins all Spaces, never takes focus) hosting `ShelfView`. `shelfChanged()` shows the panel when the shelf is non-empty, hides it when empty, and positions it at the top centre of the screen under the menu bar.
- [ ] **Step 3: Write `ClashView` and `ClashPrompter`**: text "“<name>” already exists in this folder", three `.buttonStyle(.glass)` buttons (Keep both, Replace, Skip) and a "Don't ask again" checkbox. `ClashPrompter.ask(name:)` shows it in a centred non-activating glass panel, suspends until a button is pressed (a checked box is returned as `dontAskAgain`), and then closes the panel.
- [ ] **Step 4: Write `SettingsView`**: a grouped `Form` with a toggle "Ask when a file already exists" bound to `AppSettings.askOnClash` and a toggle "Launch at login" backed by `SMAppService.mainApp`. `SettingsWindowController.show()` opens it in a normal window and activates the app.
- [ ] **Step 5: Add `#Preview` blocks** for `ShelfView` (two files and a 300-file case) and `ClashView`.
- [ ] **Step 6: Run** `swift build` — expected: builds with no errors. Open `Package.swift` in Xcode and check the previews: glass panels, readable text in light and dark mode.
- [ ] **Step 7: Commit**: `git add -A && git commit -m "feat: Liquid Glass shelf, clash popup and settings"`.

---

### Task 9: Wiring and end-to-end check

**Files:**
- Modify: `Sources/Snip/SnipApp.swift`, `README.md`

**Interfaces:**
- Consumes: everything above.
- Produces: the finished app.

- [ ] **Step 1: Wire it up** in `SnipApp.swift`. Create the `Shelf` (store at `~/Library/Application Support/Snip/shelf.json`), call `shelf.prune()`, build the `AppController` with `AppleScriptFinderBridge`, `FileMover`, `ShelfPanelController`, `ClashPrompter` and `AppSettings`, start a `KeyInterceptor` whose `perform` runs `Task { await controller.handle(action) }`, and show the panel if the shelf still has files from last time.
- [ ] **Step 2: Build the menu** with `MenuBarExtra`: "Undo last move" (disabled unless `controller.canUndo`), "Grant permissions…" (shown only while a permission is missing; calls `Permissions.requestAll()`), "Settings…", and "Quit". On launch, if `start()` returns false, show the permissions item and retry every few seconds.
- [ ] **Step 3: Run** `swift test && ./build.sh` — expected: all tests PASS, the bundle builds.
- [ ] **Step 4: Run the end-to-end checklist** in Finder with `open build/Snip.app`, and report any step that doesn't match:
  1. Select two files, Cmd+X: the glass shelf panel appears under the menu bar, titled "Cut", badge 2, both names listed. Nothing moved yet.
  2. Open another folder, Cmd+V: both files move there instantly and the panel disappears.
  3. Menu bar → Undo last move: both files return and the panel stays hidden.
  4. Cut a file, then paste into a folder that already has a file of that name: the popup asks Keep both, Replace or Skip, and each does what it says (Replace puts the old file in the Trash).
  5. In the popup tick "Don't ask again", then repeat step 4: no popup, the file becomes "name 2", and Settings shows the toggle off. Turn it back on.
  6. Cut a file, press Cmd+C on another file: the panel disappears and nothing moves on paste.
  7. Cut a file, quit and reopen the app: the panel and shelf come back. Delete the file in Finder first and it doesn't.
  8. Rename a file and press Cmd+X, Cmd+V in the name field; also in the search field: text cuts and pastes normally, and the shelf is untouched.
  9. Cut a folder and paste it inside itself: nothing is lost, the folder stays on the shelf.
  10. Select 50 files, Cmd+X: the panel shows five rows, "+45 more", and the badge says 50.
  11. Press Cmd+X with nothing selected: the shelf and panel stay as they were.
  12. Check the menu bar icon at real size in light and dark mode.
- [ ] **Step 5: Update `README.md`** with the permissions walkthrough and the checklist result, then commit: `git add -A && git commit -m "feat: wire up the app"`.

---

## Self-Review Notes

- Spec coverage: shelf panel (T8), cut (T6, T7), paste and plain move (T3, T6), name-clash popup with "Don't ask again" and settings toggle (T6, T8), undo (T3, T6), cancelling a cut (T4, T6, T8), persistence (T2, T9), menu bar item and icon (T1, T9), Liquid Glass and macOS 26 (T1, T8), permissions (T7), text-field pass-through (T4, T7), MIT (T1). No gaps found.
- The spec said "an Xcode project" under "Left to the builder". I chose a Swift package plus `build.sh` because it can be written reliably without Xcode; the package still opens in Xcode.
- The optional cut sound and the icon tint were not approved, so they are not in the plan.
