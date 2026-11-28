{
  description = "jagregory home-manager config";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # No stable Rex release yet; preview is the newest tagged channel.
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/preview.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, nixpkgs-unstable, home-manager, rex, ... }:
    let
      mkHome = system: username:
        home-manager.lib.homeManagerConfiguration {
          pkgs = nixpkgs.legacyPackages.${system};
          modules = [ ./home.nix rex.homeManagerModules.default ];
          extraSpecialArgs = {
            inherit username;
            unstable = nixpkgs-unstable.legacyPackages.${system};
          };
        };
    in {
      homeConfigurations = {
        jag = mkHome "aarch64-darwin" "jag";
        dev = mkHome "x86_64-linux" "dev";
      };
    };
}
