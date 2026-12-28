# Rektile

A keyboard-driven tiling window manager for Apple Silicon Macs running macOS 15 or later. Rektile lives in the menu bar. Its Blood engine arranges windows, manages named virtual workspaces and resolves commands. A native SwiftUI and AppKit host talks to macOS Accessibility.

[![Rektile workspace preview](docs/previews/workspace.png)](docs/previews/workspace.png)

[Dark appearance](docs/previews/workspace-dark.png) · [Quick Actions](docs/previews/quick-actions.png) · [Shortcuts](docs/previews/shortcuts.png) · [Omarchy](docs/previews/omarchy.png) · [Groups](docs/previews/group.png) · [Rectangle](docs/previews/rectangle.png) · [Snapping](docs/previews/snapping.png) · [Layout editor](docs/previews/layout-editor.png)

## Try it on a Mac

Open **Rektile.app**. The first launch shows an interactive desktop with sample windows. Try a layout, drag a tile onto another tile or workspace, and press **Control–Option–P** to search for a window or command. You can do all of this without Accessibility access.

1. Pause any other automatic tiler, including AeroSpace. Two managers can compete for the same windows.
2. Choose **Start tiling**. If macOS prompts, allow Rektile in **System Settings → Privacy & Security → Accessibility**. Rektile starts arranging eligible windows once access is available.
3. Close the window to keep working. The tiled menu bar icon shows your current workspace number. Choose **Show Rektile** to reopen the controls. Rektile runs as a menu bar app and stays out of the Dock and ⌘Tab. Switching apps with ⌘Tab can bring a window’s workspace forward. Hold ⌘ and drag the icon to reposition it on a crowded menu bar.
4. **Pause tiling** restores original window positions and releases global shortcuts. Resume to reapply the session's workspaces. **Quit Rektile** restores managed windows and ends the session.

To start from a terminal, run `rektile enable on`. If macOS still needs your decision, `rektile enable on --wait` waits silently in the current process. Check `rektile status` for `mode`, `accessibility` and `conflicts`. Cancel a pending start with `rektile enable off` or **Cancel**. A pending request ends when the app quits.

Default archives are ad hoc signed. For local updates, set `git config --local rektile.installIdentity "Apple Development"` once if you have that signing identity, then use `make install`. The installer signs the local copy separately. They have no notarization ticket. For a build on another Mac, compile from source. There is no automatic installation of login items, Accessibility permissions or background services.

## Keymaps and placement

Choose a profile under **Shortcuts → Keymap**. Rektile uses nine workspaces by default. The [AeroSpace reference](docs/reference/AeroSpace.md) covers all 85 stock bindings, named workspaces, import limits and the CLI. Use your own TOML file with **My AeroSpace config**. Changes to Rektile never rewrite that file. The [three-mode shortcut reference](docs/reference/Navigation.md) covers switching, sending, following and display navigation for the Command–digit profile.

The optional [Omarchy for Mac profile](docs/reference/Omarchy.md) maps Super to Control–Command and adds groups, a scratchpad, pinning, a scrolling layout and modifier drags.

**Settings → Snapping** offers a searchable [Rectangle and Spectacle catalog](docs/reference/Rectangle.md). Keep the active keymap, add compatible Rectangle keys or switch to manual placement. The first snap preserves the old window state. Dragging to screen edges is opt-in.

Use **Snapping → New** to create a placement or capture the current layout. The [Raycast comparison](docs/reference/Raycast.md) lists the matching commands, the grid picker, saved layouts, privacy choices and remaining differences. See the [measured results](docs/benchmarks/README.md) and [test protocol](Benchmarks/README.md) for the paired Mac comparison and Blood performance data.

## Keyboard controls

The default modifier is **Control–Option** (⌃⌥). Change the preset or click any binding in **Shortcuts** to record a replacement. Escape cancels recording. Delete disables a binding. The displayed keys use physical ANSI positions.

