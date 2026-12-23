{
  config,
  inputs,
  lib,
  ...
}: let
  guests =
    lib.mapAttrs' (_: h: lib.nameValuePair h.config.networking.hostName (removeAttrs h.config.system.vm ["enable"]))
    (lib.filterAttrs (_: h: h.config.system.vm.enable or false) config.flake.nixosConfigurations);

  vmOptions = {
    memory = lib.mkOption {
      type = lib.types.ints.positive;
      description = "Memory in MiB";
      example = 8192;
    };
    cores = lib.mkOption {
      type = lib.types.ints.positive;
      description = "Number of virtual CPU cores";
      example = 4;
    };
    machine = lib.mkOption {
      type = lib.types.enum ["pc" "q35"];
      default = "pc";
      description = "QEMU machine type";
    };
    firmware = lib.mkOption {
      type = lib.types.enum ["bios" "uefi"];
      default = "bios";
      description = "Firmware used to boot the VM";
    };
    macAddress = lib.mkOption {
      type = lib.types.str;
      description = "MAC address of the VM's network card";
      example = "bc:24:11:00:00:01";
    };
    disks = lib.mkOption {
      type = lib.types.nonEmptyListOf (lib.types.submodule {
        options = {
          volume = lib.mkOption {
            type = lib.types.str;
            description = "Logical volume in the VM host's volume group";
            example = "vm-104-disk-0";
          };
          bus = lib.mkOption {
            type = lib.types.enum ["scsi" "virtio" "sata"];
            default = "scsi";
            description = "Bus the disk is attached to";
          };
        };
      });
      description = "Existing disks to attach; the first one is the boot disk";
    };
    autostart = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Start the VM when the VM host boots";
    };
    backup = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Include the VM in the VM host's scheduled backups";
      };
      interval = lib.mkOption {
        type = lib.types.str;
        default = "weekly";
        description = "How often to back up the VM (systemd calendar format)";
      };
      keep = lib.mkOption {
        type = lib.types.ints.positive;
        default = 3;
        description = "Number of backups to keep per disk";
      };
    };
  };
