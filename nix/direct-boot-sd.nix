{
  config,
  lib,
  ...
}:
{
  imports = [ ./development.nix ];

  system.stateVersion = "26.11";
  documentation.enable = false;
  networking.hostName = "tb-x606f-sd";
  tb.directBoot.enable = true;
  tb.dev.sshUser = "tb";
  users.users.tb = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
  };
  security.sudo.wheelNeedsPassword = false;
  hardware.enableAllHardware = lib.mkForce false;
  hardware.graphics.enable = false;
  boot.kernelParams = [ "console=ttyS0,921600n8" ];

  sdImage = {
    firmwareSize = 16;
    rootVolumeLabel = "TBX606F-SD";
    # The preloader loads U-Boot from eMMC, not from this partition.
    populateFirmwareCommands = "";
    populateRootCommands = ''
      mkdir -p ./files/boot
      ${config.boot.loader.generic-extlinux-compatible.populateCmd} \
        -c ${config.system.build.toplevel} -d ./files/boot
      grep -Eq '^[[:space:]]*FDT .*mt6765-lenovo-tab-m10-fhd-plus\.dtb$' \
        ./files/boot/extlinux/extlinux.conf
    '';
  };
}
