# Stack’em development roadmap

Planning only · integration worktree

Start with **Player Statistics**, then **Achievements**. Build **Friends Leaderboards** before releasing **Daily Challenge** so the daily boards inherit the same visibility rules. Prototype daily definitions in parallel once score validation is specified. Local replay editing can also start independently. Publish **Shareable Replays** after privacy and storage decisions. Build **Spectator Mode** last because it requires new live permissions and state delivery.

## What exists

- [App](../app.gd) and [arena](../frontend/multiplayer/arena.gd) save the last count and height and best height locally for each Infinite variant and co-op. Campaign completion uses stable level IDs in `campaign_progress.cfg`. [Infinite saves](../scripts/infinite_save.gd) are single-use run snapshots. None provides a full history.
- [Nakama transport](../frontend/multiplayer/nakama_arena.gd) supports a device identity per server or a matching signed-in session. [Provider login](../backend/client/nakama_auth.gd) supports Google and Steam. Use the Nakama user ID and server, never the display name, to identify records. The [restricted web export](../scripts/export_web.py) excludes the native account and leaderboard clients. Gate online UI on actual capabilities and preserve guest play.
- The four current modes use [arena.lua](../backend/modules/arena.lua). Nakama owns membership, turn order, timers, lives and results. Clients supply physics outcomes. Server checks on pose, count, revision and height do not prove a legal simulation. The Infinite ranking RPC accepts bounded client heights. The current V1/V2 result path writes locally and does not call that submission method.
- [Campaign rankings](../backend/modules/leaderboards.lua) and [their client](../backend/client/nakama_leaderboards.gd) provide paged results and an owner record. [rooms.lua](../backend/modules/rooms.lua) contains separate room, snapshot and scoring work. Its daily timing option is a 24-hour turn. Neither that option nor the older Campaign ranking establishes results for the 12 current solo prototypes.

### Local multiplayer and replay foundations

The live lobby reads capacity limits from Nakama. A match starts only with a ready roster. Losing the socket during play forfeits that seat. Room codes close at start, so there is no late entry or reconnect to a live seat. This does not grant spectator access.

Stack Sprint and Sky Race retain the pieces and height identifiers. The server issues the shared inventory or extends the common sequence on demand. A numbered inventory item moves from available to held, released and supported or fallen. Recovering it reuses the same object. A collapse spans the first fall through physical quiet, including subsequent falls in that interval. The race camera has an Arena / My Tower toggle. Other zones show interpolated local meshes from ordered pose deltas, without colliders. Last Standing restores the previous accepted sleeping snapshot on a failed turn. Infinite Together keeps its existing shared scoring and physics window.

[Collapse film](../scripts/collapse_film.gd) captures recent transforms and visual resources in memory. A separate viewport renders the showcase, reveal and recorded motion on demand for playback and AVI. This is local video only. The longer construction recording remains available. Neither track is a trusted verification record.

## 1 · Player Statistics — high complexity

**Build.** Extend the current result callbacks and Nakama storage. Issue a run ID that survives save and resume. Persist one accepted result per account, mode, rules version and run or match ID. Deduplicate retries and reconcile aggregates from accepted events. Finalize multiplayer from the server roster before disconnects remove players. Derive wins from IDs, including ties and forfeits, instead of parsing result text.

**Profile.** Keep Infinite V1 and V2 separate. Show height in metres from integer centimetres, best and total credited pieces, records, active time excluding pauses, Campaign clears, matches, wins, losses and win rate by mode. Add daily history and unlock totals when available. Reuse rankings for comparisons. Keep personal offline records separate from verified competitive scores.

**Sync and checks.** Queue unsynced guest results locally with stable IDs. Require an explicit account association before importing them. Handle missing browser storage and multiple devices. Only import known historical fields. Test repeated submission, interrupted saves, replayed results, server changes, guest upgrades and simultaneous device sync.

**Decide** how restarts, abandoned attempts, co-op, draws and disconnects count, who can view stats and whether to import earlier personal records.

## 2 · Achievements — medium complexity

**Build.** Consume accepted statistics and Campaign completion events. Use versioned definitions for Infinite height and count, Campaign, multiplayer, daily, skill and hidden goals. Record any extra skill evidence at the source. Use a unique account and achievement key for each unlock. Validate competitive awards on the server. Only the first confirmed unlock sends a notification.

**Client and checks.** Add a progress view and nonblocking notifications on native and web, with provisional offline progress. Test retry, simultaneous devices, retroactive grants and hidden criteria. Grant no gameplay advantage. Keep the existing one-placement ELITE display at exactly 133,700 cm and completion at or above 999,900 cm independent of awards.

