# Architecture

AutoGear 1.5.0 is a Lua 5.1 addon for World of Warcraft: Forever 1.60.1 (Interface 16001, game type `camelot`). It listens to quest and bag events, compares exact item links through the required LibForeverGear 0.2.2 library, and either recommends or (when explicitly enabled) performs the best eligible upgrade for the character's specialization.

![AutoGear architecture](images/architecture.svg)

## Repository layout

```text
AutoGear/
  AutoGear.toc              Generic manifest, Interface 16001, Version 1.5.0
  AutoGear_Camelot.toc      Camelot flavor manifest, byte-identical to the generic TOC
  Specs.lua                 28 specs for 9 classes (Feral split into Cat DPS and Bear tank) + input matching
  PawnBridge.lua            Optional Pawn detection, scale listing, scoring and diagnostics
  Core.lua                  settings/schema 4, event routing, item/proficiency helpers, scoring source, automation gate, log, slash commands
  Evidence.lua              Opt-in AGE1: client evidence capture for the accuracy audit
  Quest.lua                 QUEST_COMPLETE / QUEST_TURNED_IN reward picker and claim flow
  Equip.lua                 BAG_UPDATE_DELAYED bag scanner, eligibility, equip/verify and refusal backoff
  UI.lua                    AutoGearOptions panel (Overview / Settings / Activity), Settings canvas entry
  Minimap.lua               Minimap button (open / test / drag) + addon compartment handler
  Media/AutoGearIcon.tga    Original addon and minimap icon
  LICENSE                   MIT license (included in runtime bundles)
  doc/                      Dated research, audit, client-evidence and remediation records (historical)
  docs/                     Standard project documentation and original diagrams
  tests/                    Offline Lua regression suites
  tools/build_preview.py    Runtime bundle builder (AutoGear + LibForeverGear + licenses)
  tools/generate_docs_assets.py  Documentation artwork generator
  dist/                     Local bundles (ignored)
  .local/                   Ignored local capture/scratch artifacts
```

Runtime payload: `AutoGear.toc`, `AutoGear_Camelot.toc`, the eight Lua files listed in the TOC, `Media/AutoGearIcon.tga` and `LICENSE` (12 files). The default bundle also includes LibForeverGear 0.2.2 (TOC, 15 Lua files and `LICENSE`, 17 files), for 29 runtime files total. Everything else is development material and must not be copied into the game AddOns folder.

## Manifest and load order

| Key | Value |
| --- | --- |
| `Interface` / `Interface-Camelot` | `16001` / `16001` |
| `AllowLoadGameType` | `camelot` |
| `Version` | `1.5.0` |
| `Dependencies` | `LibForeverGear` (hard dependency) |
| `OptionalDeps` | `Pawn` |
| `SavedVariables` | `AutoGearDB`, `AutoGearEvidenceDB` |
| `IconTexture` | `Interface\AddOns\AutoGear\Media\AutoGearIcon` |
| `Category` | `Equipment` |
| `AddonCompartmentFunc` | `AutoGear_CompartmentClick` |

Load order follows the TOC: `Specs.lua`, `PawnBridge.lua`, `Core.lua`, `Evidence.lua`, `Quest.lua`, `Equip.lua`, `UI.lua`, `Minimap.lua`. `AutoGear_Camelot.toc` must stay byte-identical to `AutoGear.toc`; `tools/build_preview.py` refuses to build a bundle otherwise.

## Module responsibilities

