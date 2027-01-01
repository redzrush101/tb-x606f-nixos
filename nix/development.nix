{ config, lib, ... }:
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
    networking = {
      useNetworkd = true;
      usePredictableInterfaceNames = false;
      firewall.interfaces.usb0.allowedTCPPorts = [ 22 ];
      networkmanager.unmanaged = [ "interface-name:usb0" ];
    };
    systemd = {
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
