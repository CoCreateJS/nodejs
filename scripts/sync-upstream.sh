#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM_URL="${NODEJS_UPSTREAM_URL:-https://github.com/nodejs/node.git}"

if ! git -C "$ROOT" remote get-url upstream >/dev/null 2>&1; then
  git -C "$ROOT" remote add upstream "$UPSTREAM_URL"
elif [[ "$(git -C "$ROOT" remote get-url upstream)" != "$UPSTREAM_URL" ]]; then
  echo "The upstream remote does not point to $UPSTREAM_URL" >&2
  exit 1
fi

git -C "$ROOT" fetch upstream main --tags
git -C "$ROOT" fetch origin nodejs

if ! git -C "$ROOT" merge-base --is-ancestor origin/nodejs upstream/main; then
  echo "origin/nodejs is not an ancestor of upstream/main; refusing a non-fast-forward sync." >&2
  exit 1
fi

# The server rejects this push if nodejs moved incompatibly after the fetch.
git -C "$ROOT" push origin upstream/main:refs/heads/nodejs
