#!/usr/bin/env bash

EXTERNAL_DESC="Lenovo Group Limited R27q-30 U533MLPB"
power_state=ac

if cat /sys/class/power_supply/AC*/online 2>/dev/null | grep -q 0; then
  power_state=bat
fi

lid_state=open
if cat /proc/acpi/button/lid/*/state 2>/dev/null | grep -q closed; then
  lid_state=closed
fi

EXTERNAL_CONNECTED=$(hyprctl monitors all -j | jq -r --arg desc "$EXTERNAL_DESC" '.[] | select(.description==$desc and .disabled==false) | .name')

echo "$power_state"
echo "$lid_state"
echo "$EXTERNAL_CONNECTED"

if [ -n "$EXTERNAL_CONNECTED" ] && [ "$lid_state" = "open" ]; then
  "$HOME/.config/hypr/scripts/symlink_monitor_config.sh" "dual-${power_state}"
elif [ -n "$EXTERNAL_CONNECTED" ]; then
  "$HOME/.config/hypr/scripts/symlink_monitor_config.sh" "monitor-only-${power_state}"
else
  "$HOME/.config/hypr/scripts/symlink_monitor_config.sh" "laptop-only-${power_state}"
fi

hyprctl reload