| Keys | Action |
| --- | --- |
| ⌃⌥ P | Open Quick Actions. Type a name, use the arrows and press Return |
| ⌃⌥ H / J / K / L | Focus left, down, up or right |
| ⌃⌥ ⇧ H / J / K / L | Swap with a neighbor |
| ⌃⌥ Tab / ⇧ Tab | Focus next or previous |
| ⌃⌥ 1–9 | Switch workspace |
| ⌃⌥ ⇧ 1–9 | Send the focused window without following it |
| ⌃⌥ Esc | Return to the previous workspace |
| ⌃⌥ . / ⇧ . | Focus the next display or send a window there |
| ⌃⌥ / | Cycle Tall, Wide, Columns, Rows, Grid, Split and Accordion |
| ⌃⌥ R / B | Rotate the layout or balance tile sizes |
| ⌃⌥ = / − | Grow or shrink the selected tile |
| ⌃⌥ `\` / ⇧ `\` | Split to the right or below |
| ⌃⌥ ⇧ Return | Make the selected window the main tile |
| ⌃⌥ Space / F | Float or zoom a window. Repeat to restore |
| ⌃⌥ Z / ⇧ Z | Undo or redo |
| ⌃⌥ Return | Show Rektile |
| ⌃⌥ ⇧ P | Pause and restore windows |

Shortcuts work locally in the workspace preview. Global shortcuts are registered only during live tiling. If a key is already taken, the app flags it in Shortcuts. The Option-only preset can interfere with typing accented characters.

The [0.4.11 performance report](docs/benchmarks/0.4.11/README.md) compares the new build with 0.4.10 and repeats the [original three-way benchmark](docs/benchmarks/three-way/README.md) of real AppKit layouts, individual snaps and workspace navigation. Run `make test-benchmarks` for offline validation or follow the [reproduction guide](Benchmarks/Comparison/README.md) to run a fresh comparison.

## Layout behavior

Tall and Wide split off a primary pane. Drag its divider in the map to resize or double-click for a 50–50 split. Columns and Rows support weighted sizes. Grid fills the final row and follows the long axis of the display. Split keeps a binary divider tree. Use **Join** in Quick Actions to group the selection with a neighbor, then rotate or resize the pair independently. Accordion stacks windows with exposed edges.

Rektile preserves a tile's slot while it floats. If an app enforces a minimum size, Rektile redistributes space and can reduce gutters. When a layout cannot fit, the preview indicates a temporary Grid or Accordion fallback. The requested layout returns when it fits again. A window larger than the entire usable display can still exceed its bounds.

These workspaces are separate from macOS Spaces. Each connected display shows a distinct workspace. Switching to one already visible focuses its display. Keep one native Space per display for predictable results. Native fullscreen, hidden apps, manually minimized windows and non-resizable dialogs are normally left alone. Some third-party apps expose incomplete or nonstandard Accessibility behavior.

## Command line

The installed app includes the Blood CLI. From this checkout, use `dist/rektile` or the helper inside the app. There is no need to modify your shell profile.

```sh
rt="$HOME/Applications/Rektile.app/Contents/Helpers/rektile"
"$rt" --version
"$rt" help
"$rt" preview tall 3 1600 900
"$rt" status
"$rt" windows
"$rt" layout split
"$rt" join right
"$rt" follow 3
"$rt" undo
"$rt" snap left-half
"$rt" snap restore
"$rt" snap custom center 65% 80% 0 0
"$rt" list-windows --all --format '%{app-name} %{workspace}'
```

`preview`, `default-config`, `check-config PATH` and `check-aerospace PATH` run offline. The remaining desktop commands operate on the current mode of the running app. A successful command acknowledges a model update. Physical window changes run asynchronously. Commands return 0 for success, 1 for a connection or runtime failure and 2 for invalid input. Use `--debug` before a desktop command to address Rektile Debug.

## Configuration

Rektile saves settings to `~/.config/rektile/config.json`. **Settings → General → Show in Finder** creates it if needed. After editing, run the following commands.

```sh
dist/rektile check-config "$HOME/.config/rektile/config.json"
dist/rektile reload
```

See [the example](examples/config.json) for workspace names, app rules and shortcut overrides. The app validates the complete document before applying it. If the file changed since Rektile loaded it, automatic saving stops. Reload to adopt the file and discard pending in-app changes. Unknown fields, duplicate bindings, conflicting keys and out-of-range values fail validation. Gap and margin values range from 0 to 64 logical points. Main pane ratios range from 20 to 80 percent.

Native app rules match exact bundle identifiers. Imported AeroSpace rules can also use ordered predicates and regular expressions. New windows can tile, float or go to a workspace. Ignored apps are excluded. Putting a rule on an already open window does not retroactively route it. Window order and workspace assignments belong to the live session. Names, preferred layouts, ratios, gaps, rules and shortcut changes survive a restart.

The selected keymap, shortcut additions, custom placements and saved layouts live in `~/.config/rektile/profile.json`. The file is created on the first change. User-provided TOML files are read-only inputs. Neither configuration nor saved layouts are synchronized remotely.

## Building

Use an Apple Silicon Mac with Xcode and the Swift 6 toolchain. The project pins Blood 0.0.25. The setup script checks the versioned installer digest and uses the official installer's release checksum verification.

```sh
make setup
make verify
make preview
```

| Target | Result |
| --- | --- |
| `make app` | Optimized `dist/Rektile.app` and `dist/rektile` |
| `make debug` | Separate `dist/Rektile Debug.app` and `dist/rektile-debug` |
| `make preview` | Disposable sample-only session with live controls locked |
| `make run` | Install the release in `~/Applications` and open it |
| `make engine` | Blood check, lint and tests |
| `make test` | Blood and Swift tests including CLI round trips and native controls |
| `make test-release` | Run the native integration suite against the optimized Swift and Blood libraries |
| `make test-ax` | Opt-in live integration tests against a disposable AppKit process |
| `make test-navigation` | [Verify a local 74-binding AeroSpace profile](Benchmarks/README.md#workspace-navigation) and exercise send and follow on disposable windows |
| `make bench-navigation` | Compare the same fixture with 0.4.5 on an idle Mac |
| `make test-local` | Run the UI, isolated Accessibility and control-surface tests together in debug and release. Set `REKTILE_CHECK_PERSONAL=1` to also replay the local AeroSpace file in preview |
| `make stress` | 1,024 seeds per randomized test in release mode |
| `make bench` | Measure the Blood engine independently of macOS IPC |
| `make bench-ui` | Time Quick Actions, shortcut invocation and native bridge calls in release mode |
| `make bench-ax` | Time window placement on a dedicated AppKit fixture. See the [comparison procedure](Benchmarks/README.md) |
| `make snapshots` | Render sample views to `.build/previews` |
| `make verify` | Lint, tests, stress, both bundles and signature checks |
| `make release` | Verify the installer, ZIP, DMG and SHA-256 checksums in `dist/releases` |

Use the Makefile targets for both Swift builds and tests. They refresh Swift compilation when the native interface or archive changes. The build creates the C header and both versions of the static library. Read the [engineering notes](docs/Engineering.md) before changing the bridge or the native adapter.

## Privacy and recovery

Rektile works locally. The map uses app icons and geometry. It does not capture screenshots, record keystrokes, read window titles or upload desktop data. A private Unix-domain socket accepts bounded commands from the current account.

Inactive workspaces park windows at the screen edge, with minimization as a fallback when an app prevents that move. Before parking, Rektile records process identity and frame information in `~/Library/Application Support/Rektile/recovery.json`. After an interrupted session, start tiling again to recover matching windows, then pause to restore them. Recovery depends on the same processes still running, Accessibility access and a matching parked frame.

## Project status

Early local release for macOS. Windows has no adapter yet. The platform-independent policy is in [Blood](https://blood-lang.org/) and the workspace model takes inspiration from [AeroSpace](https://nikitabobko.github.io/AeroSpace/guide). [Artwork details](docs/Artwork.md) describe the bundled preview background.
