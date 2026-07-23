{ config, pkgs, ... }:
{
  networking.hostName = "homelab";
  time.timeZone = "Europe/Riga";

  # Headless: the RX 5700 XT is only there because the CPU has no iGPU.
  # No desktop, no display manager.

  system.stateVersion = "26.05"; # never change after first install
}
