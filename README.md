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