| Module | Responsibility |
| --- | --- |
| `Specs.lua` | Class/spec catalog (`NS.SPECS`, `NS.SPEC_BY_KEY`), Druid Feral Cat/Bear split and legacy `DRUID_FERAL` alias, class and spec input matching (`NS.FindSpec`). Carries no weights; LibForeverGear owns them |
| `PawnBridge.lua` | Safe optional Pawn calls (`PawnIsReady`, `PawnGetItemData`, `PawnGetSingleValueFromItem`, `PawnCommon.Scales`), scale list/suggestion/diagnostics/score. Never errors when Pawn is absent and never supplies Automatic authority |
| `Core.lua` | Addon identity and `AG.isForever` (interface 16001); `AG.Accessible` (`issecretvalue`/`canaccessvalue`) and `AG.SafeCall`; item metadata helpers and instant cache (512 entries); armor tier, armor policy, weapon/shield/dual-wield proficiency checks; spellbook/skill caches; per-character schema-4 database; scoring source and per-decision scorer; `CanAutomaticallyAct`; log ring buffer; status/help; slash command router; event frame; startup |
| `Evidence.lua` | `NS.EvidenceCommand` and bounded `AGE1:` snapshot builder using LibForeverGear's evidence APIs. Out of combat only, no background scans, no gear changes, no uploads |
| `Quest.lua` | `NS.QuestRewardOpen`, `NS.OnQuestComplete`, `NS.OnQuestTurnedIn`, `NS.ResetQuestInteraction`, `NS.InvalidateQuest`, `NS.TestQuest`. Compares all reward choices, waits for item data, guards payment and claim confirmation |
| `Equip.lua` | `NS.CompareGear`, `NS.IsProfessionTool`, `NS.PreviewBags`, `NS.OnBagsChanged`, `NS.OnItemDataReceived`, `NS.TestEquip`, `NS.ResetFailedLinks`, `NS.ScanSummary`. Eligibility, bag scanning, equip/verify and backoff |
| `UI.lua` | `AutoGearOptions` frame (`BasicFrameTemplateWithInset`), tabs, item tiles, dropdowns, slot checkboxes, Settings canvas registration, `NS.UI.Refresh`, `AutoGear_CompartmentClick` |
| `Minimap.lua` | Blizzard-styled minimap button using client minimap textures and the addon icon, angle persistence, shape handling (round, square, corner, side, tricorner), left-click options, right-click `/ag test` |

Global surface: `AutoGear` (addon namespace), `AutoGear_CompartmentClick` (referenced by the TOC), the `AutoGearOptions` frame and `SLASH_AUTOGEAR1`/`SLASH_AUTOGEAR2` with `SlashCmdList["AUTOGEAR"]`. Module state otherwise lives in the private addon table (`local ADDON, NS = ...`).

## Event routing and startup

`AutoGearFrame` registers:

