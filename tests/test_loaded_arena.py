import subprocess
import unittest
from pathlib import Path


class LoadedArenaTest(unittest.TestCase):
    def test_server_waits_for_each_session_and_preserves_party(self):
        program = """
from lupa.lua51 import LuaRuntime
from pathlib import Path
lua = LuaRuntime()
lua.execute('''
now=0
local nk={
  time=function() return now end,
  uuid_v4=function() return "12345678" end,
  json_encode=function(x) return x end,
  json_decode=function(x) return x end,
  file_read=function(path)
    if path=="mode_rules.json" then return {protocol=2,rules_version=1,modes={sky_race={seconds=60,powers={}},coop_stack_forge={powers={}}}} end
    if path=="catalog.txt" then return '"name":"cube"' end
    return {{pieces={"cube"}}}
  end,
  register_rpc=function(fn) rpc=fn end,
  storage_read=function() return saved and {saved} or {} end,
  storage_write=function(entries) saved={value=entries[1].value,version="1"} end,
  match_get=function() return {label=""} end,
  match_create=function(_,params) created=params return "public-game" end,
  users_get_id=function() return {} end,
  storage_delete=function() end,
  leaderboard_records_list=function() return {} end
}
package.loaded.nakama=nk
package.loaded.social={remember=function() end,avatar=function() return "gold" end}
''')
lua.globals().arena = lua.execute(Path('backend/modules/arena.lua').read_text())
lua.execute('''
local d={broadcast_message=function(_,msg) last=msg end, match_label_update=function() end}
local a={user_id="a",session_id="1"}
local b={user_id="b",session_id="2"}
local s=arena.match_init({}, {mode="height",host="a",capacity=2,code="12345678"})
local function act(p,action,epoch)
  arena.match_loop({},d,1,s,{{sender=p,op_code=1,data={action=action,ready=true,epoch=epoch}}})
end
for _,p in ipairs({a,b}) do
  local _,ok=arena.match_join_attempt({},d,1,s,p,{name=p.user_id})
  assert(ok)
  arena.match_join({},d,1,s,{p})
  act(p,"ready")
end
act(a,"start")
assert(last.phase=="loading" and last.order and last.epoch, "load arena before countdown")
saved={value={id="party-game"}}
assert(rpc({user_id="c"},{action="join",protocol=2,rules_version=1,code=s.code}).event=="error",
       "stale invitations must be rejected while the match is active")
saved=nil
local epoch=last.epoch
act(a,"loaded",epoch)
act(a,"loaded",epoch)
act(b,"loaded",epoch-1)
now=9000
arena.match_loop({},d,1,s,{})
assert(not s.starts_at and not s.deadline)
act(b,"loaded",epoch)
for n=3,1,-1 do
  assert(last.countdown==n and not s.deadline)
  now=now+1000
  arena.match_loop({},d,1,s,{})
end
assert(last.start and s.deadline==now+60000)
now=s.deadline
arena.match_loop({},d,1,s,{})
assert(s.phase=="finished")
act(a,"return")
assert(s.phase=="lobby" and #s.players==2 and not s.players[1].ready)
arena.match_leave({},d,1,s,{a})
assert(s.players[1].id=="b")
act(b,"queue")
arena.match_loop({},d,15,s,{})
assert(s.queued and not created)
act(b,"cancel")
assert(not s.queued and #saved.value.tickets==0)
act(b,"queue")
arena.match_loop({},d,30,s,{})
local other=arena.match_init({}, {mode="height",host="a",capacity=2,code="BBBBBBBB",queue_on_join=true})
arena.match_join_attempt({},d,1,other,a,{name="A"})
arena.match_join({},d,1,other,{a})
arena.match_loop({},d,15,other,{})
assert(created.capacity==2 and created.allowed.a and created.allowed.b)
arena.match_loop({},d,45,s,{})
assert(last.event=="travel" and s.away and last.match_id=="public-game")
act(b,"resume")
assert(s.phase=="lobby" and s.players[1].id=="b" and not s.away)
local c={user_id="c",session_id="3"}
local duo=arena.match_init({}, {mode="height",host="a",capacity=3,code="CCCCCCCC"})
for _,member in ipairs({a,c}) do
  arena.match_join_attempt({},d,1,duo,member,{})
  arena.match_join({},d,1,duo,{member})
end
s=duo
act(a,"queue")
assert(not s.queued)
act(c,"ready")
act(a,"queue")
assert(s.queued)
act(a,"start")
assert(s.phase=="lobby" and not s.starts_at,"a queued party cannot also start a private game")
arena.match_loop({},d,15,s,{})
assert(not arena.match_join_attempt({},d,1,s,b,{}).joining.b)
local solo=arena.match_init({}, {mode="height",host="b",capacity=3,code="DDDDDDDD",queue_on_join=true})
arena.match_join_attempt({},d,1,solo,b,{})
arena.match_join({},d,1,solo,{b})
arena.match_loop({},d,15,solo,{})
assert(created.capacity==3 and created.allowed.a and created.allowed.b and created.allowed.c)
arena.match_loop({},d,30,s,{})
act(a,"resume")
assert(#s.players==2 and s.players[1].id=="a" and s.players[2].id=="c")
act(a,"ready")
act(c,"ready")
act(a,"start")
act(a,"loaded",s.epoch)
arena.match_leave({},d,1,s,{c})
assert(s.phase=="lobby" and not s.starts_at and not s.players[1].ready)
local coop=arena.match_init({}, {mode="coop",host="a",capacity=2,code="EEEEEEEE"})
coop.players={{id="a",lives=1},{id="b",lives=1}}
coop.sessions={a="1",b="2"}
coop.phase,coop.turn,coop.revision,coop.pending="playing","a",4,false
s=coop
local p={origin={0,4,0},quaternion={0,0,0,1}}
coop.pending=true
last=nil
arena.match_loop({},d,1,s,{{sender=a,op_code=1,data={action="fall_frame",revision=4,poses={p}}}})
assert(last and last.event=="fall_frame" and #last.poses==1, "the active player's falling piece must be relayed")
last=nil
arena.match_loop({},d,1,s,{{sender=b,op_code=1,data={action="fall_frame",revision=4,poses={p}}}})
assert(not last, "spectators cannot send physics frames")
coop.pending=false
coop.tower={{pose=p}}
last=nil
arena.match_loop({},d,1,s,{{sender=a,op_code=1,data={action="tower_frame",revision=4,poses={p}}}})
assert(last and last.event=="tower_frame" and #last.poses==1, "moving placed pieces must reach spectators between drops")
last=nil
arena.match_loop({},d,1,s,{{sender=b,op_code=1,data={action="tower_frame",revision=4,poses={p}}}})
assert(not last, "spectators cannot send tower frames")
arena.match_loop({},d,1,s,{{sender=b,op_code=1,data={action="lost",revision=4}}})
assert(s.phase=="playing", "only the turn owner can report a loss")
arena.match_loop({},d,1,s,{{sender=a,op_code=1,data={action="lost",revision=4}}})
assert(s.phase=="finished", "a collapse between drops must finish the match")
''')
"""
        result = subprocess.run(["uv", "run", "--with", "lupa", "python", "-c", program],
                                cwd=Path(__file__).resolve().parents[1], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
