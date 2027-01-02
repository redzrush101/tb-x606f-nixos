{ pkgs, src }:
let
  inherit (pkgs) lib;
  llvm = pkgs.rustc.llvmPackages;
  tools = llvm.llvm;
  version = "7.4.0";
  modDirVersion = "${version}-tb-x606f-nixos";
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
    LLVM_LINK = "${tools}/bin/llvm-link";
    HOSTLDFLAGS = "-Wl,-rpath,${lib.getLib pkgs.openssl}/lib";
  };

  parseConfig =
    text:
    lib.listToAttrs (
      lib.concatMap (
        line:
        let
          setMatch = builtins.match "(CONFIG_[^=]+)=([ym])" line;
          unsetMatch = builtins.match "# (CONFIG_[^ ]+) is not set" line;
        in
        if setMatch != null then
          [
            {
              name = builtins.elemAt setMatch 0;
              value = builtins.elemAt setMatch 1;
            }
          ]
        else if unsetMatch != null then
          [
            {
              name = builtins.elemAt unsetMatch 0;
              value = "n";
            }
          ]
        else
          [ ]
      ) (lib.splitString "\n" text)
    );

  defconfig = "${src}/arch/arm64/configs/mt6765_defconfig";
  fragment = ./tb-kernel.fragment;
  mergedConfig =
    parseConfig (builtins.readFile defconfig) // parseConfig (builtins.readFile fragment);
  config = lib.filterAttrs (_: v: v != "n") mergedConfig;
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
        version
        modDirVersion
        ;
      configfile = fragment;
      target = "Image";
      buildDTBs = true;
      pname = "linux-tb-x606f";
      kernelPatches = [
        {
          name = "tb-x606f-reviewed-delta";
          patch = ./kernel-tb-x606f.patch;
        }
        {
          name = "tb-x606f-external-firmware";
          patch = ./kernel-external-firmware.patch;
        }
        {
          name = "tb-x606f-cold-display-bindings";
          patch = ./kernel-cold-display-bindings.patch;
        }
        {
          name = "tb-x606f-cold-display";
          patch = ./kernel-cold-display.patch;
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
    configurePhase = ''
      runHook preConfigure

      export buildRoot="$NIX_BUILD_TOP/build"
      mkdir -- "$buildRoot"

      scripts/kconfig/merge_config.sh -m -O "$buildRoot" \
        arch/arm64/configs/mt6765_defconfig ${fragment}
      make "''${makeFlags[@]}" olddefconfig

      runHook postConfigure

      make "''${makeFlags[@]}" include/config/kernel.release
      actualModDirVersion="$(cat "$buildRoot/include/config/kernel.release")"
      if [ "$actualModDirVersion" != "${modDirVersion}" ]; then
        echo "Error: modDirVersion ${modDirVersion} specified in the Nix expression is wrong, it should be: $actualModDirVersion"
        exit 1
      fi
    '';
    postInstall = old.postInstall + ''
      install -m644 "$buildRoot/.config" "$out/config"
      grep -Fxq 'CONFIG_EXTRA_FIRMWARE=""' "$out/config"
      grep -Fxq 'CONFIG_RUST=y' "$out/config"
      grep -Fxq 'CONFIG_ANDROID_BINDER_IPC_RUST=y' "$out/config"
    '';
  })
) { }
