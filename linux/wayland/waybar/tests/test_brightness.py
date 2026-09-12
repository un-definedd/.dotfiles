"""Tests for the direct brightness helper."""
import importlib.machinery
import importlib.util
from concurrent.futures import Future
from pathlib import Path
import sys
import unittest
from unittest.mock import Mock, patch

SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "brightness"
loader = importlib.machinery.SourceFileLoader("brightness", str(SCRIPT))
spec = importlib.util.spec_from_loader(loader.name, loader)
brightness = importlib.util.module_from_spec(spec)
loader.exec_module(brightness)


class BrightnessTests(unittest.TestCase):
    def test_write_commands_are_direct(self):
        self.assertEqual(
            brightness.write_command("laptop", 42),
            ["brillo", "-s", "intel_backlight", "-p", "-S", "42"],
        )
        self.assertEqual(
            brightness.write_command("lenovo", 50, 200),
            ["ddcutil", "--bus", brightness.DDC_BUS, "setvcp", "10", "100", "--noverify"],
        )

    @patch.object(brightness, "command")
    def test_reads_laptop_once(self, command):
        command.return_value = Mock(returncode=0, stdout="37.00", stderr="")
        self.assertEqual(brightness.read("laptop"), (37, 100))
        command.assert_called_once_with(["brillo", "-s", "intel_backlight", "-p", "-G"])

    @patch.object(brightness, "command")
    def test_reads_ddc_value(self, command):
        command.return_value = Mock(returncode=0, stdout="VCP 10 C 75 100", stderr="")
        self.assertEqual(brightness.read("lenovo"), (75, 100))

    @patch.object(brightness.subprocess, "run")
    def test_write_runs_without_readback(self, run):
        brightness.write("lenovo", 60)
        run.assert_called_once()

    @patch.object(brightness, "launch")
    def test_scroll_cli_uses_ddc_integer(self, launch):
        for amount, sign in (("+5", "+"), ("-5", "-")):
            with patch.object(sys, "argv", [str(SCRIPT), "change", "lenovo", amount]):
                self.assertEqual(brightness.main(), 0)
            launch.assert_called_with([
                "ddcutil", "--bus", brightness.DDC_BUS,
                "setvcp", "10", sign, "5", "--noverify",
            ])

    def test_popup_holds_application_before_async_window_creation(self):
        popup = brightness.BrightnessPopup.__new__(brightness.BrightnessPopup)
        popup.app = Mock()
        popup.Gtk = Mock()
        popup.Gdk = Mock()
        popup.startup(popup.app)
        popup.app.hold.assert_called_once_with()

    def test_initial_slider_read_never_writes(self):
        popup = brightness.BrightnessPopup.__new__(brightness.BrightnessPopup)
        popup.closing = popup.updating = False
        popup.editing = set()
        popup.maximums = {}
        popup.GLib = Mock()
        popup.writer = Mock()
        scale, label, detail = Mock(), Mock(), Mock()
        popup.rows = {"lenovo": (scale, label, detail)}
        scale.get_value.return_value = 42
        scale.set_value.side_effect = lambda value: popup.changed(scale, "lenovo")
        future = Future()
        future.set_result((42, 100))
        popup.render_read("lenovo", future)
        popup.writer.submit.assert_not_called()
        popup.changed(scale, "lenovo")
        popup.writer.submit.assert_called_once_with("lenovo", 42, 100)


if __name__ == "__main__":
    unittest.main()
