# RAM budget

Host: 16384 MB. Reserved for kernel, page cache and spikes: 3000 MB.
**Ceiling for all containers: 13000 MB.**

Update the "measured" column from `docker stats` after a service has been running
for at least 30 minutes under normal load. Estimates are for planning only.

| Service | mem_limit | estimated | measured | notes |
|---|---|---|---|---|
| GitLab CE | 5120 MB | ~4300 MB | ~3000 MB (fresh start, not yet 30 min) | container |
| hourglass-bot | 256 MB | ~80 MB | | systemd `MemoryMax`, not a container; personal, not part of the simulator |
| Vaultwarden | 256 MB | ~60 MB | | systemd `MemoryMax`, not a container; personal, not part of the simulator |
| **Total** | **5632 MB** | **~4440 MB** | | headroom vs ceiling: 7368 MB (by limits) |

## Phase 1 plan (GitLab-centered, 16 GB)

| Service | mem_limit | estimate | notes |
|---|---|---|---|
| GitLab CE | 5120 MB | ~4300 MB | ONLY with memory tunings in gitlab.rb (see role) |
| gitlab-runner | 1536 MB | varies | CI jobs run inside this limit; one job at a time |
| Keycloak | 1024 MB | ~700 MB | needs KC heap capped at 640m |
| Postgres (Keycloak etc.) | 512 MB | ~250 MB | GitLab uses its own bundled Postgres |
| Caddy | 128 MB | ~40 MB | |
| Prometheus | 512 MB | ~300 MB | GitLab's embedded monitoring disabled |
| Loki | 384 MB | ~200 MB | |
| Grafana | 256 MB | ~150 MB | |
| **Total** | **9472 MB** | **~5940 MB** | headroom vs ceiling: ~3.5 GB |

Reserved for later (fits after the above is measured, tight):
- SonarQube CE: 2048 MB limit, `-Xmx1g`

Not on this host at all (decision in CLAUDE.md):
- Issue tracker = Jira Cloud Free (SaaS, 0 MB here). Plane is the fallback only.
- Wiki = Confluence Cloud Free, same Atlassian site as Jira (SaaS, 0 MB here).
  GitLab wiki only for code-adjacent docs.

Wiki options considered (kept for when circumstances change):

| Option | RAM here | Notes |
|---|---|---|
| Confluence Cloud Free | 0 | CHOSEN. Real-Confluence resume value, native Jira link. Limits: 10 users/site, 2 GB, 10 automation runs/mo, no advanced perms |
| Outline self-hosted | ~600 MB | FALLBACK. App + Redis, shares Postgres. OIDC via Keycloak, unlimited users, full data ownership. Triggers to switch: Atlassian degrades free tier, a "company" needs >10 people, or data ownership becomes a hard requirement |
| GitLab wiki | 0 | code-adjacent docs only, already in use |
| Confluence self-hosted | ~4.4 GiB | measured on friend's server; Server licences discontinued, DC-only pricing - not viable |

Deferred until RAM upgrade (+32 GB DIMM -> ceiling ~42 GB):
- second CI runner / parallel jobs
- per-student sandboxed environments (phase 2)
