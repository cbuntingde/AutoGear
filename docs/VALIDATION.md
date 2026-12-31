# Validation

Validation has two layers: deterministic offline checks that run locally and in CI, and manual in-game checks that require the Forever client. Offline checks use mocked client APIs and never justify a live compatibility, permission, taint or accuracy claim.

## Automated offline checks

Run from the AutoGear repository root with Lua 5.1 (`lua5.1`, `luac5.1`) and Python 3. The tests and the bundle builder need the canonical LibForeverGear 0.2.2 checkout as a sibling directory (`../LibForeverGear`):

```powershell
# 1. Syntax check every Lua file listed in the TOC
Get-Content AutoGear.toc | Where-Object { $_ -match '\.lua$' } | ForEach-Object { luac5.1 -p $_ }

# 2. Offline Lua 5.1 regression suites
lua5.1 tests/armor.lua            # armor policy and training checks
lua5.1 tests/evidence.lua         # AGE1 evidence capture checks
lua5.1 tests/remediation.lua      # schema, spec, uniqueness, combat and scan-runner checks
lua5.1 tests/shared_scoring.lua   # profile/scoring parity against the real library + generated records

# 3. Runtime bundle build and verification
python tools/build_preview.py --replace
```

### What each test suite covers

| Suite | Checks | Coverage |
| --- | --- | --- |
| `tests/armor.lua` | 41 | Loads the real `Core.lua` and `Equip.lua`; class starting armor tiers, level-40 training evidence via spellbook (`C_SpellBook`), `C_SkillInfo` rank and worn tier, policy behavior (`preferred`, `usable`, `force`), cloak exemption and armor status |
| `tests/evidence.lua` | 20 | Loads the real `Evidence.lua` plus LibForeverGear's `Core.lua`, `Live.lua` and `Evidence.lua`; rating and item observation shapes, restricted secret values omitted, exact-variant links, uncached items not queried, non-gear and bare-ID rejection, out-of-combat requirement, client provenance (build, class, level, armor tier), no player identity, explicit-only persistence, linked-item capture, 8-capture bound and clear |
| `tests/remediation.lua` | 16 | Real `Specs`, `PawnBridge`, `Core` and `Equip` modules with mocked Forever APIs: corrupt schema-2 migration and legacy retention, invalid field sanitization and log validation, verified active specialization name matching, unrecognized localized spec blocking automation, secret identity rejection, unique-equipped and unique-category limits, unknown uniqueness yielding advisory confidence only, combat preview/test deferral, single debounced scan scheduling, 12-item incremental yields, in-progress combat cancellation and resumption from a fresh snapshot |
| `tests/shared_scoring.lua` | 391 (345 in CI) + 29,382 parity | Loads every TOC-listed LibForeverGear file plus real `Specs.lua` and `PawnBridge.lua`: all 28 specs at 8 levels get profiles with `automatic == false`, caster DPS profiles carry hit weight, Feral Cat/Bear weights differ, stale-data gate (`buildMatched` and `automatic` false), shared stat/rating/cap/armor/offhand arithmetic, `ScoreLiveItem` abstentions and live scoring through AutoGear actions, provider separation (pinned Pawn vs library), cross-consumer arithmetic against a sibling `../ForeverAuction/ForeverAuction/Scoring.lua` when present, and 29,382 generated-record parity checks |

The cross-consumer arithmetic block needs a sibling ForeverAuction checkout (not a Git repository and not published), so CI runs 345 of the 391 checks and prints a skip notice for the remaining 46; all other suites run in full. The suites were run locally with both Lua 5.1.5 (primary compatibility gate) and Lua 5.4.5; results were identical.

### Bundle verification

`python tools/build_preview.py --replace` rebuilds `dist/AutoGear-1.5.0-LibForeverGear-0.2.2.zip` and checks archive integrity (`testzip`), the exact file list and byte equality for all 29 files (AutoGear: both TOCs, 8 Lua files, icon and `LICENSE`; LibForeverGear: TOC, 15 Lua files and `LICENSE`).

### CI

`.github/workflows/validate.yml` runs on every push and pull request:

- checks out this repository and `cbuntingde/LibForeverGear` at the pinned commit `da75383df78d0b6516543db8bfada6f180cc2716` (0.2.2) into a sibling directory;
- installs Lua 5.1 and Python 3;
- syntax-checks every TOC-listed Lua file with `luac5.1 -p`;
- runs the four Lua suites from the AutoGear directory (the optional ForeverAuction cross-consumer block in `shared_scoring.lua` is skipped in CI, so that suite reports 345 checks there instead of 391);
- runs `python3 tools/build_preview.py --replace` to build and verify the runtime bundle (the bundle is byte-identical whether or not ForeverAuction is present).

The workflow uses read-only permissions and requires no secrets.

### Current offline results (2026-12-31)

