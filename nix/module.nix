{ kernel, mesa }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.tb;
  firmware = import ./firmware.nix { pkgs = pkgs.buildPackages; };
  gadget = pkgs.writeShellScript "tb-x606f-ncm" (builtins.readFile ./usb-gadget.sh);
  usbService = {
    description = "TB-X606F direct USB CDC-NCM gadget";
    requires = [ "sys-kernel-config.mount" ];
    after = [
      "sys-kernel-config.mount"
      "systemd-udev-trigger.service"
    ];
    path = [ pkgs.coreutils ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = gadget;
      RemainAfterExit = true;
      TimeoutStartSec = "15s";
    };
  };
  ucm = pkgs.runCommand "tb-x606f-alsa-ucm" { } ''
    mkdir -p "$out/conf.d"
    cp -rs ${pkgs.alsa-ucm-conf}/share/alsa/ucm2/. "$out"
    rm -rf "$out/conf.d/mt6765-evk"
    cp -r ${./ucm2/conf.d/mt6765-evk} "$out/conf.d/mt6765-evk"
  '';
in
{
  options.tb = {
    binaryCache.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to enable the TB-X606F Cachix binary cache for kernel and Mesa packages.";
    };
    firmware.enable = lib.mkEnableOption "private PowerVR and MediaTek CONSYS radio firmware";
    usbNcm.enable = lib.mkEnableOption "the direct USB CDC-NCM gadget in initrd and stage 2";
    directBoot.enable = lib.mkEnableOption "boot from U-Boot in the lk partition without Little Kernel";
  };

  config = lib.mkMerge [
    {
      nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
      hardware = {
        firmwareCompression = lib.mkDefault "none"; # CONFIG_FW_LOADER_COMPRESS is off.
        graphics = {
          enable = lib.mkDefault true;
          package = mesa;
        };
      };
      networking = {
        nftables.enable = lib.mkDefault true;
        firewall.checkReversePath = lib.mkDefault false;
        firewall.logRefusedConnections = lib.mkDefault false;
      };
      boot = {
        kernelPackages = pkgs.linuxPackagesFor kernel;
        kernelModules = lib.mkDefault [ ];
        kernelParams = [
          "console=tty0"
          "musb_hdrc.use_dma=0"
          "panic=10"
        ];
        blacklistedKernelModules = [
          "stp"
          "consys-mt6765"
          "wifi-fullmac"
          "stp_btif_serdev"
          "stp_btif"
          "stp_bt"
        ];
        initrd = {
          includeDefaultModules = lib.mkDefault false;
          # Storage and USB are built in; this kernel has no efivarfs.
          availableKernelModules = lib.mkForce [ ];
          systemd = {
            root = "fstab";
            tpm2.enable = lib.mkDefault false;
            storePaths = lib.optional cfg.usbNcm.enable gadget;
            services.tb-ncm = lib.mkIf cfg.usbNcm.enable (
              usbService
              // {
                wantedBy = [ "initrd.target" ];
                before = [ "initrd-switch-root.target" ];
              }
            );
          };
        };
        loader = {
          grub.enable = false;
          timeout = lib.mkDefault 0; # Serial noise can interrupt the menu.
          generic-extlinux-compatible = {
            enable = true;
            useGenerationDeviceTree = cfg.directBoot.enable;
            configurationLimit = lib.mkDefault 5;
          };
        };
      };
      systemd.services.tb-ncm = lib.mkIf cfg.usbNcm.enable (
        usbService
        // {
          wantedBy = [ "multi-user.target" ];
        }
      );
      fileSystems."/" = {
        device = lib.mkDefault "/dev/disk/by-partuuid/0fbbafa2-4aa9-4490-8983-5329328505fd";
        fsType = lib.mkDefault "ext4";
        options = lib.mkDefault [ "x-systemd.device-timeout=30s" ];
      };

      system.requiredKernelConfig =
        with config.lib.kernelConfig;
        map isYes [
          "BLK_DEV_INITRD"
          "DEVTMPFS"
          "EFI_PARTITION"
          "MMC"
          "MMC_BLOCK"
          "MMC_MTK"
          "EXT4_FS"
          "CONFIGFS_FS"
          "USB_GADGET"
          "USB_MUSB_HDRC"
          "USB_MUSB_MEDIATEK"
          "USB_CONFIGFS_NCM"
          "PSTORE"
          "PSTORE_RAM"
          "PSTORE_CONSOLE"
        ];
      assertions =
        map
          (check: {
            assertion =
              check.assertion kernel.config
              || (
                builtins.elem check.configLine [
                  "CONFIG_ANDROID_BINDER_IPC=y"
                  "CONFIG_ANDROID_BINDERFS=y"
                ]
                && kernel.config.isEnabled "ANDROID_BINDER_IPC_RUST"
              );
            inherit (check) message;
          })
          (
            lib.filter (
              check:
              # MT6765 has no SMBIOS tables.
              check.configLine != "CONFIG_DMIID=y"
            ) config.system.requiredKernelConfig
          )
        ++ [
          {
            assertion = pkgs.stdenv.hostPlatform.system == "aarch64-linux";
            message = "TB-X606F requires aarch64-linux.";
          }
          {
            assertion = !(config.fileSystems ? "/boot");
            message = "Keep /boot on the root filesystem.";
          }
          {
            assertion = config.boot.loader.timeout != null;
            message = "Set a finite U-Boot menu timeout.";
          }
        ];
    }
    (lib.mkIf cfg.directBoot.enable {
      hardware.deviceTree = {
        enable = true;
        name = "mediatek/mt6765-lenovo-tab-m10-fhd-plus.dtb";
      };
      systemd = import ./direct-boot-charging.nix { inherit pkgs; };
    })
    (lib.mkIf cfg.firmware.enable {
      nixpkgs.config.allowUnfreePackages = firmware.names;
      hardware.firmware = [ firmware.package ];
      boot.initrd.extraFirmwarePaths = [ "powervr/rogue_22.87.104.18_v1.fw" ];
    })
    (lib.mkIf cfg.binaryCache.enable {
      nix.settings = {
        extra-substituters = [ "https://tb-x606f.cachix.org" ];
        extra-trusted-public-keys = [
          "tb-x606f.cachix.org-1:4kMpYOjaGB0X4KmJxr65UhuS9eyLf98xiRAHx99akWg="
        ];
      };
    })
    (lib.mkIf config.services.desktopManager.phosh.enable {
      services.desktopManager.phosh.phocConfig.xwayland = lib.mkDefault "true";
      # Stevia uses the Wayland IBus frontend.
      i18n.inputMethod.enableGtk3 = lib.mkDefault false;
      # Stevia 0.59 requires ext-data-control-v1, which Phoc 0.54 lacks.
      # Squeekboard only needs the older globals Phoc 0.54 provides.
      systemd.user.services."mobi.phosh.OSK" = {
        description = "Squeekboard on-screen keyboard";
        after = [ "gnome-session-initialized.target" ];
        partOf = [ "mobi.phosh.OSK.target" ];
        serviceConfig = {
          Slice = "session.slice";
          Type = "dbus";
          BusName = "sm.puri.OSK0";
          ExecStart = "${pkgs.squeekboard}/bin/squeekboard";
          Restart = "on-failure";
          RestartSec = 1;
          TimeoutStopSec = 5;
        };
      };
    })
    (lib.mkIf config.services.pipewire.enable {
      environment.sessionVariables.ALSA_CONFIG_UCM2 = toString ucm;
      systemd.user.services.wireplumber.environment.ALSA_CONFIG_UCM2 = toString ucm;
    })
    (lib.mkIf config.hardware.bluetooth.enable {
      hardware.bluetooth.powerOnBoot = lib.mkDefault false;
    })
    (lib.mkIf (config.networking.networkmanager.enable || config.hardware.bluetooth.enable) {
      assertions = [
        {
          assertion = cfg.firmware.enable;
          message = "Wi-Fi and Bluetooth require tb.firmware.enable.";
        }
      ];
      # Load manually; a firmware hang can trigger the watchdog.
      systemd.services.tb-radios = {
        description = "Start the tablet Wi-Fi firmware before the Bluetooth transport";
        path = [
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.kmod
          config.systemd.package
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          StateDirectory = "tb-radios";
          TimeoutStartSec = "60s";
        };
        script = ''
          set -eu
          marker=$STATE_DIRECTORY/loading
          if [ -e "$marker" ]; then
            echo 'Previous radio load did not finish.' >&2
            exit 1
          fi
          touch "$marker"
          sync -f "$marker"
          # Linux bridge STP and the vendor STP transport share a name.
          if ! grep -q '^stp ' /proc/modules; then
            shopt -s nullglob
            modules=(/run/booted-system/kernel-modules/lib/modules/$(uname -r)/kernel/drivers/misc/stp/stp.ko*)
            [ "''${#modules[@]}" = 1 ]
            insmod "''${modules[0]}"
          fi
          modprobe consys-mt6765
          modprobe wifi-fullmac
          udevadm wait --timeout=30 /sys/class/net/wlan0
          ${lib.optionalString config.hardware.bluetooth.enable ''
            modprobe stp_btif_serdev
            modprobe stp_btif
            modprobe stp_bt
          ''}
          rm -- "$marker"
        '';
      };
    })
  ];
}
