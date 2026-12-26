# Amberwild: Dawn of the Relics

Approved Dec. 25, 2026. Build on the verified Unsaved Edits release and preserve original source archive, local world save semantics, and safe quit. Work split into independent subsystems then integrated and tested.

- **Atmosphere:** continuous sky and sunlight transition, moonlit nights, gold-hour palette; hotkey N cycles to the next phase; bounded nearby lights make mint crystal blocks valuable at night.
- **Creative tools:** placement preview, undo/redo recording real block mutations, bounded in-memory two-corner copy/paste with atomic preflight for valid safe placement; reset transient tools on successful load. Do not bypass the original world mutation and save path.
- **Exploration:** enlarged deterministic island with approachable landmark ruins, secret chambers and valuable crystals; preserve old player block edits via explicit compatibility handling and avoid changing the meaning of serialized indices. Discovery HUD points toward landmarks and makes progression visible.
- **Presentation:** cohesive game HUD labels and control legend. Main menu and existing save/quit interactions are kept.

Acceptance: headless import; all original tests plus dedicated feature and integration tests; actual save roundtrip and legacy compatibility; verify ZIP contents. No claim of graphical QA unless a graphical runtime is available. No external services, paid assets, network calls, or soundtrack.
