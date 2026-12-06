# 05 — MyFitnessPal MCP (food diary for Claude chat and phone)

Remote MCP server over the MyFitnessPal account. Three containers, all in
`modules/mfp-mcp.nix`:

- `mfp-mcp` — the MCP server (`mfp-mcp` from PyPI, unofficial: it drives the
  MyFitnessPal website with a browser session cookie). No login of its own.
  `--memory=256m`.
- `mfp-mcp-auth` — OAuth gateway in front of it (`mcp-auth-proxy`), one
  password. `--memory=128m`.
- `mfp-mcp-ts` — a tailnet node of its own that publishes the gateway with
  Tailscale Funnel. `--memory=128m`.

URL: `https://mfp-mcp.<tailnet>.ts.net/mcp`, **public** (exception recorded in
`CLAUDE.md`). All three share the Tailscale container's network namespace: the
gateway listens on `127.0.0.1:8000`, the server on `127.0.0.1:8484`; no port on
the host.

## First-time setup
1. Tailscale admin console, Settings, Keys: generate an auth key with the tag
   `tag:obsidian-mcp` (one-time). The tag is reused: it already has Funnel and
   is kept out of every tailnet rule (see `04-obsidian-mcp.md`, step 2).
2. `sops secrets/mfp-mcp.yaml`: put the key into `ts-env`.
3. Check, diff, deploy.
4. Copy the MyFitnessPal session from the workstation (made there by
   `uvx mfp-mcp auth`):
   ```sh
   scp ~/.config/myfitnesspal-mcp/cookies.json homelab:
   ssh homelab 'sudo install -D -o mfp-mcp -g mfp-mcp -m 600 cookies.json /srv/mfp-mcp/data/.config/myfitnesspal-mcp/cookies.json && rm cookies.json && sudo systemctl restart docker-mfp-mcp'
   ```
5. Claude, Settings, Connectors, Add custom connector: the URL above. On the
   login page paste `PASSWORD` from `auth-env`.

## Secrets
`secrets/mfp-mcp.yaml`, two keys, each an env file:

| Key | Content | Read by |
|---|---|---|
| `auth-env` | `PASSWORD=...` (64 hex chars, already generated) | `mfp-mcp-auth` |
| `ts-env` | `TS_AUTHKEY=tskey-auth-...` | `mfp-mcp-ts` |

The MyFitnessPal cookie is not in sops: the server rewrites it whenever
MyFitnessPal renews the session, so it lives in `/srv/mfp-mcp/data`.

## Verify
```sh
ssh homelab 'docker ps --format "{{.Names}} {{.Status}}" | grep mfp'
curl -i https://mfp-mcp.<tailnet>.ts.net/mcp -X POST -d '{}'   # 401 + WWW-Authenticate
ssh homelab 'docker exec mfp-mcp /data/bin/mfp-mcp auth --check'
```
Three containers `(healthy)`. In Claude: ask what was eaten today.

## Session expired
The session lasts 30 days from its last use. If the server reports it expired:
`uvx mfp-mcp auth` on the workstation, then step 4 again.

## Rotate
- `PASSWORD`: new value in `auth-env`, deploy, reconnect the connector.
- All issued tokens at once: `ssh homelab 'sudo rm -r /srv/mfp-mcp/auth/*'`,
  restart `docker-mfp-mcp-auth`.
- Tailscale: remove the `mfp-mcp` machine in the admin console, new key in
  `ts-env`, `ssh homelab 'sudo rm -r /srv/mfp-mcp/tailscale/*'`, deploy.

## Update
Bump `mfpVersion` / `authProxyVersion` / `uvVersion` / `tailscaleVersion` in the
module, deploy. The server is installed from PyPI into `/srv/mfp-mcp/data` at
container start; a new `mfpVersion` is fetched on the next start.

## Roll back / remove
Drop `./modules/mfp-mcp.nix` from `flake.nix` and deploy. What stays until
removed by hand: `/srv/mfp-mcp`, the three images, the `mfp-mcp` machine in the
Tailscale admin console.
