local nk = require("nakama")

local OP_STATE = 1
local OP_DROP = 2
local OP_CHAT = 3
local OP_READY = 4
local OP_TOWER_SNAPSHOT = 5
local OP_DRAFT = 6
local OP_LOADOUT = 7
local OP_LIVE_DROP = 8
local OP_LIVE_SNAPSHOT = 9

local SETTLEMENT_TIMEOUT_MS = 10000
local ASYNC_COLLECTION = "stackem_async_matches"
local CAMPAIGN_LEADERBOARD_ID = "campaign_global_v1"
local CAMPAIGN_SCORING_VERSION = 1

local MODES = {
  campaign_turns = { min_players = 2, max_players = 5, asynchronous = true },
  same_pieces = { min_players = 2, max_players = 5, asynchronous = true },
  same_pieces_teams = { min_players = 4, max_players = 25, asynchronous = true },
  choose_pieces = { min_players = 2, max_players = 5, asynchronous = true },
  live_height = { min_players = 2, max_players = 5, asynchronous = false },
  live_all_pieces = { min_players = 2, max_players = 5, asynchronous = false },
  piece_bringer = { min_players = 2, max_players = 5, asynchronous = true },
}

local function response(value)
  return nk.json_encode(value)
end

local function failure(message)
  return response({ ok = false, error = message })
end

local function decode_payload(payload)
  local ok, decoded = pcall(nk.json_decode, payload or "")
  if not ok or type(decoded) ~= "table" then
    return nil, "Payload must be valid JSON."
  end
  return decoded, nil
end

local function bounded_integer(value, minimum, maximum, fallback)
  value = tonumber(value) or fallback
  value = math.floor(value)
  return math.max(minimum, math.min(maximum, value))
end

local function shallow_copy(value)
  local copy = {}
  for key, item in pairs(value or {}) do
    copy[key] = item
  end
  return copy
end

local function sanitize_room_options(context, options)
  local mode = options.mode or "same_pieces"
  local mode_config = MODES[mode]
  if mode_config == nil then
    return nil, "Unsupported multiplayer mode."
  end

  local max_players = bounded_integer(
    options.max_players,
    mode_config.min_players,
    mode_config.max_players,
    mode_config.max_players
  )
  local team_count = bounded_integer(options.team_count, 1, 5, 1)
  if mode ~= "same_pieces_teams" then
    team_count = 1
  end

  local turn_time_sec = bounded_integer(options.turn_time_sec, 3, 86400, 30)
  local tick_rate = bounded_integer(options.tick_rate, 1, 60, 10)
  if mode_config.asynchronous then
    tick_rate = math.min(tick_rate, 5)
  end

  return {
    room_name = tostring(options.room_name or (context.username .. "'s room")),
    host_user_id = context.user_id,
    host_username = context.username,
    mode = mode,
    max_players = max_players,
    team_count = team_count,
    turn_time_sec = turn_time_sec,
    tick_rate = tick_rate,
    asynchronous = mode_config.asynchronous,
    seed = bounded_integer(options.seed, 1, 2147483647, os.time()),
    max_pieces = bounded_integer(options.max_pieces, 2, 100, 20),
    level_id = tostring(options.level_id or "first_stack"),
    target_height_cm = bounded_integer(
      options.target_height_cm,
      50,
      100000,
      500
    ),
    asset_count = bounded_integer(options.asset_count, 1, 1000, 10),
  }, nil
end

local function create_room(context, payload)
  if context.user_id == nil or context.user_id == "" then
    return failure("Authentication is required.")
  end
  local options, decode_error = decode_payload(payload)
  if decode_error ~= nil then
    return failure(decode_error)
  end
  local params, validation_error = sanitize_room_options(context, options)
  if validation_error ~= nil then
    return failure(validation_error)
  end

  local match_id = nk.match_create("rooms", params)
  return response({ ok = true, match_id = match_id, room = params })
end

local function list_rooms(_context, payload)
  local options = {}
  if payload ~= nil and payload ~= "" then
    local decoded, decode_error = decode_payload(payload)
    if decode_error ~= nil then
      return failure(decode_error)
    end
    options = decoded
  end

  local limit = bounded_integer(options.limit, 1, 100, 30)
  local matches = nk.match_list(limit, true, nil, 0, nil, "+label.open:1")
  local rooms = {}
  for _, match in ipairs(matches) do
    local ok, label = pcall(nk.json_decode, match.label or "")
    if ok and type(label) == "table" then
      label.match_id = match.match_id
      label.size = match.size
      label.tick_rate = match.tick_rate
      if options.mode == nil or options.mode == "" or options.mode == label.mode then
        table.insert(rooms, label)
      end
    end
  end
  return response({ ok = true, rooms = rooms })
end

local function is_participant(snapshot, user_id)
  for _, participant_id in ipairs(snapshot.participant_ids or {}) do
    if participant_id == user_id then
      return true
    end
  end
  return false
end

local function read_async_snapshot(storage_id)
  local objects = nk.storage_read({
    {
      collection = ASYNC_COLLECTION,
      key = storage_id,
    },
  })
  if #objects == 0 then
    return nil
  end
  return objects[1].value
end

