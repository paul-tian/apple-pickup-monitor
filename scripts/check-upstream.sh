#!/bin/bash
# Read-only review aid. Never modify the pin or lockfile during builds.
set -euo pipefail
cd "$(dirname "$0")/.."
pin="$(sed -n 's/^apw-core = .*rev = "\([a-f0-9]*\)".*/\1/p' Cargo.toml)"
[[ "$pin" =~ ^[a-f0-9]{40}$ ]] || { echo 'Cannot read apw-core revision.' >&2; exit 1; }
repo=https://github.com/ENCHIGO/apple-pickup-watcher
head="$(git ls-remote --exit-code "$repo.git" HEAD | cut -f1)"
if [[ "$pin" == "$head" ]]; then
  echo "Pinned revision matches upstream HEAD ($pin)."
else
  echo "Review upstream changes at $repo/compare/$pin...$head"
fi
