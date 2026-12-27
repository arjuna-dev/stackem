// Invoked by test_cosmetics.py against its own disposable local Nakama.
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {readFile, writeFile} from "node:fs/promises";

const url = process.env.STACKEM_URL;
assert(/^http:\/\/127\.0\.0\.1:\d+$/.test(url));
const key = process.env.NAKAMA_SERVER_KEY || "stackem-local-server-key";
const starterIds = ["orange", "blue", "green", "purple", "gold", "default"];
const initial = {avatar: "orange", theme: "default", blocks: "default"};
const exclusiveIds = [
  "cosmic_obsidian", "crimson_dodecahedron", "cyber_black_icosahedron", "obsidian_spectrum",
];
const operation = process.argv[2];
const fixturePath = process.argv[3];

async function request(path, token, body, method) {
  const response = await fetch(url + path, {
    method: method ?? (body === undefined ? "GET" : "POST"),
    headers: {"Content-Type": "application/json", Authorization: token},
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(10000),
  });
  return {status: response.status, result: JSON.parse(await response.text() || "{}")};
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

async function emailAccount(credentials) {
  const auth = "Basic " + Buffer.from(key + ":").toString("base64");
  const signedIn = await request("/v2/account/authenticate/email?create=true", auth, credentials);
  assert.equal(signedIn.status, 200, "authenticate isolated password account");
  const authorization = "Bearer " + signedIn.result.token;
  const details = await request("/v2/account", authorization);
  assert.equal(details.status, 200);
  return {authorization, id: details.result.user.id};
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

const [theme, crimson, cyber, blocks] = exclusiveIds;

async function assertDeniedStorage(player) {
  for (const key of ["inventory", "inventory:" + player.id, "redemptions"]) {
    const collection = "stackem_cosmetics";
    const write = await request("/v2/storage", player.authorization, {objects: [{
      collection, key, value: JSON.stringify({grants: {[cyber]: true}}), permission_read: 2, permission_write: 1,
    }]}, "PUT");
    assert.ok(write.status >= 400 && write.status !== 405, "direct writes to inventory denied");
    const read = await request("/v2/storage", player.authorization, {object_ids: [
      {collection, key}, {collection, key, user_id: player.id},
    ]});
    assert.ok(read.status >= 400 || !read.result.objects?.length, "direct reads of inventory denied");
  }
}

if (operation === "--provision") {
  const player = await account();
  const anonymous = await request("/v2/rpc/cosmetics_get?unwrap=true", "", {});
  assert.ok(anonymous.status >= 400 || anonymous.result.ok === false, "anonymous inventory denied");
  assertInventory(await get(player), player, starterIds, initial);
  assertInventory(await get(player, {initial_avatar: crimson}), player, starterIds, initial);
  assertInventory(await get(player, {initial_avatar: "gold"}), player, starterIds, {...initial, avatar: "gold"});
  assertInventory(await get(await account(player.device), {initial_avatar: "blue"}), player, starterIds, {...initial, avatar: "gold"});
  assert.equal((await redeem(player, randomUUID())).error, "Redemption unavailable.");
  assert.equal((await equip(player, "theme", blocks)).ok, false);
  assert.equal((await equip(player, "avatar", crimson, {owned: exclusiveIds})).ok, false);
  // Verify both storage endpoints on an ordinary collection before testing private ones.
  const control = {collection: "fixture", key: "control"};
  const write = await request("/v2/storage", player.authorization,
    {objects: [{...control, value: JSON.stringify({value: true})}]}, "PUT");
  assert.equal(write.status, 200, "ordinary writes reach Nakama");
  const read = await request("/v2/storage", player.authorization,
    {object_ids: [{...control, user_id: player.id}]});
  assert.equal(read.result.objects.length, 1, "ordinary reads reach Nakama");
  await assertDeniedStorage(player);
  const profile = await rpc(player, "stackem_social", {action: "avatar", avatar: "green"});
  assert.equal(profile.ok, true);
  assert.equal(profile.avatar, "green");
  assertInventory(await get(await account(player.device)), player, starterIds, {...initial, avatar: "green"});
  const fixture = {};
  for (const role of ["santiago", "alejandro", "other"]) {
    const {device, id} = await account();
    fixture[role] = {device, id};
    if (role !== "other") {
      const credentials = {email: randomUUID() + "@example.invalid", password: randomUUID()};
      const result = await request("/v2/account/link/email", (await account(device)).authorization, credentials);
      assert.equal(result.status, 200);
      assert.equal((await emailAccount(credentials)).id, id);
    }
  }
  // A second linked device exercises the same authenticated Nakama account.
  const device = randomUUID();
  const link = await request("/v2/account/link/device", (await account(fixture.alejandro.device)).authorization, {id: device});
  assert.equal(link.status, 200);
  assert.equal((await account(device)).id, fixture.alejandro.id);
  fixture.secondDevice = device;
  fixture.credentials = {email: randomUUID() + "@example.invalid", password: randomUUID()};
  fixture.emailId = (await emailAccount(fixture.credentials)).id;
  await writeFile(fixturePath, JSON.stringify(fixture), {flag: "wx", mode: 0o600});
  console.log("PASS closed redemption, authorization, direct storage denial and linked devices");
} else {
  assert(["--configured", "--persist"].includes(operation));
  const fixture = JSON.parse(await readFile(fixturePath, "utf8"));
  const codes = fixture.codes;
  const s = await account(fixture.santiago.device);
  const a = await account(fixture.alejandro.device);
  const other = await account(fixture.other.device);
  const linked = await account(fixture.secondDevice);
  assert.equal(linked.id, a.id);
  const signedIn = await emailAccount(fixture.credentials);
  assert.equal(signedIn.id, fixture.emailId);
  assert.notEqual(signedIn.id, a.id);
  const authorized = [[s, crimson], [a, cyber]];
  if (operation === "--configured") {
    assertInventory(await get(s, {initial_avatar: "gold"}), s, starterIds, {...initial, avatar: "green"});
    assertInventory(await get(a), a, starterIds, {...initial, avatar: "purple"});
    assertInventory(await get(other, {user_id: s.id}), other, starterIds, initial);
    console.log("PASS legacy avatar migration and rejection of forged legacy grants");
    for (const [player, name] of [[s, "disabled"], [a, "expired"], [s, "invalid"]]) {
      const attempt = await redeem(player, codes[name], {user_id: a.id, items: exclusiveIds});
      assert.deepEqual(attempt, {ok: false, error: "Invalid redemption code."}, "reject " + name);
    }
    assert.equal((await redeem(other, codes.theme, {user_id: s.id, email: "fake@example.invalid"})).ok, false);
    assert.equal((await equip(signedIn, "avatar", cyber, {user_id: a.id})).ok, false);
    for (const id of exclusiveIds) {
      const category = id === blocks ? "blocks" : id === theme ? "theme" : "avatar";
      assert.equal((await equip(other, category, id, {user_id: a.id, owned: exclusiveIds})).ok, false);
    }
    assert.equal((await rpc(other, "stackem_social", {action: "avatar", avatar: cyber})).ok, false);
    assertInventory(await get(a), a, starterIds, {...initial, avatar: "purple"});
    assertInventory(await get(s), s, starterIds, {...initial, avatar: "green"});
    console.log("PASS invalid, disabled, expired, guest and forged requests");

    const entrants = [s, a];
    const outcomes = await Promise.all(entrants.map(player => redeem(player, codes.race)));
    assert.equal(outcomes.filter(x => x.ok).length, 1, "one global claim across concurrent accounts");
    const loser = entrants[outcomes.findIndex(x => !x.ok)];
    assert.equal((await get(loser)).owned.includes(theme), false, "rejected claim cannot partially grant");
    assert.equal((await redeem(loser, codes.theme.toLowerCase())).ok, true);
    const attempts = await Promise.all([redeem(a, codes.bundle.toUpperCase()), redeem(linked, codes.bundle.toLowerCase())]);
    assert.equal(attempts.filter(x => x.ok).length, 1, "one claim across simultaneous devices");
    assert.equal(attempts.find(x => !x.ok).error, "Code already redeemed.");
    assert.equal((await redeem(s, codes.santiago)).ok, true);
    assert.equal((await redeem(s, codes.blocks)).ok, true);
    assert.equal((await redeem(a, codes.alejandro)).error, "Code already redeemed.");
    assert.equal((await redeem(s, codes.santiago)).error, "Code already redeemed.");
    console.log("PASS atomic global and per-account limits, case folding, duplicate and multi-reward grants");

    for (const [player, avatar] of authorized) {
      assert.equal((await equip(player, "avatar", avatar === cyber ? crimson : cyber)).ok, false);
      const updates = await Promise.all([equip(player, "avatar", avatar),
        equip(player, "theme", theme), equip(player, "blocks", blocks)]);
      assert.ok(updates.every(update => update.ok), "concurrent equipment updates accepted");
      await assertDeniedStorage(player);
    }
    for (const name of ["theme", "santiago", "alejandro", "blocks"]) {
      assert.equal((await redeem(signedIn, codes[name])).ok, false, "item cap across campaigns");
    }
    for (let attempt = 0; attempt < 7; attempt++) {
      assert.equal((await redeem(other, randomUUID())).error, "Invalid redemption code.");
    }
    assert.equal((await redeem(await account(other.device), randomUUID())).error, "Too many attempts. Try again later.");
    console.log("PASS independent equipment and persistent rate limiting");
  } else {
    assert.equal((await redeem(linked, codes.bundle)).error, "Redemption unavailable.");
  }
  for (const [player, avatar] of authorized) {
    const session = player === a ? linked : await account(player.device);
    assertInventory(await get(session), player, [...starterIds, theme, avatar, blocks], {avatar, theme, blocks});
    assert.equal((await rpc(session, "stackem_social", {action: "profile"})).avatar, avatar);
  }
  assertInventory(await get(other), other, starterIds, initial);
  assertInventory(await get(signedIn, {user_id: a.id}), signedIn, starterIds, initial);
  console.log("PASS account isolation, linked devices and persistent profiles " + operation);
}