| Event | Handling |
| --- | --- |
| `ADDON_LOADED` | `NS.OnAddonLoaded` for AutoGear; `NS.OnPawnLoaded` when Pawn loads after AutoGear |
| `PLAYER_LOGIN` | `NS.FinishStartup()` (requires full character name and class; defaults spec to the class's first spec if unset; suggests a Pawn scale; initializes UI/minimap; announces load), then spec sync, Pawn re-check, minimap init and a bag scan check |
| `QUEST_COMPLETE` | `NS.OnQuestComplete(true)` (with bounded panel-opening probes at 0, 0.15, 0.4 and 0.8 s) |
| `QUEST_TURNED_IN` | `NS.OnQuestTurnedIn(id)` records the expected reward, resets quest state and triggers a bag scan |
| `QUEST_FINISHED` | `NS.ResetQuestInteraction()` |
| `GET_ITEM_INFO_RECEIVED` | Clears the instant cache; `NS.OnItemDataReceived(id, success)` wakes pending bag/quest scans |
| `BAG_UPDATE_DELAYED` | `NS.OnBagsChanged` schedules a debounced scan |
| `PLAYER_EQUIPMENT_CHANGED` | `NS.OnBagsChanged` (also confirms an in-flight equip) and `NS.InvalidateQuest()` |
| `PLAYER_LEVEL_UP` | `NS.OnBagsChanged` plus spec sync; clears backoff and spellbook caches |
| `SPELLS_CHANGED` | `NS.OnBagsChanged` plus spec sync; clears backoff and spellbook caches |
| `SKILL_LINES_CHANGED` | `NS.OnBagsChanged`; resets backoff when spellbook/skill cache changed |
| `PLAYER_REGEN_ENABLED` | `NS.OnBagsChanged` (defers any combat-pending work), spec sync and quest retry while the reward panel is open |
| `PLAYER_SPECIALIZATION_CHANGED`, `ACTIVE_TALENT_GROUP_CHANGED` | `AG.SyncSpec()` |

Before `FinishStartup()` succeeds, all other events are ignored except `PLAYER_REGEN_ENABLED`, which retries startup, so a character profile is never initialized from an incomplete identity.

## Storing settings

State is stored per character in `AutoGearDB` with schema 4 (`chars[key]`, `activeKey`, `schema`) and a metatable that forwards setting reads and writes to the active profile. `NS.CharacterKey()` uses the full `Name Surname` identity on Forever (requiring the surname) and `Name - Realm` elsewhere. `NS.InitSettingsDB()` migrates stray flat keys, legacy `"<first name> - ..."` profiles (retained as recovery evidence), same-class shared toggles, malformed value sanitization, the 120-entry log and `lockedSlots` (integers 1–18). `AutoGearEvidenceDB` stores up to eight `AGE1:` records separated by `.`.

## Scoring source and per-decision scorer

- `AG.ScoringSource()` returns `"Pawn comparison: <label>"` when a scale is pinned and Pawn is available, `"LibForeverGear (advisory)"` when the library exposes `ScoreLiveItem`, else `"Shared scorer unavailable"`.
- `AG.ScoreBuiltIn(link, slot)` calls `LibForeverGear.GetProfile(spec.class, spec.spec, level)` and `LibForeverGear.ScoreLiveItem(link, slotName, profile)`, mapping equipment slots to `MAINHAND` (16), `OFFHAND` (17), `RANGED` (18) or the item's inventory type.
- `AG.NewScorer()` builds a per-decision cache keyed by `link|slot`, selects one provider (pinned Pawn or the built-in library scorer) and never mixes providers inside a decision. Exact links are required: a non-string or inaccessible link returns `nil, "Exact link unavailable"`.
- A Pawn score has source `"Pawn comparison: <label>"`, so the resulting action gets `confidence = "comparison"` and can never be automatic.

## Action model and automation gate

`NS.CompareGear(link, score, forBag, bag, bagSlot)` returns an action table or `nil, reason[, pending, unresolved]`:

```lua
{
  link = "|Hitem:...|h[...]|h",
  slot = 5,                 -- destination equipment slot
  worn = "|Hitem:...|h",    -- current item in that slot (or nil)
  gain = 3.5,               -- finite positive score difference where required
  source = "LibForeverGear (advisory)",
  note = "Upgrade" ,        -- e.g. "Armor tier upgrade", "Dual-slot upgrade"
  eligibility = "confirmed",-- "confirmed" only when every eligibility input was known
  confidence = "modeled-live", -- only for complete live LibForeverGear comparisons; otherwise "comparison"
  bag = 0, invSlot = 5,     -- bag location for bag candidates
  index = 1,                -- reward index for quest choices
}
```

`AG.CanAutomaticallyAct(kind, action)` is the single automation gate. It returns true only when all of the following hold:

1. `kind` is `"equip"` or `"quest"` and `AG.GetMode(kind) == "automatic"`.
2. The client is Forever interface 16001 (`AG.isForever`).
3. `action.source` equals `"LibForeverGear (advisory)"` and matches the current `AG.ScoringSource()`.
4. A spec is selected, belongs to `AG.PlayerClass()`, and `action.eligibility == "confirmed"`.
5. If following the active specialization (`specAuto == true`), `AG.detectedSpec == spec.key`.
6. `action.confidence == "modeled-live"`.
7. `LibForeverGear.GetAccuracyStatus()` returns an accessible table whose `automatic` field is an accessible boolean (the library reports `false`; AutoGear deliberately does not require `true`, because the user opted into modeled-live actions).
8. `action.gain` is an accessible, finite number and is positive — or the armor policy is `force` and the action note is `"Armor tier upgrade"`.

`AG.AutomationStatus()` summarizes the current mode/source combination for the UI and `/ag status`.

## Quest reward flow

![Gear decision flow](images/decision-flow.svg)

1. On `QUEST_COMPLETE`, `NS.OnQuestComplete(true)` waits for the reward panel (`QuestFrameRewardPanel` visible with choices > 0) using probes at 0, 0.15, 0.4 and 0.8 s, keyed by `GetQuestID()` (never the localized title). In combat it publishes "Paused in combat".
2. With mode `off`, nothing is scored. `ScoreChoices()` compares every choice link with `NS.CompareGear` using a single per-decision scorer. Base item IDs are used only to prime the item cache; exact links are always awaited.
3. Pending item data waits up to `LOAD_TIMEOUT = 8` seconds (`GET_ITEM_INFO_RECEIVED` also wakes the state); after that the player is told to choose manually. Any eligible choice with an unresolved comparison (`unresolved`/not confirmed) makes the decision manual ("Eligible reward comparison incomplete").
4. With no eligible upgrade the status is "No eligible reward upgrade". In `recommend` mode, or when `CanAutomaticallyAct("quest", best)` is false, the best link is announced once ("Recommended reward") and, in automatic mode, marked "claim manually".
5. For an automatic claim: `GetQuestMoneyToGet()` must succeed with an accessible `nil` or non-positive value (a positive payment, failed call or restricted value blocks the claim as "Quest payment/confirmation not verified"); `GetQuestItemLink("choice", index)` must still equal the chosen link; the current bag count of that link is recorded as a baseline.
6. `GetQuestReward(best.index)` is called under `pcall`. A successful call is not treated as confirmation: the state is marked claimed and scheduled for `CLAIM_TIMEOUT = 4` seconds. If the panel is still open and unconfirmed after 4 seconds the state stops ("Reward claim unconfirmed. Choose it manually.") and the claim is never repeated. A new `QUEST_COMPLETE` for the same quest within the timeout also backs off to manual.
7. On `QUEST_TURNED_IN`, a matching claim within 4 + 10 seconds logs "Turn-in confirmed", sets `NS.ExpectedReward` (link, baseline, 15 s expiry), resets quest state and triggers a normal bag scan so the real delivered bag item — with the normal bag rules — is evaluated. `PLAYER_EQUIPMENT_CHANGED` while the panel is open re-evaluates a pending recommendation (`NS.InvalidateQuest`).

## Bag scan and equip flow

1. `NS.OnBagsChanged(event)` increments a scan generation, pauses in combat, clears backoff on level-up/spell/skill changes, and schedules `RunScan` after a 0.6 s debounce (`C_Timer.After`). If a scan is already pending or running it is skipped; later events supersede it via the generation counter.
2. `FindBestUpgrade` iterates bags 0–4 (up to 100 slots each) and yields every 12 items through a coroutine so the client stays responsive; the coroutine is resumed via `C_Timer.After(0, step)` and aborts if the generation changed or combat starts.
3. `NS.CompareGear(link, score, true, bag, invSlot)` rejects, with a reason stored for the report: inaccessible/pending links, non-equipment inv types (bag, quiver, tabard, body, ammo), items not equippable or above required level, untrained armor/weapon proficiency, profession tools (when `skipTools`), unreadable bag state, locked or restricted bag items, BoE items (unless `equipBinds` or already bound), weapon setup conflicts (`lockWeapons`, shield rules, dual-wield, tool hold), unique/category limits, protected slots, failed backoff links ("Retry cooldown"), non-positive or non-finite score gains, and missing upgrades for dual slots. Two-handed off-hand comparisons include the displaced off-hand score. Finger and trinket items compare both slots (11/12 and 13/14) and the weaker slot is targeted only when it is safe.
4. Only the single best upgrade is returned. `RunScan` then either publishes a preview/recommendation or, for automatic mode, revalidates the exact bag location (`AG.BagItemLink(action.bag, action.invSlot) == action.link`) and rebuilds the comparison with a fresh scorer immediately before acting.
5. `AG.EquipAction(action)` prefers a slot-targeted equip API and falls back to `UseBagItem` on the bag location; if targeting fails, the link is marked failed. `ConfirmEquip()` checks the destination slot (or the other dual slot) for the expected item; otherwise `VerifyEquip` runs after `EQUIP_TIMEOUT = 0.8` s, retries the bag use once if still unverified, and finally logs "Equip could not be verified" and marks the link failed. `EQUIP_UNVERIFIED` triggers a fresh scan.
6. `NS.PreviewBags()` (`Scan Bags`, always a preview even in automatic mode) and `/ag test` never equip.

### Refusal backoff

`MarkFailed(link)` keeps a per-link strike count: delay = `min(30 * 2^(strikes-1), 300)` seconds, i.e. 2, 4, 8, 16, then 30 minutes for later strikes. The cache holds at most 128 links (oldest eviction). `IsFailed` returns true until `retryAt`, keeping the strike count so repeats escalate. Backoff clears on `PLAYER_LEVEL_UP`, `SPELLS_CHANGED` or a skill change that resets the spellbook/skill cache. Only the affected item link is backed off; other upgrades continue to be evaluated.

## Eligibility and gear rules

- **Armor:** class starting tier (cloth/leather/mail/plate), upgraded at level 40 only with positive evidence (spell 8737/750, `C_SkillInfo` line 413/293 rank > 0, or a worn piece of the tier). Policy `preferred` requires the trained tier, `usable` accepts any trained-or-lower tier, `force` allows a trained-tier transition even with a lower raw score. Cloaks are exempt; relics are class-gated.
- **Weapons:** weapon skill lines are checked per item subclass (`CanUseWeapon`); off-hand weapons require `CanDualWield`; shields use `CanUseShieldSetup`; `lockWeapons` blocks 2H vs 1H + off-hand swaps unless freed.
- **Tools:** known IDs, fishing-pole subclass (2/20) and name patterns identify profession tools; `skipTools` and `toolHold` are on by default. Localized names are a known limitation.
- **Uniqueness and binding:** `C_Item.GetItemUniquenessByID` (unique flag and limit category) is checked against equipped links excluding the replaced slot (and the displaced off-hand for a 2H); bag lock/bind state comes from `C_Container.GetContainerItemInfo`. If the client cannot answer, the action is not confirmed.

## Security, taint and robustness

- `AG.Accessible(value)` returns false for secret values (`issecretvalue`) and values that cannot be accessed (`canaccessvalue`); identity, links, item data, scores, gains and library accuracy fields are checked before use. Inaccessible inputs lead to "manual", "paused" or "unavailable", never to an automatic action.
- `AG.SafeCall` wraps client calls in `pcall`; no client read is assumed to succeed.
- No global fallback ranking exists: without LibForeverGear the scorer reports "Shared scorer unavailable" and automation is off.
- All timers are bounded (quest load 8 s, claim 4 s, equip verify 0.8 s, scan debounce 0.6 s) and guarded by state/interaction tokens or generation counters so stale timers do nothing.
- The addon never sends network requests or reads/writes files; SavedVariables are the only persistence. Evidence capture is opt-in and never uploads.
- Strict Lua 5.1 syntax (no `goto`, bitwise operators, `_ENV` or `table.pack`), verified with `luac5.1 -p`.

## Dependency and data provenance

AutoGear depends on the canonical [LibForeverGear](https://github.com/cbuntingde/LibForeverGear) 0.2.2 (Interface 16001). The library's ranked catalog is generated from the November 13, 2026 snapshot (server build 70938) with heuristic weights and is marked `stale, advisory only`; the installed client is build 1.60.1.71619. `GetAccuracyStatus().automatic` is `false` and `buildMatched` is false until the catalog is refreshed. AutoGear reports that status in `/ag status` and never claims validated EP or current-build accuracy. See LibForeverGear's `docs/ARCHITECTURE.md` for the data pipeline and refresh gates, and AutoGear's [VALIDATION.md](VALIDATION.md) for the live acceptance gates. The current dependency is 0.2.2; earlier dated records under `doc/` (for example the 0.2.1 remediation checkpoint) are historical.
