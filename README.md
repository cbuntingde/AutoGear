# AutoGear (WoW Forever 1.60.1 / Interface 16001)

Recommends gear for your chosen spec. Version 1.5.0 hardens **automatic quest reward selection and bag equipping** for eligible upgrades scored by the live LibForeverGear engine when the corresponding modes are Automatic. Pinned Pawn comparisons remain manual.

- Quest and bag comparisons use exact live item links through LibForeverGear.
- Pawn is optional; pin a Pawn scale only to compare results. Unpin to return to the shared engine.
- Missing, unmodeled or restricted data must be reviewed manually; weapon item level is never substituted for DPS.
- Automatic mode uses explicitly modeled live comparisons, not proof of fully validated EP. Incomplete quest comparisons and quests with payment/confirmation requirements remain manual. If the client refuses or does not confirm a claim, AutoGear does not retry blindly.
- AutoGear defers bag scans in combat and requires confirmed actual bag binding/lock state, proficiency and uniqueness before automatic equipment changes.
- See [1.60.1 remediation plan](doc/FOREVER-16001-REMEDIATION-2026-12-31.md) for the live acceptance gates.

## Requirements

- WoW Forever 1.60.1.x (Interface 16001).
- LibForeverGear 0.2.2 (required) for shared recommendations; Pawn is optional for comparison.

## Install

Install the standalone LibForeverGear 0.2.2 addon alongside AutoGear. Copy only runtime payload files referenced by the TOCs (and AutoGear media), not development docs/tests. The AutoGear destination is:

```text
World of Warcraft/_forever_/Interface/AddOns/AutoGear
```

Enable it on the character-select AddOns list, then `/reload` in game.
Use [BugSack + BugGrabber](https://www.curseforge.com/wow/addons/bugsack)
to catch errors, and check `_forever_/WTF` for the `AutoGearDB` saved
variable after a `/reload` (logout saves it to disk).

## Client accuracy evidence (opt-in)

Out of combat, run `/ag evidence capture`, then `/reload` to save current-build gear and combat-rating observations locally. Use `/ag evidence item <shift-click link>` for a particular item and `/ag evidence status` to check capture count. This does not upload anything or modify your gear. Full instructions: [Client evidence checkpoint](doc/CLIENT-EVIDENCE-2026-12-30.md).

## Usage

| Command | What it does |
|---|---|
| `/ag status` | Character, spec, Pawn scale, toggles |
| `/ag spec auto` | Follow active specialization when the Forever API can identify it |
| `/ag spec <class> <spec>` | e.g. `/ag spec mage frost`, `/ag spec pal ret` — 28 specs, with Druid Feral split into Cat DPS and Bear tank (`/ag spec druid bear`) |
| `/ag scale list` | Visible Pawn scales (localized names) |
| `/ag scale <name>` / `/ag scale auto` | Pin a Pawn scale (localized or internal name) or follow the spec |
| `/ag quest on\|off\|recommend` | Configure quest reward mode (automatic for fully compared eligible rewards) |
| `/ag equip on\|off\|recommend` | Configure bag upgrade mode (automatic for modeled live upgrades) |
| `/ag armor preferred\|usable\|force` | Choose trained-tier policy (default preferred; no forced downgrade) |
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
matches the character's class. Schema 4 retains legacy profiles as recovery evidence.

The first time a character is seen, its shared toggles (quest/equip/BoE/
weapons/tools/tool hold/minimap/chat) are copied from another character of the same
class if one exists; the spec and scale are matched fresh for the new
character.

The saved file now looks like:

```lua
AutoGearDB = {
  schema = 4,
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
- The reward picker only runs while the turn-in reward panel is open. A completed turn-in triggers a fresh bag scan; bag mode and BoE/gear rules still control whether the delivered reward is equipped. Progress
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

1. LibForeverGear scores exact live item links by character profile and replacement slot.
2. Explicitly pin a Pawn scale for a separate comparison; no mixing of score providers within a decision.
3. Unknown item stats, DPS, set bonuses and item effects are manual checks. Current weights are heuristic and the catalog is build 70938, not build 71619.

## Limitations

- See the [accuracy audit](doc/LIBFOREVERGEAR-ACCURACY-AUDIT-2026-12-30.md) for work and release gates. Build 71619 data, client tests and validated effects/caps remain pending.
- Ranks are estimates, not simulated DPS or mitigation. Unverified item effects and set bonuses are not scored; automatic selection and equipping use modeled live comparisons, not a validated production accuracy guarantee. An unresolved eligible quest choice prevents automatic reward claiming.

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
