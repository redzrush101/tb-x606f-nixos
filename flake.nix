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
    {
      self,
      nixpkgs,
      linux,
      mesa,
      uboot,
    }:
    let
      arm = "aarch64-linux";
      armPkgs = nixpkgs.legacyPackages.${arm};
      drivers = {
        kernel = import ./nix/source-kernel.nix {
          pkgs = armPkgs;
          src = linux;
        };
        mesa-ge8320 = import ./nix/mesa.nix {
          pkgs = armPkgs;
          src = mesa;
        };
      };
      mkUboot =
        system:
        import ./nix/uboot.nix {
          pkgs = nixpkgs.legacyPackages.${system};
          src = uboot;
          inherit (drivers) kernel;
        };
    in
    {
      packages = nixpkgs.lib.genAttrs [ arm "x86_64-linux" ] (
        system:
        let
          u = mkUboot system;
        in
        nixpkgs.lib.optionalAttrs (system == arm) drivers
        // nixpkgs.lib.optionalAttrs (system == arm) {
          direct-boot-sd-image = self.nixosConfigurations.tb-x606f-sd.config.system.build.sdImage;
        }
        // {
          uboot = u;
          boot-image = u.bootImage;
        }
      );

      nixosModules = {
        default = import ./nix/module.nix {
          inherit (drivers) kernel;
          mesa = drivers.mesa-ge8320;
        };
        development = import ./nix/development.nix;
      };

      nixosConfigurations = {
        tb-x606f = nixpkgs.lib.nixosSystem {
          modules = [
            self.nixosModules.default
            { system.stateVersion = "26.11"; }
          ];
        };
        tb-x606f-sd = nixpkgs.lib.nixosSystem {
          modules = [
            self.nixosModules.default
            "${nixpkgs}/nixos/modules/installer/sd-card/sd-image.nix"
            ./nix/direct-boot-sd.nix
          ];
        };
      };
    };
}
