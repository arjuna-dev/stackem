// Exercise the actual Nakama notification representation and party membership.
const { BASE, A, B, ROOM, FRIEND } = process.env;
const ws = new WebSocket(BASE.replace("http", "ws") + "/ws?format=json&token=" + encodeURIComponent(A));
const joined = new Promise((resolve, reject) => {
  const timer = setTimeout(() => reject(Error("Party join timed out")), 12000);
  ws.onopen = () => ws.send(JSON.stringify({cid: "1", match_join: {match_id: ROOM}}));
  ws.onerror = () => reject(Error("Party socket failed"));
  ws.onmessage = e => {
    const packet = JSON.parse(e.data);
    if (!packet.match_data) return;
    const data = JSON.parse(Buffer.from(packet.match_data.data, "base64").toString());
    if (data.event === "joined") { clearTimeout(timer); resolve(data); }
  };
});
async function social(token, body) {
  const response = await fetch(BASE + "/v2/rpc/stackem_social?unwrap=true", {
    method: "POST", headers: {Authorization: "Bearer " + token, "Content-Type": "application/json"},
    body: JSON.stringify(body)
  });
  if (!response.ok) throw Error("Social RPC failed: " + response.status);
  return response.json();
}
try {
  const state = await joined;
  const request = {action: "invite_party", id: FRIEND, room: state.code};
  if (!(await social(A, request)).ok || !(await social(A, request)).ok) throw Error("Party invite failed");
  const inbox = (await social(B, {action: "inbox"})).invites;
  if (inbox.length !== 1 || !inbox[0].sender) throw Error("Duplicate invite or missing sender");
  const accepted = await social(B, {action: "accept", id: inbox[0].id});
  if (accepted.room !== state.code) throw Error("Invite accept failed: " + JSON.stringify(accepted));
  console.log("PASS: party invite deduplication and acceptance");
} finally { ws.close(); }
