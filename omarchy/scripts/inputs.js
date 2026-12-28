#!/usr/bin/env node
// Usage: inputs.js
//   Picker to turn the touchpad, touchscreen and laptop keyboard off and on.
const { spawnSync } = require('node:child_process');
const { existsSync, rmSync, writeFileSync } = require('node:fs');
const { homedir } = require('node:os');
const path = require('node:path');

const LAPTOP_KEYBOARD = 'at-translated-set-2-keyboard';
const EXTERNAL_KEYBOARD = 'corne-keyboard';

const TOGGLES = path.join(homedir(), '.local/state/omarchy/toggles/hypr');
// Removed by hypr/bindings.lua on reload, which re-enables the keyboard.
const KEYBOARD_OFF = path.join(process.env.XDG_RUNTIME_DIR || '/tmp', 'inputs-keyboard-off');

const run = (cmd, args) => spawnSync(cmd, args, { encoding: 'utf8' });

const osd = msg => run('omarchy', ['osd', '-i', '󰌌', '-m', msg, '-d', '1500']);

// null when the menu was cancelled.
function select(prompt, options) {
  const r = run('omarchy-menu-select', [prompt, ...options, '--', '--width', '400']);
  const out = r.stdout.trim();

  return r.status === 0 && out ? out : null;
}

function externalKeyboardConnected() {
  try {
    const { keyboards } = JSON.parse(run('hyprctl', ['devices', '-j']).stdout);

    return keyboards.some(k => k.name === EXTERNAL_KEYBOARD);
  } catch {
    return false;
  }
}

function toggleKeyboard() {
  const enable = existsSync(KEYBOARD_OFF);

  if (!enable && !externalKeyboardConnected()) return osd('Connect the external keyboard first');

  const r = run('hyprctl', [
    'eval',
    `hl.device({ name = "${LAPTOP_KEYBOARD}", enabled = ${enable} })`,
  ]);

  // hyprctl can exit 0 and report the error on stdout.
  if (r.status !== 0 || r.stdout.trim() !== 'ok') return osd('Keyboard toggle failed');

  if (enable) rmSync(KEYBOARD_OFF, { force: true });
  else writeFileSync(KEYBOARD_OFF, '');

  osd(`Laptop keyboard ${enable ? 'enabled' : 'disabled'}`);
}

const toggleDevice = kind => () => run('omarchy', ['device', kind, 'toggle']);

const isDeviceOff = kind => existsSync(path.join(TOGGLES, `${kind}-disabled-name`));

const INPUTS = [
  { label: 'Touchpad', off: isDeviceOff('touchpad'), toggle: toggleDevice('touchpad') },
  { label: 'Touchscreen', off: isDeviceOff('touchscreen'), toggle: toggleDevice('touchscreen') },
  { label: 'Laptop keyboard', off: existsSync(KEYBOARD_OFF), toggle: toggleKeyboard },
];

function main() {
  const rows = INPUTS.map(i => `${i.label}: ${i.off ? 'off' : 'on'}`);
  const chosen = select('Inputs', rows);

  if (chosen) INPUTS[rows.indexOf(chosen)]?.toggle();
}

main();
