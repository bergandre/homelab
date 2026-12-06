# 04 — Obsidian MCP (vaults for Claude chat and phone)

Remote MCP server over the Obsidian vaults. Three parts, all in
`modules/obsidian-mcp.nix`:

- `obsidian-sync-<vault>` — systemd, one per vault. The official headless
  Obsidian Sync client (`ob sync --continuous`) keeps `/srv/obsidian/vaults/<vault>`
  current in both directions. `MemoryMax=256M` each.
- `vault-cortex` — container, the MCP server (Vault Cortex) over all vaults at
  once, so a note is `tech/homelab/vaultwarden.md`. `--memory=512m`.
- `obsidian-mcp-ts` — container, a tailnet node of its own that publishes the
  server with Tailscale Funnel. `--memory=128m`.

URL: `https://obsidian-mcp.<tailnet>.ts.net/mcp`, **public**. This is the only
service on the host reachable from the internet (exception recorded in
`CLAUDE.md`). TLS ends in the `obsidian-mcp-ts` container; the server sits in
that container's network namespace on `127.0.0.1:8000` and publishes no port on
the host. Access needs OAuth, approved with `MCP_AUTH_TOKEN`.

Vaults: `tech`, `supernova-reborn` (without `info/`), `glava7`, `gaming`,
`languages`. A vault not listed in `vaults` in the module does not exist on the
box.

## First-time setup
1. Tailscale admin console, DNS page: MagicDNS and HTTPS Certificates on. Put
   the tailnet name into `tailnet` in `modules/obsidian-mcp.nix`.
2. Admin console, Access controls: add the tag and allow Funnel for it.
   ```json
   "tagOwners": { "tag:obsidian-mcp": ["autogroup:admin"] },
   "nodeAttrs": [ { "target": ["tag:obsidian-mcp"], "attr": ["funnel"] } ]
   ```
   The node is internet-facing, so it must not be able to reach the rest of
   the tailnet, and nothing needs to reach it over the tailnet (Funnel needs
   no grant). With the default allow-all rule it can open `homelab:443`
   (Vaultwarden) and `homelab:22`, and any tailnet device can talk to the MCP
   server in plain HTTP on `obsidian-mcp:8000`, past the proxy. Replace the
   allow-all rule with one that leaves the tag out, for example
   ```json
   "grants": [ { "src": ["autogroup:member"], "dst": ["autogroup:member"], "ip": ["*"] } ]
   ```
   and check in the console's policy preview that `tag:obsidian-mcp` cannot
   reach `homelab`. (Not tested against the live policy; `homelab` itself must
   stay reachable from your devices, tagged or not.)
3. Admin console, Settings, Keys: generate an auth key with the tag
   `tag:obsidian-mcp` (one-time use is enough; a tagged node has no key expiry).
4. Obsidian Sync token, on the workstation:
   ```sh
   nix shell --impure github:NixOS/nixpkgs/nixos-unstable#obsidian-headless -c ob login
   cat ~/.config/obsidian-headless/auth_token
   ```
   (`NIXPKGS_ALLOW_UNFREE=1` in front; the package is unfree.) `ob sync-list-remote`
   in the same shell prints the remote vault names; make `remote` in the
   module's `vaults` match them.
5. Fill the secrets: `sops secrets/obsidian-mcp.yaml` (see Secrets).
6. Check, diff, deploy. The first sync downloads about 700 MB.
7. Claude, Settings, Connectors, Add custom connector: the URL above. On the
   approval page paste `MCP_AUTH_TOKEN`. The connector then also appears in the
   phone app.

## Secrets
`secrets/obsidian-mcp.yaml`, three keys, each an env file:

| Key | Content | Read by |
|---|---|---|
| `sync-env` | `OBSIDIAN_AUTH_TOKEN=...`; for an end-to-end encrypted vault also `E2EE_<folder>=<password>` with `-` written as `_`, e.g. `E2EE_supernova_reborn=...` | `obsidian-sync-*` |
| `mcp-env` | `MCP_AUTH_TOKEN=...` (64 hex chars, already generated) | `vault-cortex` |
| `ts-env` | `TS_AUTHKEY=tskey-auth-...` | `obsidian-mcp-ts` |

The file is committed with `CHANGEME` in `sync-env` and `ts-env`: the units
fail until both are real.

`E2EE_<folder>` is passed to `ob sync-setup --password` once, on the first
start of that vault; the CLI has no other way to take it. After that the key
lives in `/var/lib/obsidian-sync/obsidian-headless/sync/<id>/config.json`.

## Verify
```sh
ssh homelab 'systemctl status "obsidian-sync-*" --no-pager | grep -E "●|Active"'
ssh homelab 'docker ps --format "{{.Names}} {{.Status}}"'
ssh homelab 'sudo ls /srv/obsidian/vaults /srv/obsidian/vaults/supernova-reborn'
ssh homelab 'docker exec obsidian-mcp-ts tailscale funnel status'
```
Both containers `(healthy)`, five vault folders, no `info` in `supernova-reborn`.

From outside the tailnet (phone on mobile data, or Tailscale off):
```sh
curl -i https://obsidian-mcp.<tailnet>.ts.net/mcp -X POST -d '{}'   # 401 + WWW-Authenticate
curl -m 5 https://homelab.<tailnet>.ts.net/                           # must NOT answer
```
In Claude: read a note, write a test note, see it arrive on the PC. Delete it
through Claude and check it lands in `/srv/obsidian/vaults/.trash`.

Sidecar restart must bring the server back with it:
```sh
ssh homelab 'docker kill obsidian-mcp-ts'; sleep 40
curl https://obsidian-mcp.<tailnet>.ts.net/healthz   # {"ok":true}
```

## Rotate
- `MCP_AUTH_TOKEN`: new value in `mcp-env`, deploy. It also signs the OAuth
  tokens, so every client has to reconnect.
- Obsidian token: `ob login` again, new value in `sync-env`, deploy.
- Tailscale: remove the `obsidian-mcp` machine in the admin console, new key in
  `ts-env`, `ssh homelab 'sudo rm -r /srv/obsidian/tailscale/*'`, deploy.

## Update
Bump `cortexVersion` / `tailscaleVersion` in the module, read the release
notes, deploy. The `ob` client follows `nixpkgs-unstable` in `flake.lock`
(`nix flake update nixpkgs-unstable`).

## Backup
None needed for the vaults: Obsidian Sync is the source of truth and keeps
version history. Notes deleted through MCP sit in `/srv/obsidian/vaults/.trash`
for 30 days. `/srv/obsidian/data` is an index plus OAuth state; losing it means
a reindex and reconnecting the connector.

## Roll back / remove
Drop `./modules/obsidian-mcp.nix` from `flake.nix` and deploy: the public
address disappears with the container. What stays, until removed by hand:
`/srv/obsidian` (vault copies, state), `/var/lib/obsidian-sync`, the two
images, the `obsidian-mcp` machine in the Tailscale admin console and the
`homelab` device in Obsidian Sync.

## Leftovers of the dropped simulator
`modules/gitlab.nix` is gone; the deploy stops the `gitlab` container. Its
data and image stay on disk (about 0.9 GB + 5.8 GB) until deleted:
```sh
ssh homelab 'sudo rm -r /srv/gitlab /backup/gitlab && docker rmi gitlab/gitlab-ce:18.2.1-ce.0'
```
