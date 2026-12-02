#!/usr/bin/env python3
import json
import os
from pathlib import Path
import re
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def wait_for(check, description, timeout=15):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        value = check()
        if value:
            return value
        time.sleep(0.1)
    raise AssertionError(description)


def walk(node):
    yield node
    for child in node["nodes"] + node["floating_nodes"]:
        yield from walk(child)


def main():
    bundles = Path(sys.argv[1]).resolve()
    with tempfile.TemporaryDirectory(prefix="pen-sway-") as name:
        runtime = Path(name)
        env = os.environ | {
            "XDG_RUNTIME_DIR": name, "WLR_BACKENDS": "headless",
            "WLR_RENDERER": "pixman", "WLR_LIBINPUT_NO_DEVICES": "1",
            "LIBGL_ALWAYS_SOFTWARE": "1", "PEN_SELF_TEST": "1",
        }
        with (runtime / "sway.log").open("w+") as sway_log, (runtime / "session.log").open("w+") as session_log:
            sway = subprocess.Popen(["sway", "-c", str(ROOT / "tools/sway.conf")],
                                    stdout=sway_log, stderr=subprocess.STDOUT, env=env)
            session = None
            server_dir = None
            try:
                env["SWAYSOCK"] = str(wait_for(
                    lambda: next(iter(runtime.glob("sway-ipc.*.sock")), None), "Sway IPC missing"))
                env["WAYLAND_DISPLAY"] = wait_for(
                    lambda: next((p.name for p in runtime.glob("wayland-*") if p.is_socket()), None),
                    "Wayland socket missing")
                session = subprocess.Popen(
                    [sys.executable, str(ROOT / "tools/session.py"), str(bundles), "--manual"],
                    stdout=session_log, stderr=subprocess.STDOUT, env=env)

                def shell_socket():
                    text = (runtime / "session.log").read_text()
                    match = re.search(r"PEN_SHELL_SOCKET=(.+)", text)
                    path = Path(match.group(1)) if match else None
                    return path if path is not None and path.is_socket() else None

                path = wait_for(shell_socket, "Shell control socket missing")
                server_dir = path.parent

                def action(key):
                    with socket.socket(socket.AF_UNIX) as connection:
                        connection.settimeout(9)
                        connection.connect(str(path))
                        connection.sendall((key + "\n").encode())
                        with connection.makefile() as stream:
                            reply = json.loads(stream.readline())
                    if "error" in reply:
                        raise AssertionError(reply["error"])
                    return reply["apps"]

                def focused(key):
                    tree = json.loads(subprocess.check_output(
                        ["swaymsg", "-r", "-t", "get_tree"], text=True, env=env))
                    for node in walk(tree):
                        if (node.get("app_id") == f"pen.{key}" and node["focused"] and
                                node.get("fullscreen_mode") == 1 and
                                node["rect"]["width"] == 960 and node["rect"]["height"] == 266):
                            return node["pid"]
                    return 0

                action("home")
                wait_for(lambda: focused("home"), "Home did not get Wayland focus")
                action("notes")
                notes_pid = wait_for(lambda: focused("notes"), "Notes did not get Wayland focus")
                action("dictionary")
                dictionary_pid = wait_for(lambda: focused("dictionary"), "Dictionary did not get Wayland focus")
                assert notes_pid != dictionary_pid
                assert action("recent") == ["dictionary", "notes"]
                action("notes")
                assert wait_for(lambda: focused("notes"), "Notes was not focused again") == notes_pid
                action("home")
                wait_for(lambda: focused("home"), "Home did not get focus again")
                action("dictionary")
                assert wait_for(lambda: focused("dictionary"), "Dictionary was not focused again") == dictionary_pid
                for app in ("notes", "dictionary"):
                    wait_for(lambda: f"PEN_INPUT_SELF_TEST_OK {app}" in
                             (server_dir / f"{app}.log").read_text(errors="replace"),
                             f"Flutter composing and committing did not pass in {app}")
                print(f"Wayland focus and process reuse passed for notes={notes_pid}, dictionary={dictionary_pid}")
                print("Both Flutter AOT processes passed Chinese preedit and candidate commit checks")
            except Exception:
                for log in [runtime / "sway.log", runtime / "session.log",
                            *(server_dir.glob("*.log") if server_dir else [])]:
                    print(f"== {log.name} ==", file=sys.stderr)
                    print(log.read_text(errors="replace")[-5000:], file=sys.stderr)
                raise
            finally:
                for process in (session, sway):
                    if process is not None and process.poll() is None:
                        process.terminate()
                        try:
                            process.wait(timeout=5)
                        except subprocess.TimeoutExpired:
                            process.kill()
                            process.wait()


if __name__ == "__main__":
    main()
