# 02 — hourglass-bot (personal Telegram userbot)

Source: private repo `bergandre/hourglass-registration-bot`, pinned in
`flake.lock` (input `hourglass-bot`). Runs as systemd unit `hourglass-bot`,
user `hourglass`, state in `/var/lib/hourglass-bot`, `MemoryMax=256M`.

**Never run the bot on the workstation while it runs here.** Two clients on
one Telegram session can get it revoked; then you log in again (below).

## Secrets
- `secrets/hourglass.yaml`: keys `env` (the `.env` file) and `profile`
  (`profile.yaml`). Edit with `sops secrets/hourglass.yaml`.
- `secrets/hourglass-session.bin`: Telethon session, binary sops file. Full
  access to the Telegram account. Only seeds the state dir on first start;
  afterwards `/var/lib/hourglass-bot/hourglass.session` is the live copy.

## Update the bot code
```sh
nix flake update hourglass-bot   # pins the new main commit
```
Then check, diff and deploy as usual.

## Verify
```sh
ssh homelab 'systemctl status hourglass-bot; journalctl -u hourglass-bot -n 20'
```
Expect `watching <chat>` in the log and the "🕐 hourglass bot is watching"
message in Saved Messages.

## Session revoked / re-login
Log in on the workstation (`.venv/bin/python bot.py --list-chats`), stop it,
then re-encrypt the new session:
```sh
sops encrypt --input-type binary --output-type json \
  --filename-override secrets/hourglass-session.bin \
  ../hourglass-registration-bot/hourglass.session > secrets/hourglass-session.bin
```
Deploy, then remove the stale live copy so it is re-seeded:
the state dir is not managed by Nix, so this is the one manual step —
`ssh homelab 'sudo systemctl stop hourglass-bot && sudo rm /var/lib/hourglass-bot/hourglass.session && sudo systemctl start hourglass-bot'`.

## Roll back
`git revert` the commit and redeploy (the unit is removed; the state dir stays
until deleted), or boot the previous generation.
