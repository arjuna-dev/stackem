local nk = require("nakama")
local M = {}
local suffix = "_rules"..nk.json_decode(nk.file_read("mode_rules.json")).rules_version

local function result(value)
  value.ok = true
  return nk.json_encode(value)
end

local function fail(message)
  return nk.json_encode({ok=false, error=message})
end

local function contact(owner, peer)
  return {collection="stackem_contacts", key=peer, user_id=owner, value={id=peer},
    permission_read=0, permission_write=0}
end

-- Remember both players when a match actually starts.
function M.remember(a, b)
  if a == b then return end
  nk.storage_write({contact(a,b), contact(b,a)})
end

function M.ids(owner)
  local ids, cursor = {}, nil
  repeat
    local objects, next_cursor = nk.storage_list(owner, "stackem_contacts", 100, cursor)
    for _, object in ipairs(objects or {}) do table.insert(ids, object.key) end
    cursor = next_cursor
  until not cursor or cursor == ""
  return ids
end

local function is_contact(owner, peer)
  return #nk.storage_read({{collection="stackem_contacts",key=peer,user_id=owner}}) > 0
end

local function names(ids)
  local out = {}
  for i=1,#ids,100 do
    local batch = {}
    for j=i,math.min(i+99,#ids) do table.insert(batch,ids[j]) end
    for _, user in ipairs(nk.users_get_id(batch) or {}) do
      out[user.user_id] = user.display_name and user.display_name ~= "" and user.display_name or user.username
    end
  end
  return out
end

local cosmetics = require("cosmetics")
local function party_info(code,sender,recipient)
  if type(code)~="string" or #code~=8 or not code:match("^%x+$") then return end
  local entry=nk.storage_read({{collection="arena_codes",key=code}})[1]
  if not entry then return end
  local ok,reply=pcall(nk.match_signal,entry.value.id,"invite:"..sender..":"..recipient)
  if not ok or not reply or reply=="" then return end
  local info=nk.json_decode(reply)
  if type(info)=="table" and info.room==code then
    info.match=entry.value.id
    return info
  end
end

-- One private, server-owned mailbox per recipient. Updating the same key
-- refreshes the invitation atomically even for concurrent sends. A socket
-- notification only wakes the client, never authorizes a join.
local function mailbox(uid,edit)
  local key={collection="stackem_party_invites",key=uid}
  for _=1,8 do
    local row=nk.storage_read({key})[1]
    local mail=row and row.value or {}
    local now=nk.time()
    local changed=false
    for id,invite in pairs(mail) do
      if invite.expires<=now then mail[id],changed=nil,true end
    end
    local write,reply,notify=edit(mail,now)
    if not write and not changed then return reply end
    local ok=pcall(nk.storage_write,{{collection=key.collection,key=uid,value=mail,
      version=row and row.version or "*",permission_read=0,permission_write=0}})
    if ok then
      if notify then pcall(nk.notification_send,uid,"Party invite",{kind="party"},101,notify,false) end
      return reply
    end
  end
  return fail("Could not update invitations. Try again.")
end

local function valid_invite(invite,recipient)
  local info=party_info(invite.room,invite.sender,recipient)
  if info and info.match==invite.match and info.generation==invite.generation then return info end
end

local function invite_party(uid,req)
  if type(req.id)~="string" or type(req.room)~="string" or #req.room~=8 or not req.room:match("^%x+$")
      or not is_contact(uid,req.id) then return fail("Select a friend first.") end
  local id="party:"..uid..":"..req.room
  return mailbox(req.id,function(mail,now)
    if req.action=="cancel_invite" then
      mail[id]=nil
      return true,result({})
    end
    local info=party_info(req.room,uid,req.id)
    if not info then return false,fail("This party is not accepting invitations.") end
    local previous=mail[id]
    mail[id]={room=req.room,sender=uid,match=info.match,generation=info.generation,created=now,expires=now+300000}
    local fresh=not previous or previous.match~=info.match or previous.generation~=info.generation
    return true,result({expires=now+300000}),fresh and uid
  end)
end

local function list_invitations(uid,challenges)
  return mailbox(uid,function(mail)
    local entries,ids,changed={},{},false
    for id,invite in pairs(mail) do
      local party=valid_invite(invite,uid)
      if party then
        table.insert(entries,{id=id,kind="party",sender=invite.sender,created=invite.created,
          expires=invite.expires,mode=party.mode,avatar=party.avatar,size=party.size,capacity=party.capacity})
      else
        mail[id],changed=nil,true
      end
    end
    table.sort(entries,function(a,b) return a.created>b.created end)
    for _,challenge in ipairs(challenges) do table.insert(entries,challenge) end
    for _,n in ipairs(entries) do if n.sender then table.insert(ids,n.sender) end end
    local lookup=names(ids)
    for _,n in ipairs(entries) do n.name=lookup[n.sender] or "Player" end
    return changed,result({invites=entries})
  end)
end

local function notification_data(n)
  if type(n.content)=="table" then return n.content end
  local ok, data = pcall(nk.json_decode, n.content)
  if ok and type(data)=="table" then return data end
  return {}
end
function M.avatar(uid)
  return cosmetics.avatar(uid)
end

local function social_rpc(ctx, payload)
  local uid = ctx.user_id
  if not uid or uid == "" then return fail("Sign in first.") end
  local ok, req = pcall(nk.json_decode, payload)
  if not ok or type(req) ~= "table" then return fail("Invalid request.") end
  if req.action == "profile" then
    local user = nk.users_get_id({uid})[1]
    return result({name=user and ((user.display_name and user.display_name ~= "" and user.display_name) or user.username) or ctx.username,
      username=user and user.username or ctx.username, avatar=M.avatar(uid)})
  elseif req.action == "avatar" then
    local snapshot, err = cosmetics.equip(uid,"avatar",req.avatar)
    if not snapshot then return fail(err or "Invalid avatar.") end
    return result({avatar=req.avatar})
  elseif req.action == "init_name" then
    local name = req.name
    if type(name) ~= "string" or #name < 1 or #name > 80 or name:match("[%c]") then
      return fail("Invalid player name.")
    end
    local user = nk.users_get_id({uid})[1]
    if user and (not user.display_name or user.display_name == "") then
      nk.account_update_id(uid, nil, nil, name)
    end
    return result({})
  elseif req.action == "rename" then
    local name = req.name
    if type(name) ~= "string" or #name < 3 or #name > 18 or not name:match("^[%w_%-]+$") then
      return fail("Use 3 to 18 letters, numbers, underscores or hyphens.")
    end
    local success = pcall(nk.account_update_id, uid, nil, name, name)
    if not success then return fail("That player name is unavailable.") end
    return result({name=name,username=name})
  elseif req.action == "contacts" then
    local ids = M.ids(uid)
    local lookup, entries = names(ids), {}
    for _, id in ipairs(ids) do
      if lookup[id] then table.insert(entries,{id=id,name=lookup[id]}) end
    end
    table.sort(entries,function(a,b) return a.name:lower() < b.name:lower() end)
    return result({contacts=entries})
  elseif req.action == "add" then
    if type(req.username) ~= "string" or #req.username > 128 then return fail("Enter a player name.") end
    local users = nk.users_get_username({req.username}) or {}
    if not users[1] or users[1].user_id == uid then return fail("Player not found.") end
    nk.storage_write({contact(uid,users[1].user_id)})
    return result({})
  elseif req.action == "remove" then
    if type(req.id) ~= "string" then return fail("Invalid contact.") end
    nk.storage_delete({{collection="stackem_contacts",key=req.id,user_id=uid}})
    return result({})
  elseif req.action == "run" then
    local current = req.scope == "high_rise"..suffix or req.scope == "stack_forge"..suffix or
      req.scope == "high_rise"..suffix.."_auto" or req.scope == "stack_forge"..suffix.."_auto"
    if (not current and req.scope ~= "infinite_rules2_v1" and req.scope ~= "infinite_rules2_v2" and req.scope ~= "infinite_rules2_v1_auto" and req.scope ~= "infinite_rules2_v2_auto") or type(req.id) ~= "string" then
      return fail("Invalid leaderboard entry.")
    end
    local objects = nk.storage_read({{collection="stackem_runs",key=req.scope,user_id=req.id}})
    local _, records = nk.leaderboard_records_list(req.scope,{req.id},1,"")
    if not objects[1] or not records or not records[1] or tonumber(records[1].score) ~= objects[1].value.score then
      return fail("This entry has no saved piece sequence.")
    end
    return result({code=objects[1].value.code})
  elseif req.action=="invite_party" or req.action=="cancel_invite" then
    return invite_party(uid,req)
  elseif req.action == "challenge" then
    if type(req.id) ~= "string" or not is_contact(uid,req.id) then return fail("Select a contact first.") end
    if type(req.code) ~= "string" or #req.code > 1000000 or not req.code:match("^STACKEM1:[%w%+/%=]+$") then
      return fail("Invalid challenge.")
    end
    local key = nk.uuid_v4()
    nk.storage_write({{collection="stackem_challenges",key=key,user_id=req.id,
      value={code=req.code},permission_read=0,permission_write=0}})
    nk.notification_send(req.id,"Friend challenge",{kind="challenge",key=key},100,uid,true)
    return result({})
  elseif req.action == "inbox" then
    local entries, cursor = {}, nil
    repeat
      local notifications, next_cursor = nk.notifications_list(uid,100,cursor)
      for _, n in ipairs(notifications or {}) do
        local content = notification_data(n)
        if (n.code==101 and content.kind=="party") or (n.code==100 and content.kind=="challenge") then
          table.insert(entries,{id=n.id,sender=n.sender_id or n.senderId,created=n.create_time or n.createTime,kind=content.kind})
        end
      end
      if not notifications or #notifications < 100 or next_cursor == cursor then break end
      cursor = next_cursor
    until not cursor or cursor == ""
    return list_invitations(uid,entries)
  elseif req.action == "accept" or req.action == "dismiss" then
    if type(req.id) ~= "string" then return fail("Invalid invite.") end
    if req.id:sub(1,6)=="party:" then
      return mailbox(uid,function(mail)
        local invite=mail[req.id]
        if not invite then return false,fail("Invitation expired or canceled.") end
        mail[req.id]=nil
        if req.action=="dismiss" then return true,result({}) end
        if not valid_invite(invite,uid) then return true,fail("The party is full or unavailable.") end
        return true,result({room=invite.room})
      end)
    end
    local notifications = nk.notifications_get_id({req.id},uid) or {}
    local n = notifications[1]
    if not n then return fail("Invite not found.") end
    local content = notification_data(n)
    if n.code == 101 and content.kind == "party" then
      if req.action == "accept" and not party_info(content.room,n.sender_id or n.senderId,uid) then
        return fail("The party is full or unavailable. You can dismiss this invite.")
      end
      nk.notifications_delete_id({req.id},uid)
      return result({room=req.action == "accept" and content.room or nil})
    end
    if n.code ~= 100 or content.kind ~= "challenge" then return fail("Invite not found.") end
    local key = content.key
    local code = nil
    if req.action == "accept" then
      local objects = nk.storage_read({{collection="stackem_challenges",key=key,user_id=uid}})
      if not objects[1] then return fail("Challenge is no longer available.") end
      code = objects[1].value.code
    end
    nk.notifications_delete_id({req.id},uid)
    nk.storage_delete({{collection="stackem_challenges",key=key,user_id=uid}})
    return result({code=code})
  end
  return fail("Unknown action.")
end

nk.register_rpc(social_rpc,"stackem_social")
return M
