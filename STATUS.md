# Status

Current state of the AutoGear repository. Last updated 2026-12-31.

| Field | Value |
| --- | --- |
| Version | 1.5.0 (TOC [`AutoGear.toc`](AutoGear.toc), `AutoGear_Camelot.toc` byte-identical) |
| Target client | World of Warcraft: Forever 1.60.1, Interface 16001, game type `camelot` |
| Installed client build verified | 1.60.1.71619 (`.build.info` `wowf` row / `gx.log`, 2026-12-31) |
| Required dependency | LibForeverGear 0.2.2 (`## Dependencies: LibForeverGear`) |
| Optional dependency | Pawn (comparison-only; never supplies Automatic authority) |
| License | MIT ([`LICENSE`](LICENSE)) |
| Scorer posture | LibForeverGear catalog snapshot build 70938 is `stale, advisory only`; `GetAccuracyStatus().automatic == false` |
| In-game acceptance of 1.5.0 | **Pending** — not performed on build 1.60.1.71619 |
| Runtime deployment | **Source updated / runtime updated** — 12/12 AutoGear runtime files match source SHA-256 (verified 2026-12-31); client restart or `/reload` still needed to load the fresh files |

## Offline verification (2026-12-31)

Run locally from `D:\wow-forever-addons\AutoGear` with Lua 5.1.5 (`lua5.1`/`luac5.1`) and Python 3.14, with the canonical LibForeverGear 0.2.2 checkout at `../LibForeverGear`:

| Check | Result |
| --- | --- |
| `luac5.1 -p` on all 8 TOC-listed Lua files | Pass |
| `lua5.1 tests/armor.lua` | Pass — 41 checks |
| `lua5.1 tests/evidence.lua` | Pass — 20 checks |
| `lua5.1 tests/remediation.lua` | Pass — 16 checks |
| `lua5.1 tests/shared_scoring.lua` | Pass — 391 checks (345 in CI, which skips the 46 optional ForeverAuction cross-consumer checks) and 29,382 generated-record parity checks |
| `python tools/build_preview.py --replace` | Pass — `dist/AutoGear-1.5.0-LibForeverGear-0.2.2.zip`, 29 files, 983,713 bytes, SHA-256 `faa1eb6a6dc853110ed07064bdc5730a20223be234b18b022f45f43c8938fe61`; archive, manifest and byte equality verified |
| CI layout simulation | Pass — sibling `AutoGear`/`LibForeverGear` layout without ForeverAuction: `shared_scoring.lua` 345 checks, bundle byte-identical (same SHA-256) |

Details and coverage in [docs/VALIDATION.md](docs/VALIDATION.md).

## Runtime sync state

Installed destination: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\AutoGear`. The library at `...\AddOns\LibForeverGear` matches its source for `LibForeverGear.toc`, `Core.lua`, `Live.lua` and `Evidence.lua` (its `LICENSE` is not part of the game install requirement and was not copied).

At the time of the documentation baseline `Wow.exe` was running and the installed directory was left untouched. On 2026-12-31, with owner authorization, the runtime payload was synced while `Wow.exe` (PID 35396) was still running: the existing folder was backed up to the ignored `.local/runtime-backup-20261231/` and the 12 runtime files were copied from the source. `Wow.exe` was not restarted, so the running session still holds the previously loaded (content-identical) Lua until the next `/reload` or client restart.

| File | SHA-256 parity |
| --- | --- |
| `AutoGear.toc`, `AutoGear_Camelot.toc`, `Core.lua`, `Equip.lua`, `Evidence.lua`, `Minimap.lua`, `PawnBridge.lua`, `Quest.lua`, `Specs.lua`, `UI.lua`, `LICENSE` | Match (11/11, LF line endings) |
| `Media/AutoGearIcon.tga` | Match |

Installed file list is exactly the 12 runtime files (both TOCs, 8 Lua files, `LICENSE`, `Media/AutoGearIcon.tga`); no development files are present. The sibling `AddOns/LibForeverGear` still matches its source for `LibForeverGear.toc`, `Core.lua`, `Live.lua` and `Evidence.lua`; its `LICENSE` is not copied into the game directory because it is not needed to load.

## Repository

| Field | Value |
| --- | --- |
| URL | <https://github.com/cbuntingde/AutoGear> (public) |
| Default branch | `main` |
| License | MIT (detected by GitHub) |
| Description | Quest reward and bag upgrade recommendations for World of Warcraft: Forever 1.60.1 (Interface 16001), scored live by LibForeverGear, with optional Pawn comparison. |
| Topics | `addon`, `gear-optimizer`, `interface-16001`, `lua`, `lua51`, `pawn`, `world-of-warcraft`, `wow-addon`, `wow-forever` |
| Homepage | not set |
| Commits | `d2488fb` (1.5.0 hardening), `4daf26d` (documentation baseline), `56300bc` (repository metadata and CI record) |
| Releases / tags | None published. When one is requested, attach the runtime bundle as a pre-release while in-game validation is pending. |
| CI workflow | `.github/workflows/validate.yml` ("Validate addon"), `contents: read`, no secrets |

## Continuous integration (GitHub Actions)

| Run | Commit | Result |
| --- | --- | --- |
| [`52979693361`](https://github.com/cbuntingde/AutoGear/actions/runs/52979693361) | `56300bc` | Pass — syntax 8/8 files; 41 / 20 / 16 / 345 checks (ForeverAuction cross-consumer block skipped as documented); 29,382 parity checks; bundle 29 files, 1,009,469 bytes verified, Linux Python 3.15.3 compressed SHA-256 `533a210fb4e291b0de9b10650179aa8beed2e6856b826f19abbdde0b810450af` |
| [`52979492136`](https://github.com/cbuntingde/AutoGear/actions/runs/52979492136) | `4daf26d` | Pass — same suite results and bundle hash as the run above |

The uncompressed payload of the CI bundle is identical to the local Windows build (same 29 files, verified by the builder on both), but the compressed archive differs because deflate output depends on the Python/zlib build: local Windows Python 3.14.7 (zlib-ng 1.3.1) gives 983,713 bytes and SHA-256 `faa1eb6a6dc853110ed07064bdc5730a20223be234b18b022f45f43c8938fe61`.

## Pending work and blockers

- **In-game acceptance on build 1.60.1.71619** (remediation plan acceptance gate): quest and bag automatic paths, payment/confirmation guards, refusal backoff, combat pause/resume, taint/protected-action check with BugSack/BugGrabber, `/ag status` accuracy line, localized clients, SavedVariables persistence and full-bag performance. Checklist in [docs/VALIDATION.md](docs/VALIDATION.md#pending-live-and-accuracy-checks).
- **Data refresh**: LibForeverGear catalog is a build-70938 snapshot with heuristic weights; refresh from an authorized build-71619-or-newer snapshot (sibling generator in `ForeverAuction/tools/geargen/`) before describing scores as current-build or validated. AutoGear documentation must keep the advisory wording until then.
- **Genuine in-game screenshots**: none yet; the banner and diagrams are original illustrations. Capture guidance in [docs/images/README.md](docs/images/README.md).
- No GitHub release or tag has been published; when one is made, attach the runtime bundle as a pre-release while in-game validation is pending.

## Next action

`/reload` or restart WoW so the synced runtime files load, then perform the in-game checklist in [docs/VALIDATION.md](docs/VALIDATION.md) and record results here. Separately, refresh the LibForeverGear catalog for build 71619 from an authorized snapshot.
