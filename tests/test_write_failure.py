#!/usr/bin/env python3
"""Exercise real buffered/direct write failures without filling the user's disk."""

import argparse
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot", help="Godot 4.6 executable")
    args = parser.parse_args()
    if not sys.platform.startswith("linux"):
        print("SKIP: real file-size-limit write checks are Linux-only")
        return 0
    import resource

    def limit_writes():
        # Short payloads buffer successfully but fail at flush; large writes fail
        # in store_var. Ignoring SIGXFSZ lets the game observe the I/O error.
        signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
        resource.setrlimit(resource.RLIMIT_FSIZE, (64, 64))

    project = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="amberwild-write-check-") as folder:
        root = Path(folder)
        environment = os.environ.copy()
        for key, child in (("HOME", "home"), ("XDG_DATA_HOME", "data"),
                           ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")):
            directory = root / child
            directory.mkdir()
            environment[key] = str(directory)
        for size in ("small", "large"):
            save = root / f"{size}.save"
            save.write_bytes(b"previous save must survive")
            command = [args.godot, "--headless", "--path", str(project),
                       "--script", "tests/test_write_failure.gd", "--", str(save), size]
            result = subprocess.run(command, env=environment, preexec_fn=limit_writes,
                                    text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    timeout=60, check=False)
            print(result.stdout, end="")
            if result.returncode != 0 or f"PASS: {size} write failure" not in result.stdout:
                return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
