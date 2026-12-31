# AutoGear 1.60.1 remediation plan — 2026-12-31

Scope: AutoGear working tree, canonical LibForeverGear 0.2.1 dependency. Local client build 71619; API reference build 70938. Preserve existing settings and ordinary modeled automation; do not represent heuristics as validated EP or bypass protected actions.

| Finding | Implementation / acceptance gate |
|---|---|
| AG-01 | Explicit per-comparison action confidence; library status visible; only complete modeled, confirmed-eligible decisions, no Pawn automation. |
| AG-02–04 | Bounded quest state, payment confirmation guard, exact reward observation and independent bag mode, no repeated unconfirmed claim. |
| AG-05–06 | Combat gate before scan/preview; reject inaccessible identity and item values. |
| AG-07–08 | Tri-state capability checks, real bag binding/lock status, unique item and category limits. |
| AG-09 | Follow verified Camelot specialization API by default for new characters, preserve manual selection; block cross-class automation. |
| AG-10 | Declare LibForeverGear required; Pawn optional. |
| AG-11,19 | Typed schema migration, preserve legacy profiles, prevent malformed settings/logs from crashing. |
| AG-12–13 | Bounded data wait with invalidation on settings/gear/provider changes; prevent duplicate claims. |
| AG-14–15 | Coalesce and budget scan work, scoped score cache, bounded retries, invalidate on state changes. |
| AG-16 | Prefer ID-based skill and profession tool detection; mark unavailable localized scoring manual. |
| AG-17–18,22 | Protect Pawn, retry/clean partial UI setup, refresh active page, drag cleanup. |
| AG-20–21 | Explicit Camelot manifest and exact interface detection; archive parity. |
| AG-23 | Add regression cases and Lua syntax checks; require live acceptance separately. |
| AG-24–25 | Remove dead fallback weights and update diagnostics/readme. |

Live gate: reload with Pawn disabled, verify spec selection, ordinary and unmodeled quest choices, paid quest, actual bag acquisition, already-bound BoE, unique items, combat bag events, taint logs, and localized tooltip limitations. Do not claim current-client protection/accuracy verification from mocks. Install only runtime manifest payload through authorized deployment.

## Implementation checkpoint — 1.5.0

Implemented in the AutoGear working tree: all 25 findings have a source-level mitigation or documented residual gate. In particular, AG-01 is an explicit **modeled-live** policy, not a change to the library's accuracy claim. The library remains advisory and the user explicitly chooses Automatic; a fully calibrated model is not available. AG-02/04 preserve complete comparisons rather than guessing the value of unsupported effects. AG-09 uses the real Camelot C_SpecializationInfo API and corroborates the reported name; ambiguous Feral roles and unrecognized localized names require manual selection. AG-16 uses known item/skill IDs and a numeric fishing-pole subclass, but translations and locale-neutral weapon DPS parsing require further library work; the sibling library is read-only in this session. AG-23 remains a live acceptance gate, not an offline assertion of client permissions.

### Offline validation

- Lua 5.4.5 syntax checks for all eight production Lua files.
- 41 armor, 345 shared scoring, 20 evidence, 16 additional remediation assertions; 29,382 generated-record parity checks.
- Remediation suite exercises schema corruption, legacy retention, specialization name confidence, secret identity, uniqueness/category rules, combat preview deferral, and cancellation/resumption of a 24-item incremental scan.
- Archive: `dist/AutoGear-1.5.0-LibForeverGear-0.2.1.zip` (27 runtime files), both AutoGear manifests identical and all archived contents compared against canonical files.
- No Lua 5.1/Luacheck binaries or live-client taint/permission/performance measurements were available. Current-client data refresh and full localization remain unverified.

### Deployment

The development repository is the writable root; the game installation and canonical sibling library are outside this session's write permission. No installed files were changed. Close WoW and back up the existing AutoGear and LibForeverGear addon folders outside AddOns. Extract the archive's two folders into `C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/` or grant the project write access to that specific destination. Keep SavedVariables intact. Then run the live acceptance gate above. Do not claim game-client validation until this is done.
