# 07 — WoW dump (game data for the Obsidian MCP)

The workstation writes notes with WoW gold, inventory and prices into the
`gaming` vault on this host, folder `Wow_FOREVER/account/`. No service and no
RAM cost here: `modules/wow-dump.nix` only adds an SSH key and the folder. The
script and its timer live in the `wow-forever-addon-settings` repo
(`wow-dump.py`, `systemd/wow-dump.timer`).

Path of a note: PC, rsync over SSH as `obsidian`, vault folder, then
`vault-cortex` serves it and `obsidian-sync-gaming` uploads it to other devices.

The key (`~/.ssh/wow-dump` on the workstation, no passphrase because a timer
uses it) is limited by `rrsync -wo` to writing into that one folder.

## Verify
On the workstation:
```sh
python3 ~/repositories/wow-forever-addon-settings/wow-dump.py --force
ssh homelab 'sudo ls -l /srv/obsidian/vaults/gaming/Wow_FOREVER/account'
ssh -i ~/.ssh/wow-dump -o IdentitiesOnly=yes obsidian@homelab id   # must be refused by rrsync
```

## Rotate the key
`ssh-keygen -t ed25519 -f ~/.ssh/wow-dump`, new public key into the module, deploy.

## Roll back / remove
Drop `./modules/wow-dump.nix` from `flake.nix` and deploy: the key and the
login of `obsidian` go away. The notes stay in the vault until deleted.
