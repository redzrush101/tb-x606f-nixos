{ config, lib, ... }:
let cfg = config.tb.dev;
in {
  options.tb.dev = {
    enable = lib.mkEnableOption "SSH over direct USB";
    sshUser = lib.mkOption {
      type = lib.types.str;
      description = "Local account allowed to use USB SSH.";
    };
    packages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = "Extra development packages.";
    };
  };
  config = lib.mkIf cfg.enable {
    tb.usbNcm.enable = true;
    networking = {
      useNetworkd = true;
      usePredictableInterfaceNames = false;
      firewall.interfaces.usb0.allowedTCPPorts = [ 22 ];
      networkmanager.unmanaged = [ "interface-name:usb0" ];
    };
    systemd.network.wait-online.enable = false;
    systemd.network.networks."20-tb-ncm" = {
      matchConfig.Name = "usb0";
      address = [ "172.16.42.1/24" ];
      networkConfig = {
        DHCP = "no";
        IPv6AcceptRA = false;
        LinkLocalAddressing = "no";
      };
      linkConfig.RequiredForOnline = "no";
    };
    services.openssh = {
      enable = true;
      startWhenNeeded = true;
      openFirewall = false;
      listenAddresses = [ { addr = "172.16.42.1"; port = 22; } ];
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
        AllowUsers = [ cfg.sshUser ];
      };
    };
    systemd.sockets.sshd.socketConfig.FreeBind = true;
    environment.systemPackages = cfg.packages;
  };
}