in {
  flake.modules.nixos.vm = {
    config,
    lib,
    ...
  }: let
    cfg = config.system.vm;
  in {
    options.system.vm =
      vmOptions
      // {
        enable = lib.mkEnableOption "running this host as a VM on the VM host";
      };
    config = lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = config.system.ip.macAddress or null != null;
          message = "system.vm needs system.ip.macAddress to be set";
        }
      ];
      system.vm.macAddress = lib.mkDefault config.system.ip.macAddress;
      services.qemuGuest.enable = true;
      boot.kernelParams = ["console=tty0" "console=ttyS0,115200"];
    };
  };

  flake.modules.nixos.vmHost = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.services.vmHost;

    uuidFor = name: let
      hash = builtins.hashString "sha256" "nixos-config-vm-${name}";
      part = start: len: builtins.substring start len hash;
    in "${part 0 8}-${part 8 4}-4${part 13 3}-8${part 17 3}-${part 20 12}";

    letters = lib.stringToCharacters "abcdefghijklmnopqrstuvwxyz";
    sourceOf = disk: "/dev/${cfg.volumeGroup}/${disk.volume}";

    diskFor = index: disk: {
      type = "block";
      device = "disk";
      driver = {
        name = "qemu";
        type = "raw";
        cache = "none";
        io = "native";
        discard = "unmap";
      };
      source.dev = sourceOf disk;
      target = {
        dev = "${
          if disk.bus == "virtio"
          then "vd"
          else "sd"
        }${builtins.elemAt letters index}";
        inherit (disk) bus;
      };
      boot =
        if index == 0
        then {order = 1;}
        else null;
    };

    domainFor = name: vm: {
      type = "kvm";
      inherit name;
      uuid = uuidFor name;
      memory = {
        count = vm.memory;
        unit = "MiB";
      };
      vcpu.count = vm.cores;
      os =
        {
          type = "hvm";
          arch = "x86_64";
          inherit (vm) machine;
        }
        // lib.optionalAttrs (vm.firmware == "uefi") {
          loader = {
            readonly = true;
            type = "pflash";
            path = "/run/libvirt/nix-ovmf/edk2-x86_64-code.fd";
          };
          nvram = {
            template = "/run/libvirt/nix-ovmf/edk2-i386-vars.fd";
            path = "/var/lib/libvirt/qemu/nvram/${name}_VARS.fd";
          };
        };
      features = {
        acpi = {};
        apic = {};
      };
      cpu = {
        mode = "host-passthrough";
        migratable = false;
        topology = {
          sockets = 1;
          inherit (vm) cores;
          threads = 1;
        };
      };
      clock.offset = "utc";
      on_poweroff = "destroy";
      on_reboot = "restart";
      on_crash = "destroy";
      devices = {
        disk = lib.imap0 diskFor vm.disks;
        controller = {
          type = "scsi";
          index = 0;
          model = "virtio-scsi";
        };
        interface = {
          type = "bridge";
          mac.address = vm.macAddress;
          source.bridge = cfg.bridge;
          model.type = "virtio";
          address =
            if vm.machine == "pc"
            then {
              type = "pci";
              domain = 0;
              bus = 0;
              slot = 18;
              function = 0;
            }
            else null;
        };
        channel = {
          type = "unix";
          target = {
            type = "virtio";
            name = "org.qemu.guest_agent.0";
          };
        };
        serial.type = "pty";
        console.type = "pty";
        input = {
          type = "tablet";
          bus = "usb";
        };
        graphics = {
          type = "vnc";
          autoport = true;
          listen = {
            type = "address";
            address = "127.0.0.1";
          };
        };
        video.model.type = "vga";
        rng = {
          model = "virtio";
          backend = {
            model = "random";
            source = "/dev/urandom";
          };
        };
      };
    };

    vmsType = lib.types.attrsOf (lib.types.submodule {
      options = vmOptions;
    });

    volumesOf = vm: map (d: d.volume) vm.disks;
  in {
    imports = [inputs.nixvirt.nixosModules.default];

    options.services.vmHost = {
      enable = lib.mkEnableOption "running every flake host with system.vm.enable as a libvirt VM";
      volumeGroup = lib.mkOption {
        type = lib.types.str;
        default = "pve";
        description = "LVM volume group that holds the VM disks";
      };
      bridge = lib.mkOption {
        type = lib.types.str;
        default = "vmbr0";
        description = "Network bridge the VMs are connected to";
      };
      admins = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Users allowed to manage the VMs";
      };
      vms = lib.mkOption {
        type = vmsType;
        internal = true;
        default = guests;
        defaultText = "all flake hosts with system.vm.enable";
        description = "Every VM this host runs";
      };
    };

    config = lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = lib.allUnique (lib.concatMap (vm: map sourceOf vm.disks) (lib.attrValues cfg.vms));
          message = "The same disk is attached to more than one VM";
        }
        {
          assertion = lib.allUnique (map (vm: lib.toLower vm.macAddress) (lib.attrValues cfg.vms));
          message = "Two VMs have the same MAC address";
        }
      ];

      virtualisation.libvirtd = {
        enable = true;
        onBoot = "ignore";
        onShutdown = "shutdown";
        dbus.enable = true;
      };

      users.users = lib.genAttrs cfg.admins (_: {extraGroups = ["libvirtd"];});

      environment.systemPackages = [pkgs.libvirt-dbus];

      services.cockpit = {
        enable = true;
        openFirewall = true;
        allowed-origins = map (host: "https://${host}:${toString config.services.cockpit.port}") [
          config.system.ip.address
          config.networking.hostName
          (lib.removePrefix "nixos-" config.networking.hostName)
        ];
        plugins = [pkgs.cockpit-machines];
      };

      virtualisation.libvirt = {
        enable = true;
        connections."qemu:///system".domains =
          lib.mapAttrsToList (name: vm: {
            definition = inputs.nixvirt.lib.domain.writeXML (domainFor name vm);
            active =
              if vm.autostart
              then true
              else null;
            restart = false;
          })
          cfg.vms;
      };

      systemd.services = {
        virtchd.enable = false;
        nixvirt = {
          after = ["libvirt-guests.service" "network.target"];
          path = [pkgs.lvm2.bin];
          preStart = lib.concatMapStrings (v: ''
            lvchange -ay -K ${lib.escapeShellArg "${cfg.volumeGroup}/${v}"}
          '') (lib.concatMap volumesOf (lib.attrValues cfg.vms));
        };
      };
    };
  };
}
