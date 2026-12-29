# Engineering notes

## Boundaries

The [Blood package](../package.blood) owns geometry, layout selection, constraints, workspaces, spatial navigation, the command grammar, settings validation, shortcut resolution and the CLI. It uses the pinned compiler, its standard library and the official TOML package pinned by `package.lock`. macOS is an adapter, with no Apple APIs or raw window handles in the model.

| Area | Main files |
| --- | --- |
| Policy and membership | `src/model.blood`, `src/windows.blood`, `src/workspaces.blood`, `src/loans.blood` |
| Which windows to raise | `src/lifting.blood`, `Mac/Platform/FloatLifting.swift` |
| Geometry and fitting | `src/geometry.blood`, `src/layout.blood`, `src/constraints.blood` |
| Nested trees, monitors and profiles | `src/tree*.blood`, `src/monitors.blood`, `src/aero_*.blood` |
| Snapping and saved layouts | `src/snap*.blood`, `src/placement.blood`, `src/window_plans.blood` |
| Groups, scratch, mouse and trackpad gestures | `src/groups.blood`, `src/overlay.blood`, `src/dwindle.blood`, `src/pointer.blood`, `src/swipe.blood` |
| Suggested rules | `src/habits.blood`, `Mac/Habits.swift` |
| Commands and CLI | `src/commands.blood`, `src/actions.blood`, `src/main.blood`, `src/completions.blood` |
| Settings and keys | `src/config.blood`, `src/shortcuts.blood` |
| C interface | `src/bridge.blood`, `Bridge/module.modulemap`, `Mac/Engine.swift` |
| Desktop and recovery | `Mac/Platform/` |
| Native app | `Mac/Main.swift`, `Mac/Controller*.swift`, `Mac/Views/` |
| Undo and its pictures | `Mac/History.swift`, `Mac/Views/Timeline.swift` |

Use `blood guide`, `blood guide std` and `blood guide ffi` for the support matrix and the compiler's actual signatures. Blood is pre-alpha, and each release can raise the oldest project version it opens. Upgrade the pin in `package.blood` and `package.lock` together, then run `make verify` and compare `make bench`.

## State and geometry

The host provides stable, nonzero, per-session IDs. The default profile uses nine workspaces. Named profiles support up to 128 unique names mapped to one-based slots. Use the name at the CLI and drag-and-drop boundary. A workspace named `0` is distinct from the zero sentinel for an unassigned slot. Display areas in logical points use a top-left coordinate system relative to the primary screen. Secondary monitors can have negative coordinates. Each display has one visible workspace. A workspace appears on at most one display.

Each client stores a floating home, current target rectangle, size hints and a divider before the tile. In Split mode the oldest divider in a range is its root. Inserting a leaf increments the split order. Removing a leaf collapses its parent. Swapping occupants leaves geometry attached to the original slots. Layouts round cumulative endpoints so the last edge lands on the usable boundary.

The constraints pass first attempts the requested layout. It distributes available space above the measured minimums and can reduce spacing before considering Grid or Accordion. The temporary effective layout is separate from the saved preference.

## Native bridge

`make native` builds the release and debug Blood archives, generates the header and compares both ABI declarations. `rt_step` takes caller-owned buffers with explicit lengths. A blank command reconciles a complete observation snapshot. Other calls execute exactly one command. The return value on success is the new record count plus one. Negative values indicate invalid state, a bad command, an unavailable action or insufficient capacity. Zero is reserved for a runtime trap.

Build Swift through the Makefile. The `scripts/swift-native.sh` wrapper tags each Swift and test compilation with the generated header and native archive fingerprint. This prevents stale Swift value witnesses after a C record changes size and forces relinking after policy changes. The header remains generated output.

Swift copies the model before a transaction and checks the Blood trap record before accepting any output. `rt_preferences` returns a normalized settings document or a UTF-8 diagnostic. The operating system retains ownership of native window handles.

## macOS behavior

The main actor owns presentation and command dispatch. A separate actor serializes window discovery, placement and restoration. Observers coalesce bursts of AX events. Asking an app to report its windows takes up to eight requests, and a hung app lets each attempt run into the timeout. This happens on a queue of its own, so neither the main thread nor a placement waits for it. The main actor adds the finished observer to its run loop and then reads the windows once more, because one can have opened in between. An answer for an app that has quit in the meantime is dropped together with its observer. A fallback refresh reads the windows of known applications every four seconds, because some apps do not report every change. After three of these in a row without any news, only every eighth one takes place. A change that no event reports is therefore noticed within 4 seconds while something is happening and within 32 seconds otherwise, plus up to 0.6 seconds of timer tolerance. Every event returns to the short interval. So does a repair that finds a difference or an app that did not answer. The interval is never extended while an app has not accepted all notifications or macOS blocks access to one. Nothing is read while the screen is locked or the displays sleep. The four-second timer then only checks whether that is still so, and also pauses the watch for a resting pointer. Listing the applications takes about 10 ms. It runs off the main thread, which the AppKit headers allow for `runningApplications` and `NSRunningApplication`, and it only follows a launch, exit, hide, wake, Space or display change, the first refresh after one, and every 32 seconds. After a focus event the app first asks for the focused window alone and stops there if that window is already selected. Events that arrive while a scan reads windows do not cancel it. They are noted for the next scan, which starts when this one has finished, so an app that moves its own window all the time cannot keep new windows from being tiled. For the same reason a burst of events keeps the first deadline. A scan that could not use its result gives back what it was asked to look at. If a focus event arrived in the meantime, the scan starts over, at most twice in a row. After that it arranges the windows and leaves the focus to the next one. Only a drag cancels a running scan, because nothing may be placed while the user holds a window. A revision check prevents a stale refresh from overwriting newer commands. The adapter avoids unnecessary writes to windows whose actual size already matches the last accepted result.

