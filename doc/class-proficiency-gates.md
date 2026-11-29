# Class and spec proficiency gates

Status: implemented in 1.1.6 (weapon gate moved to client skill lines,
relic class binding, dual-wield off-hand gate, `SKILL_LINES_CHANGED`
handling). Offline harnesses pass; the in-game checks below are outstanding.

## Question

Which gear may each class actually equip on Forever, and how does the addon
avoid ever trying the wrong armor type or an untrained weapon? Earlier
versions trusted `IsEquippableItem` plus spellbook passives. A hunter with
Daggers trained still had AutoGear attempt a one-handed axe, which the
client refuses. That proved the spellbook passives are not a usable
proficiency source on Forever.

## What the client enforces

Forever enforces five separate systems. They are not interchangeable:

1. **Weapon proficiency** is a trainable *skill line* per character
   (Skills tab). Every weapon costs 10 silver except polearms (1 gold,
   level 20). Starting skills depend on race (an Orc hunter starts with
   bows, a Tauren hunter with guns). Racial weapon bonuses do not grant
   proficiency on Forever. Skill lines are therefore the only exact
   source: the addon reads the same list the client checks.
2. **Armor proficiency** is a class passive. Warriors/paladins wear mail
   from level 1 and train plate at 40; hunters/shamans wear leather from
   level 1 and train mail at 40; rogues/druids are leather; mages,
   priests, and warlocks are cloth. The addon equips only the character's
   top tier because Forever's 5% primary-stat bonus is assumed to require
   a full matching set (unverified in game).
3. **Shield proficiency** is class-wide (warrior, paladin, shaman).
   AutoGear never starts a sword-and-board setup and never gives a shield
   to a dual-wielding or 2H character.
4. **Dual wield** is the client's `CanDualWield()` answer. Off-hand
   *weapons* are only considered when it is true; held-in-off-hand items
   (orbs, books) do not need it.
5. **Relics** are class-bound: libram paladin, idol druid, totem shaman.
   The client refuses any other class.

