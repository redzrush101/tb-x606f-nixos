# Lenovo TB-X606F on NixOS

NixOS for the TB-X606F with U-Boot, PowerVR Mesa and a tablet kernel. The root defaults to eMMC userdata; the flake does not format it.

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

In `tablet.nix`, set `system.stateVersion`, users and SSH keys as usual. Set `tb.phosh.user` and `tb.audio.enable` for Phosh and audio. For SSH over USB, import `nixosModules.development` too and set `tb.dev.enable` and `tb.dev.sshUser`.

Run `cachix use tb-x606f` on the build machine for the ARM64 kernel and Mesa. Update Mesa with `nix flake update mesa`.

For GPU acceleration and radios, see [`nix/firmware.sha256`](nix/firmware.sha256). The radio files come from the stock vendor image; the GPU needs the Linux PowerVR blob, not Android's `rgx.fw`. Run `nix-store --add-fixed sha256 path/to/file` for each matching file on the build machine, then set `tb.firmware.enable = true`. Keep the firmware and any images or systems containing it out of public caches.

Set `tb.radios.wifi` or `tb.radios.bluetooth` to enable the services, then start `tb-radios` manually with `systemctl`.

On the tablet, run `sudo nixos-rebuild boot --flake .#tablet` from your configuration and reboot. NixOS writes `/boot/extlinux/extlinux.conf`.

`nix build .#boot-image` builds the U-Boot `result/boot.img` for the boot partition. Rebuild and reflash it if the kernel's board device tree changes: Linux receives the tree from LK, not from extlinux. Keep the previous boot image for USB recovery.
