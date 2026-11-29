{
  config,
  inputs,
  ...
}: let
  inherit (config.flake.modules) nixos;
in {
  configurations.nixos.nixos-pve.module = {
    config,
    pkgs,
    ...
  }: {
    nixpkgs.hostPlatform = "x86_64-linux";
    nixpkgs.overlays = [inputs.proxmox-nixos.overlays.x86_64-linux];
    imports = [
      inputs.proxmox-nixos.nixosModules.proxmox-ve
      nixos.sshKeys
      nixos.ip
      nixos.zsh
      ./hardware-configuration.nix
    ];

    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = true;

    nix.settings = {
      substituters = ["https://cache.saumon.network/proxmox-nixos"];
      trusted-public-keys = ["proxmox-nixos:D9RYSWpQQC/msZUWphOY2I5RLH5Dd6yQcaHIuug7dWM="];
    };

    system.sshKeys.enable = true;
    system.zsh.enable = true;

    networking.hostName = "nixos-pve";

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

    services.proxmox-ve = {
      enable = true;
      ipAddress = config.system.ip.address;
      bridges = ["vmbr0"];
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
    ];

    system.stateVersion = "26.05";
  };
}
