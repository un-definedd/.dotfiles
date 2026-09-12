"""Shared brightness controller: one worker per display, private session-local IPC.

No hardware writes occur until an explicit set/change request is received.
DDC bus bindings are discovered by identity and validated before each use.
"""

import argparse
from collections import deque
import fcntl
import hashlib
import html
import json
import math
import os
from pathlib import Path
import re
import socket
import socketserver
import subprocess
import sys
import threading
import time

from brightness_ddc import DdcBinding, LENOVO_ID

TARGETS = ("laptop", "lenovo")
LABELS = {"laptop": "Laptop", "lenovo": "Lenovo R27q-30"}
MINIMUM = 5
MAXIMUM = 100


class BrightnessError(Exception):
    pass


def run(args, timeout=12):
    try:
        result = subprocess.run(
            args, capture_output=True, text=True, timeout=timeout,
            env={**os.environ, "LC_ALL": "C"}, check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise BrightnessError(f"{args[0]}: {exc}") from exc
    if result.returncode:
        detail = (result.stderr.strip() or result.stdout.strip())[-500:]
        raise BrightnessError(f"{args[0]}: {detail or 'command failed'}")
    return result.stdout.strip()


def monitors():
    try:
        result = json.loads(run(["hyprctl", "monitors", "-j"], timeout=3))
        if not isinstance(result, list):
            raise ValueError("expected monitor list")
        return result
    except (ValueError, TypeError) as exc:
        raise BrightnessError(f"Cannot read Hyprland outputs: {exc}") from exc


def target_for_monitor(monitor):
    if monitor.get("name") == "eDP-1":
        return "laptop"
    if monitor.get("model") == LENOVO_ID[1] and monitor.get("serial") == LENOVO_ID[2]:
        return "lenovo"
    return None


def output_for(target, outputs=None):
    outputs = monitors() if outputs is None else outputs
    matches = [m for m in outputs if target_for_monitor(m) == target
               and not m.get("disabled", False) and m.get("dpmsStatus", True)]
    if len(matches) != 1:
        raise BrightnessError(f"{LABELS[target]} is disconnected, disabled, or asleep")
    return matches[0]


def resolve_target(target):
    if target == "focused":
        focused = next((m for m in monitors() if m.get("focused")), {})
        target = target_for_monitor(focused)
    if target not in TARGETS:
        raise BrightnessError("Unsupported monitor; choose laptop or lenovo")
    return target


def number(value):
    if isinstance(value, bool):
        raise BrightnessError("Brightness must be a finite number")
    try:
        result = float(value)
    except (ValueError, TypeError) as exc:
        raise BrightnessError("Brightness must be a finite number") from exc
    if not math.isfinite(result):
        raise BrightnessError("Brightness must be a finite number")
    return result


def clamp(value):
    return max(MINIMUM, min(MAXIMUM, number(value)))


def parse_vcp(text):
    match = re.search(r"^VCP\s+10\s+C\s+(\d+)\s+(\d+)\s*$", text, re.MULTILINE)
    if not match:
        raise BrightnessError("Invalid or unsupported DDC brightness response")
    current, maximum = map(int, match.groups())
    if maximum <= 0 or not 0 <= current <= maximum:
        raise BrightnessError("Invalid DDC brightness range")
    return current * 100 / maximum, maximum


class Hardware:
    def __init__(self):
        self.ddc = DdcBinding(run, monitors, output_for)

    def invalidate(self):
        self.ddc.invalidate()

    def context(self, target):
        if target == "laptop":
            return output_for(target)["name"]
        return self.ddc.select()[1]

    def read(self, target):
        if target == "laptop":
            output_for(target)
            value = number(run(["brillo", "-s", "intel_backlight", "-p", "-G"]))
            if not 0 <= value <= 100:
                raise BrightnessError("Invalid laptop brightness response")
            maximum = int(Path("/sys/class/backlight/intel_backlight/max_brightness").read_text())
            if maximum <= 0:
                raise BrightnessError("Invalid laptop backlight maximum")
            return value, maximum
        bus, _ = self.ddc.select()
        return parse_vcp(run(["ddcutil", "--bus", bus, "getvcp", "10", "--terse"]))

    def write(self, target, percent, maximum, expected_context):
        percent = clamp(percent)
        if target == "laptop":
            context = self.context(target)
            args = ["brillo", "-s", "intel_backlight", "-p", "-S", f"{percent:.2f}"]
        else:
            bus, context = self.ddc.select()
            raw = max(1, min(maximum, math.floor(percent * maximum / 100 + 0.5)))
            # The worker performs one readback after the burst, not one implicit
            # verification plus another explicit read after every wheel event.
            args = ["ddcutil", "--bus", bus, "setvcp", "10", str(raw), "--noverify"]
        if context != expected_context:
            raise BrightnessError("Display connection changed; retry the brightness adjustment")
        run(args)


def awake_time():
    # Unlike monotonic(), CLOCK_BOOTTIME includes time spent suspended.
    return time.clock_gettime(time.CLOCK_BOOTTIME)


class MonitorWorker:
    """Immediate first write, coalesced subsequent writes, one final readback.

    'percent' is confirmed hardware state. 'requested' is a separate intention,
    so fast feedback never misrepresents an unverified write as a success.
    """

    def __init__(self, target, hardware=None, settle=None):
        self.target = target
        self.hardware = hardware or Hardware()
        self.settle = (0 if target == "laptop" else 0.12) if settle is None else settle
        self.ttl = 2 if target == "laptop" else 15
        self.condition = threading.Condition()
        self.actions = deque()
        self.refresh = False
        self.busy = False
        self.stopped = False
        self.percent = None
        self.maximum = None
        self.inflight = None
        self.error = None
        self.last_attempt = 0.0
        self.last_read = 0.0
        self.last_context = None
        self.thread = threading.Thread(target=self.work, daemon=True, name=target)
        self.thread.start()

    def snapshot(self):
        with self.condition:
            pending = bool(self.actions) or self.inflight is not None
            requested = self.inflight if self.inflight is not None else self.percent
            for action, amount in self.actions:
                if action == "set":
                    requested = amount
                elif requested is not None:
                    requested = clamp(requested + amount)
            return {
                "target": self.target, "label": LABELS[self.target],
                "percent": self.percent, "requested": requested if pending else None,
                "error": self.error,
                "available": self.percent is not None and self.error is None,
                "pending": pending,
                "busy": self.busy or self.refresh or bool(self.actions),
            }

    def request_refresh(self, force=False):
        with self.condition:
            if not self.busy and not self.actions and (
                force or awake_time() - self.last_attempt >= self.ttl
            ):
                self.refresh = True
                self.condition.notify()

    def submit(self, action, value):
        if action not in ("set", "change"):
            raise BrightnessError("Unknown brightness action")
        value = number(value)
        if action == "set":
            value = clamp(value)
        with self.condition:
            if action == "set":
                self.actions.clear()
            if len(self.actions) >= 256:
                raise BrightnessError("Too many queued brightness changes")
            self.actions.append((action, value))
            self.condition.notify()

    def stop(self):
        with self.condition:
            self.stopped = True
            self.condition.notify()

    def read_confirmed(self, context):
        current, maximum = self.hardware.read(self.target)
        if self.hardware.context(self.target) != context:
            raise BrightnessError("Display connection changed during brightness read")
        with self.condition:
            self.percent = current
            self.maximum = maximum
            self.last_read = awake_time()
            self.last_context = context
            self.error = None
        return current, maximum

    def process(self, force_read):
        context = self.hardware.context(self.target)
        # Laptop reads are cheap and keep the existing independent brillo keys
        # from fighting a cached value. Only DDC needs a fast cached baseline.
        if (force_read or self.target == "laptop" or self.percent is None or self.last_context != context
                or awake_time() - self.last_read >= self.ttl):
            current, maximum = self.read_confirmed(context)
        else:
            current, maximum = self.percent, self.maximum
        while True:
            with self.condition:
                if self.stopped or not self.actions:
                    return
                value = current
                for action, amount in self.actions:
                    value = clamp(amount if action == "set" else value + amount)
                self.actions.clear()
                self.inflight = value
            self.hardware.write(self.target, value, maximum, context)
            current = value
            with self.condition:
                # Wait only AFTER writing, to postpone readback until input
                # settles. New input wakes this immediately, including relative
                # deltas which build on the latest requested/applied value.
                self.condition.wait_for(lambda: self.actions or self.stopped, timeout=self.settle)
                if self.stopped:
                    return
                if self.actions:
                    continue
            actual, maximum = self.read_confirmed(context)
            # Allow one half hardware step plus percentage formatting precision.
            if abs(actual - value) > 50 / maximum + 0.01:
                raise BrightnessError(f"Brightness readback {actual:.0f}% differs from requested {value:.0f}%")
            with self.condition:
                self.inflight = None
            current = actual
            # If an event arrived during readback, process it against the newly
            # confirmed value rather than dropping it or replaying an old base.

    def work(self):
        while True:
            with self.condition:
                self.condition.wait_for(lambda: self.stopped or self.refresh or self.actions)
                if self.stopped:
                    return
                self.busy = True
                # An input request can reuse recent state even if a periodic
                # refresh was queued immediately before it.
                force_read = self.refresh and not self.actions
                self.refresh = False
            try:
                self.process(force_read)
            except Exception as exc:
                self.hardware.invalidate()
                with self.condition:
                    self.error = str(exc)
                    self.percent = self.maximum = None
                    self.last_context = None
                    self.last_read = 0
                    self.inflight = None
                    self.actions.clear()
                print(f"{self.target}: {exc}", file=sys.stderr, flush=True)
            finally:
                with self.condition:
                    self.busy = False
                    self.last_attempt = awake_time()


def runtime_dir():
    base = os.environ.get("XDG_RUNTIME_DIR")
    signature = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if not base or not signature:
        raise BrightnessError("Run inside your Hyprland session (XDG_RUNTIME_DIR required)")
    session = hashlib.sha256(signature.encode()).hexdigest()[:12]
    path = Path(base) / f"waybar-brightness-{session}"
    path.mkdir(mode=0o700, exist_ok=True)
    if path.is_symlink() or path.stat().st_uid != os.getuid():
        raise BrightnessError("Unsafe brightness runtime directory")
    path.chmod(0o700)
    return path


def exchange(payload):
    path = runtime_dir() / "control.sock"
    with socket.socket(socket.AF_UNIX) as connection:
        connection.settimeout(3)
        connection.connect(str(path))
        connection.sendall((json.dumps(payload, allow_nan=False) + "\n").encode())
        with connection.makefile("rb") as stream:
            response = json.loads(stream.readline(65536))
    if "error" in response:
        raise BrightnessError(response["error"])
    return response


def request(payload):
    try:
        return exchange(payload)
    except (FileNotFoundError, ConnectionRefusedError):
        # flock in serve() makes simultaneous first clients harmless.
        path = runtime_dir()
        with (path / "controller.log").open("a") as log:
            subprocess.Popen(
                [sys.executable, "-B", str(Path(__file__).resolve()), "serve"],
                stdin=subprocess.DEVNULL, stdout=log, stderr=log,
                start_new_session=True, close_fds=True,
            )
        for _ in range(40):
            time.sleep(0.05)
            try:
                return exchange(payload)
            except (FileNotFoundError, ConnectionRefusedError):
                continue
        raise BrightnessError(f"Controller did not start; see {path / 'controller.log'}")


class Controller(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True

    def __init__(self, path, hardware=None):
        self.workers = {target: MonitorWorker(target, hardware) for target in TARGETS}
        self.last_request = time.monotonic()
        super().__init__(str(path), Handler)
        self.timeout = 1

    def dispatch(self, payload):
        self.last_request = time.monotonic()
        action = payload.get("action")
        target = payload.get("target")
        if action == "snapshot":
            for worker in self.workers.values():
                worker.request_refresh(force=payload.get("refresh") is True)
            return {key: worker.snapshot() for key, worker in self.workers.items()}
        if target not in TARGETS:
            raise BrightnessError("Unknown monitor")
        worker = self.workers[target]
        if action == "status":
            worker.request_refresh(force=payload.get("refresh") is True)
        elif action in ("set", "change"):
            worker.submit(action, payload.get("value"))
        else:
            raise BrightnessError("Unknown request")
        return {"state": worker.snapshot()}

    def server_close(self):
        for worker in self.workers.values():
            worker.stop()
        super().server_close()


class Handler(socketserver.StreamRequestHandler):
    def handle(self):
        self.connection.settimeout(3)
        try:
            payload = json.loads(self.rfile.readline(65536))
            if not isinstance(payload, dict):
                raise BrightnessError("Expected a JSON object")
            response = self.server.dispatch(payload)
        except Exception as exc:
            response = {"error": str(exc)}
        try:
            self.wfile.write((json.dumps(response, allow_nan=False) + "\n").encode())
        except (BrokenPipeError, ConnectionResetError):
            pass


def serve():
    os.umask(0o077)
    directory = runtime_dir()
    with (directory / "controller.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        path = directory / "control.sock"
        path.unlink(missing_ok=True)
        try:
            with Controller(path) as server:
                # Automatically retire after all bars/popup clients disappear.
                while time.monotonic() - server.last_request < 60 or any(
                    w.snapshot()["busy"] for w in server.workers.values()
                ):
                    server.handle_request()
        finally:
            path.unlink(missing_ok=True)


def waybar(state):
    label = state["label"]
    pending = state["pending"]
    percent = state.get("requested") if pending else state["percent"]
    if state["error"]:
        return {"text": "N/A", "class": "unavailable",
                "tooltip": html.escape(f"{label}: {state['error']}")}
    if percent is None:
        return {"text": "…", "class": "pending", "tooltip": f"Reading {label}…"}
    return {
        "text": f"{percent:.0f}%" + (" …" if pending else ""),
        "percentage": round(percent),
        "class": "pending" if pending else state["target"],
        "tooltip": html.escape(
            f"{label}: {percent:.0f}% ({'requested; not yet confirmed' if pending else 'confirmed hardware brightness'})\n"
            "Scroll: adjust this monitor by 5%\nClick: sliders for both monitors"
            + ("\nApplying brightness…" if pending else "")
        ),
    }


def wait_for(target, timeout=45):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        state = request({"action": "status", "target": target})["state"]
        if not state["busy"]:
            if state["error"]:
                raise BrightnessError(state["error"])
            return state
        time.sleep(0.1)
    raise BrightnessError("Timed out waiting for brightness operation")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("status", "watch", "set", "change"):
        cmd = sub.add_parser(name)
        cmd.add_argument("target", choices=(*TARGETS, "focused"))
        if name in ("set", "change"):
            cmd.add_argument("value", type=float)
        cmd.add_argument("--wait", action="store_true", help="wait for hardware readback")
        cmd.add_argument("--waybar", action="store_true", help="emit Waybar JSON")
        cmd.add_argument("--refresh", action="store_true", help="request a fresh read")
    sub.add_parser("serve", help=argparse.SUPPRESS)
    args = parser.parse_args()
    try:
        if args.command == "serve":
            serve()
            return
        target = resolve_target(args.target)
        if args.command == "watch":
            previous = None
            while True:
                try:
                    state = request({"action": "status", "target": target})["state"]
                    output = waybar(state)
                except (BrightnessError, OSError, ValueError) as exc:
                    output = {"text": "N/A", "class": "unavailable",
                              "tooltip": html.escape(str(exc))}
                line = json.dumps(output)
                if line != previous:
                    print(line, flush=True)
                    previous = line
                time.sleep(0.1)
        else:
            payload = {"action": args.command, "target": target, "refresh": args.refresh}
            if args.command in ("set", "change"):
                payload["value"] = number(args.value)
            state = request(payload)["state"]
            if args.wait:
                state = wait_for(target)
            print(json.dumps(waybar(state) if args.waybar else state))
    except (BrightnessError, OSError, ValueError) as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(1)
    except (KeyboardInterrupt, BrokenPipeError):
        pass


if __name__ == "__main__":
    main()
