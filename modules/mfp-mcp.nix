{ config, lib, ... }:
let
  # Same tailnet as modules/obsidian-mcp.nix; the server is published as
  # https://<node>.<tailnet>.
  tailnet = "tail725bf0.ts.net";
  node = "mfp-mcp";

  mfpVersion = "0.6.0"; # PyPI mfp-mcp; unofficial, breaks when MFP changes its site
  uvVersion = "0.9.30";
  authProxyVersion = "v2.11.1";
  tailscaleVersion = "v1.106.4";

  root = "/srv/mfp-mcp";
  # Two uids on purpose: the gateway parses the public traffic and must not be
  # able to read the MyFitnessPal session cookie the server keeps.
  serverUid = 2002;
  authUid = 2003;

  secret = key: unit: {
    sopsFile = ../secrets/mfp-mcp.yaml;
    inherit key;
    restartUnits = [ unit ];
  };
  secrets = config.sops.secrets;

  serveConfig = builtins.toFile "mfp-mcp-serve.json" (builtins.toJSON {
    TCP."443".HTTPS = true;
    Web."\${TS_CERT_DOMAIN}:443".Handlers."/".Proxy = "http://127.0.0.1:8000";
    AllowFunnel."\${TS_CERT_DOMAIN}:443" = true;
  });

  # Both follow the sidecar: they live in its network namespace, and a
  # restarted sidecar is a new namespace (see modules/obsidian-mcp.nix).
  followSidecar = {
    bindsTo = [ "docker-mfp-mcp-ts.service" ];
    startLimitIntervalSec = 0;
    serviceConfig = {
      Restart = lib.mkForce "always";
      RestartSec = 5;
    };
  };
  hardening = [
    "--pids-limit=200"
    "--cap-drop=ALL"
    "--security-opt=no-new-privileges"
  ];
in
{
  # Personal: MyFitnessPal for Claude chat and phone. Three containers:
  #   mfp-mcp       the MCP server (mfp-mcp from PyPI); has no login of its own
  #   mfp-mcp-auth  OAuth gateway in front of it (mcp-auth-proxy, one password)
  #   mfp-mcp-ts    a tailnet node of its own with Funnel, like obsidian-mcp-ts
  # Public, the second such service on the host. Only the gateway is reachable
  # through Funnel; the server listens on the shared loopback.

  sops.secrets."mfp-mcp/auth-env" = secret "auth-env" "docker-mfp-mcp-auth.service";
  sops.secrets."mfp-mcp/ts-env" = secret "ts-env" "docker-mfp-mcp-ts.service";

  users.users.mfp-mcp = {
    isSystemUser = true;
    uid = serverUid;
    group = "mfp-mcp";
  };
  users.groups.mfp-mcp.gid = serverUid;
  users.users.mfp-mcp-auth = {
    isSystemUser = true;
    uid = authUid;
    group = "mfp-mcp-auth";
  };
  users.groups.mfp-mcp-auth.gid = authUid;

  systemd.tmpfiles.rules = [
    "d ${root}           0755 root         root         -"
    # Session cookie, food cache, the installed server.
    "d ${root}/data      0700 mfp-mcp      mfp-mcp      -"
    # OAuth signing keys and issued tokens.
    "d ${root}/auth      0700 mfp-mcp-auth mfp-mcp-auth -"
    "d ${root}/tailscale 0700 root         root         -"
  ];

  systemd.services.docker-mfp-mcp = followSidecar;
  systemd.services.docker-mfp-mcp-auth = followSidecar;
  systemd.services.docker-mfp-mcp-ts.upholds = [
    "docker-mfp-mcp.service"
    "docker-mfp-mcp-auth.service"
  ];

  virtualisation.oci-containers.containers.mfp-mcp-ts = {
    image = "tailscale/tailscale:${tailscaleVersion}";
    autoStart = true;
    environment = {
      TS_HOSTNAME = node;
      TS_STATE_DIR = "/var/lib/tailscale";
      TS_USERSPACE = "true";
      TS_SERVE_CONFIG = "/config/serve.json";
      TS_AUTH_ONCE = "true";
    };
    environmentFiles = [ secrets."mfp-mcp/ts-env".path ]; # TS_AUTHKEY
    volumes = [
      "${root}/tailscale:/var/lib/tailscale"
      "${serveConfig}:/config/serve.json:ro"
    ];
    extraOptions = hardening ++ [
      "--memory=128m"
      "--health-cmd=tailscale status --peers=false"
      "--health-interval=30s"
      "--health-start-period=30s"
    ];
  };

  virtualisation.oci-containers.containers.mfp-mcp = {
    image = "ghcr.io/astral-sh/uv:${uvVersion}-python3.13-bookworm-slim";
    autoStart = true;
    dependsOn = [ "mfp-mcp-ts" ];
    user = "${toString serverUid}:${toString serverUid}";
    environment = {
      # The cookie is read from $HOME/.config/myfitnesspal-mcp/cookies.json
      # and rewritten by the server whenever MFP renews the session.
      HOME = "/data";
      MFP_MCP_DATA_DIR = "/data/cache";
      UV_CACHE_DIR = "/data/uv-cache";
      UV_TOOL_DIR = "/data/uv-tools";
      UV_TOOL_BIN_DIR = "/data/bin";
      TZ = config.time.timeZone;
    };
    volumes = [ "${root}/data:/data" ];
    # Install once into /data, then replace the shell with the server: `uvx`
    # would stay as its parent and hold about 330 MB.
    cmd = [
      "sh"
      "-c"
      "uv tool install -q mfp-mcp==${mfpVersion} && exec /data/bin/mfp-mcp --http --host 127.0.0.1 --port 8484"
    ];
    extraOptions = hardening ++ [
      "--network=container:mfp-mcp-ts"
      "--memory=256m"
      "--health-cmd=python -c \"import socket; socket.create_connection(('127.0.0.1', 8484), 2)\""
      "--health-interval=30s"
      "--health-start-period=120s"
    ];
  };

  virtualisation.oci-containers.containers.mfp-mcp-auth = {
    image = "ghcr.io/sigbit/mcp-auth-proxy:${authProxyVersion}";
    autoStart = true;
    dependsOn = [ "mfp-mcp-ts" ];
    user = "${toString authUid}:${toString authUid}";
    environment = {
      EXTERNAL_URL = "https://${node}.${tailnet}";
      # TLS ends in the Tailscale container.
      NO_AUTO_TLS = "true";
      LISTEN = "127.0.0.1:8000";
      TRUSTED_PROXIES = "127.0.0.1/32"; # a bare address makes it panic
      DATA_PATH = "/data";
    };
    environmentFiles = [ secrets."mfp-mcp/auth-env".path ]; # PASSWORD
    volumes = [ "${root}/auth:/data" ];
    # Base URL only: the gateway appends the request path (/mcp) itself.
    cmd = [ "http://127.0.0.1:8484" ];
    extraOptions = hardening ++ [
      "--network=container:mfp-mcp-ts"
      "--memory=128m"
      "--health-cmd=curl -fs -o /dev/null http://127.0.0.1:8000/.well-known/oauth-authorization-server"
      "--health-interval=30s"
      "--health-start-period=30s"
    ];
  };
}
