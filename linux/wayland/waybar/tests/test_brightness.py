"""Hardware-free tests: python -B -m unittest discover -s linux/wayland/waybar/tests -v"""
from concurrent.futures import Future
import importlib.machinery
import importlib.util
import json
import re
from pathlib import Path
import sys
import tempfile
import threading
import time
import unittest
from unittest.mock import Mock, patch

sys.dont_write_bytecode = True
SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"
sys.path.insert(0, str(SCRIPTS))
import brightness_backend as backend
import brightness_ddc as ddc


def eventually(predicate, timeout=3):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate():
            return
        time.sleep(0.005)
    raise AssertionError("Worker did not reach expected state")


class FakeHardware:
    def __init__(self):
        self.value = 30
        self.writes = []
        self.read_gate = threading.Event()
        self.read_gate.set()
        self.write_gate = threading.Event()
        self.write_gate.set()
        self.writing = threading.Event()
        self.error = None
        self.reads = 0
        self.invalidations = 0
        self.connection = "original connection"
        self.ignore_writes = False

    def context(self, target):
        if self.error:
            raise backend.BrightnessError(self.error)
        return self.connection

    def invalidate(self):
        self.invalidations += 1

    def read(self, target):
        self.reads += 1
        if not self.read_gate.wait(2):
            raise RuntimeError("test read timeout")
        if self.error:
            raise backend.BrightnessError(self.error)
        return self.value, 100

    def write(self, target, percent, maximum, expected_context):
        if self.context(target) != expected_context:
            raise backend.BrightnessError("connection changed")
        self.writes.append(percent)
        self.writing.set()
        if not self.write_gate.wait(2):
            raise RuntimeError("test write timeout")
        if not self.ignore_writes:
            self.value = percent


class ParsingTests(unittest.TestCase):
    def test_vcp(self):
        self.assertEqual(backend.parse_vcp("VCP 10 C 26 100"), (26, 100))
        self.assertEqual(backend.parse_vcp("warning\nVCP 10 C 100 200\n"), (50, 200))

    def test_invalid_vcp(self):
        for text in ("", "VCP 10 ERR", "VCP 10 C 0 0", "VCP 10 C 101 100"):
            with self.subTest(text=text), self.assertRaises(backend.BrightnessError):
                backend.parse_vcp(text)

    def test_clamp_and_invalid_numbers(self):
        self.assertEqual(backend.clamp(-10), 5)
        self.assertEqual(backend.clamp(120), 100)
        for value in (float("nan"), float("inf"), "oops", True, None):
            with self.subTest(value=value), self.assertRaises(backend.BrightnessError):
                backend.clamp(value)

    def test_connector_rename_does_not_change_identity(self):
        output = {"name": "DP-99", "model": "R27q-30", "serial": "U533MLPB"}
        self.assertEqual(backend.output_for("lenovo", [output])["name"], "DP-99")
        for modification in ({"serial": "other"}, {"disabled": True}, {"dpmsStatus": False}):
            with self.subTest(modification=modification), self.assertRaises(backend.BrightnessError):
                backend.output_for("lenovo", [{**output, **modification}])

    @patch.object(backend, "run")
    def test_hardware_uses_validated_bus_and_one_explicit_readback(self, run):
        hardware = backend.Hardware()
        with patch.object(hardware.ddc, "select", return_value=("12", "validated")):
            hardware.write("lenovo", 50, 200, "validated")
            self.assertEqual(run.call_args.args[0],
                             ["ddcutil", "--bus", "12", "setvcp", "10", "100", "--noverify"])
            run.reset_mock()
            with self.assertRaises(backend.BrightnessError):
                hardware.write("lenovo", 50, 200, "old binding")
            run.assert_not_called()

    def test_waybar_unavailable_is_not_success(self):
        output = backend.waybar({"label": "Lenovo", "percent": None, "pending": False,
                                 "error": "bad <reply>"})
        self.assertEqual(output["text"], "N/A")
        self.assertNotIn("percentage", output)
        self.assertIn("&lt;reply&gt;", output["tooltip"])
        json.dumps(output, allow_nan=False)


