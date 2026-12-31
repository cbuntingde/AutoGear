# Client evidence checkpoint — 2026-12-30

## Authoritative source discovery

The installed `wowf` client is **1.60.1.71619**. Its local `Cache/ADB/enUS/DBCache.bin` exists (12,416,331 bytes; last modified 2026-12-30 10:29:55 UTC). The cache SHA-256 at inspection was `676CF54EE39B09FBB1674C6647E65449C97ADDEDA43D67F51DB138DBC79F5EF8`.

The local receipt (`LibForeverGear/.local/71619/source-receipt.json`) records the actual SHA-256, build info and extraction log. The cache is a hotfix overlay, not a full item catalog. No cache bytes were redistributed or installed. The old MyServer Collector SavedVariables file was last updated December 1 and does not independently establish current build provenance.

The installed local TrinityCore map/DBC extractor (revision 133ad852d469+, November 16) was tried with `-i <WoW root> -o <local output> -e 10 -p wowf -l enUS -c 0`. It exited 1 with `FILE_NOT_FOUND` opening shared CASC storage and `No locales detected`. No current DB2 tables were produced. Direct GitHub access also failed DNS resolution when attempting to locate a newer extractor. Do not relabel the existing build-70938 catalog or SQL snapshot as current.

Relevant external references (research checked December 30):

- [ForeverDB verification](https://foreverdb.net/verify): reports build 71619 extraction with hotfixes, but no authorized full raw dataset was established here.
- [WoWSims game data exporter](https://github.com/wowsims/gamedata/blob/main/README.md): describes allocation-derived item stats and weapon damage; base armor is not computed in that export.
- [WoWSims Forever build provenance](https://github.com/wowsims/forever/blob/master/docs/spell_data/partial-updates.md): documents `BuildInfo` (`Version`, `Product`, `HotfixPush`). A matching decoded SQLite export can be inspected with our `inspect_client_source.py`; its metadata does not independently prove complete hotfix application.

The full refreshed authoritative catalog remains blocked. New evidence collection is explicitly **partial** and is not fed automatically into rankings.

## In-game verification preview

AutoGear **1.4.1**, LibForeverGear **0.2.1**. The verified local archive is:

`D:\wow-forever-addons\AutoGear\dist\AutoGear-1.4.1-advisory-LibForeverGear-0.2.1.zip`

Close WoW, back up installed AutoGear and LibForeverGear outside the AddOns folder, and expand both addon folders from the archive into `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`. Do not copy source development docs or change SavedVariables. Start the game and disable Pawn for baseline testing. Automatic equip and quest selection are still paused; no settings migration changes existing preferences.

Out of combat:

```text
/ag evidence capture
/ag evidence status
/reload
```

This reads equipped gear and up to 120 accessible, cached item links across worn gear and ordinary bags, and probes available `CR_*` rating indices at values 0, 10, 20, 40 and 100. The direct conversion API is `GetCombatRatingBonusForCombatRatingValue`; existence/signatures and Camelot combat-rating constant names were confirmed against the local Forever FrameXML documentation, but must still be tested in the actual client. Restricted or unavailable data are omitted or counted, never assigned invented values. Bonus values are in client API units and not necessarily percentages; they do not establish target-dependent caps or EP values. The capture records exact item strings, locations, raw item stats, metadata, known set IDs, uniqueness when the API returns it, single item spell ID when available, and tooltip-derived weapon damage if parseable. A zero spell ID only means that the item spell API returned no spell; it does not prove the absence of every proc. No tooltip text, character names, realm names or GUIDs are captured. Exact item strings are retained locally because variants matter. No background item scanning, automatic item requests or uploads are performed.

For a specific visible gear link, shift-click the item into the chat box after `/ag evidence item `, then press Enter. Open its tooltip first if data are uncached. This records a linked observation, not proof of ownership or obtainability. Use this for the December item spot checks. Keep `/ag evidence capture` snapshots across different class roles/levels (especially 39 and trained/untrained 40), and `/reload` after each. The most recent eight captures are kept in the account-level `AutoGearEvidenceDB` SavedVariables string. `/ag evidence clear` clears only that local evidence variable. Existing settings are unaffected.

## Offline validator

The captured account-level file is `...\_forever_\WTF\Account\<account>\SavedVariables\AutoGear.lua`. The validator reads only the explicit `AGE1:` string and parses bounded, strict Base64/JSON without executing Lua or reading character setting values into the report. It rejects mismatched builds, invalid/duplicate JSON fields, malformed item IDs, restricted/nonfinite values and inconsistent damage data.

From the collection root, substitute the actual account-local path and a new report filename:

```powershell
python LibForeverGear/tools/validate_evidence.py --input 'C:\Program Files (x86)\World of Warcraft\_forever_\WTF\Account\<account>\SavedVariables\AutoGear.lua' --build 71619 --baseline LibForeverGear/doc/catalog-70938.json --out LibForeverGear/.local/71619/observations-01.json
```

Repeat `--input` for different saved files. Report preserves exact variant evidence and distinguishes old-catalog ID coverage from current data completeness. It reports separate observed conversion curves per class/level/capture, and identifies divergent exact-link observations (including missing vs present fields). It never promotes these observations to base-item stats or automatically changes weights. A baseline report with Pawn disabled is required first, alongside independent in-game verification.

Optional decoded export gate: after obtaining an authorized SQLite extraction (e.g. local CASC decoder with hotfix overlay applied), use:

```powershell
python LibForeverGear/tools/inspect_client_source.py --wow-root 'C:\Program Files (x86)\World of Warcraft' --build 71619 --sqlite '<path-to-decoded-db>' --out LibForeverGear/.local/71619/decoded-receipt.json
```

The exporter must provide the exact version, `wowf` product and positive hotfix push in BuildInfo. Missing/empty item/effect/set/talent tables are flagged; raw rating table and relevant talent/skill data still require separate decoding/verification. This is an inspection gate only, not a generator adapter or production readiness flag. Keep raw extracted game material in `.local/`, never in a public release ZIP.

## Validation and remaining gate

- Lua 5.4.5 syntax and existing regression suites passed (41 armor, 313 shared scorer, 29,382 generated-record parity, 22,612 ForeverAuction checks).
- Evidence capture: 20 mocked Lua checks. Evidence parser and current-source receipt: 8 Python tests. Generator golden fixtures remain separate.
- Canonical/bundled LibForeverGear 16/16 runtime manifest files hash matched. Preview archive verified all 26 runtime payload files; no tool, test, cache, source catalog, or SavedVariables included.
- The user-installed game copies are currently AutoGear 1.4.0 (7/10 preview payload files match; one new file missing) and LibForeverGear 0.2.0 (13/16 match; one new file missing). This turn did not deploy the 1.4.1/0.2.1 preview. No in-game capture or current decoded dataset has been produced. Full database refresh, actual stat conversion/cap validation and automatic behavior acceptance remain pending.
