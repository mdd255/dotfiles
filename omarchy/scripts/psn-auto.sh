#!/usr/bin/env bash
# Run the `psn` alias unattended and notify with a summary of what changed.
# PSN_CMD overrides the command, to test the summary without updating.

dotfiles="$HOME/.config/dotfiles"
omz="$HOME/.oh-my-zsh"
log="${XDG_STATE_HOME:-$HOME/.local/state}/psn-auto.log"
mkdir -p "$(dirname "$log")"

head_of() { git -C "$1" rev-parse HEAD 2>/dev/null; }
new_commits() { git -C "$1" rev-list --count "$2..HEAD" 2>/dev/null || echo 0; }

dot_before=$(head_of "$dotfiles")
omz_before=$(head_of "$omz")
pac_lines=$(wc -l </var/log/pacman.log)

zsh -ic "${PSN_CMD:-psn}" </dev/null >"$log" 2>&1
status=$?

changes=$(tail -n +$((pac_lines + 1)) /var/log/pacman.log)
upgraded=$(sed -nE 's/.*\[ALPM\] upgraded ([^ ]+).*/\1/p' <<<"$changes")
installed=$(grep -c '\[ALPM\] installed ' <<<"$changes")
removed=$(grep -c '\[ALPM\] removed ' <<<"$changes")
count=$(grep -c . <<<"$upgraded")
names=$(head -n 5 <<<"$upgraded" | paste -sd ' ')
((count > 5)) && names+=" +$((count - 5)) more"

summary="Packages: $count upgraded, $installed installed, $removed removed"
[[ -n $names ]] && summary+=$'\n'"$names"
summary+=$'\n'"Dotfiles: $(new_commits "$dotfiles" "$dot_before") new commit(s)"
summary+=$'\n'"Oh My Zsh: $(new_commits "$omz" "$omz_before") new commit(s)"

# The alias chains with `;`, so its exit status only covers the last step.
errors=$(sed 's/\x1b\[[0-9;]*m//g' "$log" |
  grep -E '^(error|fatal):|sudo: |Permission denied|commit msg not valid|Something went wrong|CONFLICT')
grep -qi 'reboot' "$log" && summary+=$'\n'"Reboot may be required"

if ((status != 0)) || [[ -n $errors ]]; then
  summary+=$'\n'"${errors:+$(head -n 3 <<<"$errors")$'\n'}Log: $log"
  omarchy-notification-send -u critical "psn update had errors" "$summary"
else
  omarchy-notification-send "psn update done" "$summary"
fi
