"""Validated, session-local DDC bus lookup for the Lenovo behind the dock.

The expensive detection is cached. Every use checks compositor topology, DRM
EDID, and the connector/adapter/device identities; resume also invalidates it.
"""
from pathlib import Path
import re
import time

LENOVO_ID = ("LEN", "R27q-30", "U533MLPB")


class DdcError(Exception):
    pass


def resume_offset():
    return time.clock_gettime(time.CLOCK_BOOTTIME) - time.monotonic()


def parse_detection(text):
    matches = []
    for block in re.split(r"\n(?=Display \d+|Invalid display)", text):
        if not block.startswith("Display "):
            continue
        if not re.search(rf"(?m)^\s*Monitor:\s*{re.escape(':'.join(LENOVO_ID))}\s*$", block):
            continue
        bus = re.search(r"I2C bus:\s*/dev/i2c-(\d+)", block)
        connector = re.search(r"DRM connector:\s*(card\d+-[\w-]+)", block)
        if bus and connector:
            matches.append((bus[1], connector[1]))
    if len(matches) != 1:
        raise DdcError("Cannot uniquely locate Lenovo R27q-30 / U533MLPB")
    return matches[0]


def edid_identity(data):
    if len(data) < 128 or data[:8] != b"\x00\xff\xff\xff\xff\xff\xff\x00" or sum(data[:128]) % 256:
        raise DdcError("Invalid DRM EDID")
    code = int.from_bytes(data[8:10], "big")
    manufacturer = "".join(chr(64 + ((code >> shift) & 31)) for shift in (10, 5, 0))
    descriptors = {}
    for offset in (54, 72, 90, 108):
        item = data[offset:offset + 18]
        if item[:3] == b"\0\0\0":
            descriptors[item[3]] = item[5:].decode("ascii", errors="replace").strip(" \n\0")
    return manufacturer, descriptors.get(0xfc), descriptors.get(0xff)


class DdcBinding:
    def __init__(self, run, monitors, output_for, sysfs=Path("/sys"), devices=Path("/dev")):
        self.run = run
        self.monitors = monitors
        self.output_for = output_for
        self.sysfs = sysfs
        self.devices = devices
        self.cached = None
        self.generation = 0
        self.resume = resume_offset()

    def invalidate(self):
        self.cached = None

    def fingerprint(self, bus, connector):
        drm = self.sysfs / "class/drm" / connector
        edid = (drm / "edid").read_bytes()
        if edid_identity(edid) != LENOVO_ID:
            raise DdcError("Cached connector no longer belongs to the Lenovo")
        if (drm / "status").read_text().strip() != "connected":
            raise DdcError("Lenovo connector disconnected")
        paths = (drm, self.sysfs / "bus/i2c/devices" / f"i2c-{bus}",
                 self.devices / f"i2c-{bus}")
        identities = []
        for path in paths:
            resolved = path.resolve(strict=True)
            stat = resolved.stat()
            identities.append((str(resolved), stat.st_ino, stat.st_rdev, stat.st_ctime_ns))
        return tuple(identities), edid, (drm / "connector_id").read_text().strip()

    def select(self):
        try:
            outputs = self.monitors()
            output = self.output_for("lenovo", outputs)
            topology = tuple(sorted(
                (m["name"], m.get("model", ""), m.get("serial", ""),
                 m.get("disabled", False), m.get("dpmsStatus", True)) for m in outputs
            ))
            resume = resume_offset()
            if abs(resume - self.resume) > 0.1:
                self.invalidate()
            self.resume = resume
            if self.cached:
                bus, connector, old_topology, old_fingerprint = self.cached
                try:
                    if topology == old_topology and self.fingerprint(bus, connector) == old_fingerprint:
                        return bus, (self.generation, topology, old_fingerprint)
                except (OSError, DdcError):
                    pass
                self.invalidate()
            bus, connector = parse_detection(self.run(["ddcutil", "detect", "--brief"]))
            if not connector.endswith("-" + output["name"]):
                raise DdcError("DDC connector changed during detection; try again")
            fingerprint = self.fingerprint(bus, connector)
            self.generation += 1
            self.cached = bus, connector, topology, fingerprint
            return bus, (self.generation, topology, fingerprint)
        except Exception:
            self.invalidate()
            raise