local function list_async_games(context, payload)
  if context.user_id == nil or context.user_id == "" then
    return failure("Authentication is required.")
  end
  local options = {}
  if payload ~= nil and payload ~= "" then
    local decoded, decode_error = decode_payload(payload)
    if decode_error ~= nil then
      return failure(decode_error)
    end
    options = decoded
  end

  local limit = bounded_integer(options.limit, 1, 100, 50)
  local objects = nk.storage_list("", ASYNC_COLLECTION, 100, "")
  local games = {}
  for _, object in ipairs(objects) do
    local snapshot = object.value
    if is_participant(snapshot, context.user_id) then
      table.insert(games, {
        storage_id = snapshot.storage_id,
        room = snapshot.room,
        players = snapshot.players,
        participant_ids = snapshot.participant_ids,
        phase = snapshot.phase,
        turn_user_id = snapshot.turn_user_id,
        turn_deadline_ms = snapshot.turn_deadline_ms,
        piece_index = snapshot.piece_index,
        winner_user_id = snapshot.winner_user_id,
        active_match_id = snapshot.active_match_id,
        is_your_turn = snapshot.turn_user_id == context.user_id,
        update_time = object.update_time,
      })
      if #games >= limit then
        break
      end
    end
  end
  table.sort(games, function(left, right)
    return (left.update_time or 0) > (right.update_time or 0)
  end)
  return response({ ok = true, games = games })
end

local function resume_async_game(context, payload)
  if context.user_id == nil or context.user_id == "" then
    return failure("Authentication is required.")
  end
  local options, decode_error = decode_payload(payload)
  if decode_error ~= nil then
    return failure(decode_error)
  end
  local storage_id = tostring(options.storage_id or "")
  if storage_id == "" then
    return failure("An asynchronous game ID is required.")
  end

  local snapshot = read_async_snapshot(storage_id)
  if snapshot == nil then
    return failure("Asynchronous game was not found.")
  end
  if not is_participant(snapshot, context.user_id) then
    return failure("You are not a participant in this game.")
  end
  if snapshot.active_match_id ~= nil and snapshot.active_match_id ~= "" then
    local active_match = nk.match_get(snapshot.active_match_id)
    if active_match ~= nil then
      return response({
        ok = true,
        match_id = snapshot.active_match_id,
        storage_id = storage_id,
        resumed_existing = true,
      })
    end
  end

  -- Never attach resume_state directly to snapshot.room; that creates a
  -- recursive Lua table which Nakama cannot marshal into match parameters.
  local room = shallow_copy(snapshot.room)
  room.storage_id = storage_id
  room.resume_state = snapshot
  local match_id = nk.match_create("rooms", room)
  return response({
    ok = true,
    match_id = match_id,
    storage_id = storage_id,
    resumed_existing = false,
  })
end

local MATCH_TIMINGS = {
  blitz = { turn_time_sec = 5, tick_rate = 5 },
  rapid = { turn_time_sec = 30, tick_rate = 5 },
  classic = { turn_time_sec = 300, tick_rate = 2 },
  daily = { turn_time_sec = 86400, tick_rate = 1 },
  live = { turn_time_sec = 30, tick_rate = 20 },
}