| Check | Result |
| --- | --- |
| `luac5.1 -p` on all 8 TOC-listed Lua files | Pass |
| `lua5.1 tests/armor.lua` | Pass — 41 checks |
| `lua5.1 tests/evidence.lua` | Pass — 20 checks |
| `lua5.1 tests/remediation.lua` | Pass — 16 checks |
| `lua5.1 tests/shared_scoring.lua` | Pass — 391 checks locally (345 in CI, which skips the optional ForeverAuction cross-consumer block); 29,382 generated-record parity checks |
| `python tools/build_preview.py --replace` | Pass — `dist/AutoGear-1.5.0-LibForeverGear-0.2.2.zip`, 29 files, 983,713 bytes, SHA-256 `faa1eb6a6dc853110ed07064bdc5730a20223be234b18b022f45f43c8938fe61`, archive and byte equality verified |
| Installed runtime comparison | Recorded in [STATUS.md](../STATUS.md) — content-equal to source, but byte parity is pending: the installed text files still have CRLF endings and `LICENSE` is not yet copied while Wow.exe is running |

The bundle's uncompressed file list and bytes are identical on every platform, but the compressed ZIP bytes (and therefore size and SHA-256) depend on the Python/zlib build. CI (Linux, Python 3.15.3) builds and verifies the same 29-file archive at 1,009,469 bytes with compressed SHA-256 `533a210fb4e291b0de9b10650179aa8beed2e6856b826f19abbdde0b810450af`; both are recorded in [STATUS.md](../STATUS.md).

GitHub Actions results are recorded in [STATUS.md](../STATUS.md). The CI run on commit `56300bc` (run `52979693361`) completed successfully; CI reported 41, 20, 16 and 345 checks (with the ForeverAuction skip notice) and verified the 29-file bundle at 1,009,469 bytes with compressed SHA-256 `533a210fb4e291b0de9b10650179aa8beed2e6856b826f19abbdde0b810450af`. The earlier run `52979492136` on commit `4daf26d` passed with the same results and hash.

## Pending live and accuracy checks

The following require the Forever client (installed build 1.60.1.71619) and have **not** been performed for 1.5.0. They are the live acceptance gate from the [remediation plan](../doc/FOREVER-16001-REMEDIATION-2026-12-31.md):

- Reload with Pawn disabled and verify spec detection (`/ag spec auto`) and manual selection.
- Exercise ordinary and unmodeled quest choices, a quest with a required payment or confirmation, and completion of reward linking; verify no unconfirmed claim is repeated.
- Acquire an actual bag upgrade and verify automatic equip, destination-slot confirmation and the refusal backoff path.
- Verify already-bound BoE items, unique-equipped and unique-category limits, locked bag items and a protected slot.
- Fire bag events in combat and verify scans pause and resume on `PLAYER_REGEN_ENABLED` with no protected-action or taint errors in BugSack/BugGrabber.
- Check `/ag status` accuracy line against the installed LibForeverGear (`buildMatched` false, `automatic` false, catalog marked advisory).
- Verify a localized client limitation: localized tooltip DPS parsing and localized specialization names must fall back to manual rather than acting.
- Confirm SavedVariables persistence (`AutoGearDB` schema 4, `AutoGearEvidenceDB`) in `_forever_/WTF/Account/<account>/SavedVariables/AutoGear.lua` after `/reload` or logout.
- Measure scan performance with full bags and confirm no frame-time stalls.

### Manual in-game checklist

1. Confirm the client build from `.build.info` (`wowf` row) or `gx.log`; record it.
2. Install the runtime bundle from `docs/INSTALLATION.md` (AutoGear + LibForeverGear 0.2.2), restart WoW and enable both addons.
3. Run `/console scriptErrors 1` with BugSack and BugGrabber enabled; `/reload` and confirm no errors originate from AutoGear.
4. Run `/ag status` and record the spec, armor, scorer, automation status, library accuracy line and Pawn state.
5. Run `/ag test` in town with bags containing a known upgrade and confirm the "Would equip" preview and skip reasons.
6. Test a quest reward panel with ordinary, unmodeled (trinket/effect) and multi-choice rewards; confirm manual status where required.
7. With modes set to Automatic on a test character, verify one equipped upgrade is confirmed in the destination slot and appears in `/ag log`.
8. Enter combat during a pending scan and confirm "Paused in combat" then resumption.
9. Optional: run `/ag evidence capture`, `/reload`, and validate the saved capture offline with LibForeverGear's `tools/validate_evidence.py` (do not paste raw captures into public issues).
10. Record results and update [STATUS.md](../STATUS.md).

## Acceptance gates before claiming validated automation or current data

- LibForeverGear data refreshed from an authorized build-71619-or-newer snapshot without `--allow-stale`, reviewed and re-tested in game.
- Live in-game acceptance above performed on the installed build with Pawn disabled and with a localized client; results recorded.
- Taint, protected-action and performance checks clean.
- Only then may documentation describe automatic behavior or scores as validated, current-build or accuracy-verified.
