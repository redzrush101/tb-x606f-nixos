{
  description = "NixOS for the Lenovo Tab M10 FHD Plus (TB-X606F)";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/32495c760d5d963a175b0048d9447612acc3574f";
    linux = {
      url = "tarball+https://codeload.github.com/Linux-Mainline-on-MT6765/linux-mt6765/tar.gz/6e1a5db499ff30df973fae5606691f67a1d33e9f";
      flake = false;
    };
    mesa = {
      url = "tarball+https://codeload.github.com/redzrush101/mesa-tb-x606f/tar.gz/4461946b58a9eb1bad604b4ad364848d5ba7d57f";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, linux, mesa }:
    let
      arm = "aarch64-linux";
      pkgs = nixpkgs.legacyPackages.${arm};
      drivers = {
        kernel = import ./nix/source-kernel.nix { inherit pkgs; src = linux; };
        mesa-ge8320 = import ./nix/mesa.nix { inherit pkgs; src = mesa; };
      };
    in {
      packages = nixpkgs.lib.genAttrs [ arm "x86_64-linux" ] (system: drivers // {
        uboot = import ./nix/uboot { inherit system; };
      });

      nixosModules = {
        default.imports = [ self.nixosModules.board self.nixosModules.stockLk ];
        board = import ./nix/core.nix { inherit (drivers) kernel; mesa = drivers.mesa-ge8320; };
        development = import ./nix/development.nix;
        stockLk = import ./nix/stock-lk.nix;
        uboot = import ./nix/uboot/nixos.nix;
      };

      nixosConfigurations.tb-x606f = nixpkgs.lib.nixosSystem {
        modules = [ self.nixosModules.default { system.stateVersion = "26.11"; } ];
      };
    };
}
