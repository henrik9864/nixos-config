{...}: {
  flake.modules.nixos.vmBackup = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.services.vmBackup;
    host = config.services.vmHost;
    vg = host.volumeGroup;
    vms = lib.filterAttrs (_: vm: vm.backup.enable) host.vms;
  in {
    options.services.vmBackup = {
      enable = lib.mkEnableOption "scheduled backups of VM volumes";
      mountPoint = lib.mkOption {
        type = lib.types.str;
        description = "Mounted filesystem that must be present before a backup runs";
        example = "/HDD16";
      };
      directory = lib.mkOption {
        type = lib.types.str;
        default = "${cfg.mountPoint}/vm-backups";
        defaultText = "<mountPoint>/vm-backups";
        description = "Directory the backups are written to";
      };
    };

    config = lib.mkIf cfg.enable {
      systemd.services = lib.mapAttrs' (name: vm:
        lib.nameValuePair "vm-backup-${name}" {
          description = "Back up the disks of ${name}";
          startAt = vm.backup.interval;
          path = [config.virtualisation.libvirtd.package pkgs.lvm2.bin pkgs.zstd pkgs.util-linux pkgs.findutils];
          serviceConfig = {
            Type = "oneshot";
            Nice = 10;
            IOSchedulingClass = "idle";
          };
          script = ''
            set -o pipefail
            umask 077
            exec 9>/run/vm-backup.lock
            flock 9
            mountpoint -q ${lib.escapeShellArg cfg.mountPoint}
            mkdir -p ${lib.escapeShellArg cfg.directory}
            stamp=$(date +%Y%m%d-%H%M%S)

            snapshot=""
            frozen=""
            cleanup() {
              if [ -n "$frozen" ]; then virsh domfsthaw "$frozen" || true; fi
              if [ -n "$snapshot" ]; then lvremove -y "$snapshot" || true; fi
            }
            trap cleanup EXIT

            backup() {
              local vm=$1 volume=$2
              local target=${lib.escapeShellArg cfg.directory}/$vm-$volume
              if virsh domfsfreeze "$vm" >/dev/null 2>&1; then frozen=$vm; fi
              lvcreate -s -kn -n "nixbackup-$volume" "${vg}/$volume"
              snapshot="${vg}/nixbackup-$volume"
              if [ -n "$frozen" ]; then
                virsh domfsthaw "$frozen"
                frozen=""
              fi
              lvchange -ay "$snapshot"
              zstd -q -T4 -o "$target-$stamp.raw.zst.partial" < "/dev/$snapshot"
              mv "$target-$stamp.raw.zst.partial" "$target-$stamp.raw.zst"
              lvremove -y "$snapshot"
              snapshot=""
              find ${lib.escapeShellArg cfg.directory} -maxdepth 1 -type f -name "$vm-$volume-*.raw.zst" \
                | sort -r | tail -n +${toString (vm.backup.keep + 1)} | xargs -r rm --
            }

            ${lib.concatMapStrings (d: ''
                backup ${lib.escapeShellArg name} ${lib.escapeShellArg d.volume}
              '')
              vm.disks}
          '';
        })
      vms;
    };
  };
}
