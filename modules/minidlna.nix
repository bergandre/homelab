{ ... }:
let
  # The LAN NIC. DLNA is opened on this interface only (tailscale0 is already
  # trusted in base.nix); renaming the NIC silently closes the ports again.
  lanInterface = "enp34s0";
  mediaDir = "/srv/videos";
in
{
  # DLNA media server for TVs and players on the home LAN, the same server the
  # workstation ran. MiniDLNA is one small C process: no transcoding, no web
  # UI, the client plays the files as they are.
  #
  # Deliberate exception to Tailscale-only (decided 2026-12-12): DLNA clients
  # find servers by SSDP multicast, which does not cross the tailnet, so the
  # ports are opened to the LAN. Nothing is port-forwarded on the router.
  services.minidlna = {
    enable = true;
    settings = {
      # V = video only. Not under /home: /home/ops is 0700 and the
      # minidlna user could not read it.
      media_dir = [ "V,${mediaDir}" ];
      # Rescan when files are added, instead of every notify_interval.
      inotify = "yes";
    };
  };
  # No MemoryMax, by the user's decision (2026-12-12): 128M was OOM-killed a
  # minute after start (anon memory, cause unknown).
  systemd.services.minidlna.serviceConfig = {
    Restart = "always";
    RestartSec = "10s";
  };

  # ops writes (scp/rsync/yt-dlp), minidlna reads through the 0755 mode.
  systemd.tmpfiles.rules = [ "d ${mediaDir} 0755 ops users -" ];

  # Instead of services.minidlna.openFirewall, which opens on every interface.
  networking.firewall.interfaces.${lanInterface} = {
    allowedTCPPorts = [ 8200 ]; # HTTP: browsing and streaming
    allowedUDPPorts = [ 1900 ]; # SSDP: discovery
  };
}