**Decide** which goals are secret, which require verified runs and which can be granted from earlier records.

## 3 · Friends Leaderboards — medium complexity

**Build.** No active friend workflow was found. Look up exact usernames through Nakama, then use [Nakama friends](https://heroiclabs.com/docs/nakama/concepts/friends/) for requests, acceptance, decline, removal and blocking. Extend the existing client and RPCs with player search and a Friends tab. The server should resolve confirmed friends and apply both parties’ privacy and block rules before returning [leaderboard owner records](https://heroiclabs.com/docs/nakama/concepts/leaderboards/). Compute group rank over all eligible friends, even beyond the first global page.

**Dependencies and checks.** Compare per-version records, multiplayer stats and later daily scores. Require a supported signed-in session on native or web. Test pending invitations, removal during pagination, name changes, blocked accounts, private scores and ties.

**Decide** search visibility, request limits, guest eligibility and whether offline personal bests can appear with an unverified label.

## 4 · Daily Challenge — high complexity

**Build.** Publish an immutable server definition keyed by UTC date and rules version. Include allowed build, physics settings, controls, difficulty, score metric and explicit piece IDs, orientations and spawn offsets. Use server time for opening and closing. Begin with a fixed [Campaign definition](../game_levels.gd). For Infinite, [selection](../scripts/solo_infinite.gd) currently depends on available support and spawning depends on the tower. Precompute draws and rotations with a fixed spawn reference rule. Identical absolute coordinates would require a constrained board. Test the schedule on varied legal towers before release.

**Integrity and history.** Give each ranked attempt a server ID. Check definition, timing, input order and legal actions. A seed does not guarantee identical native and web physics. Compare recorded input and periodic state against a pinned reference simulation before trusting scores, with a review path for divergent results. A video alone cannot validate physics. If parity fails, keep results unranked or separate incompatible builds. Store accepted daily results and bests by date, with global and friends views plus a history calendar.

**Test** UTC rollover, stale downloads, discarded attempts, altered inputs, duplicate finishes and native versus browser runs on identical definitions.

**Decide** attempt limits, grace periods, ties, absolute versus relative spawns, first challenge type and the validation budget.

## 5 · Shareable Replays — medium locally, high for hosted sharing

**Build.** Extend [run_replay.gd](../scripts/run_replay.gd) and [replay_avi.gd](../scripts/replay_avi.gd). The existing recorder samples viewport JPEGs every 0.2 seconds, limits the long side to 960 pixels and halves sample density after 64 MiB. Preserve automatic capture, shared match recording across turns, 4× playback, Motion JPEG AVI and victory PNG. Add pause, seeking, speed, start and end markers and a preview for full runs, creative builds or collapses. Use timestamps so sample reduction does not shift highlights. Pixel playback survives physics changes but cannot recover missing frames, sound or alternate camera views.

**Delivery.** Keep file export available offline. Browser AVI assembly uses temporary storage and a second download buffer. Bound peak memory and offer short clips. Probe [browser encoder support](https://developer.mozilla.org/en-US/docs/Web/API/MediaRecorder/isTypeSupported_static) before offering other formats. For hosted links, use Nakama for ownership, permissions and revocable IDs. Budget compressed media separately with size quotas, expiry and deletion. Avoid uploading local diagnostics. Preview captured names and HUD before sharing.

**Test** long runs, clipped boundaries after resampling, independent playback, interrupted downloads, restricted links and expiry on native and web.

**Decide** export formats, multiplayer consent, who can view a link, retention and hosting cost.

## 6 · Spectator Mode — very high complexity

**Build.** Arena currently deletes lobby codes at start, rejects late joins and counts joined users as players. Add a server-approved watch role and authorized discovery for friends, room invitees and eliminated players. Keep viewers out of slots, turns, score calculations, disconnect outcomes and all gameplay messages. Recheck blocks and room policy when joining and reconnecting.

**Synchronization.** Start with Infinite Together and Last Standing. Send a revisioned snapshot on entry, including tower poses, origin, active piece, pending drop, turn, lives and scores. Co-op retains at most 40 poses, so agree on how much of the base is visible. Stack Sprint and Sky Race already send ordered pose deltas to participants. A newly authorized viewer would also need an initial snapshot with inventory, timers and ownership. Subscribe to one selected tower at a time and recover gaps with a new snapshot.

**Client and checks.** Render interpolated visuals with an independent camera and read-only HUD. Budget bandwidth, viewer caps and optional broadcast delay. Test late joins mid-drop, switched towers, elimination, forged player actions, reconnections and slow or backgrounded browsers. Confirm identical match outcomes with and without viewers.

**Decide** host consent, visibility, delay, eliminated-player access, camera limits and per-room capacity.
