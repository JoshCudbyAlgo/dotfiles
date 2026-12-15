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

# Merge one JSON edit into a settings file; skip (with a note) rather than clobber a
# file that does not parse (e.g. JSON with comments).
#   $1 = settings file, $2 = mode: wrapper | deny
merge_json_setting() {
  command -v python3 > /dev/null || { echo "dotfiles: no python3, skipped $1" >&2; return 0; }
  python3 - "$1" "$2" "$HOME/.local/bin/claude-wrapper" <<'PY' || true
import json, os, sys
path, mode, wrapper = sys.argv[1:4]
try:
    with open(path) as f:
        text = f.read()
    data = json.loads(text) if text.strip() else {}
except FileNotFoundError:
    # The machine settings file exists only once something wrote a setting there,
    # e.g. a devcontainer.json with customizations.vscode.settings: create it.
    data = {}
except ValueError:
    print(f"dotfiles: {path} is not plain JSON, skipped", file=sys.stderr)
    sys.exit(0)
if mode == "wrapper":
    # A repo that sets its own wrapper (devcontainer.json) keeps it.
    if "claudeCode.claudeProcessWrapper" in data:
        sys.exit(0)
    data["claudeCode.claudeProcessWrapper"] = wrapper
else:
    # Keep Claude sessions from opening the stored key with the Read tool.
    deny = data.setdefault("permissions", {}).setdefault("deny", [])
    rule = "Read(~/.claude/fallback-api-key)"
    if rule in deny:
        sys.exit(0)
    deny.append(rule)
os.makedirs(os.path.dirname(path), exist_ok=True)
tmp = path + ".dotfiles-tmp"
with open(tmp, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
os.replace(tmp, path)
print(f"dotfiles: updated {path} ({mode})")
PY
}

# claudeCode.claudeProcessWrapper is machine-scoped: it must be set in the container's
# remote machine settings, which VS Code writes before dotfiles are installed.
# Only in VS Code dev containers (not Codespaces' ~/.vscode-remote or plain shells).
if [ -d "$HOME/.vscode-server" ]; then
  merge_json_setting "$HOME/.vscode-server/data/Machine/settings.json" wrapper
fi
merge_json_setting "$HOME/.claude/settings.json" deny
