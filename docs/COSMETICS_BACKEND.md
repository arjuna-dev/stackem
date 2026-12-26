# Cosmetics backend and private provisioning

The normal Compose stack serves inventory and equipment with redemption closed. It needs no Developer identities or codes. No public configuration has been applied. Follow [the deployment plan](FOUNDATIONAL_DEPLOYMENT.md) and wait for explicit authorization before changing the public service or activating real codes.

## Account data and migration

- Nakama supplies the account UUID from the authenticated session. The three RPCs are `cosmetics_get`, `cosmetics_equip` with `category` and `id`, and `cosmetics_redeem` with `code`. Successful responses contain `ok`, `user_id`, `owned` and `equipped`. Failure responses contain `ok=false` and `error`. A caller cannot choose a different inventory by supplying a UUID.
- Starter avatars keep their original IDs. The existing `green` ID now draws Red Sphere. On first use the server reads the previous `stackem_profiles/avatar` selection. It maps `mint` to `green` and `pink` to `purple`. Private and unknown values fall back to Orange Cube. The first mutation saves the new inventory, leaving the original profile untouched. Older social avatar requests and multiplayer profiles use the same inventory.
- No new SQL schema or bulk migration is required. The system owns the `stackem_cosmetics` objects `inventory:<uuid>` and `redemptions`. Both permissions are zero. The server ignores player-owned rows, including any created before this module was installed. A request hook rejects client writes to the collection. Never import unverified player-owned grants. If a previous installation already issued real cosmetics under another schema, reconcile those verified grants and counts offline before enabling new codes.
- Each successful redemption writes the inventory and shared counters in one version-checked Nakama storage transaction. Failed conflicts retry with current data. Per-account rate limits count up to eight attempts in 60 seconds, including rejected codes and duplicates. The server records grants and the attempt limit with a shortened account hash. Keep request bodies, tokens and secrets out of logs.
- Back up the full database including system-owned objects. Account erasure work must account for the UUID-keyed inventory and shared claim records, since these are server-owned. Do not reset claim counts when rotating codes or disabling a campaign.

## Private operator procedure

1. Have each owner privately confirm the UUID of their existing signed-in Nakama account. An authorized operator should cross-check it against the matching existing account in the private Nakama console. A guest device account is valid. A display name or username is insufficient. Never request a token, password or device credential. Stop if either identity is uncertain.
2. Obtain Santiago's approved four mappings privately. Use the offline helper in an interactive terminal on a trusted host. Choose a new file inside an access-controlled directory outside all checkouts, exports, shared folders and web roots. For example, with an existing private directory, run `python3 scripts/provision_cosmetics.py "$HOME/.stackem-private/cosmetics.private.json"`. It takes no secrets on the command line, checks both IDs and asks for each code twice with echo disabled. It checks ID format and uniqueness. Verification of the actual account owners is an operator step.
3. The helper creates a mode 0600 file exclusively. It contains the two UUIDs and rules keyed by SHA-256 of the uppercase printable ASCII code. The helper rejects blank values, outer spaces, control characters, codes over 128 characters and case-insensitive duplicates. Keep this file private even though plaintext codes are absent. Use high-entropy codes. Restrict access to operators and the Nakama process.
4. Only after authorization, install the file through the server's private configuration process and set `STACKEM_COSMETICS_FILE` to its absolute path on that host. Add `-f compose.cosmetics.yml` after both existing Compose files on the existing `stackem-production` project. The optional override binds the file read-only at `/nakama/data/modules/cosmetics.private.json`. Check the existing image, modules, account settings, credentials, backup and staging results before replacing anything. Drain matches before recreating Nakama. A new mount requires recreation, so use `up -d --no-deps --force-recreate nakama` with the approved project and files. Preserve the database volume. Do not print full rendered Compose configuration or copy private files into this repository.
5. Verify health, existing guest and linked account access, the inventory RPC and public compatibility using authorized checks. Test writes and the actual code lifecycle only in isolation with synthetic inputs. Do not consume permanent production grants to test a deployment.

| Item | Eligible existing accounts | Global maximum | Maximum per account |
| --- | --- | ---: | ---: |
| Cosmic Obsidian | Santiago and Alejandro | 2 | 1 |
| Crimson Dodecahedron | Santiago | 1 | 1 |
| Cyber Black Icosahedron | Alejandro | 1 | 1 |
| Obsidian Spectrum | Santiago and Alejandro | 2 | 1 |

All four generated rules have permanent ownership and no expiration. The server enforces the item-specific account rules even for a bundle. Only the private configuration operator can change campaign settings. There is no player-accessible grant or administration RPC.

## Disabling, rotation and rollback

- A rule contains a stable `id`, an `items` list, positive integer `global_limit` and `account_limit`, and an explicit boolean `enabled`. Optional `expires_at` uses Unix seconds in UTC. A bundle requires eligibility for every reward. A claim with no new reward cannot consume another slot.
- Set `enabled` to false for the selected rule in a new private file to disable it. Preserve rule IDs and owner mappings when rotating hashes. The ledger enforces item caps across campaigns. Keep the previous protected file for rollback. Drain and recreate the service with the new mount to refresh all workers.
- To close all redemption, recreate the same service without the optional override. Owned items remain usable. To roll back the application, restore the previous module bundle and mount configuration together following [the rollback plan](FOUNDATIONAL_DEPLOYMENT.md). Keep the inventory and counters together. A release predating these RPCs will only see original profile rows. Reconcile later legacy avatar changes before re-enabling the newer inventory.

## Reproduce isolated checks

Run from the repository root with Docker Desktop, Python 3 and Node.js available.

```sh
python3 -m unittest tests/test_cosmetics_config.py -v
python3 scripts/test_cosmetics.py
python3 scripts/test_cosmetics.py --image 3.43.1
```

Each integration run uses its own randomly named Compose project, loopback port, temporary configuration, temporary credentials and PostgreSQL volume. It tests linked devices, guest and password accounts, legacy avatar migration, forged requests, private storage, disabled and expired codes, simultaneous claims, exact ledger totals, equipment, logging and restart persistence. It removes only its own project and volume. The second image check uses the local test configuration. It does not exercise live OAuth, public data or production infrastructure.
