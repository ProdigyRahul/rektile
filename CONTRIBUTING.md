# Contributing

Bug reports and pull requests are welcome. For a larger change, open an issue first so we can agree on the approach before you write it.

## Set up

You need an Apple Silicon Mac with macOS 15 or later, Xcode and the Swift 6 toolchain.

```sh
make setup
make verify
make preview
```

`make setup` installs the pinned [Blood](https://blood-lang.org/) compiler and checks its installer digest. `make preview` opens the app with sample windows and leaves your real windows alone, so use it for everyday work. Linux can build and test the engine and the CLI with `make setup engine cli`.

## Where things go

- **`src/`** holds the engine: geometry, workspaces, commands, configuration and shortcut rules, all in Blood and without Apple APIs.
- **`Mac/`** holds everything that touches AppKit, SwiftUI, Carbon or Accessibility.
- The C header between them is generated. Never edit it.

Read the [engineering notes](docs/Engineering.md) before you change the bridge or the native adapter.

## Before you open a pull request

1. Run `make format`, then `make verify`.
2. Add tests when you change a command, layout, config field, platform behavior or recovery path.
3. Describe changes that users will notice in `CHANGELOG.md` and the docs.
4. Keep private desktop data out of code, fixtures, logs and screenshots. That includes window titles.
5. For a performance claim, include measurements from the [benchmark protocol](Benchmarks/Comparison/README.md), and say what got slower as well.

## Commit messages

Write one short line in lowercase that starts with `feat`, `fix`, `perf`, `refactor`, `test`, `docs`, `build`, `ci` or `chore`:

```text
fix: keep the workspace indicator out of the notch
```

Leave out the body and any trailers. Pull requests are squashed into one commit, so give the pull request a title in the same style.

By contributing, you agree that your work is released under the [MIT license](LICENSE).

## Make targets

| Target | Result |
| --- | --- |
| `make app` | Optimized `dist/Rektile.app` and `dist/rektile` |
| `make debug` | Separate `dist/Rektile Debug.app` and `dist/rektile-debug` |
| `make preview` | Disposable sample-only session with live controls locked |
| `make run` | Install the release in `~/Applications` and open it |
| `make engine` | Blood check, lint and tests |
| `make test` | Blood and Swift tests including CLI round trips and native controls |
| `make test-release` | Run the native integration suite against the optimized Swift and Blood libraries |
| `make test-ax` | Opt-in live integration tests against a disposable AppKit process |
| `make test-navigation` | [Verify a local 74-binding AeroSpace profile](Benchmarks/README.md#workspace-navigation) and exercise send and follow on disposable windows |
| `make bench-navigation` | Compare the same fixture with 0.4.5 on an idle Mac |
| `make test-local` | Run the UI, isolated Accessibility and control-surface tests together in debug and release. Set `REKTILE_CHECK_PERSONAL=1` to also replay the local AeroSpace file in preview |
| `make stress` | 1,024 seeds per randomized test in release mode |
| `make bench` | Measure the Blood engine independently of macOS IPC |
| `make bench-ui` | Time Quick Actions, shortcut invocation and native bridge calls in release mode |
| `make bench-ax` | Time window placement on a dedicated AppKit fixture. See the [comparison procedure](Benchmarks/README.md) |
| `make snapshots` | Render sample views to `.build/previews` |
| `make previews` | Redraw the README images. Needs `brew install webp` |
| `make verify` | Lint, tests, stress, both bundles and signature checks |
| `make release` | Verify the installer, ZIP, DMG and SHA-256 checksums in `dist/releases` |

Always build and test Swift through these targets. They recompile Swift when the generated header or the engine changes. `make test-ax` and `make test-navigation` need an existing Accessibility permission for the test runner. They only touch their own disposable windows and never ask for access.

## Signing local builds

Builds are ad hoc signed by default, and macOS can ask for Accessibility access again after each rebuild. If you have an Apple Development certificate, set it once and use `make install`:

```sh
git config --local rektile.installIdentity "Apple Development"
```
