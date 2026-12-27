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
local item_limits = {
  cosmic_obsidian = 2,
  crimson_dodecahedron = 1,
  cyber_black_icosahedron = 1,
  obsidian_spectrum = 2,
}
local rate_limit = 8
local rate_window_ms = 60000
local invalid_code = "Invalid redemption code."
local already_redeemed = "Code already redeemed."

local function contains(list, value)
  for _, member in ipairs(list) do
    if member == value then return true end
  end
  return false
end

-- These objects belong to the server. A player-owned object created before
-- this module was installed can never be mistaken for an authoritative grant.
local function object(key)
  return nk.storage_read({{collection=collection, key=key}})[1]
end

local function write_object(key, value, version)
  return {collection=collection, key=key, value=value, version=version,
    permission_read=0, permission_write=0}
end

local function read(uid)
  local record = object("inventory:" .. uid)
  if record then return record.value, record.version, false end
  -- Read the old profile lazily. Only starter selections are transferable.
  local old = nk.storage_read({{collection="stackem_profiles", key="avatar", user_id=uid}})[1]
  local avatar = old and old.value.avatar
  if avatar == "mint" then avatar = "green" end
  if avatar == "pink" then avatar = "purple" end
  if not contains(starter_ids, avatar) or avatar == "default" then avatar = defaults.avatar end
  return {grants={}, equipped={avatar=avatar, theme=defaults.theme, blocks=defaults.blocks}}, "*", old ~= nil
end

