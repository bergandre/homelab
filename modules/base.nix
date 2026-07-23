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
  security.sudo.wheelNeedsPassword = true;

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
