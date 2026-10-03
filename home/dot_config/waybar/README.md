# Waybar brightness

Each bar controls its own display:

- **Laptop bar:** Waybar's native `backlight` module reads `intel_backlight`.
  Scroll actions call `brillo` directly.
- **Lenovo bar:** the Python helper supplies the DDC brightness status stream.
  Scroll actions call `ddcutil --sn U533MLPB ... --noverify` directly.
- **Click either widget:** the Python helper opens the GTK sliders for both
  displays.

The Python helper is not involved in Waybar scroll actions. There is no daemon,
IPC socket, monitor-discovery helper, write verification, or post-write
readback. The Lenovo status stream refreshes every five seconds so its DDC
reads do not constantly compete with scroll and slider writes.

## Files

| File | Purpose |
|---|---|
| `config.jsonc` | Selects the native laptop module and external custom module |
| `modules.jsonc` | Shared module definitions and direct laptop actions |
| `scripts/brightness` | Lenovo status stream and GTK popup |
| `brightness-popup.css` | Popup styling |

The external monitor is selected by its EDID serial (`U533MLPB`), not by I²C
bus: the dock's DP-MST bus number changes whenever the dock is re-plugged or
re-enumerated. If the monitor changes, update the serial in both
`scripts/brightness` and the scroll commands in `config.jsonc`.

Reload Waybar after configuration changes:

```bash
~/.config/waybar/scripts/launch
```
