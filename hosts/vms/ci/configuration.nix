{config, ...}: let
  inherit (config.flake.modules) nixos;
in {
  configurations.nixos.nixos-ci.module = {
    config,
    pkgs,
    ...
  }: let
    tokenFile = "/var/lib/forgejo-runner-token";
  in {
    nixpkgs.hostPlatform = "x86_64-linux";
    imports = [
      nixos.sshKeys
      nixos.nixCache
      nixos.ip
      nixos.vm
      nixos.vmDisk
      nixos.zsh
    ];

    networking.hostName = "nixos-ci";

    system.sshKeys.enable = true;
    system.nixCache.enable = true;
    system.zsh.enable = true;

    system.ip = {
      enable = true;
      interface = "lan0";
      macAddress = "bc:24:11:c1:00:64";
      address = "192.168.10.64";
      gateway = "192.168.10.1";
    };

    system.vm = {
      enable = true;
      memory = 8192;
      cores = 4;
      disks = [{volume = "vm-ci-disk-0";}];
      backup.enable = false;
    };

    services.gitea-actions-runner = {
      package = pkgs.forgejo-runner;
      instances.ci = {
        enable = true;
        name = config.networking.hostName;
        url = "http://nixos-git:3000";
        inherit tokenFile;
        labels = ["nix:host"];
        hostPackages = with pkgs; [
          bash
          config.nix.package
          coreutils
          curl
          findutils
          gawk
          gitMinimal
          gnugrep
          gnused
          gnutar
          gzip
          nodejs
        ];
      };
    };
    systemd.services.gitea-runner-ci.unitConfig.ConditionPathExists = tokenFile;

    nix.gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };

    time.timeZone = "Europe/Oslo";

    users.users.henrik = {
      isNormalUser = true;
      extraGroups = ["wheel"];
      shell = pkgs.zsh;
    };

    security.sudo.wheelNeedsPassword = false;

    environment.systemPackages = with pkgs; [
      vim
      git
      htop
    ];

    system.stateVersion = "26.05";
  };
}
