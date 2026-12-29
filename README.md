<div align="center">

<img src="docs/previews/icon.png" alt="" width="112">

# Rektile

**A fast tiling window manager for Mac, powered by [Blood](https://blood-lang.org/).**<br>
Automatic layouts, named workspaces and Rectangle-style snapping in one small app.

[![Verify](https://github.com/ProdigyRahul/rektile/actions/workflows/ci.yml/badge.svg)](https://github.com/ProdigyRahul/rektile/actions/workflows/ci.yml)
[![Built with Blood 0.0.26](https://img.shields.io/badge/built%20with-Blood%200.0.26-dc1f3a)](https://blood-lang.org/)
[![License: MIT](https://img.shields.io/badge/license-MIT-c8142c)](LICENSE)
![macOS 15 or later on Apple silicon](https://img.shields.io/badge/macOS-15%2B%20on%20Apple%20silicon-555)
[![BloodPkg](https://bloodpkg.org/badge/prodigyrahul/rektile.svg)](https://bloodpkg.org/pkg/prodigyrahul/rektile/)

[Install](#install) · [Built in Blood](#built-in-blood) · [Guide](docs/Guide.md) · [Comparison](docs/Comparison.md) · [Changes](CHANGELOG.md)

<picture>
  <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset="docs/previews/workspace-dark.webp">
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/previews/workspace-light.webp">
  <source media="(prefers-color-scheme: dark)" srcset="docs/previews/demo-dark.webp">
  <img alt="Sample windows in Rektile change from Tall to Wide, Center, Columns, Rows and Grid with one shortcut, then move, float and switch workspace" src="docs/previews/demo-light.webp">
</picture>

</div>

## Why Rektile

- **Tiling and snapping together.** Let new windows arrange themselves in eight layouts, or place each one by hand with halves, thirds and corners.
- **Made for wide displays.** Keep the main window in the middle, or split one display into areas that each have their own workspace.
- **Tabs for any windows.** Stack windows of different apps in one tile and switch with a click or a key.
- **Nothing gets lost.** See all workspaces at once, or hold a key and tab through your recent windows.
- **Keep your shortcuts.** Use the built-in keymap, switch to AeroSpace, Rectangle, Spectacle or Omarchy keys, or load your existing AeroSpace config. Rektile never changes that file.
- **Learns your habits.** Float or move an app's new windows the same way three times, and Rektile offers to do it for you.
- **Try it first.** The app opens with sample windows. It touches your real ones only after you choose **Start tiling**.
- **Undo with pictures.** Hold the undo key to see your earlier arrangements and let go on the one you want. Pause to put every window back where it was.
- **Picks up where you left off.** Workspaces, layouts and sizes come back after a restart.
- **Private.** No network connections, screenshots or keystroke recording. Rektile does not even read window titles.

## Built in Blood

[Blood](https://blood-lang.org/) is a new memory-safe language with no garbage collector, made by [Anomaly](https://anoma.ly/), the team behind [OpenCode](https://opencode.ai/). Rektile uses it to decide where every window goes: layouts, workspaces, focus and snapping. It also handles the shortcuts, the settings and the command line. Swift draws the interface and asks macOS to move the windows.

This is the heart of [`src/layout.blood`](src/layout.blood):

```rust
match style {
    .Center if n > 2 => center(mut result, box, gap, desk.ratio, clients)
    .Tall | .Wide | .Center => {
        let across = style != .Wide
        let (primary, rest) = pair(box, across, gap, desk.ratio)
        result.push(primary)
        line(mut result, rest, !across, gap, clients[1..n])
    }
    .Columns | .Rows => line(mut result, box, style is .Columns, gap, clients)
    .Grid => grid(mut result, box, gap, clients)
    .Split => split(mut result, box, gap, clients, 0)
    .Accordion => accordion(mut result, box, clients)
}
```

- **It takes almost no time.** The engine works out a new layout for 12 windows in about 0.3 µs on an M4 Pro. The rest of each action is macOS and your apps moving the windows.
- **One engine everywhere.** The live desktop, the preview and the `rektile` command share the same Blood code. Swift calls it through a generated C header, and its tests also run on Linux.
- **Tested on every push.** The engine has 151 tests. Thirteen of them use random input and run with 1,024 seeds each.

Blood is still pre-alpha, so Rektile pins the compiler version. The [engineering notes](docs/Engineering.md) explain how the two languages fit together.

## Screenshots

[![Five small pictures of earlier arrangements, with the second one selected](docs/previews/history.webp)](docs/previews/history.webp)

**Undo with pictures.** Hold the undo key and pick the arrangement you want back.

| | |
| --- | --- |
| [![Terminal and Notes share one tile with a tab for each](docs/previews/tabs.webp)](docs/previews/tabs.webp)<br>**Tabs.** Stack windows of any apps in one tile. | [![Four workspaces in miniature with the apps in them](docs/previews/all-workspaces.webp)](docs/previews/all-workspaces.webp)<br>**All workspaces.** See everything at once and drag windows between them. |
| [![Search for windows and commands over a tiled workspace](docs/previews/quick-actions.webp)](docs/previews/quick-actions.webp)<br>**Quick Actions.** Find any window, layout or command. | [![Three windows snapped to quarters with the snapping controls below](docs/previews/snapping.webp)](docs/previews/snapping.webp)<br>**Snapping.** Place windows by hand, the Rectangle way. |
| [![Shortcut settings with the AeroSpace keymap selected](docs/previews/keymaps.webp)](docs/previews/keymaps.webp)<br>**Keymaps.** Bring your AeroSpace, Rectangle or Omarchy keys. | [![Editor for a saved layout with four windows](docs/previews/saved-layouts.webp)](docs/previews/saved-layouts.webp)<br>**Saved layouts.** Put a whole set of windows in place at once. |

## How it compares

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/previews/latency-dark.svg">
  <img alt="Median time per action. Tiling 6 windows takes Rektile 12.9 ms, AeroSpace 20.7 ms, Spaceman 21.6 ms, its beta in Blood 20.7 ms and Rectangle 23.8 ms. Rektile is also fastest in the other five tasks." src="docs/previews/latency-light.svg" width="760">
</picture>

In the same test, Rektile also used the least CPU time and memory in every task: 17 to 20% less memory than Rectangle, 27 to 29% less than Spaceman, 41 to 43% less than AeroSpace and about half as much as the coming version of Spaceman in Blood. With 12 windows, AeroSpace is close behind. These are controlled builds on one M4 Pro, not complete apps. [See the method, limits and raw data](docs/benchmarks/0.7.0/README.md).

| | Rektile | Spaceman 0.3.11 | AeroSpace 0.23.0 | Rectangle 2.0.7 |
| --- | --- | --- | --- | --- |
| Automatic tiling | Yes | Yes | Yes | No |
| Virtual workspaces | Yes | Yes | Yes | No |
| Layout kept after a restart | Yes | Yes | Yes | Not applicable |
| Snapping to halves, thirds and corners | Yes | No | No | Yes |
| Undo and redo | Yes | No | No | Restores the previous size |
| Saved window layouts | Yes | No | No | No |
| Settings window | Yes | Yes | No | Yes |
| Command line | Yes | Yes | Yes | No |
| Trackpad swipes | Yes | Yes | No | No |
| Reads window titles | No | Yes | Yes | Yes |
| Intel Macs | No | No | Yes | Yes |
| Homebrew install | No | Yes | Yes | Yes |
| Notarized by Apple | No | Yes | No | Yes |
| Written in | Blood and Swift | Rust | Swift | Swift |

All three are excellent and far more proven. Spaceman comes from Anomaly, who also make Blood. The [full comparison](docs/Comparison.md) says when to pick which.

## Install

Rektile needs an Apple silicon Mac with macOS 15 or later. There are no notarized downloads yet, so build it from source with Xcode and the Swift 6 toolchain:

```sh
git clone https://github.com/ProdigyRahul/rektile.git
cd rektile
make setup
make run
```

`make setup` downloads the pinned [Blood](https://blood-lang.org/) compiler and verifies its checksum. `make run` installs the app in `~/Applications` and opens it.

## First steps

1. Pause any other tiling window manager.
2. Choose **Start tiling** and allow Rektile in **System Settings → Privacy & Security**. The setting is called **Accessibility** up to macOS 26, **Device Control and Data Access** in 27.0 to 27.2 and **System & App Protection Override** since 27.3. The guide has the [steps for each version](docs/Guide.md#window-access).
3. Close the window. Rektile keeps running in the menu bar.

| Keys | Action |
| --- | --- |
| ⌃⌥ P | Search every window and command |
| ⌃⌥ H / J / K / L | Focus left, down, up or right, also across displays. Add ⇧ to swap |
| ⌃⌥ 1–9 | Switch workspace. Add ⇧ to send the window there |
| ⌃⌥ / | Next layout |
| ⌃⌥ Space | Float a window or tile it again |
| ⌃⌥ Z | Undo |
| ⌃⌥ ⇧ P | Pause and restore windows |

Every shortcut can be changed. The [guide](docs/Guide.md) has the rest, including the command line and the config file.

## Good to know

- Rektile is young. Expect rough edges, and please report them.
- The logo and branding are not final yet.
- Some apps report their windows to macOS incompletely or enforce a minimum size, so a layout can need adjusting.
- Workspaces are separate from macOS Spaces. Keep one Space per display.
- After a restart, windows of an app you reopened are matched by app and frame, because Rektile does not read titles. Two similar windows of one app can swap places.

## Documentation

- **Use it:** [Guide](docs/Guide.md) · [Workspace navigation](docs/reference/Navigation.md)
- **Switch to it:** [From AeroSpace](docs/reference/AeroSpace.md) · [From Rectangle](docs/reference/Rectangle.md) · [From Raycast](docs/reference/Raycast.md) · [Omarchy keys](docs/reference/Omarchy.md)
- **Work on it:** [Contributing](CONTRIBUTING.md) · [Engineering notes](docs/Engineering.md) · [Benchmarks](docs/benchmarks/README.md) · [Security](SECURITY.md)

## License and thanks

Rektile is available under the [MIT license](LICENSE). Its workspace model takes inspiration from [AeroSpace](https://github.com/nikitabobko/AeroSpace), and its snapping catalog follows [Rectangle](https://github.com/rxhanson/Rectangle), which builds on Spectacle. The engine is written in [Blood](https://blood-lang.org/) and uses its TOML package, both from the [OpenCode](https://opencode.ai/) team at Anomaly. Their licenses are in [Resources/Licenses](Resources/Licenses).
