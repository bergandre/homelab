{ config, pkgs, ... }:
{
  networking.hostName = "homelab";
  time.timeZone = "Europe/Riga";

  # Bootloader. This MUST live here and not in hardware-configuration.nix:
  # nixos-anywhere regenerates that file with nixos-generate-config on every
  # install and overwrites whatever was in it. Putting these two lines there
  # is what made the first install attempt fail with "you must set
  # boot.loader.grub.devices" — the settings were simply gone by build time.
  #
  # Requires the host to be booted in UEFI mode; systemd-boot does not exist
  # for legacy BIOS. disko.nix creates the matching EF00 ESP at /boot.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # Old generations stay bootable but each one pins a full closure. On a 120 GB
  # single disk that is a capacity decision, not just tidiness.
  boot.loader.systemd-boot.configurationLimit = 10;

  # Headless: the RX 5700 XT is only there because the CPU has no iGPU.
  # No desktop, no display manager.

  system.stateVersion = "26.05"; # never change after first install
}
