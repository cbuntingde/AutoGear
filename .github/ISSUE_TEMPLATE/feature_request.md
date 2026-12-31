---
name: Feature request
about: Suggest a new feature, gear rule, display option or tooling change
labels: enhancement
---

## Problem or need

What are you trying to do that AutoGear does not currently support? Which workflow or class/spec is affected?

## Proposed change

Describe the behavior, command, option, gear rule or tooling change. Keep the safety model in mind: Automatic actions must stay gated by `CanAutomaticallyAct` and `confidence = "modeled-live"`, Pawn stays comparison-only, and unmodeled effects must abstain rather than guess.

## Accuracy and evidence

- Does this require current-build data or scoring changes in LibForeverGear (build 70938 catalog vs installed build 71619)?
- Is the requested behavior exact/measured, heuristic or unmodeled? What should happen when data is missing, restricted (secret) or the character's spec is ambiguous?
- Which client events or APIs does it need, and have they been verified against Forever Interface 16001?

## Alternatives considered

Other approaches or settings you considered.

## Scope

- [ ] Quest reward picker or bag equipping (`Quest.lua`, `Equip.lua`)
- [ ] Core settings, eligibility, automation gate or slash commands (`Core.lua`)
- [ ] Specs or optional Pawn comparison (`Specs.lua`, `PawnBridge.lua`)
- [ ] Options panel or minimap (`UI.lua`, `Minimap.lua`)
- [ ] Evidence capture (`Evidence.lua`)
- [ ] Documentation or tooling / tests
