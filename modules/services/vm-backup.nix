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
    volumes = lib.concatLists (lib.mapAttrsToList (name: vm:
      map (d: {
        vm = name;
        inherit (d) volume;
      })
      vm.disks)
    host.vms);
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
      interval = lib.mkOption {
        type = lib.types.str;
        default = "weekly";
        description = "How often to run (systemd calendar format)";
      };
      keep = lib.mkOption {
        type = lib.types.ints.positive;
        default = 3;
        description = "Number of backups to keep per volume";
      };
    };

    config = lib.mkIf cfg.enable {
      systemd.services.vm-backup = {
        description = "Back up VM volumes";
        startAt = cfg.interval;
        path = [config.virtualisation.libvirtd.package pkgs.lvm2.bin pkgs.zstd pkgs.util-linux pkgs.findutils];
        serviceConfig = {
          Type = "oneshot";
          Nice = 10;
          IOSchedulingClass = "idle";
        };
        script = ''
          set -o pipefail
          umask 077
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
              | sort -r | tail -n +${toString (cfg.keep + 1)} | xargs -r rm --
          }

          ${lib.concatMapStrings (v: ''
              backup ${lib.escapeShellArg v.vm} ${lib.escapeShellArg v.volume}
            '')
            volumes}
        '';
      };
    };
  };
}
