{ config, lib, pkgs, nixpkgs-unstable, ... }:
let
  # The tailnet part of the public name, shown in the Tailscale admin console
  # under DNS. The MCP server is published as https://<node>.<tailnet>.
  tailnet = "tail725bf0.ts.net";
  node = "obsidian-mcp";

  cortexVersion = "v1.2.4"; # pin; releases come every few days, bump deliberately
  tailscaleVersion = "v1.106.4";

  # Local folder -> vault name in Obsidian Sync (`ob sync-list-remote`).
  # `exclude` folders are never downloaded to this host. Only vaults listed
  # here exist on the box; nothing else can be reached through the server.
  vaults = {
    tech = { remote = "tech"; };
    # info/ holds contacts, budgets and documents: kept off a host with a
    # public endpoint.
    supernova-reborn = { remote = "supernova-reborn"; exclude = "info"; };
    glava7 = { remote = "glava7"; };
    gaming = { remote = "gaming"; };
    languages = { remote = "languages"; };
  };

  root = "/srv/obsidian";
  vaultsDir = "${root}/vaults";
  syncState = "/var/lib/obsidian-sync";
  # Fixed, because the container runs as this uid and must own the same files
  # as the sync units on the host.
  uid = 2001;

  # Official headless Obsidian Sync client. Not in nixos-26.05 yet, so this one
  # package comes from unstable; drop the second input once stable has it.
  ob = (import nixpkgs-unstable {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfreePredicate = p: lib.getName p == "obsidian-headless";
  }).obsidian-headless;

  syncUnits = lib.mapAttrsToList (folder: _: "obsidian-sync-${folder}.service") vaults;

  secret = key: extra: {
    sopsFile = ../secrets/obsidian-mcp.yaml;
    inherit key;
  } // extra;
  secrets = config.sops.secrets;

  # Publishes :443 of the node's own tailnet name to the internet (Funnel) and
  # proxies it to the MCP server, which shares this container's network
  # namespace. containerboot fills in TS_CERT_DOMAIN.
  serveConfig = pkgs.writeText "obsidian-mcp-serve.json" (builtins.toJSON {
    TCP."443".HTTPS = true;
    Web."\${TS_CERT_DOMAIN}:443".Handlers."/".Proxy = "http://127.0.0.1:8000";
    AllowFunnel."\${TS_CERT_DOMAIN}:443" = true;
  });
