# LibForeverGear accuracy audit and Pawn replacement roadmap

Research date: 2026-12-30. Target: WoW Forever 1.60.1 / interface 16001.
Status: preliminary source audit complete; current-build data refresh, runtime validation and AutoGear migration pending. Do not mark this database current or use it for irreversible automatic gear decisions yet.

## 1. Verified local baseline

| Check | Finding |
| --- | --- |
| Live client `.build.info` (`wowf`) | 1.60.1.71619 |
| LibForeverGear manifest | 0.1.1 |
| Source snapshot | `world_2026-11-13.sql / armory_item (server data build 70938)` |
| Generated date | 2026-12-21 (generation is not data freshness) |
| Runtime vs development | All 14 library files, including TOC and data, match by SHA-256 |
| Candidate records | 28,371 ranked entries, 2,624 distinct item IDs across nine classes |
| Weight coverage | 27 specs Ã— 7 brackets = 189 entries; all seven weight maps are identical for each spec |
| Data provenance | `Data/Weights.lua` explicitly labels ranking heuristic, offline and not verified in game |
| Canonical generator | `D:\wow-forever-addons\ForeverAuction\tools\geargen\catalog.py` and `build_gear.py` |

The existing local server extraction directories are named for build 70938; a fresh authoritative build-71619 item snapshot has not been established. The installed library is not a source/runtime-sync problem: both copies are stale. The library and generator are outside the writable AutoGear project in this session.

## 2. Current online evidence

