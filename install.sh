#!/usr/bin/env bash
# Linux install: Claude Code skill + `claude-export` symlink in ~/.local/bin, both pointing at this clone.
#   ./install.sh           install
#   ./install.sh --check   verify only
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script="$root/export-claude-session.sh"
skill_dest="$HOME/.claude/skills/claude-export/SKILL.md"
link="$HOME/.local/bin/claude-export"
expected=$(sed "s|{{SCRIPT_PATH}}|$script|g" "$root/skill/claude-export/SKILL.linux.md")

if [ "${1:-}" = "--check" ]; then
    ok=0
    [ -f "$skill_dest" ] && [ "$(cat "$skill_dest")" = "$expected" ] && echo "[ok] $skill_dest" || { echo "out of date or missing: $skill_dest" >&2; ok=1; }
    [ "$(readlink "$link" 2>/dev/null)" = "$script" ] && echo "[ok] $link" || { echo "out of date or missing: $link" >&2; ok=1; }
    exit "$ok"
fi

chmod +x "$script"
mkdir -p "$(dirname "$skill_dest")" "$(dirname "$link")"
printf '%s\n' "$expected" > "$skill_dest"; echo "[ok] $skill_dest"
ln -sfn "$script" "$link"; echo "[ok] $link"
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) echo "warning: ~/.local/bin is not on PATH" >&2 ;; esac
command -v uvx >/dev/null || [ -x "$HOME/.local/bin/uvx" ] || echo "warning: uvx not found (https://docs.astral.sh/uv/)" >&2
echo "Done. Use '/claude-export' in Claude Code, or '!claude-export'."
