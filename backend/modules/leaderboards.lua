local nk = require("nakama")

local LEADERBOARD_ID = "campaign_global_v1"
local SCORING_VERSION = 1

local function fail(message)
  return nk.json_encode({ ok = false, error = message })
end

local function list_campaign_leaderboard(context, payload)
  local options = {}
  if payload ~= nil and payload ~= "" then
    local ok, decoded = pcall(nk.json_decode, payload)
    if not ok then
      return fail("Leaderboard payload must be valid JSON.")
    end
    options = decoded
  end

  local limit = tonumber(options.limit) or 25
  limit = math.max(1, math.min(100, math.floor(limit)))
  local owners = nil
  if context.user_id ~= nil and context.user_id ~= "" then
    owners = { context.user_id }
  end

  local records, owner_records, next_cursor, prev_cursor =
    nk.leaderboard_records_list(
      LEADERBOARD_ID,
      owners,
      limit,
      options.cursor or ""
    )

  return nk.json_encode({
    ok = true,
    leaderboard_id = LEADERBOARD_ID,
    records = records,
    owner_records = owner_records,
    next_cursor = next_cursor,
    prev_cursor = prev_cursor,
  })
end

local infinite_boards = {infinite_rules2_v1=true, infinite_rules2_v2=true, infinite_rules2_v1_auto=true, infinite_rules2_v2_auto=true}
local boards = { infinite_rules2_v1=true, infinite_rules2_v2=true, infinite_rules2_v1_auto=true, infinite_rules2_v2_auto=true, campaign_global_v1 = true, arena_coop = true, arena_survival = true, arena_pieces = true, arena_height = true }

local contract = nk.json_decode(nk.file_read("mode_rules.json"))
local current = {}
for id in pairs(infinite_boards) do current[id] = true end
for id,mode in pairs(contract.modes) do
  local scope = id.."_rules"..contract.rules_version
  if mode.online then
    current[scope] = true
  elseif id == "stack_forge" or id == "high_rise" then
    current[scope],current[scope.."_auto"] = true,true
    infinite_boards[scope],infinite_boards[scope.."_auto"] = true,true
  end
end
for scope in pairs(current) do
  boards[scope] = true
  pcall(nk.leaderboard_create,scope,true,"desc","best",nil,{},true)
end

local function list_scores(context, payload)
  if not context.user_id or context.user_id == "" then return fail("Sign in first.") end
  local ok, req = pcall(nk.json_decode, payload)
  if not ok or type(req) ~= "table" or not boards[req.scope] then return fail("Invalid leaderboard.") end
  local owners = nil
  if req.view == "friends" then
    owners = {context.user_id}
    for _, id in ipairs(require("social").ids(context.user_id)) do table.insert(owners,id) end
  end
  local records, owner_records = nk.leaderboard_records_list(req.scope, owners, 100, "")
  if owners then
    records = owner_records or {}
    table.sort(records, function(a,b) return tonumber(a.score) > tonumber(b.score) end)
  end
  return nk.json_encode({ok=true, records=records})
end

local function write_score(context, payload)
  if not context.user_id or context.user_id == "" then return fail("Sign in first.") end
  local ok, req = pcall(nk.json_decode, payload)
  if not ok or type(req) ~= "table" or not infinite_boards[req.scope] or
      type(req.score) ~= "number" or req.score < 0 or req.score > 999900 or
      req.score ~= math.floor(req.score) then return fail("Invalid score.") end
  local _, existing = nk.leaderboard_records_list(req.scope,{context.user_id},1,"")
  if existing and existing[1] and tonumber(existing[1].score) >= req.score then
    return nk.json_encode({ok=true})
  end
  local function number(v, max)
    return type(v)=="number" and math.max(0,math.min(max,math.floor(v))) or 0
  end
  local p = type(req.powers)=="table" and req.powers or {}
  local code = type(req.code)=="string" and #req.code <= 1000000 and req.code:match("^STACKEM1:[%w%+/%=]+$") and req.code or ""
  local metadata = {pieces=number(req.pieces,1000000),elapsed_ms=number(req.elapsed_ms,1e12),
    powers={swap=number(p.swap,3),undo=number(p.undo,3),lock=number(p.lock,1),glue=number(p.glue,1)},
    played_at=nk.time(),challenge=code ~= ""}
  local user = nk.users_get_id({context.user_id})[1]
  local name = user and user.display_name and user.display_name ~= "" and user.display_name or context.username
  nk.leaderboard_record_write(req.scope,context.user_id,name,req.score,0,metadata)
  if code ~= "" then
    nk.storage_write({{collection="stackem_runs",key=req.scope,user_id=context.user_id,
      value={code=code,score=req.score},permission_read=0,permission_write=0}})
  end
  return nk.json_encode({ok=true})
end

nk.register_rpc(list_scores, "list_scores")
nk.register_rpc(write_score, "write_score")

nk.run_once(function()
  for _, id in ipairs({"infinite_v1", "infinite_v2", "infinite_global_v1", "arena_coop", "arena_survival", "arena_pieces", "arena_height"}) do
    nk.leaderboard_create(id, true, "desc", "best", nil, {}, true)
  end
  nk.leaderboard_create(
    LEADERBOARD_ID,
    true,
    "desc",
    "best",
    nil,
    {
      display_name = "Global Campaign",
      scoring_version = SCORING_VERSION,
    },
    true -- enable_ranks
  )
end)

nk.register_rpc(list_campaign_leaderboard, "list_campaign_leaderboard")
