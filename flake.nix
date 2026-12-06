{
  description = "NixOS fleet configuration";

  inputs = {
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=v0.8.0";
    wallass = {
      url = "github:dotevaly/wallass";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    veila.url = "github:naurissteins/Veila";
    veila.inputs.nixpkgs.follows = "nixpkgs";

    nix-vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sable = {
      url = "git+https://git.sable.moe/SableClient/sable-next?ref=refs/tags/latest";
    };

    mikuboot = {
      url = "gitlab:evysgarden/mikuboot";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    mangowm = {
      url = "github:mangowm/mango";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      sops-nix,
      ...
    }@inputs:
    {
      nixosConfigurations = import ./lib/mk-hosts.nix {
        inherit nixpkgs inputs;

        commonModules = [
          home-manager.nixosModules.home-manager
          sops-nix.nixosModules.sops
          ./mods
        ];
      };
    };
}