Specs do **not** add equipping restrictions in Forever. Proficiency is
class-wide; a spec changes how a weapon is used (Enhancement's two-hand
ability, feral combat's skill line), never whether it can be worn. So the
gates below are class gates, applied identically to every spec.

## Reference matrix

From the Nov 2026 Forever weapon-trainer guide, cross-checked against the
Wowhead Classic weapon-skills guide. Treat it as documentation, not as the
gate: the addon reads the live skill lines because training and race make
each character different.

| Class | Weapon skills a trainer can teach | Top armor tier | Shield | Dual wield | Relic |
| --- | --- | --- | --- | --- | --- |
| Warrior | All except wands | Plate (40) | yes | yes | - |
| Paladin | 1H/2H axes, 1H/2H maces, polearms, 1H/2H swords | Plate (40) | yes | no | libram |
| Hunter | 1H/2H axes, polearms, 1H/2H swords, staves, daggers, fists, bows, guns, crossbows, thrown | Mail (40) | no | no | - |
| Rogue | 1H axes, 1H maces, 1H swords, daggers, fists, bows, guns, crossbows, thrown | Leather | no | yes | - |
| Priest | 1H maces, staves, daggers; wands from level 1 | Cloth | no | no | - |
| Mage | 1H swords, staves, daggers; wands from level 1 | Cloth | no | no | - |
| Warlock | 1H swords, staves, daggers; wands from level 1 | Cloth | no | no | - |
| Shaman | 1H axes, 1H/2H maces, 1H/2H axes, staves, daggers, fists | Mail (40) | yes | no | totem |
| Druid | 1H/2H maces, polearms, staves, daggers, fists | Leather | no | no | idol |

Forever-specific changes versus Classic: rogues can train one-handed
axes, druids can train polearms, shamans get two-handed axes and maces,
and paladins still cannot use daggers. Wands cannot be trained by anyone;
only the three caster classes start with them.

## Runtime design

`Core.lua`:

- `AG.CanUseWeapon(link)` maps the item subclass to skill-line ids
  (43 swords, 44 axes, 45 bows, 46 guns, 54 maces, 55 2H swords, 136
  staves, 160 2H maces, 172 2H axes, 173 daggers, 176 thrown, 226
  crossbows, 228 wands, 229 polearms, 162 fists/unarmed) and checks them
  against `C_SkillInfo.GetNumSkillLines()` / `GetSkillLineInfo(index)`
  (`SkillLineAttributes.skillID` and `.name`). Fallback ladder: skill
  lines, then spellbook passives, then permissive with the refused-equip
  backoff covering mistakes. Subclasses with no proficiency gate
  (fishing pole, warglaive, generic) are left to other rules.
- `AG.CanUseArmor(link)` rejects lower armor tiers, exempts cloaks and
  non-tiered armor, and class-binds relics. `AG.BestArmorSubclass()`
  reads the trained passives first, then the class/level table
  (`ARMOR_LEVEL`).
- `AG.CanDualWield()` wraps the client global.
- `AG.ResetSpellbookCache()` reports whether the skill-line *id set*
  changed, so a profession skill-up does not clear the refused-equip
  backoff but learning a weapon does. `SKILL_LINES_CHANGED` is routed to
  the rescan alongside `PLAYER_LEVEL_UP` and `SPELLS_CHANGED`.

`Equip.lua` applies `CanUseArmor` -> `CanUseWeapon` before scoring, skips
`INVTYPE_WEAPONOFFHAND` without dual wield, and keeps the shield rule.
`Quest.lua` applies the same gates so a reward the class cannot use is
never picked.

## Evidence

- Client UI source (snapshot 70938): `SkillsFrame.lua` enumerates the
  weapon skill-line ids used above; `SkillInfoDocumentation.lua` defines
  `SkillLineAttributes{skillID,name,isHeader,...}` and
  `GetSkillLineInfoByID`.
- Offline harnesses (lua5.1, stubbed client): hunter with daggers only ->
  1H axe blocked, dagger allowed; axe training detected as a change;
  rank-only change ignored; relic class binding; dual-wield gate; armor
  tier table at 20/40; permissive mode when no proficiency source is
  readable.

## Outstanding in-game checks

- Hunter with Daggers trained but not Axes: put a 1H axe and a dagger in
  the bags, run `/ag test`; the axe must be counted under `skill=` and
  never be "would equip".
- Confirm the Skills tab lists a trained weapon immediately after buying
  it (no reload) and that AutoGear rescans without a reload.
- Paladin/druid: libram vs idol is skipped/considered correctly.
- Level-40 hunter/shaman: mail passive learned at the trainer, then
  `/ag test` shows the tier swap.
- Confirm the 5% all-matching-set armor bonus; if it does not exist, the
  top-tier-only rule should be revisited.

## Sources

- WoW Forever Weapon Trainers Guide (ConquestCapped, updated 12 Nov
  2026): https://conquestcapped.com/guides/wow-forever/wow-forever-weapon-trainers/
- Wowhead Classic weapon-skill guide (2024): https://www.wowhead.com/classic/guide/classic-wow-weapon-skills
- Wowhead Forever spell 750 (Plate Mail: warriors/paladins learn at 40;
  fetched only as a search summary, the page itself blocks automated
  fetches): https://www.wowhead.com/forever/spell=750/plate-mail
- Blizzard forum thread on the level-40 armor transition (Sep 2026):
  https://us.forums.blizzard.com/en/wow/t/system-flaw-the-level-40-armor-penalty-heavy-classes-are-mathematically-punished-by-transmog-rules/2362711
- Blizzard forum thread on racial weapon skills (Forever, Sep 2026):
  https://us.forums.blizzard.com/en/wow/t/racial-weapon-skills-in-wow-forever-should-also-grant-proficiency-in-that-weapon-type/2350508