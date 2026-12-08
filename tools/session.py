#!/usr/bin/env python3
import argparse
import json
import os
from pathlib import Path
import signal
import socketserver
import subprocess
import tempfile
import threading
import time

APPS = {"home": "主屏", "notes": "便签", "dictionary": "词条"}


class Session:
    def __init__(self, bundles, work):
        self.bundles = bundles
        self.work = work
        self.apps = {}
        self.recent = []
        self.lock = threading.Lock()

    def sway(self, *command):
        result = subprocess.run(
            ["swaymsg", "-r", *command], check=True, text=True,
            capture_output=True, timeout=4,
        )
        return json.loads(result.stdout)

    def activate(self, app):
        process = self.apps.get(app)
        if process is None or process.poll() is not None:
            minimum = int(os.environ.get("PEN_MIN_AVAILABLE_KIB", "0"))
            if minimum:
                available = next(
                    int(line.split()[1]) for line in Path("/proc/meminfo").read_text().splitlines()
                    if line.startswith("MemAvailable:")
                )
                if available < minimum:
                    raise RuntimeError(f"insufficient memory to open {app}: {available} KiB available")
            bundle = self.bundles / app
            libraries = [str(bundle / "lib")]
            if os.environ.get("LD_LIBRARY_PATH"):
                libraries.append(os.environ["LD_LIBRARY_PATH"])
            env = os.environ | {
                "PEN_SHELL_SOCKET": str(self.work / "shell.sock"),
                "LD_LIBRARY_PATH": ":".join(libraries),
            }
            with (self.work / f"{app}.log").open("ab") as log:
                process = subprocess.Popen(
                    [str(bundle / "bin/pen-wayland"), f"--bundle={bundle}",
                     f"--app-id=pen.{app}", "--fullscreen", "--width=960",
                     "--height=266", f"--title={APPS[app]}"],
                    env=env, stdout=log, stderr=subprocess.STDOUT,
                )
            self.apps[app] = process
        deadline = time.monotonic() + 4
        while time.monotonic() < deadline:
            if process.poll() is not None:
                raise RuntimeError(f"{app} exited. See {self.work / (app + '.log')}")
            try:
                match = f'[app_id="^pen[.]{app}$"]'
                outcome = self.sway(f"{match} focus; {match} fullscreen enable")
                if len(outcome) == 2 and all(item.get("success") for item in outcome):
                    if app != "home":
                        if app in self.recent:
                            self.recent.remove(app)
                        self.recent.insert(0, app)
                    return
            except subprocess.CalledProcessError:
                pass
            time.sleep(0.05)
        raise RuntimeError(f"Wayland window for {app} did not appear")

    def handle(self, action):
        with self.lock:
            if action in APPS:
                self.activate(action)
            elif action != "recent":
                raise ValueError("Unknown action")
            return [
                key for key in self.recent
                if key in self.apps and self.apps[key].poll() is None
            ]

    def stop(self):
        for process in self.apps.values():
            if process.poll() is None:
                process.terminate()
        for process in self.apps.values():
            try:
                process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()


class Request(socketserver.StreamRequestHandler):
    def handle(self):
        self.connection.settimeout(5)
        try:
            action = self.rfile.readline(65).decode().strip()
            response = {"apps": self.server.session.handle(action)}
        except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
            response = {"error": str(exc)}
        self.wfile.write((json.dumps(response) + "\n").encode())


class Server(socketserver.ThreadingUnixStreamServer):
    daemon_threads = True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("bundles", type=Path)
    parser.add_argument("--manual", action="store_true")
    options = parser.parse_args()
    if not os.environ.get("SWAYSOCK") or not os.environ.get("WAYLAND_DISPLAY"):
        parser.error("Run this program inside an isolated Sway session")
    with tempfile.TemporaryDirectory(prefix="pen-shell-") as work:
        path = Path(work)
        print(f"PEN_SHELL_SOCKET={path / 'shell.sock'}", flush=True)
        session = Session(options.bundles.resolve(), path)

        def interrupt(*_):
            raise KeyboardInterrupt

        signal.signal(signal.SIGTERM, interrupt)
        try:
            with Server(str(path / "shell.sock"), Request) as server:
                server.session = session
                if not options.manual:
                    session.handle("home")
                server.serve_forever()
        except KeyboardInterrupt:
            pass
        except (RuntimeError, subprocess.SubprocessError):
            for key in APPS:
                log = path / f"{key}.log"
                if log.is_file():
                    print(log.read_text(errors="replace"))
            raise
        finally:
            session.stop()


if __name__ == "__main__":
    main()
