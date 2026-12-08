# Snip

A tiny menu bar app that gives Finder real cut and paste for files.

- **⌘X** on selected files puts them on a shelf (a small Liquid Glass panel under the menu bar).
- **⌘V** in another Finder folder moves them there with a plain move. No copy, no delete.
- If a file with the same name is already there, Snip asks: Keep both, Replace (old file goes to the Trash) or Skip.
- **Undo last move** is in the menu bar item.
- Text cut and paste still works while you rename a file or type in a search field.

It never touches the clipboard and never uses Finder's ⌥⌘V.

## Build

Needs macOS 26 (Tahoe) and Xcode 26.

```sh
./build.sh
open build/Snip.app
```

macOS forgets granted permissions when an ad-hoc signed app is rebuilt. To keep them, sign with your own certificate:
`CODESIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./build.sh`

The app icon is `Resources/Snip.icon` (made in Icon Composer); `build.sh` compiles it with Xcode 26's `actool`.

## Permissions

Snip asks for three, all in System Settings → Privacy & Security:

1. **Accessibility** — to tell when you are typing in a text field.
2. **Input Monitoring** — to see ⌘X and ⌘V while Finder is in front.
3. **Automation → Finder** — to read the selected files and the open folder.

Moving files in Desktop, Documents, Downloads or external drives may prompt once per location.

## Developing

```sh
swift test                       # core logic tests
.build/debug/Snip --print-selection   # prints Finder's selection (checks Automation works)
```

## Licence

MIT. Written from scratch; no code from Shear or Vorssaint (both GPL-3.0).

## Manual check

Run `swift test`, then `./build.sh && open build/Snip.app` and try these in Finder:

1. Select two files, ⌘X: the glass "Cut" panel appears with badge 2. Nothing has moved.
2. Open another folder, ⌘V: both files move instantly and the panel disappears.
3. Menu bar → Undo Last Move: both files return.
4. Paste into a folder that already has a file of that name: the popup offers Keep Both, Replace, Skip, and each does what it says (Replace puts the old file in the Trash).
5. Tick "Don't ask again" and repeat: no popup, the moved file becomes "name 2", and Settings shows the toggle off.
6. Cut a file, then ⌘C another: the panel disappears and nothing moves on paste.
7. Cut a file, quit and reopen Snip: the panel is back. Delete the file in Finder first and it isn't.
8. Rename a file and press ⌘X / ⌘V in the name field, and in the search field: text cuts and pastes normally and the shelf is untouched.
9. Cut a folder and paste it inside itself: nothing is lost and the folder stays on the shelf.
10. Select 50 files, ⌘X: five rows, "+45 more", badge 50.
11. ⌘X with nothing selected: the shelf and panel stay as they were.
12. Check the menu bar icon at real size in light and dark mode.

If you grant Input Monitoring while Snip is running, macOS may need Snip restarted before the keys are picked up.
