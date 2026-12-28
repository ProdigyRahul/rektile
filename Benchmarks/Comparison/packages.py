#!/usr/bin/env python3
"""Read package metadata separately from runtime measurements. Never launch the packages."""
import argparse
import hashlib
import json
from pathlib import Path
import plistlib
import subprocess as sp
import tempfile

RECTANGLE = "https://github.com/rxhanson/Rectangle/releases/download/v2.0.7/Rectangle2.0.7.zip"
SHA256 = "f8d41552c7e6eb6baacee332abdd09140ec594aaeeae9b1437fc25654aa8f17b"


def info(app, version):
    sp.run(["codesign", "--verify", "--strict", app], check=True)
    metadata = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    if metadata["CFBundleShortVersionString"] != version:
        raise ValueError(f"Expected {version} for {app.name}")
    files = [x for x in app.rglob("*") if not x.is_symlink() and x.is_file()]
    executable = app / "Contents/MacOS" / metadata["CFBundleExecutable"]
    archs = sp.check_output(["lipo", "-archs", executable], text=True).strip().split()
    return dict(version=version, main_architectures=archs, main_bytes=executable.stat().st_size,
                files=len(files), bundle_bytes=sum(f.stat().st_size for f in files))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--aerospace", type=Path, default=Path("/Applications/AeroSpace.app"))
    parser.add_argument("--aerospace-version", default="0.23.0-Beta")
    parser.add_argument("--rektile", type=Path, default=Path.home() / "Applications/Rektile.app")
    parser.add_argument("--rektile-version", default="0.4.12")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        archive = folder / "rectangle.zip"
        sp.run(["curl", "-qfsSL", "--proto", "=https", "--retry", "2",
                "--max-time", "90", "-o", archive, RECTANGLE], check=True)
        if hashlib.sha256(archive.read_bytes()).hexdigest() != SHA256:
            raise ValueError("Unexpected release checksum")
        sp.run(["ditto", "-x", "-k", archive, folder], check=True)
        data = {"Rectangle": info(folder / "Rectangle.app", "2.0.7"),
                "AeroSpace": info(args.aerospace, args.aerospace_version),
                "Rektile": info(args.rektile, args.rektile_version)}
    args.output.write_text(json.dumps(data, indent=2) + "\n")


if __name__ == "__main__":
    main()
