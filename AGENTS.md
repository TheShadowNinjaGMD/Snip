# AGENTS.md

Guidance for AI coding agents working in this repository.

## Project

Snip: Real cut and paste for Finder on Mac. Press ⌘X on files, then ⌘V in another folder to move them.

Licence: MIT License (see `LICENSE`).

## Layout

- `docs/`
- `Resources/`
- `site/`
- `Sources/`
- `Tests/`
- `build.sh`
- `LICENSE`
- `Package.swift`
- `push-to-github.sh`
- `README.md`

## Build and run

- Swift package: `swift build` and `swift test`.

## Conventions

- Keep changes small and focused, and match the existing style and file structure.
- Do not reformat or rewrite files you are not changing.
- Do not delete or overwrite existing files, the README or the licence unless asked to.
- Do not commit build output, `.DS_Store` files or secrets.