in
{
  # Personal: Obsidian vaults for Claude chat and phone, through a remote MCP
  # server. Three parts:
  #   obsidian-sync-<vault>  systemd, keeps each vault current via Obsidian Sync
  #   vault-cortex           container, the MCP server (OAuth) over all vaults
  #   obsidian-mcp-ts        container, a tailnet node of its own with Funnel
  # This is the one service on the host reachable from the internet. It gets a
  # separate tailnet node so that Funnel never touches the host's own name,
  # where Vaultwarden is served.

  # Root-owned on purpose: systemd reads EnvironmentFile as root, and uid 2001
  # is also the uid of the internet-facing container.
  sops.secrets."obsidian-mcp/sync-env" = secret "sync-env" {
    restartUnits = syncUnits;
  };
  sops.secrets."obsidian-mcp/mcp-env" = secret "mcp-env" {
    restartUnits = [ "docker-vault-cortex.service" ];
  };
  sops.secrets."obsidian-mcp/ts-env" = secret "ts-env" {
    restartUnits = [ "docker-obsidian-mcp-ts.service" ];
  };

  users.users.obsidian = {
    isSystemUser = true;
    inherit uid;
    group = "obsidian";
  };
  users.groups.obsidian.gid = uid;

  systemd.tmpfiles.rules = [
    "d ${root}           0755 root     root     -"
    # Not writable by the server: a note written beside the vaults would be
    # synced by nobody. Its 30-day trash is the one exception.
    "d ${vaultsDir}        0750 root     obsidian -"
    "d ${vaultsDir}/.trash 0750 obsidian obsidian -"
    "d ${root}/data      0700 obsidian obsidian -"
    "d ${root}/tailscale 0700 root     root     -"
  ] ++ lib.mapAttrsToList (folder: _: "d ${vaultsDir}/${folder} 0750 obsidian obsidian -") vaults;

  systemd.services = lib.mapAttrs' (folder: vault:
    let dir = "${vaultsDir}/${folder}"; in
    lib.nameValuePair "obsidian-sync-${folder}" {
      description = "Obsidian Sync for the ${folder} vault";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      environment = {
        HOME = syncState;
        XDG_CONFIG_HOME = syncState;
      };
      # Links the folder to its remote vault on first start only, so no manual
      # `ob sync-setup` on the host. `sync-status` fails while a folder is not
      # linked. An end-to-end encrypted vault takes its password from
      # E2EE_<folder> in the env file ("-" in the folder name becomes "_"); the
      # CLI accepts it only as an argument.
      preStart = ''
        if ! ${ob}/bin/ob sync-status --path ${dir} >/dev/null 2>&1; then
          pw_var=E2EE_${lib.replaceStrings [ "-" ] [ "_" ] folder}
          ${ob}/bin/ob sync-setup --vault ${lib.escapeShellArg vault.remote} --path ${dir} \
            --device-name ${config.networking.hostName} ''${!pw_var:+--password "''${!pw_var}"}
        fi
        # --configs "": never sync .obsidian (plugins are code) from this box.
        ${ob}/bin/ob sync-config --path ${dir} --mode bidirectional --configs "" \
          --excluded-folders ${lib.escapeShellArg (vault.exclude or "")}
      '';
      serviceConfig = {
        User = "obsidian";
        Group = "obsidian";
        ExecStart = "${ob}/bin/ob sync --path ${dir} --continuous";
        # OBSIDIAN_AUTH_TOKEN, optional E2EE_<folder>.
        EnvironmentFile = secrets."obsidian-mcp/sync-env".path;
        StateDirectory = "obsidian-sync";
        StateDirectoryMode = "0700";
        ReadWritePaths = [ dir ];
        Restart = "always";
        RestartSec = 30;
        MemoryMax = "256M";
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
        LockPersonality = true;
        CapabilityBoundingSet = "";
        UMask = "0027";
      };
    }) vaults // {
    # The server lives in the sidecar's network namespace. A restarted sidecar
    # is a new container with a new namespace, so the server must go down and
    # come back with it (bindsTo + upholds); otherwise it stays "healthy" on a
    # dead loopback. Unlimited restarts cover the moment at boot when the
    # sidecar's container does not exist yet.
    docker-vault-cortex = {
      bindsTo = [ "docker-obsidian-mcp-ts.service" ];
      startLimitIntervalSec = 0;
      serviceConfig = {
        Restart = lib.mkForce "always";
        RestartSec = 5;
      };
    };
    docker-obsidian-mcp-ts.upholds = [ "docker-vault-cortex.service" ];
  };

  virtualisation.oci-containers.containers.obsidian-mcp-ts = {
    image = "tailscale/tailscale:${tailscaleVersion}";
    autoStart = true;
    environment = {
      TS_HOSTNAME = node;
      TS_STATE_DIR = "/var/lib/tailscale";
      # Userspace networking: no NET_ADMIN, no /dev/net/tun.
      TS_USERSPACE = "true";
      TS_SERVE_CONFIG = "/config/serve.json";
      # The auth key is one-time; after the first login the state dir is enough.
      TS_AUTH_ONCE = "true";
    };
    environmentFiles = [ secrets."obsidian-mcp/ts-env".path ]; # TS_AUTHKEY
    volumes = [
      "${root}/tailscale:/var/lib/tailscale"
      "${serveConfig}:/config/serve.json:ro"
    ];
    extraOptions = [
      "--memory=128m"
      # This process parses the public traffic; userspace mode needs no
      # capabilities at all.
      "--cap-drop=ALL"
      "--security-opt=no-new-privileges"
      "--pids-limit=200"
      # Exits non-zero while logged out or stopped.
      "--health-cmd=tailscale status --peers=false"
      "--health-interval=30s"
      "--health-start-period=30s"
    ];
  };

  virtualisation.oci-containers.containers.vault-cortex = {
    image = "ghcr.io/aliasunder/vault-cortex:${cortexVersion}";
    autoStart = true;
    dependsOn = [ "obsidian-mcp-ts" ];
    user = "${toString uid}:${toString uid}";
    environment = {
      # Bare origin, no path; OAuth metadata is built from it. The connector
      # URL entered in Claude is this plus /mcp.
      PUBLIC_URL = "https://${node}.${tailnet}";
      # Loopback of the shared namespace: only the Funnel proxy can reach it.
      HOST = "127.0.0.1";
      TRUST_PROXY_HOPS = "1";
      TZ = config.time.timeZone;
      # The bundled models are English-only and cost about 2 GB; keyword search
      # is enough for now.
      EMBEDDING_ENABLED = "false";
      # The memory folder would sit beside the vaults and never be synced.
      MEMORY_ENABLED = "false";
    };
    environmentFiles = [ secrets."obsidian-mcp/mcp-env".path ]; # MCP_AUTH_TOKEN
    volumes = [
      "${vaultsDir}:/vault"
      "${root}/data:/data"
    ];
    extraOptions = [
      # No port is published on the host; the only way in is the Funnel node.
      "--network=container:obsidian-mcp-ts"
      "--memory=512m"
      "--pids-limit=200"
      "--cap-drop=ALL"
      "--security-opt=no-new-privileges"
      "--health-cmd=node -e \"fetch('http://127.0.0.1:8000/healthz').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))\""
      "--health-interval=30s"
      "--health-start-period=60s"
    ];
  };
}
