# VoCat Repository Instructions

## Fork identity

- Treat `Bosaidonio/VoCat` as the fork and `MengMengCode/VoCat` as upstream.
- Keep `origin` pointed at the fork and `upstream` pointed at the source repository.
- Never force-push, reset, or destructively synchronize the fork's default branch.
- Fetch upstream branches with `--no-tags` by default. Fork and upstream release tags may share names while referring to different commits.

## Fork modification contract

- Read `MODIFICATIONS.md` before reviewing or integrating upstream changes.
- Discover current fork-only commits, changed paths, tests, and behavior from the current merge base. Do not rely on a hardcoded list of historical patches.
- Treat behavior documented in `MODIFICATIONS.md` and covered by fork-owned tests as intentional.
- Preserve intended behavior, not a byte-for-byte implementation. An equivalent or better upstream implementation may replace fork code when tests and documentation are updated accordingly.
- Add or update tests and `MODIFICATIONS.md` whenever a fork-specific behavior is added, removed, or superseded upstream.

## Upstream synchronization

- Use `$sync-fork-upstream` for upstream comparisons and synchronization work.
- Perform synchronization on a dedicated `codex/sync-upstream-*` branch and through a pull request.
- Prefer a non-fast-forward merge of the upstream default branch. Do not rebase already published fork history.
- Review upstream-only commits, fork-only commits, changed paths, overlapping paths, dependency changes, workflows, installers, update channels, authentication, storage migrations, modem/eUICC access, and network security code.
- Resolve conflicts semantically. Never accept all of `ours` or `theirs` without reviewing the affected behavior and tests.
- Stop before pushing, merging a pull request, tagging, or publishing unless the user authorized that external change.

## Validation for upstream synchronization

- Build the embedded web UI with `npm ci --no-audit --no-fund` and `npm run build` in `web/`.
- Run `go test ./... -count=1` and `go vet ./...` after the web build.
- Run `git diff --check` and syntax-check changed shell scripts.
- Cross-compile every Linux target defined by `.github/workflows/release.yml` when release or platform-sensitive code changes.
- Require real supported-modem regression testing before release when changes affect modem discovery, SIM/eUICC, IKE, IMS, WiFi Calling, routing, proxying, or hardware access.
- Require the repository's GitHub Actions checks to pass before merging.

## Publishing

- Create release tags only from the tested fork default branch after its synchronization pull request is merged.
- Never overwrite an existing fork tag with an upstream tag of the same name.
- Verify Release assets, checksums, and the public multi-architecture GHCR manifest after publishing.

## Code Review Rules

- Flag any upstream synchronization that silently removes fork-documented behavior or its regression coverage.
- Flag changes that redirect installers, self-updates, Releases, or container images away from the fork unless explicitly requested.
- Flag new credential handling, remote downloads, privileged commands, device identifiers, or network-policy behavior for focused security review.
