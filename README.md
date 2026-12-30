# stack'em

A 3D stacking game built in Godot 4.8 with 206 playable shapes.

## Getting started

Open `project.godot` in Godot 4.8 stable and run the project. The default
scene is `app.tscn`. All playable pieces are local. Online multiplayer needs the backend described below.

New games start with a three-second countdown. Online matches use the server
clock and the timer starts after the countdown. On desktop, closing the window
or using Command+Q on Mac asks for confirmation. Online matches keep running
while the prompt is open.

Run `godot -d --path .` to see piece counts and heights in the terminal.
For example, `[Stack'em] Infinite V1 | Pieces 7 | Height 12.34 m`.

The animal sources and earlier collision experiments are included in
`collision-experiments/`. That folder is excluded from Godot's asset scan; the
pipeline reads it directly. See the automated 3D asset pipeline section below.

## Game modes

**Infinite V1** targets 18 dynamic tower pieces and retains the latest
40 once the tower rests. Rapid placements can temporarily keep more pieces
dynamic. Earlier poses are archived. **Infinite V2** retains every
body and uses the original ground coordinate system. Sleeping bodies wake
on contact. Very tall V2 towers can slow sharply on impact or collapse.

Infinite V1, V2 and Infinite Together draw from all 206 catalog shapes
and 20 extra designs. The next piece is fixed before the current drop.
Its preview shows its natural orientation and dimensions in metres.
Starting rotations are uniform in 3D. Shapes can repeat. The tower and its
condition do not influence the draw. A Very large piece never immediately
follows a Tiny or Small piece.

Enable **Show settings before Infinite** under Settings to edit the next
run. In Infinite Together the host chooses for the room. Weight is per
shape, so doubling a family weight doubles each member's chance relative
to other shapes. Structures and plates start at 4, other families at 1.
Size and incline weights are per range. Space takers use tiny and small
sizes up to 0.7×. The first piece excludes those shapes and uses medium
or larger sizes of at least 0.8×. Proportion variation stretches compatible
axes independently. Drop difficulty uses the table below at -1 or stays
fixed from 0 to 100. Saved games keep their settings.

Both solo versions use full gravity and 0.45 default friction. Mass scales
with volume and material density, with compression and limits to keep
large and tiny bodies stable together.

Rotate with the arrows, move with WASD, raise with R and drop with Space
at any angle. F lowers a piece within its remaining allowance. Optional
mouse rings rotate in place. Starting angles and horizontal offsets
(up to 3.25 m) use their full range from the first piece. The vertical
gap interpolates between these checkpoints in `scripts/solo_infinite.gd`.

| Settled pieces | Starting gap | Minimum gap |
|---:|---:|---:|
| 0 | 1.80 m | 0.20 m |
| 10 | 2.00 m | 0.45 m |
| 25 | 2.25 m | 0.84 m |
| 50 | 2.53 m | 1.36 m |
| 100 | 2.84 m | 2.10 m |
| 250+ | 3.25 m | 3.25 m |

Lowering uses the surface under the held shape. Move or rotate carefully
near the tower, since the held shape can push or catch other pieces. From
piece 251 onward, raising remains available and lowering is disabled.

A released piece advances the turn when it first contacts the supported
tower or foundation. The score keeps the highest supported height achieved
during the run. Ground contact by any piece after the foundation or leaving
the play area ends the run. Unsteady pieces can keep moving and recover.

Press P to pause or resume, or use Esc or the Pause button to open the
pause menu. Enter opens a restart confirmation during play and restarts
immediately after a loss. Restarting records your highest score. Use
**Save & Quit** in the pause menu, including while pieces are moving. Each button has its
own local Continue slot and local results. Neither version submits scores
to the shared leaderboard. Continuing consumes the save. A crash after
that point loses the run unless saved again. The older `user://infinite.run`
slot stays untouched and is not offered by either experimental button.

**Infinite Together** retains 12 dynamic pieces and a 40-piece window.
Nakama sends the current and next names, room settings and seed. Both
clients rebuild each shape from its turn number. Together has no save
option. Both solo experiments and Together share the scoring rules.

The upper-left HEIGHT score shows the highest valid height,
rounded to the nearest centimetre, shown in metres. ELITE appears only
on the first exact score of 1,337.00 m and disappears on the next valid
placement, even when the score stays the same. Skipping that height skips
the badge. The run ends successfully at or above 9,999.00 m and retains
the full result. Neither milestone depends on the number of pieces.

**Campaign** has five terrain layouts. Click a piece, move it above the
glowing base or tower and press Space. A released piece touching the dark
floor ends the run. Each level measures height above the top of the base.

**Multiplayer** supports two to four players. Pick the room capacity, share the
code, and have everyone press Ready. The host can start with two or more ready
players if everyone in the room is ready. Disconnecting forfeits your place.
You cannot join a running game, even with its original code.

Esc or P opens the game menu. Press either again to resume. Solo games pause
and Enter asks whether to restart. Online, the match and its timers keep
running. Enter asks whether to leave, with Cancel selected.

- **Infinite Together** alternates turns on one tower and shares the best height.
- **Stack Sprint** gives everyone the same 20 scattered pieces and three minutes.
  You can pick up the next piece while the tower wobbles. The last confirmed
  count and height stay visible until the tower settles again or a piece falls.
  Stack all 20 to win immediately. Otherwise the highest valid peak wins.
- **Sky Race** gives each player the same sequence at their own pace. The highest
  current settled tower after 60 seconds wins. Recover every fallen piece before
  continuing the sequence.
- **Last Standing** gives each player 30 seconds to place a piece on the shared
  tower. Timeout releases it. A collapse eliminates the player and restores the
  previous resting tower. The last remaining player wins.

In both races, click pieces to lift them, use the glowing pad for the first
piece and keep later pieces off the ground and pad. One continuing collapse
costs one of three lives. Recover fallen pieces manually. Use Arena to see
everyone and My Tower to return. Survivors take priority. If everyone is out,
peak heights decide. Piece counts break ties, then the result is a draw.

On a recorded collapse, Watch collapse and Save replay use a local cinematic
view at normal speed. Wins offer a screenshot.
The replay uses the recorded motion and has no audio track.

## Starting multiplayer

For two MacBooks on the same WiFi, follow the [installation guide](INSTALL.md). The default setup below only accepts connections from this Mac.

