# Foundational update

Phase A in progress. Detached baseline 2659805 preserved in history. Reference d144f92.
Single implementer, no agent tools available. Mode contract and focused isolation test passed locally.
Registry is data only. Next wire game_modes.gd and backend module loading to the same JSON, validate protocol before joining.
Use immutable mode, rules version and optional retirement for each run. Preserve old saves via adapters.
Canonical draw must include ID, model, scale, incline, rotation and offset. Snapshot must carry velocity, sleep, lock and bond targets.
B–G pending including actual input journeys, isolated server and browser validation. Keep production untouched.

Clock and handshake checkpoint (git log -1 -- mode_rules.json identifies registry baseline).
Sky Race 60s and Sprint 180s use shared data in Lua. Transport checks protocol 2 and rules 1 in both directions for room RPCs.
Offline console passed 113 checks after providing temporary uv under /private/tmp/stackem-foundation.K31WQ4/bin. No live backend actions.
Next: complete capability wiring, canonical draws and persistence. Multiplayer time expiry and real input journeys still pending.
