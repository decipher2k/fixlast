#!/usr/bin/env bash
set -euo pipefail

prefix="${PREFIX:-$HOME/.local}"
bindir="$prefix/bin"
sharedir="$prefix/share/fixlast"

mkdir -p "$bindir" "$sharedir"
cp bin/fixlast "$bindir/fixlast"
cp share/fixlast/bash.sh "$sharedir/bash.sh"
cp share/fixlast/zsh.zsh "$sharedir/zsh.zsh"
cp share/fixlast/fish.fish "$sharedir/fish.fish"
chmod 755 "$bindir/fixlast"
chmod 644 "$sharedir/bash.sh" "$sharedir/zsh.zsh" "$sharedir/fish.fish"

cat <<EOF
Installed fixlast to:
  $bindir/fixlast
  $sharedir/bash.sh
  $sharedir/zsh.zsh
  $sharedir/fish.fish

Add one of these lines near the top of your shell rc file:

Bash (~/.bashrc):
  [ -r "$sharedir/bash.sh" ] && . "$sharedir/bash.sh"

Zsh (~/.zshrc):
  [ -r "$sharedir/zsh.zsh" ] && . "$sharedir/zsh.zsh"

Fish (~/.config/fish/config.fish):
  test -r "$sharedir/fish.fish"; and source "$sharedir/fish.fish"

Putting the line near the top avoids running the rest of the rc file twice
when fixlast starts the shell under script(1).

Then open a new shell and run:
  fixlast doctor
EOF
