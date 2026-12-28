# Input Disable Picker Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A menu that turns touchpad, touchscreen and laptop keyboard off and on.

**Architecture:** One Node script in the style of `omarchy/scripts/reminder.js`, plus one keybinding.

**Tech Stack:** Node (no dependencies), `omarchy-menu-select`, `hyprctl`.

**Spec:** `docs/superpowers/specs/2026-12-28-input-picker-design.md`

## Global Constraints

- Laptop keyboard device: `at-translated-set-2-keyboard`. External keyboard: `corne-keyboard`.
- Refuse to disable the laptop keyboard unless `corne-keyboard` is connected.
- Keybinding: `SUPER + U`.

## Review Focus

- Menu cancelled: nothing changes.
- Config reloaded while the keyboard is off: it is on again, and the row says `on`.
- `corne-keyboard` unplugged after disabling: replugging it or rebooting recovers. No code guards this.
- No touchscreen or touchpad present: the omarchy command fails and nothing else changes.
- `hyprctl eval` fails: no state marker is written.

---

### Task 1: Picker script and binding

**Files:**
- Create: `omarchy/scripts/inputs.js` (executable)
- Modify: `omarchy/hypr/bindings.lua` (Picker section)

- [ ] **Step 1: Write `inputs.js`**
  - `select(prompt: string, options: string[]): string | null`, same as in `reminder.js`.
  - Rows: `Touchpad`, `Touchscreen`, `Laptop keyboard`, each followed by `on` or `off`.
  - Touchpad and touchscreen state: off when `~/.local/state/omarchy/toggles/hypr/<kind>-disabled-name` exists.
  - Touchpad and touchscreen flip: `omarchy device <kind> toggle`.
  - Keyboard state: off when `$XDG_RUNTIME_DIR/inputs-keyboard-off` exists.
  - Keyboard flip: `hyprctl eval 'hl.device({ name = "at-translated-set-2-keyboard", enabled = <bool> })'`, then write or remove the marker only on success, then show an `omarchy osd` message.
  - Before disabling, require `corne-keyboard` in `hyprctl devices -j` `.keyboards[].name`. Otherwise show an OSD message and stop.

- [ ] **Step 2: Add to `bindings.lua`**
  - `o.bind("SUPER + U", "Input picker", script .. "/inputs.js")`
  - `os.remove((os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/inputs-keyboard-off")`, with a comment that a reload re-enables the keyboard.

- [ ] **Step 3: Verify**
  - `node --check omarchy/scripts/inputs.js` prints nothing.
  - `hyprctl reload && hyprctl configerrors` reports no errors.
  - By hand: flip each row twice. Disable the keyboard, reload, and confirm it types again.
