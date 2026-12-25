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

    def social(token, action, **fields):
        return rpc("stackem_social", {"action": action, **fields}, token)

    check("anonymous rpc is rejected", social("", "contacts").get("ok") is not True)
    check("unknown target is rejected", social(token_a, "add", username="ghost_" + secrets.token_hex(4)).get("ok") is False)
    check("self contact is rejected", social(token_a, "add", username=name_a).get("ok") is False)
    check("contact can be added", social(token_a, "add", username=name_b).get("ok") is True)
    contacts = social(token_a, "contacts").get("contacts", [])
    matches = [entry for entry in contacts if entry.get("name") == name_b]
    check("contact appears in list", len(matches) == 1, contacts)
    peer = matches[0]["id"]
    check("malformed code is rejected", social(token_a, "challenge", id=peer, code="not-a-code").get("ok") is False)
    check("oversized code is rejected", social(token_a, "challenge", id=peer, code=PREFIX + "x" * (MAX_CODE + 1)).get("ok") is not True)
    code = valid_code()
    sent = social(token_a, "challenge", id=peer, code=code)
    check("invite is delivered", sent.get("ok") is True, sent)
    inbox = social(token_b, "inbox")
    invites = inbox.get("invites", [])
    check("invite appears with sender name", len(invites) == 1 and invites[0].get("name") == name_a, inbox)
    invitation = invites[0]["id"]
    denied = social(token_a, "accept", id=invitation)
    check("another player cannot accept invite", denied.get("ok") is False, denied)
    accepted = social(token_b, "accept", id=invitation)
    check("accept returns exact sequence", accepted.get("ok") is True and accepted.get("code") == code, accepted)
    check("accepted invite is removed", not social(token_b, "inbox").get("invites"))
    sent = social(token_a, "challenge", id=peer, code=valid_code())
    check("second invite is delivered", sent.get("ok") is True, sent)
    inbox = social(token_b, "inbox")
    invites = inbox.get("invites", [])
    check("second invite appears", len(invites) == 1, inbox)
    dismissed = social(token_b, "dismiss", id=invites[0]["id"])
    check("decline removes the invite", dismissed.get("ok") is True, dismissed)
    check("inbox is empty after decline", not social(token_b, "inbox").get("invites"))
    print("Challenge invites passed")


if __name__ == "__main__":
    main()
