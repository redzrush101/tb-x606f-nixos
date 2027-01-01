# Device support only: no filesystems, bootloader, SSH accounts or dev tools.
{ config, lib, pkgs, ... }:
let
  cfg = config.tb;
  kernel = if cfg.kernelPackage != null then cfg.kernelPackage
           else import ./kernel.nix { inherit pkgs; capsule = cfg.kernelCapsule; };
  firmware = pkgs.buildPackages.runCommand "tb-x606f-private-firmware" { } ''
    mkdir -p "$out/lib"
    cp -R ${cfg.firmwareCapsule}/lib/firmware "$out/lib/"
  '';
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
    kernelCapsule = lib.mkOption {
      type = lib.types.nullOr lib.types.pathInStore;
      default = null;
      description = "Private, verified prebuilt kernel capsule for recovery and bring-up.";
    };
    kernelPackage = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      description = "TB-X606F kernel derivation. Prefer the pinned source build by importing the core module.";
    };
    firmwareCapsule = lib.mkOption {
      type = lib.types.pathInStore;
      description = "Private stock firmware directory with lib/firmware. Do not publish it to binary caches.";
    };
    mesaPackage = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      description = "Optional aarch64 NixOS-compatible Mesa driver package. No downstream Mesa is selected by default.";
    };
    usbNcm.enable = lib.mkEnableOption "the TB-X606F USB CDC-NCM gadget (no IP configuration or SSH)";
  };

  config = {
    nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
    boot = {
      kernelPackages = pkgs.linuxPackagesFor kernel;
      kernelModules = lib.mkDefault [ ];
      blacklistedKernelModules = [ "stp" "consys-mt6765" "wifi-fullmac" "stp_btif_serdev" "stp_btif" "stp_bt" ];
      initrd = {
        includeDefaultModules = lib.mkDefault false;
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
    # Idempotent if the gadget survived switch-root; retries if stage 1 missed UDC.
    systemd.services.tb-ncm = lib.mkIf cfg.usbNcm.enable (usbService // { wantedBy = [ "multi-user.target" ]; });

    # These are built-in drivers, not late kernel modules.
    system.requiredKernelConfig = with config.lib.kernelConfig; map isYes [
      "BLK_DEV_INITRD" "DEVTMPFS" "EFI_PARTITION" "MMC" "MMC_BLOCK" "MMC_MTK"
      "EXT4_FS" "CONFIGFS_FS" "USB_GADGET" "USB_MUSB_HDRC" "USB_MUSB_MEDIATEK" "USB_CONFIGFS_NCM"
      "PSTORE" "PSTORE_RAM" "PSTORE_CONSOLE"
    ];
    assertions = map (check: {
      assertion = check.assertion kernel.config;
      inherit (check) message;
    }) (lib.filter (check:
      # MT6765 hands off an FDT, not EFI/SMBIOS tables. Keep EFI disabled in
      # the pinned kernel and exempt only systemd's desktop-oriented DMI check.
      check.configLine != "CONFIG_DMIID=y"
    ) config.system.requiredKernelConfig) ++ [{
      assertion = (cfg.kernelPackage != null) != (cfg.kernelCapsule != null);
      message = "Choose exactly one TB-X606F kernel source build or prebuilt kernel capsule.";
    } {
      assertion = pkgs.stdenv.hostPlatform.isAarch64;
      message = "The TB-X606F board module requires an aarch64-linux host platform.";
    }];
    # A future bootloader can consume the unmodified board FDT instead of the
    # stock-LK handoff tree packaged alongside the kernel.
    system.build.tbBaseDtb = if cfg.kernelPackage != null
      then "${kernel}/dtbs/mediatek/mt6765-lenovo-tab-m10-fhd-plus.dtb"
      else "${cfg.kernelCapsule}/base.dtb";
    hardware.firmware = [ firmware ];
    hardware.graphics = lib.mkIf (cfg.mesaPackage != null) {
      enable = lib.mkDefault true;
      package = cfg.mesaPackage;
    };
  };
}