local function matchmaker_matched(_context, entries)
  if #entries < 2 then
    return nil
  end
  local properties = entries[1].properties
  local mode = tostring(properties.mode or "same_pieces")
  local mode_config = MODES[mode]
  local timing = tostring(properties.timing or "rapid")
  local timing_config = MATCH_TIMINGS[timing]
  if mode_config == nil or timing_config == nil then
    return nil
  end

  local team_preference = tostring(properties.team_preference or "solo")
  local skill_total = 0
  local party_teams = {}
  local team_assignments = {}
  local next_team = 1
  for _, entry in ipairs(entries) do
    skill_total = skill_total + tonumber(entry.properties.skill or 1000)
    local party_id = entry.party_id
    if party_id ~= nil and party_id ~= "" then
      if party_teams[party_id] == nil then
        party_teams[party_id] = next_team
        next_team = next_team + 1
      end
      team_assignments[entry.presence.user_id] = party_teams[party_id]
    else
      team_assignments[entry.presence.user_id] = 0
    end
  end
  local team_count = 1
  if team_preference == "teams" and mode == "same_pieces_teams" then
    team_count = math.max(2, next_team - 1)
  end
  local average_skill = math.floor(skill_total / #entries)
  local host = entries[1].presence
  local params = {
    room_name = "Matchmade " .. mode:gsub("_", " "),
    host_user_id = host.user_id,
    host_username = host.username,
    mode = mode,
    max_players = #entries,
    team_count = team_count,
    turn_time_sec = timing_config.turn_time_sec,
    tick_rate = timing_config.tick_rate,
    asynchronous = mode_config.asynchronous,
    seed = math.random(1, 2147483647),
    max_pieces = 20,
    asset_count = 10,
    level_id = "first_stack",
    target_height_cm = 500,
    timing = timing,
    team_preference = team_preference,
    average_skill = average_skill,
    matchmade = true,
    party_teams = party_teams,
    team_assignments = team_assignments,
  }
  return nk.match_create("rooms", params)
end

local function public_state(state)
  local players = {}
  for user_id, player in pairs(state.players) do
    table.insert(players, {
      user_id = user_id,
      username = player.username,
      ready = player.ready,
      team = player.team,
      online = player.online,
    })
  end
  local public_loadouts = {}
  if state.phase == "playing" or state.phase == "settling" or state.phase == "finished" then
    public_loadouts = state.player_loadouts
  end
  return {
    room = state.room,
    players = players,
    phase = state.phase,
    turn_user_id = state.turn_user_id,
    turn_deadline_ms = state.turn_deadline_ms,
    sequence = state.sequence,
    piece_index = state.piece_index,
    player_order = state.player_order,
    winner_user_id = state.winner_user_id,
    winner_team_id = state.winner_team_id,
    current_team_id = state.current_team_id,
    team_turn_order = state.team_turn_order,
    snapshot_owner_user_id = state.snapshot_owner_user_id,
    settlement_deadline_ms = state.settlement_deadline_ms,
    canonical_snapshot = state.canonical_snapshot,
    storage_id = state.storage_id,
    campaign_progress = state.campaign_progress,
    campaign_result = state.campaign_result,
    campaign_score = state.campaign_score,
    campaign_score_recorded = state.campaign_score_recorded,
    elapsed_ms = state.elapsed_ms,
    draft_pool = state.draft_pool,
    draft_turn_user_id = state.draft_turn_user_id,
    piece_inventories = state.piece_inventories,
    player_loadouts = public_loadouts,
    loadout_submitted = state.loadout_submitted,
    loadout_size = state.loadout_size,
    piece_queue = state.piece_queue,
    live_progress = state.live_progress,
    race_finished_at_ms = state.race_finished_at_ms,
  }
end

local function broadcast_state(dispatcher, state)
  dispatcher.broadcast_message(OP_STATE, nk.json_encode(public_state(state)), nil, nil, true)
end

local function current_time_ms()
  return nk.time()
end

local function persistent_snapshot(state)
  local players = {}
  local participant_ids = {}
  for _, user_id in ipairs(state.player_order) do
    local player = state.players[user_id]
    if player ~= nil then
      players[user_id] = {
        username = player.username,
        ready = player.ready,
        team = player.team,
        online = false,
      }
      table.insert(participant_ids, user_id)
    end
  end
  return {
    storage_id = state.storage_id,
    active_match_id = state.active_match_id,
    room = state.room,
    players = players,
    participant_ids = participant_ids,
    phase = state.phase,
    turn_user_id = state.turn_user_id,
    turn_deadline_ms = state.turn_deadline_ms,
    sequence = state.sequence,
    piece_index = state.piece_index,
    player_order = state.player_order,
    turn_index = state.turn_index,
    winner_user_id = state.winner_user_id,
    winner_team_id = state.winner_team_id,
    current_team_id = state.current_team_id,
    team_turn_order = state.team_turn_order,
    last_drop_user_id = state.last_drop_user_id,
    snapshot_owner_user_id = state.snapshot_owner_user_id,
    settlement_deadline_ms = state.settlement_deadline_ms,
    canonical_snapshot = state.canonical_snapshot,
    campaign_progress = state.campaign_progress,
    campaign_result = state.campaign_result,
    campaign_score = state.campaign_score,
    campaign_score_recorded = state.campaign_score_recorded,
    elapsed_ms = state.elapsed_ms,
    started_at_ms = state.started_at_ms,
    draft_pool = state.draft_pool,
    draft_turn_user_id = state.draft_turn_user_id,
    draft_turn_index = state.draft_turn_index,
    piece_inventories = state.piece_inventories,
    player_loadouts = state.player_loadouts,
    loadout_submitted = state.loadout_submitted,
    loadout_size = state.loadout_size,
    piece_queue = state.piece_queue,
    live_progress = state.live_progress,
    race_finished_at_ms = state.race_finished_at_ms,
  }
end

local function persist_async_state(state)
  if not state.room.asynchronous or state.storage_id == nil or state.storage_id == "" then
    return
  end
  nk.storage_write({
    {
      collection = ASYNC_COLLECTION,
      key = state.storage_id,
      value = persistent_snapshot(state),
      permission_read = 0,
      permission_write = 0,
    },
  })
end

local function valid_number(value, minimum, maximum)
  return type(value) == "number" and value >= minimum and value <= maximum
end

local function validate_snapshot(payload, expected_piece_count)
  if type(payload.bodies) ~= "table"
    or #payload.bodies ~= expected_piece_count
    or not valid_number(payload.tower_height_cm, 0, 100000)
  then
    return false
  end
  local seen = {}
  for _, body in ipairs(payload.bodies) do
    if type(body) ~= "table"
      or type(body.piece_index) ~= "number"
      or body.piece_index < 0
      or body.piece_index >= expected_piece_count
      or seen[body.piece_index]
      or type(body.transform) ~= "table"
      or type(body.transform.origin) ~= "table"
      or #body.transform.origin ~= 3
      or type(body.transform.quaternion) ~= "table"
      or #body.transform.quaternion ~= 4
    then
      return false
    end
    seen[body.piece_index] = true
    for _, value in ipairs(body.transform.origin) do
      if not valid_number(value, -1000, 1000) then
        return false
      end
    end
    for _, value in ipairs(body.transform.quaternion) do
      if not valid_number(value, -1.01, 1.01) then
        return false
      end
    end
  end
  return true
end

local function calculate_campaign_match_score(state)
  local placement_score = state.piece_index * 1000
  local height_score = state.campaign_progress.tower_height_cm * 10
  local elapsed_penalty = math.floor(state.elapsed_ms / 1000)
  return math.max(0, placement_score + height_score - elapsed_penalty)
end

local function record_campaign_result(state, player_user_id)
  if state.campaign_score_recorded or player_user_id == nil or player_user_id == "" then
    return
  end
  local player = state.players[player_user_id] or {}
  nk.leaderboard_record_write(
    CAMPAIGN_LEADERBOARD_ID,
    player_user_id,
    player.username or "",
    state.campaign_score,
    state.campaign_progress.tower_height_cm,
    {
      scoring_version = CAMPAIGN_SCORING_VERSION,
      level_id = state.room.level_id,
      placed_pieces = state.piece_index,
      max_height_cm = state.campaign_progress.tower_height_cm,
      elapsed_ms = state.elapsed_ms,
      source = "authoritative_match",
    }
  )
  state.campaign_score_recorded = true
end

local function finish_match(state, winner_user_id)
  state.phase = "finished"
  state.winner_user_id = winner_user_id or ""
  state.winner_team_id = 0
  if state.room.mode == "same_pieces_teams"
    and state.players[winner_user_id] ~= nil
  then
    state.winner_team_id = state.players[winner_user_id].team or 0
  end
  state.turn_user_id = ""
  state.current_team_id = 0
  state.turn_deadline_ms = 0
  state.snapshot_owner_user_id = ""
  state.settlement_deadline_ms = 0
  state.room.open = 0
end

local function evaluate_campaign_completion(state, payload, player_user_id)
  if state.room.mode ~= "campaign_turns" then
    return false
  end
  state.campaign_progress.tower_height_cm = math.max(
    state.campaign_progress.tower_height_cm,
    math.floor(payload.tower_height_cm)
  )
  state.elapsed_ms = math.max(0, current_time_ms() - state.started_at_ms)
  if state.campaign_progress.tower_height_cm >= state.room.target_height_cm then
    state.campaign_result = "completed"
    state.campaign_score = calculate_campaign_match_score(state)
    finish_match(state, player_user_id)
    record_campaign_result(state, player_user_id)
    return true
  end
  if state.piece_index >= state.room.max_pieces then
    state.campaign_result = "piece_budget_exhausted"
    state.campaign_score = 0
    finish_match(state, "")
    return true
  end
  return false
end

local function advance_turn(state)
  if state.piece_index >= state.room.max_pieces then
    if state.room.mode == "campaign_turns" then
      state.campaign_result = "piece_budget_exhausted"
      state.campaign_score = 0
      state.elapsed_ms = math.max(0, current_time_ms() - state.started_at_ms)
      finish_match(state, "")
    else
      finish_match(state, state.last_drop_user_id)
    end
    return
  end

  state.turn_index = (state.turn_index % #state.player_order) + 1
  state.phase = "playing"
  state.turn_user_id = state.player_order[state.turn_index]
  state.current_team_id = (state.players[state.turn_user_id] or {}).team or 0
  state.turn_deadline_ms = current_time_ms() + state.room.turn_time_sec * 1000
  state.snapshot_owner_user_id = ""
  state.settlement_deadline_ms = 0
end

local function start_playing(state)
  state.phase = "playing"
  state.room.open = 0
  state.turn_index = 1
  state.turn_user_id = state.player_order[1]
  state.current_team_id = (state.players[state.turn_user_id] or {}).team or 0
  state.turn_deadline_ms = current_time_ms() + state.room.turn_time_sec * 1000
  state.started_at_ms = current_time_ms()
  state.draft_turn_user_id = ""
end

local function start_live_race(state)
  state.phase = "playing"
  state.room.open = 0
  state.started_at_ms = current_time_ms()
  state.turn_user_id = ""
  state.turn_deadline_ms = 0
  state.live_progress = {}
  state.race_finished_at_ms = 0
  for _, user_id in ipairs(state.player_order) do
    state.live_progress[user_id] = {
      piece_index = 0,
      tower_height_cm = 0,
      settling = false,
      settlement_deadline_ms = 0,
      canonical_snapshot = {},
      finished = false,
      elapsed_ms = 0,
    }
  end
end

local function handle_live_drop(
  state,
  dispatcher,
  player_user_id,
  payload
)
  if state.phase ~= "playing"
    or (
      state.room.mode ~= "live_height"
      and state.room.mode ~= "live_all_pieces"
    )
  then
    return false
  end
  local progress = state.live_progress[player_user_id]
  if progress == nil
    or progress.finished
    or progress.settling
    or payload.piece_index ~= progress.piece_index
    or not valid_number(payload.asset_index, 0, state.room.asset_count - 1)
    or type(payload.transform) ~= "table"
  then
    return false
  end
  payload.user_id = player_user_id
  payload.sequence = state.sequence
  dispatcher.broadcast_message(
    OP_LIVE_DROP,
    nk.json_encode(payload),
    nil,
    nil,
    true
  )
  state.sequence = state.sequence + 1
  progress.piece_index = progress.piece_index + 1
  progress.settling = true
  progress.settlement_deadline_ms =
    current_time_ms() + SETTLEMENT_TIMEOUT_MS
  return true
end

local function handle_live_snapshot(state, player_user_id, payload)
  if state.phase ~= "playing" then
    return false
  end
  local progress = state.live_progress[player_user_id]
  if progress == nil
    or not progress.settling
    or payload.after_piece_index ~= progress.piece_index
    or not validate_snapshot(payload, progress.piece_index)
  then
    return false
  end
  progress.canonical_snapshot = payload
  progress.tower_height_cm = math.max(
    progress.tower_height_cm,
    math.floor(payload.tower_height_cm)
  )
  progress.settling = false
  progress.settlement_deadline_ms = 0
  progress.elapsed_ms = math.max(0, current_time_ms() - state.started_at_ms)
  local completed = (
    state.room.mode == "live_height"
      and progress.tower_height_cm >= state.room.target_height_cm
  ) or (
    state.room.mode == "live_all_pieces"
      and progress.piece_index >= state.room.max_pieces
  )
  if completed then
    progress.finished = true
    state.race_finished_at_ms = current_time_ms()
    finish_match(state, player_user_id)
  end
  return true
end

local function assign_balanced_team(state)
  local counts = {}
  for team_id = 1, state.room.team_count do
    counts[team_id] = 0
  end
  for _, player in pairs(state.players) do
    if player.team ~= nil and player.team > 0 then
      counts[player.team] = (counts[player.team] or 0) + 1
    end
  end
  local selected_team = 1
  for team_id = 2, state.room.team_count do
    if counts[team_id] < counts[selected_team] then
      selected_team = team_id
    end
  end
  return selected_team
end

local function build_team_turn_order(state)
  local members_by_team = {}
  local max_team_size = 0
  for team_id = 1, state.room.team_count do
    members_by_team[team_id] = {}
  end
  for _, user_id in ipairs(state.player_order) do
    local team_id = (state.players[user_id] or {}).team or 0
    if team_id > 0 then
      table.insert(members_by_team[team_id], user_id)
      max_team_size = math.max(max_team_size, #members_by_team[team_id])
    end
  end
  local team_turn_order = {}
  for member_index = 1, max_team_size do
    for team_id = 1, state.room.team_count do
      local user_id = members_by_team[team_id][member_index]
      if user_id ~= nil then
        table.insert(team_turn_order, user_id)
      end
    end
  end
  state.team_turn_order = team_turn_order
  if #team_turn_order > 0 then
    state.player_order = team_turn_order
  end
end

local function start_piece_bringer_loadout(state)
  state.phase = "loadout"
  state.room.open = 0
  state.room.max_pieces = math.min(
    state.room.max_pieces,
    state.room.asset_count * #state.player_order
  )
  state.player_loadouts = {}
  state.loadout_submitted = {}
  state.piece_queue = {}
  state.loadout_size = math.ceil(
    state.room.max_pieces / #state.player_order
  )
  state.turn_user_id = ""
  state.turn_deadline_ms = 0
end

local function build_interleaved_piece_queue(state)
  local piece_queue = {}
  for loadout_index = 1, state.loadout_size do
    for _, user_id in ipairs(state.player_order) do
      local loadout = state.player_loadouts[user_id] or {}
      local asset_index = loadout[loadout_index]
      if asset_index ~= nil and #piece_queue < state.room.max_pieces then
        table.insert(piece_queue, asset_index)
      end
    end
  end
  state.piece_queue = piece_queue
end

local function handle_loadout_submission(state, player_user_id, payload)
  if state.phase ~= "loadout"
    or state.loadout_submitted[player_user_id]
    or type(payload.assets) ~= "table"
    or #payload.assets ~= state.loadout_size
  then
    return false
  end
  local seen = {}
  local loadout = {}
  for _, asset_index in ipairs(payload.assets) do
    if not valid_number(asset_index, 0, state.room.asset_count - 1)
      or asset_index ~= math.floor(asset_index)
      or seen[asset_index]
    then
      return false
    end
    seen[asset_index] = true
    table.insert(loadout, asset_index)
  end
  state.player_loadouts[player_user_id] = loadout
  state.loadout_submitted[player_user_id] = true
  for _, user_id in ipairs(state.player_order) do
    if not state.loadout_submitted[user_id] then
      return true
    end
  end
  build_interleaved_piece_queue(state)
  start_playing(state)
  return true
end

local function start_choose_pieces_draft(state)
  state.phase = "drafting"
  state.room.open = 0
  state.draft_pool = {}
  state.piece_inventories = {}
  for _, user_id in ipairs(state.player_order) do
    state.piece_inventories[user_id] = {}
  end
  for draft_id = 1, state.room.max_pieces do
    table.insert(state.draft_pool, {
      draft_id = draft_id,
      asset_index = (draft_id - 1) % state.room.asset_count,
    })
  end
  state.draft_turn_index = 1
  state.draft_turn_user_id = state.player_order[1]
  state.turn_deadline_ms = current_time_ms() + state.room.turn_time_sec * 1000
end

local function handle_draft_choice(state, player_user_id, payload)
  if state.phase ~= "drafting"
    or state.draft_turn_user_id ~= player_user_id
    or type(payload.draft_id) ~= "number"
  then
    return false
  end
  local selected_index = nil
  for index, piece in ipairs(state.draft_pool) do
    if piece.draft_id == payload.draft_id then
      selected_index = index
      break
    end
  end
  if selected_index == nil then
    return false
  end
  local selected = table.remove(state.draft_pool, selected_index)
  table.insert(state.piece_inventories[player_user_id], selected.asset_index)
  if #state.draft_pool == 0 then
    start_playing(state)
  else
    state.draft_turn_index = (state.draft_turn_index % #state.player_order) + 1
    state.draft_turn_user_id = state.player_order[state.draft_turn_index]
    state.turn_deadline_ms = current_time_ms() + state.room.turn_time_sec * 1000
  end
  return true
end

local function consume_owned_asset(state, player_user_id, asset_index)
  if state.room.mode ~= "choose_pieces" then
    return true
  end
  local inventory = state.piece_inventories[player_user_id] or {}
  for index, owned_asset_index in ipairs(inventory) do
    if owned_asset_index == asset_index then
      table.remove(inventory, index)
      return true
    end
  end
  return false
end

local function try_start_match(state, dispatcher)
  if state.phase ~= "lobby" or #state.player_order < 2 then
    return
  end
  for _, user_id in ipairs(state.player_order) do
    local player = state.players[user_id]
    if player == nil or not player.ready then
      return
    end
  end

  if state.room.mode == "same_pieces_teams" then
    build_team_turn_order(state)
  end
  if state.room.mode == "live_height"
    or state.room.mode == "live_all_pieces"
  then
    start_live_race(state)
  elseif state.room.mode == "piece_bringer" then
    start_piece_bringer_loadout(state)
  elseif state.room.mode == "choose_pieces" then
    start_choose_pieces_draft(state)
  else
    start_playing(state)
  end
  dispatcher.match_label_update(nk.json_encode(state.room))
end

local function match_init(context, params)
  local resume_state = params.resume_state
  params.resume_state = nil
  local room = params
  room.open = 1
  room.asset_count = room.asset_count or 10
  local state
  if type(resume_state) == "table" then
    state = resume_state
    state.room = room
    state.empty_ticks = 0
    state.canonical_snapshot = state.canonical_snapshot or {}
    state.campaign_progress = state.campaign_progress or { tower_height_cm = 0 }
    state.campaign_result = state.campaign_result or ""
    state.campaign_score = state.campaign_score or 0
    state.campaign_score_recorded = state.campaign_score_recorded or false
    state.elapsed_ms = state.elapsed_ms or 0
    state.started_at_ms = state.started_at_ms or 0
    state.draft_pool = state.draft_pool or {}
    state.draft_turn_user_id = state.draft_turn_user_id or ""
    state.draft_turn_index = state.draft_turn_index or 0
    state.piece_inventories = state.piece_inventories or {}
    state.winner_team_id = state.winner_team_id or 0
    state.current_team_id = state.current_team_id or 0
    state.team_turn_order = state.team_turn_order or {}
    state.last_drop_user_id = state.last_drop_user_id or ""
    state.player_loadouts = state.player_loadouts or {}
    state.loadout_submitted = state.loadout_submitted or {}
    state.loadout_size = state.loadout_size or 0
    state.piece_queue = state.piece_queue or {}
    state.live_progress = state.live_progress or {}
    state.race_finished_at_ms = state.race_finished_at_ms or 0
    for _, player in pairs(state.players or {}) do
      player.online = false
      player.session_id = ""
    end
  else
    state = {
    room = room,
    players = {},
    phase = "lobby",
    turn_user_id = "",
    turn_deadline_ms = 0,
    sequence = 0,
    piece_index = 0,
    player_order = {},
    turn_index = 0,
    winner_user_id = "",
    winner_team_id = 0,
    current_team_id = 0,
    team_turn_order = {},
    last_drop_user_id = "",
    snapshot_owner_user_id = "",
    settlement_deadline_ms = 0,
    canonical_snapshot = {},
    campaign_progress = { tower_height_cm = 0 },
    campaign_result = "",
    campaign_score = 0,
    campaign_score_recorded = false,
    elapsed_ms = 0,
    started_at_ms = 0,
    draft_pool = {},
    draft_turn_user_id = "",
    draft_turn_index = 0,
    piece_inventories = {},
    player_loadouts = {},
    loadout_submitted = {},
    loadout_size = 0,
    piece_queue = {},
    live_progress = {},
    race_finished_at_ms = 0,
    empty_ticks = 0,
    }
  end
  state.storage_id = state.storage_id or room.storage_id
  if room.asynchronous and (state.storage_id == nil or state.storage_id == "") then
    state.storage_id = nk.uuid_v4()
    room.storage_id = state.storage_id
  end
  state.active_match_id = context.match_id or ""
  persist_async_state(state)
  return state, room.tick_rate, nk.json_encode(room)
end

local function match_join_attempt(_context, _dispatcher, _tick, state, presence, _metadata)
  local count = 0
  for _ in pairs(state.players) do
    count = count + 1
  end
  if state.players[presence.user_id] ~= nil then
    return state, true
  end
  if count >= state.room.max_players then
    return state, false, "Room is full."
  end
  if state.phase ~= "lobby" and not state.room.asynchronous then
    return state, false, "Live match is already running."
  end
  return state, true
end

local function match_join(_context, dispatcher, _tick, state, presences)
  for _, presence in ipairs(presences) do
    local player = state.players[presence.user_id]
    if player == nil then
      table.insert(state.player_order, presence.user_id)
      player = {
        username = presence.username,
        ready = false,
        team = tonumber(
          (state.room.team_assignments or {})[presence.user_id] or 0
        ),
      }
      if state.room.mode == "same_pieces_teams" and player.team <= 0 then
        player.team = assign_balanced_team(state)
      end
    end
    player.username = presence.username
    player.session_id = presence.session_id
    player.online = true
    state.players[presence.user_id] = player
  end
  state.empty_ticks = 0
  persist_async_state(state)
  broadcast_state(dispatcher, state)
  return state
end

local function match_leave(_context, dispatcher, _tick, state, presences)
  for _, presence in ipairs(presences) do
    if state.room.asynchronous then
      local player = state.players[presence.user_id]
      if player ~= nil then
        player.online = false
        player.session_id = ""
      end
    else
      state.players[presence.user_id] = nil
      for index, user_id in ipairs(state.player_order) do
        if user_id == presence.user_id then
          table.remove(state.player_order, index)
          break
        end
      end
      if state.turn_user_id == presence.user_id and state.phase == "playing" then
        if #state.player_order < 2 then
          state.phase = "finished"
          state.winner_user_id = state.player_order[1] or ""
          state.turn_user_id = ""
        else
          state.turn_index = math.max(0, state.turn_index - 1)
          advance_turn(state)
        end
      end
    end
  end
  persist_async_state(state)
  broadcast_state(dispatcher, state)
  return state
end

local function match_loop(_context, dispatcher, _tick, state, messages)
  local online_player_count = 0
  for _, player in pairs(state.players) do
    if player.online then
      online_player_count = online_player_count + 1
    end
  end
  if online_player_count == 0 then
    state.empty_ticks = state.empty_ticks + 1
    if state.empty_ticks > state.room.tick_rate * 60 then
      state.active_match_id = ""
      persist_async_state(state)
      return nil
    end
  else
    state.empty_ticks = 0
  end

  for _, message in ipairs(messages) do
    local sender = state.players[message.sender.user_id]
    if sender ~= nil and sender.online then
      if message.op_code == OP_READY then
        state.players[message.sender.user_id].ready = message.data == "true"
        try_start_match(state, dispatcher)
        persist_async_state(state)
        broadcast_state(dispatcher, state)
      elseif message.op_code == OP_DRAFT then
        local ok, payload = pcall(nk.json_decode, message.data or "")
        if ok
          and type(payload) == "table"
          and handle_draft_choice(state, message.sender.user_id, payload)
        then
          persist_async_state(state)
          broadcast_state(dispatcher, state)
        end
      elseif message.op_code == OP_LOADOUT then
        local ok, payload = pcall(nk.json_decode, message.data or "")
        if ok
          and type(payload) == "table"
          and handle_loadout_submission(state, message.sender.user_id, payload)
        then
          persist_async_state(state)
          broadcast_state(dispatcher, state)
        end
      elseif message.op_code == OP_LIVE_DROP then
        local ok, payload = pcall(nk.json_decode, message.data or "")
        if ok
          and type(payload) == "table"
          and handle_live_drop(
            state,
            dispatcher,
            message.sender.user_id,
            payload
          )
        then
          broadcast_state(dispatcher, state)
        end
      elseif message.op_code == OP_LIVE_SNAPSHOT then
        local ok, payload = pcall(nk.json_decode, message.data or "")
        if ok
          and type(payload) == "table"
          and handle_live_snapshot(state, message.sender.user_id, payload)
        then
          if state.phase == "finished" then
            dispatcher.match_label_update(nk.json_encode(state.room))
          end
          broadcast_state(dispatcher, state)
        end
      elseif message.op_code == OP_DROP then
        local ok, payload = pcall(nk.json_decode, message.data or "")
        local expected_asset_index =
          state.piece_queue[state.piece_index + 1]
            or (state.piece_index % state.room.asset_count)
        if ok
          and type(payload) == "table"
          and state.phase == "playing"
          and message.sender.user_id == state.turn_user_id
          and payload.piece_index == state.piece_index
          and (
            state.room.mode ~= "choose_pieces"
            or valid_number(payload.asset_index, 0, state.room.asset_count - 1)
          )
          and (
            state.room.mode ~= "piece_bringer"
            or payload.asset_index == expected_asset_index
          )
          and type(payload.transform) == "table"
          and consume_owned_asset(
            state,
            message.sender.user_id,
            payload.asset_index or (payload.piece_index % state.room.asset_count)
          )
        then
          payload.asset_index = payload.asset_index or expected_asset_index
          payload.user_id = message.sender.user_id
          payload.sequence = state.sequence
          dispatcher.broadcast_message(
            OP_DROP,
            nk.json_encode(payload),
            nil,
            nil,
            true
          )
          state.sequence = state.sequence + 1
          state.piece_index = state.piece_index + 1
          state.last_drop_user_id = message.sender.user_id
          state.phase = "settling"
          state.snapshot_owner_user_id = message.sender.user_id
          state.settlement_deadline_ms = current_time_ms() + SETTLEMENT_TIMEOUT_MS
          state.turn_user_id = ""
          state.turn_deadline_ms = 0
          persist_async_state(state)
          broadcast_state(dispatcher, state)
        end
      elseif message.op_code == OP_TOWER_SNAPSHOT then
        local ok, payload = pcall(nk.json_decode, message.data or "")
        if ok
          and type(payload) == "table"
          and state.phase == "settling"
          and message.sender.user_id == state.snapshot_owner_user_id
          and payload.after_piece_index == state.piece_index
          and validate_snapshot(payload, state.piece_index)
        then
          payload.sequence = state.sequence
          payload.canonical = true
          state.canonical_snapshot = payload
          dispatcher.broadcast_message(
            OP_TOWER_SNAPSHOT,
            nk.json_encode(payload),
            nil,
            nil,
            true
          )
          state.sequence = state.sequence + 1
          local campaign_finished = evaluate_campaign_completion(
            state,
            payload,
            message.sender.user_id
          )
          if not campaign_finished then
            advance_turn(state)
          end
          if state.phase == "finished" then
            dispatcher.match_label_update(nk.json_encode(state.room))
          end
          persist_async_state(state)
          broadcast_state(dispatcher, state)
        end
      elseif message.op_code == OP_CHAT then
        state.sequence = state.sequence + 1
        dispatcher.broadcast_message(
          message.op_code,
          message.data,
          nil,
          message.sender,
          true
        )
      end
    end
  end

  if state.phase == "settling" and current_time_ms() >= state.settlement_deadline_ms then
    dispatcher.broadcast_message(
      OP_TOWER_SNAPSHOT,
      nk.json_encode({
        snapshot_timeout = true,
        after_piece_index = state.piece_index,
        sequence = state.sequence,
      }),
      nil,
      nil,
      true
    )
    state.sequence = state.sequence + 1
    advance_turn(state)
    persist_async_state(state)
    broadcast_state(dispatcher, state)
  end

  if state.phase == "playing"
    and state.room.mode ~= "live_height"
    and state.room.mode ~= "live_all_pieces"
    and current_time_ms() >= state.turn_deadline_ms
  then
    local timed_out_asset_index =
      state.piece_index % state.room.asset_count
    if state.room.mode == "piece_bringer" then
      timed_out_asset_index =
        state.piece_queue[state.piece_index + 1] or timed_out_asset_index
    end
    if state.room.mode == "choose_pieces" then
      local inventory = state.piece_inventories[state.turn_user_id] or {}
      timed_out_asset_index = inventory[1] or timed_out_asset_index
      consume_owned_asset(state, state.turn_user_id, timed_out_asset_index)
    end
    dispatcher.broadcast_message(
      OP_DROP,
      nk.json_encode({
        timed_out = true,
        user_id = state.turn_user_id,
        piece_index = state.piece_index,
        asset_index = timed_out_asset_index,
        sequence = state.sequence,
      }),
      nil,
      nil,
      true
    )
    state.sequence = state.sequence + 1
    state.piece_index = state.piece_index + 1
    advance_turn(state)
    persist_async_state(state)
    broadcast_state(dispatcher, state)
  end
  if state.phase == "drafting" and current_time_ms() >= state.turn_deadline_ms then
    local first_piece = state.draft_pool[1]
    if first_piece ~= nil then
      handle_draft_choice(
        state,
        state.draft_turn_user_id,
        { draft_id = first_piece.draft_id }
      )
      persist_async_state(state)
      broadcast_state(dispatcher, state)
    end
  end
  if state.phase == "playing"
    and (
      state.room.mode == "live_height"
      or state.room.mode == "live_all_pieces"
    )
  then
    local changed = false
    for _, progress in pairs(state.live_progress) do
      if progress.settling
        and current_time_ms() >= progress.settlement_deadline_ms
      then
        progress.settling = false
        progress.settlement_deadline_ms = 0
        changed = true
      end
    end
    if changed then
      broadcast_state(dispatcher, state)
    end
  end
  return state
end

local function match_terminate(_context, dispatcher, _tick, state, _grace_seconds)
  state.active_match_id = ""
  persist_async_state(state)
  dispatcher.broadcast_message(
    OP_STATE,
    nk.json_encode({ phase = "terminated" }),
    nil,
    nil,
    true
  )
  return state
end

local function match_signal(_context, dispatcher, _tick, state, data)
  if data == "close" then
    state.room.open = 0
    dispatcher.match_label_update(nk.json_encode(state.room))
  end
  return state, nk.json_encode(public_state(state))
end

nk.register_rpc(create_room, "create_room")
nk.register_rpc(list_rooms, "list_rooms")
nk.register_rpc(list_async_games, "list_async_games")
nk.register_rpc(resume_async_game, "resume_async_game")
nk.register_matchmaker_matched(matchmaker_matched)

return {
  match_init = match_init,
  match_join_attempt = match_join_attempt,
  match_join = match_join,
  match_leave = match_leave,
  match_loop = match_loop,
  match_terminate = match_terminate,
  match_signal = match_signal,
}
