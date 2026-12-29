# Omarchy for Mac

Select **Shortcuts → Keymap → Omarchy for Mac**. The mappings adapt the [Omarchy 3 navigation shortcuts](https://learn.omacom.io/2/the-omarchy-manual/53/hotkeys) and [Hyprland window dispatchers](https://wiki.hypr.land/configuring/core/dispatchers/) to macOS. Choose another profile to release these shortcuts. A separate [AeroSpace profile](AeroSpace.md) reads your existing keymap without writing to it.

**Control–Command (⌃⌘)** acts as Super, leaving plain Command available for normal typing and editing. Where Linux uses Super–Control, the Mac preset uses Option–Command (⌥⌘). The table below includes complete Mac combinations. The operating system may already own a key, particularly the character viewer shortcut. The menu bar always offers Quick Actions.

## Start here

| Mac gesture | What changes |
| --- | --- |
| ⌃⌘ 1–0 | Activate one of ten workspaces |
| ⌃⇧⌘ 1–0 | Send a window and follow it |
| ⌃⌥⇧⌘ 1–0 | Send it and stay |
| ⌃⌘ B then a digit | Move every eligible window of the current app. Hold Option with the digit to follow. Escape cancels. |
| ⌃⌘ arrows | Focus a neighbor. Add Shift to swap windows. |
| ⌥ Tab and ⌥⇧ Tab | Cycle active-workspace windows |
| ⌃⌥ Tab and ⌃⌥⇧ Tab | Cycle displays |
| ⌃⌘ G | Turn a tile into a group. Windows opened into the group share its space. Press again to dissolve it. |
| ⌃⌥⌘ arrows | Join the neighboring group, or start one with a neighbor |
| ⌃⌥⌘ S | Send a window to the scratchpad, or release a shown scratch window |
| ⌃⌘ S | Summon the scratchpad over the current workspace, or hide it |
| ⌃⌘ O | Pin a floating window to its display across workspace switches |
| ⌃⌘ L | Switch between nested long-axis splits and a scrolling strip |
| ⌃⌘ P | Keep a window at its natural size within the assigned tile |
| ⌃⌘ + left drag | Move a floating window or swap two tiles |
| ⌃⌘ + right drag | Resize a floating window from the nearest edges or change the selected split |
| ⌃⌘ + scroll | Cycle workspaces |

The overlay previews each modifier drag. Release to commit a single undoable edit. A change to the layout invalidates an in-progress gesture. Turn mouse controls off in **Shortcuts**. On macOS 27.3 and later they need **Override System Protections**. With **Choose Apps**, macOS does not pass these mouse events to Rektile, and the keyboard shortcuts keep working. The handler only receives mouse events while the profile is active in live mode. It never receives keyboard events.

Scrolling uses a viewport of one to four whole columns. Width controls change the number visible. Other columns and inactive group members use the same parking and recovery mechanism as hidden workspaces. This keeps neighboring displays clear. The selected group’s app icons above the preview switch tabs.

Quick Actions searches installed Mac applications during a live Omarchy session. The launcher reads immediate application folders and keeps its index in memory only. App shortcuts launch the corresponding local Mac applications and your default browser. The menu and search control Rektile. This preset leaves macOS power, security, network, capture and display settings alone. It does not install Linux utilities, imitate their system controls, or override a system shortcut by changing macOS preferences.

## Full keyboard map

These assignments come from the [bundled profile](../../Resources/Omarchy.toml).

### Main mode · 98 bindings

| Keys | Actions |
| --- | --- |
| ⌃⌘Space | `palette` |
| ⌃⌥⌘Space | `show` |
| ⌃⌘K | `shortcuts` |
| ⌃⌘W | `close` |
| ⌃⌘T | `layout floating tiling` |
| ⌃⌘J | `layout horizontal vertical` |
| ⌃⌘O | `pin` |
| ⌃⌘L | `scrolling toggle` |
| ⌃⌘P | `pseudo` |
| ⌃⌘F | `fullscreen --no-outer-gaps` |
| ⌃⌥⌘F | `snap maximize-width` |
| ⌥⌘F | `macos-native-fullscreen` |
| ⌃⌘Tab | `workspace --wrap-around next` |
| ⌃⇧⌘Tab | `workspace --wrap-around prev` |
| ⌥⌘Tab | `workspace-back-and-forth` |
| ⌥Tab | `focus next` |
| ⌥⇧Tab | `focus prev` |
| ⌃⌥Tab | `focus-monitor --wrap-around next` |
| ⌃⌥⇧Tab | `focus-monitor --wrap-around prev` |
| ⌃⌘= | `resize width +50` |
| ⌃⌘− | `resize width -50` |
| ⌃⇧⌘= | `resize height +50` |
| ⌃⇧⌘− | `resize height -50` |
| ⌃⌘G | `group toggle` |
| ⌃⌥⌘G | `group leave` |
| ⌃⌥⌘Tab | `group focus next` |
| ⌃⌘S | `scratchpad toggle` |
| ⌃⌥⌘S | `scratchpad move` |
| ⌃⌘ENTER | `launch terminal` |
| ⌃⇧⌘ENTER | `launch browser` |
| ⌃⇧⌘F | `launch finder` |
| ⌃⇧⌘M | `launch music` |
| ⌃⇧⌘C | `launch calendar` |
| ⌃⇧⌘E | `launch mail` |
| ⌃⇧⌘G | `launch messages` |
| ⌃⇧⌘P | `launch photos` |
| ⌃⇧⌘N | `launch editor` |
| ⌃⌘B | `mode application` |
| ⌃⌘← | `focus left` |
| ⌃⌘↓ | `focus down` |
| ⌃⌘↑ | `focus up` |
| ⌃⌘→ | `focus right` |
| ⌃⇧⌘← | `swap left` |
| ⌃⇧⌘↓ | `swap down` |
| ⌃⇧⌘↑ | `swap up` |
| ⌃⇧⌘→ | `swap right` |
| ⌃⌥⇧⌘← | `move-workspace-to-monitor left` |
| ⌃⌥⇧⌘↓ | `move-workspace-to-monitor down` |
| ⌃⌥⇧⌘↑ | `move-workspace-to-monitor up` |
| ⌃⌥⇧⌘→ | `move-workspace-to-monitor right` |
| ⌃⌥⌘← | `group join left` |
| ⌃⌥⌘↓ | `group join down` |
| ⌃⌥⌘↑ | `group join up` |
| ⌃⌥⌘→ | `group join right` |
| ⌥⌘← | `group focus left` |
| ⌥⌘↓ | `group focus down` |
| ⌥⌘↑ | `group focus up` |
| ⌥⌘→ | `group focus right` |
| ⌃⌘1 | `workspace 1` |
| ⌃⌘2 | `workspace 2` |
| ⌃⌘3 | `workspace 3` |
| ⌃⌘4 | `workspace 4` |
| ⌃⌘5 | `workspace 5` |
| ⌃⌘6 | `workspace 6` |
| ⌃⌘7 | `workspace 7` |
| ⌃⌘8 | `workspace 8` |
| ⌃⌘9 | `workspace 9` |
| ⌃⌘0 | `workspace 0` |
| ⌃⇧⌘1 | `move-node-to-workspace --focus-follows-window 1` |
| ⌃⇧⌘2 | `move-node-to-workspace --focus-follows-window 2` |
| ⌃⇧⌘3 | `move-node-to-workspace --focus-follows-window 3` |
| ⌃⇧⌘4 | `move-node-to-workspace --focus-follows-window 4` |
| ⌃⇧⌘5 | `move-node-to-workspace --focus-follows-window 5` |
| ⌃⇧⌘6 | `move-node-to-workspace --focus-follows-window 6` |
| ⌃⇧⌘7 | `move-node-to-workspace --focus-follows-window 7` |
| ⌃⇧⌘8 | `move-node-to-workspace --focus-follows-window 8` |
| ⌃⇧⌘9 | `move-node-to-workspace --focus-follows-window 9` |
| ⌃⇧⌘0 | `move-node-to-workspace --focus-follows-window 0` |
| ⌃⌥⇧⌘1 | `move-node-to-workspace 1` |
| ⌃⌥⇧⌘2 | `move-node-to-workspace 2` |
| ⌃⌥⇧⌘3 | `move-node-to-workspace 3` |
| ⌃⌥⇧⌘4 | `move-node-to-workspace 4` |
| ⌃⌥⇧⌘5 | `move-node-to-workspace 5` |
| ⌃⌥⇧⌘6 | `move-node-to-workspace 6` |
| ⌃⌥⇧⌘7 | `move-node-to-workspace 7` |
| ⌃⌥⇧⌘8 | `move-node-to-workspace 8` |
| ⌃⌥⇧⌘9 | `move-node-to-workspace 9` |
| ⌃⌥⇧⌘0 | `move-node-to-workspace 0` |
| ⌃⌥⌘1 | `group focus 1` |
| ⌃⌥⌘2 | `group focus 2` |
| ⌃⌥⌘3 | `group focus 3` |
| ⌃⌥⌘4 | `group focus 4` |
| ⌃⌥⌘5 | `group focus 5` |
| ⌃⌥⌘6 | `group focus 6` |
| ⌃⌥⌘7 | `group focus 7` |
| ⌃⌥⌘8 | `group focus 8` |
| ⌃⌥⌘9 | `group focus 9` |
| ⌃⌥⌘0 | `group focus 10` |

### Application mode · 21 bindings

| Keys | Actions |
| --- | --- |
| Esc | `mode main` |
| 1 | `move-app-to-workspace 1` → `mode main` |
| ⌥1 | `move-app-to-workspace --focus-follows-window 1` → `mode main` |
| 2 | `move-app-to-workspace 2` → `mode main` |
| ⌥2 | `move-app-to-workspace --focus-follows-window 2` → `mode main` |
| 3 | `move-app-to-workspace 3` → `mode main` |
| ⌥3 | `move-app-to-workspace --focus-follows-window 3` → `mode main` |
| 4 | `move-app-to-workspace 4` → `mode main` |
| ⌥4 | `move-app-to-workspace --focus-follows-window 4` → `mode main` |
| 5 | `move-app-to-workspace 5` → `mode main` |
| ⌥5 | `move-app-to-workspace --focus-follows-window 5` → `mode main` |
| 6 | `move-app-to-workspace 6` → `mode main` |
| ⌥6 | `move-app-to-workspace --focus-follows-window 6` → `mode main` |
| 7 | `move-app-to-workspace 7` → `mode main` |
| ⌥7 | `move-app-to-workspace --focus-follows-window 7` → `mode main` |
| 8 | `move-app-to-workspace 8` → `mode main` |
| ⌥8 | `move-app-to-workspace --focus-follows-window 8` → `mode main` |
| 9 | `move-app-to-workspace 9` → `mode main` |
| ⌥9 | `move-app-to-workspace --focus-follows-window 9` → `mode main` |
| 0 | `move-app-to-workspace 0` → `mode main` |
| ⌥0 | `move-app-to-workspace --focus-follows-window 0` → `mode main` |
