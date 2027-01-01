{ pkgs, capsule }:
let
  inherit (pkgs) lib;
  host = pkgs.buildPackages;
  ver = lib.removeSuffix "\n" (builtins.readFile "${capsule}/kernel.release");
  configLines = lib.splitString "\n" (builtins.readFile "${capsule}/kernel.config");
  yesNo = lib.listToAttrs (lib.concatMap (line:
    let matched = builtins.match "CONFIG_([A-Z0-9_]+)=([ymn])" line;
    in lib.optional (matched != null) { name = builtins.elemAt matched 0; value = builtins.elemAt matched 1; }
  ) configLines);
  get = name: yesNo.${name} or "n";
in lib.makeOverridable ({ randstructSeed ? "", kernelPatches ? [ ], features ? { } }:
assert randstructSeed == "";
assert kernelPatches == [ ];
host.runCommand "tb-x606f-linux-${ver}" {
  nativeBuildInputs = [ host.dtc host.kmod ];
  passthru = rec {
    version = "7.4.0";
    target = "Image";
    modDirVersion = ver;
    configfile = "${capsule}/kernel.config";
    kernelAtLeast = lib.versionAtLeast version;
    kernelOlder = lib.versionOlder version;
    isModular = true;
    buildDTBs = true;
    inherit features;
    # The board module explicitly checks this real Kbuild config, since the
    # normal Nixpkgs `features` marker makes NixOS skip its automatic check.
    config = {
      isSet = name: builtins.hasAttr name yesNo;
      isYes = name: get name == "y";
      isNo = name: get name == "n";
      isModule = name: get name == "m";
      isEnabled = name: get name != "n";
      isDisabled = name: get name == "n";
    };
  };
} ''
  install -Dm644 ${capsule}/Image "$out/Image"
  dtc -q -@ -I dts -O dtb -o lk.dtbo ${./lk-overlay.dtso}
  dtc -q -s -I dtb -O dts lk.dtbo > built.dts
  dtc -q -s -I dtb -O dts ${capsule}/pinned-lk.dtbo > pinned.dts
  cmp built.dts pinned.dts
  mkdir -p "$out/dtbs/mediatek"
  fdtoverlay -i ${capsule}/base.dtb -o "$out/dtbs/mediatek/mt6765-lenovo-tab-m10-fhd-plus.dtb" lk.dtbo
  cmp "$out/dtbs/mediatek/mt6765-lenovo-tab-m10-fhd-plus.dtb" ${capsule}/board.dtb
  install -Dm644 ${capsule}/kernel.config "$out/config"
  install -Dm644 ${capsule}/kernel-pair.receipt "$out/kernel-pair.receipt"
  mkdir -p "$out/lib/modules"
  cp -r ${capsule}/lib/modules/${ver} "$out/lib/modules/"
  chmod -R u+w "$out/lib/modules"
  depmod -b "$out" ${lib.escapeShellArg ver}
'') { }
