# Armor tier transition: swapping into the class's top armor type

> Historical 1.1.5 design. Superseded in 1.3.1: the default requires a positive score gain, forced tier transitions are opt-in, and the level-40 unlock requires positive training evidence. See [current accuracy audit](LIBFOREVERGEAR-ACCURACY-AUDIT-2026-12-30.md).

Status: implemented in 1.1.5. The rule, the reason label and the offline
checks below are in place. The in-game checks are still outstanding, and the
5% set-bonus assumption the design rests on is still unverified.

## Question

Warriors and paladins wear mail until plate is trained (level 40); hunters
and shamans wear leather until mail (level 40); every other class is fixed.
When the training happens, can AutoGear guarantee that the *proper* armor
ends up equipped, not just that heavier armor becomes allowed?

## What is implemented

`Core.lua`:

- `AG.ArmorSubclassOf(link)` returns the armor tier (1 cloth .. 4 plate), or
  nil for anything that is not tiered armor: weapons, shields, relics, misc
  armor such as rings and trinkets.
- `AG.BestArmorSubclass()` returns the heaviest tier the character may wear
  right now: trained proficiency passives first, then the class/level table
  `ARMOR_LEVEL` (mail at 40 for hunters and shamans, plate at 40 for paladins
  and warriors) when the passives are not readable.
- `AG.CanUseArmor(link)` rejects any candidate below that tier, so a lighter
  piece is never equipped while a heavier tier is available. Cloaks are
  exempt from the tier gate.

`Equip.lua`:

- `NS.CompareGear` detects the transition. When the candidate is top tier and
  the worn piece in that slot is a *lighter* armor subclass, the candidate
  counts as an improvement even when its raw score is lower. The action keeps
  the true (possibly negative) `gain` and carries
  `note = "Armor tier upgrade"`; ordinary upgrades carry `"Higher gear score"`.
- Among several top-tier candidates the highest score still wins, so the rule
  only changes the case where the worn piece is on the lighter tier.
- `SPELLS_CHANGED` and `PLAYER_LEVEL_UP` reset the proficiency caches and the
  refused-equip backoff, so training unblocks the swap on the next scan
  without a reload.

## Where the reason is visible

`Armor tier upgrade` appears in the options panel, in recommend-mode chat and
in `/ag test`. The automatic equip message (`Equipped <link>.`) and the
`/ag log` entry (`Bags: Equipped - <link>`) show the item link only, so a
tier swap is not distinguishable there from a plain score upgrade.

## Edge cases kept

- Worn slot empty: unchanged.
- No top-tier piece in the bags: nothing happens until one drops or is looted;
  the rescan on loot picks it up.
- Top tier vs top tier: the higher score still wins.
- Cloaks, shields, relics, rings, trinkets and weapons are not tiered and keep
  their own rules.
- Spellbook unreadable: `ARMOR_LEVEL` treats 40 as the unlock, so a ding-40
  can attempt the swap before the trainer visit. The refused-equip backoff
  covers the refusal, and `SPELLS_CHANGED` clears it once the passive is
  actually learned.

## Verification

Offline (lua5.1 against a stubbed client API; the harness is a scratch tool
and is not shipped in this repo):

- leather worn plus a lower-scored mail candidate at 40: the mail piece is
  chosen, labelled `Armor tier upgrade`, with the true negative gain;
- no upgrade when the worn item is better and on the same tier;
- cloaks, shields, tools and locked slots unaffected.

Still owed in game:

- on a level-40 warrior/paladin (or hunter/shaman) with a lighter piece worn
  and a top-tier piece in the bags, run `/ag test` before and after learning
  the passive, then confirm the rescan equips the heavier piece;
- confirm the 5% all-matching-set armor bonus. If Forever does not grant it,
  both the top-tier-only gate and this transition rule should be revisited.
