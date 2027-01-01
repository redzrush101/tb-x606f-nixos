# Stock-LK boot policy. Do not import this when switching to U-Boot.
{ config, lib, pkgs, ... }:
let
  layout = import ./layout.nix;
  fdt = if config.tb.kernelCapsule != null then
    "${config.boot.kernelPackages.kernel}/dtbs/mediatek/mt6765-lenovo-tab-m10-fhd-plus.dtb"
  else pkgs.buildPackages.runCommand "tb-x606f-lk.dtb" {
    nativeBuildInputs = [ pkgs.buildPackages.dtc ];
  } ''
    dtc -q -@ -I dts -O dtb -o lk.dtbo ${./lk-overlay.dtso}
    fdtoverlay -i ${config.system.build.tbBaseDtb} -o "$out" lk.dtbo
  '';
in {
  options.tb.rootDevice = lib.mkOption {
    type = lib.types.str;
    default = layout.sdRootDevice;
    description = "The Linux root device encoded by the LK packager.";
  };

  config = {
    boot = {
      kernelParams = [ "console=tty0" "musb_hdrc.use_dma=0" "panic=10" "rw" "rootfstype=ext4" ];
      kernelModules = lib.mkForce [ ];
      loader.external = {
        enable = true;
        installHook = pkgs.writeShellScript "tb-lk-install-generation" ''
          set -euo pipefail
          export PATH=${lib.makeBinPath [ pkgs.coreutils ]}
          source ${./lk-profile.sh}
          init=$(tb_lk_init "$1")
          # NixOS updates its canonical system profile before running this hook.
          # Do not let a generation with different boot inputs change what LK starts.
          if [[ " $(</proc/cmdline) " != *" init=$init "* ]]; then
            echo 'TB-X606F LK: boot inputs changed; build the matching boot-image and use ./tb nixos update-boot.' >&2
            exit 1
          fi
          exec ${config.nix.package}/bin/nix-env -p "''${init%/init}" --set "$1"
        '';
      };
      initrd = {
        availableKernelModules = lib.mkForce [ ];
        kernelModules = lib.mkForce [ ];
        # The full NixOS initrd overflows LK's 32 MiB boot partition.
        compressor = "xz";
        compressorArgs = [ "--check=crc32" "-6e" "-T1" ];
        services.lvm.enable = false;
        systemd = {
          # The LK packager emits exactly one root= from tb.rootDevice.
          root = null;
          emergencyAccess = false;
          # Keep the stage-1 runtime and ext4 fsck, not the full collection of
          # systemd CLI tools and interactive debug shell in /bin.
          initrdBin = lib.mkForce [ pkgs.coreutils pkgs.e2fsprogs pkgs.kmod ];
          extraBin = {
            systemctl = "${config.boot.initrd.systemd.package}/bin/systemctl";
            systemd-tmpfiles = "${config.boot.initrd.systemd.package}/bin/systemd-tmpfiles";
            udevadm = "${config.boot.initrd.systemd.package}/bin/udevadm";
          };
        };
      };
    };
    system.build.tbBootImage = import ./boot-image.nix { pkgs = pkgs.buildPackages; cfg = config; };
    system.systemBuilderCommands = ''
      ln -s ${lib.escapeShellArg fdt} "$out/tb-lk-dtb"
      printf '%s\n' ${lib.escapeShellArg config.tb.rootDevice} > "$out/tb-lk-root"
    '';
    system.requiredKernelConfig = [ (config.lib.kernelConfig.isYes "RD_XZ") ];
    fileSystems."/" = {
      device = config.tb.rootDevice;
      fsType = "ext4";
      options = [ "x-systemd.device-timeout=30s" ];
    };
  };
}
