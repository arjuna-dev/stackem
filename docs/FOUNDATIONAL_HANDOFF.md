Starting checkpoint 10840f7 santi-foundational-update clean. Preserve cooperative checkpoints, live sync, invites. Integration in progress.
- [ ] Default palette and lighting
- [ ] Original avatars and persistence
- [ ] Two platforms
- [ ] Forge locking
- [ ] Public endpoint and compatibility. Health, existing guest authentication, limits protocol 2 rules 1 and social profile confirmed. Inventory RPC returned 404.
- [ ] Invitations
- [ ] HUD. Confirmed single settled count and hidden solo record with focused Godot validator.
- [ ] Rematches
- [ ] Shop
- [ ] Locker
- [ ] Profile
- [ ] Rarity
- [ ] Ownership and redemption
- [ ] Cosmic Obsidian
- [ ] Crimson Dodecahedron
- [ ] Cyber Black Icosahedron
- [ ] Obsidian Spectrum
- [ ] Regression, rendered, multiplayer and security validation
Integration depends on account snapshots and match lifecycle. Production activation requires deployment approval and private code provisioning. Any authenticated permanent account may claim an available slot with a valid code.

## Continuation checkpoint

Worktree: `/Users/alejandrocamus/Documents/dev/stackem-foundational-handoff`
Branch: `santi-foundational-handoff`. The local continuation builds on
`7b2ad16`, whose direct parent is `10840f7`. Git confirmed 37 files,
1,384 insertions and 138 deletions. The original checkout is clean at
`10840f7`. This checkpoint preserves the interrupted working tree,
including unfinished source and validators. See Git for its commit ID.

The renewed brief supersedes the earlier palette, invitation expiry,
rematch and entitlement questions. The specs were supplied in the second
attachment. No production credentials or IDs are required for isolated work.

| # | Workstream | State at checkpoint |
| --- | --- | --- |
| 1 | Default theme | Provisional styling exists. Update to #10191E background and #FFFFFF inner platform. |
| 2 | Starter avatars | Five recovered avatars, Red Sphere recolor and local guest selection alignment. Focused lobby validator passed. Account round trips remain open. |
| 3 | Platforms | Provisional gameplay visuals. Verify collision alignment, mode layouts and multiplayer avatar accents. |
| 4 | Forge locking | Provisional material override and restoration. Physics and render checks remain open. |
| 5 | Public Nakama | Hosted default present. HTTPS health returned 200. Baseline handoff reported production inventory RPC missing. Check capabilities and player settings. |
| 6 | Invitations | Recovered parties and invitation flow. Five minute expiry, dedupe refresh and UI validation remain open. |
| 7 | HUD | Recovered shared HUD fixes and interrupted duplicate result guard. Test all modes and viewports. |
| 8 | Quick Restart | Recovered same-party return. Unanimous confirmation and synchronized new rounds remain open. |
| 9 | Shop | Recovered categories and redemption UI. Needs isolated and rendered checks. |
| 10 | Locker | Recovered independent equipment UI. Needs persistence and rendered checks. |
| 11 | Profile | Recovered identity view and party navigation. Needs account and rendered checks. |
| 12 | Rarity | Recovered colors and classifications match the renewed brief. Check consistent display and restricted visibility. |
| 13 | Ownership | Interrupted Lua module and synthetic test preserved. Extend limits, expiry, case handling and private provisioning. Validate live. |
| 14 | Cosmic Obsidian | Recovered preview and provisional styling. Implement full approved environment and check actual play. |
| 15 | Crimson Dodecahedron | Recovered ID and name. Approved geometry and character rendering remain open. |
| 16 | Cyber Black Icosahedron | Recovered ID and name. Approved geometry and character rendering remain open. |
| 17 | Obsidian Spectrum | Provisional visual material hook. Use approved colors and check lifetime and physics. |
| 18 | Validation | See baseline below. Final integration, browser gameplay, rendered cosmetics and regression suite remain open. |

### Baseline evidence

- Exact `7b2ad16`, Godot 4.8 and Docker Desktop 29.5.3, disposable local
  profile and Compose project. `STACKEM_URL=http://127.0.0.1:1 python3 scripts/dev_console.py --full`.
  130 offline checks, with two errors because `cosmetics.lua` and
  `tower_style.gd` were absent. The isolated server was unhealthy.
  Solo renders at both requested resolutions, campaign navigation and replay
  ran independently. Report and per-check results are under
  `/private/tmp/stackem-recovery-baseline.k2ozVF/.console/`.
- Account regression red, then green. A focused Godot party lobby validator
  rejected a wrong-category inventory snapshot, restored the same local
  guest starter in both views and checked the Red Sphere identity.
- Previous agents investigated backend, visuals and multiplayer. The usage
  limit interrupted all three. Their uncommitted Lua module, tests, visual
  code and result guard are preserved in this checkpoint.
- Continue with separate backend, visual and multiplayer ownership. Review
  client catalog and avatar behavior centrally. Register focused validators,
  run isolated integration and exports, and capture rendered evidence.

### Implementation checkpoint

- Client work adds a guarded guest session bridge into invitations, exact
  Ember Orange navigation, shared gameplay materials in the collection
  preview, and animated regular Developer polyhedra. The focused validator
  selects both Developer avatars and checks their triangulated mesh sizes
  of 108 and 60 vertices. The 1280×720 macOS pass exercised collection
  navigation with mouse and keyboard. Screenshots are under
  `.console/collection-1280/`.
- The backend specialist reported passing isolated Nakama 3.39.0 and
  3.43.1 checks for atomic redemption, concurrency, account restrictions,
  expired and disabled codes, rate limits, and persisted equipment.
- The network specialist passed isolated server tests for repeated
  restarts of two, three and four player private and public groups in all
  five modes. Rendered rematch and invite validation are in progress.
- The visual specialist passed the headless tower validator and the
  rendered macOS input check for both themes and locked finishes.
  Collapse replay material restoration is in progress.
- The restricted Web export succeeded locally. Browser input checks and
  final integrated regression remain open. Follow the
  [production runbook](FOUNDATIONAL_DEPLOYMENT.md) for authorized rollout.
