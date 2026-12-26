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

### Integration after ff9b44e
Verified worktree, reflog and ancestry. The prior handoff is the direct parent of the motion checkpoint. All work local. Four specialists resumed with separate ownership and are now finished. Only the orchestrator stages and commits.

- A/F — Shared draws, saved rules, profile avatars, powers, optional retirement and versioned scores wired. High Rise draws only after support is known. Stack Forge promotes the existing preview. Google identity and production score data need authorized verification.
- B — Solo picker and native geometry restored, Forge powers and physical glue exercised. The separate friction probe found a moving fixture. A fixed ramp now asserts its own pose. Both 60 and 120 fixed-frame probes passed with unchanged travel limits.
- C — All five room types exercised with 2, 3 and 4 clients. Shared loss, first-frame race recovery, recipe displacement and co-op glue handoff fixed. Server protocol covers survivor attribution and rollback, race recovery and clocks.
- D/E — Party membership, leader, invitation and queue changes, arena loading acknowledgments, timed start, four seats and avatars implemented. Mixed parties tested locally. Matching retains the requested size. Cross-device and real account flows need additional playtesting.
- G — dev_console.py --full passed 133 checks including 123 offline on the integrated game before the final validation-only incline fixture fix. Evidence in .console/gameplay/stackemtest54849d983f01, supplemental rendered input smoke in stackemtest9d90bdf3f4e8. The solo and Campaign smoke uses viewport mouse and keyboard events. Multiplayer uses real input plus controlled fixture arrangements. Public health returned 200. Release Web packaging checked and debug native and Web exports built during integration. Browser smoke only reached splash in the recorded image.
- Manual verification: launch Godot with an isolated profile and a disposable local server. From a fresh profile choose guest, finish each campaign level with controls, then stack, lose, replay and resume in both solo modes. Check the two retirement settings on long runs. With 2–4 people repeat all five modes from a single party, including leader transfer, slow join, cancellation, replay, real timeout, disconnect and return. Check Google with authorized test users, old leaderboard reads, different trackpads and mobile browser sizing in a local or staging build. Verify new rules scopes against a backup before any separately approved deployment. Do not migrate or clear historical rows.

### Direct party entry and post-integration validation

- Base 32b1892 on santi-foundational-update. The 133-check report and 15 room combinations remain the gameplay baseline. No physics settings or tolerances changed. The incline probe passed with the fixture anchored across the turn.
- Orchestrator owned app and menu changes. The guest --party-lobby launch uses the normal application scene. Main-menu Multiplayer opens the party immediately and Online modes retains grid navigation. Rendered check with loopback service verified four seats, five choices, a visible stage, enabled server controls and Jolt. See README.md for the command.
- Networking agent isolated shader caches for optional parallel match-clock runs. Separate 2/3/4-player clock probes passed Sprint, Sky Race and Survival deadlines and replay in .console/gameplay/stackemtestb8c0516d5ba1. Rechecked only affected lobby, mode, settings/account, navigation and profile tests (5/5).
- The macOS debug archive and restricted Web release were built from the integration checkpoint before the entry shortcut. These are local artifacts only. External identity and real-device browser and multi-person checks remain manual. No push, merge, deployment or production write.
