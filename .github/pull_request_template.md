## Summary

What changed and why.

## Type of change

- [ ] Bug fix
- [ ] New feature or gear rule
- [ ] Automation/safety behavior change
- [ ] Documentation or artwork
- [ ] Tooling / packaging / CI

## Compatibility and safety

- Client target unchanged: Interface 16001, Forever 1.60.1 / `camelot` (installed build verified: )
- LibForeverGear version used for testing:
- Does this change runtime behavior? If yes, does `AutoGear_Camelot.toc` stay byte-identical to `AutoGear.toc`?
- Does this change `CanAutomaticallyAct`, `confidence`, eligibility, combat, payment/confirmation or protected-slot behavior? Describe why it remains manual on any uncertain or secret input.
- Does the advisory posture change? (Expected: no claim of validated EP, current-build data or in-game acceptance while LibForeverGear is `stale, advisory only` and the gate in `docs/VALIDATION.md` is unmet.)

## Verification

- [ ] `luac5.1 -p` passes for every TOC-listed Lua file
- [ ] `lua5.1 tests/armor.lua` passes (checks: )
- [ ] `lua5.1 tests/evidence.lua` passes (checks: )
- [ ] `lua5.1 tests/remediation.lua` passes (checks: )
- [ ] `lua5.1 tests/shared_scoring.lua` passes (checks: ; generated-record parity: )
- [ ] `python tools/build_preview.py --replace` passes (files, bytes, SHA-256: )
- [ ] Documentation links, images and counts checked (`README.md`, `docs/`, `STATUS.md`, `CHANGELOG.md`)
- [ ] No `dist/`, `.local/`, `__pycache__/`, SavedVariables or raw captures staged
- [ ] In-game check performed? If no, state the command/checklist that remains pending and do not imply runtime acceptance.

## Unresolved limitations

Pending live checks, known stale data, unmodeled effects or follow-up work.
