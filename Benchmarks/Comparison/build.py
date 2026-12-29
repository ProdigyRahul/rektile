#!/usr/bin/env python3
"""Build local, PID-scoped release hosts. Never modify a user's app bundle."""
import argparse
from pathlib import Path
import plistlib
import shutil
import subprocess as sp

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
WORK = ROOT / ".build/compare"
PINS = {"aero": ("nikitabobko/AeroSpace", "v0.23.0-Beta", "fa7f7c087344477ddf13810760977c7b93fccb6b"),
        "rectangle": ("rxhanson/Rectangle", "v2.0.7", "78d51e5aee7859a84c5bf58d1f3556162832eca9"),
        "spaceman": ("anomalyco/spaceman", "v0.3.11", "505f93bcf6797d69080195eef094ccfe0df5bff8"),
        "spaceman-blood": ("anomalyco/spaceman", "blood", "199d83e2df7e5a304e4da9517520d4d1958e1efd")}


def run(*args, cwd=WORK):
    sp.run(args, cwd=cwd, check=True)


def checkout(name):
    repo, _, sha = PINS[name]
    tree = WORK / name
    if not tree.exists():
        # By commit, because a branch moves on.
        run("git", "init", "--quiet", name)
        run("git", "fetch", "--quiet", "--depth=1", "https://github.com/" + repo + ".git", sha, cwd=tree)
        run("git", "checkout", "--quiet", "FETCH_HEAD", cwd=tree)
    if sp.check_output(["git", "rev-parse", "HEAD"], cwd=tree, text=True).strip() != sha:
        raise ValueError("Incorrect source revision")
    return tree


def adapt(tree, file, edits, tail=""):
    original = sp.check_output(["git", "show", "HEAD:" + file], cwd=tree, text=True)
    for old, new in edits:
        if original.count(old) != 1:
            raise ValueError(f"Review adapter for {file}")
        original = original.replace(old, new)
    (tree / file).write_text(original + "\n" + tail)


def wrap(name, binary, identifier, launch=None):
    folder = WORK / (name + ".app/Contents")
    (folder / "MacOS").mkdir(parents=True, exist_ok=True)
    (folder / "Resources").mkdir(exist_ok=True)
    shutil.copy2(binary, folder / "MacOS" / name)
    info = dict(CFBundleExecutable=name, CFBundleIdentifier=identifier, CFBundleName=name,
                CFBundlePackageType="APPL", LSUIElement=True, CFBundleVersion="1")
    if launch:
        info["LSEnvironment"] = launch
    (folder / "Info.plist").write_bytes(plistlib.dumps(info))
    return folder


def sign(app):
    run("codesign", "--force", "--sign", "-", app)
    run("codesign", "--verify", "--strict", app)


def aero():
    tree = checkout("aero")
    folder = tree / "Sources/AppBundle"
    (folder / "Comparison.swift").write_text(COMMON + (HERE / "Aero.swift").read_text())
    shutil.copyfile(HERE / "AeroMain.swift", tree / "Sources/AeroSpaceApp/AeroSpaceApp.swift")
    adapt(tree, "Sources/AppBundle/tree/MacApp.swift", [
        ("if pid == myPid { return nil }",
         "guard benchmarkPIDs.contains(pid) else { return nil }"),
        ("for nsApp in NSWorkspace.shared.runningApplications {",
         "for nsApp in benchmarkPIDs.compactMap({ NSRunningApplication(processIdentifier: $0) }) {"),
        ("if nsApp.activationPolicy == .regular, let app", "if nsApp.activationPolicy == .accessory, let app"),
        ("if app.nsApp.activationPolicy != .regular {", "if !benchmarkPIDs.contains(app.nsApp.processIdentifier) {"),
    ])
    run("swift", "build", "-c", "release", "--product", "AeroSpaceApp", "-j", "5", cwd=tree)
    folder = wrap("Aero", tree / ".build/release/AeroSpaceApp", "app.rektile.comparison.aero")
    shutil.copy2(tree / "docs/config-examples/default-config.toml", folder / "Resources")
    sign(folder.parent)


def rectangle():
    tree = checkout("rectangle")
    adapt(tree, "Rectangle/AppDelegate.swift", [("@main\nclass AppDelegate", "class AppDelegate")],
          COMMON + (HERE / "Rectangle.swift").read_text())
    run("xcodebuild", "-project", "Rectangle.xcodeproj", "-scheme", "Rectangle",
        "-configuration", "Release", "-derivedDataPath", WORK / "derived", "-jobs", "4",
        "CODE_SIGNING_ALLOWED=NO", "ARCHS=arm64", "build", cwd=tree)
    folder = WORK / "derived/Build/Products/Release/Rectangle.app/Contents"
    plist = folder / "Info.plist"
    data = plistlib.loads(plist.read_bytes())
    data["CFBundleIdentifier"] = "app.rektile.comparison.rectangle"
    for key in ("NSMainNibFile", "NSMainStoryboardFile", "CFBundleURLTypes"):
        data.pop(key, None)
    plist.write_bytes(plistlib.dumps(data))
    sign(folder.parent)


