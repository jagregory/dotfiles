#!/usr/bin/env bash
# install-agent-config.sh NAMES_FILE
#
# Adds what the rex-agents workflow needs to agent config files that each
# machine owns, leaving the rest of each file alone:
#   - the Rex session-start hook (with session naming off, replacing any other
#     Rex session-start hook) and the rex-notify-orchestrator Stop hook in
#     ~/.claude/settings.json and ~/.codex/hooks.json
#   - the Rex naming rule (NAMES_FILE) as a marked block in ~/.claude/CLAUDE.md
#     and ~/.codex/AGENTS.md
# Safe to run repeatedly: a file is only rewritten when something is missing.
set -euo pipefail
names_file=$1
notify='$HOME/.agents/skills/rex-agents/scripts/rex-notify-orchestrator'

add_hooks() { # FILE AGENT
  local file=$1 agent=$2 start tmp
  # Session naming off: the user names Rex sessions themselves.
  start="/bin/sh -c 'rex __internal session-start --agent $agent --feature-session-naming=false 2>/dev/null || true'"
  mkdir -p "$(dirname "$file")"
  [ -s "$file" ] || echo '{}' > "$file"
  if ! jq -e 'type == "object"' "$file" >/dev/null 2>&1; then
    echo "install-agent-config: skipping $file, it isn't a JSON object" >&2
    return
  fi
  local filter='
    def has_cmd($event; $cmd): any((.hooks[$event] // [])[]; any(.hooks[]?; .command == $cmd));
    def other_start($cmd): .command != $cmd and (.command | contains("rex __internal session-start"));
    def drop_other_starts($cmd):
      .hooks.SessionStart = [(.hooks.SessionStart // [])[] | select(any(.hooks[]?; other_start($cmd)) | not)];
    def ensure($event; $cmd):
      if has_cmd($event; $cmd) then .
      else .hooks[$event] = (.hooks[$event] // []) + [{hooks: [{type: "command", command: $cmd, timeout: 5}]}]
      end;'
  if jq -e --arg start "$start" --arg notify "$notify" \
      "$filter"' has_cmd("SessionStart"; $start) and has_cmd("Stop"; $notify)
        and (any((.hooks.SessionStart // [])[]; any(.hooks[]?; other_start($start))) | not)' "$file" >/dev/null; then
    return
  fi
  tmp=$(mktemp)
  jq --arg start "$start" --arg notify "$notify" \
    "$filter"' drop_other_starts($start) | ensure("SessionStart"; $start) | ensure("Stop"; $notify)' "$file" > "$tmp"
  cat "$tmp" > "$file"
  rm -f "$tmp"
  echo "install-agent-config: updated Rex hooks in $file"
}

add_block() { # FILE
  local file=$1 tmp
  local begin='<!-- rex-names: managed by home-manager -->' end='<!-- /rex-names -->'
  mkdir -p "$(dirname "$file")"
  touch "$file"
  # The file without the old block or trailing blank lines, then the block.
  local rest
  rest=$(awk -v b="$begin" -v e="$end" '
    $0 == b { skip = 1; next }
    skip { if ($0 == e) skip = 0; next }
    NF { for (; blanks > 0; blanks--) print ""; print; next }
    { blanks++ }' "$file")
  tmp=$(mktemp)
  {
    [ -z "$rest" ] || printf '%s\n\n' "$rest"
    echo "$begin"
    cat "$names_file"
    echo "$end"
  } > "$tmp"
  if cmp -s "$tmp" "$file"; then rm -f "$tmp"; return; fi
  cat "$tmp" > "$file"
  rm -f "$tmp"
  echo "install-agent-config: updated the Rex names block in $file"
}

add_hooks "$HOME/.claude/settings.json" claude
add_hooks "$HOME/.codex/hooks.json" codex
add_block "$HOME/.claude/CLAUDE.md"
add_block "$HOME/.codex/AGENTS.md"
