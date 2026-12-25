#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
/usr/bin/ruby "$DIR/scripts/preflight.rb"
if [[ "${1:-}" == --check ]]; then exit 0; fi
if [[ $# -ne 0 ]]; then echo "Usage: ./rebuild.sh [--check]" >&2; exit 2; fi

# Build without activation, then check again in case the installed set changed.
nix build --no-write-lock-file --no-link "$DIR#darwinConfigurations.mac.system"
/usr/bin/ruby "$DIR/scripts/recovery.rb" backup
/usr/bin/ruby "$DIR/scripts/preflight.rb"
if [[ ! -e "$HOME/.dotfiles" ]]; then ln -s "$DIR" "$HOME/.dotfiles"; fi
exec sudo darwin-rebuild switch --flake "$DIR#mac"
