# Waybar: independent monitor brightness

## Usage

- **Scroll the brightness widget:** adjust only that bar's monitor by 5 percentage points.
- **Click the brightness widget:** open a panel below that screen's top-right bar, with separate laptop and Lenovo sliders.
- **Escape, ×, or an outside click:** dismiss the panel. The outside click is consumed, like a menu.
- Sliders and new scroll commands use a **5–100%** range. Opening, closing, or refreshing the panel never sets brightness.
- Existing Hyprland brightness keys remain unchanged: they still control the laptop with `brillo`'s exponential scale. The new UI displays linear hardware percentages.
- A percentage followed by `…` is the requested value, still awaiting hardware confirmation. Errors appear as `N/A`.
- The popup has only monitor names, percentages, and sliders in normal use. An extra message appears only for an error; there is no footer.

The popup is a standalone layer-shell window, not a popover embedded in Waybar. It aligns with the screen's right edge rather than the exact brightness-icon position. Transparent dismissal surfaces temporarily cover the active outputs; they reserve no desktop space.

## Configuration

| File | Purpose |
|---|---|
| `config.jsonc` | Two output-specific bars; explicit `laptop`/`lenovo` brightness actions |
| `layout.jsonc` | Shared original layout and module ordering |
| `modules.jsonc` | Shared module settings; original unused `backlight` definition retained |
| `style.css` | Bar styling, pending and unavailable states |
| `brightness-popup.css` | Popup styling, importing generated `colors.css` |
| `scripts/brightness` | CLI and continuous Waybar JSON stream |
| `scripts/brightness_backend.py` | Private session-local controller and hardware workers |
| `scripts/brightness_ddc.py` | Validated DDC bus cache and EDID identity checks |
| `scripts/brightness-popup` | Single-instance Python/GTK popup |
| `tests/test_brightness*.py` | Hardware-free worker, UI, and reconnect/cache tests |

The laptop bar matches `eDP-1`. The Lenovo bar matches `Lenovo Group Limited R27q-30 U533MLPB`, not a changeable `DP-*` connector name. One Waybar process creates both bars. Workspace configuration and Hyprland monitor profiles are unchanged.

For a different external monitor, update the output identity in `config.jsonc` and `LENOVO_ID` in `scripts/brightness_ddc.py`, plus the display label in `scripts/brightness_backend.py`. Adding further monitors also requires extending `TARGETS`, the identity/backend mapping, `LABELS`, and the bar definitions.

## Backend and state handling

- Laptop: `brillo -s intel_backlight -p`.
- Lenovo: discovered by `LEN:R27q-30:U533MLPB`, then controlled using `ddcutil --bus <validated-current-bus>`.
- The tested bus was `/dev/i2c-12`, but it is **not hardcoded**. An in-memory binding is validated before each use against compositor topology, DRM EDID, connector identity, and adapter/device filesystem identities. Changes, suspend/resume, and errors invalidate it and trigger rediscovery. A changed connection during a write/readback is an error, not permission to reuse the old target.
- Each monitor has one worker. Reads and writes to that monitor are serialized; a slow Lenovo operation does not block laptop operations.
- The first scroll request has **no collection/debounce delay**. A newer queued absolute setting replaces older queued settings; relative changes accumulate against the latest requested value. In-flight DDC commands are allowed to finish.
- Recent external brightness state (up to 15 seconds old) avoids a DDC preread for every scroll. Missing, expired, resumed, or rebound state is read again. Laptop reads remain fresh because they are cheap and must coexist with your existing `brillo` keys.
- DDC writes use `--noverify`, followed by one explicit readback when the burst settles (120 ms after a write, interrupted immediately by new input). There is no separate implicit verification per write. Laptop readback has no settling delay. Hardware quantization is accounted for when checking the final value.
- Waybar displays the requested percentage immediately as pending (`…`), then the confirmed percentage. Confirmed and requested values are separate fields; readback mismatch or I/O failure reports `N/A` and discards pending intentions. Failed requests are not automatically replayed after reconnection.
- Idle reads are requested about every **2 seconds for the laptop** and **15 seconds for the Lenovo** while their bars are present. With the popup open, fresh reads are requested every **5 seconds**. Busy workers finish their current operation first.
- Monitor identity and awake/active state are checked before accessing hardware. A failed/disconnected Lenovo request never falls back to the laptop.
- Waybar checks the lightweight controller state every **100 ms** instead of 500 ms. This does not increase the hardware read frequency. The popup sends the latest slider value on its next 100 ms UI tick, without an additional 200 ms debounce.
- Hotplug closes an open popup; reopen it on the desired screen. Hidden/disconnected/asleep outputs appear unavailable on the next refresh.

External OSD changes can remain unobserved for up to the refresh interval. Scrolling during that window may use the recent cached brightness; use `status lenovo --refresh --wait` or reopen the popup to explicitly refresh. This is the latency/consistency tradeoff that replaces a slow preread on every scroll.

