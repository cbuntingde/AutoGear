<p align="center">
  <img src="docs/images/banner.png" alt="AutoGear — quest reward and bag upgrade recommendations for World of Warcraft: Forever" width="100%">
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-yellow.svg"></a>
  <a href="https://github.com/cbuntingde/AutoGear/actions/workflows/validate.yml"><img alt="Validate addon" src="https://github.com/cbuntingde/AutoGear/actions/workflows/validate.yml/badge.svg"></a>
  <img alt="World of Warcraft Forever 1.60.1" src="https://img.shields.io/badge/WoW%20Forever-1.60.1-orange.svg">
  <img alt="Interface 16001" src="https://img.shields.io/badge/Interface-16001-blue.svg">
  <img alt="Lua 5.1" src="https://img.shields.io/badge/Lua-5.1-blue.svg">
</p>

# AutoGear

**Quest reward and bag upgrade recommendations for your spec in World of Warcraft: Forever.**

AutoGear is a Lua 5.1 addon for WoW Forever (1.60.1, Interface 16001) that scores quest reward choices and bag items against what your character is wearing, then recommends — or, when you explicitly enable it, performs — the best eligible upgrade for your chosen specialization. Comparisons use exact live item links scored by the required [LibForeverGear](https://github.com/cbuntingde/LibForeverGear) library; Pawn is optional and comparison-only.

**Version 1.5.0.** Target: Forever 1.60.1 / Interface 16001 (installed client verified at 1.60.1.71619). Offline checks pass; live in-game acceptance of 1.5.0 is still pending. See [STATUS.md](STATUS.md) for the exact verification state. Licensed under the [MIT License](LICENSE).

> **Advisory estimates, not validated theorycraft.** LibForeverGear's catalog is a build-70938 snapshot marked `stale, advisory only`, its stat weights are heuristic and `GetAccuracyStatus().automatic` is `false`. AutoGear's Automatic modes act only on complete, live, explicitly modeled comparisons (`confidence = "modeled-live"`) that you opt into; unmodeled effects, enchants, set bonuses, trinkets and incomplete quest choices stay manual.

[Usage guide](docs/USAGE.md) · [Architecture](docs/ARCHITECTURE.md) · [Installation](docs/INSTALLATION.md) · [Validation](docs/VALIDATION.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)

## Contents

- [What it does](#what-it-does)
- [Requirements](#requirements)
- [Installation](#installation)
- [Quick start](#quick-start)
- [Slash commands](#slash-commands)
- [Options panel](#options-panel)
- [Per-character settings](#per-character-settings)
- [How it picks](#how-it-picks)
- [Automation safety and guard rails](#automation-safety-and-guard-rails)
- [Diagrams](#diagrams)
- [Client accuracy evidence (opt-in)](#client-accuracy-evidence-opt-in)
- [Debugging and troubleshooting](#debugging-and-troubleshooting)
- [Limitations and accuracy posture](#limitations-and-accuracy-posture)
- [Validation and development](#validation-and-development)
- [Project docs](#project-docs)
- [License](#license)

## What it does

| Feature | Details |
| --- | --- |
| Quest reward picker | Watches the turn-in reward panel on `QUEST_COMPLETE` / `QUEST_TURNED_IN`, compares every reward choice by exact item link and selects the best eligible upgrade when Quest mode is Automatic. Incomplete comparisons, payment requirements or an unconfirmed claim stay manual. |
| Bag upgrade scanner | Debounced `BAG_UPDATE_DELAYED` scan that scores bag items against worn gear, checks eligibility, then equips one verified upgrade per scan when Bag mode is Automatic. |
| Options panel | WoW-native `AutoGearOptions` window with **Overview** (scan preview, recommended vs worn comparison, quest reward status), **Settings** (spec, provider, modes, gear rules, protected slots, display) and **Activity** (recent decisions and latest scan summary). Also listed under Interface > AddOns. |
| Slash commands | `/ag` and `/autogear` for status, spec and Pawn scale selection, modes, gear rules, diagnostics and logs. |
| Minimap button and compartment | Blizzard-styled minimap button (left-click options, right-click test, drag to reposition) plus an addon compartment entry. |
| Specializations | 28 specs across 9 classes, including separate Druid Feral Cat (DPS) and Feral Bear (tank) roles; `/ag spec auto` follows the client's active specialization when available. |
| Gear rules | Trained-armor policy (`preferred`, `usable`, `force`), weapon setup locking, profession-tool skipping and tool hold, BoE opt-in, protected slots and unique/bag-state validation. |
| Optional Pawn comparison | Pin a visible Pawn scale to compare scores manually. Pawn results are never used for Automatic actions. |
| Accuracy evidence capture | `/ag evidence capture` stores opt-in, read-only `AGE1:` observations of cached items and combat ratings for offline validation; nothing is uploaded and no gear is changed. |
| Diagnostics | Per-character 120-line decision log (`/ag log`), `/ag test` dry run, scan breakdown in the Activity tab and refusal backoff. |

## Requirements

- World of Warcraft: Forever 1.60.1.x (Interface 16001, game type `camelot`).
- [LibForeverGear](https://github.com/cbuntingde/LibForeverGear) **0.2.2 (required)** — declared as `## Dependencies: LibForeverGear`; AutoGear has no native fallback ranking.
- [Pawn](https://www.curseforge.com/wow/addons/pawn) (optional) — only for manually pinned comparison scales.

## Installation

Install LibForeverGear 0.2.2 alongside AutoGear under `World of Warcraft/_forever_/Interface/AddOns/`:

```text
_forever_/Interface/AddOns/
  AutoGear/
    AutoGear.toc
    AutoGear_Camelot.toc
    Specs.lua  PawnBridge.lua  Core.lua  Evidence.lua  Quest.lua  Equip.lua  UI.lua  Minimap.lua
    Media/AutoGearIcon.tga
    LICENSE
  LibForeverGear/    (0.2.2 runtime files + LICENSE)
```

**From a packaged bundle (recommended):** close WoW, build the bundle with `python tools/build_preview.py --replace` (or obtain an attached runtime ZIP from a release), extract it into `_forever_/Interface/AddOns/` so both top-level folders sit directly inside `AddOns`, then restart the client and enable AutoGear and LibForeverGear. Use the runtime bundle, not GitHub's auto-generated source archives.

**From source:** copy only the runtime payload listed in the TOC (both TOCs, the eight Lua files, `Media/AutoGearIcon.tga`) and `LICENSE` into the AutoGear folder. Do not copy `docs/`, `doc/`, `tests/`, `tools/`, `.github/`, `dist/`, `.local/` or Git metadata into the game directory.

Use [BugSack + BugGrabber](https://www.curseforge.com/wow/addons/bugsack) while testing, and check `_forever_/WTF/Account/<account>/SavedVariables/AutoGear.lua` after `/reload` or logout (SavedVariables only flush to disk then). See [docs/INSTALLATION.md](docs/INSTALLATION.md) for the build, hash verification commands and troubleshooting.

## Quick start

1. Restart WoW and enable **LibForeverGear** and **AutoGear** in the AddOns list.
2. Log in and check the header: run `/ag status` to confirm your character, spec, armor tier, scoring source and automation status.
3. Choose your spec with `/ag spec auto` (follow the active specialization) or explicitly, for example `/ag spec mage frost`, `/ag spec pal ret` or `/ag spec druid bear`.
4. Open the options panel with `/ag`, the minimap button or the addon compartment button.
5. Preview recommendations first: click **Scan Bags** in **Overview** or run `/ag test`. Scan Bags is always a preview, even when Automatic bag equipping is enabled.
6. Keep the default Automatic modes only if you want complete modeled-live upgrades applied automatically; otherwise set `/ag quest recommend` and/or `/ag equip recommend` (or `off`) for hints only.

## Slash commands

Both `/ag` and `/autogear` are registered. Run `/ag` with no argument to toggle the options panel.

| Command | What it does |
| --- | --- |
| `/ag status` | Character, spec, armor tier and policy, scorer, automation status, library accuracy line, Pawn state, modes, BoE, weapon setup, tools and tool hold |
| `/ag help` | Print the command list |
| `/ag spec auto` | Follow the active specialization when the Forever API can identify it; unknown active spec disables modeled automation until a spec is chosen |
| `/ag spec <class> <spec>` | Select a spec explicitly, e.g. `/ag spec mage frost`, `/ag spec pal ret` — 28 specs with Druid Feral split into Cat DPS and Bear tank (`/ag spec druid bear`) |
| `/ag scale list` | List visible Pawn scales (localized names) |
| `/ag scale <name>` / `/ag scale auto` | Pin a Pawn scale (localized or internal name) for manual comparison, or return to following the spec's LibForeverGear profile |
| `/ag quest on\|off\|recommend` | Quest reward mode: automatic (fully compared eligible rewards), recommend only, or off |
| `/ag equip on\|off\|recommend` | Bag upgrade mode: automatic (modeled live upgrades), recommend only, or off |
| `/ag armor preferred\|usable\|force` | Trained-tier armor policy (default `preferred`; `force` permits a lower-scored trained-tier transition; never forces an untrained tier) |
| `/ag binds on\|off` | Allow automatic equipping of bind-on-equip items (default **off**; equipping binds an item to this character) |
| `/ag weapons lock\|free` | Keep the 1H + off-hand vs 2H weapon setup (default **lock**) |
| `/ag tools on\|off` | Never auto-equip skinning, mining, blacksmithing or fishing tools (default **on**) |
| `/ag toolhold on\|off` | Keep an already worn fishing pole or profession tool equipped instead of swapping weapons back (default **on**) |
| `/ag minimap on\|off` | Show or hide the minimap button (default **on**) |
| `/ag pawn` | Diagnose Pawn detection step by step |
| `/ag log [n\|clear]` | Show the last `n` internal log lines (default 15) or clear the per-character log |
| `/ag evidence capture\|item <link>\|status\|clear` | Opt-in local evidence capture; see [Client accuracy evidence](#client-accuracy-evidence-opt-in) |
| `/ag test` | Dry run: score open quest choices and bags with the current setup and print "Would equip ..." plus the scan summary |
| `/ag` | Open or close the options panel |

In bag recommendation mode, chat shows the item link, score change and reason when the recommendation changes. Disable chat notifications in **Settings > Display** for a quieter experience; slash command replies still print.

## Options panel

Open it from `/ag`, the minimap button (left-click; right-click runs `/ag test`; drag to reposition), the addon compartment button, or Interface > AddOns.

| Tab | Contents |
| --- | --- |
| **Overview** | Header with class/spec and scoring source + automation status; **Scan Bags** preview button; **RECOMMENDED** vs **CURRENTLY WORN** item tiles with icon, quality border, name and tooltip; `%+.1f score gain \| source` line; **Quest Rewards** section with link, gain, slot and source |
| **Settings** | **Scoring**: target spec dropdown (Follow active spec + class submenus + 28 specs) and comparison provider dropdown (LibForeverGear + visible Pawn scales). **Automation**: Quest rewards and Bag upgrades dropdowns (Off / Recommend / Automatic). **Gear Rules**: lock weapon setup, skip profession tools, allow bind-on-equip, keep worn tools equipped, armor policy (`Preferred tier` / `Any usable tier` / `Force preferred tier`) with trained-tier label, protected-slot checkboxes. **Display**: show minimap button, show chat messages |
| **Activity** | Recent gear decisions and latest scan summary with time, message and item links for skipped items and other details |

Settings are saved per character. The panel registers a canvas category "AutoGear" in the client Settings when `Settings.RegisterCanvasLayoutCategory` is available.

## Per-character settings

Every setting is stored per character: spec, Pawn scale, every toggle, the minimap position and that character's log. Switching characters does not change what the previous one had configured.

On Forever the key is the character's full name (`Name Surname`), because that is what the server treats as unique; on other clients it is `Name - Realm`. Earlier versions keyed by first name + realm, which merged characters that share a first name and split one character across two profiles. Version 1.1.2 migrates those profiles into the full-name key once, preferring a profile whose spec matches the character's class. Schema 4 retains legacy profiles as recovery evidence and sanitizes malformed settings.

The first time a character is seen, its shared toggles (quest/equip modes, BoE, weapons, tools, tool hold, minimap, chat) are copied from another character of the same class if one exists; the spec, scale, protected slots and log are matched fresh. A same-name, different-class character clears the old spec, scale and log.

```lua
AutoGearDB = {
  schema = 4,
  activeKey = "Name Surname",
  chars = {
    ["Name Surname"] = { class = "HUNTER", specKey = "HUNTER_BM", questMode = "automatic", equipMode = "automatic", ... },
  },
}
```

Evidence captures are stored separately in `AutoGearEvidenceDB` (up to 8 `AGE1:` snapshots). Defaults: `specAuto = true`, `armorPolicy = "preferred"`, `autoQuest = true`, `autoEquip = true`, `equipBinds = false`, `lockWeapons = true`, `skipTools = true`, `toolHold = true`, `minimapShown = true`, `minimapAngle = 220`. See [docs/USAGE.md](docs/USAGE.md) for the full profile reference.

## How it picks

1. Comparisons use the **exact item link** from the bag slot, worn slot or quest reward choice — never the quest title or a base item ID alone.
2. LibForeverGear scores that link for the character's spec and replacement slot (`GetProfile` + `ScoreLiveItem`) and returns a number and `"LibForeverGear (advisory)"`, or `nil` with a reason.
3. Eligibility is checked independently of the score: equippable item, required level, trained armor tier and weapon skill lines, profession tools, bag lock/bind state, BoE rule, unique/category limits, protected slots and weapon setup. An action is built with `link`, `slot`, `worn`, `gain`, `source`, `note`, `eligibility` and `confidence`.
4. A pinned Pawn scale replaces the comparison for display only (`source = "Pawn comparison: <scale>"`, `confidence = "comparison"`); score providers are never mixed within a decision, and Pawn results can never trigger Automatic actions.
5. Unknown stats, weapon DPS, set bonuses and item effects are abstentions, not guesses. Item level is never substituted for weapon DPS. The catalog is build 70938, not build 71619, and the weights are heuristic.

The full decision flow is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Automation safety and guard rails

Automatic mode is an explicit opt-in modeled-live policy, not a claim of validated EP. Both `CanAutomaticallyAct` and `confidence = "modeled-live"` must agree before AutoGear equips or claims anything:

- Mode for the decision kind (`quest` or `equip`) is `automatic` on Forever interface 16001.
- The action's source is the current `"LibForeverGear (advisory)"` source, the spec belongs to the player's class, and the action is a complete comparison with `eligibility = "confirmed"` and `confidence = "modeled-live"`.
- When following the active spec, the detected specialization matches the selected spec; ambiguous or unknown specializations stay manual.
- `LibForeverGear.GetAccuracyStatus()` is an accessible table and the gain is a finite positive number (or the explicit `armorPolicy = "force"` trained-tier upgrade note).

Additional protections:

| Area | Behavior |
| --- | --- |
| Combat | Bag scanning, previews and quest claims pause in combat; work resumes on `PLAYER_REGEN_ENABLED` |
| Quest claims | Requires the reward panel visible with choices; waits up to 8 s for item data; a complete comparison of every eligible choice is required; a 4 s claim timeout; successful claim is not treated as confirmation; never repeats an unconfirmed irreversible claim; open payment/confirmation requirements stay manual |
| Bag equipping | Debounced 0.6 s after `BAG_UPDATE_DELAYED`, yields every 12 items, at most one equip per scan, target slot and comparison revalidated immediately before acting, equip result verified at the destination slot (0.8 s timeout), failure logged and backed off |
| Refusal backoff | Per item link: 2, 4, 8, 16, then 30 minutes (capped 300 s after the first strike); cache capped at 128 entries; reset on level-up, spell or skill-line change |
| Secret values | `issecretvalue` / `canaccessvalue` guards (`AG.Accessible`) before using identity, links, scores, gains or accuracy fields; inaccessible values mean manual or paused |
| Weapons and tools | `lockWeapons` protects 1H + off-hand vs 2H setups (shield and dual-wield rules); profession tools are skipped by default; a worn tool is kept by default |
| Binding and uniqueness | Actual bag lock/bind state via `C_Container.GetContainerItemInfo`; BoE off by default (or already bound); unique and unique-category limits via `C_Item.GetItemUniquenessByID`; protected slots never targeted |

## Diagrams

AutoGear has an in-game UI, but genuine Forever client screenshots cannot be captured from this offline environment. **No screenshots are included yet**; the images below are original documentation diagrams, not fabricated UI. Genuine screenshots belong in `docs/images/` once captured in game (see [docs/images/README.md](docs/images/README.md)).

![Architecture: client events and player UI flow through AutoGear modules to scoring dependencies, guarded client APIs and decision outcomes](docs/images/architecture.svg)

*Architecture overview: events, modules, scoring dependencies, client API boundary and decision outcomes.*

![Gear decision flow: exact item link, eligibility, live score, action gate and outcome, with abstain conditions and guard rails](docs/images/decision-flow.svg)

*How an exact item link becomes a manual hint, a recommendation or a gated modeled-live action.*

## Client accuracy evidence (opt-in)

Out of combat, run `/ag evidence capture`, then `/reload` to save current-build gear and combat-rating observations locally. Use `/ag evidence item <shift-click link>` for a particular item, `/ag evidence status` to check the capture count and `/ag evidence clear` to discard local captures. This does not upload anything or modify your gear. Full instructions: [Client evidence checkpoint](doc/CLIENT-EVIDENCE-2026-12-30.md).

Capture details: out-of-combat only, interface 16001, bounded to 120 items and 8 snapshots (256 KiB per record), scans equipped slots 1–18 (except shirt) and bags 0–4 for already-cached links, serializes to `AGE1:` Base64 JSON with build, version, locale, spec, armor tier, items and ratings, and stores it in `AutoGearEvidenceDB`.

## Debugging and troubleshooting

- **Log:** the addon keeps its own log (quest picks, equip attempts, Pawn state) in each character's `log`, capped at 120 lines. View it with `/ag log`; to copy it, open `_forever_/WTF/Account/<account>/SavedVariables/AutoGear.lua` after logout or `/reload`.
- **Dry run:** `/ag test` previews upgrades and lists why items were skipped; the same breakdown appears in the Activity tab.
- **Quest picker:** it only runs while the turn-in reward panel is open and has choices. A completed turn-in triggers a fresh bag scan; bag mode and BoE/gear rules still control whether the delivered reward is equipped. Progress kills and loot do not trigger it.
- **Quest retries:** a reward that cannot be taken (bags full, lag) is retried while the panel stays open and on later events, bounded per quest; an unconfirmed claim is never repeated. Pending item data is waited on for up to 8 seconds and invalidated on settings, gear or provider changes.
- **Equipping:** slot-targeted equip APIs are preferred with a targeted bag-use fallback; finger and trinket upgrades must beat both slots when only the fallback exists; success is verified at the destination slot.
- **Refusals:** if the client silently refuses an equip (unique-equipped second ring, proficiency, level), only that item link is backed off: 2, 4, 8, 16, then 30 minutes. Training a skill or leveling resets the backoff; other upgrades keep being evaluated.
- **Missing library:** without LibForeverGear the scorer reports "Shared scorer unavailable", automation stays off and AutoGear never fabricates native rankings.

More troubleshooting in [docs/INSTALLATION.md](docs/INSTALLATION.md) and [docs/USAGE.md](docs/USAGE.md).

## Limitations and accuracy posture

- LibForeverGear's catalog is a build-70938 snapshot (stale for installed build 71619), its weights are heuristic and `GetAccuracyStatus().automatic` remains `false`. AutoGear's modeled-live automation is a user-selected policy on top of advisory comparisons, not validated EP.
- Ranks are estimates, not simulated DPS or mitigation. Unverified item effects, set bonuses and enchants are not scored; trinkets and relics abstain. Weapon item level is never substituted for DPS.
- Localized tooltip DPS parsing and localized specialization name recognition remain limited; unrecognized names require manual spec selection.
- Live in-game acceptance on build 1.60.1.71619 (taint logs, permissions, performance, quest payment paths, localized clients) is still pending — see the [remediation plan](doc/FOREVER-16001-REMEDIATION-2026-12-31.md) and [accuracy audit](doc/LIBFOREVERGEAR-ACCURACY-AUDIT-2026-12-30.md).

## Validation and development

AutoGear's Lua tests load the real source files and mock the client; the shared-scoring suite also loads the canonical library files from a sibling `LibForeverGear` checkout. Run from the repository root with Lua 5.1 (`lua5.1`, `luac5.1`) and the sibling library checked out next to this repository:

```powershell
# Syntax check every Lua file listed in the TOC
Get-Content AutoGear.toc | Where-Object { $_ -match '\.lua$' } | ForEach-Object { luac5.1 -p $_ }

# Offline Lua 5.1 regression suites
lua5.1 tests/armor.lua            # 41 checks
lua5.1 tests/evidence.lua         # 20 checks
lua5.1 tests/remediation.lua      # 16 checks
lua5.1 tests/shared_scoring.lua   # 391 checks (345 in CI) + 29,382 generated-record parity checks

# Runtime bundle build (AutoGear + LibForeverGear, licenses included)
python tools/build_preview.py --replace
```

CI runs the same checks on every push and pull request (`.github/workflows/validate.yml`), checking out `cbuntingde/LibForeverGear` at the pinned 0.2.2 commit as a sibling directory. The 46 cross-consumer checks in `shared_scoring.lua` that read a sibling ForeverAuction checkout are skipped in CI (hence 345 there). Offline checks are not runtime acceptance; see [docs/VALIDATION.md](docs/VALIDATION.md) for the manual in-game checklist and [STATUS.md](STATUS.md) for the current state.

## Project docs

| Document | Contents |
| --- | --- |
| [docs/USAGE.md](docs/USAGE.md) | Options panel, slash commands, per-character profile reference, modes, gear rules, evidence capture and debugging |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Module layout, event flow, decision pipeline, automation gates, quest/bag safety, storing and dependency on LibForeverGear |
| [docs/INSTALLATION.md](docs/INSTALLATION.md) | Bundle build, install/upgrade layout, hash verification and troubleshooting |
| [docs/VALIDATION.md](docs/VALIDATION.md) | Automated checks, what each suite covers, CI and the pending in-game acceptance checklist |
| [STATUS.md](STATUS.md) | Current version, verification results, runtime sync state, repository metadata and pending work |
| [doc/](doc/) | Dated research, audit, client-evidence and remediation records (historical; see [doc/FOREVER-16001-REMEDIATION-2026-12-31.md](doc/FOREVER-16001-REMEDIATION-2026-12-31.md)) |
| [CHANGELOG.md](CHANGELOG.md) | Version history |
| [CONTRIBUTING.md](CONTRIBUTING.md) · [SECURITY.md](SECURITY.md) · [AGENTS.md](AGENTS.md) | Contribution workflow, security reporting and repository rules |
| [docs/images/README.md](docs/images/README.md) | Documentation artwork provenance and screenshot policy |

## License

[MIT License](LICENSE) © 2026 Chris Bunting.

AutoGear's Lua code, documentation and generated artwork are original to this project. No Blizzard textures, fonts or game files are redistributed; the minimap button reuses the client's own minimap textures at runtime (they are not bundled) and the addon icon `Media/AutoGearIcon.tga` is original project art. Item, spell and specialization names originate from the World of Warcraft: Forever client.
