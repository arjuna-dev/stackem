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
lua.globals().tiers = lua.table_from(json.loads((root / "infinite_pieces.json").read_text()), recursive=True)
lua.execute("""
-- Supply the assets and pass decoded messages directly to the Lua runtime.
local function noop() end
local function identity(v) return v end
package.loaded.nakama = {
  file_read=function(path) return path == "catalog.txt" and catalog or tiers end,
  run_once=noop, register_rpc=noop, storage_delete=noop,
  json_encode=identity, json_decode=identity
}
dispatcher = {broadcast_message=noop, match_label_update=noop}
""")
lua.globals().arena = lua.execute((root / "backend/modules/arena.lua").read_text())
lua.execute("""
local pose = {origin={0,20,0},quaternion={0,0,0,1}}
local function run(skip, final)
  local players = {{user_id="a",session_id="1"},{user_id="b",session_id="2"}}
  local s = arena.match_init({}, {mode="coop",code="TEST",host="a"})
  for _,p in ipairs(players) do
    local _,ok = arena.match_join_attempt({},dispatcher,0,s,p,{name=p.user_id})
    assert(ok)
    arena.match_join({},dispatcher,0,s,{p})
  end
  local function send(p,data)
    data.revision = s.revision
    arena.match_loop({},dispatcher,1,s,{{op_code=1,sender=p,data=data}})
  end
  send(players[1],{action="start"})
  local poses = {}
  for i=1,10001 do
    local p = players[2-i%2]
    send(p,{action="drop",pose=pose})
    assert(s.pending)
    if i <= 40 then table.insert(poses,pose) end
    local support = (i <= 500 or i%3 == 0) and 0.2 or 1
    local height = i*100
    if i == 1337 and skip then height = 133800 end
    if i == 1338 and not skip then height = 133700 end
    if i == 9999 or i == 10000 then height = 999899 end
    if i == 10001 then height = final end
    send(p,{action="settled",poses=poses,support=support,height=height,origin_y=math.floor(height/3200)*32})
    assert(s.count == i and s.best == height and #s.tower == math.min(i,40))
    assert(s.elite == ((i >= 1337 and not skip) and 1337 or 0))
    if i < 10001 then
      assert(s.phase == "playing" and s.revision == i and s.order[1] ~= s.tower[#s.tower].piece)
      if support < 0.48 then
        local valid = false
        for _,piece in ipairs(tiers[1].pieces) do
          if s.order[1] == "native:" .. piece then valid = true end
        end
        assert(valid)
      end
    end
  end
  assert(s.phase == "finished" and s.result:find(string.format("%.2f m",final/100),1,true))
  print("10001 turns passed",s.result)
end
run(false,999900)
run(true,1000007)
""")
