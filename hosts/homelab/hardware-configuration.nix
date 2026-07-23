# PLACEHOLDER.
# nixos-anywhere generates the real one during install (--generate-hardware-config),
# or copy it from /etc/nixos/hardware-configuration.nix after a manual install.
# It must define boot.initrd kernel modules for your hardware.
{ ... }:
{
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  nixpkgs.hostPlatform = "x86_64-linux";
}
