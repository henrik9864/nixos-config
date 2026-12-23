{...}: {
  flake.modules.nixos.nas = {
    config,
    lib,
    pkgs,
    utils,
    ...
  }: let
    cfg = config.services.nas;
    nfsShares = lib.filterAttrs (_: s: s.nfs.enable) cfg.shares;
    smbShares = lib.filterAttrs (_: s: s.smb.enable) cfg.shares;
    alert = pkgs.writeShellScript "nas-alert" ''
      ${cfg.alertCommand}
    '';
  in {
    options.services.nas = {
      enable = lib.mkEnableOption "importing a ZFS pool and serving its shares";
      pool = lib.mkOption {
        type = lib.types.str;
        description = "Name of the existing ZFS pool";
        example = "HDD16";
      };
      hostId = lib.mkOption {
        type = lib.types.strMatching "[0-9a-f]{8}";
        description = "Fixed host ID that ZFS uses to detect a pool in use by another system";
      };
      arcMaxGiB = lib.mkOption {
        type = lib.types.ints.positive;
        default = 8;
        description = "Upper limit for the ZFS read cache in GiB";
      };
      network = lib.mkOption {
        type = lib.types.str;
        description = "Network allowed to use the shares";
        example = "192.168.10.0/24";
      };
      alertCommand = lib.mkOption {
        type = lib.types.lines;
        default = "${pkgs.util-linux}/bin/logger -p daemon.alert -t nas-alert";
        defaultText = "log to the journal as nas-alert";
        description = "Shell command that receives drive and pool warnings on stdin";
      };
      shares = lib.mkOption {
        default = {};
        description = "Shares to serve";
        type = lib.types.attrsOf (lib.types.submodule ({name, ...}: {
          options = {
            path = lib.mkOption {
              type = lib.types.str;
              default = "/${cfg.pool}/${name}";
              defaultText = "/<pool>/<name>";
              description = "Location of the data in the pool";
            };
            mountPoint = lib.mkOption {
              type = lib.types.str;
              default = "/mnt/${cfg.pool}/${name}";
              defaultText = "/mnt/<pool>/<name>";
              description = "Path presented to clients";
            };
            nfs = {
              enable = lib.mkEnableOption "NFS for this share";
              clients = lib.mkOption {
                type = lib.types.nonEmptyListOf lib.types.str;
                default = [cfg.network];
                defaultText = "the whole NAS network";
                description = "Addresses or networks allowed to mount this share";
              };
              options = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = ["rw" "sync" "no_subtree_check"];
                description = "NFS export options";
              };
            };
            smb = {
              enable = lib.mkEnableOption "SMB for this share";
              settings = lib.mkOption {
                type = lib.types.attrsOf (lib.types.oneOf [lib.types.str lib.types.int lib.types.bool]);
                default = {};
                description = "Extra Samba settings for this share";
              };
            };
          };
        }));
      };
    };

    config = lib.mkIf cfg.enable {
      boot.supportedFilesystems.zfs = true;
      boot.zfs.forceImportRoot = false;
      boot.extraModprobeConfig = "options zfs zfs_arc_max=${toString (cfg.arcMaxGiB * 1024 * 1024 * 1024)}";
      networking.hostId = cfg.hostId;

      services.smartd = {
        enable = true;
        notifications.mail = {
          enable = true;
          mailer = "${alert}";
        };
      };
      services.zfs.zed.settings = {
        ZED_EMAIL_ADDR = ["root"];
        ZED_EMAIL_PROG = "${alert}";
        ZED_EMAIL_OPTS = "";
      };

      boot.zfs.extraPools = [cfg.pool];

      services.zfs.autoScrub = {
        enable = true;
        interval = "monthly";
        pools = [cfg.pool];
      };

      services.sanoid = {
        enable = true;
        datasets.${cfg.pool} = {
          recursive = true;
          autosnap = true;
          autoprune = true;
          hourly = 0;
          daily = 14;
          weekly = 4;
          monthly = 3;
          yearly = 0;
        };
      };

      systemd.mounts = map (s: {
        what = s.path;
        where = s.mountPoint;
        type = "none";
        options = "bind";
        requires = ["zfs-import-${cfg.pool}.service"];
        after = ["zfs-import-${cfg.pool}.service" "zfs-mount.service"];
        wantedBy = ["multi-user.target"];
      }) (lib.attrValues cfg.shares);

      services.nfs.server = lib.mkIf (nfsShares != {}) {
        enable = true;
        mountdPort = 20048;
        lockdPort = 32803;
        statdPort = 32765;
        exports = lib.concatStrings (lib.imap1 (index: s: ''
          ${s.mountPoint} ${lib.concatMapStringsSep " " (client: "${client}(${lib.concatStringsSep "," (s.nfs.options ++ ["mountpoint" "fsid=${toString index}"])})") s.nfs.clients}
        '') (lib.attrValues nfsShares));
      };
      systemd.services.nfs-server.after = map (s: "${utils.escapeSystemdPath s.mountPoint}.mount") (lib.attrValues nfsShares);
      networking.firewall = lib.mkIf (nfsShares != {}) {
        allowedTCPPorts = [111 2049 20048 32765 32803];
        allowedUDPPorts = [111 2049 20048 32765 32803];
      };

      services.samba = lib.mkIf (smbShares != {}) {
        enable = true;
        openFirewall = true;
        settings =
          {
            global = {
              "server min protocol" = "SMB2";
              "map to guest" = "never";
              "hosts allow" = "${cfg.network} 127.0.0.1";
              "hosts deny" = "0.0.0.0/0";
            };
          }
          // lib.mapAttrs (_: s:
            {
              path = s.mountPoint;
              browseable = "yes";
              "read only" = "no";
            }
            // s.smb.settings)
          smbShares;
      };
      systemd.services.samba-smbd = lib.mkIf (smbShares != {}) {
        unitConfig.RequiresMountsFor = map (s: s.mountPoint) (lib.attrValues smbShares);
      };
    };
  };
}
