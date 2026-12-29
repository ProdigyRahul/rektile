# Changes

## Unreleased

**New**

- Drop zones. Hold ⇧ while you drag a window to see places for it, and let go over one. Choose three columns, a wide center, quarters or one of your saved layouts under **Snapping → Options**. Off by default.
- Pause in a mode of your keymap, such as the service mode of AeroSpace, and its keys appear on the screen until you leave it. Turn it off in Shortcuts.
- `rektile subscribe` also reports when the layout changes and when a window closes or goes to another workspace. The guide lists all events and their fields.

**Better**

- With Rektile's own shortcuts, focusing left, right, up or down goes on to the display that lies there, or to the next area of a split display, once there is no window left on this one.
- The options for snapping are sorted into groups and look like the other settings.
- Buttons and menus have the same size on every settings page, and long labels wrap instead of being cut off.
- The history names grouping, moving and borrowing windows instead of calling them "Change".
- The marked place for a dragged window has the color of the rest of the app.

**Fixed**

- Bringing an app to the front no longer fails when another process quits in the same moment.
- Trackpad swipes and drags with ⌃⌘ start working again by themselves if macOS stops sending their events, for example after sleep.
- Places for a dragged window no longer appear while you drag its border to resize it.
- The last window of a tab group no longer keeps an empty row of tabs while the others float or are minimized, and tabs on the map stay below floating windows.

## 0.7.0 · 29 December 2026

**New**

- Hold the undo key to see your earlier arrangements as small pictures. Press it again to go further back, or use the arrow keys, and let go to bring one back. A short press still undoes one step at once.
- Group windows into tabs, in every layout and tiling keymap. A group takes the place of one window, and a click on a tab brings its window to the front. Group windows from the inspector or with a shortcut. The tabs show app names, never window titles, and can be turned off in General.
- Rektile suggests a rule when you float or move the new windows of an app the same way three times in a row. Answer the question or leave it for later in App rules. It counts on this Mac only and keeps nothing about the windows. Turn it off in App rules.
- Borrow a window from another workspace, and send it back to its exact old place with the same key. Record a key for **Borrow or return a window** in Shortcuts. A quick press brings the last window you used elsewhere, and holding the key lets you choose.
- Give an app a key of its own, with every keymap. The key goes to the app's last window on any workspace, steps through its windows when you press it again, and opens the app if it isn't running. Add apps in Shortcuts.
- A saved layout opens the apps it needs, waits for their windows and then arranges everything. Add an app that isn't running with **Other app…** in the layout editor. Links never open apps.
- Outline the window you are using, for a moment after each switch or all the time. The line lies around the window and never covers it. Off by default, in General.
- Bring windows of different apps forward together if they are snapped side by side. Off by default, under Snapping → Options.
- Keep floating windows above the tiles you are not using. The window you are using can still cover them. Off by default, in General.
- Complete commands, snap actions, workspace names and saved layouts with the Tab key in zsh, bash and fish. See the guide for the line to add.

**Better**

- Undo keeps working after a window opens, closes or is minimized. Windows that closed are left out, and new ones stay on their workspace.
- Messages appear in the title row of the window and no longer cover the layouts.

## 0.6.0 · 29 December 2026

**New**

- A redesigned window. The map shows every connected display where it stands on your desk, and you can drag windows between them. Layouts sit in a toolbar below it. Shortcuts, Snapping, App rules and General open from the sidebar.
- **All workspaces** shows every workspace at once. Press a workspace's key to go there, click a window to focus it, or drag it to another workspace. It needs no screen recording permission.
- **Recent windows** switches to a window on any workspace. Hold its modifiers, press the key until you reach the window, and let go. Like All workspaces, it has no key until you record one.
- The Center layout keeps the main window in the middle of a wide display, with the others at both sides. Dragging either divider keeps it centered.
- Split a wide display into two to four areas. Each one has its own workspace, and every command, shortcut and swipe treats it like a display. Choose the split in General.
- Fill the rest of the screen after a snap. Rektile shows the other windows in the free space, and the one you choose takes it. For the Rectangle and Spectacle keymaps, off by default.
- Resize a snapped window, with the mouse or by repeating its shortcut, and the windows beside it make room. Off by default, under Snapping → Options.
- Remember one arrangement for each set of displays. When you dock or undock, every window returns to its workspace, tile and size from the last time those displays were connected. Off by default.
- Hold a workspace key to look at that workspace, and release it to return. A short press still switches, with no delay. Off by default.
- Drag a window from anywhere with ⌃⌘, right-drag to resize it, and scroll through workspaces, now with every keymap. Turn it on in Shortcuts.
- Type @, € or ł with the right ⌥ key while the left one drives Rektile. Turn it on in Shortcuts if your keymap uses ⌥ alone.
- Turn off Rektile's shortcuts while a certain app is in front, such as a remote desktop or a game. Open the app's menu under App rules.

