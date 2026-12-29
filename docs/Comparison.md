# Rektile, Spaceman, AeroSpace and Rectangle

Compared on 29 December 2026: Rektile 0.5.0, [Spaceman 0.3.11](https://github.com/anomalyco/spaceman/tree/v0.3.11), [AeroSpace 0.23.0-Beta](https://github.com/nikitabobko/AeroSpace/tree/v0.23.0-Beta) and the free [Rectangle 2.0.7](https://github.com/rxhanson/Rectangle/tree/v2.0.7). All four are open source. If something here is wrong or out of date, please open an issue.

[Anomaly](https://anoma.ly/) makes both Spaceman and [Blood](https://blood-lang.org/), the language Rektile's engine is written in. Rektile is a separate project and is not affiliated with Anomaly.

## Which one fits

- **Rektile** if you want automatic tiling and Rectangle-style snapping in one app, with undo, saved layouts, ready-made keymaps, and a preview you can try before granting access.
- **Spaceman** if you want a polished tiler that is ready to download, updates itself and supports trackpad swipes between workspaces.
- **AeroSpace** if you want a mature i3-style tiler that you configure in a text file, script from the shell and install with Homebrew. It supports Intel Macs and macOS 13.
- **Rectangle** if you like to arrange windows yourself with shortcuts or by dragging. It is the most established of the four, notarized, translated, and updates itself.

## Features

| | Rektile | Spaceman | AeroSpace | Rectangle |
| --- | --- | --- | --- | --- |
| **Tiling** | | | | |
| Tiles new windows automatically | Yes | Yes | Yes | No, arranges on request |
| Layouts | Tall, Wide, Center, Columns, Rows, Grid, Split and Accordion, plus a scrolling strip in AeroSpace-style keymaps | Dwindle, Columns and a full-screen stack | Nested tiles and accordion | Rows, columns, grids and cascade on request |
| Nested splits | Yes | Yes | Yes | No |
| Virtual workspaces | Yes, with any name | Yes, 1–10 and A–Z | Yes, with any name | No |
| Multiple displays | Yes | Yes | Yes | Yes |
| Split one display into areas with their own workspace | Yes | No | No | No |
| Own arrangement for each set of displays | Yes | Partly | No | No |
| Layout kept after a restart | Yes | Yes | Yes | Not applicable |
| Native tabs share one tile | Yes | Yes | Experimental | Not applicable |
| Pinned windows and scratchpad | Yes | Yes, scratchpad is experimental | No | No |
| Tab groups | Yes, in the Omarchy keymap | No | No | No |
| **Placement** | | | | |
| Halves, thirds, quarters and smaller | Yes, all 144 Rectangle actions | No | No | Yes |
| Drag to a screen edge to snap | Yes, off by default | No | No | Yes |
| Suggests windows for the remaining space | Yes, off by default | No | No | Yes |
| Custom placements | Yes | No | No | One specified size |
| Saved multi-window layouts | Yes | Opens chosen apps with a workspace | No | No |
| Undo | Undo and redo for layout changes | No | No | Restores the previous size |
| **Control** | | | | |
| Settings window | Yes | Yes | No, by design | Yes |
| Configuration file | JSON, also reads AeroSpace TOML | TOML | TOML | JSON import and export |
| Ready-made keymaps | Rektile, AeroSpace, Rectangle, Spectacle, Omarchy | Its own | Its own | Rectangle, Spectacle |
| Shortcuts off in chosen apps | Yes | No | No | Yes, by ignoring the app |
| Right ⌥ types while left ⌥ runs shortcuts | Yes, off by default | No | No | No |
| Command line | Yes | Yes | Yes, with manual pages and shell completion | No, URL actions |
| Reacts to window events | Event stream for your scripts | No | Runs your commands | No |
| App rules | Yes, without window titles | Yes, including window titles | Yes, including window titles | Ignore an app |
| Drag a border to resize, a title bar to rearrange | Yes | Yes | Yes | No |
| Focus follows mouse | Yes | Experimental | Yes | No |
| Trackpad swipe between workspaces | Yes, off by default | Yes | No | No |
| Overview of all workspaces | Yes | Experimental | No | No |
| Recent-window switcher | Yes | Experimental | No | No |
| Workspace indicator on screen | Menu bar, overlay off by default | Menu bar and overlay | Menu bar | Not applicable |
| **Privacy** | | | | |
| Network connections | None | Update checks | None | Update checks |
| Reads window titles | No | Yes, kept on the Mac | Yes, for rules | Yes, to label windows |
| Private macOS symbols | None | Window IDs, focus and shortcuts | Window IDs | Window IDs |
| **Distribution** | | | | |
| macOS | 15 or later | 14 or later | 13 or later | 14 or later, older versions available |
| Processors | Apple silicon | Apple silicon | Apple silicon and Intel | Apple silicon and Intel |
| Install | Build from source | Homebrew or ZIP | Homebrew or ZIP | Homebrew, DMG or PKG |
| Notarized by Apple | No | Yes | No | Yes |
| Updates | Manual | Built in | Homebrew | Built in |
| Interface languages | English | English | English | More than 30 |
| Takes pull requests | Yes | No, issues only | Yes | Yes |
| Written in | Blood and Swift | Rust | Swift | Swift |
| First release | December 2026 | August 2026, public preview | 2023, public beta | 2019 |
| License | MIT | MIT | MIT | MIT |

Rektile brings its own keymap and ready-made ones for AeroSpace, Rectangle, Spectacle and Omarchy. The compatibility pages list what matches and what differs: [AeroSpace](reference/AeroSpace.md), [Rectangle](reference/Rectangle.md), [Rectangle settings](reference/Rectangle-preferences.md), [Omarchy](reference/Omarchy.md) and [Raycast](reference/Raycast.md). [Rectangle Pro](https://rectangleapp.com/pro/) is a separate paid app and is not covered here.

## Performance

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="previews/latency-dark.svg">
  <img alt="Median time per action. Rektile is fastest in all five tasks. The table below has the numbers." src="previews/latency-light.svg" width="760">
</picture>

Same Mac, same test windows, 3,576 measured actions, all successful. Lower is better everywhere.

| Task | | Rektile | Spaceman | AeroSpace | Rectangle |
| --- | --- | ---: | ---: | ---: | ---: |
| Tile 2 windows | Median / p95, ms | **6.7 / 10.1** | 10.0 / 14.1 | 9.2 / 12.1 | 10.1 / 13.7 |
| | CPU per action, ms | **1.19** | 7.38 | 4.61 | 1.71 |
| | Memory, MiB | **5.8** | 8.2 | 10.6 | 7.5 |
| Tile 6 windows | Median / p95, ms | **13.4 / 19.6** | 21.2 / 26.5 | 19.3 / 24.4 | 24.5 / 29.8 |
| | CPU per action, ms | **1.55** | 7.17 | 5.15 | 2.77 |
| | Memory, MiB | **5.8** | 8.3 | 10.6 | 7.5 |
| Tile 12 windows | Median / p95, ms | **21.8 / 28.4** | 24.5 / 33.7 | 22.5 / 30.8 | 31.2 / 41.6 |
| | CPU per action, ms | **1.88** | 7.13 | 5.44 | 3.33 |
| | Memory, MiB | **5.9** | 8.5 | 10.7 | 7.6 |
| Snap one window | Median / p95, ms | **1.7 / 5.0** | — | — | 4.9 / 8.9 |
| | CPU per action, ms | **0.99** | — | — | 1.98 |
| | Memory, MiB | **5.7** | — | — | 7.5 |
| Switch workspaces and move windows | Median / p95, ms | **6.9 / 12.7** | 35.4 / 51.4 | 12.1 / 17.3 | — |
| | CPU per action, ms | **1.67** | 13.16 | 8.13 | — |
| | Memory, MiB | **5.8** | 8.3 | 10.6 | — |

A dash means the app has no comparable command.

**Read these numbers with their limits.**

- With 12 windows, Rektile and AeroSpace are equally fast. Each had the lower median in two of four rounds.
- The test runs each window manager's own code in a small host that sees only the test windows, all from one app. Menu bars, global shortcuts and everyday apps are left out, so a full installation behaves differently. With its control window open, Rektile itself uses about 35 MB.
- While idle, Rektile used about 0.1% of one core, more than AeroSpace and Rectangle. Rectangle does not watch for new windows to tile, so it has less to do.
- It is one Mac with one display. The [full report](benchmarks/0.5.0/README.md) has the raw data, and you can [run the benchmark yourself](../Benchmarks/Comparison/README.md).
