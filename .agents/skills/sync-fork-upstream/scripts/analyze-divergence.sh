#!/usr/bin/env bash
set -euo pipefail

if ! repository_root="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  echo "ERROR: run this script inside a Git repository" >&2
  exit 2
fi
cd "$repository_root"

default_remote_ref() {
  local remote_name="$1"
  local symbolic_ref
  symbolic_ref="$(git symbolic-ref --quiet --short "refs/remotes/${remote_name}/HEAD" 2>/dev/null || true)"
  if [[ -n "$symbolic_ref" ]]; then
    printf '%s\n' "$symbolic_ref"
    return
  fi
  local branch_name
  for branch_name in main master; do
    if git rev-parse --verify --quiet "refs/remotes/${remote_name}/${branch_name}" >/dev/null; then
      printf '%s/%s\n' "$remote_name" "$branch_name"
      return
    fi
  done
  echo "ERROR: cannot determine the default branch for remote ${remote_name}" >&2
  exit 2
}

fork_ref="${1:-$(default_remote_ref origin)}"
upstream_ref="${2:-$(default_remote_ref upstream)}"

git rev-parse --verify "$fork_ref^{commit}" >/dev/null
git rev-parse --verify "$upstream_ref^{commit}" >/dev/null
merge_base="$(git merge-base "$fork_ref" "$upstream_ref")"

audit_dir="$(mktemp -d "${TMPDIR:-/tmp}/sync-fork-audit.XXXXXX")"
case "$(basename "$audit_dir")" in sync-fork-audit.*) ;; *) exit 2 ;; esac
cleanup() {
  find "$audit_dir" -type f -delete 2>/dev/null || true
  rmdir "$audit_dir" 2>/dev/null || true
}
trap cleanup EXIT

git diff --name-only "$merge_base".."$fork_ref" | LC_ALL=C sort -u >"$audit_dir/fork-paths"
git diff --name-only "$merge_base".."$upstream_ref" | LC_ALL=C sort -u >"$audit_dir/upstream-paths"
comm -12 "$audit_dir/fork-paths" "$audit_dir/upstream-paths" >"$audit_dir/overlap-paths"

read -r fork_count upstream_count < <(git rev-list --left-right --count "$fork_ref"..."$upstream_ref")

printf 'Repository: %s\n' "$repository_root"
printf 'Fork ref: %s (%s)\n' "$fork_ref" "$(git rev-parse --short "$fork_ref")"
printf 'Upstream ref: %s (%s)\n' "$upstream_ref" "$(git rev-parse --short "$upstream_ref")"
printf 'Merge base: %s\n' "$merge_base"
printf 'Fork-only commits: %s\n' "$fork_count"
printf 'Upstream-only commits: %s\n' "$upstream_count"

printf '\nFork-only commit subjects:\n'
git log --no-merges --format='  %h %s' "$upstream_ref".."$fork_ref" || true
printf '\nUpstream-only commit subjects:\n'
git log --no-merges --format='  %h %s' "$fork_ref".."$upstream_ref" || true

printf '\nOverlapping paths:\n'
if [[ -s "$audit_dir/overlap-paths" ]]; then
  sed 's/^/  /' "$audit_dir/overlap-paths"
else
  printf '  (none)\n'
fi

printf '\nHigh-risk upstream paths:\n'
if ! grep -E '(^|/)(\.github/workflows|Dockerfile|docker-compose[^/]*|go\.(mod|sum)|package(-lock)?\.json|.*auth[^/]*|.*security[^/]*|.*migrations?[^/]*|.*install[^/]*|.*update[^/]*|.*release[^/]*)($|/)' "$audit_dir/upstream-paths" | sed 's/^/  /'; then
  printf '  (none matched the generic risk patterns)\n'
fi

printf '\nUpstream-deleted tests or modification ledgers:\n'
if ! git diff --diff-filter=D --name-only "$merge_base".."$upstream_ref" | grep -E '(^|/)(.*_test\.[^/]+|tests?/|MODIFICATIONS\.md$|CHANGELOG[^/]*$)' | sed 's/^/  /'; then
  printf '  (none)\n'
fi

if [[ -n "$(git status --porcelain)" ]]; then
  printf '\nWARNING: the current worktree is not clean.\n'
fi