macOS 27.3 can limit window access to chosen apps. `AXIsProcessTrusted` is then true as soon as one app is allowed, so `WindowAccess.swift` asks macOS about every app at once, and about each running app only if that answer is no. The option for this is public in the 27.3 SDK. It is looked up by name because Rektile also builds with older SDKs, and before 27.3 there is nothing more to ask. The answers come from macOS and not from the apps, so a slow, hidden or windowless app never counts as blocked. They are renewed after a launch and with the fallback refresh, which stays at four seconds as long as an app is blocked. Scans and observers skip a blocked app, because a request to one set to Ask First makes macOS show its question again. A session event tap is created but stays silent with this access, so modifier drags are off and the settings say why. This was written from Apple's headers and published reports. Check it on a Mac with 27.3 before changing it.

VoiceOver and similar tools turn on `AXEnhancedUserInterface` in an app, and AppKit then animates each move that another app asks for. Measured with the test fixture on macOS 26.7, a window that was moved and then resized never reached the new position. `EnhancedInterface` turns it off for one app during a placement and restores it. Each scan reads the attribute in the same request as the list of windows, so only apps that have it on cost further requests: one to check that it is still on, one to turn it off and one to turn it on again. Without the check, Rektile could turn it back on after the tool has quit.

Each resize makes the target app lay out and draw its window. Placement sends the requests for all windows before it reads any result, on a separate thread for each app, so a slow app delays only its own windows. It chooses an order of moving and resizing that needs only one, then measures the result. The measured frame wins over the reply, because a busy app can apply a request after it timed out.

`Recovery.swift` writes the record of parked windows before moving them. It overwrites one open file with a single padded write. The record survives a crash of Rektile but is not flushed to disk, since the windows themselves do not survive a restart of the Mac.

The app avoids private Space APIs and does not require changes to System Integrity Protection. Activation, native fullscreen, transient sheets and minimum-size handling vary between apps. An AX failure is not proof that a window closed. Treat timeouts and hidden windows conservatively.

While any process holds Secure Input, macOS does not match a Carbon hotkey that types a visible character and has neither Control nor Command. The key goes to the focused app instead. This was measured on macOS 26.7 with synthetic key events while a second process held it. Skipped: section sign, J, 7, minus, slash, grave, keypad 1 and keypad plus alone, J and 7 with Shift, and section sign and keypad 1 with Shift, Option or both. Delivered: every tested combination with Control or Command, and Left Arrow, Home, Return, Tab, Space, Escape, Delete, Forward Delete, keypad Enter and F20 alone. Other keys are assumed to behave like their group. Option with Space, Return or Tab was not measured and counts as unaffected. The session dictionary named the app in front, not the background process that held it, so the interface presents the name as a report.

Raising a window of an app in the background with `AXRaise` puts it right below the focused window and does not activate its app. This was measured on macOS 26. Raising a window of the focused app would move the keyboard, so `src/lifting.blood` decides which windows to raise and `WindowServer.lift` leaves out that app. It happens once macOS has confirmed the focus and again 120 ms later, because an app can report its new focus before its window has moved up. An app that comes to the front anyway loses the keyboard again and is left alone from then on.

The focus outline is a panel ordered right below the focused window by its window number, so it never covers content and never takes a click.

A new window is compared with itself two minutes later, or when it closes. `src/habits.blood` counts a correction only if it equals the last one for that app, and starts over when a tiled window was left alone. Windows that float by themselves or close early do not count. After the third time in a row the app asks once. An app with a rule is never counted.

Undo keeps up to 40 copies of the engine value with the time and the title of the change, in memory only. Before an earlier arrangement returns, `Engine.adopting(windowsOf:)` brings it up to date with the windows that are open now. A change of displays clears the history.

