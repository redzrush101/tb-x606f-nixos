# Import in place of stock-lk.nix. /boot is on the selected ext4 root.
{ config, lib, ... }:
let layout = import ../layout.nix;
in {
  options.tb.rootDevice = lib.mkOption {
    type = lib.types.str;
    default = layout.emmcRootDevice;
    description = "The NixOS root filesystem for this extlinux generation.";
  };

  config = {
    assertions = [
      {
        assertion = !(config.fileSystems ? "/boot");
        message = "TB-X606F U-Boot reads /boot on the selected ext4 root, not a separate mount.";
      }
      {
        assertion = config.boot.loader.timeout != null;
        message = "TB-X606F extlinux needs a finite timeout to boot without UART input.";
      }
    ];

    boot = {
      kernelParams = [ "console=tty0" "musb_hdrc.use_dma=0" "panic=10" ];
      initrd.systemd.root = "fstab";
      loader = {
        grub.enable = false;
        timeout = lib.mkDefault 5;
        generic-extlinux-compatible = {
          enable = true;
          # Linux must get LK's runtime tree, not the generation's unmodified DTB.
          useGenerationDeviceTree = false;
          configurationLimit = lib.mkDefault 5;
        };
      };
    };
    fileSystems."/" = {
      device = config.tb.rootDevice;
      fsType = "ext4";
      options = [ "x-systemd.device-timeout=30s" ];
    };
  };
}
