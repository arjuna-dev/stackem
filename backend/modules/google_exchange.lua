local nk = require("nakama")
local CLIENT_ID = "211663738823-t7i9ov0ccickhi5qje41tio36btqq13l.apps.googleusercontent.com"

local function encode(value)
  return (value:gsub("([^%w%-%._~])", function(c) return string.format("%%%02X", string.byte(c)) end))
end

local function exchange(context, payload)
  if not context.user_id or not context.env or not context.env.GOOGLE_DESKTOP_SECRET or context.env.GOOGLE_DESKTOP_SECRET == "" then
    error("Google sign-in is unavailable")
  end
  local ok, data = pcall(nk.json_decode, payload)
  if not ok or type(data) ~= "table" or type(data.code) ~= "string" or #data.code < 1 or #data.code > 2048
      or type(data.verifier) ~= "string" or #data.verifier < 43 or #data.verifier > 128
      or not data.verifier:match("^[%w%-%._~]+$") or type(data.redirect) ~= "string"
      or not data.redirect:match("^http://127%.0%.0%.1:%d+/$") then
    error("Invalid Google sign-in request")
  end
  local fields = {
    grant_type="authorization_code", client_id=CLIENT_ID,
    client_secret=context.env.GOOGLE_DESKTOP_SECRET,
    code=data.code, code_verifier=data.verifier, redirect_uri=data.redirect,
  }
  local form = {}
  for key, value in pairs(fields) do form[#form + 1] = encode(key) .. "=" .. encode(value) end
  local success, status, _, body = pcall(nk.http_request, "https://oauth2.googleapis.com/token", "POST",
    { ["Content-Type"]="application/x-www-form-urlencoded" }, table.concat(form, "&"), 5000)
  if not success or status ~= 200 then error("Google sign-in could not be completed") end
  local parsed_ok, result = pcall(nk.json_decode, body)
  if not parsed_ok or type(result) ~= "table" or type(result.id_token) ~= "string" then
    error("Google sign-in could not be completed")
  end
  return nk.json_encode({id_token=result.id_token})
end

nk.register_rpc(exchange, "desktop_google_exchange")
