import json
import subprocess
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def exercise_draws():
    from lupa.lua51 import LuaRuntime

    lua = LuaRuntime()
    table = lua.table_from
    files = {"catalog.txt": (ROOT / "native_piece_catalog.gd").read_text()}
    for name in ["mode_rules.json", "infinite_pieces.json", "architecture_groups.json"]:
        files[name] = table(json.loads((ROOT / name).read_text()), recursive=True)
    lua.globals().files = table(files)
    lua.execute("""
        package.loaded.social = {}
        package.loaded.nakama = {
            file_read=function(name) return files[name] end,
            json_decode=function(value) return value end,
            register_rpc=function() end
        }
    """)
    source = (ROOT / "backend/modules/arena.lua").read_text()
    lua.globals().next_piece = lua.execute(source.rsplit("return arena", 1)[0] + "return next_piece")
    lua.execute("""
        local function room(id, seed)
            return {mode="coop", mode_id=id, seed=seed, count=0, order={}, tower={}}
        end
        local recovery = {}
        for _,name in ipairs(files["infinite_pieces.json"][1].pieces) do recovery[name]=true end
        local wide = false
        for seed=1,100 do
            local s=room("coop_high_rise",seed)
            next_piece(s)
            assert(#s.recipes==1 and #s.order==1, "High Rise must draw only the current piece")
            local r=s.recipes[1]
            assert(r.id==1 and r.size==1 and r.band==2 and r.angle==0)
            assert(r.scale[1]==1 and r.scale[2]==1 and r.scale[3]==1)
            assert(s.order[1]=="native:"..r.shape)
            wide=wide or not recovery[r.shape]
            local b=r.basis
            assert(b[1][3]*b[1][3]+b[1][2]*b[1][2] <= 1.00001)
            local x=math.deg(math.acos(b[3][3]))
            local z=math.deg(math.acos(b[1][1]))
            assert(math.abs(b[3][1])<1e-7 and math.max(x,z)>=30 and math.max(x,z)<=57)
            assert(math.min(x,z)<0.001 or (math.min(x,z)>=12 and math.min(x,z)<=36))
            next_piece(s)
            assert(s.recipes[1]==r)
            s.tower={{recipe=r,piece=s.order[1]}}
            s.support,s.count=0,1
            next_piece(s)
            assert(s.recipes[1].id==2 and recovery[s.recipes[1].shape] and s.recipes[1].shape~=r.shape)
        end
        assert(wide, "Opening support should admit more than recovery slabs")
        local forge=room("coop_stack_forge",1234)
        next_piece(forge)
        local preview=forge.recipes[2]
        forge.count=1
        next_piece(forge)
        assert(#forge.recipes==2 and forge.recipes[1]==preview and forge.recipes[2].id==3)
    """)


class RiseDraw(unittest.TestCase):
    def test_shared_draws(self):
        subprocess.run(["uv", "run", "--with", "lupa", "python", __file__], cwd=ROOT, check=True)


if __name__ == "__main__":
    exercise_draws()
