# Changelog

All notable changes to AutoGear are recorded here. Dates are in ISO format. Versions 1.1.2, 1.3.1 and 1.4.0–1.5.0 were developed in the working tree between commits; the [accuracy audit](doc/LIBFOREVERGEAR-ACCURACY-AUDIT-2026-12-30.md) and [remediation plan](doc/FOREVER-16001-REMEDIATION-2026-12-31.md) record their implementation history.

## Unreleased

### Added

- Repository documentation baseline: README with generated header banner and badges, `LICENSE` (MIT), `CHANGELOG.md`, `CONTRIBUTING.md`, `SECURITY.md`, `AGENTS.md`, `STATUS.md`, `docs/` guides (usage, architecture, installation, validation), original documentation artwork in `docs/images/`, GitHub issue/PR templates and a validation workflow.
- `tools/generate_docs_assets.py` producing the original banner and architecture/decision-flow diagrams.
- Runtime bundle builder now includes each addon's `LICENSE` (AutoGear + LibForeverGear bundle: 29 files).

### Changed

- Text files are normalized to LF line endings (`.gitattributes`), and Python/build/capture artifacts (`dist/`, `.local/`, `__pycache__/`, `*.pyc`) are ignored. No runtime behavior changed.

## 1.5.0 - 2026-12-31

### Added

- Explicit per-comparison confidence: `modeled-live` for complete live LibForeverGear comparisons, `comparison` for Pawn or incomplete cases; `CanAutomaticallyAct` gates all Automatic equip and quest actions.
- Per-command and per-comparison automation status in the panel header and `/ag status`; library accuracy reason and builds shown by `/ag status`.
- Opt-in `Evidence.lua` (`/ag evidence capture|item <link>|status|clear`) producing bounded `AGE1:` Base64 JSON observations of cached equipped/bag items and combat ratings, stored in `AutoGearEvidenceDB`.
- Explicit `AutoGear_Camelot.toc` manifest (byte-identical to `AutoGear.toc`) and `## Interface-Camelot: 16001` / `## AllowLoadGameType: camelot`.
- Offline Lua suites `tests/armor.lua` (41 checks), `tests/evidence.lua` (20), `tests/remediation.lua` (16) and `tests/shared_scoring.lua` (391 checks plus 29,382 generated-record parity checks); `tools/build_preview.py` runtime bundle builder.

### Changed

- Quest reward claiming uses bounded state, `GetQuestID` keys, complete comparison of every eligible choice, an 8 s item-data wait, a 4 s claim timeout, `GetQuestMoneyToGet` payment verification and no blind retry of an unconfirmed claim; turn-in triggers a fresh bag scan for the delivered item.
- Bag equipping validates actual lock/bind state, unique-equipped and category limits, coalesces scans with a 0.6 s debounce, runs incrementally with 12-item yields, cancels in combat, revalidates the target immediately before acting and verifies the destination slot within 0.8 s.
- Schema-4 per-character database sanitizes malformed fields, preserves legacy profiles as recovery evidence and blocks cross-class automation; secret/inaccessible values are rejected via `issecretvalue` / `canaccessvalue` checks (`AG.Accessible`).
- Removed dead native fallback weights and updated diagnostics, Pawn bridge, options UI, minimap and README; LibForeverGear 0.2.2 is required and Pawn is optional comparison-only.

## 1.4.3 - 2026-12-31

### Changed

- Restored automatic quest reward selection for complete modeled-live comparisons with payment and confirmation guards; unresolved eligible choices stay manual, turn-in schedules a bag scan, and Pawn comparisons remain manual.

## 1.4.2 - 2026-12-31

### Changed

- Restored modeled bag auto-equipping behind a bag-only gate (Automatic mode plus a positive finite live LibForeverGear comparison or an explicitly forced trained-armor transition); eligibility, BoE, protected-slot, weapon-setup, combat and confirmation checks still apply. Quest claims and Pawn comparisons stayed manual in this preview.

## 1.4.1 - 2026-12-30

### Added

- Bounded local evidence capture for the LibForeverGear 0.2.1 accuracy checkpoint; automatic equip and claims paused while catalog and effect validation were pending.

## 1.4.0 - 2026-12-30

### Changed

- Migrated live comparisons to LibForeverGear (advisory) as the default scorer; Pawn is optional and comparison-only, with no score mixing or native fallback ranking. Automatic actions paused unconditionally in this advisory preview.

## 1.3.1 - 2026-12-30

### Added

- Per-character armor policy (`preferred`, `usable`, `force`), numeric armor spell/skill ID reads (mail 8737/413, plate 750/293), worn-tier evidence and armor status display.

### Changed

- Keeps the guaranteed starting tier when training cannot be established; force policy allows trained-tier transitions; cloaks are not tier transitions.

## 1.3.0 - 2026-12-25

### Added

- `toolHold`: keep an already worn fishing pole or profession tool equipped instead of swapping weapons back.

## 1.2.2 - 2026-12-14

### Fixed

- Options window icon path, removed unresolvable item tile fallbacks, and corrected documentation.

## 1.2.1 - 2026-12-14

### Changed

- Version is read from the TOC; slash command replies print even when chat messages are muted; identical recommendations are no longer repeated.

## 1.2.0 - 2026-12-05

### Added

- Reworked gear comparison and the options panel (Overview / Settings / Activity).
- Druid Feral split into Feral Cat (DPS) and Feral Bear (tank) specs; legacy `DRUID_FERAL` maps to Cat.

## 1.1.6 - 2026-11-28

### Fixed

- Gate weapons by the client's skill lines so untrained weapon types are skipped.

## 1.1.5 - 2026-11-28

### Changed

- Force the class's top armor tier after training.

## 1.1.4 - 2026-11-28

### Fixed

- Skip untrained weapons and escalate equip refusal backoff per item link.

## 1.1.3 - 2026-11-23

### Changed

- Gate armor upgrades to the class's top armor tier.

## 1.1.2 - 2026-11

### Changed

- Per-character profiles keyed by full `Name Surname` on Forever, with one-time migration of legacy first-name profiles.

## 1.1.1 - 2026-11-21

### Fixed

- Auto-equip and quest reward handling never firing.

## 1.1.0 - 2026-11-21

### Added

- Initial AutoGear gear optimizer for WoW Forever (Interface 16001): quest reward selection, bag upgrade equipping, options panel and minimap button.