**Better**

- Place the windows of different apps at the same time. An app that is slow or frozen no longer holds up the others.
- Tile new windows without delay while another app keeps moving or resizing its own window.
- Use less energy. Rektile looks for unreported changes less often while nothing happens, and not at all while the screen is locked or the displays sleep.
- Free the memory for app icons soon after Quick Actions or the workspace name has disappeared.
- Drag a snapped window away to give it back the size it had before.
- Move the selected window to another workspace from the inspector.
- Use a function key such as F13 as a shortcut without modifiers, and import AeroSpace files that do. A key that Rektile cannot use is skipped with a warning instead of rejecting the whole file.
- Step through more than nine workspaces in number order, so 2 comes before 10. The Omarchy keymap keeps 0 after 9.
- Number displays from left to right in saved layouts with every keymap.

**Fixed**

- Leave windows out of the Dock when an app freezes while you switch workspaces. Rektile could minimize one of them, or jump back to the other workspace once the app woke up.
- Place windows correctly while VoiceOver or a similar tool is running. Apps used to animate each move and stop halfway.
- Keep saved layouts and snapping settings when the AeroSpace file they were used with no longer loads. The next change used to erase them.
- Keep trackpad swipes working after Rektile or the Mac was too busy for a moment. They used to stop until you paused and resumed tiling.
- Pass clicks and scrolls on at once while mouse gestures are on, and keep shortcuts and the menu responsive, even if an app doesn't answer.
- Keep pinned windows visible when their display is unplugged, and a scratchpad window in the scratchpad when you drag it to another display.
- Return to the last used window in every keymap when the one in use closes or leaves.
- Keep Float, Tile or Ignore from an app rule when the keymap lacks the rule's workspace.
- Apply the current snap gap after undo and redo.
- Overlap windows with `layout accordion vertical` in the native keymap, and report a resize that changes nothing instead of adding an empty undo step.
- Step from an empty workspace to its neighbor with `workspace --stdin next|prev`.
- Keep pop-up buttons readable when macOS changes between dark and light while the window is open.
- Leave the arrows, Return and Escape to an input method while it composes a word in Quick Actions.
- Show the file that has the problem, which can be the AeroSpace file, instead of always the settings file.

## 0.5.0 · 29 December 2026

