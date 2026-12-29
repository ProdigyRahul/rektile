# Using Rektile

[Start](#start-tiling) · [Access](#window-access) · [Keymaps](#keymaps-and-placement) · [Shortcuts](#keyboard-controls) · [Layouts](#layout-behavior) · [Command line](#command-line) · [Configuration](#configuration) · [Privacy and recovery](#privacy-and-recovery)

## Start tiling

Open **Rektile.app**. The first launch shows an interactive desktop with sample windows. Try a layout, drag a tile onto another tile or workspace, and press **Control–Option–P** to search for a window or command. You can do all of this before you give Rektile access to your windows.

1. Pause any other automatic tiler, including AeroSpace. Two managers can compete for the same windows.
2. Choose **Start tiling** and allow Rektile in **System Settings → Privacy & Security**. [Window access](#window-access) has the steps for your macOS version. Rektile starts arranging eligible windows once access is available.
3. Close the window to keep working. The tiled menu bar icon shows your current workspace number. Choose **Show Rektile** to reopen the controls. Rektile runs as a menu bar app and stays out of the Dock and ⌘Tab. Switching apps with ⌘Tab can bring a window’s workspace forward. Hold ⌘ and drag the icon to reposition it on a crowded menu bar.
4. **Pause tiling** restores original window positions and releases global shortcuts. Resume to reapply the session's workspaces. **Quit Rektile** restores managed windows and ends the session.

To start from a terminal, run `rektile enable on`. If macOS still needs your decision, `rektile enable on --wait` waits silently in the current process. Check `rektile status` for `mode`, `accessibility`, `blockedApps` and `conflicts`. Cancel a pending start with `rektile enable off` or **Cancel**. A pending request ends when the app quits.

## Window access

macOS only lets an app move other apps' windows with your permission. The setting is in **System Settings → Privacy & Security**. Its name and steps depend on your version.

| macOS | Setting | Steps |
| --- | --- | --- |
| 15 and 26 | **Accessibility** | macOS asks. Turn on Rektile in the list |
| 27.0 to 27.2 | **Device Control and Data Access** | macOS asks. Turn on Rektile in the list |
| 27.3 and later | **System & App Protection Override** | macOS does not ask. Click **+**, choose Rektile, then pick one of the two options below |

Access from before an update to 27.3 stays in place. For a new permission, 27.3 offers two options:

- **Override System Protections** lets Rektile arrange every app. macOS lists what an app could do with this access, such as reading messages and seeing what you type, and you confirm each item. Rektile does none of this. [Security](../SECURITY.md) says what it uses.
- **Choose Apps** limits Rektile to the apps you add. Set each one to **At Any Time**. With **Ask First**, macOS would ask again whenever Rektile looks at the app, so Rektile leaves it alone, like an app you did not add. Mouse gestures and trackpad swipes do not work with this option.

Rektile keeps tiling the apps it can reach and names the others above the workspace map. `blockedApps` in `rektile status` counts them. To add one, click ⓘ next to Rektile in the list. An app that should stay out can be set to **Ignore** in **App rules**. To switch to every app, remove Rektile from the list and add it again.

macOS 27.3 also shows an indicator while Rektile controls other apps. That is expected.

## Keymaps and placement

Choose a profile under **Shortcuts → Keymap**. Rektile uses nine workspaces by default. The [AeroSpace reference](reference/AeroSpace.md) covers all 85 stock bindings, named workspaces, import limits and the CLI. Use your own TOML file with **My AeroSpace config**. Changes to Rektile never rewrite that file. The [three-mode shortcut reference](reference/Navigation.md) covers switching, sending, following and display navigation for the Command–digit profile.

If your keymap has modes, such as the service mode of AeroSpace, pause in one and its keys appear low on the screen until you leave it. The panel takes no clicks or keys. Turn it off under **Shortcuts**.

The optional [Omarchy for Mac profile](reference/Omarchy.md) maps Super to Control–Command and adds groups, a scratchpad, pinning, a scrolling layout and modifier drags.

**Snapping** offers a searchable [Rectangle and Spectacle catalog](reference/Rectangle.md). Keep the active keymap, add compatible Rectangle keys or switch to manual placement. The first snap preserves the old window state. Dragging to screen edges is opt-in.

With the Rectangle or Spectacle keymap, **Snapping → Suggest windows for the rest** offers your other windows after a snap. The arrow keys and Return, or a click, choose the one that takes the free space. Commands from the CLI and links never ask.

**Drop zones with ⇧** under **Snapping → Options** shows places for a window while you drag it with ⇧ held. Let go over one to put the window there. Choose three columns, a wide center, quarters or a saved layout. A saved layout gives the places of its windows, whichever apps they belong to, so you can draw your own zones in the layout editor. Where zones overlap, the smallest one under the pointer counts. With automatic tiling, a window in a zone floats above the tiles.

With **Resize windows beside a snapped one with it** under **Snapping → Options**, dragging the border between snapped windows, or repeating a shortcut to change the size, resizes all windows along that line. With **Bring windows snapped side by side forward together**, going to one of them also raises the others, including the ones beside those. Other windows of the app you go to stay where they are, because raising them would take the keyboard.

Use **Snapping → New** to create a placement or capture the current layout. A layout opens apps that have no window yet, waits up to 12 seconds for them and then arranges everything in one step. Nothing moves if a window is still missing. The [Raycast comparison](reference/Raycast.md) lists the matching commands, the grid picker, saved layouts, privacy choices and remaining differences. See the [measured results](benchmarks/README.md) and [test protocol](../Benchmarks/README.md) for the paired Mac comparison and Blood performance data.

## Keyboard controls

The default modifier is **Control–Option** (⌃⌥). Change the preset or click any binding in **Shortcuts** to record a replacement. Escape cancels recording. Delete disables a binding. The displayed keys use physical ANSI positions.

| Keys | Action |
| --- | --- |
| ⌃⌥ P | Open Quick Actions. Type a name, use the arrows and press Return |
| ⌃⌥ H / J / K / L | Focus left, down, up or right, also on the display next to this one |
| ⌃⌥ ⇧ H / J / K / L | Swap with a neighbor |
| ⌃⌥ Tab / ⇧ Tab | Focus next or previous |
| ⌃⌥ 1–9 | Switch workspace |
| ⌃⌥ ⇧ 1–9 | Send the focused window without following it |
| ⌃⌥ Esc | Return to the previous workspace |
| ⌃⌥ . / ⇧ . | Focus the next display or send a window there |
| ⌃⌥ / | Cycle Tall, Wide, Center, Columns, Rows, Grid, Split and Accordion |
| ⌃⌥ R / B | Rotate the layout or balance tile sizes |
| ⌃⌥ = / − | Grow or shrink the selected tile |
| ⌃⌥ `\` / ⇧ `\` | Split to the right or below |
| ⌃⌥ ⇧ Return | Make the selected window the main tile |
| ⌃⌥ Space / F | Float or zoom a window. Repeat to restore |
| ⌃⌥ Z / ⇧ Z | Undo or redo. Hold to choose from earlier arrangements |
| ⌃⌥ Return | Show Rektile |
| ⌃⌥ ⇧ P | Pause and restore windows |

Some actions have no key until you record one in **Shortcuts**, including **Pin or unpin across workspaces**, **Move to or from scratchpad** and **Show or hide scratchpad**. A pinned window floats and stays on its display when you switch workspaces. Scratchpad windows stay hidden until you show them over the current workspace. Quick Actions lists these commands too.

**All workspaces** shows every workspace in miniature, and you can record a key for it too. Press a workspace's own key to go there, or use the arrows and Return. Click a window to focus it, or drag it onto another workspace. The pictures come from the layout, so Rektile never records your screen.

Hold ⌃⌥ Z and your **earlier arrangements** appear as small pictures, each with the change that led to it. Keep ⌃⌥ down and press Z to go further back or ⇧ Z to go forward, or use the arrow keys, and let go to bring that arrangement back. A click works too, and Escape leaves everything as it is. Rektile remembers the last 40 changes until it quits or a display changes. Windows that have closed since are left out, and new ones stay on their workspace. `rektile timeline` opens the same pictures, and `rektile "undo 3"` goes back three changes.

**Recent windows** lists the windows of every workspace, the last used one first. Record a key such as ⌥Tab for it. Hold ⌥ and press Tab until you reach the window, or add Shift to go back, then let go. A quick press returns to the last window. The small map under each name shows where the window stands, which helps with two windows of one app. Esc closes the list without a change.

Shortcuts work locally in the workspace preview. Global shortcuts are registered only during live tiling. If a key is already taken, the app flags it in Shortcuts. The Option-only preset can interfere with typing accented characters.

macOS Secure Input keeps typing private, for example in a password field. While an app holds it, macOS types letters, digits and symbols into that app unless the shortcut includes Control or Command. Arrows, Return, Tab and function keys keep working. If one of your active shortcuts is affected, the menu bar menu and **Shortcuts** say so and show the app that macOS reports. That is usually the app in front, even if another one holds Secure Input.

**Shortcuts → Hold ⌃⌘ to drag** moves a window from any point inside it, resizes it with a right-drag and scrolls through workspaces. It works with every keymap and is on by default only in Omarchy.

## Layout behavior

Drag a window's border to resize its tile, or its title bar onto another tile to swap them. Tall and Wide split off a primary pane. Center keeps it in the middle, with the other windows at both sides. Drag its divider in the map to resize or double-click for a 50–50 split. Columns and Rows support weighted sizes. Grid fills the final row and follows the long axis of the display. Split keeps a binary divider tree. Use **Join** in Quick Actions to group the selection with a neighbor, then rotate or resize the pair independently. Accordion stacks windows with exposed edges.

**Shortcuts → Add app…** gives an app a key of its own, whichever keymap you use. The key goes to the app's last used window on any workspace, and opens the app if it isn't running. Press it again to step through the app's windows. If your keymap already uses the key, the keymap wins. From the command line, use `rektile "open-app com.apple.Safari"`. Links cannot open apps.

**Borrow or return a window** brings a window from another workspace next to your current ones. Press the same key on it again, or choose **Return** beside the map, and it goes back to its old place, size and group. A window that you move somewhere else on purpose is no longer borrowed. After Rektile restarts, borrowed windows stay where they are. The command is `rektile borrow`, or `rektile "borrow ID"` for a certain window.

Tabs put several windows into one tile. Choose **Tabs → Group with** beside the map, or record keys for **Group left**, **right**, **up** and **down** under **Shortcuts → Groups**. Click a tab to bring its window forward, or right-click it to take the window out. `rektile "group with ID"` does the same from the command line, and `group focus next`, `group focus 2`, `group leave` and `group toggle` work in every tiling keymap.

Rektile preserves a tile's slot while it floats. If an app enforces a minimum size, Rektile redistributes space and can reduce gutters. When a layout cannot fit, the preview indicates a temporary Grid or Accordion fallback. The requested layout returns when it fits again. A window larger than the entire usable display can still exceed its bounds.

**General → Largest width of a single window** centers a window that has a workspace to itself on a wide display. It is off by default and works with every tiling keymap. Floating windows do not count, zoom still fills the display and an app's own minimum width wins. A display narrower than the limit is not affected.

**General → Open new windows floating** lets a new window keep its own size above the tiles. It is off by default. **Float** tiles the window. [App rules](#configuration) and imported AeroSpace rules that tile or float an app come first. Windows that were already open when tiling began or resumed, or that Rektile recognizes from its last session, are not affected. Neither are windows that come into view with another macOS Space. In keymaps that leave windows where they are, every window floats anyway.

**General → Keep floating windows above other tiles** brings floating and pinned windows back up when you go from one tile to another. It is off by default. The window you are using can still cover them, because macOS keeps it on top. A floating window of the app you are using stays where it is, since raising it would take the keyboard. An app that comes to the front by itself when its window is raised is left alone until Rektile restarts.

**General → Outline the window you are using** draws a red line around the window with the keyboard, for a moment **After a switch** or **Always**. It is off by default and works with every keymap. The line fills three points of the gap around the window, so nothing covers the content. It hides while you drag a window and in full screen.

**General → Focus the window under the pointer** selects a window once the pointer has moved onto it and rested for a moment. It is off by default and works with every tiling keymap. Nothing changes while a menu, dialog or another app's window covers the tile. An AeroSpace file with `focus-follows-mouse.enabled = true` turns it on by itself.

**General → Swipe between workspaces** steps through workspaces with three or four fingers on the trackpad. It is off by default. A swipe goes to the next or previous workspace that has windows, on the display under the pointer, and stops at the last one. It follows the natural scrolling setting of macOS: with natural scrolling, swipe left for the next workspace. One swipe is one step, however long it is. Lift all fingers before the next one. Short or mostly vertical movements, a pinch and a pressed mouse button do nothing. If macOS uses the same number of fingers to swipe between full-screen apps, both respond. Change one of them, in Rektile or in **System Settings → Trackpad → More Gestures**. On macOS 27.3, swipes do not work with **Choose Apps**.

**General → Show the workspace name when it changes** names the new workspace and shows the icons of its apps for about a second, low on the display that changed. It is off by default. It appears after the windows are in place, takes no clicks and never the keyboard. Nothing is shown if every display keeps its workspace, for example when you only move to another display. With **Reduce motion** in macOS it disappears without fading.

**General → Displays** splits a wide display into areas that each work like a display, with their own workspace. Choose two halves, a wide center or three thirds. For other sizes, add the display to the settings file with two to four parts in percent, from left to right:

```json
"displays": [{ "name": "LG ULTRAWIDE", "split": [30, 70] }]
```

macOS still sees one display, so a window in native full screen covers all areas.

**General → Remember each set of displays** keeps one arrangement for the laptop alone, one with the monitor at your desk, and so on. Connect or disconnect a display, and every window returns to the workspace, tile and size it had with that set. Windows you opened meanwhile stay on their workspace. Undo returns to the arrangement before the change. A state that lasts less than 15 seconds, for example while displays wake up one by one, is not remembered. Rektile keeps this until it quits.

**General → Hold a workspace key to peek** lets you look at another workspace without staying there. Hold its key, and release it to return to the window you came from. A press shorter than about a third of a second switches as usual, with no added delay. You also stay if you click or use another shortcut while holding the key. It is off by default.

These workspaces are separate from macOS Spaces. Each connected display shows a distinct workspace. Switching to one already visible focuses its display. Keep one native Space per display for predictable results. Native fullscreen, hidden apps and manually minimized windows are left alone, and return to their tile afterwards. A window with native tabs is one tile. Dialogs and windows of a fixed size float on their workspace. Some third-party apps expose incomplete or nonstandard Accessibility behavior.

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

`rektile subscribe` prints a line of JSON for every change, which suits menu bar tools and scripts. Name the events you want or pass `--all`. It starts with the current state, unless you add `--no-send-initial`. The fields never include a window title.

| Event | Fields |
| --- | --- |
| `focus-changed` | `windowId`, `workspace` |
| `focused-workspace-changed` | `workspace`, `prevWorkspace` |
| `focused-monitor-changed` | `monitorId`, `workspace` |
| `layout-changed` | `layout`, `workspace` |
| `mode-changed` | `mode` |
| `window-detected` | `windowId`, `workspace`, `appBundleId`, `appName` |
| `window-moved` | `windowId`, `workspace`, `prevWorkspace` |
| `window-closed` | `windowId`, `workspace` |
| `binding-triggered` | `mode`, `binding` |

```sh
rektile subscribe focused-workspace-changed layout-changed
```

With `rektile` on your `PATH`, the Tab key completes commands, snap actions, workspace names and saved layouts. Add one line to the settings of your shell:

```sh
eval "$(rektile completions zsh)"    # ~/.zshrc, after compinit
eval "$(rektile completions bash)"   # ~/.bash_profile
rektile completions fish | source    # ~/.config/fish/config.fish
```

`preview`, `default-config`, `check-config PATH` and `check-aerospace PATH` run offline. The remaining desktop commands operate on the current mode of the running app. A successful command acknowledges a model update. Physical window changes run asynchronously. Commands return 0 for success, 1 for a connection or runtime failure and 2 for invalid input. Use `--debug` before a desktop command to address Rektile Debug.

## Configuration

Rektile saves settings to `~/.config/rektile/config.json`. **General → Show in Finder** creates it if needed. After editing, run the following commands.

```sh
dist/rektile check-config "$HOME/.config/rektile/config.json"
dist/rektile reload
```

See [the example](../examples/config.json) for workspace names, app rules and shortcut overrides. The app validates the complete document before applying it. If the file changed since Rektile loaded it, automatic saving stops. Reload to adopt the file and discard pending in-app changes. Unknown fields, duplicate bindings, conflicting keys and out-of-range values fail validation. Gap and margin values range from 0 to 64 logical points. Main pane ratios range from 20 to 80 percent. `soloWidth`, the largest width for a single window, is 0 for no limit or 480 to 7680 points. `rektile solo-width 1600` and `rektile solo-width off` change it from a terminal. `focusFollowsMouse` is `true` or `false`. `swipeFingers` is 3, 4 or 0 for no swipes. `workspaceIndicator`, `floatNewWindows` and `peekWorkspaces` are `true` or `false`.

Rektile suggests a rule when you float, tile or move the new windows of an app the same way three times in a row. It looks at how you left a window two minutes after it opened, or when it closed. The question appears once, low on the display, and never takes the keyboard. If you don't answer, it stays in **App rules**. After **No**, Rektile never asks about that habit again. **App rules → Suggest rules** turns this off and forgets what it has counted.

Native app rules match exact bundle identifiers. Imported AeroSpace rules can also use ordered predicates and regular expressions. New windows can tile, float or go to a workspace. Ignored apps are excluded. **Turn off shortcuts in this app**, in the menu of a rule, leaves every key to that app while it is in front. Putting a rule on an already open window does not retroactively route it. Names, preferred layouts, ratios, gaps, rules and shortcut changes survive a restart. So do window order and workspace assignments. Rektile matches open windows by process and frame, and windows of an app that was reopened by app and frame, for 90 seconds after it starts. Windows that are hidden, minimized, in fullscreen or on another macOS Space keep their place until they return.

The selected keymap, shortcut additions, custom placements and saved layouts live in `~/.config/rektile/profile.json`. The file is created on the first change. User-provided TOML files are read-only inputs. Neither configuration nor saved layouts are synchronized remotely.

## Privacy and recovery

Rektile works locally. The map uses app icons and geometry. It does not capture screenshots, record keystrokes, read window titles or upload desktop data. A private Unix-domain socket accepts bounded commands from the current account.

Inactive workspaces park windows at the screen edge, with minimization as a fallback when an app prevents that move. Before parking, Rektile records process identity and frame information in `~/Library/Application Support/Rektile/recovery.json`. After an interrupted session, start tiling again to recover matching windows, then pause to restore them. Recovery depends on the same processes still running, window access and a matching parked frame. The layout of the session is kept next to it in `session.json`: app identifiers, process identities, frames and workspaces, never window titles. Delete the file while Rektile is not running to forget it.
