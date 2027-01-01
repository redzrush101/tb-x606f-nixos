{ pkgs, src }:
let
  inherit (pkgs) lib;
  llvm = pkgs.llvmPackages;
  tools = llvm.llvm;
  flags = lib.mapAttrsToList (k: v: "${k}=${v}") {
    ARCH = "arm64";
    LLVM = "1";
    CROSS_COMPILE = "aarch64-linux-gnu-";
    CC = "${llvm.clang-unwrapped}/bin/clang";
    LD = "${llvm.lld}/bin/ld.lld";
    AR = "${tools}/bin/llvm-ar";
    NM = "${tools}/bin/llvm-nm";
    STRIP = "${tools}/bin/llvm-strip";
    OBJCOPY = "${tools}/bin/llvm-objcopy";
    OBJDUMP = "${tools}/bin/llvm-objdump";
    READELF = "${tools}/bin/llvm-readelf";
    HOSTLDFLAGS = "-Wl,-rpath,${lib.getLib pkgs.openssl}/lib";
  };
  configText =
    builtins.replaceStrings
      [
        ''CONFIG_LOCALVERSION="-mt6765"''
        "CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT=y"
        "CONFIG_RUST=y"
        ''CONFIG_EXTRA_FIRMWARE="powervr/rogue_22.87.104.18_v1.fw"''
      ]
      [
        ''CONFIG_LOCALVERSION="-tb-x606f-nixos"''
        "CONFIG_DEBUG_INFO_NONE=y"
        "# CONFIG_RUST is not set"
        ''CONFIG_EXTRA_FIRMWARE=""''
      ]
      (builtins.readFile ./tb-kernel.config);
  # Load GPU firmware from the initrd, not from the kernel binary.
  config = lib.listToAttrs (
    lib.concatMap (
      line:
      let
        match = builtins.match "(CONFIG_[^=]+)=([ym])" line;
      in
      lib.optional (match != null) {
        name = builtins.elemAt match 0;
        value = builtins.elemAt match 1;
      }
    ) (lib.splitString "\n" configText)
  );
in
lib.makeOverridable (
  {
    randstructSeed ? "",
    kernelPatches ? [ ],
    features ? { },
  }:
  let
    kernel = pkgs.linuxManualConfig {
      inherit
        src
        config
        randstructSeed
        features
        ;
      configfile = pkgs.writeText "tb-x606f-kernel.config" configText;
      target = "Image";
      buildDTBs = true;
      pname = "linux-tb-x606f";
      version = "7.4.0";
      modDirVersion = "7.4.0-tb-x606f-nixos";
      kernelPatches = [
        {
          name = "tb-x606f-reviewed-delta";
          patch = ./kernel-tb-x606f.patch;
        }
        {
          name = "tb-x606f-external-firmware";
          patch = ./kernel-external-firmware.patch;
        }
      ]
      ++ kernelPatches;
      extraMakeFlags = flags;
    };
  in
  kernel.overrideAttrs (old: {
    nativeBuildInputs = old.nativeBuildInputs ++ [
      llvm.clang-unwrapped
      llvm.lld
      tools
    ];
    postInstall = old.postInstall + ''
      install -m644 "$buildRoot/.config" "$out/config"
      grep -Fxq 'CONFIG_EXTRA_FIRMWARE=""' "$out/config"
    '';
  })
) { }
