{ config, ... }:
let
  # MagicDNS name of this host: <hostname>.<tailnet>.ts.net. The tailnet part
  # is shown in the Tailscale admin console under DNS.
  tailnet = "CHANGEME.ts.net";
  port = 8222; # 8080 and 8929 belong to GitLab
  # true only until the one account exists, then false and redeploy.
  signupsAllowed = true;
in
{
  # Personal password vault, not part of the corp simulator. Vaultwarden is the
  # Rust reimplementation of the Bitwarden server: one process and SQLite,
  # where the official server wants MSSQL and several GB of RAM. A plain
  # systemd service from nixpkgs, same reasoning as hourglass-bot.

  services.vaultwarden = {
    enable = true;
    # Nightly SQLite dump (timer backup-vaultwarden). Staging only: /backup is
    # on the same single disk, the dump still has to leave this host.
    backupDir = "/backup/vaultwarden";
    config = {
      # Loopback only; the tailnet reaches it through `tailscale serve` below.
      ROCKET_ADDRESS = "127.0.0.1";
      ROCKET_PORT = port;
      # Must match the URL clients use, or attachments and passkeys break.
      DOMAIN = "https://${config.networking.hostName}.${tailnet}";
      SIGNUPS_ALLOWED = signupsAllowed;
    };
  };
  systemd.services.vaultwarden.serviceConfig.MemoryMax = "256M";

  # Joins the tailnet on first boot with a one-time key, so the login is not a
  # manual `tailscale up`. Once joined the key is never read again.
  sops.secrets.tailscale-authkey = { };
  services.tailscale.authKeyFile = config.sops.secrets.tailscale-authkey.path;

  # Bitwarden clients refuse plain HTTP. tailscaled terminates TLS on :443 of
  # the tailnet address with a Let's Encrypt certificate for the MagicDNS name
  # and proxies to Vaultwarden; nothing is opened to the LAN or the internet.
  # services.tailscale.serve is not used: it configures Tailscale Services
  # (svc:*), which need tagged nodes and approval in the admin console.
  systemd.services.tailscale-serve-vaultwarden = {
    description = "Publish Vaultwarden on the tailnet over HTTPS";
    wantedBy = [ "multi-user.target" ];
    after = [ "tailscaled.service" "tailscaled-autoconnect.service" ];
    wants = [ "tailscaled-autoconnect.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${config.services.tailscale.package}/bin/tailscale serve --bg ${toString port}";
    };
  };
}
