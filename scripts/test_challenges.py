"""Exercise the challenge invite RPCs against a running test server."""
import base64
import json
import os
import secrets
import sys
from urllib.request import Request, build_opener, ProxyHandler
from urllib.error import HTTPError


SERVER = os.environ.get("STACKEM_URL", "http://127.0.0.1:7350")
SERVER_KEY = os.environ.get("STACKEM_SERVER_KEY") or os.environ.get("NAKAMA_SERVER_KEY", "defaultkey")
BASIC = "Basic " + base64.b64encode((SERVER_KEY + ":").encode()).decode()
PREFIX = "STACKEM1:"
MAX_CODE = 1000000


def call(path, body=None, token="", method="POST"):
    data = json.dumps(body or {}).encode()
    headers = {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "Authorization": BASIC if not token else "Bearer %s" % token,
    }
    request = Request(SERVER + path, data=data, headers=headers, method=method)
    opener = build_opener(ProxyHandler({}))
    try:
        with opener.open(request, timeout=10) as response:
            return json.loads(response.read().decode())
    except HTTPError as error:
        payload = error.read().decode()
        try:
            return json.loads(payload)
        except ValueError:
            return {"message": payload}


def authenticate(name):
    response = call(
        "/v2/account/authenticate/device?create=true&username=" + name,
        {"id": "challenge-test-" + name + "-" + secrets.token_hex(4)},
    )
    assert "token" in response, response
    return response["token"]


def rpc(name, payload, token):
    response = call("/v2/rpc/%s?unwrap=true" % name, payload, token)
    assert isinstance(response, dict), response
    return response


def check(label, ok, detail=""):
    if not ok:
        print("FAIL", label, detail)
        sys.exit(1)
    print("PASS", label)


def valid_code():
    # The client validates the payload on decode; the server only gates size.
    return PREFIX + secrets.token_hex(16)


def main():
    name_a = "challenger_a_" + secrets.token_hex(4)
    name_b = "challenger_b_" + secrets.token_hex(4)
    token_a = authenticate(name_a)
    token_b = authenticate(name_b)

    check("anonymous rpc is rejected", rpc("send_challenge", {}, "").get("ok") is False)

    missing = rpc("send_challenge", {"to_username": "ghost_" + secrets.token_hex(4), "code": valid_code(), "height": 100, "variant": 1}, token_a)
    check("unknown target is rejected", missing.get("ok") is False, missing)

    self_send = rpc("send_challenge", {"to_username": name_a, "code": valid_code(), "height": 100, "variant": 1}, token_a)
    check("self invite is rejected", self_send.get("ok") is False, self_send)

    bad = rpc("send_challenge", {"to_username": name_b, "code": "not-a-code", "height": 100, "variant": 1}, token_a)
    check("malformed code is rejected", bad.get("ok") is False, bad)

    huge = rpc("send_challenge", {"to_username": name_b, "code": PREFIX + "x" * (MAX_CODE + 1), "height": 100, "variant": 1}, token_a)
    check("oversized code is rejected", huge.get("ok") is False, huge)

    bad_height = rpc("send_challenge", {"to_username": name_b, "code": valid_code(), "height": 999901, "variant": 1}, token_a)
    check("out of range height is rejected", bad_height.get("ok") is False, bad_height)

    sent = rpc("send_challenge", {"to_username": name_b, "code": valid_code(), "height": 1234, "variant": 1}, token_a)
    check("invite is delivered", sent.get("ok") is True, sent)

    inbox = rpc("list_challenges", {}, token_b)
    invites = inbox.get("invites", [])
    match = [i for i in invites if i.get("name") == name_a and i.get("height") == 1234 and i.get("variant") == 1 and str(i.get("code", "")).startswith(PREFIX)]
    check("invite appears in the inbox", len(match) == 1, inbox)

    again = rpc("send_challenge", {"to_username": name_b, "code": valid_code(), "height": 2000, "variant": 2}, token_a)
    check("resending overwrites the old invite", again.get("ok") is True, again)
    inbox = rpc("list_challenges", {}, token_b)
    from_a = [i for i in inbox.get("invites", []) if i.get("name") == name_a]
    check("inbox keeps one invite per sender", len(from_a) == 1 and from_a[0].get("height") == 2000, inbox)

    removed = rpc("remove_challenge", {"from": from_a[0]["id"]}, token_b)
    check("decline removes the invite", removed.get("ok") is True, removed)
    inbox = rpc("list_challenges", {}, token_b)
    check("inbox is empty after decline", not [i for i in inbox.get("invites", []) if i.get("name") == name_a], inbox)

    print("Challenge invites passed")


if __name__ == "__main__":
    main()
