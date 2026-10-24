{ config, pkgs, ... }:
let
  gitlabVersion = "18.2.1-ce.0"; # pin; bump deliberately, read release notes
  dataDir = "/srv/gitlab";
in
{
  systemd.tmpfiles.rules = [
    # ":" = mode applies only on creation. Omnibus chmods these itself (git
    # must traverse them); re-enforcing 0750 on every activation locked git
    # out of its own logs and turned every request into a 500.
    "d ${dataDir}/config :0750 root root -"
    "d ${dataDir}/logs   :0750 root root -"
    "d ${dataDir}/data   :0750 root root -"
    # /backup is a plain directory on the one and only disk, NOT a separate
    # drive. Anything left here dies with the Kingston. It is a staging area:
    # the dump still has to be copied off this host to count as a backup.
    "d /backup/gitlab    0750 root root -"
  ];

  virtualisation.oci-containers.containers.gitlab = {
    image = "gitlab/gitlab-ce:${gitlabVersion}";
    autoStart = true;
    ports = [
      "127.0.0.1:8929:8929" # HTTP; expose later via reverse proxy / Tailscale
      "127.0.0.1:2424:22"   # git over SSH (host's port 22 is taken by sshd)
    ];
    volumes = [
      "${dataDir}/config:/etc/gitlab"
      "${dataDir}/logs:/var/log/gitlab"
      "${dataDir}/data:/var/opt/gitlab"
      "/backup/gitlab:/var/opt/gitlab/backups"
    ];
    environment = {
      GITLAB_OMNIBUS_CONFIG = ''
        external_url 'https://gitlab.glava7.eu'
        nginx['listen_port'] = 8929
        nginx['listen_https'] = false  # TLS terminates at Caddy
        gitlab_rails['gitlab_shell_ssh_port'] = 2424

        # ---- memory diet: load-bearing on a 16 GB host, do not remove ----
        puma['worker_processes'] = 2
        sidekiq['concurrency'] = 10
        prometheus_monitoring['enable'] = false
        postgresql['shared_buffers'] = "256MB"

        gitlab_rails['backup_path'] = "/var/opt/gitlab/backups"
        gitlab_rails['backup_keep_time'] = 604800
      '';
    };
    extraOptions = [
      "--memory=5g"
      "--shm-size=256m"
      "--hostname=gitlab.glava7.eu"
    ];
  };
}
