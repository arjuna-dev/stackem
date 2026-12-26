local nk = require("nakama")
local social = require("social")
local contract = nk.json_decode(nk.file_read("mode_rules.json"))
local rules = contract.modes
local tiers = nk.json_decode(nk.file_read("infinite_pieces.json"))
local catalog = {}
for name in nk.file_read("catalog.txt"):gmatch('"name":%s*"([^"]+)"') do
  table.insert(catalog, name)
end
assert(#catalog > 0)

local board = "infinite_global_v1"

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

local MIN, MAX = 2, 4
local modes = {coop=true, survival=true, pieces=true, height=true}

-- Match lists are indexed asynchronously. Keep the current open room in storage
-- so simultaneous searches agree even before the match appears in that index.
local function public_room(mode, host)
  local key = "public_"..mode
  for _=1,8 do
    local saved = nk.storage_read({{collection="arena_lobbies",key=key}})[1]
    if saved and saved.value.id then
      local match = nk.match_get(saved.value.id)
      if match and match.label == "stackem_public:"..mode and match.size < MIN then
        return match.match_id
      end
    end
    local code = nk.uuid_v4():sub(1,8):upper()
    local id = nk.match_create("arena",{mode=mode,code=code,host=host,capacity=MIN,public=true})
    nk.storage_write({{collection="arena_codes",key=code,value={id=id},version="*",permission_read=0,permission_write=0}})
    local written = pcall(nk.storage_write, {{collection="arena_lobbies",key=key,value={id=id},
      version=saved and saved.version or "*",permission_read=0,permission_write=0}})
    if written then return id end
    -- A competing search won the write. Discard this unused room.
    pcall(nk.match_signal,id,"discard_empty")
  end
end

local function arena_rpc(ctx, payload)
  if not ctx.user_id or ctx.user_id == "" then return error_event("Sign in first.") end
  local req = nk.json_decode(payload)
  if req.action == "limits" or req.action == "create" or req.action == "join" or req.action == "public" then
    if req.protocol ~= contract.protocol or req.rules_version ~= contract.rules_version then
      return error_event("Multiplayer version mismatch. Update the game and server.")
    end
  end
  if req.action == "limits" then
    return nk.json_encode({event="limits",protocol=contract.protocol,rules_version=contract.rules_version,minimum=MIN,maximum=MAX})
  elseif req.action == "scores" then
    local records = nk.leaderboard_records_list(board, nil, 10, "")
    return nk.json_encode({event="scores", records=records})
  elseif req.action == "score" and integer(req.height,5999400) and req.height > 0 then
    nk.leaderboard_record_write(board, ctx.user_id, nickname(req.name), req.height, 0, {})
    return nk.json_encode({event="saved",height=req.height})
  elseif req.action == "public" and modes[req.mode] then
    local id = public_room(req.mode,ctx.user_id)
    if not id then return error_event("Public lobby is busy. Please try again.") end
    return nk.json_encode({event="room",protocol=contract.protocol,rules_version=contract.rules_version,match_id=id})
  elseif req.action == "create" and modes[req.mode] then
    local code = nk.uuid_v4():sub(1,8):upper()
    local capacity = req.capacity or MIN
    if not integer(capacity,MAX) or capacity < MIN then return error_event("Invalid room size.") end
    local id = nk.match_create("arena", {mode=req.mode,code=code,host=ctx.user_id,capacity=capacity})
    nk.storage_write({{collection="arena_codes",key=code,value={id=id},version="*",permission_read=0,permission_write=0}})
    return nk.json_encode({event="room",protocol=contract.protocol,rules_version=contract.rules_version,match_id=id})
  elseif req.action == "join" and type(req.code) == "string" then
    local code = req.code:upper()
    if #code == 8 and code:match("^%x+$") then
      local matches = nk.storage_read({{collection="arena_codes",key=code}})
      if #matches > 0 then
        return nk.json_encode({event="room",protocol=contract.protocol,rules_version=contract.rules_version,match_id=matches[1].value.id})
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

local groups = nk.json_decode(nk.file_read("architecture_groups.json"))
local families = {"Structures","Simple","Complex","Space takers","Plates"}

local function between(v,a,b)
  return type(v)=="number" and v>=a and v<=b
end

local function valid_generation(g)
  if type(g)~="table" or not between(g.drop,-1,100) or not between(g.stretch,0,0.6)
    or type(g.weights)~="table" or #g.weights~=5 then return false end
  for _,v in ipairs(g.weights) do if not between(v,0,100) then return false end end
  for _,key in ipairs({"sizes","angles"}) do
    local rows = g[key]
    if type(rows)~="table" or #rows~=5 then return false end
    local total = 0
    for i,r in ipairs(rows) do
      if type(r)~="table" or #r~=3 or not between(r[1],0,100)
        or not between(r[2],key=="sizes" and 0.2 or 0,key=="sizes" and 3 or 45)
        or not between(r[3],r[2],key=="sizes" and 3 or 45) then return false end
      if key=="angles" and i==1 and r[3]~=0 then return false end
      total = total+r[1]
    end
    if total==0 or (key=="sizes" and ((g.weights[4]>0 and rows[1][1]+rows[2][1]==0) or rows[3][1]+rows[4][1]+rows[5][1]==0)) then return false end
  end
  return g.weights[1]+g.weights[2]+g.weights[3]+g.weights[5]>0
end

local function draw(s,first)
  local weights = s.generation and s.generation.weights or {4,1,1,1,4}
  local total,limits = 0,{}
  for i,key in ipairs(families) do
    if not first or key~="Space takers" then total=total+weights[i]*#groups[key] end
    limits[i]=total
  end
  -- Keep the room sequence reproducible without reseeding the global RNG.
  s.draw_state = (s.draw_state or s.seed)*48271 % 2147483647
  local roll = s.draw_state/2147483647*total
  for i,limit in ipairs(limits) do
    if roll<limit then
      local pool = groups[families[i]]
      s.draw_state = s.draw_state*48271 % 2147483647
      return "native:"..pool[1+math.floor(s.draw_state/2147483647*#pool)]
    end
  end
end

-- Generate once on the server. Preserve the actual preview through handoff.
local stretchable = {["Beam"]=true,["Brick"]=true,["Bridge"]=true,["Cradle"]=true,["Cube"]=true,["Elbow beam"]=true,["Fork"]=true,["H frame"]=true,["Hexagonal slab"]=true,["Inverted pedestal"]=true,["Long girder"]=true,["Octagonal slab"]=true,["Offset deck"]=true,["Pedestal"]=true,["Rectangular slab"]=true,["Round platform"]=true,["Saddle"]=true,["Shim"]=true,["Split terrace"]=true,["Spool"]=true,["Steps"]=true,["Wide platform"]=true,["Y junction"]=true,["arch"]=true,["arrow prism"]=true,["chevron prism"]=true,["hexagrammic prism"]=true,["hook piece"]=true,["jack"]=true,["l prism"]=true,["lightning prism"]=true,["ramp block"]=true,["serpentine block"]=true,["star prism"]=true,["t prism"]=true,["table piece"]=true,["tripod"]=true,["u prism"]=true,["v prism"]=true,["wedge block"]=true}
local decks = {["Rectangular slab"]=true,["Hexagonal slab"]=true,["Octagonal slab"]=true,["Cube"]=true,["Brick"]=true,["Beam"]=true,["Long girder"]=true,["Wide platform"]=true,["Round platform"]=true,["Shim"]=true,["Bridge"]=true,["arch"]=true,["table piece"]=true,["tripod"]=true,["Offset deck"]=true,["Split terrace"]=true,["Steps"]=true,["Pedestal"]=true,["Spool"]=true,["Fork"]=true,["H frame"]=true,["Y junction"]=true,["Elbow beam"]=true}
local defaults = {sizes={{10,.2,.35},{25,.4,.7},{35,.8,1.2},{20,1.3,1.8},{10,2,3}},
  angles={{35,0,0},{30,1,8},{20,8,18},{10,18,30},{5,30,45}},stretch=.35}

local function recipe(s,asset,id,prior)
  local g = s.generation or defaults
  local name = asset:sub(8)
  local seed = (s.seed + id*104729) % 2147483646 + 1
  local function random()
    seed = seed*48271 % 2147483647
    return seed/2147483647
  end
  local function choose(rows,first,last)
    local total=0
    for i=first,last do total=total+rows[i][1] end
    if total==0 then return first end
    local ticket=random()*total
    for i=first,last do
      ticket=ticket-rows[i][1]
      if ticket<0 then return i end
    end
    return last
  end
  local function sample(row) return row[2]+random()*(row[3]-row[2]) end
  local small=false
  for _,item in ipairs(groups["Space takers"]) do if item==name then small=true break end end
  local last = small and 2 or 5
  if not small and prior and prior<=1 then
    local sum=0
    for i=1,4 do sum=sum+g.sizes[i][1] end
    if sum>0 then last=4 end
  end
  local band=choose(g.sizes,id==1 and 3 or 1,last)
  local size=sample(g.sizes[band])
  if small then size=math.min(size,.7) elseif id==1 then size=math.max(size,.8) end
  local scale={size,size,size}
  if stretchable[name] or name:lower():find("cross prism") or name:lower():find("plus prism") then
    for i=1,3 do scale[i]=size*(1+(2*random()-1)*g.stretch) end
    if name=="Round platform" or name=="Spool" then scale[3]=scale[1] end
    if name=="Shim" then scale[2]=math.max(.25,scale[2]) end
  end
  local angle=0
  if decks[name] then angle=sample(g.angles[choose(g.angles,1,5)])*(random()<.5 and -1 or 1) end
  local u,a,b=random(),random()*2*math.pi,random()*2*math.pi
  local x,y=math.sqrt(1-u)*math.sin(a),math.sqrt(1-u)*math.cos(a)
  local z,w=math.sqrt(u)*math.sin(b),math.sqrt(u)*math.cos(b)
  local basis={{1-2*(y*y+z*z),2*(x*y+w*z),2*(x*z-w*y)},
               {2*(x*y-w*z),1-2*(x*x+z*z),2*(y*z+w*x)},
               {2*(x*z+w*y),2*(y*z-w*x),1-2*(x*x+y*y)}}
  return {id=id,shape=name,band=band-1,size=size,scale=scale,angle=angle,basis=basis,offset={0,0,0}}
end

local function next_piece(s)
  if s.mode~="coop" then
    s.order={"native:"..catalog[math.random(#catalog)]}
  elseif s.draw_count~=s.count then
    s.order={s.order[2] or draw(s,true),draw(s,false)}
    local active = s.recipes and s.recipes[2] or recipe(s,s.order[1],1)
    s.recipes={active,recipe(s,s.order[2],s.count+2,active.band)}
    s.draw_count=s.count
  end
end

local function send(d, msg, target)
  d.broadcast_message(1,nk.json_encode(msg),target)
end

local function can_start(s)
  if #s.players < MIN or next(s.joining) then return false end
  for _,p in ipairs(s.players) do if not p.ready then return false end end
  return true
end

local function update(s,d,msg)
  msg = msg or {}
  msg.event, msg.players, msg.phase = "state", s.players, s.phase
  msg.turn, msg.seconds, msg.revision = s.turn, s.seconds, s.revision
  if s.last then msg.responsible = s.last.owner end
  msg.best, msg.result, msg.pending = s.best, s.result, s.pending
  if s.collapse then msg.collapse = true end
  msg.settled_count, msg.origin_y, msg.elite_at = s.count, s.origin, s.elite
  if s.mode=="coop" and msg.order then msg.seed,msg.generation,msg.recipes=s.seed,s.generation,s.recipes end
  msg.countdown = s.countdown
  if s.mode == "coop" then
    msg.powers = {lock_left=s.lock_left, glue_left=s.glue_left, glue_armed=s.glue_armed}
  end
  msg.capacity, msg.can_start = s.capacity, s.phase == "lobby" and not s.starts_at and can_start(s)
  msg.public = s.public
  send(d,msg)
end

local function alive(s)
  local active = {}
  for _,p in ipairs(s.players) do
    if p.lives > 0 then table.insert(active,p) end
  end
  return active
end

local function finish(s,d,result)
  s.phase,s.result = "finished",result
  local played_at = nk.time()
  for _, p in ipairs(s.players) do
    local score = s.mode == "pieces" and p.best_count or p.peak
    if s.mode == "coop" then score = s.best end
    if score and score > 0 then
      local board = "arena_"..s.mode
      local _, existing = nk.leaderboard_records_list(board,{p.id},1,"")
      if not existing or not existing[1] or tonumber(existing[1].score) < score then
        local metadata = {pieces=s.mode == "coop" and s.count or p.best_count,
          elapsed_ms=math.max(0,played_at-(s.started or played_at)), played_at=played_at,
          powers={swap=0,undo=0,lock=s.mode == "coop" and 1-s.lock_left or 0,
            glue=s.mode == "coop" and 1-s.glue_left or 0}}
        nk.leaderboard_record_write(board, p.id, p.name, score, 0, metadata)
      end
    end
  end
  update(s,d)
end

local function rank(s,d)
  local candidates = alive(s)
  local peak = s.mode == "pieces" or #candidates == 0
  if #candidates == 0 then candidates = s.players end
  local best, count, winners = -1,-1,{}
  for _,p in ipairs(candidates) do
    local height = peak and p.peak or p.height
    local pieces = peak and p.best_count or p.count
    if height > best or (height == best and pieces > count) then
      best,count,winners = height,pieces,{}
    end
    if height == best and pieces == count then table.insert(winners,p.name) end
  end
  finish(s,d,(#winners == 1 and "Winner: " or "Draw: ") .. table.concat(winners,", "))
end

local function clear_code(s)
  if s.phase == "lobby" then nk.storage_delete({{collection="arena_codes",key=s.code}}) end
end

-- Generate once per index, never from an individual player's geometry.
local function shape(s,index)
  if not s.order[index] then
    local tier = tiers[math.random(math.min(#tiers,2+math.floor(index/4)))]
    s.order[index] = "native:" .. tier.pieces[math.random(#tier.pieces)]
  end
  return s.order[index]
end

local function arm_turn(s)
  s.pending,s.preview,s.deadline,s.seconds = false,nil,nil,0
  if s.mode == "survival" then
    s.seconds = 30
    s.deadline = nk.time()+30000
    s.before,s.before_height,s.impacts = s.tower,s.best,{}
  end
end

local function start(s,d,sender,generation)
  if s.mode=="coop" and generation then
    if not valid_generation(generation) then
      return send(d,{event="error",message="Invalid generation settings."},{sender})
    end
    s.generation=generation
  end
  if not can_start(s) then
    return send(d,{event="error",message="At least two players, everyone ready."},{sender})
  end
  s.starts_at,s.countdown,s.starter = nk.time()+3000,3,sender.user_id
  update(s,d)
end

local function begin_play(s,d)
  s.starts_at,s.countdown = nil,nil
  clear_code(s)
  s.phase = "playing"
  s.started = nk.time()
  d.match_label_update("")
  for i=1,#s.players do
    for j=i+1,#s.players do pcall(social.remember,s.players[i].id,s.players[j].id) end
  end
  if s.race then
    local sprint = s.mode == "pieces"
    for i=1,sprint and 20 or 1 do shape(s,i) end
    for _,p in ipairs(s.players) do
      p.issued = #s.order
      s.boards[p.id] = {items={},frame=0,poses={},event=false}
      for i=1,p.issued do s.boards[p.id].items[i]="new" end
    end
    s.seconds = sprint and rules.stack_sprint.seconds or rules.sky_race.seconds
    s.deadline = nk.time()+1000*s.seconds
  else
    s.turn = s.starter
    next_piece(s)
    arm_turn(s)
  end
  update(s,d,{start=true,order=s.order,seed=s.seed})
end

-- Only pose deltas are relayed. The client cannot supply the owner, asset
-- or sequence. Reliable ordered transport and monotonic frames prevent rewind.
local function motion(s,d,p,b,m)
  if not integer(m.frame,1e9) or m.frame <= b.frame or type(m.changes) ~= "table"
      or #m.changes > p.issued then return end
  local changes = {}
  for _,v in ipairs(m.changes) do
    if type(v) ~= "table" or not integer(v.id,p.issued) or v.id < 1 then return end
    local value = pose(v)
    if not value or math.abs(value.origin[1]) > 22 or math.abs(value.origin[3]) > 22 then return end
    value.id,value.physics = v.id,nil
    if v.parked == true then value.parked = true end
    table.insert(changes,value)
  end
  b.frame = m.frame
  for _,v in ipairs(changes) do b.poses[v.id] = v end
  if #changes > 0 then send(d,{event="motion",owner=p.id,frame=m.frame,changes=changes}) end
end

local function race(s,d,p,m)
  local b = s.boards[p.id]
  if m.action == "motion" then return motion(s,d,p,b,m) end
  if m.seq ~= p.seq+1 then return end
  local id = m.id
  local item = integer(id,p.issued) and b.items[id]
  local extra = {}
  if m.action == "pick" then
    if b.held or b.flight or b.event or (item ~= "new" and item ~= "fallen") then return end
    if s.mode == "height" and p.fallen > 0 and item == "new" then return end
    b.held = id
  elseif m.action == "release" then
    if not item or b.held ~= id or b.flight or b.event then return end
    b.held,b.flight = nil,id
    b.items[id] = "air"
  elseif m.action == "moving" then
    if b.unstable or p.count == 0 or b.event then return end
    b.unstable = true
    -- Sprint keeps the last verified stack until a fall or a new rest.
    if s.mode == "height" then p.height,p.count = 0,0 end
  elseif m.action == "fall" then
    if item ~= "stack" and item ~= "air" then return end
    if not b.event then
      p.lives = p.lives-1
      b.event = true
      -- The unplayed piece is parked until recovery. It remains issued.
      b.held = nil
    end
    if id == b.flight then b.flight = nil end
    b.items[id] = "fallen"
    p.height,p.count = 0,0
  elseif m.action == "rest" then
    if not b.flight and not b.event and not b.unstable then return end
    local count,max_y,min_y = 0,0,math.huge
    for i,state in ipairs(b.items) do
      if state == "stack" or state == "air" then
        local v = b.poses[i]
        if not v or v.parked or v.origin[2] < 0.30 then return end
        max_y = math.max(max_y,v.origin[2])
        min_y = math.min(min_y,v.origin[2])
        count = count+1
      end
    end
    -- Every valid addition needs a quiet interval on the client. Allow
    -- packet bunching, but reject an entire tower reported in one tick.
    if count > 1 + math.floor((nk.time()-s.started)/350) or
       (count > 0 and min_y > 3.4) then return end
    if not integer(m.height,count*600) or m.count ~= count or
       (count > 0 and (m.height < max_y*100-33 or m.height > max_y*100+300)) then return end
    if b.flight then b.items[b.flight] = "stack" end
    b.flight,b.event,b.unstable = nil,false,false
    p.count,p.height = count,m.height
    p.peak,p.best_count = math.max(p.peak,p.height),math.max(p.best_count,count)
    if s.mode == "height" and count == p.issued and not b.held then
      p.issued = p.issued+1
      b.items[p.issued] = "new"
      extra.spawn = {owner=p.id,id=p.issued,piece=shape(s,p.issued)}
    end
  else return end
  p.seq,p.fallen = m.seq,0
  for _,state in ipairs(b.items) do if state == "fallen" then p.fallen = p.fallen+1 end end
  if s.mode == "pieces" and p.count == 20 then
    return finish(s,d,"Winner: "..p.name.." stacked all 20 pieces")
  end
  if #alive(s) == 0 then return rank(s,d) end
  update(s,d,extra)
end

local function advance(s,d,index,extra)
  for i=1,#s.players do
    local candidate = s.players[(index+i-1)%#s.players+1]
    if candidate.lives > 0 then s.turn = candidate.id break end
  end
  s.revision = s.revision+1
  next_piece(s)
  arm_turn(s)
  extra = extra or {}
  extra.order,extra.tower = s.order,s.tower
  update(s,d,extra)
end

local function release(s,d,value)
  s.pending,s.deadline = true,nil
  s.active_glue = s.mode == "coop" and s.glue_armed or false
  if s.active_glue then
    s.glue_left = s.glue_left - 1
    s.glue_armed = false
  end
  update(s,d,{drop=value,drop_glue=s.active_glue})
end

-- Exact sleeping bases are sent alongside quaternions. Do not accept scale,
-- shear, reflections or a different orientation from the reported quaternion.
local function valid_basis(b,q)
  if not vector(b,9) then return false end
  local x,y,z,w = q[1],q[2],q[3],q[4]
  local expected = {1-2*(y*y+z*z), 2*(x*y+w*z), 2*(x*z-w*y),
                    2*(x*y-w*z), 1-2*(x*x+z*z), 2*(y*z+w*x),
                    2*(x*z+w*y), 2*(y*z-w*x), 1-2*(x*x+y*y)}
  for i=1,9 do if math.abs(b[i]-expected[i]) > 0.0001 then return false end end
  return true
end

-- The active client simulates the world. Accept complete frames only from
-- its current turn and bind every body to its server-issued release ID.
local function live_frame(s,poses)
  if type(poses) ~= "table" or #poses ~= #s.tower then return end
  local frame = {}
  for i,body in ipairs(s.tower) do
    local input = poses[i]
    local value = pose(input)
    if not value or input.id ~= body.id or not valid_basis(input.basis,value.quaternion)
        or not vector(input.linear,3) or not vector(input.angular,3)
        or type(input.sleeping) ~= "boolean" then return end
    value.physics = nil
    value.basis,value.linear,value.angular,value.sleeping = input.basis,input.linear,input.angular,input.sleeping
    frame[i] = {id=body.id,piece=body.piece,pose=value}
  end
  return frame
end

local function standing_drop(s,d,value)
  local index = 0
  for i,p in ipairs(s.players) do
    if p.id == s.turn then index = i end
  end
  -- Keep immutable snapshots. Each subsequent preview replaces the entire
  -- live frame, so it cannot rewrite the pre-turn state used for rollback.
  s.last = {owner=s.turn,before=s.before,height=s.before_height,previous=s.last}
  local tower = {}
  for i,body in ipairs(s.tower) do tower[i] = body end
  s.serial = (s.serial or 0)+1
  value.linear,value.angular,value.sleeping = {0,0,0},{0,0,0},false
  tower[#tower+1] = {id=s.serial,pose=value,piece=s.order[1]}
  s.tower,s.count = tower,#tower
  advance(s,d,index,{drop=value})
end

-- If an earlier release belongs to someone already out, step back to
-- the last survivor with a valid rollback snapshot.
local function previous_survivor(s)
  while s.last do
    for _,player in ipairs(s.players) do
      if player.id == s.last.owner and player.lives > 0 then return end
    end
    s.tower,s.best,s.last = s.last.before,s.last.height,s.last.previous
  end
end

local function standing_loss(s,d,impact)
  local owner = impact and s.turn or s.last and s.last.owner
  if not owner then return end
  local index
  for i,p in ipairs(s.players) do
    if p.id == owner and p.lives > 0 then
      p.lives,index = 0,i
      break
    end
  end
  if not index then return end
  local remaining = alive(s)
  if #remaining == 1 then
    s.collapse = true
    return finish(s,d,"Winner: "..remaining[1].name)
  end
  if impact then
    s.tower,s.best = s.before,s.before_height
  else
    s.tower,s.best,s.last = s.last.before,s.last.height,s.last.previous
  end
  previous_survivor(s)
  s.count = #s.tower
  if owner == s.turn then return advance(s,d,index) end
  -- Invalidate outstanding events without granting more time or a new draw.
  s.revision = s.revision+1
  s.before,s.before_height,s.impacts = s.tower,s.best,{}
  update(s,d,{order=s.order,tower=s.tower,held=s.preview,preserve=true})
end

local function standing(s,d,m)
  if m.action == "impact" then
    if not vector(m.impulse,3) then return end
    for _,body in ipairs(s.tower) do
      if body.id == m.id and (m.impulse[1]^2+m.impulse[2]^2+m.impulse[3]^2)>0 then
        s.impacts[m.id] = true
      end
    end
    return
  end
  if m.action == "lost" then
    s.preview = pose(m.held) or s.preview
    return standing_loss(s,d,s.impacts[m.affected])
  end
  if m.action ~= "preview" and m.action ~= "drop" then return end
  local value = pose(m.pose)
  local frame = live_frame(s,m.poses)
  if not value or not frame then return end
  value.physics = nil
  s.tower = frame
  if integer(m.height,1000000) then s.best = m.height end
  if m.action == "drop" then return standing_drop(s,d,value) end
  s.preview = value
  send(d,{event="preview",revision=s.revision,pose=value,frame=frame})
end

local function shared(s,d,p,index,m)
  if s.turn ~= p.id or m.revision ~= s.revision then return end
  if s.mode == "survival" then return standing(s,d,m) end
  if not s.pending then
    if m.action == "power" and s.mode == "coop" then
      if m.power == "glue" and s.glue_left > 0 then
        s.glue_armed = not s.glue_armed
        return update(s,d)
      end
      if m.power == "lock" and s.lock_left > 0 and s.count > 0 and type(m.poses) == "table" and #m.poses == #s.tower then
        local locked = {}
        for i, source in ipairs(s.tower) do
          local value = pose(m.poses[i])
          if not value then return end
          locked[i] = {piece=source.piece,recipe=source.recipe,pose=value,band=source.band,
            previous_band=source.previous_band,power_locked=true}
        end
        s.tower = locked
        s.lock_left = s.lock_left - 1
        return update(s,d,{power_poses=locked})
      end
      return update(s,d)
    end
    if m.action ~= "drop" and m.action ~= "preview" then return end
    local value = pose(m.pose)
    if not value then return end
    if m.action == "drop" then return release(s,d,value) end
    s.preview = value
    send(d,{event="preview",revision=s.revision,pose=value})
    return
  end
  if m.action == "lost" then
    return finish(s,d,string.format("Team best: %.2f m",s.best/100))
  elseif m.action ~= "settled" then return end
  local count = s.count+1
  local expected = math.min(count,40)
  if type(m.poses) ~= "table" or #m.poses ~= expected or not integer(m.height,count*5000) then return end
  local tower = {}
  local offset = count > 40 and 1 or 0
  for i=1,expected do
    local value = pose(m.poses[i])
    if not value then return end
    if i == expected then
      local previous = s.tower[#s.tower]
      tower[i] = {pose=value,piece=s.order[1],recipe=s.recipes[1],band=s.recipes[1].band,
        previous_band=previous and previous.band or -1,power_locked=s.active_glue or false}
    else
      local source = s.tower[i+offset]
      if not source then return end
      local previous = s.tower[i+offset-1]
      tower[i] = {pose=value,piece=source.piece,recipe=source.recipe,band=source.band,
        previous_band=previous and previous.band or -1,power_locked=source.power_locked or false}
    end
  end
  local origin = m.origin_y or 0
  if origin ~= s.origin and origin ~= s.origin+32 then return end
  s.origin = origin
  s.tower,s.best,s.count = tower,math.max(s.best,m.height),count
  s.active_glue = false
  if s.best == 133700 and s.elite == 0 then s.elite = count end
  if s.best >= 999900 then
    return finish(s,d,string.format("9,999 m · Tower complete! Team best: %.2f m",s.best/100))
  end
  advance(s,d,index)
end

local arena = {}
function arena.match_init(_,params)
  local mode = params.mode
  return {mode=mode,code=params.code,host=params.host,public=params.public or false,players={},joining={},sessions={},
          phase="lobby",turn="",seconds=0,revision=0,best=0,result="",count=0,origin=0,
          capacity=params.capacity,boards={},seed=math.random(1000000000),
          elite=0,order={},tower={},lock_left=1,glue_left=1,glue_armed=false,active_glue=false,
          race=mode=="pieces" or mode=="height"}, 15, params.public and ("stackem_public:"..mode) or ("stackem:" .. params.code)
end

function arena.match_join_attempt(_,d,t,s,p,metadata)
  local reserved = #s.players
  for _ in pairs(s.joining) do reserved = reserved+1 end
  if s.phase ~= "lobby" or s.starts_at or reserved >= s.capacity or s.sessions[p.user_id] or s.joining[p.user_id]
      or (not s.public and #s.players == 0 and p.user_id ~= s.host) then
    return s,false,"Room unavailable."
  end
  local user = nk.users_get_id({p.user_id})[1]
  local name = user and user.display_name and user.display_name ~= "" and user.display_name
    or nickname(metadata and metadata.name or "Guest")
  s.joining[p.user_id] = {name=name,sid=p.session_id}
  return s,true
end

function arena.match_join(_,d,t,s,presences)
  for _,p in ipairs(presences) do
    local entry = s.joining[p.user_id]
    if entry and entry.sid == p.session_id then
      s.sessions[p.user_id] = p.session_id
      table.insert(s.players,{id=p.user_id,name=entry.name,lives=s.race and 3 or 1,
        ready=s.public,count=0,height=0,best_count=0,peak=0,seq=0,fallen=0})
      s.joining[p.user_id] = nil
      send(d,{event="joined",id=p.user_id,code=s.code,mode=s.mode},{p})
    end
  end
  if s.public and #s.players >= s.capacity and not s.starts_at then
    s.starts_at,s.countdown,s.starter = nk.time()+3000,3,s.players[1].id
    d.match_label_update("")
  end
  update(s,d)
  return s
end

function arena.match_leave(_,d,t,s,presences)
  local departed
  for _,p in ipairs(presences) do
    if s.sessions[p.user_id] == p.session_id then
      s.sessions[p.user_id] = nil
      for i,v in ipairs(s.players) do
        if v.id == p.user_id then
          if s.phase == "lobby" then
            s.starts_at,s.countdown,s.starter = nil,nil,nil
            table.remove(s.players,i)
          else
            v.lives,v.left = 0,true
            if s.turn == v.id then departed = i end
          end
          break
        end
      end
    end
  end
  if not next(s.sessions) then clear_code(s) return nil end
  if s.public and s.phase == "lobby" and #s.players < s.capacity then
    d.match_label_update("stackem_public:"..s.mode)
  end
  if s.phase == "finished" then return s end
  local active = alive(s)
  if s.phase == "playing" and s.mode == "survival" and #active == 1 then
    finish(s,d,"Winner: "..active[1].name)
  elseif #active == 0 then rank(s,d)
  elseif s.phase == "playing" and s.mode == "survival" then
    local prior = s.last
    if departed then s.tower,s.best = s.before,s.before_height end
    previous_survivor(s)
    s.count = #s.tower
    if departed then
      advance(s,d,departed)
    elseif prior ~= s.last then
      s.revision = s.revision+1
      s.before,s.before_height,s.impacts = s.tower,s.best,{}
      update(s,d,{tower=s.tower,order=s.order,held=s.preview,preserve=true})
    else
      update(s,d)
    end
  elseif departed then advance(s,d,departed)
  else update(s,d) end
  return s
end

local function clock(s,d)
  if s.starts_at then
    local remaining = math.ceil((s.starts_at-nk.time())/1000)
    if remaining <= 0 then return begin_play(s,d) end
    if remaining ~= s.countdown then
      s.countdown = remaining
      update(s,d)
    end
    return
  end
  if s.phase ~= "playing" or not s.deadline then return end
  local seconds = math.max(0,math.ceil((s.deadline-nk.time())/1000))
  if seconds == s.seconds then return end
  s.seconds = seconds
  if seconds > 0 then return update(s,d) end
  if s.race then return rank(s,d) end
  standing_drop(s,d,s.preview or {origin={0,s.best/100+5,0},quaternion={0,0,0,1}})
end

function arena.match_loop(_,d,t,s,messages)
  if #s.players == 0 and t > 225 then clear_code(s) return nil end
  clock(s,d)
  for _,msg in ipairs(messages) do
    local ok,m = pcall(nk.json_decode,msg.data)
    local sender = msg.sender
    if ok and type(m) == "table" and msg.op_code == 1 and s.sessions[sender.user_id] == sender.session_id then
      for i,p in ipairs(s.players) do
        if p.id == sender.user_id and (p.lives > 0 or (s.race and m.action=="motion" and not p.left)) then
          if s.phase == "lobby" and not s.starts_at then
            if m.action == "ready" and type(m.ready) == "boolean" then
              p.ready = m.ready
              update(s,d)
            elseif i == 1 and m.action == "start" then start(s,d,sender,m.generation) end
          elseif s.phase == "playing" then
            clock(s,d)
            if s.phase == "playing" then
              if s.race then race(s,d,p,m) else shared(s,d,p,i,m) end
            end
          end
        end
      end
    end
  end
  return s
end

function arena.match_terminate(_,d,t,s) clear_code(s) return s end
function arena.match_signal(_,d,t,s,data)
  if data == "discard_empty" and not next(s.sessions) and not next(s.joining) then
    clear_code(s)
    return nil,""
  end
  return s,""
end
return arena
