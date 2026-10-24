# Homelab — corp-environment simulator

## What this repo is
Infrastructure-as-code for a single self-hosted server that runs a simulated
corporate SDLC environment (issue tracker, git + code review, CI, quality gate,
wiki, SSO). End goal: students practice real corporate workflows in a shared, simulated
company. ONE instance of each service (GitLab, Keycloak, ...) on this NixOS
host; a "student environment" is an account + seeded content (GitLab group with
synthetic project, Jira board), isolated by permissions - never by separate
instances. NixOS is the user's host-OS choice and learning project; students
only ever see browser tabs and a git remote.

## Hardware (fixed, do not assume otherwise)
- CPU: AMD Ryzen 7 2700X, 8c/16t, no iGPU
- Board: MSI B450 Gaming Plus (AM4), 1x M.2 PCIe 3.0 x4, 6x SATA
- RAM: 16 GB (2x8) — **the binding constraint**. Two mismatched kits
  (Crucial `BLS8G4D26BFSBK.8FD` + `IRP3600D4V64L18S/8G`), one per channel, running
  at JEDEC 2133 MT/s with XMP off. They already failed to train together once.
  Do not propose enabling XMP to "get the rated 2666" — the workload is not
  memory-bandwidth-bound and the downside is a host that boots with 8 GB.
- GPU: RX 5700 XT (present only because the CPU has no iGPU; headless after install)
- Disks: **exactly one.** Kingston V300 120 GB (SATA), stable path
  `/dev/disk/by-id/ata-KINGSTON_SV300S37A120G_50026B774609ECB4`. It holds the
  system, the Nix store, Docker images and every container volume.
  There is no second drive and none is coming. Earlier drafts of this file listed
  a Samsung 840 Evo and a Seagate BarraCuda 1 TB — **those disks do not exist and
  are not owned.** If a diagnostic shows other SATA ports as `link down`, that is
  simply empty ports; never read it as a cabling problem and never propose
  reconnecting, reseating or checking cables for them.
  Consequences that are not negotiable: no scratch volume, no local `/backup`
  spindle, no artifact disk. 120 GB is the entire disk budget, and a real backup
  means copying off this machine.
- Network: home LAN behind consumer router, likely CGNAT, no static public IP

## Non-negotiable rules
1. **Nothing is configured by hand.** Every change to the host lands in this repo
   first. If you find yourself proposing `ssh homelab && <mutate something>`, stop
   and express it in Nix instead. `users.mutableUsers = false` is set on purpose.
2. **Check and diff before switch.** Always `nix flake check`, then build and show
   the closure diff (`nvd diff`) before any `nixos-rebuild switch`. Only switch when
   the user says so explicitly. Prefer `test` (activate without boot entry) when
   trying something risky — a reboot then reverts it.
2a. **LLMs invent NixOS options.** Including you. Before using any option you are
   not certain exists, verify it against https://search.nixos.org/options or
   `nixos-option`. `nix flake check` catching it is the last line, not the first.
3. **RAM budget is enforced.** Before adding any service, state its steady-state RSS
   and update `docs/ram-budget.md`. If the total exceeds 13 GB (16 minus 3 GB
   headroom for kernel/page cache/spikes), refuse and propose a lighter alternative
   or a RAM upgrade rather than quietly overcommitting.
4. **Every container gets `mem_limit` and a `healthcheck`.** No exceptions. An OOM
   killer that picks its own victim on a 16 GB box will take down Postgres.
5. **No secrets in plaintext.** Use sops-nix: secrets are encrypted in-repo and
   decrypted on the host at activation. Never put a secret in a Nix string —
   it would land world-readable in `/nix/store`.
6. **No pirated software.** This is intended to become a paid product; a cracked
   Atlassian licence makes it unshippable. Use open-source equivalents (listed
   below) or genuinely free tiers.
7. **Destructive commands need explicit confirmation in the same message.**
   `mkfs`, `dd`, `rm -rf` outside `/tmp`, `docker volume rm`, partition edits,
   `iptables -F`, anything touching `/dev/sd*` or `/dev/nvme*`.

## Domain
The project domain is **glava7.eu** (temporary working name, may be rebranded).
- Self-hosted services get subdomains: gitlab.glava7.eu, auth.glava7.eu,
  grafana.glava7.eu, docs.glava7.eu (GitLab Pages knowledge base).
