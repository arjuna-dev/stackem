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

nk.run_once(function()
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
