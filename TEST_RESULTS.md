# Verification — Dawn of the Relics

Godot 4.8 stable (6b1d9928d), Linux VM. Tests use isolated local save folders, not the user's actual save.

| Suite | Result |
|---|---|
| Editor import | PASS, no script errors |
| Startup/menu | PASS |
| Player controls, ray targeting, collision, placement | 32 checks PASS |
| World deterministic terrain, meshes, collision and round trip | PASS |
| Save, rollback, interrupted replacement, UI feedback | 46 checks PASS |
| Unsaved edits | 23 checks PASS |
| Day/night, clock, crystal light behavior and cap | 10 checks PASS |
| Creative building and atomic history/blueprints | 30 checks PASS |
| Expanded island, physical path, treasure, legacy migration | 52 checks PASS |
| Combined production scene integration | 20 checks PASS |
| Real restricted-size writes | 2 cases PASS |
| Safe quit, cancel, discard, save failure and retry | 6 scenarios PASS |

The 80×80×40 central voxel footprint was compared for seed 240619 before and after the expansion: identical SHA-256 `57b4390434ec325a6e7696ef0f1d5ce5e1f0fa4111d76751bd3d515511781bff`. Version-1 save edits were restored at their original coordinates, then saved and loaded in version 2. Real-save failure warnings in regression tests are expected; tests verified prior slot preservation.

The new suites include missing-required-feature red/green checks. This is automated behavior verification, not a fresh desktop graphical playtest. No standalone binaries or export templates, and no Android/mobile build are bundled. Screenshots in `captures/` are historical originals.