- TLS via Caddy with the DNS-01 challenge (Let's Encrypt), so certificates are
  issued WITHOUT any ports open to the internet; access stays Tailscale-only.
  DNS zone should live somewhere with an API (e.g. Cloudflare) for this.
- Jira/Confluence Cloud Free does NOT support custom domains: cohort sites live
  at <name>.atlassian.net. This is accepted and even realistic - real companies
  use companyname.atlassian.net too. Do not propose paid Atlassian tiers to fix it.

## Chosen stack (phase 1)
| Layer | Choice | Why |
|---|---|---|
| OS | NixOS 26.05, flake-based | the user's explicit choice: maximum IaC — the whole OS is declared in this repo |
| Config mgmt | the flake itself; deploys via `nixos-rebuild --target-host` over SSH | no Ansible, no agents, rollback = previous generation |
| Partitioning | disko | even the disk layout is code |
| Secrets | sops-nix | encrypted in-repo, decrypted on the host at activation |
| Runtime | Docker + Compose v2 | not k8s — 16 GB, single node |
| Ingress | Caddy | automatic TLS, 15-line config |
| Remote access | Tailscale | no port-forwarding, no static IP, works behind CGNAT |
| SSO | Keycloak (OIDC) | replaces the LDAP/LAM idea; GitLab speaks OIDC natively |
| Git + review + CI + issues + wiki | GitLab CE, memory-tuned | user's explicit choice; carries the roles of Bitbucket, Jenkins, Jira and Confluence in phase 1 |
| Quality gate | SonarQube CE, `-Xmx1g` | deferred until after GitLab is stable |
| Logs/metrics | Grafana + Loki + Prometheus | GitLab's embedded monitoring is disabled to save ~1 GB |

## Issue tracker decision (recorded 2026-07)
Real Jira is a sales argument ("you'll work in the actual Jira"), and the user
wants to keep it. The only legal path is **Jira Cloud Free** (10 users per site,
one free site per cohort). Self-hosted Jira is not an option: Server licences are
discontinued, Data Center is enterprise-priced, and a cracked licence makes the
product unsellable. Therefore:
- Tracker = Jira Cloud Free, one site per cohort, seeded via the Jira REST API.
- Integrate with self-hosted GitLab via the official GitLab-Jira integration
  (smart commits, development panel).
- Plane remains the documented fallback if Atlassian changes free-tier terms.
- Nothing tracker-related runs on this host. Do not add Plane/Redmine/etc. to the
  RAM budget unless the user explicitly revisits this decision.
Wiki = **Confluence Cloud Free** (same Atlassian site and 10-user pool as the
Jira Free site, natively integrated with it). This is a deliberate choice: real
Confluence is a standard corporate skill in its own right, and self-hosting it
would cost ~4.4 GiB (measured on the friend's server). GitLab wiki is used only
for code-adjacent technical docs, mirroring how real companies split the two.
Seed content for students includes a fictional company Confluence space
(onboarding page, ADRs, a slightly stale runbook) created via the Confluence
REST API. Nothing wiki-related is self-hosted.

GitLab on 16 GB works ONLY memory-tuned: `puma['worker_processes'] = 2`,
`sidekiq['concurrency'] = 10`, `prometheus_monitoring['enable'] = false`,
`postgresql['shared_buffers'] = "256MB"`. mem_limit 5120 MB. Never remove these
tunings without checking the budget. Plane (dedicated issue tracker) and Outline
are deferred until the RAM upgrade (+32 GB DIMM); until then GitLab issues and
GitLab wiki fill those roles.

Debian+Ansible was the original plan and was replaced by explicit user decision:
"as much IaC as possible" — which is NixOS's thesis. The known costs (Nix learning
curve, weaker LLM reliability on Nix, cryptic errors) are accepted; the user is
here to learn. Do not propose migrating back to Ansible.

## Conventions
- One module per concern in `modules/<name>.nix`; host-specific bits in
  `hosts/homelab/`.
- Services run as OCI containers via `virtualisation.oci-containers`, each with
  `--memory=` and pinned image tags in `extraOptions`/`image`.
  Exception: small single-process tools packaged straight from nixpkgs (e.g.
  `hourglass-bot`) may be plain systemd services, with `MemoryMax=` standing in
  for `--memory=` and `Restart=always` for the healthcheck.
- Runbooks in `docs/NN-topic.md`, numbered in the order a human would do them.
- Commit messages: `<module>: <imperative>` e.g. `base: harden sshd`.
- Deploy command (the only one): 
  `nixos-rebuild switch --flake .#homelab --target-host ops@homelab --use-remote-sudo`

## Definition of done for any task
- `nix flake check` passes
- the closure diff (`nvd diff`) shows the expected change and nothing else
- after switch, `systemctl --failed` is empty and every container is healthy
- `docs/ram-budget.md` updated if a service was added or resized
- a runbook entry exists explaining how to verify and how to roll back
  (rollback here = `git revert` + rebuild, or booting the previous generation)
