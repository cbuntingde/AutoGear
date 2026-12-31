---
name: Bug report
about: Report a defect or unsafe decision in AutoGear
labels: bug
---

## Summary

A one-sentence description of the problem.

## Environment

- AutoGear version (`/ag status` or TOC version):
- LibForeverGear version (`/ag status` or `LibForeverGear.VERSION`):
- Client build from `.build.info` (`wowf` row) or `gx.log`:
- Character class, spec and level (no name or realm needed):
- Pawn installed? Pinned scale selected? (Pawn is optional and comparison-only)
- Lua used for offline reproduction (for example `lua5.1` 5.1.5):

## Steps to reproduce

1.
2.
3.

## Expected behavior

What should have happened, and why (cite `docs/USAGE.md`, `docs/ARCHITECTURE.md` or another reference if applicable).

## Actual behavior

What happened instead. Include the exact `/ag status`, `/ag log` or `/ag test` output, Lua error text and the task check outcome (recommended/manual/automatic).

## Evidence

<details>
<summary>Minimal log excerpt or Lua reproduction</summary>

```text
-- paste trimmed /ag log or /ag test output here (remove character/realm names)
```

```lua
-- or a minimal offline reproduction
```

</details>

## Checks

- [ ] I confirmed the client build above rather than assuming another game version's rules.
- [ ] I did not paste raw SavedVariables, `AGE1:` evidence captures, account/character identifiers or tokens.
- [ ] I ran the offline checks from `docs/VALIDATION.md` (or explained why not).
- [ ] I tested with Pawn disabled or a scale unpinned, to separate the shared scorer from Pawn comparison.
- [ ] This is not a security issue (see `SECURITY.md` for private reporting).
