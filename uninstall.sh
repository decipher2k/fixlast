#!/usr/bin/env bash
set -euo pipefail

prefix="${PREFIX:-$HOME/.local}"

rm -f "$prefix/bin/fixlast"
rm -f "$prefix/share/fixlast/bash.sh" "$prefix/share/fixlast/zsh.zsh" "$prefix/share/fixlast/fish.fish"
rmdir "$prefix/share/fixlast" 2>/dev/null || true

cat <<'EOF'
Removed installed fixlast files.

Please remove the source line from ~/.bashrc, ~/.zshrc, or
~/.config/fish/config.fish manually.
Local logs remain under:
  ${XDG_STATE_HOME:-$HOME/.local/state}/fixlast

To delete logs before uninstalling, run:
  fixlast clean --logs
EOF
