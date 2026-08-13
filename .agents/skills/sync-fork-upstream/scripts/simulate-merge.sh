#!/usr/bin/env bash
set -euo pipefail

if ! repository_root="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  echo "ERROR: run this script inside a Git repository" >&2
  exit 2
fi
cd "$repository_root"

upstream_ref="${1:-upstream/master}"
base_ref="${2:-HEAD}"
git rev-parse --verify "$upstream_ref^{commit}" >/dev/null
git rev-parse --verify "$base_ref^{commit}" >/dev/null

review_dir="$(mktemp -d "${TMPDIR:-/tmp}/sync-fork-merge.XXXXXX")"
case "$(basename "$review_dir")" in sync-fork-merge.*) ;; *) exit 2 ;; esac
cleanup() {
  git worktree remove --force "$review_dir" >/dev/null 2>&1 || true
  git worktree prune >/dev/null 2>&1 || true
  if [[ -d "$review_dir" ]]; then
    find "$review_dir" -depth -delete 2>/dev/null || true
  fi
}
trap cleanup EXIT

git worktree add --detach "$review_dir" "$base_ref" >/dev/null
if ! git -C "$review_dir" merge --no-commit --no-ff "$upstream_ref"; then
  printf '\nMerge simulation found conflicts:\n' >&2
  git -C "$review_dir" diff --name-only --diff-filter=U | sed 's/^/  /' >&2
  exit 1
fi

git -C "$review_dir" diff --cached --check
printf 'Merge simulation succeeded: %s + %s\n' "$base_ref" "$upstream_ref"
printf 'Changed paths in the simulated result:\n'
git -C "$review_dir" diff --cached --name-status | sed 's/^/  /'
