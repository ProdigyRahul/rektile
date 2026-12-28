<div align="center">

<img src="docs/previews/icon.png" alt="" width="112">

# Rektile

**Automatic tiling, named workspaces and Rectangle-style snapping in one small Mac app.**

[![Verify](https://github.com/ProdigyRahul/rektile/actions/workflows/ci.yml/badge.svg)](https://github.com/ProdigyRahul/rektile/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-e8472b)](LICENSE)
![macOS 15 or later on Apple silicon](https://img.shields.io/badge/macOS-15%2B%20on%20Apple%20silicon-555)

[Install](#install) · [Guide](docs/Guide.md) · [Comparison](docs/Comparison.md) · [Changes](CHANGELOG.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/previews/workspace-dark.png">
  <img alt="Rektile with three sample windows in the Tall layout, the workspace list and the layout chooser" src="docs/previews/workspace.png">
</picture>

</div>

## Why Rektile

- **Tiling and snapping together.** Let new windows arrange themselves in seven layouts, or place each one by hand with halves, thirds and corners.
- **Keep your shortcuts.** Use the built-in keymap, switch to AeroSpace, Rectangle, Spectacle or Omarchy keys, or load your existing AeroSpace config. Rektile never changes that file.
- **Try it first.** The app opens with sample windows. It touches your real ones only after you choose **Start tiling**.
- **Undo anything.** Step back through layout changes, or pause to put every window back where it was.
- **Private.** No network connections, screenshots or keystroke recording. Rektile does not even read window titles.

## How it compares

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/previews/latency-dark.svg">
  <img alt="Median time per action. Tiling 12 windows takes Rektile 20.6 ms, AeroSpace 22.0 ms and Rectangle 30.4 ms. Rektile is also fastest in the other four tasks." src="docs/previews/latency-light.svg" width="760">
</picture>

In the same test, Rektile used 17–19% less memory than Rectangle and 39% less than AeroSpace, with the lowest CPU time in every task. The 12-window lead over AeroSpace is small. These are controlled builds on one M4 Pro, not complete apps. [See the method, limits and raw data](docs/benchmarks/aerospace-0.23/README.md).

| | Rektile 0.4.12 | AeroSpace 0.23.0 | Rectangle 2.0.7 |
| --- | --- | --- | --- |
| Automatic tiling | Yes | Yes | No |
| Virtual workspaces | Yes | Yes | No |
| Snapping to halves, thirds and corners | Yes | No | Yes |
| Undo and redo | Yes | No | Restores the previous size |
| Saved window layouts | Yes | No | No |
| Settings window | Yes | No | Yes |
| Command line | Yes | Yes | No |
| Runs your scripts on events | No | Yes | No |
| Intel Macs | No | Yes | Yes |
| Homebrew install | No | Yes | Yes |
| Notarized by Apple | No | No | Yes |

AeroSpace and Rectangle are both excellent and far more proven. The [full comparison](docs/Comparison.md) says when to pick which.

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
2. Choose **Start tiling** and allow Rektile in **System Settings → Privacy & Security → Accessibility**.
3. Close the window. Rektile keeps running in the menu bar.

| Keys | Action |
| --- | --- |
| ⌃⌥ P | Search every window and command |
| ⌃⌥ H / J / K / L | Focus left, down, up or right. Add ⇧ to swap |
| ⌃⌥ 1–9 | Switch workspace. Add ⇧ to send the window there |
| ⌃⌥ / | Next layout |
| ⌃⌥ Space | Float a window or tile it again |
| ⌃⌥ Z | Undo |
| ⌃⌥ ⇧ P | Pause and restore windows |

Every shortcut can be changed. The [guide](docs/Guide.md) has the rest, including the command line and the config file.

## Screenshots

| | |
| --- | --- |
| [![Search for windows and commands](docs/previews/quick-actions.png)](docs/previews/quick-actions.png) Quick Actions | [![Shortcut settings](docs/previews/shortcuts.png)](docs/previews/shortcuts.png) Shortcuts |
| [![Snapping catalog](docs/previews/snapping.png)](docs/previews/snapping.png) Snapping | [![Layout editor](docs/previews/layout-editor.png)](docs/previews/layout-editor.png) Layout editor |

## Good to know

- Rektile is young. Expect rough edges, and please report them.
- Some apps report their windows to macOS incompletely or enforce a minimum size, so a layout can need adjusting.
- Workspaces are separate from macOS Spaces. Keep one Space per display.
- Window positions belong to the running session. Settings, names, rules and saved layouts are kept.

## Documentation

- **Use it:** [Guide](docs/Guide.md) · [Workspace navigation](docs/reference/Navigation.md)
- **Switch to it:** [From AeroSpace](docs/reference/AeroSpace.md) · [From Rectangle](docs/reference/Rectangle.md) · [From Raycast](docs/reference/Raycast.md) · [Omarchy keys](docs/reference/Omarchy.md)
- **Work on it:** [Contributing](CONTRIBUTING.md) · [Engineering notes](docs/Engineering.md) · [Benchmarks](docs/benchmarks/README.md) · [Security](SECURITY.md)

## License and thanks

Rektile is available under the [MIT license](LICENSE). Its workspace model takes inspiration from [AeroSpace](https://github.com/nikitabobko/AeroSpace), and its snapping catalog follows [Rectangle](https://github.com/rxhanson/Rectangle), which builds on Spectacle. The engine is written in [Blood](https://blood-lang.org/). Their licenses are in [Resources/Licenses](Resources/Licenses).
