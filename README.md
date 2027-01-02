# tb-x606f-nixos

NixOS support for the Lenovo Tab M10 FHD Plus (TB-X606F): kernel, PowerVR GE8320 Mesa, U-Boot extlinux boot, and a board module.

## Usage

```nix
{
  inputs.tb-x606f.url = "github:redzrush101/tb-x606f-nixos";

  outputs = { tb-x606f, ... }: {
    nixosConfigurations.tablet = tb-x606f.inputs.nixpkgs.lib.nixosSystem {
      modules = [
        tb-x606f.nixosModules.default
        ./tablet.nix
      ];
    };
  };
}
```

Root defaults to the eMMC `userdata` partition. Configure users, SSH, `system.stateVersion`, Phosh, PipeWire, NetworkManager, and Bluetooth with standard NixOS options in `tablet.nix`. When enabled, the module configures Phosh for Phoc 0.54 (Squeekboard), installs the MT6765 ALSA UCM2 profile, and adds a manual `tb-radios` service for Wi-Fi and Bluetooth.

For development over USB CDC-NCM (`172.16.42.1`), also import `nixosModules.development` and set `tb.dev.sshUser`. It enables key-only SSH, zram, `earlyoom`, graphics benchmarks, and disables sleep.

## Options

- `tb.binaryCache.enable` (default `true`): use `tb-x606f.cachix.org` for kernel and Mesa builds.
- `tb.firmware.enable` (default `false`): install the private GPU and radio firmware.
- `tb.usbNcm.enable` (default `false`): bring up the USB CDC-NCM gadget in initrd and stage 2.
- `tb.dev.sshUser` (default `null`, `development` module): user allowed to SSH over `usb0`.

## Firmware

The GPU and radios require the six files listed in [`nix/firmware.sha256`](nix/firmware.sha256): five MediaTek CONSYS files from the stock vendor image and Linux's `rogue_22.87.104.18_v1.fw` (not Android's `rgx.fw`). Add each to the builder's Nix store:

```sh
nix-store --add-fixed sha256 /path/to/rogue_22.87.104.18_v1.fw
# repeat for the five mediatek/consys/ files in nix/firmware.sha256
```

Set `tb.firmware.enable = true`. With NetworkManager or Bluetooth enabled, load the radios manually with `sudo systemctl start tb-radios`.

## Packages and updating

- `kernel`, `mesa`, `uboot`, `boot-image` (`aarch64-linux`); `uboot`, `boot-image` (`x86_64-linux`).
- System: `sudo nixos-rebuild boot --flake .#tablet` (writes `/boot/extlinux/extlinux.conf`).
- Mesa: `nix flake update mesa`.
- U-Boot: `nix build .#boot-image` produces `result/boot.img` and `result/board.dtb`. Reflash `boot` only when U-Boot or the device tree changes, and keep a known-good backup for recovery.
- CI: GitHub Actions builds and pushes `kernel` (all outputs) and `mesa` to `tb-x606f.cachix.org` on pushes to `main` touching flake, kernel, Mesa, or workflow files, and on manual dispatch.
