{ config, lib, pkgs, ... }:
let
  fdt = pkgs.buildPackages.runCommand "tb-x606f-lk.dtb" {
    nativeBuildInputs = [ pkgs.buildPackages.dtc ];
  } ''
    dtc -q -@ -I dts -O dtb -o lk.dtbo ${./lk-overlay.dtso}
    fdtoverlay -i ${config.system.build.tbBaseDtb} -o "$out" lk.dtbo
  '';
in {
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
          if [[ " $(</proc/cmdline) " != *" init=$init "* ]]; then
            echo 'Boot inputs changed. Build config.system.build.tbBootImage and install the new boot image.' >&2
            exit 1
          fi
          exec ${config.nix.package}/bin/nix-env -p "''${init%/init}" --set "$1"
        '';
      };
      initrd = {
        availableKernelModules = lib.mkForce [ ];
        kernelModules = lib.mkForce [ ];
        # Keep the initrd within LK's 32 MiB boot partition.
        compressor = "xz";
        compressorArgs = [ "--check=crc32" "-6e" "-T1" ];
        services.lvm.enable = false;
        systemd = {
          root = null; # The image supplies root=.
          emergencyAccess = false;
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
  };
}
