#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ ! -d "$HOME/.oh-my-zsh" ]; then
  sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
fi

ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
mkdir -p "$ZSH_CUSTOM/themes"

if [ ! -d "$ZSH_CUSTOM/themes/powerlevel10k" ]; then
  git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$ZSH_CUSTOM/themes/powerlevel10k"
fi

ln -sf "$DOTFILES_DIR/.zshrc" "$HOME/.zshrc"
ln -sf "$DOTFILES_DIR/.p10k.zsh" "$HOME/.p10k.zsh"

# --- Claude Code fallback API key (claude/claude-fallback.zsh, claude/claude-wrapper.sh)
# Everything here is per-user: no file in the container's repo changes.

# Claude Code CLI, for `claude`, `claude-api` and the wrapper. Skipped when the repo's
# own devcontainer setup already installed it; a failed download does not abort.
if ! command -v claude > /dev/null && [ ! -x "$HOME/.local/bin/claude" ]; then
  curl -fsSL https://claude.ai/install.sh | bash \
    || echo "dotfiles: Claude Code CLI install failed; run https://claude.ai/install.sh by hand" >&2
fi

mkdir -p "$HOME/.local/bin"
ln -sf "$DOTFILES_DIR/claude/claude-wrapper.sh" "$HOME/.local/bin/claude-wrapper"

# Node to edit JSON settings with: node on PATH, else the one VS Code's server ships
# (always there in a VS Code dev container, unlike python3 or jq).
find_node() {
  command -v node && return 0
  local n
  for n in "$HOME"/.vscode-server/bin/*/node "$HOME"/.vscode-server/cli/servers/*/server/node; do
    [ -x "$n" ] && { echo "$n"; return 0; }
  done
  return 1
}

# Merge one JSON edit into a settings file; skip (with a note) rather than clobber a
# file that does not parse (e.g. JSON with comments).
#   $1 = settings file, $2 = mode: wrapper | deny
merge_json_setting() {
  local node
  node="$(find_node)" || { echo "dotfiles: no node, skipped $1" >&2; return 0; }
  "$node" - "$1" "$2" "$HOME/.local/bin/claude-wrapper" <<'JS' || true
const fs = require("fs"), path = require("path");
const [file, mode, wrapper] = process.argv.slice(-3);
let data = {};
try {
  const text = fs.readFileSync(file, "utf8");
  if (text.trim()) data = JSON.parse(text);
} catch (e) {
  // A missing file is created: the machine settings file exists only once something
  // wrote a setting there (e.g. a devcontainer.json with customizations.vscode.settings).
  if (e.code !== "ENOENT") {
    console.error(`dotfiles: ${file} is not plain JSON, skipped`);
    process.exit(0);
  }
}
if (mode === "wrapper") {
  // A repo that sets its own wrapper (devcontainer.json) keeps it.
  if ("claudeCode.claudeProcessWrapper" in data) process.exit(0);
  data["claudeCode.claudeProcessWrapper"] = wrapper;
} else {
  // Keep Claude sessions from opening the stored key with the Read tool.
  data.permissions ??= {};
  data.permissions.deny ??= [];
  const rule = "Read(~/.claude/fallback-api-key)";
  if (data.permissions.deny.includes(rule)) process.exit(0);
  data.permissions.deny.push(rule);
}
fs.mkdirSync(path.dirname(file), { recursive: true });
fs.writeFileSync(file + ".dotfiles-tmp", JSON.stringify(data, null, 2) + "\n");
fs.renameSync(file + ".dotfiles-tmp", file);
console.log(`dotfiles: updated ${file} (${mode})`);
JS
}

# claudeCode.claudeProcessWrapper is machine-scoped: it must be set in the container's
# remote machine settings, which VS Code writes before dotfiles are installed.
# Only in VS Code dev containers (not Codespaces' ~/.vscode-remote or plain shells).
if [ -d "$HOME/.vscode-server" ]; then
  merge_json_setting "$HOME/.vscode-server/data/Machine/settings.json" wrapper
fi
merge_json_setting "$HOME/.claude/settings.json" deny
