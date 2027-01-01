# Standalone test-host settings shared by the SD fallback and eMMC demo.
{ config, lib, pkgs, headlessPublicKey, ... }:
let layout = import ./layout.nix;
in {
  imports = [ ./development.nix ];
  tb.dev = { enable = true; sshUser = "tb"; };
  # The dedicated single-partition SD can grow. Never change the eMMC GPT.
  boot.growPartition = config.tb.rootDevice == layout.sdRootDevice;
  fileSystems."/".autoResize = true;
  networking = {
    hostName = "tb-x606f-nixos";
    useDHCP = false;
    nftables.enable = true;
    firewall = {
      # Native nftables avoids iptables compatibility matches absent in this kernel.
      checkReversePath = false; # NFT_FIB is not built into the initial kernel.
      logRefusedConnections = false; # Nor is NFT_LOG.
    };
  };
  users.mutableUsers = false;
  users.users.tb = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [ (lib.removeSuffix "\n" (builtins.readFile headlessPublicKey)) ];
  };
  security.sudo.wheelNeedsPassword = false;

  # The ext4 image holds a closure but no initialized Nix DB. Register it once,
  # before the daemon can serve requests. Retain the manifest on failure.
  systemd.services.tb-register-image = {
    wantedBy = [ "sysinit.target" ];
    after = [ "local-fs.target" ];
    before = [ "sysinit.target" "shutdown.target" "nix-daemon.socket" "nix-daemon.service" ];
    conflicts = [ "shutdown.target" ];
    unitConfig = {
      DefaultDependencies = false;
      ConditionPathExists = "/nix-path-registration";
    };
    serviceConfig = { Type = "oneshot"; RemainAfterExit = true; };
    script = ''
      set -eu
      ${config.nix.package}/bin/nix-store --load-db < /nix-path-registration
      ${config.nix.package}/bin/nix-env -p /nix/var/nix/profiles/system --set /run/current-system
      touch /etc/NIXOS
      rm /nix-path-registration
    '';
  };

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  documentation.enable = false;
  environment.defaultPackages = lib.mkForce [ ];
  environment.systemPackages = with pkgs; [ e2fsprogs iproute2 util-linux ];
  system.stateVersion = "26.11";
}
