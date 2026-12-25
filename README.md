# AutoGear (WoW Forever 1.60.1 / Interface 16001)

Automatically gears your character for the spec **you** choose:

- **Quest rewards** — when a quest offers a choice, AutoGear compares each eligible
  option to your worn gear and can claim the best upgrade for your spec.
- **Bag upgrades** — after loot, AutoGear scans your bags and equips the
  single biggest upgrade (then converges on the rest via follow-up scans).
- **Pawn integration** — Pawn scores are the source of truth whenever Pawn
  can score the full comparison. Built-in per-spec weights score `GetItemStats()`
  when Pawn cannot score all the items in that decision.

## Requirements

- WoW Forever client `1.60.1.x` (`_forever_`, Interface `16001`).
- Optional but recommended: [Pawn](https://www.curseforge.com/wow/addons/pawn)
  `2.14+` (Forever file, also Interface `16001`).

## Install

Copy this folder to:

```text
World of Warcraft/_forever_/Interface/AddOns/AutoGear
```

Enable it on the character-select AddOns list, then `/reload` in game.
Use [BugSack + BugGrabber](https://www.curseforge.com/wow/addons/bugsack)
to catch errors, and check `_forever_/WTF` for the `AutoGearDB` saved
variable after a `/reload` (logout saves it to disk).

## Usage

| Command | What it does |
|---|---|
| `/ag status` | Character, spec, Pawn scale, toggles |
| `/ag spec <class> <spec>` | e.g. `/ag spec mage frost`, `/ag spec pal ret` — 28 specs, with Druid Feral split into Cat DPS and Bear tank (`/ag spec druid bear`) |
| `/ag scale list` | Visible Pawn scales (localized names) |
| `/ag scale <name>` / `/ag scale auto` | Pin a Pawn scale (localized or internal name) or follow the spec |
| `/ag quest on\|off\|recommend` | Auto-pick best quest reward (default ON) |
| `/ag equip on\|off\|recommend` | Auto-equip bag upgrades (default ON) |
| `/ag binds on\|off` | Also auto-equip bind-on-equip (default OFF) |
| `/ag weapons lock\|free` | Keep 1H+shield vs 2H setup (default lock) |
| `/ag tools on\|off` | Never auto-equip skinning/fishing/etc. tools (default ON) |
| `/ag toolhold on\|off` | Keep a worn fishing pole/tool equipped instead of swapping weapons back (default ON) |
| `/ag minimap on\|off` | Show the minimap button (default ON) |
| `/ag pawn` | Diagnose Pawn detection step by step |
| `/ag log [n\|clear]` | Show the last n internal log lines (default 15) |
| `/ag test` | Score open quest choices / bags with the current setup |

In bag recommendation mode, chat shows the item link, score change, and reason when the recommendation changes. Disable chat notifications for a quieter experience. Slash commands still show their replies.

## Per-character settings

Every setting is stored per character: spec, Pawn scale, every toggle, the
minimap position, and that character's log. Switching characters does not
change what the previous one had configured.

On Forever the key is the character's full name (`Name Surname`), because
that is what the server treats as unique; on other clients it is
`Name - Realm`. Earlier versions keyed by first name + realm, which merged
characters that share a first name and split one character across two
profiles (the empty realm at login made that worse). Version 1.1.2 migrates
those profiles into the full-name key once, preferring a profile whose spec
matches the character's class and deleting the merged duplicates.

The first time a character is seen, its shared toggles (quest/equip/BoE/
weapons/tools/tool hold/minimap/chat) are copied from another character of the same
class if one exists; the spec and scale are matched fresh for the new
character.

The saved file now looks like:

```lua
AutoGearDB = {
  schema = 3,
  activeKey = "Name Surname",
  chars = {
    ["Name Surname"] = { class = "HUNTER", specKey = "HUNTER_BM", ... },
  },
}
```

## Debugging

- The addon keeps its own log (quest picks, equip attempts, Pawn state) in
  each character's `log`, capped at 120 lines. View it with `/ag log`; to
  copy it, open
  `World of Warcraft/_forever_/WTF/Account/<account>/SavedVariables/AutoGear.lua`
  after a logout or `/reload` (SavedVariables only flush to disk then).
- `/ag test` previews an upgrade and lists why items were skipped. The same
  breakdown appears in the Activity tab.
- The reward picker only runs while the turn-in reward panel is open. Progress
  kills and loot do not trigger it: the quest APIs keep returning the last
  accepted quest, so checking the choice count alone was not enough.
- A quest reward that can't be taken (bags full, lag) is retried every ~1.2 s
  while the dialog stays open, and again on later events, but at most 3 times
  per quest — then it stops and says why.
- Equipping prefers slot-targeted APIs and falls back to using the bag item
  directly (the same call BagBrother/Scrap use). Finger/trinket upgrades must
  beat both slots when only the fallback exists.
- If the client silently refuses an equip (unique-equipped second ring,
  proficiency, level), only that item link is backed off, escalating on each
  further refusal: 2 minutes, 4, 8, up to 30 minutes. A one-off refusal clears
  quickly; an item that is genuinely unusable ends up retried only every 30
  minutes. Training a skill or leveling resets the backoff. Other upgrades keep
  being evaluated. A successful equip is checked against the destination slot.

The addon compartment button, the minimap button (left-click), or `/ag`
opens the options panel, which is also listed under Interface > AddOns.
Use **Overview** to preview an upgrade with **Scan Bags**, **Settings** to
choose off, recommend or automatic independently for quests and bags and
protect specific equipment slots, and **Activity** to see decisions and scan
details. Scan Bags is a preview even with automatic bag equipping enabled.
Right-click the minimap button to run `/ag test`; drag it to reposition.

## How it picks

1. Pawn ready + scale chosen (pinned or auto-matched from your spec) →
   `PawnGetItemData` + `PawnGetSingleValueFromItem`. Auto-matching reads the
   scale's ClassID/SpecID metadata, so a Retribution paladin gets Pawn's
   Retribution scale, not the first class scale.
2. Otherwise → built-in weights for your spec (`Specs.lua`) over
   `GetItemStats()`. Armor is read from `RESISTANCE0_NAME`; spell damage,
   healing, mp5/hp5, and per-school damage use the client's current constant
   names (normalized, so spelling drift doesn't zero a stat).
3. Rewards/items that are not equipment (bags, tokens, "no item link" choices)
   simply score nothing and are never picked. Gear is gated on equippability,
   required level, armor type, and weapon proficiency: only the heaviest armor
   tier the character has actually trained is used (cloth → leather → mail →
   plate, so a hunter wears leather until mail and a paladin mail until plate).
   Lighter tiers are skipped even though the client allows them, because
   Forever grants its 5% primary-stat armor bonus only when every piece matches
   the class's type. Cloaks and miscellaneous armor are exempt from the tier
   gate. Weapons the character has never trained (a low-level paladin and a
   two-handed sword) are skipped, because the client refuses the equip.
   Weapon proficiency is read from the character's skill lines — the same
   list the Skills tab shows and the client enforces — with the spellbook
   passives as fallback, so a hunter without the Axes skill never tries an
   axe even though `IsEquippableItem` says it fits. Relics are class-bound
   (libram paladin, idol druid, totem shaman), and off-hand weapons are only
   considered when the client reports dual-wield ability; held-in-off-hand
   items stay allowed. Proficiency is class-wide on Forever — specs change
   how gear is used, not what can be equipped. None of this reads the
   client's "Usable" flag (false for ordinary gear on Forever).
   When a class trains a heavier tier (mail at 40 for hunters/shamans, plate
   for warriors/paladins), a worn piece still on the lighter tier is replaced
   by any top-tier piece in the bags, even one with a lower raw score, so the
   5% all-matching-set bonus is restored instead of waiting for a lucky drop.
   The options panel, recommend-mode chat and `/ag test` label these as
   `Armor tier upgrade`; the automatic equip message and `/ag log` show only
   the item link.
4. Quest: highest eligible gain over worn gear wins. If any choice is still
   waiting for item data after a short wait or there is no eligible upgrade,
   the choice stays manual. Gear above the character's current level stays
   available for manual selection.
5. Bags: highest gain over worn wins; 2H is compared against main+offhand
   combined; fingers/trinkets against the weaker slot; never in combat
   (`InCombatLockdown`), one equip per scan, bind-on-equip skipped unless
   `/ag binds on`.
6. Weapon setup stays put by default: a 2H never replaces your weapon+shield
   (or vice versa) unless `/ag weapons free`.
7. Profession tools (skinning knife, mining pick, fishing poles, …) are never
   auto-equipped unless `/ag tools off`.
8. Shields are only considered for warrior, paladin, and shaman, and only to
   replace a shield already worn next to a one-hand weapon. Auto-equip and the
   quest picker never start a sword-and-board setup, and never give a shield to
   a dual-wielding or 2H character.
9. A worn profession tool (fishing pole, skinning knife, …) is left alone
   unless `/ag toolhold off`: while one is in a weapon slot, weapon candidates
   are skipped with the reason `Profession tool equipped`, so the stowed
   weapon is not swapped back mid-fishing. Armor, jewelry and quest picks keep
   working, and normal weapon upgrades resume as soon as the tool is removed.

## Limitations

- Built-in weights score item stats. `GetItemStats` exposes no weapon DPS, so
  without Pawn weapons are scored by item level instead (the candidate and the
  worn weapon use the same proxy, so the per-slot comparison stays
  consistent). That ranks higher item-level weapons above lower ones, but it
  does not know one weapon is a better fit for your spec. With Pawn loaded,
  the scale score includes weapon DPS and spec-specific value.
- Regular one-handers can upgrade the off hand when dual wielding and exact
  slot targeting is available. Automatic swaps consider one bag item at a
  time, including the worn off hand in comparisons against two-hand weapons.

## Files

- `AutoGear.toc` — Interface 16001 manifest.
- `Specs.lua` — 28 class/spec entries + fallback weights (Feral split into Cat DPS and Bear tank).
- `PawnBridge.lua` — safe Pawn calls (never errors when Pawn is absent).
- `Core.lua` — DB, scoring, events, slash commands.
- `Quest.lua` — `QUEST_COMPLETE` reward picker.
- `Equip.lua` — `BAG_UPDATE_DELAYED` upgrade scanner.
- `UI.lua` — options panel + compartment entry.
- `Minimap.lua` — minimap button (options/test/drag).
- `Media/AutoGearIcon.tga` — addon + minimap icon.
