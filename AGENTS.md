# Rektile

The root is a Blood package. Use the compiler pinned by `package.blood` and read `blood guide`, `blood guide ffi` and `blood guide std` when working in the engine.

- Keep geometry, workspace policy, configuration, shortcut resolution and command semantics in `src/*.blood`.
- Keep AppKit, SwiftUI, Carbon and Accessibility details in `Mac/`. Generate the C header from Blood. Never edit the generated header.
- Start with `make setup`. Run `make engine` for a fast policy check, `make test` for native integration and `make verify` before shipping.
- Use `make preview` to inspect the app without touching existing windows. Use `make test-ax` only for the isolated fixture on a Mac with Accessibility access. Never grant that permission programmatically.
- Format Swift with `make format`. Add tests when changing a command, layout, config field, platform behavior or recovery path.
- Preserve private desktop data. Do not persist window titles or include them in fixtures, logs, screenshots or crash recovery.