- Remember windows that leave an app's list without closing. Entering fullscreen, changing macOS Space or locking the screen no longer moves them to the current workspace.
- Keep a window in its tile when you open, select or close one of its native tabs.
- Stay on the current workspace after an app quits or is hidden, or one of its windows closes, and return the keyboard to a visible window.
- Hold the layout while an app is briefly unresponsive instead of closing the gap and opening it again.
- Drag a window border to resize a tile. Its neighbor takes up the difference, in every layout with a divider there, and undo restores it.
- Follow a floating or snapped window to the display you drag it to. It used to jump back.
- Show the workspace of a hidden window when you pick that window from its app's menu.
- Give a reconnected display the workspace it was showing before.
- Restore windows inside the connected displays when you pause or quit, even if their original display is gone.
- Hide windows at the left edge when the Dock is on the right, where macOS pushed them back into view.
- Accept the size an app insists on instead of asking for the same size forever, and ask again when a taller display cut a window short.
- Treat a window with an open sheet as focused, and keep watching an app that was too busy when it was first found.
- Remember which workspace, tile and size every window had, and put them back after Rektile or the Mac restarts.
- Keep dialogs and windows with a fixed size on their own workspace, floating. They used to stay on screen on every workspace. A dialog no longer ends zoom.
- Limit the width of a single window on a wide display and center it, with every tiling keymap. Off by default.
- Focus the window under the pointer, now a setting for every tiling keymap. It waits until the pointer rests and no longer raises a tile through a dialog, menu or other window that covers it.
- Say in the menu and in Shortcuts when macOS Secure Input pauses some of your shortcuts, with the app that macOS reports.
- Record shortcuts for pinning and the scratchpad in the Rektile keymap, or find them in Quick Actions. They have no key by default.
- Name the right permission on every macOS version. On macOS 27.3, show the steps for System & App Protection Override, and say which apps Rektile can't arrange if you allow only some.
- Swipe between workspaces with three or four fingers on the trackpad. It goes to the next workspace with windows on the display under the pointer and follows your scrolling direction. Off by default.
- Show the name of a workspace and its app icons for about a second when a display changes to it. Off by default.
- Open new windows floating at their own size. App rules and imported rules come first. Off by default.
- Build with Blood 0.0.26. That release refuses to open a project that asks for an older compiler, so `make setup` failed on a Mac with the current Blood.
- Release the project under the MIT license, with a shorter README, a user guide, and contributing and security guidelines.
- Compare features and performance with the current AeroSpace 0.23.0-Beta and Rectangle 2.0.7.
- Change the accent, app icon and sample wallpaper from orange to blood red.

## 0.4.12 · 29 December 2026

- Ask macOS for its space-efficient memory allocator when the app is opened. An idle session needs about 2 MiB less.
- Create the application menu when a window or panel first opens instead of at launch.
- Release the preview wallpaper when the control window closes, and the menu bar menu items after the menu closes.
- Apply the launch environment in each product's `Info.plist` to its benchmark host, as macOS does when it opens an app.

## 0.4.11 · 28 December 2026

- Resize each window once per action. Pick the order of moving and resizing that keeps the window inside the visible area, including when it returns from an inactive workspace.
- Write the recovery record in place through an open file before parking windows. Earlier versions replaced the file, which held up workspace switches by about a millisecond.
- After a focus event, ask only for the focused window. Read every window again when the answer differs or something else changed.
- Trust the measured frame when a busy app applies a request after its reply timed out, instead of reporting that the window could not be arranged.
- List running applications after a launch, exit, hide, wake or display change, and every 32 seconds, instead of every 4 seconds.
- Read engine replies without a general JSON decoder, compile the snapping catalog into the engine and share unchanged tables between undo steps.

## 0.4.10 · 28 December 2026

- Combine frame notifications and ignore echoes only for the specific window being positioned. Continue handling mouse drags, focus, display changes and other windows.
- Reshape tiles with fewer intermediate moves. Check the measured frame, retain the fallback for clamped windows and shrink before moving down to the Dock edge.
- Use one serial Accessibility queue, load the unbound snapping catalog on demand, release preview state when tiling begins and avoid clearing unused settings buffers.

## 0.4.9 · 28 December 2026

- Keep a newer macOS application switch from being undone by a previous window placement.

## 0.4.8 · 28 December 2026

- Prefer a visible menu bar slot on notched displays while respecting a position you have already saved.
- Let the main queue finish restoring windows when you use `quit-server`.

## 0.4.7 · 28 December 2026

- Rename the app, CLI, package, settings directory and URL scheme to Rektile. The new app identifier requires a fresh Accessibility approval.
- Allow local installs to use a consistent development signature and check identity changes before replacing a signed installation.

## 0.4.6 · 28 December 2026

- Check macOS focus before a keyboard move. Rapid moves stay in order, and an untracked dialog cannot send the previous window to another workspace.
- Ignore stale focus events from parked windows, honor application switches and remember the last focused window after a transfer. Keep keyboard input away from hidden windows on empty workspaces.
- Apply focus changes made from the workspace map, keep queued shortcut events in their original binding mode and support a cancellable `enable on --wait` request.
- Reduce command parsing, repeated window lookups and redundant recovery writes. Keep preflight protection and reconcile changes when macOS adjusts a parked frame.
- Add isolated navigation tests and paired benchmarks for switching, sending, following and going back.

