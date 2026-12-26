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

## Active task list after e683407
- [x] A: draw JSON round trip using live generator across 200 draws, all five bands, wrong IDs and negative scales. Offline console passed 114 checks. Codec has no live consumers yet.
- [ ] A: bind capabilities and immutable rules to clients and Lua, version saves/challenges and boards. Next connect draw packets to shared placement and previews with server validation.
- [ ] B: port d144f92 picker, geometry, controls, scoring and optional retirement under Jolt. Combine Forge generator with physical bonds and lock. Preserve Campaign and cinematics.
- [ ] C: shared owner snapshots, stable IDs and bonds, races and survival rollback, timeout attribution and sizes.
- [ ] D: persistent parties, invitations, exact seats, cancellation, reconnect, loading barrier and GO.
- [ ] E: responsive lobby, cosmetic profiles, presence and avatars.
- [ ] F: compatibility, historical reads, OAuth, native/browser exports and isolated backend rollout review.
- [ ] G: rendered input journeys in eight modes, 2–4 clients, full validation and manual handoff. No deployment.
No delegation tools. Preserve untracked glue UID. Use scripts/dev_console.py as present in checkout.

### Shared draw and persistence progress
- Nakama generates room previews, carries recipes across settlement and lock. Client validates IDs and shapes and rebuilds from packets. Shared spawn offset stays zero for baseline handoff. Next compare server generation against solo custom ranges and add Forge offsets once placement fixtures are isolated.
- Offline 114 passed. Isolated protocol, rendered rooms and 13 coop handoffs passed including preview identity. See .console/gameplay/stackemteste8ba7e72320a. These fixtures supplement normal input journeys.
- Legacy rules2 saves and challenge tags added. Future challenge rejection reproduced first, then offline checks passed. New competitive scopes and legacy routing still pending. No production rollout.

### Agent activity and fresh-session handoff
No agents spawned. ChatGPT desktop bundled CLI 0.180.0-alpha.5.1 now reads stable multi_agent_v2 enabled. Current session lacks spawn, send, wait and close agent tools. No actual model assignments. First smoke task: read-only trace coop draw handoff and identify one parity risk. Release after review.
Resume santi-foundational-update at b0c6a07 plus this tracker checkpoint. Phase A next: compare custom ranges and offsets, connect capabilities and persistence. Continue B–G above per original authorization. Keep validator UID intact.

At eb4f8ef read-only review agent review completed and exited. Shared preview promotion verified by inspection. Zero server displacement differs from solo bounds-based offsets. Next test Forge displacement parity.

### Concurrent implementation at eb4f8ef
Review finished. Active assignments: architecture Sol 6.2 high (recipe, registry, profiles, boards), physics Astra 6.3 xhigh (solo, main), network Astra 6.3 high (arena lifecycle, parties), frontend Sol 6.2 medium (lobby and avatar UI). Parent owns race board and Godot test registration. Sky Race stationary contact jitter reproduced before fix and passed focused motion test after. Full integration pending. Preserve glue UID.
