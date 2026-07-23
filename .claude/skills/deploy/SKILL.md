---
name: deploy
description: Apply the flake to the homelab host, with mandatory flake check, closure diff and confirmation gate.
disable-model-invocation: true
argument-hint: optional "test" to activate without a boot entry
---

# Deploy

Never invoked automatically. The user types /deploy when they mean it.

1. `git status` — refuse on a dirty tree. No commit = no rollback point.
2. `nix flake check` — refuse if it fails.
3. Build without activating:
   `nixos-rebuild build --flake .#homelab --target-host ops@homelab --use-remote-sudo`
   then show the closure diff and translate it to plain language: what changes,
   what restarts, whether anything goes down.
4. **Stop and ask for confirmation.** Never build and switch in the same turn.
5. On confirmation:
   - risky change or user passed "test":
     `nixos-rebuild test --flake .#homelab --target-host ops@homelab --use-remote-sudo`
     (activates now, no boot entry — a reboot reverts it; switch after it proves out)
   - otherwise: same command with `switch`.
6. Post-checks:
   `ssh homelab 'systemctl --failed; docker ps --format "{{.Names}} {{.Status}}"; free -m'`
   Every container healthy, nothing failed, RAM within budget.
7. If broken: `nixos-rebuild switch --rollback --target-host ops@homelab --use-remote-sudo`
   restores the previous generation immediately. Then `git revert`, then diagnose.
   Restore service first, understand second.