Start Docker Desktop and run `docker compose up -d` from this directory.
For a new checkout, follow the [Nakama setup](#nakama-setup) below first.
Check `docker compose ps` and `curl http://127.0.0.1:7350/healthcheck`.
The game uses this local Nakama server by default. Settings accepts an
HTTP or HTTPS base URL. The environment variable `STACKEM_URL` takes priority.
Docker publishes the API and console only on this Mac.

Guests use a persistent Nakama device account per server. Signed in players
use the Nakama session for the server that issued it. Create a room and share
the eight character code with players on the same server. Nakama runs
`backend/modules/arena.lua` for all four modes. It checks membership, turns,
readiness, item transitions and placement counts, chooses pieces, runs timers and decides winners.
Godot still simulates collisions and reports poses and heights. These results
are suitable for trusted playtests. Competitive play still needs independent
verification. Solo V1 and V2 results stay local.

PostgreSQL holds accounts and leaderboards. The previous SQLite file is
left untouched. Room state lasts for the active match. To reload changed
modules or repair paths after moving the project, run
`docker compose up -d --force-recreate --no-deps nakama` with PostgreSQL running.

## Local push checks

Install the workflow once per clone from the project root. Run the same command
after updating it. Check for an existing custom hook before replacing it.

```sh
python3 scripts/install_push_workflow.py
```

Run `git push` from an interactive zsh session in any worktree to run quick
checks on the current commit before connecting, push it to the matching branch
on origin, and verify the remote. After confirmation, the full gameplay suite
starts locally in the background on that exact commit. Its PASS or FAIL is
printed in the terminal when it finishes. The push output gives paths to the
status, full log and HTML report. Check the result before merging or releasing.
A passing quick result is reused for that exact commit, including on retries. The
shell setup must be installed separately as described below. In other shells,
use `git safe-push`. The pre-push hook blocks untested commits. For other
branches or tags, prepare each outgoing commit using the installed hook with
`--prepare <commit>`, then use `git push`. Deleting a branch needs no test.
The quick suite runs in a temporary local clone and blocks pushes if a tool is
missing, or a check fails or skips. The background full suite needs Docker
Desktop, Godot 4.8, Python 3, Node 22 and a display. It may take several
minutes. Its status and logs remain available even if the terminal is closed.
For explicit pushes, run the full suite separately after pushing. Local hooks
only apply where installed.

For ordinary `git push` in zsh, source `scripts/git_push.zsh` from your
shell startup file. Existing terminal sessions must reload that file. The
shell function only intercepts bare `git push` in enabled clones; commands
with explicit arguments and commands in other repositories use normal Git.

## Testing gameplay

On a fresh checkout, run `godot --headless --import` once with Godot 4.8.
Use Python 3 and Docker Compose. The quick suite reads the Compose configuration
without starting a server.

* Run `python3 scripts/dev_console.py` before committing. It plays all twelve
  campaign levels with movement, rotation and drop inputs, misses a precision
  drop, checks the results and exercises both Infinite variants. A skipped
  test, engine error, missing completion message or timeout fails the run.
* Run `python3 scripts/dev_console.py --full` before merging. Start Docker
  Desktop and use Node 22 or newer and a graphical session. Allow several
  minutes for the real match clocks. Two game windows open during the run.
  The suite creates its own Godot profile, Nakama port and PostgreSQL volume
  and removes them afterwards. It exercises rooms with two through four
  players, both save slots, shared turns, recovery, disconnects and timers.
  It also plays through loss, restart, victory, next level and level selection
  in the app, and checks cinematic frames against the live game and AVI export.
* Open `.console/report.html` and select Tests for the latest results.
  Expand the gameplay entries for logs and screenshots. Campaign images
  support manual review. Replay comparisons use the current board as the reference.

The Gameplay workflow runs the full suite on pull requests and pushes to
`main` and `santi-development`. Download the gameplay-results artifact
to inspect failures. Repository rules determine whether the check blocks a merge.

Run `godot --headless --fixed-fps 60 -s scripts/validate_infinite_live.gd`
for the live solo Infinite gameplay checks. For synthetic performance measurements,
run `VERSION=2 COUNT=1000 godot -s scripts/benchmark_solo.gd` and repeat
with VERSION=1. This constructs an ideal cube stack and measures idle,
save, load and impact costs. It does not simulate building the whole stack.
The older Infinite tests below cover the original rules.

Run `godot --headless --fixed-fps 60 -s scripts/validate_terrain.gd`.
For 100 centered drops on flat plates using the rotation controls and lowering each piece, run
`godot --headless --fixed-fps 60 -s scripts/validate_tall_infinite.gd`.
Append `-- --full` to try 1,338 placements or `-- --cap` to attempt 9,999 metres. Run `validate_infinite_limits.gd` for
short boundary fixtures, `validate_infinite_restore.gd` for a temporary
single-use slot and `validate_infinite_progression.gd` for shape trials.
Run `validate_infinite_spawn.gd` for selection, camera framing, offsets,
sliding, tipping and impact response in both Infinite modes.
`survey_infinite_faces.gd` measures candidate orientations for all models.
`uv run scripts/verify_infinite.py`
tests the Nakama Lua callbacks with synthetic poses.
For network tests use a separate test database and port. Point
`STACKEM_URL` at that server, then run `uv run scripts/verify_arena.py`
and `godot --headless -s scripts/validate_arena.gd` with an isolated user
directory. The longest match clock runs for three minutes.

## Run the game

For the macOS Jolt checkout, open the party directly against a local Nakama server with:

```bash
cd "$HOME/Developer/Stackem-Jolt-Physics" && STACKEM_URL=http://127.0.0.1:7350 /Applications/Godot.app/Contents/MacOS/Godot --path . --windowed --resolution 1440x900 -- --party-lobby
```

The lobby shows your avatar, three open seats, and the mode selector. Use Back to reach the solo modes and Campaign. Multiplayer returns to the party screen. Online modes opens the quick mode list. For normal sign-in, omit `-- --party-lobby`. The local URL applies only to this process. See INSTALL.md for local server setup.

From the project folder, run the default scene to start with login and music.
Continue to reach the main menu.

```bash
godot --path .
```

To start with the debugger enabled, run

```bash
godot -d --path .
```

Opening `main.tscn` directly skips login, the menu, and the music player.

## Current project status

- GitHub remote: [arjuna-dev/stackem](https://github.com/arjuna-dev/stackem)
- Current asset flow is implemented in [main.gd](main.gd).
- The current local asset list is defined in [utils/available_objects.gd](utils/available_objects.gd).
- The repo contains local collision-generation experiments in [collision experiments](collision-experiments/).

## Earlier design notes

The next milestone is a polished local vertical slice: one level that remains
smooth as its tower grows, has a clear objective and scoring rules, and can be
replayed without a backend. Nakama and Hetzner should not block this milestone.

### Phase 0: checkpoint and measurements

- Commit the current asset pipeline, runtime controls, and performance cleanup
  as a known checkpoint before changing physics behavior.
- Add an optional debug HUD that records FPS, frame time, physics frame time,
  active rigid bodies, sleeping bodies, dropped pieces, and collision hulls.
- Add a repeatable stress scenario that drops the same sequence of pieces so
  collision profiles can be compared fairly.

Success gate: we can reproduce a slowdown and compare changes with numbers
instead of judging only by feel.

### Phase 1: collision quality profiles

- Generate two collision variants for every model while preserving the same
  visible mesh:
  - `quality`: the current higher-fidelity CoACD result.
  - `performance`: fewer, simpler convex hulls for large towers.
- Extend the asset manifest with profile, hull count, triangle count, bounds,
  source/license metadata, and version.
- Add a project setting or debug UI toggle for `quality` versus `performance`.
  The selected profile must affect collision geometry, not merely visual mesh
  resolution.
- Load one representative model at startup on a non-colliding inspection
  pedestal. Provide toggles for visible mesh, collision hull overlay, and the
  selected collision profile so geometry can be inspected in the running game.
- Benchmark both profiles with the same stress scenario and set an initial hull
  budget per object based on results.

Success gate: the performance profile materially improves the stress test while
still producing believable stacking behavior and recognizable contact points.

### Phase 2: physics lifecycle improvements

- Confirm settled pieces reliably enter sleep and add instrumentation for
  bodies that remain awake unexpectedly.
- Consider progressively simplifying or freezing pieces deep inside a stable
  tower, but only after testing that this does not make the tower feel fake.
- Limit expensive collision pairs through collision layers where level scenery
  or helper objects do not need to interact.
- Keep off-level cleanup and add explicit match limits where a game mode has a
  finite piece budget.
- Profile before changing physics tick rate, continuous collision detection, or
  solver settings; these can trade correctness for speed globally.

Success gate: the first target level stays responsive at its intended maximum
piece count on the development machine.

### Phase 3: level system and first level

- Define levels as data rather than hard-coded scene logic. A level needs a
  stable ID, world scene, spawn transform, ordered or seeded piece source,
  objective, failure rules, limits, scoring rules, and visual theme.
- Build a simple first level around the current flat base and geometric pieces. It
  should teach moving, rotating, and dropping before introducing moving bases
  or unusual gravity.
- Add match states: loading, ready, playing, resolving, won, and lost.
- Add local restart and deterministic replay using the level ID, rules version,
  asset manifest version, and random seed.

Success gate: a player can start, understand, finish, fail, restart, and replay
one complete level locally.

### Phase 4: local game modes and scoring

- Implement campaign as the first mode: reach a target height or place all
  pieces without an invalid ground contact.
- Record raw match facts first: placed pieces, maximum height, elapsed time,
  falls, invalid contacts, seed, level version, and physics/profile version.
- Derive the displayed score from those facts with a versioned scoring formula.
  This allows balancing later without losing the original result.
- Keep mode rules behind a small interface so time attack, limited pieces, and
  local turn-based modes can reuse the same match lifecycle.
- Store local best results before introducing online leaderboards.

Success gate: repeated runs produce explainable, deterministic result records.

### Phase 5: asset library expansion

- Select model collections only after checking redistribution rights,
  attribution requirements, visual consistency, scale, origin, and topology.
- Import new collections into a source catalog rather than directly into the
  public bucket.
- Batch-normalize scale and orientation, build both collision profiles, validate
  them in Godot, generate previews, and upload only passing assets.
- Store license and source attribution in the manifest from the beginning.
- Add automated rejection thresholds for missing meshes, excessive hull counts,
  degenerate bounds, invalid transforms, and oversized files.

Success gate: a new licensed collection can be processed in one batch command
and sampled in the inspection UI before publishing.

### Phase 6: Nakama and online services

- The local Nakama + PostgreSQL foundation now lives in `docker-compose.yml`.
  It is intentionally provider-neutral so the same services can later run on
  Hetzner with TLS, backups, monitoring, and production secrets added.
- Add authentication first, then authoritative score submission and global
  leaderboards. Multiplayer comes after those smaller integrations validate the
  deployment and client protocol.
- Keep GCP Cloud Storage for versioned public game assets; Nakama stores users,
  match metadata, results, and leaderboard records rather than model binaries.
- During earlier phases, reserve stable IDs and serializable result structures
  so the later backend integration is additive instead of a rewrite.

This keeps backend architecture moving in parallel at the schema level without
paying the operational and integration cost before the gameplay data is known.

## Nakama setup

The development backend runs Nakama 3.39 with PostgreSQL 16 in Docker. GCP Cloud
Storage remains the source for downloadable 3D objects; model binaries are not
stored in PostgreSQL or Nakama.

Create local secrets and start the services:

```bash
cp .env.example .env
# Use distinct random secrets for each placeholder. Keep the local client key.
docker compose up -d
docker compose ps
```

Local endpoints:

- Nakama API and realtime socket: `http://127.0.0.1:7350`
- Nakama console: `http://127.0.0.1:7351`
- Nakama internal gRPC port: `127.0.0.1:7349`

Stop the services without deleting player data:

```bash
docker compose down
```

Delete the local database only when a clean reset is intentional:

```bash
docker compose down --volumes
```

Run the backend infrastructure contract:

```bash
python3 -m unittest tests/test_backend_stack.py -v
```

The Godot authentication client lives in
`backend/client/nakama_auth.gd`. It supports Google ID tokens and Steam session
tickets, persists valid Nakama sessions under `user://`, and always sends
`create=true`, so the first successful provider login creates the Nakama
account automatically.

Run its headless contract:

```bash
HOME=/tmp/stackem-godot-home godot --headless --quit-after 2 \
  --path . --script res://scripts/validate_nakama_auth.gd
HOME=/tmp/stackem-godot-home godot --headless --quit-after 3 \
  --path . --script res://scripts/validate_login_flow.gd
```

The project starts at `app.tscn`, which shows the login screen before
instantiating the existing game scene. Valid saved sessions skip the screen,
and guest mode keeps local development and offline play available.

Provider adapters:

- Google checks for a `GoogleSignIn` or `GodotGoogleSignIn` engine singleton.
  The plugin must emit `id_token_received` with a Google ID token.
- Steam checks for the GodotSteam `Steam` singleton, requests an auth session
  ticket, encodes its byte buffer as hexadecimal, and submits it to Nakama.
- Development builds can expand **Development token** and paste either provider
  token to test the complete Nakama exchange without packaging a platform
  plugin.

Production builds must install and configure the selected provider plugins and
inject the public Nakama URL and server key instead of using local defaults.

Competitive score writes will go through server runtime code and an
authoritative leaderboard so clients cannot submit arbitrary scores.

### Global campaign leaderboard

`backend/modules/leaderboards.lua` creates the rank-enabled,
authoritative `campaign_global_v1` board. It exposes one authenticated read RPC:

- `list_campaign_leaderboard` returns the global page plus the requesting
  player's own record.

Successful `campaign_turns` matches write results directly from the
authoritative room runtime. Scoring version 1 uses:

```text
placed_pieces * 1000 + max_height_cm * 10 - elapsed_seconds
```

Piece count, height, elapsed time, and level ID come from server-owned match
state and canonical tower snapshots. Direct client writes to the standard
Nakama leaderboard endpoint return HTTP 403, and there is no score-submission
RPC, so clients cannot manufacture ranked results.

The game includes a **LEADERBOARD** drawer backed by
`backend/client/nakama_leaderboards.gd`. It lists scores for authenticated
players and explains that sign-in is required in guest mode. Campaign results
appear after the authoritative match completes.

Run leaderboard contracts:

```bash
python3 -m unittest tests/test_leaderboard_runtime.py -v
```

### Realtime rooms and lobby

`backend/modules/rooms.lua` provides the shared authoritative room model for the
multiplayer ideas below. Authenticated players can create and list rooms through
RPCs; joining, leaving, presence changes, ready state, and game data use
Nakama's JSON WebSocket protocol.

Room settings include mode, maximum players, team count, per-turn time,
asynchronous behavior, deterministic seed, and authoritative tick rate.
Asynchronous/turn-based modes are capped at 5 Hz to avoid wasting server CPU;
live modes can use 1-60 Hz. The current lobby exposes:

- campaign turns
- same pieces, including teams
- choose pieces
- live height and live all-pieces races
- piece bringer

The **MULTIPLAYER** drawer can host, refresh, discover, and join authoritative
rooms. `backend/client/nakama_socket.gd` supports realtime connect/disconnect,
match join/leave, presence events, and reliable or unreliable data broadcast.
The runtime now has playable authoritative flows for `same_pieces`,
`same_pieces_teams`, `campaign_turns`, `choose_pieces`, and `piece_bringer`.
`live_height` and `live_all_pieces` also have independent realtime race flows,
so every mode listed below now has distinct gameplay behavior.

Run the multiplayer contracts:

```bash
python3 -m unittest tests/test_multiplayer_foundation.py -v
```

The live socket validator requires a temporary authenticated token and match ID:

```bash
NAKAMA_TEST_TOKEN=... NAKAMA_TEST_MATCH_ID=... \
  godot --headless --path . --script res://scripts/validate_nakama_socket.gd
```

### Playable same-pieces turns

`same_pieces` is the first connected playable mode. Two or more authenticated
players join the same authoritative room and press **READY**. Nakama then owns:

- stable player order and the active player
- the shared piece index and deterministic room seed
- turn deadlines and timeout advancement
- validation that only the active player can submit the expected piece
- accepted transform broadcasts, sequence numbers, match completion, and winner

Only the active client can move, rotate, or request a drop. A local drop request
does not release physics immediately: it sends the candidate transform to
Nakama. After server acceptance, every client applies the same transform,
releases that piece, and advances to the same next object. Out-of-turn and stale
piece submissions are ignored. Timed-out turns remove the unplayed preview and
advance everyone together.

The match HUD shows lobby/playing/finished phase, ready state, current turn, and
shared piece number. The two-client validator proves ready/start, out-of-turn
rejection, accepted transform delivery to both players, turn advancement, and
deadline timeout:

```bash
NAKAMA_TEST_TOKEN_A=... NAKAMA_TEST_TOKEN_B=... NAKAMA_TEST_MATCH_ID=... \
  godot --headless --path . \
  --script res://scripts/validate_same_pieces_match.gd
```

Current authority boundary: Nakama owns the game sequence and accepted initial
piece transforms, but each Godot client still simulates the resulting rigid-body
settling. Production competitive play will need periodic authoritative tower
snapshots/reconciliation, deterministic-enough physics checks, or a dedicated
server physics simulation before collision outcomes can be trusted.

### Playable campaign turns

`campaign_turns` builds on the same authoritative turn and reconciliation flow.
The host selects a level ID, target height, and piece budget. Players alternate
drops against one shared tower. After each settled drop, Godot measures the top
of the collision geometry and includes the height in the canonical snapshot.

Nakama owns campaign progress and finishes the level when the target height is
reached or the piece budget is exhausted. A successful completion records the
finishing player, elapsed time, placed pieces, height, and a server-calculated
score directly on `campaign_global_v1`. Clients cannot manufacture the ranked
result. Campaign state is also included in asynchronous snapshots, so an
unfinished level can be resumed.

The HUD shows current height, target, piece number, and final result. The live
validator creates a two-player campaign, starts it, accepts one authoritative
drop and canonical snapshot, reaches the target, and verifies winner and score:

```bash
NAKAMA_TEST_TOKEN_A=... NAKAMA_TEST_TOKEN_B=... \
  godot --headless --path . \
  --script res://scripts/validate_campaign_turns.gd
```

### Playable choose-pieces draft

`choose_pieces` adds a server-owned draft before the shared tower starts.
After every player is ready, Nakama creates the configured piece pool and
alternates draft turns. The HUD shows the remaining choices only to the active
drafter. Invalid, stale, duplicate, and out-of-turn claims are ignored.

When the pool is empty, each player's drafted pieces become their private
inventory. On a placement turn the player selects one owned piece, previews it
with the normal transform controls, and submits it with the shared sequence
number. Nakama rejects assets outside that player's inventory and removes an
accepted asset before broadcasting the drop. Draft pool, draft turn, and all
inventories are persisted for asynchronous resume. Expired draft turns
automatically claim the first remaining piece, preventing abandoned drafts
from deadlocking.

Sequence index and asset identity are separate throughout the client and
server. This also fixes wrapped queues in the existing modes: piece 11 can use
asset 1 without being mistaken for authoritative sequence 1.

The live validator proves alternating draft ownership, out-of-turn rejection,
inventory distribution, unowned-drop rejection, and owned-drop broadcast:

```bash
NAKAMA_TEST_TOKEN_A=... NAKAMA_TEST_TOKEN_B=... \
  godot --headless --path . \
  --script res://scripts/validate_choose_pieces.gd
```

### Playable same-pieces team relay

`same_pieces_teams` is a relay over one shared canonical tower. Party
matchmaking keeps party members together; manually hosted rooms assign players
to the least-populated team. Before play starts, Nakama rebuilds the player
order by alternating teams and rotating through teammates, so one team cannot
take consecutive turns merely because its members joined together.

The authoritative state exposes the current and winning team. The HUD
distinguishes your turn, a teammate's turn, and an opposing team's turn. When
the shared piece budget ends, Nakama derives the winning team from the final
accepted dropper and persists that result with the asynchronous match.

This is intentionally a relay mode. It does not create one independent tower
per team; separate simultaneous towers belong to the live competition modes.

The four-client validator proves balanced manual assignment, alternating team
turns, canonical settlement, and server-owned team victory:

```bash
NAKAMA_TEST_TOKEN_A=... NAKAMA_TEST_TOKEN_B=... \
NAKAMA_TEST_TOKEN_C=... NAKAMA_TEST_TOKEN_D=... \
  godot --headless --path . \
  --script res://scripts/validate_same_pieces_teams.gd
```

### Playable piece bringer

`piece_bringer` begins with a private ordered-loadout phase. Each player chooses
a unique set of GCP-backed models in contribution order. Nakama derives the
required loadout size from the piece budget and player count, caps impossible
budgets against the available catalog, and keeps submitted loadouts hidden
until every player has locked in.

Nakama then round-robin interleaves the loadouts into one immutable shared
queue. For example, `[Bear, Cat]` and `[Bunny, Cow]` become
`[Bear, Bunny, Cat, Cow]`. Every placement must match the authoritative asset
at the current sequence index; clients cannot substitute another model. The
loadouts, submission flags, and final queue are persisted for asynchronous
resume.

The live validator proves hidden partial submissions, exact interleaving,
wrong-model rejection, accepted-model broadcast, and queue advancement:

```bash
NAKAMA_TEST_TOKEN_A=... NAKAMA_TEST_TOKEN_B=... \
  godot --headless --path . \
  --script res://scripts/validate_piece_bringer.gd
```

### Playable live races

`live_height` and `live_all_pieces` run every player concurrently. Each device
simulates only its owner's tower; Nakama keeps an independent authoritative
progress record, piece index, settlement gate, canonical snapshot, height, and
elapsed time for every racer. Opponent physics are not rendered locally, which
keeps collision and rendering cost proportional to one tower per device.

The race HUD shows every player's accepted piece count and canonical height.
`live_height` finishes when the first accepted snapshot reaches the configured
target. `live_all_pieces` finishes when the first player settles the configured
piece budget. A player cannot submit the next piece while their prior one is
settling, and another player can never advance or overwrite their progress.

Run the same two-client validator once per finish rule:

```bash
NAKAMA_TEST_TOKEN_A=... NAKAMA_TEST_TOKEN_B=... \
LIVE_TEST_MODE=live_height \
  godot --headless --path . \
  --script res://scripts/validate_live_race.gd

NAKAMA_TEST_TOKEN_A=... NAKAMA_TEST_TOKEN_B=... \
LIVE_TEST_MODE=live_all_pieces \
  godot --headless --path . \
  --script res://scripts/validate_live_race.gd
```

### Tower snapshot reconciliation

The first reconciliation layer now closes most visible drift between turns.
After Nakama accepts a drop, the match enters a `settling` phase and does not
open the next turn. The dropping client waits until all dropped bodies are
sleeping or below small linear/angular velocity thresholds, then submits one
piece-indexed transform for every accepted piece.

Nakama accepts that snapshot only when:

- it comes from the player whose drop was accepted
- its `after_piece_index` matches the authoritative sequence
- it contains exactly one unique body for every accepted piece
- all positions and quaternions are finite and within bounded world ranges

The canonical snapshot is broadcast to every participant. Clients zero body
velocity, apply the same transforms, put reconciled bodies to sleep, and only
then create/enable the next piece. A ten-second settlement timeout prevents a
disconnected reporter from deadlocking the room.

This provides canonical between-turn tower state and visual convergence. It
does not make Nakama a 3D physics simulator: the active Godot client still
originates the settled transforms. Competitive collision authority still needs
server-side simulation, independent verification/consensus, or replay-based
validation.

### Query-based matchmaking

Players can enter matchmaking from the multiplayer drawer instead of manually
hosting or browsing rooms. Each ticket carries:

- exact string properties for game mode, timing class, and solo/team preference
- a numeric skill estimate and a configurable accepted skill window
- minimum/maximum player counts appropriate for solo or team play

Nakama evaluates every player's query symmetrically, so tickets only pair when
their requested mode/timing/team properties agree and both skill windows accept
the other rating. Timing classes currently map to blitz (5 seconds), rapid (30
seconds), classic (5 minutes), daily (24 hours), and live (20 Hz).

The registered `matchmaker_matched` runtime callback derives room settings from
the matched properties and creates the same authoritative `rooms.lua` match
used by manual hosting. Clients receive the shared match ID, auto-join it, and
continue through the existing ready/turn/reconciliation flow. Search tickets
can be cancelled from the UI.

The three-client validator proves compatible pairing, skill-window matching,
incompatible-mode isolation, automatic room joining, and ticket cancellation:

```bash
NAKAMA_TEST_TOKEN_A=... NAKAMA_TEST_TOKEN_B=... NAKAMA_TEST_TOKEN_C=... \
  godot --headless --path . --script res://scripts/validate_matchmaking.gd
```

### Parties and team matchmaking

Players can create an open party, share its server-issued ID, join/leave, and
queue the full party for a team match. Party matchmaking uses Nakama's native
party ticket, so only the leader queues or cancels while every member receives
the resulting match and auto-joins.

The matchmaker callback groups entries by `party_id`, assigns one stable team
number per party, and stores the user-to-team mapping in the authoritative room
parameters. The room applies that mapping as each presence joins; team identity
therefore comes from the server, not from a client-selected value.

The four-client party validator creates two parties of two, matchmakes both
leaders, auto-joins all members, and proves teammates share a team while
opposing parties do not. The team-relay validator above then covers the actual
turn and victory behavior:

```bash
NAKAMA_TEST_TOKEN_A=... NAKAMA_TEST_TOKEN_B=... \
NAKAMA_TEST_TOKEN_C=... NAKAMA_TEST_TOKEN_D=... \
  godot --headless --path . \
  --script res://scripts/validate_party_matchmaking.gd
```

### Durable asynchronous games

Turn-based modes now survive every player disconnecting and Nakama restarts.
Each asynchronous room receives a stable game ID and writes a server-owned
snapshot to the `stackem_async_matches` Nakama storage collection after joins,
leaves, ready changes, accepted drops, canonical tower snapshots, turn
timeouts, and settlement timeouts.

The persisted record contains the participant list, teams, room rules,
deterministic seed, player order, active turn and deadline, piece/sequence
indexes, winner, and the last canonical tower snapshot. Session IDs are never
persisted. Disconnecting marks an asynchronous participant offline instead of
removing them or forfeiting their turn.

When nobody remains connected, the authoritative match process shuts down
after one minute to release memory and CPU. **MY SAVED GAMES** lists only games
where the authenticated account is a participant. Selecting one reuses the
live match when it still exists, or creates a new authoritative process
restored from the durable snapshot. The storage record is system-owned and
cannot be written directly by clients.

This storage belongs in Nakama/PostgreSQL, not the GCP asset bucket. GCP
continues to hold immutable 3D assets; Nakama storage holds mutable gameplay
state.

## Running

Android install and debug shortcuts are also listed in [cheatsheet.md](cheatsheet.md).

```bash
adb install "stack'em.apk"
adb logcat -s godot
```

## Desktop controls

- A and D move sideways. W moves away from you and S moves closer.
  R raises the piece and F lowers it. Shift with Up or Down also changes height.
- Up and Down tilt the piece. Left and Right roll it. Hold Shift with Left
  or Right to turn it. Q and E turn the camera.
- In side view, use A and D for sideways movement, R and F for height,
  and the Left and Right arrows to rotate.
- Hold Command to double piece movement from 6 to 12 metres per second
  and rotation from 90 to 180 degrees per second.
- Space drops the piece. Esc pauses Infinite and leaves other solo modes.
- Trackpad pinch or the mouse wheel zooms. Two-finger movement or
  middle-mouse drag orbits fully around the current active piece,
  `Shift` + gesture or `Shift` + middle-mouse drag pans, and double
  middle-click resets focus to the active piece
- Mouse handles are off by default. Enable them under Settings to rotate
  the selected piece around any axis. Trackpad gestures work independently.
- F11 toggles full screen. Esc closes the current screen.
- Infinite gives control of the next piece after settling. In terrain modes
  click another piece after the previous drop settles.

## Audio

`audio_manager.gd` owns game-wide music and one-shot sound-effect hooks.
Gameplay, lobby/menu, drop, contact, and UI-select events are already routed
through it. Until final audio files are provided, both lobby and gameplay music
use `res://art/House In a Forest Loop.ogg`, while SFX slots are optional and
fall back to small generated in-memory tones when no file is assigned.

Replace the temporary audio by assigning these exported paths on the
`AudioManager` node in `app.tscn`:

- `lobby_music_path`
- `gameplay_music_path`
- `ui_select_sfx_path`
- `ui_back_sfx_path`
- `drop_sfx_path`
- `contact_sfx_path`
- `lobby_status_sfx_path`

Validate the audio contract:

```bash
HOME=/tmp/stackem-godot-home godot --headless --path . \
  --script res://scripts/validate_audio_manager.gd
HOME=/tmp/stackem-godot-home godot --headless --path . \
  --script res://scripts/validate_audio_wiring.gd
```

Validate the 2.5D mode contract:

```bash
HOME=/tmp/stackem-godot-home godot --headless --path . \
  --script res://scripts/validate_game_modes.gd
HOME=/tmp/stackem-godot-home godot --headless --path . \
  --script res://scripts/validate_leaderboard_scopes.gd
HOME=/tmp/stackem-godot-home godot --headless --path . \
  --script res://scripts/validate_25d_mode.gd
```

## Runtime performance

The old scene-level Horse stress test was removed. It instantiated 37 horses
with 64 convex shapes each, plus another 64-shape rigid body, before gameplay
started.

Dropped pieces now stop running their gameplay scripts and are allowed to
sleep through Godot physics. Download requests clean themselves up, parsed GLBs
are cached as `PackedScene` resources for later queue cycles, collision-only
meshes are freed after their shapes are created, and pieces that fall below the
level are removed.

## 3D collision workflow we recovered

We ran into a problem with Godot's default multiple-convex-shapes generation: it was fast enough, but the generated convex hulls were too thick and inaccurate for a stacking game.

The workaround we used was:

1. Run convex decomposition outside Godot.
2. Import the decomposed result into Blender.
3. Rename the generated parts so Godot recognizes them as convex collision nodes.
4. Set the origin to the center of mass.
5. Export as a Godot-friendly `.glb`.

This workflow was recovered from the Reddit thread:

- [How to create multiple convex shapes that are a bit better than godot's default?](https://www.reddit.com/r/godot/comments/1inahx2/how_to_create_multiple_convex_shapes_that_are_a/)

The decomposition tools mentioned there were:

- [V-HACD](https://github.com/kmammou/v-hacd)
- [CoACD](https://github.com/SarahWeiii/CoACD)

## Repo evidence related to that workflow

- [Horse-coacd.glb](Horse-coacd.glb)
- [Horse.tscn](Horse.tscn)
- [main.tscn](main.tscn)
- [collision experiments](collision-experiments/)

The included experiment files preserve earlier collision tests and generated models.

## Automated 3D asset pipeline

We vendored a cleaned-up version of the Blender script originally referenced here:

- [arjuna-dev/blender-batch-process-decomposed-images-for-godot](https://github.com/arjuna-dev/blender-batch-process-decomposed-images-for-godot/blob/main/main.py)

Local copy:

- [scripts/process_decomposed_meshes.py](scripts/process_decomposed_meshes.py)

The pipeline now runs end-to-end from the CLI and supports one asset or a batch:

1. CoACD decomposes each source OBJ into convex hulls.
2. Blender runs headlessly and combines the original visible GLB with those hulls.
3. Blender calculates a volume-weighted center from the convex hulls and
   shifts visual and collision geometry together so the exported origin is the
   physical center of mass.
4. Collision meshes are named with Godot's `-convcolonly` convention.
5. The outer CLI validates the GLB structure and loads it through Godot's
   runtime `GLTFDocument` API.
6. Upload to Cloud Storage is available as an explicit opt-in step.

At runtime, `obj_x.gd` finds the tagged hull meshes, turns them into
`CollisionShape3D` children of the active `RigidBody3D`, hides their rendered
geometry, and disables the placeholder box collision.

### Example CLI usage

Install Blender, the CoACD command line tool, and Godot, and make them available
on your PATH. On macOS, the script can also find Blender and Godot in
`/Applications`. Use `--blender`, `--coacd`, or `--godot` to select a specific
executable. The included animal pack is the default source. For other models,
provide a source root with matching `GLTF/<name>.glb` and `OBJ/<name>.obj`
files using `--source-root`.

Build all animals:

```bash
python3 scripts/build_3d_assets.py
```

Build a subset while tuning collision quality:

```bash
python3 scripts/build_3d_assets.py \
  --names Horse Giraffe \
  --threshold 0.04 \
  --max-hulls 64
```

Reuse existing CoACD output and only repeat Blender export/validation:

```bash
python3 scripts/build_3d_assets.py --skip-decomposition
```

Preserve source origins for comparison while debugging:

```bash
python3 scripts/build_3d_assets.py \
  --skip-decomposition \
  --skip-center-of-mass
```

Preview the command without changing files:

```bash
python3 scripts/build_3d_assets.py --names Horse --dry-run
```

Build, validate, and upload the selected assets:

```bash
python3 scripts/build_3d_assets.py \
  --names Horse Giraffe \
  --upload gs://stackable-objects
```

Outputs are written to `build/3d-assets/` with a `manifest.json` containing
sizes, SHA-256 hashes, visible mesh counts, and collision hull counts. Temporary
CoACD output is kept in `build/3d-assets-work/` so it can be reused.

### Why runtime collision conversion is necessary

Godot's `-convcolonly` conversion is an editor import feature. The game loads
downloaded GLBs with `GLTFDocument` at runtime, so it must apply the convention
itself. The tagged meshes are deliberately kept in the GLB and converted by
`obj_x.gd` after download.

### Possible Blender-free follow-up

Blender currently performs the reliable scene merge, loose-part separation,
node naming, and GLB export. A future replacement could use a glTF-native CLI
or library, but it must preserve:

- the original visible scene and materials
- one node per decomposed convex hull
- transforms shared by visual and collision geometry
- exact collision node names

The outer `build_3d_assets.py` command isolates Blender behind one interface, so
we can replace that implementation later without changing the game or upload
workflow.

## Native pieces and materials

Open **Piece library** from the main menu to browse and search all 206 shapes.
Drag to rotate the preview and scroll to zoom. **Play this piece first** starts
a 3D game with the selected shape. Esc brings you back to that preview.

Regenerate `architecture_groups.json` after catalog changes with
`godot --headless -s scripts/classify_architecture.gd`. The Infinite clients
and Nakama need the same file. Sky Race uses `infinite_pieces.json`.
The campaign uses explicit layouts
in `game_levels.gd`. The room server sends a common order for races.

The animal models remain available for separate asset experiments.
Run `godot --headless --script scripts/validate_native_piece_physics.gd`
to check for duplicate geometry. The Python catalog generator only produces
candidates from design notes. Check actual meshes before adding entries.

The repo also vendors normalized OBJ topology for 123 requested Platonic,
Archimedean, Catalan, Johnson, prism, antiprism, pyramid, and dipyramid names
from the MIT-licensed
[shapes2stl](https://github.com/gecrooks/shapes2stl) project. These exact local
resources take precedence over procedural fallbacks. Regenerate the OBJ files
and map with:

```bash
python3 scripts/convert_polyhedra_stl_to_obj.py
python3 scripts/generate_polyhedra_resource_map.py
```

Every active body uses a `PhysicsMaterial` and defaults to the animal profile:

- bounce `0.0`
- friction `0.9`
- rough enabled
- absorbent disabled by default

The development HUD exposes bounce, friction, rough, angular damping, linear
damping, face snapping, and a non-liquid material density dropdown. Body mass
is recalculated from estimated collision volume multiplied by density. Invented
and astronomical materials remain commented out in
`physics_material_catalog.gd`.

Validate native generation and physics:

```bash
HOME=/tmp/stackem-godot-home godot --headless --path . \
  --script res://scripts/validate_native_piece_physics.gd
```

## Basics of Levels and level design

- A level is composed of sets of pieces, their order of appearance, a world and a dropping starting point in the world
- The world is a predefined set of static geometric shapes and colors. They can have a few objects which are not static and support collision when it makes sense for a specific level to make it interesting

## Ideas for Game modes

- Story/adventure/campaign mode: there is a defined set of levels with increasing difficulty (but still there are high scores for max height reached, less time taken, min used pieces. Each level can be passed by reaching a certain height or by using up all pieces. Can be played by more than 1 player, they take turns per piece.
- Multiplayer same pieces: async, each player owns the same set of pieces from the start players takes turns, 30s per move limit as base (but configurable in game settings, blitz could be 3 or 5s) and there should also be a day long wait move. From 2 to 5 players? Could also have free time per move but have a general countdown like in chess, basically reuse chess timing rules and modes. Pieces keep appearing and are unknown at the start of the game, like tetris.
- Multiplayer same pieces teams: same as 'Multiplayer same pieces' but with 2-5 teams each with 2-5 players
- Multiplayer choose pieces: same as 'Multiplayer same pieces' but here there is a single set of pieces and players take turns to choose each a piece they want to own until all pieces are gone. Could end up in tie if the tower doesn't fall after all pieces are used up.
- Multiplayer live height competition: 2 to 5 players compete at the same time to each reach a certain height (time tie-breaker)
- Multiplayer live all-pieces competition: 2 to 5 players compete to use up all pieces in the least time (time tie-breaker)
- Multiplayer piece bringer: each player brings/chooses their own set of pieces before the match and the order. Then the pieces are interleaved and both players play the same set of interleaved pieces.

## Some other cool ideas

- allow for users to design their levels (by choosing which pieces to use in a game and in which order)
- allow for users to submit their 3d models
- challenge of the day (level of the day)

## Ideas for Level design

- 100 bananas
- Smithsonian
- dinosaurs
- old-school scale mechanism, player must have a balanced scale and reach a certain height
- 3d models of a whole family or neighbourhood
- big monuments of the world theme
- antique greek sculptures
- cyberpunk theme
- roman theme
- space theme
- antique prehispanic aztec sculptures theme
- 3D model of a weight lifter lifting heave weights as rigid (or not rigid) base
- Atlas statue base as rigid world base starting point
- circus act with strong man at the bottom
- basic 3d geometric shapes (cube, prisms, tetrahedron, pyramid, icosahedron, dodeca-icosahedron, etc.)
- build on a moving waiter carrying plates that goes from to side to side, you must calculate when to drop
- on a flying plane you must build horizontally from the nose of the plane
- on a boat, reach a required height with minimal pieces or sink
- in very little time you must click fast to reach a height-pieces are flat but at least one must be standing! (think basic building jenga-style blocks)
- 4 objects are the initial base, choose your pieces order before the game
- 3 spheres are the initial base, choose your pieces order before the game

## Ideas for game mechanics

- Introduce materials and friction coefficients per material (there could be wet shapes)
- Introduce centers of mass different for each shape
- Introduce weight

## Sources for free 3D models

### Objaverse 1.0

This is the strongest choice when raw collection size matters. It contains more than 800,000 downloadable 3D objects, distributed primarily as GLB files, with metadata and a Python API for bulk processing. The collection includes approximately 721,000 CC BY models and 3,500 CC0 models. It also contains noncommercial and share alike models, so license filtering is essential.

For a commercial game, I would initially accept only:

CC0
CC BY, provided you maintain proper attribution

Exclude licenses containing NC. Consider SA assets only after reviewing how you intend to modify and distribute them. Creative Commons confirms that CC BY permits commercial adaptation with attribution, while NC licenses permit only noncommercial use.

### Objaverse XL

This is the answer when you literally want the biggest possible collection. It contains more than 10 million objects, including roughly 3.5 million objects indexed from Thingiverse, 800,000 from Objaverse 1.0, 72,000 Polycam scans, and thousands of public domain museum objects.

I would not begin production with the entire collection. Many objects are untextured STL files, complex scans, multipart scenes, or models that need substantial cleanup. It is better treated as a searchable source corpus from which you create a curated subset.

### Poly Pizza

Poly Pizza currently offers more than 10,500 free low poly models and is probably the easiest source for quickly producing a working prototype. It includes many large prop packs covering food, furniture, plants, household objects, fantasy objects, pipes, geometric structures, and miscellaneous items.

This is particularly appropriate for a Bausack inspired game because many models already have simple silhouettes and manageable geometry. Licenses vary between models, so record the Creative Commons license attached to every download. Poly Pizza explicitly requires users to follow each model’s applicable license.

### Blendkit

Blendkit currently advertises roughly 63,000 free assets, including a substantial collection of models directly accessible inside Blender. Everything in the library can be used commercially under either its royalty free license or CC0 license. The royalty free license permits models to be embedded in a game, but does not permit reselling the models themselves as an asset collection.

Models tend to be more detailed than Poly Pizza models, so many will need mesh reduction and simplified collision geometry.

### Smithsonian 3D

Smithsonian provides thousands of downloadable CC0 scans that can be transformed and used commercially. Its catalogue currently exposes roughly 4,000 searchable 3D packages, including tools, vessels, sculptures, fossils, machinery, instruments, and unusually shaped historical objects.

These are excellent for adding strange silhouettes, although many scans are too detailed for direct use and should be simplified.

### Kenney and Quaternius

These collections are smaller, but they are among the cleanest options for game development. Kenney provides thousands of free game assets and licenses its asset page downloads under CC0. Quaternius provides hundreds of low poly models under CC0, generally supplied in formats such as OBJ, FBX, glTF, and Blender.

They are ideal for creating your first hundred or several hundred pieces before adding less consistent models from larger libraries.

Possible collection strategy:

1. Start with Poly Pizza, Kenney, and Quaternius. This gives you a visually coherent and technically manageable prototype.
2. Add several thousand models from Objaverse 1.0, filtering for CC0 and CC BY, single object models, reasonable polygon counts, and tags such as vase, bottle, chess, fruit, toy, sculpture, tool, furniture, abstract, ring, cone, cylinder, and ornament.
3. Add selected Smithsonian models for unusually shaped pieces that produce interesting balancing behaviour.

## Local development console

Run `python3 scripts/dev_console.py` from the repository root with Python 3.10
or newer and Docker Compose installed. Open `.console/report.html` directly.
Each run replaces the pages and `.console/run.json`, refreshes the Markdown
index and returns a nonzero exit code if the suite fails. Failure details
stay in the terminal. Keep terminal logs private.

The online route check looks for source references. It cannot prove that a
branch executes. Run live checks separately against an isolated server.
For changes, first add a failing test, run the command, implement the change
and run it again. Review any change to the Godot, Nakama, Lua or PostgreSQL
boundary explicitly before updating the route in `scripts/dev_console.py`.

For optional screenshots with Chrome installed, run
`uv run --with playwright scripts/check_console.py` and open
`.console/browser.html`. Run this again after refreshing the console.

### Gameplay checks

Use Godot 4.8 with project assets imported. Set `GODOT` to the editor
executable if it is outside PATH. Without Godot the engine checks show as
skipped. Run only the gameplay group and runner tests with
`python3 -m unittest discover -s tests -p test_godot.py -v`.

The default console runs five offline Godot validators. The arena test
replaces the socket write with an in memory capture. Authentication tests
build requests locally. Other validators remain separate, including tests
that need a running server. Counts describe checks, not line coverage.
