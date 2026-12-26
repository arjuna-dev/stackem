import subprocess
import unittest
from pathlib import Path


class ForgeUndoServerTest(unittest.TestCase):
    def test_team_shares_three_undos(self):
        program = r'''
from pathlib import Path
from lupa.lua51 import LuaRuntime
lua = LuaRuntime()
lua.execute("""
package.loaded.nakama={
  file_read=function(path)
    if path=='mode_rules.json' then return {protocol=2,rules_version=1,modes={coop_stack_forge={powers={'glue','lock','undo'}}}} end
    if path=='catalog.txt' then return '"name":"Cube"' end
    return {{pieces={'Cube'}}}
  end,
  json_decode=function(x) return x end, json_encode=function(x) return x end,
  time=function() return 0 end, register_rpc=function() end
}
package.loaded.social={remember=function() end}
""")
lua.globals().arena=lua.execute(Path('backend/modules/arena.lua').read_text())
lua.execute("""
local d={broadcast_message=function(_,m) last=m end,match_label_update=function() end}
local players={{user_id='a',session_id='1'},{user_id='b',session_id='2'}}
local s=arena.match_init({}, {mode='coop',host='a',capacity=2,code='TEST'})
s.players={{id='a',lives=1},{id='b',lives=1}}
s.sessions={a='1',b='2'}
s.phase,s.turn,s.revision='playing','a',0
s.order={'native:Cube','native:Cube'}
s.recipes={{shape='Cube',band=2},{shape='Cube',band=2}}
s.draw_count,s.draw_state=0,123
local pose={origin={0,2,0},quaternion={0,0,0,1}}
local function send(p,action)
  action.revision=s.revision
  arena.match_loop({},d,1,s,{{sender=p,op_code=1,data=action}})
end
assert(s.undo_left==3)
for i=1,3 do
  local owner=players[1+(i-1)%2]
  local next_owner=players[1+i%2]
  s.turn=owner.user_id
  send(owner,{action='drop',pose=pose,tower_poses={}})
  assert(s.pending and s.undo_checkpoint)
  s.pending=false
  s.count=1
  s.tower={{piece='native:Cube',recipe=s.recipes[1],pose=pose,band=2}}
  s.order={'native:Cube','native:Cube'}
  s.turn=next_owner.user_id
  send(next_owner,{action='power',power='undo'})
  assert(s.count==0 and #s.tower==0 and s.undo_left==3-i)
  assert(last.undo and last.powers.undo_left==3-i and not last.powers.undo_ready)
  send(next_owner,{action='power',power='undo'})
  assert(s.undo_left==3-i)
end
""")
'''
        result = subprocess.run(["uv", "run", "--with", "lupa", "python", "-c", program],
                                cwd=Path(__file__).resolve().parents[1], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
