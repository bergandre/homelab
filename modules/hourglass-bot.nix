{ config, pkgs, hourglass-bot, ... }:
let
  # The session was created by telethon 1.45 (schema v8); nixpkgs' 1.42 cannot
  # read it. Drop this override once nixpkgs reaches >= 1.45.
  telethonVersion = "1.45.0";
  python = (pkgs.python3.override {
    packageOverrides = _: super: {
      telethon = super.telethon.overridePythonAttrs (old: {
        version = telethonVersion;
        # 1.45 builds with hatchling instead of setuptools.
        build-system = (old.build-system or [ ]) ++ [ super.hatchling ];
        # The sdist declares a hatch hook (code generation) but omits its script;
        # the generated code is already included, so drop the declaration.
        postPatch = (old.postPatch or "") + ''
          sed -i '/^\[tool.hatch.build.hooks.custom\]/d' pyproject.toml
        '';
        doCheck = false; # sdist ships no tests
        pythonImportsCheck = [ "telethon" ];
        # PyPI sdist, not the git tag: only the release ships the generated
        # telethon.tl.functions/types modules.
        src = pkgs.fetchPypi {
          pname = "telethon";
          version = telethonVersion;
          hash = "sha256-TLeuJpuKudrZ/EkLhZ8LwviFEh6ZD1sgQHsfqg2yodk=";
        };
      });
    };
  }).withPackages (ps: with ps; [ telethon httpx pyyaml python-dotenv ]);
  secrets = config.sops.secrets;
  bot = {
    owner = "hourglass";
    restartUnits = [ "hourglass-bot.service" ];
  };
in
{
  # Personal Telegram userbot, not part of the corp simulator. A plain systemd
  # service rather than a container: no image to build, and MemoryMax gives the
  # same hard limit as --memory.

  sops.secrets."hourglass/env" = bot // { sopsFile = ../secrets/hourglass.yaml; key = "env"; };
  sops.secrets."hourglass/profile" = bot // { sopsFile = ../secrets/hourglass.yaml; key = "profile"; };
  # Telegram login for the whole account: treat like a private key.
  sops.secrets."hourglass/session" = bot // {
    sopsFile = ../secrets/hourglass-session.bin;
    format = "binary";
  };

  users.users.hourglass = {
    isSystemUser = true;
    group = "hourglass";
  };
  users.groups.hourglass = { };

  systemd.services.hourglass-bot = {
    description = "Hourglass registration bot";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    environment = {
      STATE_DIR = "/var/lib/hourglass-bot";
      PROFILE = secrets."hourglass/profile".path;
      PYTHONUNBUFFERED = "1"; # log lines reach the journal immediately
    };
    # Telethon rewrites its session file, so it needs a writable copy. Seeded
    # once; after that the state dir is the source of truth.
    preStart = ''
      if [ ! -e "$STATE_DIRECTORY/hourglass.session" ]; then
        install -m 600 ${secrets."hourglass/session".path} "$STATE_DIRECTORY/hourglass.session"
      fi
    '';
    serviceConfig = {
      User = "hourglass";
      Group = "hourglass";
      ExecStart = "${python}/bin/python ${hourglass-bot}/bot.py";
      EnvironmentFile = secrets."hourglass/env".path;
      StateDirectory = "hourglass-bot";
      StateDirectoryMode = "0700";
      Restart = "always";
      RestartSec = 30;
      MemoryMax = "256M";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
    };
  };
}
