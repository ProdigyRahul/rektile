# Rectangle actions and shortcuts

The reference is [Rectangle v2.0.7](https://github.com/rxhanson/Rectangle/tree/v2.0.7). Its [action catalog](https://github.com/rxhanson/Rectangle/blob/v2.0.7/Rectangle/WindowAction/WindowAction.swift) contains 144 active actions. The current Rectangle preset assigns 22 shortcuts and the alternate Spectacle preset assigns 16. The tables below show both. A dash means no default shortcut. Names and key assignments are covered by the [Rectangle license](../../Resources/Licenses/Rectangle.txt).

Choose **Shortcuts → Keymap → Rectangle** or **Spectacle** to start new windows at their original sizes. To keep automatic tiling, choose another profile and enable **Snapping → Add Rectangle shortcuts**. Primary bindings win any conflicts. The Snapping view lets you search, try, assign or disable each action independently. Use `rektile snap left-half` on the command line, substituting any action in the table. A first snap floats a tile and saves its original state. Restore returns it to its old position or tiling slot. Use `snap restore-all` for the current workspace or Undo to reverse a single change.

## Dragging and behavior

The [upstream snapping guide](https://github.com/rxhanson/Rectangle/blob/v2.0.7/README.md) describes the drag zones. Rektile makes edge snapping opt-in. Drag a title bar until the translucent target appears. The available area respects the menu bar, Dock and configured gaps.

| Drag target | Result |
| --- | --- |
| Top | Maximize |
| Each corner | Corresponding quarter |
| Side near the top or bottom | Top or bottom half |
| Middle of either side on a wide display | Left or right half |
| Bottom edge on a wide display | First, center or last third |
| Start at either outer third, slide into the middle | First or last two thirds |
| Sides on a portrait display | Vertical progression through thirds |
| Bottom on a portrait display | Left or right half |

Rektile has its own repeat cycles, constrained window handling and rounding to logical points. Integer grid boundaries share a common edge. Repeated half placements cycle through one half, two thirds and one third. Rows and columns cycle balanced groups. Stack brings windows to the same origin and can be reversed. Reverse All mirrors horizontal positions. App-only operations select a process on the active workspace. To-do commands reserve a side for the selected window. The standalone presets leave unrelated new windows at their original sizes. In tiling profiles, remaining tiles reflow after a snap.

## Feature inventory beyond shortcut actions

The [preference index](Rectangle-preferences.md) maps all 129 declared settings and state fields to their closest equivalents.

The [preference definitions](https://github.com/rxhanson/Rectangle/blob/v2.0.7/Rectangle/Config/Defaults.swift) and [hidden settings reference](https://github.com/rxhanson/Rectangle/blob/v2.0.7/TerminalCommands.md) also include the controls below. These are upstream capabilities. Rektile’s support is listed separately. It does not read or modify Rectangle preferences.

| Area | Rectangle capabilities | Rektile coverage |
| --- | --- | --- |
| Input and menu | Presets, editable keys, app exclusions, optional menu items, global and per-app mouse options, shortcuts under pointer, login and launch behavior | Two presets, editable shortcuts, app exclusions, login, menu and search. No arbitrary unmodified global typing keys. |
| Repetition | Cycle formats, corner expansion axis, display traversal, adjacent thirds and quarters, sixth-to-twelfth steps, saved ratios, overlap offsets | Size and position cycles, one-shot option, adjacent-display halves and direct display actions. Some repeat sequences differ. |
| Single-window size | Configurable almost-maximize proportions, specified size, resize increments, limits, curtain and directional sizing, preserving one axis, restore while dragging | One percentage, specified width and height, resize step, explicit restore, anchored resizing and axis operations. Dragging a snapped window away restores its size when you let go, unless you resized it or used a custom placement. |
| Snap areas | Landscape and portrait assignments, ignored zones, thresholds, early snap distance, drag modifiers, cooperative resizing and neighboring window fit | Default zones and continuation from one third to two thirds. Windows along a shared border can resize together, by drag or by repeated shortcut. No per-zone editor. |
| Appearance | Footprint appearance, colors, animation duration, opacity, border, blur, fade and haptics | A native nonactivating preview. Rektile uses the system accent and honors reduced motion in the map. |
| Spacing and screens | Inner and individual edge gaps, notch and menu-bar treatment, screen ordering, combined displays, cursor movement, Stage Manager reservations | Independent inner and outer gaps, per-monitor AeroSpace overrides, screen transfer, cursor centering and a manual Stage Manager reserve. Uses macOS visible frames. Combined displays and Stage Manager-specific reserves differ. |
| Group operations | Balanced grids, cascade, stacks, interactive badges, overlap matching and to-do app sidebar | Placement, mirroring, row and column limits, optional stack size filtering and reserved edges. No hover badges, exact stack-order matching or automatic to-do app choice. |
| Integration | URL actions, layout helper, new-window actions, green-button and title/toolbar double-click overrides, app-specific resize compatibility, Mission Control gestures | Opt-in geometry links, window suggestions after a snap, grid picker, saved layouts, app rules and local CLI actions. Rektile leaves system buttons, double-clicks and Mission Control settings alone. |
| Maintenance | Updates, version migration, compatibility notifications and welcome state | Versioned local builds, checksums, installer tests and recovery. No background updater. |

[Rectangle Pro](https://rectangleapp.com/pro/) is a separate paid product. Features such as custom snap panels, cursor gestures, stashing, saved layouts and iCloud synchronization have separate requirements. This catalog covers the free release. Both Rektile and Rectangle work within native macOS Spaces. Rektile adds its own virtual workspaces.

## Action list

### Halves

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Left half | ⌃⌥← | ⌥⌘← | `left-half` |
| Right half | ⌃⌥→ | ⌥⌘→ | `right-half` |
| Center half | — | — | `center-half` |
| Top half | ⌃⌥↑ | ⌥⌘↑ | `top-half` |
| Bottom half | ⌃⌥↓ | ⌥⌘↓ | `bottom-half` |

### Corners

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Top left | ⌃⌥U | ⌃⌘← | `top-left` |
| Top right | ⌃⌥I | ⌃⌘→ | `top-right` |
| Bottom left | ⌃⌥J | ⌃⇧⌘← | `bottom-left` |
| Bottom right | ⌃⌥K | ⌃⇧⌘→ | `bottom-right` |

### Thirds

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| First third | ⌃⌥D | — | `first-third` |
| Center third | ⌃⌥F | — | `center-third` |
| Last third | ⌃⌥G | — | `last-third` |
| First two thirds | ⌃⌥E | — | `first-two-thirds` |
| Center two thirds | ⌃⌥R | — | `center-two-thirds` |
| Last two thirds | ⌃⌥T | — | `last-two-thirds` |
| Top vertical third | — | — | `top-vertical-third` |
| Middle vertical third | — | — | `middle-vertical-third` |
| Bottom vertical third | — | — | `bottom-vertical-third` |
| Top vertical two thirds | — | — | `top-vertical-two-thirds` |
| Bottom vertical two thirds | — | — | `bottom-vertical-two-thirds` |
| Top left third | — | — | `top-left-third` |
| Top right third | — | — | `top-right-third` |
| Bottom left third | — | — | `bottom-left-third` |
| Bottom right third | — | — | `bottom-right-third` |

### Size

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Maximize | ⌃⌥↩ | ⌥⌘F | `maximize` |
| Almost maximize | — | — | `almost-maximize` |
| Maximize height | ⌃⌥⇧↑ | ⌃⌥⇧↑ | `maximize-height` |
| Larger | ⌃⌥= | ⌃⌥⇧→ | `larger` |
| Smaller | ⌃⌥− | ⌃⌥⇧← | `smaller` |
| Larger width | — | — | `larger-width` |
| Smaller width | — | — | `smaller-width` |
| Larger height | — | — | `larger-height` |
| Smaller height | — | — | `smaller-height` |
| Center | ⌃⌥C | ⌥⌘C | `center` |
| Center prominently | — | — | `center-prominently` |
| Restore | ⌃⌥⌫ | ⌃⌥⌫ | `restore` |
| Specified | — | — | `specified` |
| Double height up | — | — | `double-height-up` |
| Double height down | — | — | `double-height-down` |
| Double width left | — | — | `double-width-left` |
| Double width right | — | — | `double-width-right` |
| Halve height up | — | — | `halve-height-up` |
| Halve height down | — | — | `halve-height-down` |
| Halve width left | — | — | `halve-width-left` |
| Halve width right | — | — | `halve-width-right` |

### Displays

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Next display | ⌃⌥⌘→ | ⌃⌥⌘→ | `next-display` |
| Previous display | ⌃⌥⌘← | ⌃⌥⌘← | `previous-display` |
| Display one | — | — | `display-one` |
| Display two | — | — | `display-two` |
| Display three | — | — | `display-three` |
| Display four | — | — | `display-four` |
| Display five | — | — | `display-five` |
| Display six | — | — | `display-six` |
| Display seven | — | — | `display-seven` |
| Display eight | — | — | `display-eight` |
| Display nine | — | — | `display-nine` |

### Edges

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Move left | — | — | `move-left` |
| Move right | — | — | `move-right` |
| Move up | — | — | `move-up` |
| Move down | — | — | `move-down` |

### Fourths

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| First fourth | — | — | `first-fourth` |
| Second fourth | — | — | `second-fourth` |
| Third fourth | — | — | `third-fourth` |
| Last fourth | — | — | `last-fourth` |
| First three fourths | — | — | `first-three-fourths` |
| Center three fourths | — | — | `center-three-fourths` |
| Last three fourths | — | — | `last-three-fourths` |

### Sixths

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Top left sixth | — | — | `top-left-sixth` |
| Top center sixth | — | — | `top-center-sixth` |
| Top right sixth | — | — | `top-right-sixth` |
| Bottom left sixth | — | — | `bottom-left-sixth` |
| Bottom center sixth | — | — | `bottom-center-sixth` |
| Bottom right sixth | — | — | `bottom-right-sixth` |
| First vertical sixth | — | — | `first-vertical-sixth` |
| Second vertical sixth | — | — | `second-vertical-sixth` |
| Third vertical sixth | — | — | `third-vertical-sixth` |
| Fourth vertical sixth | — | — | `fourth-vertical-sixth` |
| Fifth vertical sixth | — | — | `fifth-vertical-sixth` |
| Last vertical sixth | — | — | `last-vertical-sixth` |

### Multiple windows

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Reverse all | — | — | `reverse-all` |
| Tile all | — | — | `tile-all` |
| Tile rows | — | — | `tile-rows` |
| Tile columns | — | — | `tile-columns` |
| Cascade all | — | — | `cascade-all` |
| Stack all | — | — | `stack-all` |
| Left Todo | — | — | `left-todo` |
| Right Todo | — | — | `right-todo` |
| Cascade active app | — | — | `cascade-active-app` |
| Tile active app | — | — | `tile-active-app` |
| Cycle stacked windows | — | — | `cycle-stacked-windows` |
| Cycle stacked windows backward | — | — | `cycle-stacked-windows-backward` |

### Eighths

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Top left eighth | — | — | `top-left-eighth` |
| Top center left eighth | — | — | `top-center-left-eighth` |
| Top center right eighth | — | — | `top-center-right-eighth` |
| Top right eighth | — | — | `top-right-eighth` |
| Bottom left eighth | — | — | `bottom-left-eighth` |
| Bottom center left eighth | — | — | `bottom-center-left-eighth` |
| Bottom center right eighth | — | — | `bottom-center-right-eighth` |
| Bottom right eighth | — | — | `bottom-right-eighth` |
| First vertical eighth | — | — | `first-vertical-eighth` |
| Second vertical eighth | — | — | `second-vertical-eighth` |
| Third vertical eighth | — | — | `third-vertical-eighth` |
| Fourth vertical eighth | — | — | `fourth-vertical-eighth` |
| Fifth vertical eighth | — | — | `fifth-vertical-eighth` |
| Sixth vertical eighth | — | — | `sixth-vertical-eighth` |
| Seventh vertical eighth | — | — | `seventh-vertical-eighth` |
| Last vertical eighth | — | — | `last-vertical-eighth` |

### Ninths

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Top left ninth | — | — | `top-left-ninth` |
| Top center ninth | — | — | `top-center-ninth` |
| Top right ninth | — | — | `top-right-ninth` |
| Middle left ninth | — | — | `middle-left-ninth` |
| Middle center ninth | — | — | `middle-center-ninth` |
| Middle right ninth | — | — | `middle-right-ninth` |
| Bottom left ninth | — | — | `bottom-left-ninth` |
| Bottom center ninth | — | — | `bottom-center-ninth` |
| Bottom right ninth | — | — | `bottom-right-ninth` |

### Twelfths

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Top left twelfth | — | — | `top-left-twelfth` |
| Top center left twelfth | — | — | `top-center-left-twelfth` |
| Top center right twelfth | — | — | `top-center-right-twelfth` |
| Top right twelfth | — | — | `top-right-twelfth` |
| Middle left twelfth | — | — | `middle-left-twelfth` |
| Middle center left twelfth | — | — | `middle-center-left-twelfth` |
| Middle center right twelfth | — | — | `middle-center-right-twelfth` |
| Middle right twelfth | — | — | `middle-right-twelfth` |
| Bottom left twelfth | — | — | `bottom-left-twelfth` |
| Bottom center left twelfth | — | — | `bottom-center-left-twelfth` |
| Bottom center right twelfth | — | — | `bottom-center-right-twelfth` |
| Bottom right twelfth | — | — | `bottom-right-twelfth` |

### Sixteenths

| Action | Rectangle | Spectacle | CLI argument |
| --- | --- | --- | --- |
| Top left sixteenth | — | — | `top-left-sixteenth` |
| Top center left sixteenth | — | — | `top-center-left-sixteenth` |
| Top center right sixteenth | — | — | `top-center-right-sixteenth` |
| Top right sixteenth | — | — | `top-right-sixteenth` |
| Upper middle left sixteenth | — | — | `upper-middle-left-sixteenth` |
| Upper middle center left sixteenth | — | — | `upper-middle-center-left-sixteenth` |
| Upper middle center right sixteenth | — | — | `upper-middle-center-right-sixteenth` |
| Upper middle right sixteenth | — | — | `upper-middle-right-sixteenth` |
| Lower middle left sixteenth | — | — | `lower-middle-left-sixteenth` |
| Lower middle center left sixteenth | — | — | `lower-middle-center-left-sixteenth` |
| Lower middle center right sixteenth | — | — | `lower-middle-center-right-sixteenth` |
| Lower middle right sixteenth | — | — | `lower-middle-right-sixteenth` |
| Bottom left sixteenth | — | — | `bottom-left-sixteenth` |
| Bottom center left sixteenth | — | — | `bottom-center-left-sixteenth` |
| Bottom center right sixteenth | — | — | `bottom-center-right-sixteenth` |
| Bottom right sixteenth | — | — | `bottom-right-sixteenth` |
