# VoiceUp — Master execution roadmap
Updated: 2026-12-17

## Working agreement
This file is the shared handoff ledger for all agents. Read this file, FEATURE-MAP.md and relevant code before changing anything. Do not repeat a full repository scan for each task. Inspect git status and recent commits; preserve existing work. Work on one task at a time, use small diffs, run relevant tests, and update the ledger with commit, evidence, remaining work and next action. Never mark a feature done based solely on documentation or a test filename. Never commit credentials, signing keys or personal data. Use feature branches for implementation and review before merging.

## Baseline (structural audit, not runtime verified)
Flutter app, TypeScript backend, Firebase integration, LiveKit dependency, remote gift assets, and backend modules for rooms, social, community, economy, games, VIP, DM, growth and media exist. Backend test files exist; passing status unknown. admin-web contained only .gitkeep at audit time. Existing feature map may be newer than README. Verify current code before implementing.

## Execution queue
| ID | Priority | Task | Status | Acceptance |
|---|---|---|---|---|
| A01 | P0 | Reconcile feature map with code and CI | Next | Evidence paths, missing/partial/verified matrix, baseline build/test results |
| A02 | P0 | Authentication, permissions, abuse controls, secrets audit | Pending audit | Unauthorized actions rejected; no secrets in source; report and regression tests |
| A03 | P0 | Voice rooms reliability and background audio | Verify existing | Real device join/reconnect, seat permissions, audio interruptions, background behavior |
| A04 | P0 | Wallet and purchases | Verify existing | Server receipt verification, idempotency, ledger reconciliation, refunds and replay tests |
| A05 | P0 | Admin web and moderation | Pending audit | Role-based access, reports, bans, audit log, read-only financial views; no arbitrary balance edits |
| A06 | P1 | UI/UX polish and Arabic RTL | Verify existing | Consistent design tokens, responsive layouts, accessibility, screenshot review |
| A07 | P1 | Gift rendering and asset pipeline | Verify existing | SVGA/WebP validation, transparent backgrounds, cache, memory limits, low-end device playback |
| A08 | P1 | VIP, frames, entrances and catalog | Verify existing | Entitlement checks, expiry, previews, graceful fallback |
| A09 | P1 | Social, community, DM, PK and games | Verify existing | Inventory existing features, fix gaps, privacy and abuse tests; separate paid currency from chance-based games pending legal review |
| A10 | P1 | Push notifications and deep links | Verify existing | Delivery and navigation on real devices; consent and preferences |
| A11 | P1 | Performance, observability, backups | Pending audit | Load-test report, latency and crash metrics, restore drill |
| A12 | P2 | Hosts, agencies and monetization operations | Proposed | Approved business rules, legal review, auditable commissions and reconciliation |
| A13 | P2 | Beta and store release | Pending | Device matrix, privacy policy, moderation process, release checklist and signed build |
| A14 | P2 | iOS expansion | Proposed | Platform feasibility, build and device validation |

## Asset direction (proposed, not committed quotas)
Original luxury gifts, progressive VIP 1–12, profile frames, vehicle entrances, room themes. Start with a small high-quality collection before expanding. Keep source files, licenses, preview, dimensions, duration and runtime budget in an asset manifest. Do not reuse third-party assets without verified rights.

## Roles and token budget
ChatGPT: planning, focused review and supported repository edits. Codex: implementation and local build/test tasks. Image generation and Blender: original visual assets. GitHub Actions: automated validation. Owner: business decisions, credentials, publishing and approvals. These are assignments, not autonomous agents already running.
For each Codex task supply only task ID, relevant files, acceptance criteria and required tests. Avoid unrelated refactors and full repository dumps.

## Handoff ledger
- 2026-12-17: roadmap initialized from structural audit. No implementation or runtime validation performed by this commit.
- Next: A01. Record exact commands, outcomes, blockers, commit and next task here.
