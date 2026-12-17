{ config, pkgs, ... }:
{
  # --- user ---
  users.users.ops = {
    isNormalUser = true;
    extraGroups = [ "wheel" "docker" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII4lxVb0JAX9YyaB2cYErgRmAAvkYJjb+8/U6X/dQSNL supernova.apex@proton.me"
    ];
  };
  # IaC purity: users and their keys come only from this file.
  users.mutableUsers = false;
  # ops has an SSH key but no password (mutableUsers = false means none can be
  # set by hand). Requiring a sudo password would therefore lock out the ONLY
  # admin path: `nixos-rebuild --target-host ops@homelab --use-remote-sudo`,
  # and console login too. Access is already gated by key-only SSH
  # (PasswordAuthentication = false, PermitRootLogin = no); a sudo password on
  # top of that guards nothing and just breaks deploys. Revisit if a real
  # secret (hashedPasswordFile via sops-nix) is ever introduced for ops.
  security.sudo.wheelNeedsPassword = false;

  # Break-glass console account: keyboard + monitor on the box, no network
  # needed. Password-only and barred from SSH (AllowUsers below), so losing
  # the ops key is recoverable without an installer USB.
  users.users.admin = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    hashedPasswordFile = config.sops.secrets.admin-password-hash.path;
  };

  # --- secrets ---
  sops.defaultSopsFile = ../secrets/homelab.yaml;
  # The host decrypts with its own SSH host key; recipients live in .sops.yaml.
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  # neededForUsers: decrypted before users are created, otherwise the first
  # activation would set up admin with no password at all.
  sops.secrets.admin-password-hash.neededForUsers = true;

  # --- ssh, hardened ---
  services.openssh = {
    enable = true;
    settings = {
      AllowUsers = [ "ops" ];
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  # --- network ---
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 22 ];
    # Everything else is reached over the Tailscale interface.
    trustedInterfaces = [ "tailscale0" ];
  };
  services.tailscale.enable = true;

  # --- container runtime ---
  virtualisation.docker.enable = true;
  virtualisation.oci-containers.backend = "docker";

  # --- basics ---
  # ghostty.terminfo: the workstation's terminal; without it ncurses tools
  # (sudo -i, htop, tmux) fail with "unknown terminal type".
  environment.systemPackages = with pkgs; [ git htop tmux nvd ghostty.terminfo btop vim fastfetch yt-dlp ffmpeg-headless ];
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  # Deploys push locally built (unsigned) paths as ops. ops already has
  # passwordless sudo, so trusting it with the daemon grants nothing new.
  nix.settings.trusted-users = [ "root" "ops" ];
  # Keep old generations for rollback, but don't hoard forever:
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };
}
