{...}: {
  flake.modules.nixos.vmDisk = {
    config,
    lib,
    modulesPath,
    pkgs,
    ...
  }: {
    imports = [(modulesPath + "/profiles/qemu-guest.nix")];

    boot.loader.grub.enable = true;
    boot.loader.grub.device = "/dev/sda";
    boot.initrd.availableKernelModules = ["ata_piix" "uhci_hcd" "virtio_pci" "virtio_scsi" "sd_mod"];
    boot.growPartition = true;

    fileSystems."/" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "ext4";
      autoResize = true;
    };

    system.build.vmDisk = import (modulesPath + "/../lib/make-disk-image.nix") {
      inherit config lib pkgs;
      name = "${config.networking.hostName}-disk";
      baseName = config.networking.hostName;
      copyChannel = false;
    };
  };
}
