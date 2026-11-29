# Armor tier transition: swapping into the class's top armor type

Status: implemented in 1.1.5 (tier rule in `Equip.lua`'s single-slot branch,
helpers in `Core.lua`; the in-game checks below are still outstanding).

## Question

Warriors and paladins wear mail until plate is trained (level 40), hunters
and shamans wear leather until mail (level 40), and every other class is
fixed. When the training happens, can AutoGear guarantee that the *proper*
armor ends up equipped, not just that heavier armor becomes allowed?

## What already works (as of 1.1.4)

- The armor gate is authoritative and shared by both paths
  (`Core.lua:112-169`, used at `Equip.lua:172` and `Quest.lua:24`). It reads
  the trained proficiency passives from the spellbook, with the class/level
  table (`ARMOR_LEVEL`) as fallback when the passives are not readable.
- Transitions are detected: `SPELLS_CHANGED` (training) and
  `PLAYER_LEVEL_UP` both rescan and reset caches (`Core.lua:750,770`,
  `Equip.lua:297`). Training mail/plate unblocks the heavier pieces on the
  next scan without a reload.
- Lighter-tier *candidates* are never equipped while a heavier tier is
  available, which is what preserves the 5% primary-stat set bonus that
  Forever grants only when every armor piece matches the class's type
  (the assumption this design rests on; stated in README, not verified
  offline).
- Quest rewards already restrict scoring to the top tier, so a choice
  between mail and plate at 40 only considers plate.

## Gap

The gate only filters candidates. It does not force worn lighter pieces out:

- Worn gear is scored by `AutoGear.Score` regardless of tier
  (`Equip.lua:78-83`), and a single-slot armor comparison is plain
  `cand > eq` (`Equip.lua:231`). After training plate, a well-itemized mail
  chest still beats a poor plate chest, so the character can stay in a mixed
  set indefinitely and forfeit the 5% bonus.
- The bonus is not part of the score, so no score comparison can represent
  "one mixed piece costs 5% of your primary stat".

## Proposed fix (small)

1. Expose the tier helpers from Core: `AG.ArmorSubclassOf(link)` (armor
   class only, 1-4) and a no-argument `AG.BestArmorSubclass()` wrapper.
2. In `FindBestUpgrade`'s single-slot armor branch (`Equip.lua:231`), when
   the candidate is top tier and the worn item in that slot is a *lighter*
   armor subclass, treat the worn score as `-1` (empty) for comparison
   purposes. Among several top-tier candidates the highest score still
   wins, so behavior is unchanged except that a tier transition always
   resolves.
3. Count these swaps separately (`report.armor`, plus a `tier=` note or log
   line like `via tier upgrade: mail -> plate`) so `/ag test` and `/ag log`
   explain why a lower-scored item was equipped.
4. Leave everything else alone: cloaks, shields, off-hand, fingers,
   trinkets, and weapons are not tiered and keep their current rules.

Not doing: buying or training proficiencies, equipping lighter tier for
better raw stats, or changing the quest gate (already top-tier only).

## Edge cases to keep

- Worn slot empty: unchanged (`-1`).
- No plate/mail in bags when the tier unlocks: nothing happens until a
  piece drops or is looted; the rescan on loot will pick it.
- Plateau: a level-40 warrior with only mail in bags keeps mail; the rule
  only fires when a top-tier candidate exists.
- Spellbook unreadable: the `ARMOR_LEVEL` fallback already treats 40 as the
  unlock, so ding 40 can attempt the swap before the trainer visit; the
  refused-equip backoff (1.1.4) covers the failure, and `SPELLS_CHANGED`
  clears it once the passive is actually learned.

## Verification plan

- Offline harnesses (lua5.1, stubbed API like `test_core.lua`):
  - mail worn, plate candidate with lower score -> plate chosen;
  - plate worn, mail candidate -> never chosen (gate already blocks);
  - top tier vs top tier -> higher score still wins;
  - cloaks/shields unaffected.
- In game: on a level-40 warrior/paladin (or hunter/shaman) with a mail
  (leather) piece worn and a plate (mail) piece in bags, run `/ag test`,
  learn the passive, confirm the rescan equips the heavier piece, and check
  `/ag log` shows the tier reason.
- Confirm the 5% set-bonus claim in game before relying on it; if Forever
  changed this rule, the tier-priority rule should be revisited.