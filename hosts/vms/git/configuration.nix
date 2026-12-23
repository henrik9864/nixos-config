{config, ...}: let
  inherit (config.flake.modules) nixos;
in {
  configurations.nixos.nixos-git.module = {
    config,
    pkgs,
    ...
  }: {
    nixpkgs.hostPlatform = "x86_64-linux";
    imports = [
      nixos.sshKeys
      nixos.nixCache
      nixos.ip
      nixos.vm
      nixos.vmDisk
      nixos.zsh
    ];

    networking.hostName = "nixos-git";

    system.sshKeys.enable = true;
    system.nixCache.enable = true;
    system.zsh.enable = true;

    system.ip = {
      enable = true;
      interface = "lan0";
      macAddress = "bc:24:11:c1:00:63";
      address = "192.168.10.63";
      gateway = "192.168.10.1";
    };

    system.vm = {
      enable = true;
      memory = 2048;
      cores = 2;
      disks = [{volume = "vm-git-disk-0";}];
      backup = {
        interval = "daily";
        keep = 7;
      };
    };

    services.forgejo = {
      enable = true;
      settings = {
        server = {
          DOMAIN = config.networking.hostName;
          ROOT_URL = "http://${config.networking.hostName}:3000/";
          HTTP_PORT = 3000;
        };
        service.DISABLE_REGISTRATION = true;
      };
    };

    networking.firewall.allowedTCPPorts = [3000];

    time.timeZone = "Europe/Oslo";

    users.users.henrik = {
      isNormalUser = true;
      extraGroups = ["wheel"];
      shell = pkgs.zsh;
    };

    security.sudo.wheelNeedsPassword = false;

    environment.systemPackages = [
      config.services.forgejo.package
      pkgs.vim
      pkgs.git
    ];

    system.stateVersion = "26.05";
  };
}
