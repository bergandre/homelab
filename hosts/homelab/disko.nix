# Declarative partitioning. Applied ONCE by nixos-anywhere at install time.
# Layout: Samsung 840 Evo 250 GB = system disk.
# The Kingston (scratch) and Seagate (backup) are added later as separate
# fileSystems entries once their /dev/disk/by-id paths are known.
{
  disko.devices.disk.system = {
    type = "disk";
    # IMPORTANT: replace with the real stable path before install:
    #   ls -l /dev/disk/by-id/ | grep -i samsung
    device = "/dev/disk/by-id/ata-Samsung_SSD_840_EVO_250GB_REPLACE_ME";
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
