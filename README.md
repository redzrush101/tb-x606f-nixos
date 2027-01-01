# Lenovo TB-X606F on NixOS

NixOS flake for the Lenovo Tab M10 FHD Plus (TB-X606F) with U-Boot extlinux, PowerVR GE8320 Mesa, and a tablet kernel. Root defaults to eMMC `userdata`; the flake never formats disks.

```nix
{
  inputs.tb-x606f.url = "github:redzrush101/tb-x606f-nixos";
  outputs = { tb-x606f, ... }: {
    nixosConfigurations.tablet = tb-x606f.inputs.nixpkgs.lib.nixosSystem {
      modules = [ tb-x606f.nixosModules.default ./tablet.nix ];
    };
  };
}
```

Use stock NixOS options in `tablet.nix` for `system.stateVersion`, users, SSH keys, `services.desktopManager.phosh`, `services.pipewire`, `networking.networkmanager`, and `hardware.bluetooth` (the board module wires the tablet's Phosh defaults, ALSA UCM2 profile, and manual `tb-radios` unit automatically). For SSH over direct USB NCM (`172.16.42.1`), also import `nixosModules.development` and set `tb.dev.sshUser`.

## Binary cache and updates

The module enables `tb-x606f.cachix.org` by default (`tb.binaryCache.enable`) for the ARM64 kernel and Mesa. Update Mesa with `nix flake update mesa`.

## Private firmware

GPU acceleration and radios need 6 private firmware files listed with their SHA-256 hashes in [`nix/firmware.sha256`](nix/firmware.sha256): the 5 MediaTek CONSYS files from the stock vendor image and the Linux PowerVR `rogue_22.87.104.18_v1.fw` blob (not Android's `rgx.fw`).

Add each file once to the build machine's Nix store (they are never copied into Git or pushed to public caches):

```sh
nix-store --add-fixed sha256 /path/to/rogue_22.87.104.18_v1.fw
# Repeat for the 5 files under mediatek/consys/ in nix/firmware.sha256
```

Then set `tb.firmware.enable = true`. With NetworkManager or Bluetooth enabled, start radios manually via `sudo systemctl start tb-radios`.

## Deploy and U-Boot

On the tablet, run `sudo nixos-rebuild boot --flake .#tablet` and reboot. NixOS writes `/boot/extlinux/extlinux.conf`.

`nix build .#boot-image` builds `result/boot.img` (U-Boot wrapped for LK). Rebuild and reflash `boot` only when U-Boot or the kernel device tree changes; keep a working backup image for USB recovery.
