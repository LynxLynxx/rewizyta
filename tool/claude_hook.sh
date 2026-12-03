#!/usr/bin/env bash
# Claude Code hooks (wired in .claude/settings.json). Reads the hook JSON on stdin.
#
#   claude_hook.sh edit   PostToolUse on Edit|Write: formats the edited Dart file
#                         and remembers its package for the stop check.
#   claude_hook.sh stop   Stop: analyzes the packages edited this turn and runs
#                         the layering audit. Exit 2 sends the findings back to
#                         Claude, which then has to fix them before finishing.
#
# Analysis runs at stop, not per edit: a single-file `dart analyze` takes ~20 s.
# Needs jq and dart; without either the hook does nothing.
set -uo pipefail
command -v jq >/dev/null 2>&1 && command -v dart >/dev/null 2>&1 || exit 0

input=$(cat)
session=$(jq -r '.session_id // "nosession"' <<<"$input")
touched="${TMPDIR:-/tmp}/rewizyta-claude-$session.pkgs"

# Nearest ancestor directory of $1 that holds file $2.
up_to() {
  local dir="$1"
  while [ "$dir" != "/" ]; do
    [ -e "$dir/$2" ] && { echo "$dir"; return 0; }
    dir=$(dirname "$dir")
  done
  return 1
}

case "${1:-}" in
  edit)
    file=$(jq -r '.tool_input.file_path // empty' <<<"$input")
    case "$file" in
      *.g.dart | *.drift.dart | */generated/* | */.dart_tool/* | */build/*) exit 0 ;;
      # The Jaspr site does not resolve on Dart 3.14 (see CLAUDE.md); format only.
      */apps/website/*.dart) dart format "$file" >/dev/null 2>&1; exit 0 ;;
      *.dart) ;;
      *) exit 0 ;;
    esac
    [ -f "$file" ] || exit 0
    dart format "$file" >/dev/null 2>&1
    pkg=$(up_to "$(dirname "$file")" pubspec.yaml) && echo "$pkg" >>"$touched"
    exit 0
    ;;
  stop)
    # Already blocked once this turn: let Claude stop instead of looping.
    [ "$(jq -r '.stop_hook_active // false' <<<"$input")" = "true" ] && exit 0
    [ -s "$touched" ] || exit 0
    pkgs=()
    while IFS= read -r pkg; do
      [ -d "$pkg" ] && pkgs+=("$pkg")
    done < <(sort -u "$touched")
    [ ${#pkgs[@]} -gt 0 ] || { rm -f "$touched"; exit 0; }
    status=0
    out=""
    # No `pub get` yet (a fresh worktree): nothing meaningful to analyze.
    # One invocation for all packages: the analyzer's start-up is most of the cost.
    if up_to "${pkgs[0]}" .dart_tool/package_config.json >/dev/null &&
      ! res=$(dart analyze --fatal-infos "${pkgs[@]}" 2>&1); then
      out+="dart analyze --fatal-infos failed:"$'\n'"$res"$'\n'
      out+="(Errors about missing *.g.dart, *.drift.dart or generated/ files: run melos run gen && melos run l10n.)"$'\n'
      status=2
    fi
    root=$(up_to "${pkgs[0]}" tool/check_layering.sh) &&
      if ! res=$(bash "$root/tool/check_layering.sh" 2>&1); then
        out+="$res"$'\n'
        status=2
      fi
    # The list survives a failed or timed-out run, so the next turn checks again.
    [ $status -eq 0 ] && rm -f "$touched" || echo "$out" >&2
    exit $status
    ;;
esac
exit 0
