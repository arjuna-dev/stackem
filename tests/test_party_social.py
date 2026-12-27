"""Offline profile and party invitation contracts. Never connect to a live account."""
from pathlib import Path
import subprocess
import unittest


def exercise_social():
    from lupa.lua51 import LuaRuntime

    lua = LuaRuntime()
    lua.execute("""
      local storage = {}
      now=10000
      local nk = {
        json_encode=function(data) return data end,
        json_decode=function(data) return data end,
        file_read=function() return {rules_version=1} end,
        time=function() return now end,
        register_req_before=function() end,
        register_rpc=function(fn,name) if name=="stackem_social" then rpc=fn end end,
        users_get_id=function() return {{user_id="a",username="Alex"}} end,
        storage_read=function(req)
          local key=req[1]
          if key.collection=="stackem_cosmetics" or key.collection=="stackem_party_invites" then
            return {storage[key.collection .. (key.user_id or "") .. key.key]}
          end
          if key.collection=="stackem_contacts" and key.user_id=="a" and key.key=="b" then return {{}} end
          if key.collection=="arena_codes" and key.key=="AB12CD34" then return {{value={id="match"}}} end
          return {}
        end,
        storage_write=function(rows)
          for _,row in ipairs(rows) do
            assert(row.collection=="stackem_cosmetics" or row.collection=="stackem_party_invites")
            assert(row.permission_read==0 and row.permission_write==0)
            local key=row.collection .. (row.user_id or "") .. row.key
            local previous=storage[key]
            assert(row.version==(previous and previous.version or "*"))
            row.version=tostring(now)
            storage[key]=row
          end
        end,
        match_signal=function(id,signal)
          assert(id=="match" and signal=="invite:a:b")
          return active and {room="AB12CD34", mode="coop", avatar="gold",
            size=1, capacity=3, generation=generation or 1} or ""
        end,
        notification_send=function(uid,title,data,code,owner,persist)
          assert(uid=="b" and owner=="a" and not persist)
          sends=(sends or 0)+1
        end,
        notifications_list=function(uid) return legacy and {legacy} or {} end,
        notifications_get_id=function(ids,uid) return legacy and ids[1]==legacy.id and {legacy} or {} end,
        notifications_delete_id=function(ids,uid) if legacy and ids[1]==legacy.id then legacy=nil end end
      }
      package.loaded.nakama=nk
    """)
    lua.globals().package.loaded.cosmetics = lua.execute(Path("backend/modules/cosmetics.lua").read_text())
    lua.execute(Path("backend/modules/social.lua").read_text())
    lua.execute("""
      local function call(id,action,props)
        props=props or {}
        props.action=action
        return rpc({user_id=id},props)
      end
      for _,color in ipairs({"orange","blue","green","purple","gold"}) do
        assert(call("a","avatar",{avatar=color}).ok,"profile rejected "..color)
        assert(call("a","profile").avatar==color)
        assert(call("b","profile").avatar=="orange")
      end
      assert(not call("a","avatar",{avatar="invalid"}).ok)
      assert(call("a","profile").avatar=="gold")
      active=true
      legacy={id="old-invite",code=101,sender_id="a",content={kind="party",room="AB12CD34"},create_time=1}
      local old=call("b","inbox").invites[1]
      assert(old and old.id=="old-invite" and legacy,"existing invite must remain visible and stored")
      assert(call("b","accept",{id="old-invite"}).room=="AB12CD34" and not legacy,"existing invitation must remain usable")
      assert(not call("a","invite_party",{id="intruder",room="AB12CD34"}).ok)
      local request={id="b",room="AB12CD34"}
      assert(call("a","invite_party",request).ok,"invitation not sent")
      local initial=call("b","inbox").invites[1]
      assert(initial.expires==310000 and initial.mode=="coop" and initial.avatar=="gold")
      assert(initial.capacity==3 and initial.size==1)
      now=309999
      assert(call("a","invite_party",request).ok and sends==1,"repeated invitations to the same party must not create duplicates")
      local invite=call("b","inbox").invites[1]
      assert(invite.kind=="party" and invite.name=="Alex" and invite.id==initial.id)
      assert(invite.expires==609999)
      now=609998
      assert(#call("b","inbox").invites==1)
      assert(not call("a","accept",{id=invite.id}).ok)
      assert(call("b","accept",{id=invite.id}).room=="AB12CD34")
      assert(#call("b","inbox").invites==0)
      assert(call("a","invite_party",request).ok)
      now=now+300000
      assert(not call("b","accept",{id=invite.id}).ok)
      assert(#call("b","inbox").invites==0)
      assert(call("a","invite_party",request).ok)
      assert(call("b","dismiss",{id=invite.id}).ok and #call("b","inbox").invites==0)
      assert(call("a","invite_party",request).ok and call("a","cancel_invite",request).ok)
      assert(#call("b","inbox").invites==0)
      assert(call("a","invite_party",request).ok)
      generation=2
      assert(#call("b","inbox").invites==0,"previous match invitations may not reappear")
      assert(call("a","invite_party",request).ok)
      active=false
      assert(not call("b","accept",{id=invite.id}).ok)
      assert(#call("b","inbox").invites==0)
      assert(not call("a","invite_party",request).ok)
    """)


class PartySocial(unittest.TestCase):
    def test_avatar_and_party_invites(self):
        subprocess.run(["uv", "run", "--with", "lupa", "python", __file__],
                       cwd=Path(__file__).resolve().parents[1], check=True)


if __name__ == "__main__":
    exercise_social()