Global shortcuts use Carbon hotkey registration. No keystroke tap is installed. The local control server checks the peer UID, private directory ownership and permissions. Each connection carries one command of at most 4,096 UTF-8 bytes. A JSON envelope for a piped command is capped at 65,536 bytes and the stdin data at 32,768 bytes. Requests normally end at write-side EOF. Subscriptions send a newline and keep the connection open for events. No command received through the socket can run a shell.

Trackpad swipes use a second, listen-only event tap for gesture events, created only while tiling runs with the setting on. `CGEventType` has no public constant for these events, so the mask comes from `NSEvent.EventTypeMask.gesture`, which has the same value. The touches come from `NSEvent.allTouches()`. No private framework is involved. `TrackpadSwipes.swift` passes finger positions in tenths of a millimeter to `src/swipe.blood`, which decides whether they are a swipe. macOS disables a tap when the main thread was too busy to answer it. It is then turned back on. If macOS refuses the tap or it times out three times within a minute, it is removed and the setting says so. It is created again the next time tiling starts.

Blood decides whether a new window floats. The host only reports two facts about it: `opened`, if the window was not there when tiling began, and `ruled`, if a rule for its app tiles or floats it. For `opened`, `OpenedWindows` keeps the first list of windows that each app reports after tiling began or resumed, or after macOS changed Space. An app that was launched later has only new windows.

The workspace indicator is one panel, reused while switches follow each other and released half a minute after the last one. It ignores the mouse and cannot become key. It is updated after a placement has finished and focus is set, so drawing it never holds up a switch. It compares the workspace names per display with those of the last placement, which leaves out new displays and the first scan. Its window level is its own, so that focus under the pointer can look past it.

The Omarchy modifier-drag handler uses a mouse-only event mask. This tap is active, so macOS holds every click, drag and scroll back from all apps until it has answered. It therefore runs on a thread of its own and never waits for the main actor, which publishes the current layout to it. Events without the modifiers pass straight through. `GestureFilter` owns a button from the press it took to its release, also if the gesture was cancelled, the tap was replaced or tiling was paused in between. An app sees either the whole click or nothing. The main actor gets the gestures in order and checks each of them against the layout it has by then. All imported profiles, the placement shelf and shortcut overrides are validated before a live replacement. Geometric URL actions are opt-in and require a live focused window. There is no URL path to launch, close or minimize an app. The private benchmark build only sees its own disposable fixture. Its compile-time entry point and scheme are excluded from regular builds.

## Memory

An idle session needs about 8 MiB, almost all of it in macOS frameworks. Measure the physical footprint, which Activity Monitor shows as Memory. Resident size also counts pages shared with other apps.

- `LSEnvironment` in `Info.plist` sets `MallocSpaceEfficient`, which saves about 2 MiB. The variable is undocumented. macOS applies it only when it opens the app, not when the binary is started from a shell. The package check requires the key.
- Nothing that only a window needs may be created at launch. The application menu follows the first window or panel. The preview wallpaper and app icons are released when the control window closes, and menu items after the menu closes. Quick Actions and the workspace indicator release the icons too, unless another window still shows them.
- Keep SF Symbols as symbol images in menus. Bitmap copies save another 1.3 MiB but lose the alignment AppKit gives to symbols.
- A different signing identity alone can move the footprint by about 0.2 MiB with the default allocator. Compare smaller differences across several identities.

## Testing

Run `make format` before `make verify`. The default suite runs without Accessibility access. The separate `make test-ax` suite requires permission for the test process and uses an isolated fixture PID. It checks actual positions, constraints, switching, recovery, pause, resume and window notifications. It never requests access on the user's behalf.

For additional coverage use `blood test --asan`, `blood test --release --seeds 4096`, `make bench` and `make snapshots`. Never compare a pure layout benchmark with end-to-end latency. Compare the same workload, build and hardware and report the boundary measured.

## Packaging and release

The default release identifier is `app.rektile.mac`. Rektile Debug uses `app.rektile.mac.debug`, `~/.config/rektile-debug` and a separate application-support directory. Use `dist/rektile --debug status` to address the debug session. Avoid running two live tilers at once.

1. Update the package version and Blood CLI constant together. Update the bundle build number when shipping a new build. The package gate rejects disagreement.
2. Run `make setup`, `make release` and the isolated `make test-ax` on an authorized machine. Inspect the rendered views and restart behavior.
3. Verify from a clean checkout. Check both archives and the extracted app. Tag the tested commit locally. Publishing is a separate action.

Local builds use ad hoc signing. For a stable development identity set `SIGN_IDENTITY` explicitly when building. Ad hoc rebuilds can require renewed Accessibility approval. Public releases need a separate Developer ID, secure timestamp and notarization process. No credentials belong in this repository.

## Other platforms

The Linux CI job checks the Blood package and CLI. The macOS job builds the native adapter. A Windows port would need a Win32 window discovery and positioning layer, a shortcut service, tray UI, recovery handling, per-monitor DPI conversion and a local transport to replace the Unix socket. Test those behaviors on Windows before claiming support.
