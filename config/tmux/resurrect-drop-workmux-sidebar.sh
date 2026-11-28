#!/usr/bin/env bash
# tmux-resurrect post-restore-all hook.
#
# resurrect saves workmux sidebar panes like any other pane. On restore they
# come back as plain shells, and the live sidebar is squeezed to one column.
# This hook kills every restored pane whose saved command was workmux. The
# live sidebar re-creates its own panes.
set -euo pipefail

dir=$(tmux show-option -gqv @resurrect-dir)
dir=${dir:-${XDG_DATA_HOME:-$HOME/.local/share}/tmux/resurrect}
save="$dir/last"
[ -r "$save" ] || exit 0

# Pane line fields: 1=pane 2=session 3=window_index 6=pane_index 10=command.
# Resolve all pane IDs before killing any, because a kill renumbers panes.
ids=()
while IFS= read -r target; do
  id=$(tmux display-message -p -t "$target" '#{pane_id}' 2>/dev/null) || continue
  ids+=("$id")
done < <(awk -F'\t' '$1 == "pane" && $10 == "workmux" { print $2 ":" $3 "." $6 }' "$save")
for id in "${ids[@]}"; do
  tmux kill-pane -t "$id" 2>/dev/null || true
done
