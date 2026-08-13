# Material Modifications

This repository is a maintained fork of [MengMengCode/VoCat](https://github.com/MengMengCode/VoCat). It retains the original license and copyright notices.

## 2026-08-13 — BeeSIM eUICC compatibility and fork distribution

- Announce GSMA LPAd terminal capabilities before opening an ISD-R logical channel over both AT+CSIM and PC/SC transports. This allows removable eUICCs such as BeeSIM to expose ES10 profile-management objects after card power-up.
- Preserve compatibility with cards that do not implement the terminal-capability command by treating that announcement as best-effort and continuing with the existing ISD-R selection flow.
- Change the default installer and self-update repository from `MengMengCode/VoCat` to `Bosaidonio/VoCat` so binaries published by this fork remain on the fork's release channel.

The eUICC change does not remove or disable licensing, geographic, SIM/eSIM eligibility, device-count, authorization-expiration, integrity, or other anti-abuse controls.

## 2026-08-14 — Fork synchronization governance

- Add repository-level maintenance instructions that require non-destructive, reviewable upstream synchronization while deriving protected fork behavior dynamically from Git history, tests, and this modification ledger.
- Add the reusable `sync-fork-upstream` repository skill with divergence analysis, temporary merge simulation, semantic review guidance, validation gates, and tag-collision safeguards.
