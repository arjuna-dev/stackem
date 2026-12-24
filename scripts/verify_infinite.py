# /// script
# dependencies = ["lupa>=2.0"]
# ///
"""Exercise the real Nakama match callbacks without waiting for 20,002 network turns."""
import json
from pathlib import Path

from lupa.lua51 import LuaRuntime

root = Path(__file__).resolve().parents[1]
lua = LuaRuntime()
lua.globals().catalog = (root / "native_piece_catalog.gd").read_text()
lua.globals().groups = lua.table_from(json.loads((root / "architecture_groups.json").read_text()), recursive=True)
lua.globals().tiers = lua.table_from(json.loads((root / "infinite_pieces.json").read_text()), recursive=True)
lua.execute("""
-- Supply the assets and pass decoded messages directly to the Lua runtime.
local function noop() end
local function identity(v) return v end
now = 0
package.loaded.nakama = {
  time=function() return now end,
  file_read=function(path) return path == "catalog.txt" and catalog or path=="architecture_groups.json" and groups or tiers end,
  run_once=noop, register_rpc=noop, storage_delete=noop, leaderboard_record_write=noop,
  json_encode=identity, json_decode=identity
}
dispatcher = {broadcast_message=noop, match_label_update=noop}
""")
lua.globals().arena = lua.execute((root / "backend/modules/arena.lua").read_text())
lua.execute("""
local pose = {origin={0,20,0},quaternion={0,0,0,1}}
local sequence = {}
local function run(skip, final)
  local players = {{user_id="a",session_id="1"},{user_id="b",session_id="2"}}
  local s = arena.match_init({}, {mode="coop",code="TEST",host="a",capacity=2})
  s.seed = 1337
  for _,p in ipairs(players) do
    local _,ok = arena.match_join_attempt({},dispatcher,0,s,p,{name=p.user_id})
    assert(ok)
    arena.match_join({},dispatcher,0,s,{p})
  end
  local function send(p,data)
    data.revision = s.revision
    arena.match_loop({},dispatcher,1,s,{{op_code=1,sender=p,data=data}})
  end
  for _,p in ipairs(players) do send(p,{action="ready",ready=true}) end
  send(players[1],{action="start",generation={weights={0}}})
  assert(not s.starts_at)
  send(players[1],{action="start"})
  now = now+3000
  arena.match_loop({},dispatcher,1,s,{})
  assert(s.phase=="playing" and #s.order==2)
  assert(s.lock_left==1 and s.glue_left==1 and not s.glue_armed)
  local poses = {}
  for i=1,10001 do
    local p = players[2-i%2]
    local expected = s.order[2]
    if i == 1 then
      send(players[2],{action="power",power="glue"})
      assert(not s.glue_armed and s.glue_left==1)
    end
    if i == 2 then
      send(p,{action="power",power="lock",poses=poses})
      assert(s.lock_left==0 and s.tower[1].power_locked)
      send(p,{action="power",power="lock",poses=poses})
      assert(s.lock_left==0)
      send(p,{action="power",power="glue"})
      assert(s.glue_armed and s.glue_left==1)
    end
    send(p,{action="drop",pose=pose})
    if i == 2 then
      assert(s.glue_left==0 and s.active_glue)
      send(p,{action="power",power="glue"})
      assert(s.glue_left==0 and not s.glue_armed)
    end
    assert(s.pending)
    if i <= 40 then table.insert(poses,pose) end
    -- Feed opposite support histories to the two rooms.
    local support = skip and 0.2 or 1
    if skip then assert(expected==sequence[i]) else sequence[i]=expected end
    local height = i*100
    if i == 1337 and skip then height = 133800 end
    if i == 1338 and not skip then height = 133700 end
    if i == 9999 or i == 10000 then height = 999899 end
    if i == 10001 then height = final end
    local previous_band = -1
    if #s.tower > 0 then previous_band = s.tower[#s.tower].band or -1 end
    local band = (i-1)%5
    send(p,{action="settled",poses=poses,support=support,height=height,origin_y=math.floor(height/3200)*32,band=band})
    assert(s.count == i and s.best == height and #s.tower == math.min(i,40))
    if i == 2 then assert(s.tower[1].power_locked and s.tower[2].power_locked) end
    assert(s.tower[#s.tower].band == band and s.tower[#s.tower].previous_band == previous_band,"Band propagation")
    assert(s.elite == ((i >= 1337 and not skip) and 1337 or 0))
    if i < 10001 then
      assert(s.phase == "playing" and s.revision == i and s.order[1] == expected and s.order[2])
    end
  end
  assert(s.phase == "finished" and s.result:find(string.format("%.2f m",final/100),1,true))
  print("10001 turns passed",s.result)
end
run(false,999900)
run(true,1000007)
""")
