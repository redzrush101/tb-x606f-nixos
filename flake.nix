{
  description = "NixOS for the Lenovo Tab M10 FHD Plus (TB-X606F)";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/32495c760d5d963a175b0048d9447612acc3574f";
    linux = {
      url = "tarball+https://codeload.github.com/Linux-Mainline-on-MT6765/linux-mt6765/tar.gz/6e1a5db499ff30df973fae5606691f67a1d33e9f";
      flake = false;
    };
    mesa = {
      url = "github:redzrush101/mesa-tb-x606f/ge8320-performance";
      flake = false;
    };
    uboot = {
      url = "github:Linux-Mainline-on-MT6765/u-boot-mt6765/779d2659a153849e65e4721753a2e55e654755e6";
      flake = false;
    };
  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      armPkgs = nixpkgs.legacyPackages.aarch64-linux;
      kernel = import ./nix/kernel.nix {
        pkgs = armPkgs;
        src = inputs.linux;
      };
      mesa = import ./nix/mesa.nix {
        pkgs = armPkgs;
        src = inputs.mesa;
      };
      mkUboot =
        system:
        import ./nix/uboot.nix {
          pkgs = nixpkgs.legacyPackages.${system};
          src = inputs.uboot;
          inherit kernel;
        };
    in
    {
      packages = nixpkgs.lib.genAttrs [ "aarch64-linux" "x86_64-linux" ] (
        system:
        let
          uboot = mkUboot system;
        in
        nixpkgs.lib.optionalAttrs (system == "aarch64-linux") {
          inherit kernel mesa;
        }
        // {
          inherit uboot;
          boot-image = uboot.bootImage;
        }
      );

      nixosModules = {
        default = import ./nix/module.nix {
          inherit kernel mesa;
        };
        development = import ./nix/development.nix;
      };

      nixosConfigurations.tb-x606f = nixpkgs.lib.nixosSystem {
        modules = [
          self.nixosModules.default
          { system.stateVersion = "26.11"; }
        ];
      };
    };
}
