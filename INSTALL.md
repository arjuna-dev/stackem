# Play Stackem on two MacBooks

Both Macs must be on the same trusted home WiFi. One Mac runs the server and the game. The second Mac only needs the game. Keep the host awake with Docker Desktop running during the match.

## 1. Start the server on the host

1. Open [Docker Desktop for Mac](https://www.docker.com/products/docker-desktop/) and wait for it to start. This Mac already has Docker and Python 3. A new host needs both and a copy of this project.
2. Open Terminal in the project folder. On Alejandro's Mac, run the commands below.

```sh
cd ~/Documents/dev/stackem
python3 scripts/wifi.py
```

3. Wait for the address at the end. Copy the entire line including `http://` and `:7350`. For example, `http://192.168.1.252:7350`. Use the address printed this time. It can change when you reconnect. You can close Terminal.

The script creates a private `.env` with random passwords if missing. It leaves existing credentials and stored data alone. Only the game port is shared. Keep the project and `.env` on the host. Anyone on this network who can reach the port can contact the game server. Traffic uses plain HTTP. Use guests and avoid public WiFi.

## 2. Install the game on both Macs

1. On the host, open the project's `build` folder in Finder. AirDrop **Stackem.zip** to your brother. Use the same ZIP on both Macs.
2. On each Mac, double click the ZIP and drag **Stackem.app** to Applications. Open it.
3. This is a local build without Apple notarization. If macOS blocks it, verify the copy came from your host. In System Settings open Privacy & Security and use **Open Anyway** for Stackem if offered. Allow local network access when prompted.

Neither player needs the Godot editor. If the ZIP is missing on a fresh checkout, install Godot 4.8 with the matching macOS export template and run these commands from the project folder with Godot on your PATH.

```sh
mkdir -p build/wifi
godot --headless --export-release macOS build/wifi/Stackem.app
ditto -c -k --keepParent build/wifi/Stackem.app build/Stackem.zip
```

## 3. Connect and play

1. On both Macs select **Continue as guest** and open **Settings** from the main menu.
2. Run each isolated client from Terminal with `STACKEM_URL=http://HOST:7350 /Applications/Godot.app/Contents/MacOS/Godot --path .`. Substitute the address printed above and use separate guest identities. Normal launches ignore saved addresses.
3. Open **Multiplayer** on both Macs. Choose **Infinite together** for a shared tower.
4. One player selects **Create room** and reads out the eight character code. The other enters it and selects **Join room**.
5. Both players select **Ready**. Once both names show ready, the room creator selects **Start match**. Take turns placing pieces.

## 4. Finish or play again

Leave the room first. Docker can keep sharing the port after the game closes. To end sharing and keep the server available only on the host, run this in the project folder.

```sh
python3 scripts/wifi.py --local
```

To stop both services entirely, run `docker compose stop`. To host again, repeat step 1. Switching network modes restarts Nakama and ends active rooms. Accounts remain in PostgreSQL.

## If you cannot connect

* On the second Mac, open the printed address with `/healthcheck` added in Safari. A working server returns `{}`. The address `127.0.0.1` always means the Mac in front of you.
* If only the host connects, check both Macs are on the same home network. Guest networks may block connections between devices. Check local network permission for Stackem and incoming connections for Docker Desktop on the host.
* If Safari works but the game fails, check the game address has no `/healthcheck` suffix. For developers, `STACKEM_URL` selects an isolated endpoint for the current process.
* If automatic detection fails, find the host's IPv4 address in System Settings under WiFi and Details. Run `python3 scripts/wifi.py --ip 192.168.1.252` with your current private address.
* If both tests pass but joining fails, confirm the same address and game version on both Macs and create a new room. The health check tests HTTP. Joining a room also tests the live socket.

### Google desktop sign-in and leaderboards

The desktop flow opens the system browser and returns through a local
loopback connection. Exported builds use the configured public server to
exchange the Google authorization code. For local development, set
`STACKEM_URL` to the hosted server, or provide `STACKEM_GOOGLE_DESKTOP_SECRET`
to use the direct Google exchange with a local server. Nakama's production
configuration restricts Google tokens to the configured client IDs.

Deploy the updated Lua modules and restart Nakama to create the new
leaderboards. Personal score history is stored in `user://arena.cfg`.
Friends rankings use accepted Nakama friendships. Infinite scores are
submitted by the client and can be modified by a dishonest client.
Google sign-in is configured for desktop and web. Mobile builds still need
their platform sign-in integrations.

See [Google desktop OAuth](https://developers.google.com/identity/protocols/oauth2/native-app)
and [Nakama Google configuration](https://heroiclabs.com/docs/nakama/getting-started/configuration/).

### Hosted Stack'em server

The production stack is in `/opt/stackem` on the Netcup VPS. It has its own
PostgreSQL volume and Nakama process, separate from Faceoff. The public API is
`https://v2202609416975518577.goodsrv.de`; the desktop client uses this address
by default in exported builds. Editor runs also use the hosted server unless STACKEM_URL is explicitly set.
The Nakama console and database are not published to the internet.

When checking or updating this deployment, use its existing Compose project
name and both configuration files. For example:

```sh
cd /opt/stackem
docker compose -p stackem-production -f docker-compose.yml -f docker-compose.production.yml ps
```

Omitting `-p stackem-production` selects a different project and can create
a second set of containers if used with `up`.

The Faceoff Caddy proxy also serves Stack'em. Its container is connected to both
the Faceoff network and `stackem-production_default`, and its routes use the
full container names so that each Nakama instance resolves its own database.
The server's Faceoff Compose configuration declares the Stack'em network as an
external network for Caddy, so that connection is restored on recreation. Keep
that declaration when updating Faceoff's Compose file, and check both public
`/healthcheck` endpoints after proxy changes.

The live server previously used locally modified versions of
`backend/modules/arena.lua` and `backend/modules/leaderboards.lua`. Compare
the deployed modules with the intended versions before updating the server
to avoid losing multiplayer or leaderboard changes.

To deploy an approved server change from the repository, first run the full
local gameplay checks and compare each changed file with its deployed copy.
Preserve any server-only changes. For example, for the arena module and its
rules file:

```sh
python3 scripts/dev_console.py --full
ssh root@v2202609416975518577.goodsrv.de 'cat /opt/stackem/backend/modules/arena.lua' > /tmp/stackem-deployed-arena.lua
ssh root@v2202609416975518577.goodsrv.de 'cat /opt/stackem/mode_rules.json' > /tmp/stackem-deployed-rules.json
diff -u /tmp/stackem-deployed-arena.lua backend/modules/arena.lua
diff -u /tmp/stackem-deployed-rules.json mode_rules.json
```

Review the differences before proceeding. Copy only the intended files to
staging names, back up the existing files on the server, then install the
staged files and restart Nakama. Restarting ends active matches. Adjust the
file list for the change being deployed and do not replace configuration or
secrets.

```sh
scp backend/modules/arena.lua root@v2202609416975518577.goodsrv.de:/tmp/stackem-arena.lua
scp mode_rules.json root@v2202609416975518577.goodsrv.de:/tmp/stackem-rules.json
ssh root@v2202609416975518577.goodsrv.de
cd /opt/stackem
backup_dir="/opt/stackem/backups/modules-$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$backup_dir"
cp backend/modules/arena.lua mode_rules.json "$backup_dir/"
cat /tmp/stackem-arena.lua > backend/modules/arena.lua
cat /tmp/stackem-rules.json > mode_rules.json
docker compose -p stackem-production -f docker-compose.yml -f docker-compose.production.yml restart nakama
docker compose -p stackem-production -f docker-compose.yml -f docker-compose.production.yml ps
exit
curl --fail https://v2202609416975518577.goodsrv.de/healthcheck
```

If health checks fail, restore the files from that backup directory and
restart Nakama with the same Compose command. Verify the intended changes on
a disposable test server before updating production.

The server stores the Google desktop OAuth secret in `/opt/stackem/.env` and
exchanges sign-in codes in Nakama. Do not copy that file into a build or Git.
Google's OAuth app is in production. The public privacy policy is served at
`https://v2202609416975518577.goodsrv.de/privacy`; its source is
`public/privacy.html`. Update the Stack'em route in the shared Caddyfile when
changing that page, validate the Caddy configuration, and check both services.
Daily PostgreSQL backups are enabled with `stackem-backup.timer`. The script
`deploy/stackem/backup.sh` verifies each archive can be listed, keeps daily
archives for at least 30 days, and stores them in `/opt/stackem/backups` with
root-only access. Check `systemctl status stackem-backup.timer` and
`systemctl status stackem-backup.service` on the server. These backups are on
the same server and do not protect against loss of the server itself.

The snapshot `/opt/stackem/backups/pre-nakama-3.43.dump` was made before the
Nakama upgrade; it is not an automatic backup schedule.
