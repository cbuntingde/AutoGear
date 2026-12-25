# Keep a worn tool (fishing pole etc.) from being swapped back

Status: implemented in 1.3.0 as `toolHold` ("Keep worn tools equipped",
default ON). Offline harness passes; the in-game checks below are
outstanding. Feasibility assessed 2026-12-25 against installed client
1.60.1.71619 (Interface 16001).

## Question

Can AutoGear get an option so that while a fishing pole (or similar
profession tool) is equipped, it stops equipping the original weapon back?

## Root cause (VERIFIED from code)

`skipTools` only filters *candidates*. A worn tool is still scored as if it
were a combat weapon:

- `Equip.lua:34` `IsProfessionTool(link)` (IDs plus name patterns, e.g.
  `fishing`) is checked only when evaluating a bag or reward item
  (`Equip.lua:146`).
- `Equip.lua:153` reads the worn main hand (`Worn(16)`) and compares it to
  each candidate with the same scorer (`Equip.lua:186-189`). With no Pawn
  scale, weapons are scored by item level (`Core.lua:795-799`); with Pawn,
  by the scale. Either way a fishing pole scores far below the real weapon.
- Equipping the pole fires `PLAYER_EQUIPMENT_CHANGED` (`Core.lua:912`,
  routed at `Core.lua:942`), which debounces 0.6 s into `RunScan`
  (`Equip.lua:365-384`, `Equip.lua:325`). The real weapon just moved to the
  bag, so it beats the pole, is picked as the best upgrade, and in
  `automatic` mode is equipped back via `AG.EquipAction` (`Core.lua:347`).
  Re-equipping the pole repeats the loop, which is the "keeps switching"
  behavior reported in game.
- The same worn-tool comparison feeds `Quest.lua:30` (`CompareGear` is
  shared), so a quest reward weapon is also wrongly weighed against the
  pole while fishing. In `recommend` mode the user only sees
  "Recommended upgrade" spam instead of an auto-equip, but the false
  comparison is the same.

## Option

One checkbox, default ON, in `Gear Rules` next to the existing tool
setting: **"Keep worn tools equipped"** (key `toolHold`; slash
`/ag toolhold on|off`).

When ON and a worn item in a weapon slot (16 or 17) is a profession tool:

- All weapon candidates are skipped with the scan reason
  `"Profession tool equipped"`.
- Everything else (armor, rings, trinkets, quest reward armor) keeps
  working normally. No full pause.
- The rule is stateless: the moment the pole leaves the slot,
  `PLAYER_EQUIPMENT_CHANGED` triggers a normal scan and the stowed weapon
  can be re-equipped automatically as usual.

When OFF, current behavior (swap back) stays.

## Runtime design

- `Equip.lua`: export `IsProfessionTool` as `NS.IsProfessionTool` so the
  check is shared; add a worn-tool check in `NS.CompareGear` after
  `Worn(16)`/`Worn(17)` (`Equip.lua:153`): if `AutoGearDB.toolHold ~= false`
  and the worn main or off hand is a profession tool, return
  `nil, "Profession tool equipped"` for any candidate whose slots include
  16 or 17.
- `Core.lua`: add `toolHold = true` to `DEFAULTS` (`Core.lua:387`) and
  `"toolHold"` to `SETTING_KEYS` (`Core.lua:400`) so it inherits per class
  and saves per character; add `/ag toolhold on|off` next to `/ag tools`
  and one line in `/ag status`.
- `UI.lua`: one `Setting("toolHold", ...)` checkbox in `Gear Rules`
  (`UI.lua:239-247`).
- No new client API and no new events: detection reuses `GetInventoryItemLink`
  + `AutoGear.GetItemInfo` + the existing tool IDs/name patterns. A worn
  item's data is normally already cached, so name matching resolves
  immediately (INFERRED; confirm in game).
- README: one bullet under the rules list and the slash-command table.

## Rejected alternatives

- **Auto-lock slot 16 while a tool is worn**: writes saved state
  (`lockedSlots`) that goes stale on crash or `/reload` while fishing.
- **Pause all bag automation while a tool is worn**: needlessly blocks
  armor/jewelry upgrades during long fishing sessions.
- **Widen name patterns only**: does not touch the actual cause.

## Edge cases

- One-hand tools (skinning knife, blacksmith hammer) occupy slot 16 like
  the pole, so the same gate covers them; the name/ID list already spans
  fishing, skinning, mining, blacksmith, spanner and enchanting rod.
- Picking the original weapon up again, or an empty main hand after
  swapping out the pole, resumes normal scans.
- A tool whose name is not yet cached and is not in `TOOL_ITEM_IDS` would
  be treated as a normal weapon for that tick; low risk, verify.

## Offline verification (2026-12-25, lua5.1 stub harness)

`NS.CompareGear` loaded with a stubbed client: 2H fishing pole worn, 2H
sword in bags, `lockWeapons = false`.

- `toolHold` on (or unset): blocked, reason `Profession tool equipped`.
- `toolHold` off: candidate returned for slot 16 (old swap-back).
- Tool worn, armor candidate: still offered (slot 5); ranged weapon still
  offered (slot 18).
- Tool in bags with `skipTools` on: still `Profession tool`.
- `luac`/`loadfile` syntax check on all Lua files and `validate-toc.py`:
  pass (Interface 16001).

## Outstanding in-game checks

- Equip a fishing pole in `automatic` mode with `toolHold` ON: no swap
  back after 2-3 s; `/ag test` lists the stowed weapon as
  `Profession tool equipped`.
- Swap the pole out: the original weapon is re-equipped and a real upgrade
  is still taken when it exists.
- While the pole is equipped, a quest offering a weapon reward records the
  weapon under `Profession tool equipped` and armor rewards still compete.
- Options window checkbox and `/ag toolhold on|off` persist per character.

## Sources

- AutoGear source at 1.3.0 (`Equip.lua`, `Core.lua`, `Quest.lua`, `UI.lua`).
- Installed client 1.60.1.71619 (`.build.info` wowf row and `gx.log`),
  Interface 16001 per `AutoGear.toc`.
