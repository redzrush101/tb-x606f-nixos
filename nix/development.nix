{
  config,
  lib,
  pkgs,
  ...
}:
let
  user = config.tb.dev.sshUser;
in
{
  options.tb.dev.sshUser = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Local account allowed to use SSH over direct USB NCM, or null to disable.";
  };

  config = lib.mkIf (user != null) {
    tb.usbNcm.enable = true;
    # gsd-power's idle suspend disconnects the USB-only dev session.
    programs.dconf = {
      enable = true;
      profiles.user.databases = [
        {
          lockAll = true;
          settings."org/gnome/settings-daemon/plugins/power" = {
            sleep-inactive-ac-type = "nothing";
            sleep-inactive-battery-type = "nothing";
          };
        }
      ];
    };
    zramSwap = {
      enable = true;
      algorithm = "zstd";
      memoryPercent = 50;
    };
    services.earlyoom = {
      enable = true;
      freeMemThreshold = 10;
      freeMemKillThreshold = 5;
      freeSwapThreshold = 10;
      freeSwapKillThreshold = 5;
      extraArgs = [
        "--avoid"
        "^(systemd|sshd|phoc|phosh)$"
      ];
    };
    environment.systemPackages = with pkgs; [
      glmark2
      grim
      mesa-demos
      python3
      vkmark
      vulkan-tools
      weston
      wlr-randr
      wlrctl
      wtype
    ];
    networking = {
      useNetworkd = true;
      usePredictableInterfaceNames = false;
      firewall.interfaces.usb0.allowedTCPPorts = [ 22 ];
      networkmanager.unmanaged = [ "interface-name:usb0" ];
    };
    systemd = {
      # Keep the USB-only dev link available even to an already-running desktop
      # that has not reloaded the locked dconf settings.
      targets = {
        sleep.enable = false;
        suspend.enable = false;
      };
      network = {
        wait-online.enable = false;
        networks."20-tb-ncm" = {
          matchConfig.Name = "usb0";
          address = [ "172.16.42.1/24" ];
          networkConfig = {
            DHCP = "no";
            IPv6AcceptRA = false;
            LinkLocalAddressing = "no";
          };
          linkConfig.RequiredForOnline = "no";
        };
      };
      sockets.sshd.socketConfig.FreeBind = true;
    };
    services.openssh = {
      enable = true;
      startWhenNeeded = true;
      openFirewall = false;
      listenAddresses = [
        {
          addr = "172.16.42.1";
          port = 22;
        }
      ];
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
        AllowUsers = [ user ];
      };
    };
  };
}
