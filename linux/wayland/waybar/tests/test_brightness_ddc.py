"""Hardware-free bus cache and reconnect tests using synthetic sysfs/EDID."""
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import brightness_backend as backend
import brightness_ddc as ddc


def edid(serial="U533MLPB"):
    data = bytearray(128)
    data[:8] = b"\x00\xff\xff\xff\xff\xff\xff\x00"
    data[8:10] = ((12 << 10) | (5 << 5) | 14).to_bytes(2, "big")  # LEN
    for offset, tag, value in ((54, 0xfc, "R27q-30"), (72, 0xff, serial)):
        data[offset:offset + 18] = bytes([0, 0, 0, tag, 0]) + value.encode().ljust(13, b" ")
    data[-1] = -sum(data) % 256
    return bytes(data)


def detection(bus="12", connector="card1-DP-5"):
    return ("Invalid display\n   I2C bus: /dev/i2c-9\n   Monitor: CMN::\n\n"
            f"Display 1\n   I2C bus: /dev/i2c-{bus}\n   DRM connector: {connector}\n"
            "   Monitor: LEN:R27q-30:U533MLPB\n")


class BindingTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.sysfs = self.root / "sys"
        self.devices = self.root / "dev"
        self.make_connection("12", "card1-DP-5")
        self.outputs = [{"name": "DP-5", "model": "R27q-30", "serial": "U533MLPB"}]
        self.run = Mock(return_value=detection())
        self.binding = ddc.DdcBinding(self.run, lambda: self.outputs, backend.output_for,
                                      self.sysfs, self.devices)

    def tearDown(self):
        self.temp.cleanup()

    def make_connection(self, bus, connector):
        drm = self.sysfs / "class/drm" / connector
        drm.mkdir(parents=True, exist_ok=True)
        (drm / "edid").write_bytes(edid())
        (drm / "status").write_text("connected")
        (drm / "connector_id").write_text("630")
        (self.sysfs / "bus/i2c/devices" / f"i2c-{bus}").mkdir(parents=True, exist_ok=True)
        self.devices.mkdir(exist_ok=True)
        (self.devices / f"i2c-{bus}").touch()

    def test_warm_cache_does_not_repeat_detection(self):
        bus, context = self.binding.select()
        self.assertEqual(bus, "12")
        self.assertEqual(self.binding.select(), (bus, context))
        self.assertEqual(self.run.call_count, 1)

    def test_new_bus_after_reconnect(self):
        _, old_context = self.binding.select()
        (self.devices / "i2c-12").unlink()
        self.make_connection("17", "card1-DP-5")
        self.run.return_value = detection("17")
        bus, new_context = self.binding.select()
        self.assertEqual(bus, "17")
        self.assertNotEqual(old_context, new_context)
        self.assertEqual(self.run.call_count, 2)

    def test_recreated_device_same_bus_invalidates(self):
        _, old_context = self.binding.select()
        # Keep the old inode alive while replacing the path, to avoid inode reuse.
        (self.devices / "i2c-12").rename(self.devices / "old-i2c-12")
        (self.devices / "i2c-12").touch()
        self.assertNotEqual(old_context, self.binding.select()[1])
        self.assertEqual(self.run.call_count, 2)

    def test_wrong_edid_never_returns_cached_bus(self):
        self.binding.select()
        (self.sysfs / "class/drm/card1-DP-5/edid").write_bytes(edid("OTHER"))
        with self.assertRaises(ddc.DdcError):
            self.binding.select()
        self.assertIsNone(self.binding.cached)

    def test_topology_change_rediscovers(self):
        self.binding.select()
        self.outputs.append({"name": "eDP-1"})
        self.binding.select()
        self.assertEqual(self.run.call_count, 2)

    def test_connector_rename_rediscovers(self):
        self.binding.select()
        self.outputs[0]["name"] = "DP-7"
        self.make_connection("17", "card1-DP-7")
        self.run.return_value = detection("17", "card1-DP-7")
        self.assertEqual(self.binding.select()[0], "17")

    def test_sleep_or_disconnect_invalidates(self):
        self.binding.select()
        self.outputs[0]["dpmsStatus"] = False
        with self.assertRaises(backend.BrightnessError):
            self.binding.select()
        self.assertIsNone(self.binding.cached)

    def test_resume_invalidates_even_when_paths_stay_the_same(self):
        _, old_context = self.binding.select()
        with patch.object(ddc, "resume_offset", return_value=self.binding.resume + 30):
            _, new_context = self.binding.select()
        self.assertNotEqual(old_context, new_context)
        self.assertEqual(self.run.call_count, 2)

    def test_io_failure_invalidates(self):
        self.binding.select()
        self.binding.invalidate()
        self.run.side_effect = backend.BrightnessError("DDC failure")
        with self.assertRaises(backend.BrightnessError):
            self.binding.select()
        self.assertIsNone(self.binding.cached)

    def test_ambiguous_or_missing_identity_is_rejected(self):
        for text in ("", detection().replace("U533MLPB", "OTHER"), detection() + "\n" + detection()):
            with self.subTest(text=text), self.assertRaises(ddc.DdcError):
                ddc.parse_detection(text)

    def test_edid_checksum_validation(self):
        self.assertEqual(ddc.edid_identity(edid()), ("LEN", "R27q-30", "U533MLPB"))
        data = bytearray(edid())
        data[-1] ^= 1
        with self.assertRaises(ddc.DdcError):
            ddc.edid_identity(data)


if __name__ == "__main__":
    unittest.main()
