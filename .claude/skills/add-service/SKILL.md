---
name: add-service
description: Add a new self-hosted service to the homelab end to end - capacity check, Nix module, Caddy route, Keycloak client, backup hook and runbook. Use when the user asks to add, install or deploy any new service.
argument-hint: service name, e.g. "forgejo" or "sonarqube"
---

# Add a service

Do these in order. Do not skip the capacity gate - it is the whole point.

## 1. Capacity gate
Delegate to `capacity-guard` for current headroom. Then state, before writing
anything: image and pinned tag, expected steady-state RSS, proposed `mem_limit`,
disk footprint, target disk, and remaining headroom after this service lands.

If it does not fit in the remaining budget, stop and present the options: a lighter
alternative, shrinking an existing service, or a RAM upgrade. Do not proceed on the
assumption that it will probably be fine.

## 2. Plan
Delegate to `infra-planner`. Get the plan approved by the user before writing code.

## 3. Build
Delegate to `nix-author`. The service gets `modules/<name>.nix`, wired into
flake.nix, containing:

- `virtualisation.oci-containers.containers.<name>` with a pinned image tag,
  `--memory=` and `--shm-size` in extraOptions, ports on `127.0.0.1` only
- `systemd.tmpfiles.rules` for its data directories
- version and memory limit as a `let` binding at the top, commented
- a Caddy route in `modules/caddy.nix` (or firewall note if Tailscale-only)
- a Keycloak OIDC client, if the service speaks OIDC (most should)
- a backup entry: what to dump, and how it gets OFF this host. `/backup` is a
  directory on the single Kingston SSD, not a separate disk — a dump that stays
  there dies with the disk. Say where it is copied to and how to restore from there
- secrets via sops-nix only

## 4. Review
Delegate to `security-reviewer`. Address every Critical finding before applying.

## 5. Verify and document
- `nix flake check`, build, show the closure diff
- switch only on explicit user confirmation (via /deploy)
- add `docs/services/<name>.md`: what it does, its URL, how to check health, how to
  back it up, how to restore it, how to remove it cleanly
- update `docs/ram-budget.md` with the measured (not estimated) RSS after 30 minutes