local function snapshot(uid, inventory)
  local owned = {}
  for _, id in ipairs(starter_ids) do owned[#owned+1] = id end
  for id in pairs(item_limits) do
    if inventory.grants[id] then owned[#owned+1] = id end
  end
  return {ok=true, user_id=uid, owned=owned, equipped=inventory.equipped}
end

local function account_tag(uid)
  return nk.sha256_hash(uid):sub(1, 16)
end

-- Nakama writes all objects in one transaction. A conflict on either the
-- inventory or the shared limits retries the entire decision against fresh data.
local function update(uid, mutate)
  for _=1,8 do
    local inventory, version = read(uid)
    local write, message, ledger = mutate(inventory)
    if not write then return nil, message end
    local rows = {write_object("inventory:" .. uid, inventory, version)}
    if ledger then rows[2] = ledger end
    local ok, err = pcall(nk.storage_write, rows)
    if ok then
      if ledger then nk.logger_info("Cosmetic entitlement granted to account " .. account_tag(uid)) end
      if (message or ledger) and inventory.redemption_rate.attempts == rate_limit then
        nk.logger_warn("Cosmetics redemption attempt limit reached for account " .. account_tag(uid))
      end
      if message then return nil, message end
      return snapshot(uid, inventory)
    end
    if not tostring(err):find("version", 1, true) then break end
  end
  nk.logger_warn("Cosmetics inventory write failed for account " .. account_tag(uid))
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

-- Only operators can mount the read-only configuration. Its absence closes
-- redemption without affecting permanent grants or the other account RPCs.
local function load_config()
  local ok, raw = pcall(nk.file_read, "cosmetics.private.json")
  if not ok then return nil end
  local decoded, config = pcall(nk.json_decode, raw)
  if not decoded or type(config) ~= "table" or type(config.rules) ~= "table" then return nil end
  return config
end
local config = load_config()

local function positive_integer(n)
  return type(n) == "number" and n >= 1 and n == math.floor(n)
end

-- Check the persisted identity on every claim, including restored device
-- sessions. Linking a provider keeps the original inventory and claim key.
local function permanent_account(uid)
  local account = nk.account_get_id(uid)
  local user = account and account.user
  if not user then return false end
  if type(account.email) == "string" and account.email ~= "" then return true end
  for _, field in ipairs({"google_id", "steam_id", "apple_id", "gamecenter_id",
      "facebook_id", "facebook_instant_game_id"}) do
    if type(user[field]) == "string" and user[field] ~= "" then return true end
  end
  return false
end

local function rule_for(code)
  if type(code) ~= "string" or #code < 1 or #code > 128 or code:find("[^ -~]") then return nil end
  local rule = config.rules[nk.sha256_hash(code:upper())]
  if type(rule) ~= "table" or rule.enabled ~= true or type(rule.id) ~= "string"
    or not rule.id:match("^[%w_-]+$") or type(rule.items) ~= "table" or #rule.items == 0
    or rule.account_limit ~= 1 or not positive_integer(rule.global_limit)
    or (rule.expires_at ~= nil and not positive_integer(rule.expires_at)) then return nil end
  local seen = {}
  for _, id in ipairs(rule.items) do
    if not item_limits[id] or rule.global_limit > item_limits[id] or seen[id] then return nil end
    seen[id] = true
  end
  return rule
end

local function grant(uid, inventory, rule)
  local record = object("redemptions")
  local ledger = record and record.value or {campaigns={}, owners={}}
  local counts = ledger.campaigns[rule.id] or {total=0, accounts={}}
  local used = counts.accounts[uid] or 0
  if used >= rule.account_limit then return true, already_redeemed end
  if counts.total >= rule.global_limit then return true, invalid_code end
  -- Caps also apply across bundles, replacement codes and operator edits.
  -- Validate the entire bundle before mutating the account.
  local added = {}
  for _, id in ipairs(rule.items) do
    if not inventory.grants[id] then
      local owners = ledger.owners[id] or {}
      if contains(owners, uid) or #owners >= item_limits[id] then return true, invalid_code end
      added[#added+1] = id
    end
  end
  if #added == 0 then return true, already_redeemed end
  for _, id in ipairs(added) do
    inventory.grants[id] = true
    local owners = ledger.owners[id] or {}
    owners[#owners+1] = uid
    ledger.owners[id] = owners
  end
  counts.total, counts.accounts[uid] = counts.total + 1, used + 1
  ledger.campaigns[rule.id] = counts
  return true, nil, write_object("redemptions", ledger, record and record.version or "*")
end

local function redeem(ctx, code)
  if not config then return nil, "Redemption unavailable." end
  local uid = ctx.user_id
  local rule = rule_for(code)
  return update(uid, function(inventory)
    local now = nk.time()
    local rate = inventory.redemption_rate
    if not rate or now >= rate.ends then
      rate = {ends=now+rate_window_ms, attempts=0}
      inventory.redemption_rate = rate
    end
    if rate.attempts >= rate_limit then return false, "Too many attempts. Try again later." end
    rate.attempts = rate.attempts + 1
    if not rule or not permanent_account(uid) or (rule.expires_at and now >= rule.expires_at * 1000) then return true, invalid_code end
    return grant(uid, inventory, rule)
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

-- A device guest carries its last locally equipped starter into its first
-- inventory request. Adopt it only while the account has no stored
-- inventory, so returning players and other accounts keep their selection.
local function get_inventory(ctx, data)
  local uid = ctx.user_id
  local inventory, version, legacy = read(uid)
  local initial = data.initial_avatar
  if version ~= "*" or legacy or type(initial) ~= "string"
    or not contains(starter_ids, initial) or initial == "default"
    or initial == inventory.equipped.avatar then
    return snapshot(uid, inventory)
  end
  inventory.equipped.avatar = initial
  for _=1,8 do
    local ok, err = pcall(nk.storage_write, {write_object("inventory:" .. uid, inventory, version)})
    if ok then break end
    if not tostring(err):find("version", 1, true) then break end
    inventory, version = read(uid)
    if version ~= "*" then break end
  end
  return snapshot(uid, inventory)
end

nk.register_rpc(request(get_inventory), "cosmetics_get")
nk.register_rpc(request(function(ctx, data) return M.equip(ctx.user_id, data.category, data.id) end), "cosmetics_equip")
nk.register_rpc(request(function(ctx, data) return redeem(ctx, data.code) end), "cosmetics_redeem")

nk.register_req_before(function(_, payload)
  for _, obj in ipairs(payload.objects or {}) do
    if obj.collection == collection then return nil end
  end
  return payload
end, "WriteStorageObjects")

return M
