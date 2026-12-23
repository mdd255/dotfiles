#!/bin/bash
# Notify when a Bluetooth device connects or disconnects, from BlueZ D-Bus signals.

pattern="^(/org/bluez/[^:]+/dev_[0-9A-F_]+): .*PropertiesChanged \('org\.bluez\.Device1', \{.*'Connected': <(true|false)>"

gdbus monitor --system --dest org.bluez | while IFS= read -r line; do
  [[ $line =~ $pattern ]] || continue
  path=${BASH_REMATCH[1]} connected=${BASH_REMATCH[2]}

  # busctl prints: s "Device name"
  name=$(busctl --system get-property org.bluez "$path" org.bluez.Device1 Alias 2>/dev/null)
  name=${name#s \"}
  name=${name%\"}

  if [[ $connected == true ]]; then
    omarchy-notification-send -g 󰂱 -u low "Bluetooth connected" "${name:-Unknown device}" -t 5000
  else
    omarchy-notification-send -g 󰂲 -u low "Bluetooth disconnected" "${name:-Unknown device}" -t 5000
  fi
done
