---
type: epic
title: "`cargo make build` produces an unsigned Zanshin.app for local development"
parent: initiative-zanshin
covers: [R55]
sources:
  - _bmad-output/initiative-zanshin/prd-zanshin/prd-zanshin.md
companions: []
after: []
risk: low
---

# Build Output (WIP)

## Description

> **WIP-rework (2026-05-17):** The original Epic 8 (11 stories: codesign infra, sign/notarize targets, notarytool, Sparkle EdDSA appcast, GitHub Pages hosting, update-check privacy, release orchestration, GitHub Releases automation, reproducibility CI, release-process.md, Homebrew Cask) is **collapsed to a single Story 8.1**. The full release pipeline is deferred to the release phase. PRD § 4.7 deferred-box is authoritative.

Produce an unsigned, unnotarized `.app` for local development as the WIP build output. No codesign, no notarization, no Sparkle, no GitHub Releases, no reproducibility CI.

## Outcome

Ralph gets a runnable `Zanshin.app` from one command on a clean checkout, without any release-grade overhead.

## Requirements

- R1 (parent R55, FR-BO-1): `cargo make build` produces an unsigned, unnotarized `.app` bundle for local development, single command, no manual steps.

## Constraints

- C1 (PRD §4.7): no codesign, notarization, Sparkle, GitHub Releases or reproducibility CI.

## Done when

- `cargo make build` from a clean checkout produces `app/build/macos/Build/Products/Release/Zanshin.app` and the app opens a test repository.

## Boundaries

- The release pipeline (FR-BO-3, FR-BO-4, FR-BO-8, FR-DR-1..6) belongs to the release phase.

## References

- parent — _bmad-output/initiative-zanshin/initiative-zanshin.md
- prd — _bmad-output/initiative-zanshin/prd-zanshin/prd-zanshin.md, §4.6 Build Orchestration, §4.7