class WorkerTests(unittest.TestCase):
    def setUp(self):
        self.hardware = FakeHardware()
        self.worker = backend.MonitorWorker("lenovo", self.hardware, settle=0.02)

    def tearDown(self):
        self.hardware.read_gate.set()
        self.hardware.write_gate.set()
        self.worker.stop()
        self.worker.thread.join(3)

    def idle(self):
        eventually(lambda: not self.worker.snapshot()["busy"])

    def test_read_only_refresh_never_writes(self):
        self.worker.request_refresh(force=True)
        self.idle()
        self.assertEqual(self.worker.snapshot()["percent"], 30)
        self.assertEqual(self.hardware.writes, [])

    def test_latest_slider_value_wins(self):
        self.hardware.read_gate.clear()
        for value in range(10, 81):
            self.worker.submit("set", value)
        self.hardware.read_gate.set()
        self.idle()
        self.assertEqual(self.hardware.writes, [80])
        self.assertEqual(self.worker.snapshot()["percent"], 80)

    def test_relative_changes_use_fresh_hardware_and_clamp_each_action(self):
        self.worker.request_refresh(force=True)
        self.idle()
        self.hardware.value = 99  # Simulate a physical OSD change outside the controller.
        self.worker.last_read = 0  # An expired value must be read again.
        self.worker.submit("change", 5)
        self.worker.submit("change", -5)
        self.idle()
        self.assertEqual(self.hardware.writes[-1], 95)

    def test_in_flight_write_not_killed_and_readback_not_optimistic(self):
        self.worker.request_refresh(force=True)
        self.idle()
        self.hardware.write_gate.clear()
        self.worker.submit("set", 40)
        self.assertTrue(self.hardware.writing.wait(2))
        self.assertEqual(self.worker.snapshot()["percent"], 30)
        self.assertTrue(self.worker.snapshot()["pending"])
        self.assertEqual(self.worker.snapshot()["requested"], 40)
        self.assertEqual(backend.waybar(self.worker.snapshot())["text"], "40% …")
        self.worker.submit("set", 80)
        self.worker.submit("set", 70)
        self.hardware.write_gate.set()
        self.idle()
        self.assertEqual(self.hardware.writes, [40, 70])
        self.assertEqual(self.worker.snapshot()["percent"], 70)

    def test_failed_request_is_not_replayed_after_reconnect(self):
        self.hardware.error = "disconnected"
        self.worker.submit("set", 80)
        self.idle()
        self.assertFalse(self.worker.snapshot()["available"])
        self.assertEqual(self.hardware.writes, [])
        self.hardware.error = None
        self.worker.request_refresh(force=True)
        self.idle()
        self.assertEqual(self.worker.snapshot()["percent"], 30)
        self.assertEqual(self.hardware.writes, [])

    def test_monitors_have_independent_workers(self):
        other_hardware = FakeHardware()
        other = backend.MonitorWorker("laptop", other_hardware, settle=0)
        try:
            self.hardware.write_gate.clear()
            self.worker.submit("set", 40)
            self.assertTrue(self.hardware.writing.wait(2))
            other.submit("set", 60)
            eventually(lambda: not other.snapshot()["busy"])
            self.assertEqual(other.snapshot()["percent"], 60)
            self.assertTrue(self.worker.snapshot()["pending"])
        finally:
            other.stop()
            other.thread.join(3)

    def test_first_warm_write_has_no_debounce_or_preread(self):
        self.worker.request_refresh(force=True)
        self.idle()
        self.worker.settle = 1  # A long settle must never delay the first write.
        self.hardware.write_gate.clear()
        self.worker.submit("change", 5)
        self.assertTrue(self.hardware.writing.wait(0.15))
        self.assertEqual(self.hardware.reads, 1)
        self.assertEqual(self.worker.snapshot()["requested"], 35)

    def test_burst_coalesces_relative_input_and_verifies_once(self):
        self.worker.request_refresh(force=True)
        self.idle()
        self.hardware.write_gate.clear()
        self.worker.submit("change", 5)
        self.assertTrue(self.hardware.writing.wait(1))
        for _ in range(5):
            self.worker.submit("change", 5)
        self.assertEqual(self.worker.snapshot()["requested"], 60)
        self.hardware.write_gate.set()
        self.idle()
        self.assertEqual(self.hardware.writes, [35, 60])
        self.assertEqual(self.hardware.reads, 2)  # Initial read + final confirmation.
        self.assertEqual(self.worker.snapshot()["percent"], 60)
        self.assertIsNone(self.worker.snapshot()["requested"])

    def test_context_change_invalidates_recent_brightness(self):
        self.worker.request_refresh(force=True)
        self.idle()
        self.hardware.connection = "reconnected"
        self.hardware.value = 70
        self.worker.submit("change", 5)
        self.idle()
        self.assertEqual(self.hardware.writes, [75])
        self.assertEqual(self.hardware.reads, 3)

    def test_resume_expires_recent_brightness(self):
        self.worker.request_refresh(force=True)
        self.idle()
        self.hardware.value = 70
        with patch.object(backend, "awake_time", return_value=backend.awake_time() + 60):
            self.worker.submit("change", 5)
            self.idle()
        self.assertEqual(self.hardware.writes, [75])

    def test_ignored_write_reports_error_and_discards_intention(self):
        self.hardware.ignore_writes = True
        self.worker.submit("set", 80)
        self.idle()
        state = self.worker.snapshot()
        self.assertIn("readback", state["error"])
        self.assertFalse(state["available"])
        self.assertFalse(state["pending"])
        self.assertIsNone(state["requested"])
        self.assertEqual(self.hardware.invalidations, 1)


