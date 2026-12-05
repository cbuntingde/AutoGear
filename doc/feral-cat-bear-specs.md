# Feral split: Cat DPS vs Bear tank (1.2.0)

Retrieved 2026-12-05. Installed client during this work: **1.60.1.71309**
(`.build.info` `wowf` row and `gx.log`); Interface 16001 still assumed to hold
(TOC unchanged) — not re-verified in game.

Before 1.2.0 AutoGear had one `DRUID_FERAL` entry with a hybrid weight set
(`Strength 1.0, Agility 1.0, FeralAp 0.55, Stamina 0.35, Armor 0.1`). That
underscores survivability for a bear and mixes a tank's stats into a cat's
score. Feral is now split into `FERAL_CAT` (DPS) and `FERAL_BEAR` (TANK).

## What Forever changed for Feral

The classic assumption "feral ignores weapon damage" no longer holds.

- **Weapon DPS drives paw damage in both forms.** Paw damage is normalized to
  `Weapon DPS * 2.5`; weapon speed and damage range do not matter. (Method,
  Timesaver, and a Wowhead guide comment agree.) — **Verified** (two
  independent sources, 2026-12-05).
- **Bear is a Stamina/Armor EHP tank.** Stamina is the first stat; Heart of the
  Wild adds +20% Stamina in Bear Form, and gear Armor is multiplied ~4.6x in
  Dire Bear Form. Defense is a modest gain; Dodge is not actively pursued.
  — **Verified** (Method, Timesaver, 2026-12-05).
- **Cat** wants crit, hit to the 8% cap, dodge/parry reduction to 6.5%, then
  haste; Agility and Strength are near-equal (Agility also adds crit/armor/dodge,
  Strength gives 2 AP/point). — **Verified** (Timesaver, 2026-12-05);
  "Agility above Strength" is the guide's stated practical preference.
- **Feral Attack Power** is not listed in Forever's feral stat tables; whether
  items still carry it is **Unverified**. The addon keeps a `FeralAp` weight
  (same value as `Ap`) so such items still score if present.

## Built-in weights (normalized)

The addon multiplies these by raw `GetItemStats()` quantities, so they are
relative, not EP. Cat is normalized to Agility = 1.0; Bear to Stamina = 1.0.

| Stat | Cat | Bear | Source |
|---|---:|---:|---|
| Agility | 1.0 | 0.33 | EP / EP ÷ 1.02 |
| Strength | 0.87 | 0.41 | EP 2.0 / EP 0.42 |
| Attack Power (`Ap`) | 0.43 | 0.19 | EP 1.0 / 0.19 |
| Feral AP (`FeralAp`) | 0.43 | 0.19 | assumed same as `Ap` (Unverified) |
| Stamina | 0.13 | 1.0 | EP 0.30 / EP 1.02 |
| Armor | 0.01 | 0.2 | EP 0.02 / EP 0.20 |
| Intellect | 0.05 | — | EP 0.10 (Cat) |
| Health | 0.02 | 0.08 | assumed / EP 0.08 |
| HitRating | 1.2 | 0.75 | 1% = 28 / 7.66 EP |
| CritRating | 1.4 | 0.45 | 1% = 32 / 4.58 EP |
| HasteRating | 0.6 | 0.28 | Cat assumed; Bear 1% = 2.83 EP |
| ExpertiseRating | 0.9 | 0.9 | Cat assumed; Bear 1% = 14.91 EP |
| DefenseRating | — | 0.45 | EP 0.45 per point |
| DodgeRating | — | 0.05 | Bear Dodge ≈ 0 EP (near-ignored) |

Per-rating conversion **assumption**: 1% hit/crit/haste ≈ 10 rating points at
level 60, used to turn the per-1% EP figures into per-rating weights. Forever
does not publish its rating-per-percent here. — **Unverified**; re-check if the
client data (`D:\wow-forever-server`, DBC/DB2) exposes the combat rating tables.

Bear has no Parry or Block weight: druids cannot parry or block in forms.

## Pawn scale mapping

Classic Pawn packs ship a single Druid Feral scale (`SpecID 2`). Both feral
entries carry `pawnSpecID = 2` so `PawnBridge.SuggestScale` resolves them to
that scale; Druid Restoration stays `SpecID 3` now that the class has four
entries. With Pawn loaded the built-in split therefore only changes the chosen
scale if the user packs separate Cat/Bear scales and pins one with
`/ag scale <name>`; otherwise both specs score on the same Feral scale. The
split's main effect is the built-in (Pawn-absent / uncached) weights.

## Name parsing

`/ag spec feral` and `/ag spec cat` resolve to Cat; `/ag spec bear` and
`/ag spec feral tank` resolve to Bear. A saved pre-1.2.0 `DRUID_FERAL` key is
kept valid and migrated to `DRUID_FERAL_CAT` at startup.

## Sources

- Method — Feral Druid Tank BIS, stats and EP weights:
  https://www.method.gg/wow-forever/class-guides/feral-tank-druid/bis-gear-and-stats
  (retrieved 2026-12-05)
- Timesaver — Feral Druid stat priority and level-60 weights:
  https://timesaver.gg/guides/wow-forever/druid/feral/stats
  (updated 2026-12-05, retrieved 2026-12-05)
- Wowhead Forever — Feral tank stat priority (page direct fetch 403; used
  search snippet only): https://www.wowhead.com/forever/guide/classes/druid/feral/stat-priority-pve-tank
- Mobalytics — Feral Cat and Feral Tank guides (snippets corroborate weapon
  DPS): https://mobalytics.gg/wow-forever/classes/feral-druid-guide

## In-game checks still owed

- `/ag spec druid bear` then `/ag test` on a druid with mixed gear: bear should
  prefer stamina/armor pieces over agility/crit pieces.
- Confirm the split entries show as "Druid Feral (Cat)" / "Druid Feral (Bear)"
  in the options dropdown.
- If Pawn is installed, `/ag status` should show the Druid Feral scale for both.
