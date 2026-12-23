{config, ...}: let
  inherit (config.flake.modules) nixos;
in {
  configurations.nixos.nixos-build.module = {pkgs, ...}: {
    nixpkgs.hostPlatform = "x86_64-linux";
    imports = [
      nixos.sshKeys
      nixos.nixCache
      nixos.ip
      nixos.vm
      nixos.zsh
      ./hardware-configuration.nix
    ];

    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = true;

    networking.hostName = "nixos-build";

    system.sshKeys.enable = true;
    system.nixCache.enable = true;
    system.zsh.enable = true;

    system.ip = {
      enable = true;
      interface = "lan0";
      macAddress = "bc:24:11:61:09:63";
      address = "192.168.10.60";
      gateway = "192.168.10.1";
    };

    system.vm = {
      enable = true;
      memory = 16000;
      cores = 16;
      firmware = "uefi";
      disks = [{volume = "vm-200-disk-0";}];
    };

    time.timeZone = "Europe/Oslo";

    users.users.henrik = {
      isNormalUser = true;
      extraGroups = ["wheel"];
      shell = pkgs.zsh;
      packages = with pkgs; [
        tree
      ];
    };

    security.sudo.wheelNeedsPassword = false;

    environment.systemPackages = with pkgs; [
      vim
      wget
      git
      htop
    ];

    system.stateVersion = "25.11";
  };
}
