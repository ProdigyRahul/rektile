# Engineering notes

## Boundaries

The [Blood package](../package.blood) owns geometry, layout selection, constraints, workspaces, spatial navigation, the command grammar, settings validation, shortcut resolution and the CLI. It uses the pinned compiler, its standard library and the official TOML package pinned by `package.lock`. macOS is an adapter, with no Apple APIs or raw window handles in the model.

| Area | Main files |
| --- | --- |
| Policy and membership | `src/model.blood`, `src/windows.blood`, `src/workspaces.blood` |
| Geometry and fitting | `src/geometry.blood`, `src/layout.blood`, `src/constraints.blood` |
| Nested trees, monitors and profiles | `src/tree*.blood`, `src/monitors.blood`, `src/aero_*.blood` |
| Snapping and saved layouts | `src/snap*.blood`, `src/placement.blood`, `src/window_plans.blood` |
| Groups, scratch and mouse gestures | `src/groups.blood`, `src/overlay.blood`, `src/dwindle.blood`, `src/pointer.blood` |
| Commands and CLI | `src/commands.blood`, `src/actions.blood`, `src/main.blood` |
| Settings and keys | `src/config.blood`, `src/shortcuts.blood` |
| C interface | `src/bridge.blood`, `Bridge/module.modulemap`, `Mac/Engine.swift` |
| Desktop and recovery | `Mac/Platform/` |
| Native app | `Mac/Main.swift`, `Mac/Controller*.swift`, `Mac/Views/` |

Use `blood guide`, `blood guide std` and `blood guide ffi` for the support matrix and the compiler's actual signatures. Avoid unpinned compiler upgrades. Blood is pre-alpha.

## State and geometry

The host provides stable, nonzero, per-session IDs. The default profile uses nine workspaces. Named profiles support up to 128 unique names mapped to one-based slots. Use the name at the CLI and drag-and-drop boundary. A workspace named `0` is distinct from the zero sentinel for an unassigned slot. Display areas in logical points use a top-left coordinate system relative to the primary screen. Secondary monitors can have negative coordinates. Each display has one visible workspace. A workspace appears on at most one display.

Each client stores a floating home, current target rectangle, size hints and a divider before the tile. In Split mode the oldest divider in a range is its root. Inserting a leaf increments the split order. Removing a leaf collapses its parent. Swapping occupants leaves geometry attached to the original slots. Layouts round cumulative endpoints so the last edge lands on the usable boundary.

The constraints pass first attempts the requested layout. It distributes available space above the measured minimums and can reduce spacing before considering Grid or Accordion. The temporary effective layout is separate from the saved preference.

## Native bridge

`make native` builds the release and debug Blood archives, generates the header and compares both ABI declarations. `rt_step` takes caller-owned buffers with explicit lengths. A blank command reconciles a complete observation snapshot. Other calls execute exactly one command. The return value on success is the new record count plus one. Negative values indicate invalid state, a bad command, an unavailable action or insufficient capacity. Zero is reserved for a runtime trap.

Build Swift through the Makefile. The `scripts/swift-native.sh` wrapper tags each Swift and test compilation with the generated header and native archive fingerprint. This prevents stale Swift value witnesses after a C record changes size and forces relinking after policy changes. The header remains generated output.

Swift copies the model before a transaction and checks the Blood trap record before accepting any output. `rt_preferences` returns a normalized settings document or a UTF-8 diagnostic. The operating system retains ownership of native window handles.

## macOS behavior

The main actor owns presentation and command dispatch. A separate actor serializes window discovery, placement and restoration. Observers coalesce bursts of AX events. The fallback refresh runs every four seconds. A revision check prevents a stale refresh from overwriting newer commands. The adapter avoids unnecessary writes to windows whose actual size already matches the last accepted result.

The app avoids private Space APIs and does not require changes to System Integrity Protection. Activation, native fullscreen, transient sheets and minimum-size handling vary between apps. An AX failure is not proof that a window closed. Treat timeouts and hidden windows conservatively.

Global shortcuts use Carbon hotkey registration. No keystroke tap is installed. The local control server checks the peer UID, private directory ownership and permissions. Each connection carries one command of at most 4,096 UTF-8 bytes. A JSON envelope for a piped command is capped at 65,536 bytes and the stdin data at 32,768 bytes. Requests normally end at write-side EOF. Subscriptions send a newline and keep the connection open for events. No command received through the socket can run a shell.

The Omarchy modifier-drag handler uses a mouse-only event mask. All imported profiles, the placement shelf and shortcut overrides are validated before a live replacement. Geometric URL actions are opt-in and require a live focused window. There is no URL path to launch, close or minimize an app. The private benchmark build only sees its own disposable fixture. Its compile-time entry point and scheme are excluded from regular builds.

## Testing

Run `make format` before `make verify`. The default suite runs without Accessibility access. The separate `make test-ax` suite requires permission for the test process and uses an isolated fixture PID. It checks actual positions, constraints, switching, recovery, pause, resume and window notifications. It never requests access on the user's behalf.

For additional coverage use `blood test --asan`, `blood test --release --seeds 4096`, `make bench` and `make snapshots`. Never compare a pure layout benchmark with end-to-end latency. Compare the same workload, build and hardware and report the boundary measured.

## Packaging and release

The default release identifier is `app.raktile.mac`. Raktile Debug uses `app.raktile.mac.debug`, `~/.config/raktile-debug` and a separate application-support directory. Use `dist/raktile --debug status` to address the debug session. Avoid running two live tilers at once.

1. Update the package version and Blood CLI constant together. Update the bundle build number when shipping a new build. The package gate rejects disagreement.
2. Run `make setup`, `make release` and the isolated `make test-ax` on an authorized machine. Inspect the rendered views and restart behavior.
3. Verify from a clean checkout. Check both archives and the extracted app. Tag the tested commit locally. Publishing is a separate action.

Local builds use ad hoc signing. For a stable development identity set `SIGN_IDENTITY` explicitly when building. Ad hoc rebuilds can require renewed Accessibility approval. Public releases need a separate Developer ID, secure timestamp and notarization process. No credentials belong in this repository.

## Other platforms

The Linux CI job checks the Blood package and CLI. The macOS job builds the native adapter. A Windows port would need a Win32 window discovery and positioning layer, a shortcut service, tray UI, recovery handling, per-monitor DPI conversion and a local transport to replace the Unix socket. Test those behaviors on Windows before claiming support.
