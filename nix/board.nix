{ kernel }:
{ config, lib, pkgs, ... }:
let
  cfg = config.tb;
  gadget = pkgs.writeShellScript "tb-x606f-ncm" (builtins.readFile ./usb-gadget.sh);
  usbService = {
    description = "TB-X606F direct USB CDC-NCM gadget";
    requires = [ "sys-kernel-config.mount" ];
    after = [ "sys-kernel-config.mount" "systemd-udev-trigger.service" ];
    path = [ pkgs.coreutils ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = gadget;
      RemainAfterExit = true;
      TimeoutStartSec = "15s";
    };
  };
in {
  options.tb = {
    rootDevice = lib.mkOption {
      type = lib.types.str;
      default = "/dev/disk/by-partuuid/0fbbafa2-4aa9-4490-8983-5329328505fd";
      description = "Root device; defaults to the eMMC userdata partition.";
    };
    usbNcm.enable = lib.mkEnableOption "the USB CDC-NCM gadget";
  };

  config = {
    nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
    hardware.firmwareCompression = lib.mkDefault "none"; # CONFIG_FW_LOADER_COMPRESS is off.
    boot = {
      kernelPackages = pkgs.linuxPackagesFor kernel;
      kernelModules = lib.mkDefault [ ];
      blacklistedKernelModules = [ "stp" "consys-mt6765" "wifi-fullmac" "stp_btif_serdev" "stp_btif" "stp_bt" ];
      initrd = {
        includeDefaultModules = lib.mkDefault false;
        # Storage and USB are built in; this kernel has no efivarfs.
        availableKernelModules = lib.mkForce [ ];
        systemd = {
          tpm2.enable = lib.mkDefault false;
          storePaths = lib.optional cfg.usbNcm.enable gadget;
          services.tb-ncm = lib.mkIf cfg.usbNcm.enable (usbService // {
            wantedBy = [ "initrd.target" ];
            before = [ "initrd-switch-root.target" ];
          });
        };
      };
    };
    systemd.services.tb-ncm = lib.mkIf cfg.usbNcm.enable (usbService // { wantedBy = [ "multi-user.target" ]; });
    fileSystems."/" = {
      device = cfg.rootDevice;
      fsType = "ext4";
      options = [ "x-systemd.device-timeout=30s" ];
    };

    system.requiredKernelConfig = with config.lib.kernelConfig; map isYes [
      "BLK_DEV_INITRD" "DEVTMPFS" "EFI_PARTITION" "MMC" "MMC_BLOCK" "MMC_MTK"
      "EXT4_FS" "CONFIGFS_FS" "USB_GADGET" "USB_MUSB_HDRC" "USB_MUSB_MEDIATEK" "USB_CONFIGFS_NCM"
      "PSTORE" "PSTORE_RAM" "PSTORE_CONSOLE"
    ];
    assertions = map (check: {
      assertion = check.assertion kernel.config;
      inherit (check) message;
    }) (lib.filter (check:
      # MT6765 has no SMBIOS tables.
      check.configLine != "CONFIG_DMIID=y"
    ) config.system.requiredKernelConfig) ++ [{
      assertion = pkgs.stdenv.hostPlatform.system == "aarch64-linux";
      message = "TB-X606F requires aarch64-linux.";
    }];
  };
}
