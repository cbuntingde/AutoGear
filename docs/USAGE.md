# Usage guide

AutoGear 1.5.0 for World of Warcraft: Forever 1.60.1 (Interface 16001) recommends or applies gear upgrades for a selected specialization. This guide covers the options panel, slash commands, per-character settings, gear rules, automation modes, evidence capture and debugging. For internals see [ARCHITECTURE.md](ARCHITECTURE.md); for installation see [INSTALLATION.md](INSTALLATION.md).

![AutoGear gear decision flow](images/decision-flow.svg)

## Opening the addon

| Entry point | Action |
| --- | --- |
| `/ag` or `/autogear` (no argument) | Toggle the options panel |
| Minimap button | Left-click opens the panel; right-click runs `/ag test`; drag to reposition (angle saved per character) |
| Addon compartment | Click the AutoGear compartment button (`AddonCompartmentFunc = AutoGear_CompartmentClick`) |
| Interface > AddOns | AutoGear registers a Settings canvas category when the client provides `Settings.RegisterCanvasLayoutCategory` |

The minimap button uses the client's own minimap textures at runtime and the addon icon `Media/AutoGearIcon.tga`; it supports round, square, corner, side and tricorners minimap shapes.

## Automation modes

Quest rewards and bag upgrades have independent modes, each set to `off`, `recommend` or `automatic`:

| Mode | Quest rewards (`/ag quest`) | Bag upgrades (`/ag equip`) |
| --- | --- | --- |
| `off` | No quest scoring or claiming | No bag scanning |
| `recommend` | Scores the reward panel and shows the recommendation; you choose | Scans bags, previews the best eligible upgrade and announces it; you equip |
| `automatic` | Claims the best reward when every eligible choice was compared completely and the modeled-live gate passes | Equips the best eligible upgrade when the modeled-live gate passes |

