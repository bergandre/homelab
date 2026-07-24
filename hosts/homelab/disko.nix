# Declarative partitioning. Applied ONCE by nixos-anywhere at install time.
# Layout: Kingston V300 120 GB = the only disk. ESP + one ext4 root, everything
# (Nix store, Docker images, container volumes) lives on that root. There is no
# second drive, so no scratch or backup fileSystems entry follows this file.
{
  disko.devices.disk.system = {
    type = "disk";
    # by-id, not /dev/sda: sdX ordering is not stable across boots and this
    # config wipes whatever it points at. Derived from the installer's lsblk
    # (KINGSTON SV300S37A120G, serial 50026B774609ECB4); VERIFY it resolves
    # before installing:
    #   ssh nixos@192.168.0.92 ls -l /dev/disk/by-id/ | grep -i kingston
    device = "/dev/disk/by-id/ata-KINGSTON_SV300S37A120G_50026B774609ECB4";
    content = {
      type = "gpt";
      partitions = {
        esp = {
          size = "512M";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };
}
