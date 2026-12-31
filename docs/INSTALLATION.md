# Installation and troubleshooting

AutoGear 1.5.0 is a World of Warcraft: Forever addon (1.60.1, Interface 16001, game type `camelot`). It requires the companion library LibForeverGear 0.2.2 in the same AddOns directory.

## Target locations

| Role | Path |
| --- | --- |
| Canonical source | `D:\wow-forever-addons\AutoGear` (this repository) |
| Sibling library source | `D:\wow-forever-addons\LibForeverGear` (0.2.2) |
| Runtime destination | `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\AutoGear` |
| Runtime dependency destination | `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\LibForeverGear` |
| Verified installed client build | 1.60.1.71619 (`.build.info` `wowf` row / `gx.log`, re-checked 2026-12-31) |

The game directory is a deployment destination only. Never edit or develop directly in it.

## Build the runtime bundle

Close WoW first. The bundle builder reads both addons from the collection root, so `AutoGear` and `LibForeverGear` must be sibling directories. From the AutoGear repository root with Python 3:

```powershell
python tools/build_preview.py --replace
```

This writes `dist/AutoGear-1.5.0-LibForeverGear-0.2.2.zip` (current local build on Windows with Python 3.14.7 / zlib-ng 1.3.1: 29 files, 983,713 bytes, SHA-256 `faa1eb6a6dc853110ed07064bdc5730a20223be234b18b022f45f43c8938fe61`). The archive's uncompressed file list and bytes are verified by the script and are identical across platforms, but the compressed ZIP size and SHA-256 depend on the Python/zlib build that writes it (CI on Linux with Python 3.15.3 verifies the same 29 files in a 1,009,469-byte archive with a different compressed SHA-256, recorded in [STATUS.md](../STATUS.md)). The script:

- parses both TOCs, requires a `major.minor.patch` version and validates every manifest path (relative, inside the addon directory, allowed suffix `.lua`/`.toc`/`.xml`/`.tga`);
- requires `AutoGear_Camelot.toc` to be byte-identical to `AutoGear.toc`;
- adds `Media/AutoGearIcon.tga` and each addon's `LICENSE` (both required in the bundle);
- packs deterministic ZIP entries (1980-01-01 timestamps, deflate level 9) under two top-level folders and verifies archive integrity, the exact file list and byte-for-byte payload equality before replacing an existing archive (required with `--replace`).

Bundle contents:

```text
AutoGear/
  AutoGear.toc
  AutoGear_Camelot.toc
  Specs.lua
  PawnBridge.lua
  Core.lua
  Evidence.lua
  Quest.lua
  Equip.lua
  UI.lua
  Minimap.lua
  Media/AutoGearIcon.tga
  LICENSE
LibForeverGear/
  LibForeverGear.toc
  Core.lua
  Live.lua
  Evidence.lua
  Data/Races.lua
  Data/Class_1_Warrior.lua
  Data/Class_2_Paladin.lua
  Data/Class_3_Hunter.lua
  Data/Class_4_Rogue.lua
  Data/Class_5_Priest.lua
  Data/Class_7_Shaman.lua
  Data/Class_8_Mage.lua
  Data/Class_9_Warlock.lua
  Data/Class_11_Druid.lua
  Data/Weights.lua
  Data/Consumables.lua
  LICENSE
```

`dist/` is ignored by Git. These are locally built bundles, not published downloads unless a GitHub release attaches them. GitHub's auto-generated "Source code" archives are not runtime packages — do not extract them into AddOns.

## Fresh install

1. Exit WoW completely before changing files in AddOns.
2. Build or obtain the runtime bundle above (or install LibForeverGear 0.2.2 separately and copy the AutoGear runtime files).
3. Extract the bundle into `World of Warcraft/_forever_/Interface/AddOns/` preserving both top-level folders. Confirm `AddOns/AutoGear/AutoGear.toc` and `AddOns/LibForeverGear/LibForeverGear.toc` exist directly inside `AddOns`, with no extra nesting.
4. Restart the client and enable **AutoGear** and **LibForeverGear** in the AddOns list at character selection. With `## Dependencies: LibForeverGear`, AutoGear loads after the library.

Do not copy `docs/`, `doc/`, `tests/`, `tools/`, `.github/`, `.local/`, `dist/` or Git metadata into the game directory.

## Upgrade an existing copy

