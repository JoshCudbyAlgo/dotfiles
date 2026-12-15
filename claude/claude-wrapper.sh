#!/usr/bin/env bash
# Starts the Claude Code process behind the VS Code extension panel
# (claudeCode.claudeProcessWrapper; install.sh links this to ~/.local/bin/claude-wrapper
# and points the setting at it).
#
# While the switch file exists (`claude-fallback on`), new panel sessions use the
# fallback API key and are billed to the API; otherwise this only passes through and
# sessions use the subscription. Key: $CLAUDE_FALLBACK_API_KEY, else
# ~/.claude/fallback-api-key.
if [[ -e "$HOME/.claude/use-fallback-api-key" ]]; then
  if [[ -n "${CLAUDE_FALLBACK_API_KEY:-}" ]]; then
    export ANTHROPIC_API_KEY="$CLAUDE_FALLBACK_API_KEY"
  elif [[ -s "$HOME/.claude/fallback-api-key" ]]; then
    ANTHROPIC_API_KEY="$(tr -d '[:space:]' < "$HOME/.claude/fallback-api-key")"
    export ANTHROPIC_API_KEY
  fi
fi

# The extension passes the bundled Claude Code as the first argument when it has one;
# otherwise use the claude on PATH (the extension's PATH may lack ~/.local/bin).
if [[ $# -gt 0 && -x "$1" ]]; then
  exec "$@"
fi
if command -v claude > /dev/null; then
  exec claude "$@"
fi
exec "$HOME/.local/bin/claude" "$@"