`on` is accepted as an alias for `automatic`. Fresh characters default to `automatic` for both kinds (`autoQuest = true`, `autoEquip = true`), but Automatic only acts when all gates described in [README.md](../README.md#automation-safety-and-guard-rails) pass. If LibForeverGear is missing or a Pawn scale is pinned, the status line reads **Manual comparison only** and Automatic never acts.

The panel header shows `<scoring source> / <automation status>`, where automation status is one of:

- `Manual comparison only` — current scorer is not the live LibForeverGear advisory source (missing library or pinned Pawn scale)
- `Modeled auto: bags + quests` — both kinds set to Automatic on the live advisory source
- `Auto: bags` / `Auto: quests` — one kind set to Automatic
- `Automation off` — both kinds off or recommend-only

## Options panel

### Overview

- **Scan Bags** runs a preview (`NS.PreviewBags`) even when bag Automatic is enabled.
- Shows **RECOMMENDED** and **CURRENTLY WORN** tiles with icon, quality border, name and tooltip, plus `%+.1f score gain | <source>` and the upgrade note and slot.
- **Quest Rewards** shows the latest quest reward result with link, gain, slot, source and status.
- Bag scan status text reports states such as "Recommended upgrade", "Paused in combat", "No eligible bag upgrade", "Waiting for item data" or "Bind on Equip skipped".

### Settings

- **Scoring**
  - *Target spec*: `Follow active spec`, or a class submenu with the 28 specs.
  - *Comparison provider*: `LibForeverGear` (default) or a visible Pawn scale. A pinned Pawn scale is for manual comparison only.
- **Automation**
  - *Quest rewards* and *Bag upgrades*: `Off`, `Recommend`, `Automatic`.
- **Gear Rules**
  - *Lock weapon setup* (default on)
  - *Skip profession tools* (default on)
  - *Allow Bind-on-Equip items* (default off) — note: "Equipping can bind an item to this character."
  - *Keep worn tools equipped* (default on)
  - *Armor policy*: `Preferred tier` (default), `Any usable tier`, `Force preferred tier`, with a `Trained tier: ...` label
  - *Protected slots*: per-slot checkboxes; protected slots are never upgraded automatically
- **Display**
  - *Show minimap button* (default on)
  - *Show chat messages* (default on; slash command replies still print when muted)

Settings are saved per character. The panel clamps to the screen and closes with Escape.

### Activity

Shows **Recent gear decisions** (log lines beginning `Bags:` or `Quest:`, with time and links) and **Latest scan** summary with skipped-item details. When there is no scan yet it reads "Scan bags to see skipped items and other details."

## Slash commands

Both `/ag` and `/autogear` are registered.

| Command | Effect |
| --- | --- |
| `/ag` | Toggle options panel |
| `/ag help` | Print command list |
| `/ag status` | Print version, character key, spec (or "not set"), armor tier and policy, scorer and automation status, library accuracy reason and builds, Pawn state, modes, BoE, weapon setup, skip tools and tool hold |
| `/ag spec auto` | Follow the active specialization when the Camelot API can identify it; an unknown active spec blocks modeled automation until a spec is chosen |
| `/ag spec <class> <spec>` | Set spec; accepts class aliases (`pally`, `pala`, `pal`, `lock`, `sham`, `drood`, `war`, `hunt`), spec aliases (`prot`, `ret`, `retri`, `disc`, `resto`, `bm`, `mm`, `surv`, `assa`, `sub`, `aff`, `demo`, `destro`, `enh`, `ele`, `bal`, `feral`/`cat` → Cat, `bear` → Bear) or keys such as `PRIEST_SHADOW`. A bare shared name like `holy` is ambiguous and rejected |
| `/ag scale list` | List visible Pawn scales with localized names |
| `/ag scale <name>` | Pin a Pawn scale (localized or internal name) |
| `/ag scale auto` | Unpin the scale and follow the spec |
| `/ag quest on\|off\|recommend` | Set quest reward mode |
| `/ag equip on\|off\|recommend` | Set bag upgrade mode |
| `/ag armor preferred\|usable\|force` | Set armor policy |
| `/ag binds on\|off` | Allow BoE auto-equip |
| `/ag weapons lock\|free` | Lock or free weapon setup |
| `/ag tools on\|off` | Skip or allow profession tools |
| `/ag toolhold on\|off` | Keep or release worn tools |
| `/ag minimap on\|off` | Show/hide minimap button |
| `/ag pawn` | Step-by-step Pawn detection diagnostics |
| `/ag log [n\|clear]` | Show last `n` log lines (default 15) or clear the log |
| `/ag evidence capture\|item <link>\|status\|clear` | Local evidence capture; see below |
| `/ag test` | Dry run: preview the best upgrade, print "Would equip ..." and scan summary |

Unknown commands print the help text.

## Specializations

28 specs across 9 classes; Druid Feral is split into Cat (DPS) and Bear (tank). Legacy `DRUID_FERAL` profiles map to Cat.

| Class | Specs |
| --- | --- |
| Warrior | Arms, Fury, Protection |
| Paladin | Holy, Protection, Retribution |
| Hunter | Beast Mastery, Marksmanship, Survival |
| Rogue | Assassination, Combat, Subtlety |
| Priest | Discipline, Holy, Shadow |
| Shaman | Elemental, Enhancement, Restoration |
| Mage | Arcane, Fire, Frost |
| Warlock | Affliction, Demonology, Destruction |
| Druid | Balance, Feral (Cat), Feral (Bear), Restoration |

Spec identifiers are defined in `Specs.lua`; weights and live scoring come from LibForeverGear.

## Per-character settings

All settings live in `AutoGearDB` and are keyed per character:

- On Forever the key is the character's full name (`Name Surname`) read from `UnitNameUnmodified` / `UnitFullName`; the surname is required, so profiles are never shared by first name alone.
- On other clients the key is `Name - Realm`.
- Schema 4 stores `{ schema = 4, activeKey = "<key>", chars = { ["<key>"] = { ... } } }` and forwards `AutoGearDB.<setting>` to the active profile.
- Legacy schema-2 `"<first name> - ..."` profiles are imported once when a full-name profile is first created (preferring same-class, valid-spec, latest log) and then kept as recovery evidence rather than deleted.
- A first-time character copies shared toggles from another character of the same class, never the spec, scale, protected slots or log.
- A same-name character with a different class clears spec, scale and log.
- Malformed values are sanitized on load (invalid modes become `off`, invalid armor policy falls back to `preferred`, slots outside 1–18 are dropped, log is capped at 120 valid entries).

Profile fields:

| Field | Default | Meaning |
| --- | --- | --- |
| `class` | detected | Class token (`WARRIOR`, `MAGE`, ...) |
| `specKey` | nil | Selected spec key, e.g. `MAGE_FROST` |
| `specAuto` | `true` | Follow active specialization; a manual `/ag spec` sets it to false |
| `questMode`, `equipMode` | nil | Explicit mode (`off`, `recommend`, `automatic`); falls back to `autoQuest` / `autoEquip` |
| `autoQuest`, `autoEquip` | `true` | Legacy boolean modes retained for migration |
| `armorPolicy` | `"preferred"` | `preferred`, `usable` or `force` |
| `scalePinned` | `false` | Whether a Pawn scale is pinned |
| `scaleName` | nil | Pawn scale name (auto-suggested or pinned) |
| `equipBinds` | `false` | Allow BoE auto-equip |
| `lockWeapons` | `true` | Protect 1H + off-hand vs 2H setup |
| `skipTools` | `true` | Never auto-equip profession tools |
| `toolHold` | `true` | Keep worn tool equipped |
| `verbose` | `true` | Chat messages |
| `minimapShown` | `true` | Show minimap button |
| `minimapAngle` | `220` | Saved minimap button angle |
| `lockedSlots` | `{}` | Protected equipment slots (slot numbers 1–18) |
| `log` | `{}` | Ring buffer of up to 120 `{ t = "HH:MM:SS", msg = "..." }` entries |

SavedVariables are `AutoGearDB` and `AutoGearEvidenceDB`; they flush to `_forever_/WTF/Account/<account>/SavedVariables/AutoGear.lua` on `/reload` or logout.

## Gear rules in detail

### Armor policy

The trained armor tier is the class's starting tier (cloth, leather, mail or plate), upgraded at level 40 only with positive evidence of training (mail spell 8737 / plate spell 750, skill lines 413 / 293, or an already worn piece of the new tier). Cloaks are never treated as a tier transition, and relics are gated by class.

| Policy | Accepts |
| --- | --- |
| `preferred` (default) | Only the trained tier; requires a positive score gain |
| `usable` | Any tier the character is trained to wear, including lower tiers that score better |
| `force` | Trained tier preferred; a lower-scored trained-tier transition is allowed with note "Armor tier upgrade" |

### Weapons and tools

- `lockWeapons` (default on): a 1H + off-hand setup ignores 2H candidates and a 2H setup ignores off-hand replacements unless the lock is freed. Shield and dual-wield capability checks still apply (`CanUseShieldSetup`, `CanDualWield`).
- `skipTools` (default on): skinning knives (7005), mining picks (2901), blacksmith hammers (5956), fishing poles (6256, 6365, 6366, 6367), fishing-pole subclass (class 2, subclass 20) and name patterns for skinning, mining pick, blacksmith, fishing, arclight spanner and enchanting rod are never auto-equipped.
- `toolHold` (default on): if a worn main-hand or off-hand item is a profession tool, weapon slots are left alone so the tool is not swapped back out.

### Bags, binding and uniqueness

- Only actual bag contents are compared (`C_Container` links and `GetContainerItemInfo` state); locked or restricted items are skipped.
- BoE items are skipped unless `/ag binds on` is set or the item is already bound.
- Unique-equipped and unique-category limits are checked against equipped links (excluding the slot being replaced and the displaced off-hand for a 2H candidate).
- Finger and trinket upgrades compare both slots; when only the bag-use fallback exists they must beat both.
- Bag, quiver, tabard, shirt and ammo items are ignored, as are items that are not equippable, above the required level, or lacking armor/weapon proficiency.

## Client accuracy evidence (opt-in)

Out of combat, run `/ag evidence capture`, then `/reload` to save current-build gear and combat-rating observations locally. Use `/ag evidence item <shift-click link>` for one item, `/ag evidence status` to check the count (up to 8) and `/ag evidence clear` to discard. Nothing is uploaded and no gear is changed.

Requirements and bounds:

- Interface 16001 (Forever), out of combat, and LibForeverGear with `CaptureItemEvidence` / `CaptureRatingEvidence` available.
- Reads equipped slots 1–18 (except shirt) and bag slots in bags 0–4 for already-cached exact links; never requests uncached data.
- Captures at most 120 items per snapshot, keeps the newest 8 snapshots, and caps each record at 262,144 bytes.
- Payload starts with `AGE1:` followed by Base64 JSON containing `schema`, `source = "wow-client-observation"`, `build`, `version`, `interface`, `capturedAt`, `locale`, `libraryVersion`, `mode`, class, level, spec, armor tier, items, ratings, skipped and attempted counts.

Full instructions and validation commands: [Client evidence checkpoint](../doc/CLIENT-EVIDENCE-2026-12-30.md).

## Debugging

- `/ag log` shows the per-character decision log; `/ag log clear` clears it; `/ag log 40` shows more lines.
- `/ag test` and the Activity tab explain why items were skipped (for example "Requires level N", "Armor proficiency or tier", "Weapon proficiency", "Profession tool", "Bag item locked", "Bind on Equip", "Weapon setup locked", "Needs a one-hand main weapon", "Dual wield unavailable", "No upgrade for an unlocked slot", "Cannot safely target the weaker slot", "Restricted bag item", "Equipment state unavailable", "Retry cooldown").
- `/ag pawn` diagnoses Pawn readiness, scales and scoring step by step.
- Equip refusals back off per item link (2, 4, 8, 16, up to 30 minutes) and reset on level-up, `SPELLS_CHANGED` or `SKILL_LINES_CHANGED`.
- If a character's name cannot be read at startup, the addon reports that settings are not saved per character for the session; `/reload` once the client has the full name.

For installation problems see [INSTALLATION.md](INSTALLATION.md#troubleshooting).
