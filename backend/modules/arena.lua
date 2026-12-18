local nk = require("nakama")
local tiers = nk.json_decode(nk.file_read("infinite_pieces.json"))
local catalog = {}
for name in nk.file_read("catalog.txt"):gmatch('"name":%s*"([^"]+)"') do
  table.insert(catalog, name)
end
assert(#catalog > 0)

local board = "infinite_global_v1"
nk.run_once(function()
  nk.leaderboard_create(board, true, "desc", "best", nil, {}, true)
end)

local function nickname(name)
  if type(name) ~= "string" then return "Player" end
  local clean = name:gsub("[^%w _]", ""):sub(1,18):match("^%s*(.-)%s*$")
  return clean ~= "" and clean or "Player"
end

local function integer(value, maximum)
  return type(value) == "number" and value >= 0 and value <= maximum and value == math.floor(value)
end

local function error_event(message)
  return nk.json_encode({event="error", message=message})
end

local modes = {coop=true, survival=true, pieces=true, height=true}
local function arena_rpc(ctx, payload)
  if not ctx.user_id or ctx.user_id == "" then return error_event("Sign in first.") end
  local req = nk.json_decode(payload)
  if req.action == "scores" then
    local records = nk.leaderboard_records_list(board, nil, 10, "")
    return nk.json_encode({event="scores", records=records})
  elseif req.action == "score" and integer(req.height,5999400) and req.height > 0 then
    nk.leaderboard_record_write(board, ctx.user_id, nickname(req.name), req.height, 0, {})
    return nk.json_encode({event="saved",height=req.height})
  elseif req.action == "create" and modes[req.mode] then
    local code = nk.uuid_v4():sub(1,8):upper()
    local id = nk.match_create("arena", {mode=req.mode,code=code,host=ctx.user_id})
    nk.storage_write({{collection="arena_codes",key=code,value={id=id},version="*",permission_read=0,permission_write=0}})
    return nk.json_encode({event="room",match_id=id})
  elseif req.action == "join" and type(req.code) == "string" then
    local code = req.code:upper()
    if #code == 8 and code:match("^%x+$") then
      local matches = nk.storage_read({{collection="arena_codes",key=code}})
      if #matches > 0 then
        return nk.json_encode({event="room",match_id=matches[1].value.id})
      end
    end
    return error_event("Room not found or full.")
  end
  return error_event("Invalid request.")
end
nk.register_rpc(arena_rpc, "stackem_arena")

local function vector(values, length)
  if type(values) ~= "table" or #values ~= length then return false end
  for i=1,length do
    if type(values[i]) ~= "number" or math.abs(values[i]) >= 10000 then return false end
  end
  return true
end

local limits = {mass=1e7, bounce=1, friction=1, linear=10, angular=10}
local function pose(p)
  if type(p) ~= "table" or not vector(p.origin,3) or not vector(p.quaternion,4) then return end
  local norm = 0
  for i=1,4 do norm = norm + p.quaternion[i]^2 end
  if math.abs(norm-1) >= 0.01 then return end
  local result = {origin=p.origin, quaternion=p.quaternion}
  if p.physics ~= nil then
    local settings = p.physics
    if type(settings) ~= "table" or type(settings.rough) ~= "boolean" then return end
    result.physics = {rough=settings.rough}
    for k,limit in pairs(limits) do
      local value = settings[k]
      if type(value) ~= "number" or value < 0 or value > limit then return end
      result.physics[k] = value
    end
    if settings.mass == 0 then return end
  end
  return result
end

local function next_piece(s, support)
  local pool = catalog
  if s.mode == "coop" then
    pool = {}
    for _,tier in ipairs(tiers) do
      if s.best >= tier.height_cm and support >= tier.support then
        for _,name in ipairs(tier.pieces) do table.insert(pool,name) end
      end
    end
    for i=#s.tower,math.max(1,#s.tower-2),-1 do
      if #pool <= 2 then break end
      for j,name in ipairs(pool) do
        if s.tower[i].piece == "native:" .. name then table.remove(pool,j) break end
      end
    end
  end
  s.order = {"native:" .. pool[math.random(#pool)]}
end

local function send(d, msg, target)
  d.broadcast_message(1,nk.json_encode(msg),target)
end

local function update(s,d,extra)
  local msg = extra or {}
  msg.event, msg.players, msg.phase = "state", s.players, s.phase
  msg.turn, msg.seconds, msg.revision = s.turn, s.seconds, s.revision
  msg.best, msg.result = s.best, s.result
  msg.settled_count, msg.origin_y, msg.elite_at = s.count, s.origin, s.elite
  send(d,msg)
end

local function alive(s)
  local players = {}
  for _,p in ipairs(s.players) do
    if p.lives > 0 then table.insert(players,p) end
  end
  return players
end

local function finish(s,d,result)
  s.phase, s.result = "finished", result
  update(s,d)
end

local function rank(s,d)
  local players = alive(s)
  if #players == 0 then players = s.players end
  local top, winners = -1, {}
  for _,p in ipairs(players) do
    local score = p.height
    if s.mode == "pieces" then score = p.count * 12001 + score end
    if score > top then top, winners = score, {} end
    if score == top then table.insert(winners,p.name) end
  end
  finish(s,d,(#winners == 1 and "Winner: " or "Tie: ") .. table.concat(winners,", "))
end

local basic = {"Cube","Rectangular slab","Octagonal prism","Cylinder","Hexagonal prism",
               "Decagonal prism","Pentagonal prism","Triangular prism","Beam","Brick"}
local function clear_code(s)
  if s.phase == "lobby" then
    nk.storage_delete({{collection="arena_codes",key=s.code}})
  end
end

local function start(s,d,sender)
  if s.mode ~= "coop" and #s.players < 2 then
    return send(d,{event="error",message="Wait for another player."},{sender})
  end
  clear_code(s)
  s.phase = "playing"
  d.match_label_update("")
  if s.race then
    for i=1,20 do
      local j = math.random(i)
      s.order[i] = s.order[j]
      s.order[j] = "native:" .. basic[(i-1)%10+1]
    end
    s.deadline, s.seconds = nk.time()+120000, 120
  else
    s.turn = sender.user_id
    next_piece(s,1)
  end
  update(s,d,{start=true,order=s.order})
end

local function race(s,d,p,m)
  if m.attempt ~= p.attempt then return end
  if m.action == "lost" then
    p.lives,p.attempt,p.current = p.lives-1,p.attempt+1,0
    if #alive(s) == 0 then return rank(s,d) end
  elseif m.action == "settled" and m.count == p.current+1 and integer(m.height,m.count*600) then
    p.current,p.count,p.height = m.count,math.max(p.count,m.count),math.max(p.height,m.height)
    if s.mode == "pieces" and m.count == 20 then
      return finish(s,d,"Winner: " .. p.name .. " stacked all 20 pieces")
    end
  else return end
  update(s,d)
end

local function shared(s,d,p,index,m)
  if s.turn ~= p.id or m.revision ~= s.revision then return end
  if m.action == "drop" and not s.pending then
    local drop = pose(m.pose)
    if drop then
      s.pending = true
      update(s,d,{drop=drop})
    end
    return
  end
  if not s.pending then return end
  local coop, support = s.mode == "coop", 1
  if m.action == "lost" then
    if coop then return finish(s,d,string.format("Team best: %.2f m",s.best/100)) end
    p.lives,s.tower = p.lives-1,{}
    local remaining = alive(s)
    if #remaining == 1 then return finish(s,d,"Winner: " .. remaining[1].name) end
  elseif m.action == "settled" then
    local count = coop and s.count+1 or #s.tower+1
    local expected = coop and math.min(count,40) or count
    if type(m.poses) ~= "table" or #m.poses ~= expected or not integer(m.height,count*600) then return end
    local tower = {}
    local offset = count > 40 and coop and 1 or 0
    for i=1,expected do
      local value = pose(m.poses[i])
      if not value then return end
      tower[i] = {pose=value,piece=i == expected and s.order[1] or s.tower[i+offset].piece}
    end
    if coop then
      local origin = m.origin_y or 0
      support = m.support or 1
      if origin ~= s.origin and origin ~= s.origin+32 then return end
      if type(support) ~= "number" or support < 0 or support > 4 then return end
      s.origin,s.count = origin,count
    end
    s.tower,s.best = tower,math.max(s.best,m.height)
    if coop and s.best == 133700 and s.elite == 0 then s.elite = count end
    if coop and s.best >= 999900 then
      return finish(s,d,string.format("9,999 m · Tower complete! Team best: %.2f m",s.best/100))
    end
  else return end
  for i=1,#s.players do
    local candidate = s.players[(index+i-1)%#s.players+1]
    if candidate.lives > 0 then s.turn = candidate.id break end
  end
  s.pending,s.revision = false,s.revision+1
  next_piece(s,support)
  update(s,d,{order=s.order,tower=s.tower})
end

local arena = {}
function arena.match_init(_,params)
  local mode = params.mode
  return {mode=mode,code=params.code,host=params.host,players={},names={},sessions={},
          phase="lobby",turn="",seconds=0,revision=0,best=0,result="",count=0,origin=0,
          elite=0,order={},tower={},race=mode=="pieces" or mode=="height"}, 10, "stackem:" .. params.code
end

function arena.match_join_attempt(_,d,t,s,p,metadata)
  if s.phase ~= "lobby" or #s.players >= 4 or s.sessions[p.user_id] or
      (#s.players == 0 and p.user_id ~= s.host) then
    return s,false,"Room unavailable."
  end
  s.names[p.session_id] = nickname(metadata and metadata.name)
  return s,true
end

function arena.match_join(_,d,t,s,presences)
  for _,p in ipairs(presences) do
    s.sessions[p.user_id] = p.session_id
    table.insert(s.players,{id=p.user_id,name=s.names[p.session_id],lives=3,count=0,height=0,current=0,attempt=0})
    s.names[p.session_id] = nil
    send(d,{event="joined",id=p.user_id,code=s.code,mode=s.mode},{p})
  end
  update(s,d)
  return s
end

function arena.match_leave(_,d,t,s,presences)
  for _,p in ipairs(presences) do
    s.sessions[p.user_id] = nil
    for i,v in ipairs(s.players) do
      if v.id == p.user_id then table.remove(s.players,i) break end
    end
  end
  if #s.players == 0 then clear_code(s) return nil end
  if s.phase == "finished" then return s end
  local active = alive(s)
  if s.phase == "playing" and s.mode == "survival" and #active == 1 then
    finish(s,d,"Winner: " .. active[1].name)
  elseif #active == 0 then rank(s,d)
  elseif s.turn ~= "" and not s.sessions[s.turn] then
    s.turn,s.pending,s.revision = active[1].id,false,s.revision+1
    update(s,d,{order=s.order,tower=s.tower})
  else update(s,d) end
  return s
end

function arena.match_loop(_,d,t,s,messages)
  if #s.players == 0 and t > 150 then clear_code(s) return nil end
  if s.phase == "playing" and s.race then
    local seconds = math.max(0,math.ceil((s.deadline-nk.time())/1000))
    if seconds ~= s.seconds then
      s.seconds = seconds
      if seconds == 0 then rank(s,d) else update(s,d) end
    end
  end
  for _,msg in ipairs(messages) do
    local ok,m = pcall(nk.json_decode,msg.data)
    local sender = msg.sender
    if ok and type(m) == "table" and msg.op_code == 1 and s.sessions[sender.user_id] == sender.session_id then
      for i,p in ipairs(s.players) do
        if p.id == sender.user_id and p.lives > 0 then
          if s.phase == "lobby" and i == 1 and m.action == "start" then start(s,d,sender)
          elseif s.phase == "playing" then
            if s.race then race(s,d,p,m) else shared(s,d,p,i,m) end
          end
        end
      end
    end
  end
  return s
end

function arena.match_terminate(_,d,t,s) clear_code(s) return s end
function arena.match_signal(_,d,t,s) return s,"" end
return arena