## 0.4.5 · 28 December 2026

- Fix an AppKit one-point sizing error when growing a window against the bottom of the visible display.
- Expose app-wide move-and-follow in the map and menu bar. Sending a different app into the current workspace preserves the selected window.
- Keep known minimized windows on their workspace during profile changes. Fit long mode lists in the shortcut picker.

## 0.4.4 · 28 December 2026

- Use the predicted tile dimensions when splitting windows discovered in the same scan. Keep their original frames for restoration.
- Preserve a snap through parking and pause. Honor windows manually moved while paused.
- Treat workspace names selected from the map and menus literally, including names like `next`. Handle temporary display slots beyond the original nine workspace preferences.

## 0.4.3 · 28 December 2026

- Build Quick Actions from a single window inventory, cache normalized text, instantiate only visible rows and release dismissed panels.
- Keep a bounded icon cache and defer startup-service lookup until General settings opens.
- Add an in-memory list of installed applications to the live Omarchy launcher. Preview never opens an app.
- Preserve pinned windows when workspaces trade displays. Respect learned minimum sizes in manual rows and columns.
- Expose permission status, conflict counts and workspace totals in the local status reply.

## 0.4.2 · 28 December 2026

- Reconcile stable snapshots without allocating a lookup map. Recover focus in a single pass over the windows and workspaces.
- Skip layout work for ordinary focus changes. Recalculate when zoom, overlays, folded groups or scrolling affect what is visible.
- Cache the serialized workspace and monitor labels. Add equivalence tests and an optimized Swift test target.

## 0.4.1 · 28 December 2026

- Submit frame changes to the serial Accessibility worker without waiting for menu rendering.
- Keep application and display information during frame-only updates. Refresh after topology changes, wake and recovery scans.
- Avoid redundant menu updates and duplicate resize calls. Exercise rapid switches, cancellation and restoration on disposable windows.

## 0.4.0 · 28 December 2026

- Add the optional Omarchy for Mac profile with 119 keys, modifier drags, nested splits, a scrolling strip, pinning, scratchpad and groups.
- Pick a grid with a keyboard or mouse. Recheck focus before moving the window.
- Capture, edit, duplicate, save and undo custom placements and multi-app layouts without collecting window titles.
- Extend placement with relative sizes, signed offsets, independent gaps, optional display traversal and local placement links.
- Protect the profile file from conflicting edits. Preserve the tree when refreshing a compatible keymap.
- Rebuild Swift clients when generated C layouts or Blood libraries change. Add a separate foreground fixture for repeatable end-to-end measurements.

## 0.3.0 · 28 December 2026

- Load stock and personal AeroSpace keymaps, modes, callbacks, application rules, display assignments and per-monitor gaps.
- Add named workspaces, nested tile and accordion containers, app-wide moves and directional monitor navigation.
- Add 144 Rectangle actions, both shortcut presets, a searchable snapping inspector and optional drag previews.
- Extend the CLI with filtered queries, event subscriptions, safe command sequences and explicit native window operations.
- Check both keyboard presets and the actual window management path using disposable AppKit windows.

## 0.2.1 · 28 December 2026

- Preserve changes made by an external editor while an app settings save is pending.
- Keep symlinked configuration files connected to their targets.
- Drag the main divider in Tall and Wide. Double-click it for equal halves.
- Keep the layout controls visible at the minimum window size during permission setup.
- End CLI help output with a newline.

## 0.2.0 · 28 December 2026

- Search windows across workspaces, layouts and commands with Quick Actions.
- Join neighboring windows into a nested split or promote a window to the main tile.
- Edit direct layout and join bindings. Detect collisions even with reordered modifiers.
- Preserve workspace membership while paused and release global hotkeys until resume.
- Ship separate debug and release bundles with matching Blood interfaces, version reporting, a per-user installer and verified ZIP and DMG archives.

## 0.1.0 · 28 December 2026

- First Apple Silicon build with the Blood tiler, CLI, seven layouts, nine workspaces and multi-display policy.
- Native menu bar controls, interactive preview, app rules, shortcuts, undo and redo.
- Detect minimum sizes, recover parked windows and restore frames on pause or quit.
