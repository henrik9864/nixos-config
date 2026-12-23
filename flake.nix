{
  description = "My NixOS configuration";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-heavy.url = "github:NixOS/nixpkgs/a349d4b3ce421fa2a68b233bf13609665ebf0884";
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/bd6bee82c917133a4992ed83e11306806a46a274";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:vic/import-tree";
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.0.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hyprland = {
      url = "github:hyprwm/Hyprland/v0.55.2";
    };
    nixvirt = {
      url = "github:AshleyYakeley/NixVirt/v0.6.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixvim = {
      url = "github:nix-community/nixvim/nixos-26.05"; # pinned to match nixpkgs
      inputs.nixpkgs.follows = "nixpkgs"; # use same nixpkgs
    };
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    hengine = {
      url = "git+http://nixos-git:3000/henrik/henginev6.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    anthropic-skills = {
      url = "github:anthropics/skills";
      flake = false;
    };
    pi-skills = {
      url = "github:badlogic/pi-skills";
      flake = false;
    };
  };
  outputs = inputs: let
    hostFiles = root:
      builtins.filter builtins.pathExists
      (map (dir: root + "/${dir}/configuration.nix") (builtins.attrNames (builtins.readDir root)));
  in
    inputs.flake-parts.lib.mkFlake {inherit inputs;} {
      imports = [(inputs.import-tree ./modules)] ++ hostFiles ./hosts ++ hostFiles ./hosts/vms;
    };
}
