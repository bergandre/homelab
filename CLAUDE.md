# Homelab — personal services

## What this repo is
Infrastructure-as-code for a single self-hosted NixOS server that runs the
user's personal services: `hourglass-bot`, Vaultwarden, and two MCP servers for
Claude chat (`obsidian-mcp`, `mfp-mcp`). NixOS is the user's host-OS choice and learning
project.

The host was started as a simulated corporate SDLC environment (GitLab,
Keycloak, CI, ...) for students. **That project is dead** (decided 2026-12-06):
its module is removed, and nothing from it should be proposed, budgeted for or
kept alive. `docs/stack-vs-friend.md` and the early runbooks still mention it
as history.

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
   killer that picks its own victim will take down whatever matters most.
5. **No secrets in plaintext.** Use sops-nix: secrets are encrypted in-repo and
   decrypted on the host at activation. Never put a secret in a Nix string —
   it would land world-readable in `/nix/store`.
6. **No pirated software.** Use open-source equivalents or genuinely free tiers.
7. **Destructive commands need explicit confirmation in the same message.**
   `mkfs`, `dd`, `rm -rf` outside `/tmp`, `docker volume rm`, partition edits,
   `iptables -F`, anything touching `/dev/sd*` or `/dev/nvme*`.

## Network exposure
Access is **Tailscale-only**: nothing is port-forwarded, the firewall opens
only SSH, and services are reached over the tailnet (`tailscale serve` gives
them HTTPS on the host's MagicDNS name).

**Deliberate exceptions (2026-12-06): `obsidian-mcp` and `mfp-mcp`.** Claude's
connectors call from Anthropic's cloud, so an MCP server needs a public HTTPS
address. Each gets one through Tailscale Funnel on a tailnet node of its own (a
sidecar container, `<name>.<tailnet>.ts.net`), never on the host's name, where
Vaultwarden is served. TLS ends on this box and each requires OAuth. Do not
enable Funnel on the host node and do not add another public service without
the user deciding it explicitly.

**LAN exception (2026-12-12): `minidlna`.** DLNA discovery is SSDP multicast,
which does not cross the tailnet, so TCP 8200 and UDP 1900 are open on the LAN
NIC only (`networking.firewall.interfaces.<nic>`), never on every interface and
never port-forwarded.

## Stack
| Layer | Choice | Why |
|---|---|---|
| OS | NixOS 26.05, flake-based | the user's explicit choice: maximum IaC — the whole OS is declared in this repo |
| Config mgmt | the flake itself; deploys via `nixos-rebuild --target-host` over SSH | no Ansible, no agents, rollback = previous generation |
| Partitioning | disko | even the disk layout is code |
| Secrets | sops-nix | encrypted in-repo, decrypted on the host at activation |
| Runtime | Docker via `virtualisation.oci-containers`, or plain systemd | not k8s — 16 GB, single node |
| Remote access | Tailscale | no port-forwarding, no static IP, works behind CGNAT |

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
