#!/usr/bin/env bash
# hindcode remote bootstrap.
#
#   curl -fsSL https://raw.githubusercontent.com/tcsenpai/hindcode/main/bootstrap.sh | bash
#
# Clones (or updates) hindcode into a cache dir, then runs install.sh.
# Pass extra args through to install.sh:
#   curl -fsSL .../bootstrap.sh | bash -s -- --dry-run

set -euo pipefail

REPO="https://github.com/tcsenpai/hindcode.git"
CACHE="${HINDCODE_CACHE:-$HOME/.cache/hindcode}"

command -v git >/dev/null 2>&1 || { echo "hindcode: git is required" >&2; exit 1; }

if [ -d "$CACHE/.git" ]; then
  echo "==> updating $CACHE"
  git -C "$CACHE" pull --ff-only --quiet || echo "hindcode: pull failed, using existing checkout"
else
  echo "==> cloning hindcode into $CACHE"
  mkdir -p "$(dirname "$CACHE")"
  git clone --depth 1 --quiet "$REPO" "$CACHE"
fi

echo "==> running installer"
exec bash "$CACHE/install.sh" "$@"
