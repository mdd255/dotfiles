# Input disable picker

## Intent
Turn laptop input devices off and on from one menu.

## Design
- `omarchy/scripts/inputs.js` uses `omarchy-menu-select`, like `reminder.js`.
- Rows: Touchpad, Touchscreen, Laptop keyboard, each with its on/off state. Picking a row flips it.
- Touchpad and touchscreen use `omarchy device touchpad|touchscreen toggle`.
- Laptop keyboard (`at-translated-set-2-keyboard`) uses `hyprctl eval 'hl.device({...})'`.
  A config reload or re-login turns it back on.
- The script refuses to disable the laptop keyboard unless `corne-keyboard` is connected.
- Keybinding: `SUPER + U` in `omarchy/hypr/bindings.lua`.

## Approaches
- Menu script (chosen): small, matches existing pickers.
- Custom shell panel (rejected): much more code for three toggles.

## Non-goals
Microphone, mouse.
