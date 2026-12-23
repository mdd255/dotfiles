#!/bin/bash
# Notify when the laptop charger is plugged in or unplugged, from UPower D-Bus signals.

pattern="PropertiesChanged \('org\.freedesktop\.UPower', \{.*'OnBattery': <(true|false)>"

gdbus monitor --system --dest org.freedesktop.UPower --object-path /org/freedesktop/UPower | while IFS= read -r line; do
  [[ $line =~ $pattern ]] || continue
  on_battery=${BASH_REMATCH[1]}

  level=$(upower -i /org/freedesktop/UPower/devices/DisplayDevice | awk '/percentage:/ { print int($2) }')

  if [[ $on_battery == true ]]; then
    omarchy-notification-send -g 󰁹 -u low "Discharging" "Battery: $level%" -t 5000
  else
    omarchy-notification-send -g 󰂄 -u low "Charging" "Battery: $level%" -t 5000
  fi
done
