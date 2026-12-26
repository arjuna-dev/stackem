local nk = require("nakama")
local M = {}

local collection = "stackem_cosmetics"
local catalogue = {
  avatar = {orange=true, blue=true, green=true, purple=true, gold=true,
    crimson_dodecahedron=true, cyber_black_icosahedron=true},
  theme = {default=true, cosmic_obsidian=true},
  blocks = {default=true, obsidian_spectrum=true},
}
local defaults = {avatar="orange", theme="default", blocks="default"}
local starter_ids = {"orange", "blue", "green", "purple", "gold", "default"}
local restricted_ids = {
  "cosmic_obsidian", "crimson_dodecahedron", "cyber_black_icosahedron", "obsidian_spectrum",
}
local rate_limit = 8
local rate_window_ms = 60000

local function contains(list, value)
  for _, member in ipairs(list) do
    if member == value then return true end
  end
  return false
end

local function read(uid)
  local record = nk.storage_read({{collection=collection, key="inventory", user_id=uid}})[1]
  if record then return record.value, record.version end

  local old = nk.storage_read({{collection="stackem_profiles", key="avatar", user_id=uid}})[1]
  local avatar = old and old.value.avatar
  if avatar == "mint" then avatar = "green" end
  if avatar == "pink" then avatar = "purple" end
  if not contains(starter_ids, avatar) or avatar == "default" then avatar = defaults.avatar end
  return {grants={}, equipped={avatar=avatar, theme=defaults.theme, blocks=defaults.blocks}}, "*"
end

local function snapshot(uid, inventory)
  local owned = {}
  for _, id in ipairs(starter_ids) do owned[#owned+1] = id end
  for _, id in ipairs(restricted_ids) do
    if inventory.grants[id] then owned[#owned+1] = id end
  end
  return {ok=true, user_id=uid, owned=owned, equipped=inventory.equipped}
end

-- A compare-and-swap serializes equip, grants and redemption rate limits even
-- when requests reach different Nakama workers. Re-read on a version conflict.
local function update(uid, mutate)
  for _=1,8 do
    local inventory, version = read(uid)
    local write, message, audit = mutate(inventory)
    if not write then return nil, message end
    local ok, err = pcall(nk.storage_write, {{
      collection=collection, key="inventory", user_id=uid, value=inventory,
      version=version, permission_read=0, permission_write=0,
    }})
    if ok then
      if audit == "granted" then
        nk.logger_info("Cosmetic entitlement granted to account " .. uid)
      elseif audit == "rate" then
        nk.logger_warn("Cosmetics redemption attempt limit reached for account " .. uid)
      end
      if message then return nil, message end
      return snapshot(uid, inventory)
    end
    if not tostring(err):find("version", 1, true) then break end
  end
  nk.logger_warn("Cosmetics inventory write failed for account " .. uid)
  return nil, "Inventory unavailable. Try again."
end

function M.avatar(uid)
  local inventory = read(uid)
  return inventory.equipped.avatar
end

function M.equip(uid, category, id)
  local items = catalogue[category]
  if not items or not items[id] then return nil, "Invalid cosmetic selection." end
  return update(uid, function(inventory)
    if not contains(starter_ids, id) and not inventory.grants[id] then
      return false, "Cosmetic is not owned."
    end
    inventory.equipped[category] = id
    return true
  end)
end

-- Production configuration is private. Explicitly allowlisted account UUIDs
-- must match the authenticated session even when someone else knows the code.
local function redemption_config(ctx)
  local raw = ctx.env and ctx.env.STACKEM_COSMETICS_REDEMPTIONS
  if not raw or raw == "" then return nil end
  local ok, config = pcall(nk.json_decode, raw)
  if not ok or type(config) ~= "table" or next(config) == nil then return nil end
  return config
end

local function redemption_items(rule, uid)
  if type(rule) ~= "table" or type(rule.accounts) ~= "table" or
    type(rule.items) ~= "table" or #rule.items == 0 or not contains(rule.accounts, uid) then
    return nil
  end
  for _, id in pairs(rule.items) do
    if not contains(restricted_ids, id) then return nil end
  end
  return rule.items
end

local function redeem(ctx, code)
  local config = redemption_config(ctx)
  if not config then return nil, "Redemption unavailable." end
  local uid = ctx.user_id
  local valid_code = type(code) == "string" and #code >= 1 and #code <= 128 and not code:match("%c")
  local items = valid_code and redemption_items(config[nk.sha256_hash(code)], uid)
  local now = nk.time()
  return update(uid, function(inventory)
    local rate = inventory.redemption_rate
    if not rate or now >= rate.ends then
      rate = {ends=now+rate_window_ms, attempts=0}
      inventory.redemption_rate = rate
    end
    if rate.attempts >= rate_limit then
      return false, "Too many attempts. Try again later."
    end
    rate.attempts = rate.attempts + 1
    local audit = rate.attempts == rate_limit and "rate" or nil
    if not items then return true, "Invalid redemption code.", audit end
    local granted = false
    for _, id in ipairs(items) do
      if not inventory.grants[id] then
        inventory.grants[id] = true
        granted = true
      end
    end
    if not granted then return true, "Code already redeemed.", audit end
    return true, nil, "granted"
  end)
end

local function encode(value, message)
  return nk.json_encode(value or {ok=false, error=message})
end

local function request(action)
  return function(ctx, payload)
    local uid = ctx.user_id
    if not uid or uid == "" then return encode(nil, "Sign in first.") end
    if type(payload) ~= "string" or #payload > 2048 then return encode(nil, "Invalid request.") end
    local ok, data = pcall(nk.json_decode, payload)
    if not ok or type(data) ~= "table" then return encode(nil, "Invalid request.") end
    return encode(action(ctx, data))
  end
end

nk.register_rpc(request(function(ctx) return snapshot(ctx.user_id, read(ctx.user_id)) end), "cosmetics_get")
nk.register_rpc(request(function(ctx, data) return M.equip(ctx.user_id, data.category, data.id) end), "cosmetics_equip")
nk.register_rpc(request(function(ctx, data) return redeem(ctx, data.code) end), "cosmetics_redeem")

-- Deny client writes even before the first authoritative record is created.
-- Nakama storage permissions then also protect existing records and reads.
nk.register_req_before(function(_, payload)
  for _, object in ipairs(payload.objects or {}) do
    if object.collection == collection then return nil end
  end
  return payload
end, "WriteStorageObjects")

return M
