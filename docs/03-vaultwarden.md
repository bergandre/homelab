# 03 — Vaultwarden (personal password vault)

Self-hosted Bitwarden-compatible server from nixpkgs. systemd unit
`vaultwarden`, data in `/var/lib/vaultwarden` (`db.sqlite3`, `rsa_key.pem`,
attachments), `MemoryMax=256M`, listens on `127.0.0.1:8222`.

URL: `https://homelab.<tailnet>.ts.net`, tailnet only. TLS is terminated by
tailscaled (`tailscale serve`, unit `tailscale-serve-vaultwarden`).

## First-time setup
1. Tailscale admin console, DNS page: enable MagicDNS and HTTPS Certificates,
   note the tailnet name. Put it into `tailnet` in `modules/vaultwarden.nix`.
2. Admin console, Settings, Keys: generate an auth key (one-time use is
   enough). Add it as `tailscale-authkey` with `sops secrets/homelab.yaml`.
3. Check, diff, deploy.
4. Admin console, Machines: disable key expiry for `homelab`, otherwise the
   vault drops off the tailnet after 180 days.
5. Install Tailscale on each client device and log in to the same tailnet.
6. Open the URL, create the account. Then set `signupsAllowed = false` in the
   module and deploy again.
7. Clients: choose "self-hosted" on the login screen, server URL as above.

There is no SMTP: the email is only a username, no password reset exists. A
forgotten master password means the vault is gone.

## Verify
```sh
ssh homelab 'systemctl status vaultwarden tailscale-serve-vaultwarden; tailscale serve status'
curl https://homelab.<tailnet>.ts.net/alive
```

## Backup
`backup-vaultwarden.timer` dumps the database and keys nightly into
`/backup/vaultwarden`. **That is the same disk.** Until the dump is copied off
this host, the only other copies are the caches on logged-in clients.

Restore: stop `vaultwarden`, copy the dump's files into `/var/lib/vaultwarden`
(owner `vaultwarden`), start it.

## Roll back / remove
Drop `./modules/vaultwarden.nix` from `flake.nix` and deploy. The data stays
in `/var/lib/vaultwarden`; the serve mapping stays in tailscaled's state until
`sudo tailscale serve reset`.
