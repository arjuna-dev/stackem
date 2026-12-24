import os
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class GoogleExchangeTest(unittest.TestCase):
    def test_exchange_uses_fixed_google_endpoint_and_rejects_other_redirects(self):
        program = r'''
from pathlib import Path
from lupa.lua51 import LuaRuntime
lua = LuaRuntime()
lua.execute("""
local nk = {}
nk.register_rpc = function(fn, name) assert(name == 'desktop_google_exchange'); exchange = fn end
nk.json_decode = function(value) if type(value) == 'table' then return value end; return {id_token='google-id'} end
nk.json_encode = function(value) return value end
nk.http_request = function(url, method, headers, body)
  assert(url == 'https://oauth2.googleapis.com/token' and method == 'POST')
  assert(string.find(body, 'client_secret=test%-secret'))
  return 200, {}, 'response'
end
package.loaded.nakama = nk
""")
lua.execute(Path('backend/modules/google_exchange.lua').read_text())
lua.execute("""
local ctx = {user_id='user', env={GOOGLE_DESKTOP_SECRET='test-secret'}}
local payload = {code='code', verifier=string.rep('x',43), redirect='http://127.0.0.1:1234/'}
assert(exchange(ctx, payload).id_token == 'google-id')
payload.redirect='https://attacker.invalid/'
assert(not pcall(exchange, ctx, payload))
assert(not pcall(exchange, {}, payload))
""")
'''
        result = subprocess.run(["uv", "run", "--with", "lupa", "python", "-c", program],
                                cwd=ROOT, env=os.environ.copy(), capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

