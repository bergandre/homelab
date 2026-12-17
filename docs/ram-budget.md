# RAM budget

Host: 16384 MB. Reserved for kernel, page cache and spikes: 3000 MB.
**Ceiling for all services: 13000 MB.**

Update the "measured" column from `docker stats` / `systemctl status` after a
service has been running for at least 30 minutes under normal load. Estimates
are for planning only.

| Service | mem_limit | estimated | measured | notes |
|---|---|---|---|---|
| hourglass-bot | 256 MB | ~80 MB | | systemd `MemoryMax` |
| Vaultwarden | 256 MB | ~60 MB | | systemd `MemoryMax` |
| obsidian-sync (5 vaults) | 5 × 256 = 1280 MB | ~200 MB | | systemd `MemoryMax`, one `ob sync` per vault; ~40 MB each is a third-party figure from macOS |
| vault-cortex | 512 MB | ~100 MB | | container; 80-103 MB seen on the workstation over two small vaults, embeddings off |
| obsidian-mcp-ts | 128 MB | ~45 MB | | container; 43 MB seen on the workstation while logged out |
| mfp-mcp | 256 MB | ~55 MB | | container; 55 MB seen on the workstation, idle |
| mfp-mcp-auth | 128 MB | ~12 MB | | container; 11-12 MB seen on the workstation |
| mfp-mcp-ts | 128 MB | ~45 MB | | container; same image as obsidian-mcp-ts |
| minidlna | none | ~20 MB | | no `MemoryMax`, user's decision after an OOM kill at 128 MB on 2026-12-12 |
| **Total** | **2944 MB** + minidlna | **~617 MB** | | headroom vs ceiling: 10056 MB (by limits, minidlna unbounded) |

Known ways this grows:
- Semantic search in vault-cortex (`EMBEDDING_ENABLED=true`): upstream says a
  2 GiB instance handles it, 4 GiB adds headroom. Raise `--memory` first.

The corp-simulator stack (GitLab 5120 MB, runner, Keycloak, Postgres, Caddy,
Prometheus, Loki, Grafana, SonarQube) was dropped on 2026-12-06; its plan is in
this file's git history.
