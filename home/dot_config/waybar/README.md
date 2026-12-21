# Waybar brightness

Each bar controls its own display:

- **Laptop bar:** Waybar's native `backlight` module reads the configured backlight.
  Scroll actions call `brillo` directly.
- **External bar:** the Python helper prints a one-shot DDC brightness reading.
  Scroll actions call `ddcutil --sn <serial> ... --noverify` directly.
- **Click either widget:** the Python helper opens the GTK sliders for both
  displays.

The Python helper is not involved in Waybar scroll actions. The external widget
reads DDC once at startup and again only when Waybar gets `SIGRTMIN+8`, which
the scroll actions and the popup (on close) send after writing. Nothing polls
the monitor in the background.

## Files

| File | Purpose |
|---|---|
| `config.jsonc` | Selects the native laptop module and external custom module |
| `modules.jsonc` | Shared module definitions and direct laptop actions |
| `scripts/brightness` | One-shot external reading and GTK popup |
| `brightness-popup.css` | Popup styling |

Waybar identifies the external monitor by its EDID serial because the dock's
DP-MST bus number can change on reconnect. When replacing the monitor, update
`hardware.external` in `home/.chezmoitemplates/personal/hardware.yaml` and reapply chezmoi.

Reload Waybar after configuration changes:

```bash
pkill -x waybar; waybar &
```
