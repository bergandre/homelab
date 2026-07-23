{
  description = "homelab - corp-environment simulator, one host";

  inputs = {
    # Current stable; bump deliberately when 26.11 lands.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, disko, sops-nix }: {
    nixosConfigurations.homelab = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        disko.nixosModules.disko
        sops-nix.nixosModules.sops
        ./hosts/homelab/disko.nix
        ./hosts/homelab/hardware-configuration.nix
        ./hosts/homelab/configuration.nix
        ./modules/base.nix
        ./modules/gitlab.nix
      ];
    };
  };
}
