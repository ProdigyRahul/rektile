# AeroSpace compatibility

Select **Shortcuts → Keymap → My AeroSpace config** to read an existing TOML file. **AeroSpace defaults** loads the [stock v0.23.0-Beta keymap](https://github.com/nikitabobko/AeroSpace/blob/v0.23.0-Beta/docs/config-examples/default-config.toml). Both profiles use the Blood tree engine. The controls work on sample windows in preview. In live mode, macOS can reserve keys and the app flags registration failures.

Rektile looks for `~/.aerospace.toml` and `$XDG_CONFIG_HOME/aerospace/aerospace.toml` (normally `~/.config/aerospace/aerospace.toml`). Exactly one source must exist. The importer leaves it intact. The profile choice lives separately in `~/.config/rektile/profile.json`. Use `rektile check-aerospace PATH` for an offline count and import warnings. Review `rektile list-bindings --mode main` for the active assignments. A custom file owns the complete keymap, including missing or intentionally unbound keys. For the three-mode profile with Command and digits, see the [workspace navigation reference](Navigation.md).

## Common workflows

| Goal | Command |
| --- | --- |
| Switch to a named workspace | `rektile workspace Work` |
| Move one window and stay | `rektile move-node-to-workspace 0` |
| Move and switch with the window | `rektile move-node-to-workspace --focus-follows-window 0` |
| Move the active app’s eligible windows together | `rektile move-app-to-workspace --focus-follows-window Work` |
| Find the previous workspace or window | `rektile workspace-back-and-forth` or `rektile focus-back-and-forth` |
| Cycle nonempty workspaces on the current display | `rektile list-workspaces --monitor focused --empty no \| rektile workspace --stdin --wrap-around next` |
| Move a whole workspace to the other display | `rektile move-workspace-to-monitor --wrap-around next` |
| Select a window by stable session ID | `rektile focus --window-id 12` |

## Compatibility boundaries

The [AeroSpace guide](https://nikitabobko.github.io/AeroSpace/guide) describes the reference behavior. Rektile has its own engine, settings, IPC protocol, session IDs and recovery strategy. The following table lists all 46 verbs from the [command reference](https://nikitabobko.github.io/AeroSpace/commands) and what Rektile implements. Passing a shortcut replay checks execution on controlled layouts. It cannot establish identical macOS behavior across every application, display topology or flag combination.

| Commands | Rektile behavior and differences |
| --- | --- |
| `workspace`, `workspace-back-and-forth`, `summon-workspace` | Named virtual workspaces, conditional return, monitor-aware ordering, piped lists, display pinning and movement. Up to 128 names. Dynamic names survive until the session ends. |
| `move-node-to-workspace`, `move-node-to-monitor`, `move-workspace-to-monitor`, `focus-monitor` | Move one window or a whole workspace, keep focus or follow the window, select numbered, primary, secondary and built-in screens. The simple CLI name matcher uses case-insensitive substrings. TOML assignments also support regular expressions and ordered alternatives. |
| `focus`, `focus-back-and-forth`, `move`, `swap`, `join-with` | Tree traversal, directional boundaries, DFS order, wrap, explicit selection, moving into or out of a split and joining peers. Floating focus uses geometric distance. |
| `layout`, `resize`, `fullscreen`, `balance-sizes`, `flatten-workspace-tree`, `split` | Nested horizontal or vertical tiles and accordion, logical-point sizing, next-window rules, zoom with optional outer margins, balancing and normalization. Explicit split requires flattening disabled. Infeasible sizes can trigger a fallback layout. |
| `close`, `close-all-windows-but-current`, `macos-native-fullscreen`, `macos-native-minimize` | Native Accessibility actions on managed windows. Requests complete asynchronously. Preview uses disposable sample state. Native fullscreen windows already open at startup and unsuitable dialogs stay outside the managed set. |
| `list-apps`, `list-monitors`, `list-workspaces`, `list-windows`, `list-modes` | Filters, counts, text and JSON projections. App discovery covers the managed inventory. Window titles are always empty. Session IDs do not stand in for native CGWindowID values. |
| `config`, `debug-windows`, `list-exec-env-vars` | Inspect binding modes, resolved shortcuts, paths and redacted window metadata. Only workspace-related environment values are returned. |
| `mode`, `trigger-binding`, `reload-config` | Mode-specific shortcuts, key chains and reload including validation-only checks. A mode needs a usable path back to Main. |
| `run-callback`, `subscribe` | Reapply rules, receive local JSON events and run supported internal callbacks. External update scripts and arbitrary startup commands are skipped. See import warnings. |
| `eval`, `echo`, `true`, `false`, `test`, `test-not` | Internal command sequences, logical operators, pipelines, conditions and field interpolation. Shell evaluation and native shell quoting are outside this expression grammar. |
| `exec-and-forget` | Available only as an explicit local CLI invocation. The window manager never runs shell programs from imported files or socket requests. |
| `enable`, `quit-server`, `move-mouse`, `volume` | Session controls, pointer centering and explicit system-volume changes. Hardware that lacks a configurable output is unsupported. |

The importer supports ordered app conditions with `test`, `test-not`, `true`, `false`, `&&`, `||`, regular expressions and `check-further-callbacks`. It recognizes common legacy app conditions, workspace destinations and tile or float rules. A rule requiring a window title is skipped in full. Matching local app rules take precedence. Login, permission and system preferences remain under user control.

## Default key assignments

The tables below come from the bundled [stock TOML](../../Resources/AeroSpace-default.toml). The [upstream license](../../Resources/Licenses/AeroSpace.txt) covers these definitions. Keys use physical Mac positions. Each row lists a complete sequence in order.

### Main mode · 77 bindings

| Keys | Actions |
| --- | --- |
| ⌥/ | `layout tiles horizontal vertical` |
| ⌥, | `layout accordion horizontal vertical` |
| ⌥H | `focus left` |
| ⌥J | `focus down` |
| ⌥K | `focus up` |
| ⌥L | `focus right` |
| ⌥⇧H | `move left` |
| ⌥⇧J | `move down` |
| ⌥⇧K | `move up` |
| ⌥⇧L | `move right` |
| ⌥− | `resize smart -50` |
| ⌥= | `resize smart +50` |
| ⌥1 | `workspace 1` |
| ⌥2 | `workspace 2` |
| ⌥3 | `workspace 3` |
| ⌥4 | `workspace 4` |
| ⌥5 | `workspace 5` |
| ⌥6 | `workspace 6` |
| ⌥7 | `workspace 7` |
| ⌥8 | `workspace 8` |
| ⌥9 | `workspace 9` |
| ⌥A | `workspace A` |
| ⌥B | `workspace B` |
| ⌥C | `workspace C` |
| ⌥D | `workspace D` |
| ⌥E | `workspace E` |
| ⌥F | `workspace F` |
| ⌥G | `workspace G` |
| ⌥I | `workspace I` |
| ⌥M | `workspace M` |
| ⌥N | `workspace N` |
| ⌥O | `workspace O` |
| ⌥P | `workspace P` |
| ⌥Q | `workspace Q` |
| ⌥R | `workspace R` |
| ⌥S | `workspace S` |
| ⌥T | `workspace T` |
| ⌥U | `workspace U` |
| ⌥V | `workspace V` |
| ⌥W | `workspace W` |
| ⌥X | `workspace X` |
| ⌥Y | `workspace Y` |
| ⌥Z | `workspace Z` |
| ⌥⇧1 | `move-node-to-workspace 1` |
| ⌥⇧2 | `move-node-to-workspace 2` |
| ⌥⇧3 | `move-node-to-workspace 3` |
| ⌥⇧4 | `move-node-to-workspace 4` |
| ⌥⇧5 | `move-node-to-workspace 5` |
| ⌥⇧6 | `move-node-to-workspace 6` |
| ⌥⇧7 | `move-node-to-workspace 7` |
| ⌥⇧8 | `move-node-to-workspace 8` |
| ⌥⇧9 | `move-node-to-workspace 9` |
| ⌥⇧A | `move-node-to-workspace A` |
| ⌥⇧B | `move-node-to-workspace B` |
| ⌥⇧C | `move-node-to-workspace C` |
| ⌥⇧D | `move-node-to-workspace D` |
| ⌥⇧E | `move-node-to-workspace E` |
| ⌥⇧F | `move-node-to-workspace F` |
| ⌥⇧G | `move-node-to-workspace G` |
| ⌥⇧I | `move-node-to-workspace I` |
| ⌥⇧M | `move-node-to-workspace M` |
| ⌥⇧N | `move-node-to-workspace N` |
| ⌥⇧O | `move-node-to-workspace O` |
| ⌥⇧P | `move-node-to-workspace P` |
| ⌥⇧Q | `move-node-to-workspace Q` |
| ⌥⇧R | `move-node-to-workspace R` |
| ⌥⇧S | `move-node-to-workspace S` |
| ⌥⇧T | `move-node-to-workspace T` |
| ⌥⇧U | `move-node-to-workspace U` |
| ⌥⇧V | `move-node-to-workspace V` |
| ⌥⇧W | `move-node-to-workspace W` |
| ⌥⇧X | `move-node-to-workspace X` |
| ⌥⇧Y | `move-node-to-workspace Y` |
| ⌥⇧Z | `move-node-to-workspace Z` |
| ⌥Tab | `workspace-back-and-forth` |
| ⌥⇧Tab | `move-workspace-to-monitor --wrap-around next` |
| ⌥⇧; | `mode service` |

### Service mode · 8 bindings

| Keys | Actions |
| --- | --- |
| Esc | `reload-config` → `mode main` |
| R | `flatten-workspace-tree` → `mode main` |
| F | `layout floating tiling` → `mode main` |
| ⌫ | `close-all-windows-but-current` → `mode main` |
| ⌥⇧H | `join-with left` → `mode main` |
| ⌥⇧J | `join-with down` → `mode main` |
| ⌥⇧K | `join-with up` → `mode main` |
| ⌥⇧L | `join-with right` → `mode main` |
