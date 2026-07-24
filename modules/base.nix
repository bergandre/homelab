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

  # --- ssh, hardened ---
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  # --- network ---
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 22 ];
    # Everything else (GitLab UI etc.) is reached over the Tailscale interface.
    trustedInterfaces = [ "tailscale0" ];
  };
  services.tailscale.enable = true;

  # --- container runtime ---
  virtualisation.docker.enable = true;
  virtualisation.oci-containers.backend = "docker";

  # --- basics ---
  environment.systemPackages = with pkgs; [ git htop tmux nvd ];
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  # Keep old generations for rollback, but don't hoard forever:
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };
}
