{ pkgs, ... }:
let
  # Same folder the gaming vault is synced into (modules/obsidian-mcp.nix).
  parent = "/srv/obsidian/vaults/gaming/Wow_FOREVER";
  target = "${parent}/account";
in
{
  # Personal: the workstation's wow-dump timer (wow-forever-addon-settings repo)
  # pushes generated notes with WoW gold and inventory straight into the gaming
  # vault, so they reach the MCP server without Obsidian running on the PC.
  # obsidian-sync-gaming then uploads them to the other devices.

  # Logs in as the vault's owner, so the sync client can read and replace the
  # files. The key can do one thing: write into `target` through rsync
  # (rrsync -wo refuses reads, other paths and any other command).
  users.users.obsidian = {
    # sshd runs a forced command through the login shell; the nologin default of
    # a system user would refuse it. No other key and no password exist.
    useDefaultShell = true;
    openssh.authorizedKeys.keys = [
      ''restrict,command="${pkgs.rrsync}/bin/rrsync -wo ${target}" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHgh02uA+4LiTmCIDdTmY5YoSBWBKkoM5gZT8a+NwTgv wow-dump''
    ];
  };
  # Merges with the list in base.nix.
  services.openssh.settings.AllowUsers = [ "obsidian" ];

  # The parent is listed too: on a fresh host tmpfiles would otherwise create it
  # owned by root and block the first sync.
  systemd.tmpfiles.rules = [
    "d ${parent} 0750 obsidian obsidian -"
    "d ${target} 0750 obsidian obsidian -"
  ];
}