Read-only timings during optimisation: model/serial-selected reads were about 661 ms; validated, cached bus reads were about 208–226 ms, with 3–5 ms for warm binding validation. Cold discovery still took about 691 ms. These are read timings, not measurements of end-to-end hardware writes.

Waybar uses continuous `brightness watch` JSON streams, with `restart-interval: 2`. **No RTMIN signal is needed or configured. Do not use the original action plan's `pkill -RTMIN+8 waybar` command with this configuration.**

## Background process

The first bar/helper starts one small Python controller automatically. There is no new systemd unit, root service, or Hyprland autostart entry.

Runtime files live in:

```text
$XDG_RUNTIME_DIR/waybar-brightness-<Hyprland-session-hash>/
├── control.sock
├── controller.lock
└── controller.log
```

The directory is private to your user. Brightness state stays in memory; no persistent optimistic brightness cache is written into the dotfiles or `/tmp`.

The controller exits after approximately 60 seconds without clients, once any in-flight work finishes. A later helper invocation starts it again. Following backend code changes, close the popup, stop Waybar, and allow that idle exit before restarting; a new Hyprland login also starts a fresh session-specific controller.

## Manual commands

Run inside the Hyprland session:

```bash
# Fresh, read-only status with confirmed hardware values:
~/.config/waybar/scripts/brightness status laptop --refresh --wait
~/.config/waybar/scripts/brightness status lenovo --refresh --wait

# These commands CHANGE hardware brightness:
~/.config/waybar/scripts/brightness set laptop 40 --wait
~/.config/waybar/scripts/brightness set lenovo 60 --wait
~/.config/waybar/scripts/brightness change lenovo -5 --wait
~/.config/waybar/scripts/brightness change focused +5 --wait

# Panel controls:
~/.config/waybar/scripts/brightness-popup toggle laptop
~/.config/waybar/scripts/brightness-popup toggle lenovo
~/.config/waybar/scripts/brightness-popup close
```

`set`/`change` without `--wait` enqueue the action and return immediately. Use `--wait` in a terminal to receive the eventual hardware result or failure. The Waybar scroll handlers deliberately do not wait.

`focused` is available for optional keyboard bindings or terminal use. Bar actions always use explicit monitor targets and do not depend on keyboard focus or `WAYBAR_OUTPUT_NAME`.

Reload Waybar after configuration edits with **Super + Escape**, or:

```bash
~/.config/waybar/scripts/launch
```

## Dependencies

Already present at implementation time:

```text
ddcutil
brillo
python
python-gobject
gtk3
gtk-layer-shell
waybar (provided by waybar-cava)
hyprland
```

DDC requires `i2c-dev` and normal-user access to the relevant I²C device. Hardware control through the Thunderbolt dock was confirmed before implementation. No permission rules or system packages were changed by this implementation.

`brightnessctl`, Eww, Quickshell, and SwayNC brightness widgets are not required. The existing directory symlinks expose all new scripts automatically. Keep the generated `colors.css` supplied by your existing Wallust setup.

## Tests and troubleshooting

```bash
python -B -m unittest discover -s linux/wayland/waybar/tests -v
```

Run from `~/.dotfiles`. Tests use fake hardware; they do not set real brightness. GTK tests skip if a display/dependencies are unavailable.

If a slider reports an error:

1. Run the corresponding fresh `status ... --refresh --wait` command.
2. Check the private runtime `controller.log`.
3. For Lenovo, verify normal-user `ddcutil --mfg LEN --model R27q-30 --sn U533MLPB getvcp 10 --terse` still works with the monitor awake.
4. If the popup itself fails, launch `brightness-popup toggle laptop` in a terminal to see GTK errors.
5. If the bar is missing, run Waybar with logging in a terminal **instead of** leaving another instance running. The normal launch script discards logs.

### Validation performed

- Hardware-free parsing, range, identity, queue/coalescing, immediate-first-write, pending feedback, final-readback failure, independent-worker, and compact GTK layout tests.
- Synthetic sysfs/EDID tests for warm caching, changed/recreated buses, wrong EDID, connector rename, topology changes, sleep/resume, and failed discovery.
- Live read-only status for both displays.
- Waybar loaded both output-specific bars successfully.
- Popup rendered on both screens, including the Lenovo's negative vertical origin.
- Closing the popup removed its layer surfaces; opening/closing checks did not issue brightness writes.

### Still verify interactively

- Scroll each bar while keyboard focus is on the opposite monitor.
- Drag both sliders and check actual hardware response and final readback.
- Check Escape/outside-click behaviour in normal use.
- Test dock reconnect, suspend/resume, lid-close/open, and AC/battery profile transitions.

These workflows are supported by the implementation, but physical docking/lid/suspend cycles were not performed automatically.
