# Use with the board module instead of stock-LK.
{ config, lib, ... }:
{
  config = {
    assertions = [
      {
        assertion = !(config.fileSystems ? "/boot");
        message = "Keep /boot on the root filesystem.";
      }
      {
        assertion = config.boot.loader.timeout != null;
        message = "Set a finite U-Boot menu timeout.";
      }
    ];

    boot = {
      kernelParams = [ "console=tty0" "musb_hdrc.use_dma=0" "panic=10" ];
      initrd.systemd.root = "fstab";
      loader = {
        grub.enable = false;
        timeout = lib.mkDefault 0; # Serial noise can interrupt the menu.
        generic-extlinux-compatible = {
          enable = true;
          # Pass the runtime FDT from LK.
          useGenerationDeviceTree = false;
          configurationLimit = lib.mkDefault 5;
        };
      };
    };
  };
}
