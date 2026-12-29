# Workspace navigation

This reference covers the 74-binding AeroSpace profile used by the [navigation tests](../../Benchmarks/README.md#workspace-navigation). The built-in [AeroSpace defaults](AeroSpace.md) use a different set of keys. Open **Shortcuts → My AeroSpace config** to inspect an imported profile or use `rektile list-bindings --json` to see the active assignments.

## Move a window

Choose the window first. For a window on workspace 1, ⇧⌘2 sends it to 2 while you stay on 1. Press ⌘2 to see it. Press ⌃⌘1 to bring that window back with you. ⌥Tab returns to the previous workspace. A second ⌥Tab switches back.

| Keys | Result |
| --- | --- |
| ⌘0–9 | Switch to the named workspace. Zero is its own destination. |
| ⇧⌘0–9 | Send the selected window and stay on the source workspace. |
| ⌃⌘0–9 | Move the selected window, switch to its workspace and focus it. |
| ⌥Tab | Alternate between the last two workspaces. |
| ⌥H / ⌥L | Focus the window to the left or right. |
| ⌥⇧H / J / K / L | Move the selected window left, down, up or right. |
| ⌃⌥H / J / K / L | Focus the display in that direction, wrapping at an edge. |
| ⌃⌥⇧H / J / K / L | Move the window to that display and follow it. |
| ⌥⇧Tab | Move the whole workspace to the next display, if its assignment allows it. |

A workspace pinned to the built-in display stays there while that display is available. To move a single window to a different screen, use the directional display keys. Virtual workspaces and macOS Spaces are separate. On an empty workspace, the previous window should stay hidden until you choose its workspace or activate its app.

## Move an application

From the menu bar choose **Move all app windows** to gather the selected app’s eligible windows on one workspace. Choose **Move app and follow** to switch with them. These actions use the same app process and leave other apps alone. In a terminal, the corresponding commands are

```sh
rektile move-app-to-workspace 2
rektile move-app-to-workspace --focus-follows-window 1
```

## Layout and resize

| Keys | Result |
| --- | --- |
| ⌥/ | Use tiles, then alternate horizontal and vertical. |
| ⌥, | Use accordion, then alternate horizontal and vertical. |
| ⌥F | Toggle workspace fullscreen without outer gaps. |
| ⌥⇧Space | Toggle floating and tiling. |
| ⌥− / ⌥= | Shrink or grow the active split by 50 points, subject to minimum sizes. |
| ⌥R | Enter resize mode. |

In **Resize**, press H or L to shrink or grow the width. K or J shrinks or grows the height. Minus and Equal resize along the active split. Each step requests 50 points. Press Escape or Return to leave resize mode.

## Service mode

Press **⌥⇧Semicolon**, then one key. Each command returns to Main.

| Key | Result |
| --- | --- |
| H / J / K / L | Join the neighbor to the left, below, above or to the right. |
| B | Balance sizes. |
| R | Flatten nested splits. |
| F | Toggle floating and tiling. |
| M | Move the whole workspace to the next display, subject to pins. |
| C | Reload configuration. |
| Escape / Return | Leave service mode. |
| Backspace | **Close the other windows on this workspace.** This can affect unsaved work. |

If shortcuts only work in the preview, run `rektile status`. Global controls require `mode` to be `live` and `accessibility` to be true. In `waiting` mode, allow the installed Rektile in **System Settings → Privacy & Security**. The [guide](../Guide.md#window-access) names the setting for each macOS version. If `blockedApps` is not 0, macOS keeps Rektile away from that many running apps. The running app will start when it detects access. Use `rektile enable off` to cancel or pause.