class ControllerTests(unittest.TestCase):
    def test_dispatch_validation_and_read_only_snapshot(self):
        hardware = FakeHardware()
        with tempfile.TemporaryDirectory() as directory:
            with backend.Controller(Path(directory) / "test.sock", hardware) as controller:
                for payload in ({"action": "set", "target": "unknown", "value": 50},
                                {"action": "shell", "target": "laptop"},
                                {"action": "set", "target": "laptop", "value": "nan"}):
                    with self.subTest(payload=payload), self.assertRaises(backend.BrightnessError):
                        controller.dispatch(payload)
                states = controller.dispatch({"action": "snapshot", "refresh": True})
                self.assertEqual(set(states), set(backend.TARGETS))
                eventually(lambda: all(not w.snapshot()["busy"] for w in controller.workers.values()))
                self.assertEqual(hardware.writes, [])


class PopupTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            loader = importlib.machinery.SourceFileLoader("brightness_popup_test", str(SCRIPTS / "brightness-popup"))
            spec = importlib.util.spec_from_loader(loader.name, loader)
            cls.module = importlib.util.module_from_spec(spec)
            loader.exec_module(cls.module)
            if cls.module.Gdk.Display.get_default() is None:
                raise unittest.SkipTest("GTK display unavailable")
        except ImportError as exc:
            raise unittest.SkipTest(f"GTK dependencies unavailable: {exc}")

    def test_programmatic_slider_refresh_never_submits_changes(self):
        popup = self.module.BrightnessPopup()
        try:
            panel = popup.make_panel()
            popup.updating = True
            scale = popup.rows["laptop"][0]
            scale.set_value(42)
            self.assertEqual(popup.dirty, {})
            popup.updating = False
            scale.set_value(43)
            self.assertEqual(popup.dirty["laptop"][0], 43)
            self.assertNotIn("lenovo", popup.dirty)
            panel.destroy()
        finally:
            popup.pool.shutdown(wait=True)

    def test_popup_is_compact_and_pending_values_do_not_write(self):
        popup = self.module.BrightnessPopup()
        panel = popup.make_panel()
        try:
            panel.show_all()
            states = {target: {"percent": 30, "requested": None, "pending": False,
                               "error": None, "available": True} for target in backend.TARGETS}
            future = Future()
            future.set_result(states)
            popup.render_result(future)
            for scale, label, detail in popup.rows.values():
                self.assertFalse(detail.get_visible())
                self.assertEqual(label.get_text(), "30%")
            states["lenovo"].update(requested=45, pending=True)
            popup.render_result(future)
            self.assertEqual(popup.rows["lenovo"][1].get_text(), "45% …")
            self.assertEqual(popup.dirty, {})
            states["lenovo"].update(error="disconnected", available=False)
            popup.render_result(future)
            self.assertTrue(popup.rows["lenovo"][2].get_visible())
            self.assertFalse(popup.rows["lenovo"][0].get_sensitive())
            # Header plus exactly two monitor rows, no footer.
            self.assertEqual(len(panel.get_child().get_children()), 3)
        finally:
            panel.destroy()
            popup.pool.shutdown(wait=True)

    def test_popup_css_loads(self):
        css = self.module.Gtk.CssProvider()
        css.load_from_path(str(SCRIPTS.parent / "brightness-popup.css"))

    def test_popup_uses_generated_palette_names(self):
        # GTK accepts undefined symbolic colors without rejecting the stylesheet;
        # they can silently make slider handles transparent.
        css = (SCRIPTS.parent / "brightness-popup.css").read_text()
        palette = (SCRIPTS.parent / "colors.css").read_text()
        used = set(re.findall(r"@([a-zA-Z_]\w*)", css)) - {"import"}
        defined = set(re.findall(r"@define-color\s+(\w+)", palette))
        self.assertFalse(used - defined, f"Undefined popup colors: {used - defined}")


if __name__ == "__main__":
    unittest.main()
