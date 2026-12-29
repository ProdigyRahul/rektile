# Rektile, AeroSpace and Rectangle

Compared on 29 December 2026: Rektile 0.4.12, [AeroSpace 0.23.0-Beta](https://github.com/nikitabobko/AeroSpace/tree/v0.23.0-Beta) and the free [Rectangle 2.0.7](https://github.com/rxhanson/Rectangle/tree/v2.0.7). All three are open source. If something here is wrong or out of date, please open an issue.

## Which one fits

- **Rektile** if you want automatic tiling and Rectangle-style snapping in one app, with a settings window, undo, and a preview you can try before granting access.
- **AeroSpace** if you want a mature i3-style tiler that you configure in a text file, script from the shell and install with Homebrew. It supports Intel Macs and macOS 13.
- **Rectangle** if you like to arrange windows yourself with shortcuts or by dragging. It is the most established of the three, notarized, translated, and updates itself.

## Features

| | Rektile | AeroSpace | Rectangle |
| --- | --- | --- | --- |
| **Tiling** | | | |
| Tiles new windows automatically | Yes | Yes | No, arranges on request |
| Layouts | Tall, Wide, Columns, Rows, Grid, Split, Accordion, scrolling strip | Nested tiles and accordion | Rows, columns, grids and cascade on request |
| Nested splits | Yes | Yes | No |
| Virtual workspaces | Yes, named | Yes, named | No |
| Multiple displays | Yes | Yes | Yes |
| Layout kept after an app restart | Settings only | Window tree restored | Not applicable |
| Tab groups, scratchpad, pinned windows | Yes, in the Omarchy keymap | No | No |
| **Placement** | | | |
| Halves, thirds, quarters and smaller | Yes, all 144 Rectangle actions | No | Yes |
| Drag to a screen edge to snap | Yes, off by default | No | Yes |
| Suggests windows for the remaining space | No | No | Yes |
| Custom placements | Yes | No | One specified size |
| Saved multi-window layouts | Yes | No | No |
| Undo | Undo and redo | No | Restores the previous size |
| **Control** | | | |
| Settings window | Yes | No, by design | Yes |
| Configuration file | JSON, also reads AeroSpace TOML | TOML | JSON import and export |
| Command line | Yes | Yes, with manual pages and shell completion | No, URL actions |
| Runs your scripts on events | No, by design | Yes | No |
| App rules | Yes, without window titles | Yes, including window titles | Ignore an app |
| Mouse | Modifier drags in the Omarchy keymap | Drag tiles to move or resize, focus follows mouse | Snap areas, mouse button shortcuts |
| Try it without Accessibility access | Yes | No | No |
| **Distribution** | | | |
| macOS | 15 or later | 13 or later | 14 or later, older versions available |
| Processors | Apple silicon | Apple silicon and Intel | Apple silicon and Intel |
| Install | Build from source | Homebrew or ZIP | Homebrew, DMG or PKG |
| Notarized by Apple | No | No | Yes |
| Updates | Manual | Homebrew | Built in |
| Interface languages | English | English | More than 30 |
| Written in | Blood and Swift | Swift | Swift |
| First release | December 2026 | 2023, public beta | 2019 |
| License | MIT | MIT | MIT |

Rektile brings its own keymap and ready-made ones for AeroSpace, Rectangle, Spectacle and Omarchy. The compatibility pages list what matches and what differs: [AeroSpace](reference/AeroSpace.md), [Rectangle](reference/Rectangle.md), [Rectangle settings](reference/Rectangle-preferences.md), [Omarchy](reference/Omarchy.md) and [Raycast](reference/Raycast.md). [Rectangle Pro](https://rectangleapp.com/pro/) is a separate paid app and is not covered here.

## Performance

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="previews/latency-dark.svg">
  <img alt="Median time per action. Rektile is fastest in all five tasks. The table below has the numbers." src="previews/latency-light.svg" width="760">
</picture>

Same Mac, same test windows, 2,428 measured actions, all successful. Lower is better everywhere.

| Task | | Rektile | AeroSpace | Rectangle |
| --- | --- | ---: | ---: | ---: |
| Tile 2 windows | Median / p95, ms | **5.8 / 7.5** | 8.0 / 13.3 | 8.1 / 15.4 |
| | CPU per action, ms | **1.13** | 4.65 | 1.77 |
| | Memory, MiB | **7.8** | 12.8 | 9.6 |
| Tile 6 windows | Median / p95, ms | **8.0 / 11.3** | 11.2 / 14.9 | 13.1 / 18.8 |
| | CPU per action, ms | **1.39** | 5.51 | 2.59 |
| | Memory, MiB | **7.9** | 12.9 | 9.7 |
| Tile 12 windows | Median / p95, ms | **20.6 / 29.1** | 22.0 / 32.5 | 30.4 / 43.0 |
| | CPU per action, ms | **1.91** | 5.52 | 3.45 |
| | Memory, MiB | **7.9** | 13.0 | 9.7 |
| Snap one window | Median / p95, ms | **1.8 / 4.5** | — | 5.0 / 6.8 |
| | CPU per action, ms | **0.97** | — | 2.18 |
| | Memory, MiB | **7.9** | — | 9.6 |
| Switch workspaces and move windows | Median / p95, ms | **6.0 / 11.2** | 10.6 / 13.9 | — |
| | CPU per action, ms | **1.63** | 8.27 | — |
| | Memory, MiB | **7.9** | 12.8 | — |

A dash means the app has no comparable command.

**Read these numbers with their limits.**

- The 12-window lead over AeroSpace is small. AeroSpace was faster in one of three rounds.
- The test runs each window manager's own code in a small host that sees only the test windows. Menu bars, global shortcuts and everyday apps are left out, so a full installation behaves differently. With its control window open, Rektile itself uses about 35 MB.
- Rectangle does not watch for new windows to tile, so it has less to do while idle.
- It is one Mac with one display. The [full report](benchmarks/aerospace-0.23/README.md) has the raw data, and you can [run the benchmark yourself](../Benchmarks/Comparison/README.md).
