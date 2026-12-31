# Security policy

## Supported versions

| Version | Supported |
| --- | --- |
| 1.5.x | Yes — current source line |
| Earlier than 1.5.0 | No |

AutoGear targets World of Warcraft: Forever 1.60.1 (Interface 16001) with LibForeverGear 0.2.2. Reports about other clients or game versions are out of scope unless they reveal a defect in this addon itself.

## Reporting a vulnerability or safety issue

Use GitHub's private vulnerability reporting for this repository if it is enabled on the Security tab (preferred), or open a minimal issue that describes the risk **without** including exploit details, personal data, raw client captures, `AGE1:` evidence records, SavedVariables or account/character/server identifiers. Wait for a private channel before sharing details. There is no guaranteed response time or bug bounty program.

Useful reports include:

- a way to trigger an automatic equip or quest-reward claim outside the `CanAutomaticallyAct` gate, in combat, without a complete modeled-live comparison, or through a Pawn or inaccessible value;
- a taint, protected-action or combat-lockdown error originating in AutoGear code;
- unsafe handling of secret/restricted values (`issecretvalue` / `canaccessvalue`) or unguarded client API reads;
- unintended global writes, network or file access, or loading of untrusted code;
- accidental disclosure of local paths, account information or evidence captures in repository artifacts.

## Security design boundaries

AutoGear is a client-side Lua addon with explicit safeguards:

- Automatic modes are opt-in per character and act only when `AG.CanAutomaticallyAct` and `confidence = "modeled-live"` both pass for a complete live LibForeverGear comparison on Forever interface 16001. Unmodeled effects, trinkets, incomplete quest choices, payment/confirmation requirements and Pawn comparisons stay manual.
- Bag scanning and quest claims pause in combat and resume on `PLAYER_REGEN_ENABLED`; protected slots are never targeted; BoE auto-equip is off by default (or applies only to already-bound items); weapons and profession tools are locked by default.
- Client API calls are wrapped in `pcall` (`AG.SafeCall`); secret or inaccessible values lead to manual, paused or unavailable instead of an automatic action.
- Timers are bounded (quest item-data wait 8 s, claim timeout 4 s, equip verification 0.8 s, scan debounce 0.6 s) and guarded by state or generation counters; an unconfirmed claim is never repeated.
- The addon sends no network requests and reads/writes no files; SavedVariables (`AutoGearDB`, `AutoGearEvidenceDB`) are the only persistence. Evidence capture is opt-in, out-of-combat only, bounded (120 items, 8 snapshots, 256 KiB per record) and never uploads.
- The optional Pawn bridge only reads Pawn data through `pcall`-guarded calls and never supplies Automatic authority.

Do not paste raw evidence captures, SavedVariables, `AGE1:` payloads, logs with character/realm identifiers or local file paths into public issues; keep them under the ignored `.local/` directory. Never delete SavedVariables to solve an error — back them up outside AddOns first.

## Secrets and private data

Never commit tokens, credentials, private server connection data, SavedVariables, raw client captures or machine-specific artifacts. `dist/`, `.local/`, `__pycache__/`, `*.pyc` and common archive/log files are ignored by Git; verify `git status` before committing.
