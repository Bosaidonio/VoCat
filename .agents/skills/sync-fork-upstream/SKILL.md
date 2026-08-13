---
name: sync-fork-upstream
description: Audit and synchronize a Git fork with its upstream repository using merge-base analysis, semantic overlap review, temporary merge simulation, repository tests, pull requests, and release gates. Use when asked to fetch, compare, review, merge, or sync upstream changes into a maintained fork. Do not use for ordinary branches within one repository.
---

# Sync Fork Upstream

Safely integrate upstream history without assuming the fork's current implementation must remain unchanged. Preserve documented behavior and regression coverage while allowing upstream equivalents to supersede local code.

## Select the operation

- For comparison, review, or audit requests, perform discovery and validation without creating commits, pushing, merging pull requests, or tagging.
- For an explicitly requested synchronization, use a dedicated branch, validate the result, push it, open a pull request, and merge only within the user's authorization.
- Never treat a hosted "discard commits" or force-sync action as a normal fork update.

## Prepare the repository

1. Read every active `AGENTS.md` and the repository's modification ledger, such as `MODIFICATIONS.md`.
2. Confirm the worktree is clean or separate unrelated user changes before proceeding.
3. Identify the fork remote, upstream remote, and their default branches. Do not guess an upstream URL when repository metadata and user context cannot establish it.
4. Fetch upstream branches. Avoid importing tags by default because fork and upstream tags can have the same name but different targets.
5. Run `scripts/analyze-divergence.sh [fork-ref] [upstream-ref]` from the repository root.

## Review the divergence

1. Read `references/review-checklist.md` completely.
2. Inspect upstream-only and fork-only commits from the merge base.
3. Review overlapping paths first, then all high-risk paths reported by the analysis script.
4. Use the modification ledger and tests to identify intended fork behavior dynamically. Do not maintain a static list of protected code lines, files, hashes, or byte sequences.
5. Allow upstream code to replace fork code only when it supplies equivalent or better behavior and the tests and modification ledger are updated.
6. Treat unsigned commits as a review signal, not automatic evidence of malicious code.

## Simulate before integrating

Run `scripts/simulate-merge.sh [upstream-ref] [base-ref]`. The script creates and removes an isolated temporary worktree, attempts a non-fast-forward merge without committing, reports conflicts, and checks the resulting diff.

If simulation conflicts, inspect each conflict semantically. Never resolve all conflicts using only `ours` or only `theirs`.

## Integrate an authorized synchronization

1. Update the fork default branch with a fast-forward-only pull.
2. Create a `codex/sync-upstream-YYYYMMDD` branch.
3. Commit any maintenance-rule or test updates separately from the upstream merge.
4. Merge the upstream default branch with `--no-ff` so provenance remains visible.
5. Update tests and the modification ledger when an upstream implementation supersedes fork code.

## Validate

Derive validation commands from repository instructions and CI workflows. At minimum:

- Build generated or embedded assets required by compilation.
- Run the complete test suite and static checks.
- Run fork-specific regression tests.
- Run `git diff --check`.
- Validate changed scripts.
- Build every release target affected by platform-sensitive changes.
- Require hardware or integration regression testing when repository instructions call for it.

Keep build artifacts and temporary dependencies out of the commit unless the repository intentionally tracks them.

## Publish and report

1. Stage only the intended maintenance and merge changes.
2. Push the synchronization branch and open a pull request describing upstream commits, fork behavior, risk areas, conflicts, and validation.
3. Require CI success before merging.
4. Do not tag or publish a release unless explicitly requested and all release gates pass.
5. Report the merge base, upstream head, fork head, overlapping paths, semantic decisions, test results, hardware tests still required, PR URL, and final merge commit.
