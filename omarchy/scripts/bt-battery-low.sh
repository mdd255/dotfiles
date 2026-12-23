#!/bin/bash
# Notify once when a peripheral (Bluetooth headset, keyboard, mouse) battery runs low or is full.
# The laptop battery is skipped: the Omarchy shell already warns for it.

threshold=${BT_BATTERY_THRESHOLD:-20}
state_dir=${XDG_RUNTIME_DIR:-/tmp}/bt-battery-low
mkdir -p "$state_dir"

for device in $(upower -e | grep '_dev_'); do
  info=$(upower -i "$device")
  level=$(awk '/percentage:/ { print int($2) }' <<<"$info")
  # "should be ignored" marks a level the device never actually reported
  [[ -z $level ]] || grep -q 'should be ignored' <<<"$info" && continue

  name=$(sed -n 's/^ *model: *//p' <<<"$info")
  name=${name:-Bluetooth device}
  low=$state_dir/${device##*/}
  full=$low.full

  if ((level > threshold)); then
    rm -f "$low"
  elif [[ ! -e $low ]]; then
    omarchy-notification-send -g 󱐋 -u normal "Low battery" "$name: $level%" -i battery-caution -t 30000 && touch "$low"
  fi

  # Re-arm only below 95% so a level hovering at 99-100% does not repeat the notice
  if ((level < 95)); then
    rm -f "$full"
  elif ((level >= 100)) && [[ ! -e $full ]]; then
    omarchy-notification-send -g 󰁹 -u normal "Battery full" "$name: $level%" -i battery-full -t 30000 && touch "$full"
  fi
done
