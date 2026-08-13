# Fork synchronization review checklist

## History and provenance

- Confirm fork and upstream URLs and default branches.
- Record the merge base and both head commits.
- Review every upstream-only commit subject and author.
- Inspect unsigned or unexpected-author commits more closely; do not treat signature status alone as a verdict.
- Preserve fork tags when upstream uses an identical tag name for a different commit.

## Change boundaries

- Compare fork-only, upstream-only, and overlapping paths.
- Read overlapping diffs semantically rather than choosing one side wholesale.
- Check whether upstream independently implemented behavior recorded in the fork modification ledger.
- Allow equivalent upstream implementations to replace fork code only with updated tests and documentation.

## High-risk surfaces

- CI workflows, release automation, dependency manifests, lockfiles, installers, self-updaters, and container definitions.
- Authentication, authorization, credentials, cryptography, device identifiers, audit logging, and data export.
- Database schemas, migrations, persistent configuration, and destructive file operations.
- Network routing, proxies, TLS, VPN/IKE/IMS, firewall rules, privileged commands, and remote downloads.
- Hardware discovery, serial commands, modem control, SIM/eUICC APDUs, firmware assumptions, and hotplug behavior.

## Validation

- Build generated or embedded assets before compiling dependent code.
- Run the repository's complete tests and static analysis.
- Run fork-specific regression coverage derived from tests and the modification ledger.
- Validate scripts and cross-platform release builds when affected.
- Use an isolated worktree for merge simulation.
- Require hardware or external integration tests when mocks cannot cover the affected behavior.
- Require CI success before merging and perform release verification only after an authorized release.
