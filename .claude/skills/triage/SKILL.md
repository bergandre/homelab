---
name: triage
description: Diagnose a broken or degraded service on the homelab - container down, OOM kill, disk full, service unreachable, slow. Use when the user reports anything is broken or behaving strangely.
argument-hint: what is broken, e.g. "sonarqube keeps restarting"
---

# Triage

Gather evidence before forming a hypothesis. Read-only until the cause is named.

## Sweep (always run all of these first)
```
ssh homelab 'uptime; free -m; df -h; docker ps -a --format "{{.Names}}\t{{.Status}}"'
ssh homelab 'dmesg -T | grep -i -E "oom|killed process" | tail -20'
ssh homelab 'journalctl -p err -S "1 hour ago" --no-pager | tail -50'
```

## Then, by symptom

**Container restarting** - `docker logs --tail 200 <name>`, then check for exit code
137 (OOM kill: the `mem_limit` is too low, or a JVM has no `-Xmx`) versus a real
application error. These have completely different fixes; do not guess between them.

**OOM anywhere** - this is a budget failure, not a bug. Hand off to `capacity-guard`
before touching limits. Raising one limit on a full box just moves the kill to a
different container, usually Postgres.

**Service unreachable** - walk the path outward, one hop at a time:
container healthcheck -> `docker port` binding -> Caddy upstream -> Caddy logs ->
Tailscale (`tailscale status`) -> DNS. Stop at the first hop that fails.

**Disk full** - `du -xh / | sort -h | tail -20`, then `docker system df`.
Do NOT run `docker system prune`; it is denied in settings for a reason. Identify
what to remove and propose the specific command for the user to run.

**Slow, nothing obviously broken** - check `cat /proc/pressure/cpu`,
`/proc/pressure/io`, `/proc/pressure/memory` and the swap-in rate. On this hardware,
sustained swapping to an aged SATA SSD is the usual answer and means the box is
over budget.

**After a recent deploy** — suspect the deploy first:
`ssh homelab 'nixos-rebuild list-generations | tail -5'` and check whether the
symptom started at the generation boundary. Rolling back to the previous
generation is cheap and instantly answers "was it the change or a coincidence".

## Output
Symptom -> evidence (with the command that produced it) -> root cause -> fix ->
what to change so it does not recur. If the evidence does not support a confident
root cause, say that and name the next diagnostic step. A wrong confident diagnosis
on a box with no redundancy costs more than an honest "I don't know yet".
