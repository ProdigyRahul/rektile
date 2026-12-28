"""Regression check for quit-server with an isolated, preview-only debug session."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

app = Path(__file__).resolve().parent.parent / "dist/Rektile Debug.app/Contents"
with tempfile.TemporaryDirectory(dir="/tmp", prefix="rektile-") as folder:
    endpoint = Path(folder) / "Library/Application Support/Rektile Debug/control.sock"
    env = dict(os.environ, CFFIXED_USER_HOME=folder, HOME=folder, REKTILE_SOCKET=str(endpoint))
    host = subprocess.Popen([app / "MacOS/Rektile", "-autoResume", "NO"], env=env)
    try:
        for _ in range(120):
            if endpoint.exists() or host.poll() is not None:
                break
            time.sleep(0.05)
        if not endpoint.exists():
            raise RuntimeError("Isolated control socket unavailable")
        cli = app / "Helpers/rektile"
        state = json.loads(subprocess.check_output([cli, "status"], env=env, timeout=5))
        if state["mode"] != "preview" or not state["debug"]:
            raise RuntimeError("Expected a debug preview")
        subprocess.run([cli, "quit-server"], env=env, check=True, capture_output=True, timeout=5)
        if host.wait(timeout=5) != 0 or endpoint.exists():
            raise RuntimeError("The app did not shut down cleanly")
        print("Debug preview quit and released its socket.")
    finally:
        if host.poll() is None:
            host.terminate()
            host.wait(timeout=5)