- ForeverDB's [build history](https://foreverdb.net/changelog) records multiple changes after 70938. Its [build 71619 detailed diff](https://foreverdb.net/changelog/1.60.1.71619), extracted December 28, lists 69 item changes (7 added, 62 updated), 4 talent and 4 class ability changes relative to 71542. The figures describe that one diff, not the total number of unique gear changes since November. Armplates of Dominion, Destructive Bindings, Doomwarden Spaulders, Warleader's Leggings and Worldbreaker Belt are examples absent by name from the generated class files. Treat datamined and confirmed obtainable items separately; a client record is not proof of acquisition.
- [Blizzard's Forever hotfixes](https://worldofwarcraft.blizzard.com/en-us/news/24315281/wow-forever-hotfixes-november-11-2026) describe class and leveling-health balance changes across December; this reinforces that older weight assumptions need review. [Blizzard's starting guide](https://worldofwarcraft.blizzard.com/en-us/news/24315280) is useful context for item compatibility, not a numerical stat-weight source.
- [Forever Outpost armor table](https://wofwforever.com/en/guides/wow-forever-loot-rolls/) and [PvP Bootcamp gear guide](https://pvpbootcamp.com/learn/gear-and-stats) agree on the starting armor tiers and level-40 unlocks. The latter explicitly says training is required. [Wowhead Mail spell 8737](https://www.wowhead.com/forever/spell=8737/mail), [Plate Mail spell 750](https://www.wowhead.com/forever/spell=750/plate-mail), [Mail skill 413](https://www.wowhead.com/forever/skill=413/mail) and [Plate skill 293](https://www.wowhead.com/forever-ptr/skill=293/plate-mail) provide the numeric identifiers. No reliable Forever-specific evidence was established for a universal 5% matching-armor bonus; do not assume a retail-era mechanic.
- [Forever simulator gear-data documentation](https://github.com/gunba/wow-forever-sim/blob/forever/docs/forever_gear_data.md) cites the extracted combat rating table (build 69913): hit 10, crit 14, haste 10, dodge 12, parry 15, block 5 and expertise 10 raw rating per percentage point. [BisBeard's December 26 guide](https://forever.bisbeard.com/guides/stat-caps-and-weights) provides corroboration for several conversions. Verify against current client tables/character-sheet tooltips before adopting them as constants. These are conversion factors, not stat weights.
- [Method Shadow Priest](https://www.method.gg/wow-forever/class-guides/shadow-priest/bis-gear-and-stats) puts hit until cap first; [Method Arcane Mage](https://www.method.gg/wow-forever/class-guides/arcane-mage/bis-gear-and-stats) discusses the revised spell-piercing stat; [Method Protection Warrior](https://www.method.gg/wow-forever/class-guides/protection-warrior/bis-gear-and-stats) distinguishes defensive and threat priorities; [Method Holy Priest](https://www.method.gg/wow-forever/class-guides/holy-priest/bis-gear-and-stats) prioritizes healing throughput and spirit. [Wowhead Restoration Druid](https://www.wowhead.com/forever-ptr/guide/classes/druid/restoration/stat-priority-pve-healer) highlights Spirit's throughput benefit. Use these as independent endgame sanity checks, not copied universal numeric EP values.
- [Wowhead Beast Mastery Hunter](https://www.wowhead.com/forever-ptr/mx/guide/classes/hunter/beast-mastery/stat-priority-pve-dps) describes the physical hit calculation and the importance of weapon damage; its comments disagree with part of the agility conversion, so independently validate primary-stat conversion in the client. Endgame raid-boss caps should not be applied blindly to leveling mobs.

## 3. Concrete source findings (prioritized)

1. **Critical â€” data age:** the November 13 item snapshot predates December item, talent, effect and set changes. Refresh using a current, authorized build-matched dataset and document the exact client/server build, snapshot date and content hash.
2. **Critical â€” caster hit missing:** the generated weights for Shadow Priest, Elemental Shaman, all Mage and Warlock specs, and Balance Druid contain neither `HIT_RATING` nor `HIT_SPELL_RATING`. All nine caster DPS profiles therefore give hit zero value even below the appropriate cap. This contradicts independent endgame priority guidance. Introduce cap-aware common hit scoring and test shared/split rating aliases.
3. **High â€” wrong coverage for AutoGear:** the catalog is a curated top-N per-level shortlist, not a full item database. `topN=12` and `perLevelMin=6`; 2,624 distinct IDs is not the number of all available gear. Random suffixes, item variants, plain gear and items outside shortlist can be absent. Never rank a live link using only its base item ID.
4. **High â€” identical weights across every level:** the generator emits the same profile seven times and calls it bracket-specific; separate leveling, raid, PvP and tank/healer priorities, with actual talent/build context and explicitly marked evidence confidence. Preserve Feral Cat and Bear as separate profiles (AutoGear currently splits them, LibForeverGear does not).
5. **High â€” inconsistent score normalization:** Python `canonical_stats` and offline `base_score` use raw canonical stat keys/direct `weights.get`, while Lua `Lib.NormalizeStats` expands hybrids and `Lib.ScoreStats` resolves split-rating aliases. `GetEligibleCandidates` re-score also uses direct keys. A single canonical contract and golden fixture parity tests are required; avoid double counting equivalent keys and armor.
6. **High â€” weapon scoring:** offline generator adds DPS to main-hand and ranged but not offhand; AutoGear's native fallback ignores actual weapon stats in favor of item level. Need live exact-link weapon min/max/speed/DPS, slot-aware main/offhand/ranged weighting, 2H vs both hands, and relevant weapon skill/speed, with a manual recommendation if needed data are missing.
7. **High â€” effects/sets not valued:** `item_effects` emits descriptive labels but `build_spec` scores static stats+DPS+armor only. Proc/on-use and set-bonus value is not included; a low static score does not imply a downgrade. Protect unmodeled trinkets, set pieces, enchants and relic effects from automatic replacement; add curated, testable effect models later.
8. **High â€” training vs level:** generated eligibility uses bracket maximum and required item level; it does not know whether the current character actually trained the armor proficiency. Runtime eligibility must be independent of catalog ranking and include class/race/level, learned armor/weapon skills, requirements, unique-equipped constraints, and known unavailable/unknown states.
9. **Medium â€” spell/armor penetration:** current data uses historical stat labels in the weight catalog; check renamed piercing stats, raw IDs, combat rating table and client key aliases against build 71619. No numerical default should be silently guessed for unmapped stats.
10. **Medium â€” confidence and release gates:** require data/version metadata, deterministic generation, schema compatibility, stale-data status, new/changed/removed item diff, fixture tests and installed/source hash verification. Record acquisition confidence independently of stat confidence.

## 4. Recommended shared design

- **Item database:** complete normalized raw item records with base ID, variant data where available, required level/class/race, slot/subclass, stats, armor, weapon min/max/speed, spells and sets, source/build/provenance. Keep curated rankings as a derived view rather than the only data store. Distinguish datamined, confirmed obtainable, unavailable and unknown.
- **Live item resolver:** use exact links and the client item/tooltip APIs for bag, quest, equipped and AH comparisons. Treat current live stats as authoritative when available; use the static database as enrichment and lookup, never blindly overwrite variant data. Cache boundedly by exact link and client build, invalidate on data changes, and never substitute item level for role-specific weapon performance.
- **Scoring engine:** one versioned Lua engine shared by AutoGear and ForeverAuction. Normalize stats once, map rating units, account for class/spec/role, level, talent-derived caps and context. Use whole replacement set, not isolated item values; keep explanations, confidence and unknown status. Respect item restrictions independently of score.
- **Armor:** cloth for Mage/Priest/Warlock; leather for Rogue/Druid plus Hunter/Shaman until trained mail; mail for Warrior/Paladin until trained plate. At level 40 prefer the newly unlocked tier only after training. Let the player choose strict preferred tier, all usable tiers, or explicit forced tier transition. Never claim a universal armor bonus without current evidence.
- **Compatibility:** retain existing `GetWeights`, `GetEligibleCandidates` and `GetItem` APIs while adding versioned item/profile/scorer APIs; provide explicit migration for Feral split and profile keys. Avoid duplicating the entire item catalogue in each addon.

## 5. Implementation phases and acceptance gates

1. **Refresh data:** obtain a build-71619-or-newer authorized snapshot of items, item effects, item sets, combat rating tables and relevant talent/spell data. Verify it matches the installed build; generate clean metadata and machine-readable diff. Do not change generation date alone to imply currency.
2. **Correct eligibility and normalization:** construct a source-of-truth schema and consistent Python/Lua stat normalization; test every class/proficiency, hybrid and split rating, item restriction, missing data, and known new items. Verify newer stat names and raw IDs.
3. **Model class/spec weights:** implement all 28 AutoGear roles (including Feral Cat/Bear), evidence-backed baseline, leveling vs raid/PvP contexts and cap-aware stat values. Validate against current guides and real client stats; document heuristic estimates explicitly. Avoid copying proprietary scale lists.
4. **Improve weapon, effects and set comparisons:** slot-aware comparisons with real DPS; model known effects and set thresholds, abstain when uncertain. Golden fixtures from live confirmed gear and comparisons between AutoGear and ForeverAuction.
5. **Integrate:** AutoGear uses the shared scorer by default, independent of Pawn; preserve character settings and public API; use a safe native fallback/recommend-only behavior when library/data are unavailable. Keep Pawn optional during a comparison/testing window, then remove integration after parity/quality checks. ForeverAuction shares the exact same rules.
6. **Release:** tests for all class/role/level combinations, level 39/40 before and after training, randomized suffixes, same-item variants, full/off-hand swaps, caps, unknowns, BoE, combat, locked slots, missing data and set bonuses. In-game validation at build 71619 with Pawn disabled. Verify runtime hashes after installing. No automatic-equipping readiness claim before runtime acceptance.

## 6. AutoGear improvement made during this audit

AutoGear 1.3.1 in the source project now reads numeric armor spell and skill IDs, keeps the guaranteed starting tier if training cannot be established, recognizes currently worn armor as evidence, and provides per-character armor policy selection. Preferred tier is the default and requires a positive score gain; any usable tier allows lower armor types when they score better; force preferred tier explicitly permits a lower-scored tier transition. Cloaks are not treated as a tier transition. 41 mocked Lua regression checks pass (`lua tests/armor.lua`). The in-game runtime copy has not been deployed or tested. Pawn scoring remains active pending the source-library accuracy work above.



## 7. Implementation checkpoint — December 30, 2026

Source projects are now accessible. AutoGear 1.4.0 and LibForeverGear 0.2.0 implement an **advisory preview**, not a validated production automation release. Canonical library: `D:/wow-forever-addons/LibForeverGear`; ForeverAuction's bundled library is synchronized from that source.

| Phase | Outcome |
| --- | --- |
| 1 – data freshness | Generator requires declared source build, target build and snapshot date, computes SHA-256, rejects mismatched builds unless explicitly allowed for stale advisory generation. The only located authorized SQL snapshot is November 13, build 70938. It was regenerated honestly against the build-71619 target; **current data refresh blocked**. The complete raw export is `LibForeverGear/doc/catalog-70938.json` (24,243 base records, all item types). This does not establish availability, exact variants or current stats. Optional previous-catalog diff supported. |
| 2 – normalization/eligibility | Python/Lua share hybrid, rating-family and armor handling. Catalog rescores use shared arithmetic. AutoGear retains trained armor policy and weapon eligibility. Current raw stat ID verification, comprehensive race/skill/unique eligibility and client validation remain pending. |
| 3 – profiles | 28 profiles, Cat/Bear separated (legacy `feral` represents Cat); 9 caster DPS profiles have a provisional hit weight of 1.5. Explicit rating-family channels and optional caller-supplied marginal cap budget supported. No measured cap, target/talent model, distinct leveling/PvP/raid/tank contexts or verified current EP coefficients yet. |
| 4 – weapon/effects | Exact-link static stats, slot-aware DPS including estimated half-weight offhand, guarded English tooltip DPS fallback. Missing DPS, unknown stats, trinkets/relics, known enchants/sets/effects abstain; no item-level substitution. Full proc/set valuation, exact weapon skill/speed modeling, other locale validation and whole-loadout cap evaluation remain pending. |
| 5 – integration | AutoGear uses LibForeverGear by default, Pawn only for explicitly pinned comparison scales. Per-decision caches key by link and slot. No score mixing; if the library is missing no unsafe native ranking is fabricated. ForeverAuction bundled library and catalog rescore updated; its separate live comparison/racial/tank logic and exact cross-addon parity are still pending. |
| 6 – release | Both automatic equip and automatic quest claims paused unconditionally in this preview; existing mode preferences retained. Offline checks only. No live installation or in-game validation. |

Reproduction from repository collection root:

```powershell
python ForeverAuction/tools/geargen/build_gear.py --sql 'D:\wow-forever-server\live-server\backup-database\world_2026-11-13.sql' --source-build 70938 --snapshot-date 2026-11-13 --target-build 71619 --allow-stale --generated-at 2026-12-30 --out LibForeverGear/Data --catalog-json LibForeverGear/doc/catalog-70938.json
```

Next acceptance gate: obtain an authorized item/effect/set/rating/talent export for the actual installed build, regenerate without `--allow-stale`, compare the previous JSON catalog, validate known December items and verify in game with Pawn disabled before enabling irreversible actions. The supplied build number is a provenance assertion, not independent verification of the SQL source.

### Offline validation and deployment

- Lua 5.4.5 syntax checks passed (AutoGear, LibForeverGear and both packaged addon source trees). Lua 5.1/live client acceptance pending.
- AutoGear armor checks: 41; shared scoring checks: 313; Python/Lua generated-record parity: 29,382 (within stored two-decimal rounding); generator golden fixtures: 5.
- ForeverAuction legacy regression suites: Phase 0 21,350; Phase 1 1,103; Phase 16A 49; Phase 16B 62; Phase 16C 48. Expected score fixtures for three entries were adjusted for the generator's recorded DPS precision; no existing regression failures retained.
- Canonical LibForeverGear and ForeverAuction bundled runtime manifest: 15/15 SHA-256 matches.
- Verified installed `wowf` build: 1.60.1.71619. Game AddOns folder is outside current writable workspace. Installed AutoGear remains 1.3.0 (4/9 source payload files match), installed LibForeverGear remains 0.1.1 (1/15 files match, 1 missing). **Source updated / runtime NOT updated.**


## 8. Current-build evidence checkpoint

See [Client evidence checkpoint](CLIENT-EVIDENCE-2026-12-30.md). Source build and hotfix cache are now independently located and fingerprinted; the existing local CASC extractor could not open shared Data storage and access to the newer external extractor was unavailable. AutoGear 1.4.1 and LibForeverGear 0.2.1 support explicit out-of-combat current-client gear and rating acquisition with bounded local capture storage, strict offline validation, and optional decoded SQLite provenance inspection. The private local source receipt records build 71619 and the December 30 cache. The ranked catalog still uses build 70938; no automated claim/equip, verified EP weights, complete catalog or caps have been established.

## 9. Restore modeled bag auto-equip (AutoGear 1.4.2)

The installed 1.4.1 preview worked but the user reported that it no longer automatically equipped recommended gear. The global action pause has been replaced with a bag-only gate: the saved Automatic mode must be enabled and the comparison must be a positive, finite, live LibForeverGear result (or an explicitly selected forced trained-armor transition). The existing eligibility, BoE, protected-slot, weapon-setup, combat, exact targeting, retry, and confirmation checks still apply. Manual scans never equip. The optional Pawn comparison and quest reward claiming remain manual; current-build catalog and effect/cap validation are still outstanding. This is restoration of user-selected bag automation, not certification of the estimates.

Offline verification: 327 shared checks including the bag-event/equip/confirmation regression (29,382 generated record parity), 41 armor checks and 20 evidence checks. Game client testing remains necessary. Source and install archive are updated independently of the protected live AddOns directory.

## 10. Restore modeled quest reward selection (AutoGear 1.4.3)

The user confirmed the 1.4.2 bag fix worked and requested automatic quest reward selection and equipping again. The independent Quest Automatic mode now permits a modeled live upgrade claim, subject to complete comparison of eligible choices, existing reward-panel/combat/retry protection, and the same source/gain gate as bags. Missing choice links/stats wait for data; unresolved eligible alternatives (e.g. unmodeled effects or unknown stats) make the irreversible selection manual. Quest turn-in schedules a normal bag scan, and the bag's exact delivered item is re-evaluated against current equipment; Bag Automatic mode, BoE and equipment protections still govern equipping. Pawn comparisons remain manual. With no eligible upgrade, the player chooses their reward. The use of modeled estimation remains user-selected and is not current-build validation.

Offline regression checks: 338 shared scoring, quest and bag automation checks including the confirmed turn-in/equip path, independent modes, incomplete data, combat, pinned Pawn and bounded retries; 29,382 record parity; 41 armor checks; 20 evidence checks. In-game confirmation is still needed; source and package updated, protected game directory not updated.

## 11. Cross-project handoff - December 31, 2026

When reopening `D:/wow-forever-addons` or the LibForeverGear project, begin here and read the current linked files before changing either consumer. Sections 1-6 are historical research; sections 7-10 are implementation history. The current AutoGear source manifest is 1.5.0 and the canonical LibForeverGear manifest is 0.2.1, as inspected December 31.

- Current AutoGear remediation and acceptance gates: [FOREVER-16001-REMEDIATION-2026-12-31.md](FOREVER-16001-REMEDIATION-2026-12-31.md).
- Current-build extraction/acquisition evidence: [CLIENT-EVIDENCE-2026-12-30.md](CLIENT-EVIDENCE-2026-12-30.md).
- Canonical library: `D:/wow-forever-addons/LibForeverGear` (read its `doc/README.md`, `LibForeverGear.toc`, `Core.lua`, `Live.lua`, `Data/` and `doc/`).
- Canonical generator: `D:/wow-forever-addons/ForeverAuction/tools/geargen/` (`catalog.py`, `build_gear.py`, `armory_db.py`). Keep generated data and the ForeverAuction bundled runtime synchronized from the canonical source; do not maintain divergent copies.
- Consumers: `D:/wow-forever-addons/AutoGear` and `D:/wow-forever-addons/ForeverAuction`.

**Next priority:** resolve the build-70938 versus installed-build-71619 data freshness gap using authorized, verifiable current-build data, then calibrate stat weights, cap/role models, weapon/effect/set scoring and cross-addon parity as described in section 5. Do not regenerate from stale data and relabel it as current. AutoGear 1.5.0 includes the newer remediation and modeled quest/bag automation; it requires LibForeverGear and retains Pawn only as an optional comparison. The remediation document records offline results and outstanding live validation, not a certified scoring model.

Opening the collection provides project context only if the environment actually grants the necessary access. Verify writable roots and current source/installed versions before work; read-only access is not authorization to modify a sibling project or game installation. If sources or build data have changed, record a new dated checkpoint rather than treating historical findings as current.


## 12. Shared live scoring checkpoint - December 31, 2026

Current source: **LibForeverGear 0.2.2**, **AutoGear 1.5.0**, **ForeverAuction 0.1.13**. The existing build-70938 generated data has not been edited or relabeled.

### Data availability (phase 1 remains blocked)

- Rechecked installed build 1.60.1.71619, hotfix cache present. New private receipt: `LibForeverGear/.local/71619/source-receipt-2026-12-31.json`. The only world/hotfix SQL backups located in the local server backup directory are dated November 13; no decoded SQLite export was located under the local server collection. The installed AutoGear SavedVariables observed on disk contained no AGE1 evidence string.
- Next data acquisition gate: authorized current-build decoded export, or explicit partial in-game capture (`/ag evidence capture` and `/reload` with Pawn disabled). Do not regenerate the catalog using a falsely asserted build or promote partial observations to complete data.

### Implemented (phases 2, 3, 4 and 5, partial)

- `LibForeverGear/Core.lua` exposes canonical stat keys and identifies whether a channel-selected score actually contains a modeled contribution. `Live.lua` provides `ReadLiveStats` (exact-link validation and rejection of conflicting aliases), `ScoreLiveStats` (shared static/rating/weapon arithmetic with finite cap-budget validation), and `GetRatingChannel`. Wrong-channel-only ratings no longer masquerade as confirmed zero scores; equivalent aliases count once.
- AutoGear's high-level scorer now requires accessible item/set and item-spell metadata before scoring. Weapon DPS is required where the active weights value it; zero-DPS-weight weapons may be scored on modeled static stats. Known effects, enchants, sets, trinkets and relics still abstain. Absence of a reported item spell is not proof of absence of effects.
- ForeverAuction delegates exact-link stat arithmetic and tooltip DPS parsing to the canonical library, passes class/spec rating channels for equipped and offered items, and uses the canonical Bear weight profile instead of its independent Feral tank overlay (legacy Cat catalog view and saved selection preserved). Future catalog estimates use shared record arithmetic. Canonical and bundled runtime files synchronized.
- This is **arithmetic parity for equivalent weights and supported items**, not complete recommendation parity. ForeverAuction retains its racial adjustment, two-decimal rounding, older snapshot-component check and auction replacement/effect safeguards. AutoGear retains trained armor, eligibility and automation gates. Historical generator still uses the legacy no-channel shortlist score; whole-loadout cap, talent, effect, set and weapon speed models are not verified.

### Offline verification and installation

- Real Lua 5.1.5: syntax checked 69 Lua files; AutoGear armor 41, shared scoring 391 (plus 29,382 historical generated record parity checks), evidence 20, remediation 16. ForeverAuction phases 0/1/16A/16B/16C: 21,350 / 1,103 / 49 / 62 / 48. Python generator golden fixtures: 5; evidence/receipt unit tests: 8.
- Canonical library vs ForeverAuction bundle: 16/16 runtime files SHA-256 matched. Archive payloads verified by build tools: 27 files in `AutoGear/dist/AutoGear-1.5.0-LibForeverGear-0.2.2.zip`; 29 files in `ForeverAuction/dist/ForeverAuction-0.1.13.zip`.
- Installed copies at inspection: AutoGear 1.4.3 (2/11 source payload hashes matched; one missing file), LibForeverGear 0.2.1 (13/16 matched), ForeverAuction 0.1.12 (10/13 matched). **Source updated / runtime NOT updated.** The protected game AddOns folder is outside the writable root. Install both updated archives while WoW is closed, after backing up affected addon folders outside AddOns. Both archives include the same LibForeverGear 0.2.2. Retain SavedVariables and restart the client.
- No actual in-game test, current-build weight calibration or action-readiness certification performed. Next: capture current client observations and validate remaining gates; implement whole-loadout cap/effect models and reconcile racial, eligibility and snapshot rules between consumers with verified evidence.
