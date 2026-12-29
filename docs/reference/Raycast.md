# Raycast and Rektile window management

This comparison covers window management on macOS. The [Raycast manual](https://manual.raycast.com/window-management) and [feature page](https://www.raycast.com/core-features/window-management) describe the reference behavior. The local measurements used Raycast 2.18.1.0. A feature documented for the web or for Windows may differ from the installed Mac build. The benchmark measures only the 12 paired placement cases listed in [the protocol](../../Benchmarks/README.md).

## Window commands

In the Rektile column, prefix each command with `rektile`. Open **Snapping** to search the action catalog or assign a shortcut. A snap floats the selected tile and reflows remaining tiles in automatic profiles. **Rectangle** and **Spectacle** profiles keep unrelated new windows at their existing positions.

| Raycast command or category | Rektile command | Notes |
| --- | --- | --- |
| Toggle fullscreen | `macos-native-fullscreen` | Requests macOS native fullscreen. `fullscreen --no-outer-gaps` provides in-workspace zoom. |
| Maximize | `snap maximize` | A repeated command can restore. `place-frame maximize` is idempotent. |
| Maximize height | `snap maximize-height` | Keeps the previous horizontal placement when it fits. |
| Maximize width | `snap maximize-width` | Keeps the vertical placement when it fits. |
| Left and right halves | `snap left-half`, `snap right-half` | Repeated presses can change size or move to another display. |
| Top and bottom halves | `snap top-half`, `snap bottom-half` | Uses the selected display. |
| Center | `snap center` | Keeps the previous size if it fits. |
| Move to an edge | `snap move-left`, `move-right`, `move-up`, `move-down` | Each is a `snap` argument. |
| Move to an exact position | `snap position 100 100` | Absolute logical points from the top left of the placement area. |
| Restore | `snap restore` | Returns to the first saved state in a chain. Undo steps through individual edits. |
| Reasonable size | `snap reasonable` | 60% on each axis capped at 1,025 × 900 points. |
| Exact width and height | `snap size 960 540` | `snap rect 100 100 960 540` also sets position. |
| Minimize on this display | `minimize-display` | Eligible visible windows on Rektile’s active display. |
| Previous or next display | `snap previous-display`, `snap next-display` | Also supports specific displays and moving a whole workspace. |
| Previous or next macOS Space | No native equivalent | `move-node-to-workspace --wrap-around prev` or `next` targets a Rektile virtual workspace. The app leaves native Space controls to macOS. |
| Grid overlay | `grid-overlay` | Drag, or use arrows to move and Shift–arrows to resize. Return applies and Escape cancels. The original focus and display are checked at commit. |
| Thirds and two-thirds | `snap first-third`, `first-two-thirds`, `center-third`, `last-two-thirds`, `last-third` | Also supports centered two-thirds. Orientation follows the longer display dimension. |
| Fourths | `snap first-fourth`, `second-fourth`, `third-fourth`, `last-fourth` | Also supports three-quarter-width placements. |
| Quarters | `snap top-left`, `top-right`, `bottom-left`, `bottom-right` | The four corner regions. |
| Sixths | `snap top-left-sixth` through `snap bottom-right-sixth` | Three columns and two rows on wide screens. Portrait adapts to two columns. |
| Next or previous window of the current app | `focus app-next`, `focus app-prev` | Cycles windows from the same process on the current workspace. |
| Open or move to a numbered desktop | `workspace 4`, `move-node-to-workspace 4` | Rektile workspaces are virtual and can be named. |
| Rename desktop | Click the workspace name in the Rektile preset | Imported names are controlled by the source profile. |
| Close or automatically remove empty desktops | No direct equivalent | Persistent workspaces remain available. Runtime names are session-scoped. |

## Preferences and custom layouts

| Area | Rektile behavior | Limits and differences |
| --- | --- | --- |
| Gaps | Independent screen and inner gaps, plus individual edges and per-monitor settings in AeroSpace profiles | Custom single-window coordinates use the visible display area without gap adjustments. |
| Repeated presses | Size cycles, adjacent-display halves, exact placement and repeat-to-restore | Cycle order and per-command behavior differ. |
| Stage Manager | Reserve 72 points along either side in snapping options | Manual reserve. Rektile does not detect the Stage Manager shelf, change its preferences or group apps into a native stage. |
| Hotkeys | Individual action recording, conflict detection, named profiles and modal bindings | Rektile leaves system keyboard preferences alone. OS-reserved shortcuts can remain unavailable. |
| Create a command | **Snapping → New → Custom placement** | Nine anchors, point or percentage sizes and signed offsets. Use `keep` in a size field to retain the original dimension. |
| Create a layout | Add visible app windows to a draft, choose a display and edit the geometry of each | Rektile accepts up to 128 entries total. The manual documents eight per display for Raycast. Entry count is a validation limit, not a guarantee that every window will physically fit. |
| Save the current layout | **Snapping → New → Save current layout** or `save-layout NAME` | Uses visible windows and stores app identifiers, ordinal numbers and relative geometry. No titles or thumbnails. |
| Add visible windows | **+ → Add visible windows** in the layout editor | Updates existing entries with matching app and occurrence. |
| Duplicate | **… → Duplicate** on saved entries or **Duplicate as custom placement** on fixed built-ins | A duplicate is a draft until saved. |
| Apply and undo | Click a saved entry, invoke its shortcut, or call `window-plan NAME` | Rektile validates every app and screen first. Successful model edits share one Undo. Individual macOS applications can still refuse an Accessibility write. |
| Launching | Opens the apps a layout needs | Quicklinks, files, URLs and command arguments are outside the layout format. A link never opens an app. |
| Other windows | Manual profiles leave unmatched windows alone | No implicit close/minimize policy. Automatic profiles reflow any remaining tiles. |
| Custom links | Optional links for existing saved layouts and one-time geometry | Disabled by default. A live session and a matching focused window are required. |
| Synchronization | Local profile file | No account or cloud service. Layouts may be copied with the profile file. |
| Adjacent window resizing | Drag the main divider in Tall, Wide or Center, or turn on resizing for windows snapped side by side. Use `resize` for nested groups. | Does not implement Windows Snap Assist dividers in macOS. |

## Examples

```sh
rektile snap custom center 65% 80% -5% 0
rektile snap custom bottom-right 720 540 -20 -20
rektile snap grid 1 0 2 2 3 2
rektile save-layout 'Writing desk'
rektile list-plans
rektile window-plan 'Writing desk'
rektile undo
```

Turn on **Let links place windows** under **Snapping → Options** if another app should be able to request window placement. A link may reference an existing layout by name or use explicit dimensions. Links never run the CLI. The Debug build uses the scheme `rektile-debug`.

```text
rektile://window?action=left-half
rektile://window?position=center&absoluteWidth=500&relativeHeight=0.5&relativeXOffset=-0.1
rektile://layout?name=Writing%20desk
```

For links, relative values are fractions of the visible display. For CLI commands and the editor, percentages include the percent sign. Use anchored placement to keep the same relationship to an edge after a display change. Captured window numbers depend on session order, so reopening several documents in another order can change which document occupies a slot.
