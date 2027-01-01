# Lenovo TB-X606F on NixOS

This flake provides the tablet kernel, PowerVR Mesa drivers and stock-LK boot support. It uses the eMMC userdata partition by default and does not format it.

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

The `tb-x606f` Cachix cache hosts the ARM64 kernel and Mesa. Run `cachix use tb-x606f` on the build machine; build with `nix build '.#kernel^*' .#mesa-ge8320`.

For GPU acceleration and radios, see [`nix/firmware.sha256`](nix/firmware.sha256). The radio files come from the stock vendor image; the GPU needs the Linux PowerVR blob, not Android's `rgx.fw`. Run `nix-store --add-fixed sha256 path/to/file` for each matching file on the build machine, then set `tb.firmware.enable = true`. Keep the firmware and any images or systems containing it out of public caches.

Set `tb.radios.wifi` or `tb.radios.bluetooth` to enable the services, then start `tb-radios` manually with `systemctl`.

Use `nixos-rebuild boot` for updates that leave the boot files unchanged. Otherwise build `.#nixosConfigurations.tablet.config.system.build.tbBootImage` from your own flake.

Copy the new system closure to the tablet with `nix copy`. Verify the image with `sha256sum -c SHA256SUMS` and, on the tablet with the two path files, run `sudo nix-env -p "$(cat profile-path)" --set "$(cat system-path)"` before writing `boot.img` to the boot partition.

Keep the previous boot image and its system profile. If the update fails, restore that image over USB or boot your rescue SD card.
