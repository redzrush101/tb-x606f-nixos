{
  description = "Lenovo TB-X606F NixOS core, optional USB development access, and stock-LK boot images";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/32495c760d5d963a175b0048d9447612acc3574f";
    linux = {
      url = "tarball+https://codeload.github.com/Linux-Mainline-on-MT6765/linux-mt6765/tar.gz/6e1a5db499ff30df973fae5606691f67a1d33e9f";
      flake = false;
    };
    mesa = {
      # Downstream ge8320-performance. Update this exact revision to advance CI and devices together.
      url = "tarball+https://codeload.github.com/redzrush101/mesa-tb-x606f/tar.gz/4461946b58a9eb1bad604b4ad364848d5ba7d57f";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, linux, mesa }:
    let
      lib = nixpkgs.lib;
      local = builtins.getEnv "TB_NIXOS_INPUTS";
      # Only the three explicitly named public-key / device inputs enter the store.
      # The local capsule is generated and checked by ./tb nixos inputs.
      input = name:
        if !lib.hasPrefix "/" local then
          throw "Set TB_NIXOS_INPUTS to the absolute capsule path and use --impure; see docs/nixos-flash.md"
        else builtins.path { path = local + "/" + name; inherit name; };
      stockPath = builtins.getEnv "TB_NIXOS_FIRMWARE";
      stockFiles = lib.concatMap (line:
        let match = builtins.match "[0-9a-f]{64}  (.+)" line;
        in lib.optional (match != null) (builtins.head match)
      ) (lib.splitString "\n" (builtins.readFile ./firmware.sha256));
      stockFirmware = if !lib.hasPrefix "/" stockPath then
        throw "Set TB_NIXOS_FIRMWARE to the owner-provided firmware extraction and use --impure for the standalone desktop."
      else builtins.path {
        path = stockPath;
        name = "tb-x606f-stock-firmware-input";
        filter = path: type:
          let rel = lib.removePrefix (stockPath + "/") path;
          in path == stockPath || (type == "directory" && lib.any (lib.hasPrefix (rel + "/")) stockFiles)
             || (type == "regular" && lib.elem rel stockFiles);
      };
      arm = "aarch64-linux";
      host = "x86_64-linux";
      hostPkgs = nixpkgs.legacyPackages.${host};
      armPkgs = nixpkgs.legacyPackages.${arm};
      # Keep CI, NixOS and external imports on exactly the same derivations.
      drivers = {
        kernel = import ./source-kernel.nix { pkgs = armPkgs; src = linux; };
        mesa-ge8320 = import ./mesa.nix { pkgs = armPkgs; src = mesa; };
      };
      src = nixpkgs.outPath;
      cfg = self.nixosConfigurations.tb-x606f.config;
      layout = import ./layout.nix;
      imageSet = pkgs: config: import ./images.nix { inherit pkgs; cfg = config; nixpkgsSource = src; };
      desktop = self.nixosConfigurations.tb-x606f-desktop.config;
      outputsFor = pkgs: drivers // (imageSet pkgs cfg) // {
        emmc-boot-image = (imageSet pkgs self.nixosConfigurations.tb-x606f-emmc.config).boot-image;
        desktop-boot-image = (imageSet pkgs desktop).boot-image;
        desktop-system = desktop.system.build.toplevel;
        uboot = import ./uboot { inherit (pkgs.stdenv.hostPlatform) system; };
      };
    in {
      nixosModules = {
        default = import ./core.nix { inherit (drivers) kernel; mesa = drivers.mesa-ge8320; };
        board = import ./board.nix;
        development = import ./development.nix;
        stockLk = import ./stock-lk.nix;
      };
      nixosConfigurations = {
        tb-x606f = lib.nixosSystem {
          system = arm;
          specialArgs.headlessPublicKey = input "tb-x606f-authorized.pub";
          modules = [ self.nixosModules.board self.nixosModules.stockLk ./headless-sd.nix {
            tb.kernelCapsule = input "tb-x606f-kernel";
            tb.firmwareCapsule = input "tb-x606f-firmware";
          } ];
        };
        tb-x606f-emmc = self.nixosConfigurations.tb-x606f.extendModules {
          modules = [ { tb.rootDevice = layout.emmcRootDevice; } ];
        };
        tb-x606f-desktop = lib.nixosSystem {
          system = arm;
          specialArgs.headlessPublicKey = input "tb-x606f-authorized.pub";
          modules = [ self.nixosModules.default ./headless-sd.nix ({ pkgs, ... }: {
            tb = {
              inherit stockFirmware;
              phosh.user = "tb";
              audio.enable = true;
              radios = { wifi = true; bluetooth = true; };
              dev.packages = with pkgs; [ alsa-utils grim mesa-demos vulkan-tools ];
            };
            environment.systemPackages = [ pkgs.prismlauncher ];
          }) ];
        };
      };
      packages.${host} = outputsFor hostPkgs // { arm-emulator = hostPkgs.qemu-user; };
      packages.${arm} = outputsFor nixpkgs.legacyPackages.${arm};
      devShells.${host}.default = hostPkgs.mkShell {
        packages = with hostPkgs; [ cpio dtc e2fsprogs jq kmod openssh python3 util-linux zstd ];
      };
    };
}