Close WoW. Back up the existing `_forever_/Interface/AddOns/AutoGear` folder outside AddOns (or rely on version control), replace it with the new runtime folder, and update LibForeverGear to 0.2.2 as well. AutoGear stores per-character settings in `AutoGearDB` and opt-in evidence captures in `AutoGearEvidenceDB`; schema-4 migration preserves legacy profiles automatically, so saved variables do not need to be deleted. If you want to discard local evidence captures, run `/ag evidence clear` before updating or clear `AutoGearEvidenceDB` manually.

## Verify an installation

The installed runtime files must match the source runtime payload. From PowerShell:

```powershell
$source = "D:\wow-forever-addons\AutoGear"
$runtime = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\AutoGear"
$files = @("AutoGear.toc", "AutoGear_Camelot.toc", "LICENSE", "Media\AutoGearIcon.tga") +
  (Get-Content "$source\AutoGear.toc" | Where-Object { $_ -match '\.lua$' })
foreach ($file in $files) {
    $src = (Get-FileHash (Join-Path $source $file) -Algorithm SHA256).Hash
    $dst = (Get-FileHash (Join-Path $runtime $file) -Algorithm SHA256).Hash
    if ($src -ne $dst) { Write-Output "MISMATCH $file" }
}
```

The current install state is recorded in [STATUS.md](../STATUS.md). Also verify the sibling library against its own `docs/INSTALLATION.md` procedure; AutoGear's `/ag status` prints the library's accuracy reason and builds as a quick runtime check.

## Dependency declaration

AutoGear requires LibForeverGear (`## Dependencies: LibForeverGear`) and optionally integrates with Pawn (`## OptionalDeps: Pawn`). In-game checks:

```lua
/run print(AutoGear and AutoGear.version, LibForeverGear and LibForeverGear.VERSION)
/run print(LibForeverGear and LibForeverGear.GetAccuracyStatus().reason)
```

## Troubleshooting

| Symptom | Check |
| --- | --- |
| AutoGear missing from the AddOns list or disabled with a dependency warning | Both `AddOns/AutoGear/AutoGear.toc` and `AddOns/LibForeverGear/LibForeverGear.toc` must exist directly under `AddOns`; client restarted after extraction; `## Interface: 16001` |
| `/ag status` shows "Shared scorer unavailable" | LibForeverGear is missing or not loaded; confirm `LibForeverGear.VERSION` is `0.2.2` |
| `/ag status` shows "Manual comparison only" under the scorer | A Pawn scale is pinned or the library scorer is unavailable; `/ag scale auto` returns to the shared engine |
| Nothing equips automatically | Confirm Forever 16001, quest/bag mode is `automatic`, spec is selected and matches the active spec, BoE items are off by default, the slot is not protected, bag item is not locked, and there is positive score gain; check `/ag log` and the Activity tab |
| Quest reward not auto-claimed | An incomplete comparison, unmodeled choice, required payment, combat state, or unconfirmed previous claim makes the claim manual; the status line explains which |
| Status says "Paused in combat" | Bag scans and quest claims resume on `PLAYER_REGEN_ENABLED` |
| Status says "Waiting for item data" | The client has not cached item data yet; the addon waits up to 8 s for quest choices and re-scans when `GET_ITEM_INFO_RECEIVED` fires |
| Equip attempts keep failing for one item | The link is in refusal backoff (2, 4, 8, 16, up to 30 minutes); training the armor/weapon skill or leveling resets it |
| Settings look wrong or character name unavailable at login | Ensure the full `Name Surname` is readable; `/reload` once the client has a name; inspect per-character keys in `AutoGearDB.chars` |
| Pawn comparison unavailable | Pawn is optional; run `/ag pawn` for step-by-step detection; unpin with `/ag scale auto` |
| Evidence capture refused | Must be out of combat, Interface 16001, LibForeverGear evidence APIs present, and the item link cached (open its tooltip and retry) |
| Bundle build fails with invalid/missing path or "Camelot manifest differs" | Keep `AutoGear_Camelot.toc` identical to `AutoGear.toc`, keep only manifest files in the payload, and check out `LibForeverGear` as a sibling directory |
| Permission denied writing AddOns | Use an authorized session; do not bypass permissions |

Never delete SavedVariables or WTF folders to solve addon errors; back them up outside AddOns if needed. For bugs see [CONTRIBUTING.md](../CONTRIBUTING.md); for security issues see [SECURITY.md](../SECURITY.md).
