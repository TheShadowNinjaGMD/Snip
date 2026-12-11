# Snip: manual check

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
