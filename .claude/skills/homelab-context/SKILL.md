---
name: homelab-context
description: Background knowledge about this homelab's hardware limits, disk layout, network reality and the reasoning behind the stack choices. Load automatically whenever working on server, Nix, Docker, networking or capacity topics in this repo.
user-invocable: false
---

# Homelab context

## The three constraints that decide almost everything

**16 GB RAM.** Not a soft target. The full Atlassian stack the user's friend runs
consumes ~26 GB; that path is closed until RAM is upgraded. Every architectural
choice in this repo is downstream of this number. Working ceiling: 13 GB across all
containers, 3 GB reserved for kernel, page cache and spikes.

**One 120 GB SATA SSD, and only one.** A single Kingston V300 is the entire storage
of the machine: OS, Nix store, Docker images, container data, CI artifacts, logs.
No Samsung, no Seagate, no spinning backup disk — earlier versions of this repo
described a three-disk machine that never existed. Treat the count as settled: if
`dmesg` shows other SATA ports `link down`, those ports are empty, not unplugged.

Every design that starts "put that on the other drive" is unavailable. 120 GB is a
hard budget: check free space before pulling images, keep artifact and log retention
short. Backups must leave the host entirely. A second drive or an NVMe (the board has
one free M.2 PCIe 3.0 x4 slot) is the obvious first upgrade — but it is a purchase to
propose, not hardware to go looking for.

**Consumer home network.** Assume CGNAT and a dynamic IP. Do not design anything that
requires port forwarding or a static public address. Tailscale handles remote access;
if a service must be publicly reachable later, the answer is a cheap VPS running a
reverse proxy over a WireGuard tunnel, or Cloudflare Tunnel — not a call to the ISP.

## Disk layout
Single disk, single filesystem. `/` on the Kingston V300 (120 GB) carries the OS,
the Nix store, Docker images and every container volume. `/boot` is a 512 MB ESP on
the same drive. That is the whole layout — see `hosts/homelab/disko.nix`.

Consequences to hold onto:
- No `/backup` mountpoint exists. Backup jobs write off-host or they are not backups.
- No scratch disk for CI workspaces or build caches; they share the 120 GB with the
  databases. Cap GitLab artifact and job-log retention rather than assuming space.
- The Nix store grows with every generation. `nix-collect-garbage` on a timer is not
  optional housekeeping here, it is capacity management.

## Things that look reasonable and are not
- **OpenSearch/Elasticsearch for logs.** 2 GB heap minimum, realistically 4 GB.
  Loki does the same job here in ~200 MB. If the user asks for OpenSearch, quote both
  numbers before agreeing.
- **GitLab with default settings.** The user chose GitLab deliberately (résumé value,
  it IS the corporate experience being simulated) and it stays. But untuned Omnibus
  eats 6-8 GB. The tunings in `modules/gitlab.nix` (puma workers 2, sidekiq 10, embedded
  prometheus off, shared_buffers 256MB) are load-bearing; treat removing them as a
  budget change that needs capacity-guard sign-off. If GitLab is ever swapped out,
  Forgejo covers git + PRs + Actions in well under 1 GB.
- **Kubernetes / k3s.** One node, one operator. The control plane alone costs
  ~1 GB for scheduling capability that a single Compose file already provides.
  Revisit only when there is a second machine.
- **Running the OS from a USB stick.** Suggested in the user's chat logs. USB flash
  has no wear levelling worth the name and dies under a server's write pattern.
  There is a SATA SSD in the box; install to it.
- **JVM services without `-Xmx`.** The JVM sizes its heap from *host* RAM, not from
  the cgroup limit, in enough configurations that you should always set it explicitly.
  SonarQube and Keycloak both need this.

## NixOS, chosen deliberately
The user chose NixOS over Debian+Ansible for maximum IaC — the whole OS is the
flake, deploys are `nixos-rebuild --target-host`, rollback is the previous
generation. Accepted costs: Nix learning curve and the fact that LLMs (including
the one reading this) invent NixOS options. Consequences for you:
- verify every uncertain option against search.nixos.org before writing it
- `nix flake check` before anything reaches the host
- prefer `nixos-rebuild test` for risky changes (reboot reverts)
- never suggest imperative fixes on the host; `users.mutableUsers = false`
- the Nix store is world-readable: secrets go through sops-nix, never literals
- the user is learning Nix: one-line "why" comments on non-obvious idioms

## Tracker and wiki are SaaS, on purpose
Jira Cloud Free (10 users/site, one site per cohort) is the tracker and
Confluence Cloud Free on the same site is the wiki: the "real Jira + real
Confluence" sales argument, legally, at 0 MB of local RAM. Seeded via Jira REST API,
linked to GitLab via the official integration. If anyone (including the user in
a late-night mood) proposes self-hosting a tracker, point at the decision record
in CLAUDE.md first.

## Two wikis, do not confuse them
1. In-simulation wiki: the fictional company's Confluence, per cohort site.
   One cohort = one company = one Atlassian site (Jira+Confluence, <=10 users).
   Cohort members share it with each other; cohorts don't share across, and
   shouldn't - different cohorts are "different companies". Content is stamped
   identically into every site by seed scripts; the master copy is this repo.
2. School knowledge base: course materials, guides, FAQ - one canonical place
   for ALL students forever. NOT in any cohort site. Lives as a static site on
   GitLab Pages (mkdocs/docusaurus in a repo, published by GitLab CI on the
   homelab). Self-hosted Outline only if collaborative editing is ever needed.

## Architecture: ONE shared instance of everything
The NixOS homelab hosts ONE GitLab, ONE Keycloak, etc. Students do NOT get their
own instances of anything. A "student environment" is an account plus content:
- a Keycloak user (SSO into everything)
- membership in a GitLab group containing a seeded project: synthetic backlog,
  git history with "coworkers'" commits, an open MR awaiting their review
- a Jira Cloud board with tickets assigned to them
Isolation = GitLab group permissions and Jira project roles, exactly like a real
company. This is deliberate: shared instance with scoped access IS the corporate
experience, and one GitLab serves 30 students as cheaply as 3.

Never propose per-student instances, per-student containers, or per-student OS
anything. If genuine multi-tenancy (separate orgs as customers) ever becomes
real, it gets designed then, against paying demand - not speculatively now.

## The showcase problem (solved, do not re-open as a blocker)
Employers look at github.com/username, but the training happens in the private
GitLab. This is not a flaw: private employer repos ARE the corporate reality
being simulated. The public-portfolio layer is separate and built from three
mechanics:
1. Auto-generated completion artifact: metrics pulled from the GitLab API
   (merged MRs, closed tickets, review comments) into a public certificate.
2. GitLab push mirroring: student's branch mirrors to their own
   github.com/username repo - commits with their email land in their public
   contribution graph automatically. Killer feature; browser-exercise
   competitors cannot replicate it (no git layer).
3. Capstone: final feature shipped in the student's OWN public GitHub repo,
   using the learned process (tickets, branches, self-reviewed MRs).
Never propose making the homelab GitLab public to solve this.

## Where this is going
Phase 1 (now): the host up, GitLab + Keycloak running, one seeded demo project.
Phase 2: student onboarding as scripts against GitLab/Jira/Keycloak APIs -
create user, clone seed project into their group, assign tickets.
Phase 3 (only if organizations pay for walled gardens): multi-tenancy. Not before.
