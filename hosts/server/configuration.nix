{config, ...}: let
  inherit (config.flake.modules) nixos;
in {
  configurations.nixos.nixos-server.module = {
    lib,
    pkgs,
    ...
  }: {
    nixpkgs.hostPlatform = "x86_64-linux";
    imports = [
      nixos.sshKeys
      nixos.ip
      nixos.zsh
      nixos.vmHost
      nixos.vmBackup
      nixos.nas
      ./hardware-configuration.nix
    ];

    boot.loader.systemd-boot.enable = true;
    boot.loader.systemd-boot.configurationLimit = 5;
    boot.loader.efi.canTouchEfiVariables = true;

    boot.kernelModules = ["sp5100_tco"];
    systemd.settings.Manager.RuntimeWatchdogSec = "60s";

    system.sshKeys.enable = true;
    system.zsh.enable = true;

    networking.hostName = "nixos-server";

    systemd.network.links."10-nic0" = {
      matchConfig.PermanentMACAddress = "9c:6b:00:ae:aa:dc";
      linkConfig.Name = "nic0";
    };

    networking.bridges.vmbr0.interfaces = ["nic0"];

    system.ip = {
      enable = true;
      interface = "vmbr0";
      address = "192.168.10.24";
      gateway = "192.168.10.1";
    };

    networking.interfaces.vmbr0.ipv4.addresses = lib.mkAfter [
      {
        address = "192.168.10.196";
        prefixLength = 24;
      }
    ];

    services.vmHost = {
      enable = true;
      admins = ["henrik"];
    };

    services.nas = {
      enable = true;
      pool = "HDD16";
      hostId = "4eee6a61";
      network = "192.168.10.0/24";
      shares.Share = {
        nfs = {
          enable = true;
          clients = ["192.168.10.106" "192.168.10.164"];
          options = ["rw" "sync" "no_subtree_check" "all_squash" "anonuid=3001" "anongid=3000"];
        };
        smb = {
          enable = false;
          settings = {
            "valid users" = "henrik";
            "force user" = "nas";
            "force group" = "nas";
          };
        };
      };
      shares.LLM.nfs = {
        enable = true;
        clients = ["192.168.10.164"];
      };
    };

    users.users.nas = {
      isSystemUser = true;
      uid = 3001;
      group = "nas";
    };
    users.groups.nas.gid = 3000;

    services.vmBackup = {
      enable = true;
      mountPoint = "/HDD16";
    };

    services.tailscale.enable = true;

    time.timeZone = "Europe/Oslo";

    users.users.henrik = {
      isNormalUser = true;
      extraGroups = ["wheel"];
      shell = pkgs.zsh;
    };

    environment.systemPackages = with pkgs; [
      vim
      wget
      git
      htop
      smartmontools
    ];

    system.stateVersion = "26.05";
  };
}
