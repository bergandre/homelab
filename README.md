# homelab

IaC for a self-hosted corporate-SDLC simulator running on one Ryzen 2700X box.

    flake.nix  the entire OS, declared (the only way the host is changed)
    hosts/     per-host: disk layout (disko), hardware config
    modules/   one concern per file: base, gitlab, ...
    docs/      numbered runbooks, in the order you do them
    .claude/   Claude Code agents, skills and permission rules

Start at `docs/00-day-one-ssh.md`.
