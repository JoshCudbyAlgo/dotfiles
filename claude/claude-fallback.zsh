# Claude Code fallback API key helpers, for any dev container (sourced from .zshrc).
#
# The key comes from $CLAUDE_FALLBACK_API_KEY when a repo's devcontainer.json passes it
# in, else from ~/.claude/fallback-api-key (`claude-fallback set-key`). The key never
# lives in this repo: it is public.

_claude_fallback_key_file="$HOME/.claude/fallback-api-key"

# Print the fallback key, or fail quietly when there is none.
_claude_fallback_key() {
  if [ -n "${CLAUDE_FALLBACK_API_KEY:-}" ]; then
    printf '%s' "$CLAUDE_FALLBACK_API_KEY"
  elif [ -s "$_claude_fallback_key_file" ]; then
    tr -d '[:space:]' < "$_claude_fallback_key_file"
  else
    return 1
  fi
}

_claude_fallback_missing() {
  echo "no fallback API key: run \`claude-fallback set-key\` (or pass CLAUDE_FALLBACK_API_KEY into the container)" >&2
}

# `claude-api`: run Claude Code on the fallback API key (pay-as-you-go) for this
# invocation only, e.g. once the subscription's 5-hour/weekly allowance runs out.
claude-api() {
  local key
  key="$(_claude_fallback_key)" || { _claude_fallback_missing; return 1; }
  ANTHROPIC_API_KEY="$key" claude "$@"
}

# `claude-fallback on|off|status|set-key|forget-key`: switch NEW VS Code panel sessions
# to the fallback API key and back (read by claude-wrapper.sh), and store the key.
# Open sessions keep theirs.
claude-fallback() {
  local flag="$HOME/.claude/use-fallback-api-key" key
  case "${1:-status}" in
    on)
      _claude_fallback_key > /dev/null || { _claude_fallback_missing; return 1; }
      touch "$flag" && echo "fallback API key ON for new panel sessions (billed to the API)" ;;
    off) rm -f "$flag" && echo "fallback API key OFF: new panel sessions use the subscription" ;;
    status)
      [ -e "$flag" ] && echo "fallback API key: ON" || echo "fallback API key: OFF"
      if [ -n "${CLAUDE_FALLBACK_API_KEY:-}" ]; then echo "key source: \$CLAUDE_FALLBACK_API_KEY"
      elif [ -s "$_claude_fallback_key_file" ]; then echo "key source: $_claude_fallback_key_file"
      else echo "key source: none"; fi ;;
    set-key)
      # Read silently so the key stays out of the terminal and the shell history.
      printf 'Paste the fallback API key (input hidden): ' >&2
      read -rs key; echo >&2
      [ -n "$key" ] || { echo "empty key: nothing stored" >&2; return 1; }
      mkdir -p "${_claude_fallback_key_file:h}"
      (umask 077 && printf '%s\n' "$key" > "$_claude_fallback_key_file") \
        && chmod 600 "$_claude_fallback_key_file" \
        && echo "stored in $_claude_fallback_key_file" ;;
    forget-key) rm -f "$_claude_fallback_key_file" && echo "removed $_claude_fallback_key_file" ;;
    *) echo "usage: claude-fallback on|off|status|set-key|forget-key" >&2; return 2 ;;
  esac
}
