"""Offline profile and party invitation contracts. Never connect to a live account."""
from pathlib import Path
import subprocess
import unittest


def exercise_social():
    from lupa.lua51 import LuaRuntime

    lua = LuaRuntime()
    lua.execute("""
      local profiles, mail = {}, {}
      local nk = {
        json_encode=function(data) return data end,
        json_decode=function(data) return data end,
        file_read=function() return {rules_version=1} end,
        register_rpc=function(fn,name) if name=="stackem_social" then rpc=fn end end,
        users_get_id=function() return {{user_id="a",username="Alex"}} end,
        storage_read=function(req)
          local key=req[1]
          if key.collection=="stackem_profiles" then return {profiles[key.user_id]} end
          if key.collection=="stackem_contacts" and key.user_id=="a" and key.key=="b" then return {{}} end
          if key.collection=="arena_codes" and key.key=="AB12CD34" then return {{value={id="match"}}} end
          return {}
        end,
        storage_write=function(rows)
          for _,row in ipairs(rows) do
            assert(row.collection=="stackem_profiles" and row.key=="avatar")
            assert(row.permission_read==0 and row.permission_write==0)
            profiles[row.user_id]=row
          end
        end,
        match_signal=function(id,signal)
          assert(id=="match" and signal=="invite:a")
          return active and "AB12CD34" or ""
        end,
        notification_send=function(uid,title,data,code,owner,persist)
          assert(uid=="b" and owner=="a" and persist)
          sends=(sends or 0)+1
          mail[uid]={id="inv01",sender_id=owner,content=data,code=code}
        end,
        notifications_list=function(uid) return {mail[uid]} end,
        notifications_get_id=function(ids,uid) return {mail[uid]} end,
        notifications_delete_id=function(ids,uid) mail[uid]=nil end
      }
      package.loaded.nakama=nk
    """)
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
      assert(not call("a","invite_party",{id="intruder",room="AB12CD34"}).ok)
      local request={id="b",room="AB12CD34"}
      assert(call("a","invite_party",request).ok,"invitation not sent")
      assert(call("a","invite_party",request).ok and sends==1,"repeated invitations to the same party must not create duplicates")
      local invite=call("b","inbox").invites[1]
      assert(invite.kind=="party" and invite.name=="Alex")
      assert(not call("a","accept",{id=invite.id}).ok)
      assert(call("b","accept",{id=invite.id}).room=="AB12CD34")
      assert(#call("b","inbox").invites==0)
      active=false
      assert(not call("a","invite_party",request).ok)
    """)


class PartySocial(unittest.TestCase):
    def test_avatar_and_party_invites(self):
        subprocess.run(["uv", "run", "--with", "lupa", "python", __file__],
                       cwd=Path(__file__).resolve().parents[1], check=True)


if __name__ == "__main__":
    exercise_social()