def spaceman():
    tree = checkout("spaceman")
    shutil.copyfile(HERE / "SpacemanPort.rs", tree / "src/app/comparison.rs")
    (tree / "src/bin").mkdir(exist_ok=True)
    shutil.copyfile(HERE / "Spaceman.rs", tree / "src/bin/comparison.rs")
    adapt(tree, "Cargo.toml", [('  "NSString",\n', '  "NSString",\n  "NSTimer",\n')])
    # Like the other hosts: no menu bar item, link handler or quit prompt.
    adapt(tree, "src/app.rs", [("mod commands;", "mod commands;\npub mod comparison;")] + [
        (f"= {name}::install(self.actions_sender.clone())", "= Ok::<(), String>(())")
        for name in ("termination", "url_handler", "status_item")])
    # Shortcuts are planned but never registered, and no key press is observed.
    adapt(tree, "src/app/app_loop/input.rs", [("if self.keys.is_some() {", "if true {")])
    adapt(tree, "src/hotkeys.rs", [
        ("        let mut registration = ptr::null_mut();",
         "        if id < u32::MAX {\n            return Ok(());\n        }\n"
         "        let mut registration = ptr::null_mut();")])
    # Every window and application list keeps only the fixture's processes.
    allowed = "crate::app::comparison::allowed(pid)"
    adapt(tree, "src/macos/ax.rs", [
        (".filter(|(_, _, layer)| matches!(layer, 0 | 3))",
         f".filter(|&(pid, _, layer)| {allowed} && matches!(layer, 0 | 3))"),
        ("        };\n        if !is_modal_rescue_layer(layer)",
         f"        }};\n        if !{allowed} || !is_modal_rescue_layer(layer)")])
    adapt(tree, "src/macos/events.rs", [("                (pid > 0\n", f"                ({allowed}\n")])
    run("cargo", "build", "--release", "--locked", "--bin", "comparison", cwd=tree)
    sign(wrap("Spaceman", tree / "target/release/comparison", "app.rektile.comparison.spaceman").parent)


def spaceman_blood():
    """The rewrite in Blood, which its project calls a beta and has not released yet."""
    tree = checkout("spaceman-blood")
    native = "pkg/spaceman/macos/mac/"
    adapt(tree, native + "internal.h", [], """
#define CGWindowListCopyWindowInfo bench_windows
CFArrayRef bench_windows(CGWindowListOption option, CGWindowID relative);
#ifdef __OBJC__
NSArray<NSRunningApplication *> *bench_apps(void);
#endif
""")
    adapt(tree, native + "events.m", [
        ("*apps = NSWorkspace.sharedWorkspace.runningApplications;", "*apps = bench_apps();")])
    adapt(tree, native + "input.m", [
        ("static OSStatus sm_hotkey_handler(",
         "OSStatus bench_register(UInt32, UInt32, EventHotKeyID, EventTargetRef, OptionBits, EventHotKeyRef *);\n"
         "static OSStatus sm_hotkey_handler("),
        ("= RegisterEventHotKey(", "= bench_register("),
        ("            (void)UnregisterEventHotKey(g_hotkey_refs[i]);\n", "")],
        (HERE / "SpacemanBlood.m").read_text())
    run("blood", "pkg", "fetch", cwd=tree)
    run("blood", "build", "spaceman_agent.main", "-o", "comparison", "--release", cwd=tree)
    sign(wrap("SpacemanBlood", tree / "comparison", "app.rektile.comparison.spaceman-blood").parent)


def rektile():
    run("make", "setup", "native", cwd=ROOT)
    tree = WORK / "local"
    tree.mkdir(exist_ok=True)
    for part in ("Mac", "Bridge", "scripts", ".build/native"):
        shutil.copytree(ROOT / part, tree / part, dirs_exist_ok=True)
    (tree / "Tests/RektileTests").mkdir(parents=True, exist_ok=True)
    shutil.copy2(ROOT / "Package.swift", tree)
    entry = tree / "Mac/Main.swift"
    entry.write_text(entry.read_text().replace("@main\n", "", 1))
    (tree / "Mac/Comparison.swift").write_text(COMMON + (HERE / "Rektile.swift").read_text())
    run("./scripts/swift-native.sh", "release", "build", "-c", "release", "-j", "5", cwd=tree)
    shipped = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())
    folder = wrap("Local", tree / ".build/release/Rektile", "app.rektile.comparison.local",
                  shipped.get("LSEnvironment"))
    for file in ("AeroSpace-default.toml", "Omarchy.toml"):
        shutil.copy2(ROOT / "Resources" / file, folder / "Resources")
    sign(folder.parent)


def fixture():
    run("xcrun", "clang", "-O2", "-Wall", "-Werror", "-c", HERE.parent / "Usage.c", "-o", "Usage.o")
    run("xcrun", "swiftc", "-swift-version", "6", "-parse-as-library", "-O", "-import-objc-header",
        HERE.parent / "Usage.h", HERE / "Driver.swift", "Usage.o", "-o", "Fixture")
    folder = wrap("Fixture", WORK / "Fixture", "app.rektile.benchmark.fixture")
    sign(folder.parent)


COMMON = (HERE / "Host.swift").read_text() + "\n"
if __name__ == "__main__":
    WORK.mkdir(parents=True, exist_ok=True)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("targets", nargs="*", default=["aero", "rectangle", "spaceman", "rektile", "fixture"])
    for target in parser.parse_args().targets:
        {"aero": aero, "rectangle": rectangle, "spaceman": spaceman, "spaceman-blood": spaceman_blood, "rektile": rektile, "fixture": fixture}[target]()
