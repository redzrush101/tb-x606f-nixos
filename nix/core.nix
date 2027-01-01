{ kernel, mesa }:
{ config, lib, pkgs, ... }:
let
  cfg = config.tb;
  firmware = import ./firmware.nix { pkgs = pkgs.buildPackages; };
  ucm = pkgs.runCommand "tb-x606f-alsa-ucm" { } ''
    mkdir -p "$out/conf.d"
    cp -rs ${pkgs.alsa-ucm-conf}/share/alsa/ucm2/. "$out"
    rm -rf "$out/conf.d/mt6765-evk"
    cp -r ${./ucm2/conf.d/mt6765-evk} "$out/conf.d/mt6765-evk"
  '';
in {
  imports = [ (import ./board.nix { inherit kernel; }) ];

  options.tb = {
    binaryCache.enable = lib.mkEnableOption "the TB-X606F Cachix cache" // {
      default = true;
    };
    firmware.enable = lib.mkEnableOption "private PowerVR and radio firmware";
    phosh.user = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Local account for Phosh, or null to disable Phosh.";
    };
    audio.enable = lib.mkEnableOption "PipeWire and speaker routing";
    radios.wifi = lib.mkEnableOption "Wi-Fi through NetworkManager and iwd";
    radios.bluetooth = lib.mkEnableOption "Bluetooth through BlueZ";
  };

  config = lib.mkMerge [
    {
      hardware.graphics = {
        enable = lib.mkDefault true;
        package = mesa;
      };
      networking = {
        nftables.enable = lib.mkDefault true;
        firewall.checkReversePath = lib.mkDefault false;
        firewall.logRefusedConnections = lib.mkDefault false;
      };
    }
    (lib.mkIf cfg.firmware.enable {
      nixpkgs.config.allowUnfreePackages = firmware.names;
      hardware.firmware = [ firmware.package ];
      boot.initrd.extraFirmwarePaths = [ "powervr/rogue_22.87.104.18_v1.fw" ];
    })
    (lib.mkIf cfg.binaryCache.enable {
      nix.settings = {
        extra-substituters = [ "https://tb-x606f.cachix.org" ];
        extra-trusted-public-keys = [ "tb-x606f.cachix.org-1:4kMpYOjaGB0X4KmJxr65UhuS9eyLf98xiRAHx99akWg=" ];
      };
    })
    (lib.mkIf (cfg.phosh.user != null) {
      services.desktopManager.phosh = {
        enable = true;
        inherit (cfg.phosh) user;
        group = config.users.users.${cfg.phosh.user}.group;
        phocConfig.xwayland = "true";
      };
      # Stevia uses the Wayland IBus frontend.
      i18n.inputMethod.enableGtk3 = lib.mkDefault false;
    })
    (lib.mkIf cfg.audio.enable {
      security.rtkit.enable = true;
      services.pipewire = { enable = true; alsa.enable = true; pulse.enable = true; };
      environment.sessionVariables.ALSA_CONFIG_UCM2 = toString ucm;
      systemd.user.services.wireplumber.environment.ALSA_CONFIG_UCM2 = toString ucm;
    })
    (lib.mkIf cfg.radios.wifi {
      networking.networkmanager.enable = true;
      networking.networkmanager.wifi.backend = "iwd";
    })
    (lib.mkIf cfg.radios.bluetooth {
      hardware.bluetooth.enable = true;
      hardware.bluetooth.powerOnBoot = false;
    })
    (lib.mkIf (cfg.radios.wifi || cfg.radios.bluetooth) {
      assertions = [{
        assertion = cfg.firmware.enable;
        message = "Wi-Fi and Bluetooth require tb.firmware.enable.";
      }];
      # Load manually; a firmware hang can trigger the watchdog.
      systemd.services.tb-radios = {
        description = "Start the tablet Wi-Fi firmware before the Bluetooth transport";
        path = [ pkgs.coreutils pkgs.gnugrep pkgs.kmod config.systemd.package ];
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
          ${lib.optionalString cfg.radios.bluetooth ''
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
