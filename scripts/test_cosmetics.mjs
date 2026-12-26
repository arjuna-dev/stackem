// Run against a disposable local Nakama only. The optional fixture authorizes one
// throwaway account against synthetic codes while the normal configuration is closed.
import assert from "node:assert/strict";
import {createHash, randomUUID} from "node:crypto";
import {readFile, writeFile} from "node:fs/promises";

const url = process.env.STACKEM_URL;
assert(/^http:\/\/127\.0\.0\.1:\d+$/.test(url));
const key = process.env.NAKAMA_SERVER_KEY || "stackem-local-server-key";
const starterIds = ["orange", "blue", "green", "purple", "gold", "default"];
const initial = {avatar: "orange", theme: "default", blocks: "default"};
const exclusiveIds = [
  "cosmic_obsidian", "crimson_dodecahedron", "cyber_black_icosahedron", "obsidian_spectrum",
];
const code = "stackem-isolated-only-cosmetics-fixture";
const hash = createHash("sha256").update(code).digest("hex");
const operation = process.argv[2];
const fixturePath = process.argv[3];

async function request(path, token, body) {
  const response = await fetch(url + path, {
    method: body === undefined ? "GET" : "POST",
    headers: {"Content-Type": "application/json", Authorization: token},
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(10000),
  });
  return {status: response.status, result: await response.json()};
}

async function account(device = randomUUID()) {
  const auth = "Basic " + Buffer.from(key + ":").toString("base64");
  const deviceAuth = await request("/v2/account/authenticate/device?create=true", auth, {id: device});
  assert.equal(deviceAuth.status, 200, "authenticate disposable device");
  const authorization = "Bearer " + deviceAuth.result.token;
  const details = await request("/v2/account", authorization);
  assert.equal(details.status, 200, "read authenticated account");
  return {device, authorization, id: details.result.user.id};
}

async function rpc(player, name, values = {}) {
  const response = await request("/v2/rpc/" + name + "?unwrap=true", player.authorization, values);
  assert.equal(response.status, 200, name + " responded");
  return response.result;
}

function get(player, values) {
  return rpc(player, "cosmetics_get", values);
}

function equip(player, category, id, values = {}) {
  return rpc(player, "cosmetics_equip", {category, id, ...values});
}

function redeem(player, input, values = {}) {
  return rpc(player, "cosmetics_redeem", {code: input, ...values});
}

function assertInventory(snapshot, player, items, equipped) {
  assert.equal(snapshot.ok, true);
  assert.equal(snapshot.user_id, player.id);
  assert.deepEqual([...snapshot.owned].sort(), [...items].sort());
  assert.deepEqual(snapshot.equipped, equipped);
  assert.deepEqual(Object.keys(snapshot).sort(), ["equipped", "ok", "owned", "user_id"]);
}

if (operation === "--provision") {
  const player = await account();
  await writeFile(fixturePath, player.device + "\n", {flag: "wx", mode: 0o600});
  console.log(JSON.stringify({[hash]: {items: exclusiveIds, accounts: [player.id]}}));
} else {
  const player = fixturePath ? await account((await readFile(fixturePath, "utf8")).trim()) : await account();
  const other = await account();
  const anonymous = await request("/v2/rpc/cosmetics_get?unwrap=true", "", {});
  assert.ok(anonymous.status >= 400 || anonymous.result.ok === false, "anonymous inventory denied");

  assertInventory(await get(player, {user_id: other.id}), player, starterIds, initial);
  assertInventory(await get(other), other, starterIds, initial);
  assert.equal((await equip(player, "theme", "obsidian_spectrum")).ok, false);
  assert.equal((await equip(player, "avatar", "crimson_dodecahedron", {owned: exclusiveIds})).ok, false);
  assert.equal((await redeem(other, code, {user_id: player.id, items: exclusiveIds})).ok, false);
  const write = await request("/v2/storage", player.authorization, {objects: [{
    collection: "stackem_cosmetics", key: "inventory",
    value: JSON.stringify({grants: exclusiveIds}), permission_read: 2, permission_write: 1,
  }]});
  assert.ok(write.status >= 400, "direct writes to inventory denied");
  const read = await request("/v2/storage", player.authorization, {object_ids: [{
    collection: "stackem_cosmetics", key: "inventory", user_id: player.id,
  }]});
  assert.ok(read.status >= 400 || !read.result.objects?.length, "direct reads of inventory denied");

  const profile = await rpc(player, "stackem_social", {action: "avatar", avatar: "green"});
  assert.equal(profile.ok, true);
  assert.equal(profile.avatar, "green");
  assert.equal((await get(player)).equipped.avatar, "green");
  assert.equal((await rpc(other, "stackem_social", {action: "avatar", avatar: "cyber_black_icosahedron"})).ok, false);

  if (operation === "--configured") {
    const invalid = await redeem(player, "invalid");
    assert.equal(invalid.ok, false);
    assert.equal(invalid.error, "Invalid redemption code.");
    const attempts = await Promise.all([redeem(player, code), redeem(player, code)]);
    assert.equal(attempts.filter(attempt => attempt.ok).length, 1, "one grant for concurrent redemption");
    assert.equal(attempts.find(attempt => !attempt.ok).error, "Code already redeemed.");
    const avatar = "cyber_black_icosahedron";
    const theme = "cosmic_obsidian";
    const blocks = "obsidian_spectrum";
    const updates = await Promise.all([
      equip(player, "avatar", avatar), equip(player, "theme", theme), equip(player, "blocks", blocks),
    ]);
    for (const update of updates) assert.equal(update.ok, true);
    const reconnected = await account(player.device);
    assertInventory(await get(reconnected), player, [...starterIds, ...exclusiveIds], {avatar, theme, blocks});
    const reauthenticatedProfile = await rpc(reconnected, "stackem_social", {action: "profile"});
    assert.equal(reauthenticatedProfile.avatar, avatar);
    assert.equal((await redeem(reconnected, code)).error, "Code already redeemed.");

    const rateLimited = [];
    for (let attempt = 0; attempt < 8; attempt++) rateLimited.push(await redeem(other, "invalid"));
    assert.ok(rateLimited.every(result => !result.ok));
    assert.ok(rateLimited.some(result => result.error === "Too many attempts. Try again later."));
    assertInventory(await get(other), other, starterIds, initial);
  } else {
    assert.equal((await redeem(player, code)).error, "Redemption unavailable.");
    assertInventory(await get(await account(player.device)), player, starterIds, {...initial, avatar: "green"});
  }
  console.log("Cosmetics inventory passed " + (operation === "--configured" ? "(configured redemption)" : "(closed redemption)"));
}
