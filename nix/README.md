# Lenovo TB-X606F on NixOS

Import `nixosModules.default` for the ARM64 board, stock-LK boot, pinned kernel, PowerVR driver set and optional Phosh, audio and radios. The default root is the tablet's eMMC `userdata` partition; this module does not format it. Core creates no users, installs no SSH keys and adds no development packages. It does not depend on the workspace or `./tb` at evaluation time.

Point a flake input at `nix/` (`?dir=nix` for a Git input). Supply stock firmware as a private non-flake input containing only the six blobs and relative paths in [`firmware.sha256`](firmware.sha256). The local build verifies their hashes. The initrd contains the PowerVR blob for early probe; Wi-Fi and Bluetooth firmware is read from the installed system. Never publish the firmware input, initrd, boot images, or system closures.

```nix
modules = [
  inputs.tb-x606f.nixosModules.default
  {
    tb.stockFirmware = inputs.tablet-firmware.outPath;
    tb.phosh.user = "tablet";
    tb.audio.enable = true;
    users.users.tablet.isNormalUser = true;
    system.stateVersion = "26.11";
  }
];
```

The kernel starts from `Linux-Mainline-on-MT6765/linux-mt6765` at `6e1a5db499ff30df973fae5606691f67a1d33e9f`. The first patch reproduces the kernel source tree already used on the tablet (`e3c497b94d314dad9289127b6ec1ed1e1afd3a08`); the second replaces compiled-in radio blobs with firmware-loader calls. The build uses native ARM64 Clang. `config.system.build.tbBaseDtb` is the unmodified board FDT; the stock-LK module attaches the LK-merged FDT separately. Use `nixosModules.board` instead of `default` if you need to supply a reviewed kernel capsule and choose a different bootloader.

Mesa comes from `redzrush101/mesa-tb-x606f` branch `ge8320-performance`, pinned at `4461946b58a9eb1bad604b4ad364848d5ba7d57f` and built with LTO. It is selected **only** via `hardware.graphics.package`. Phosh, Phoc, libgbm, libglvnd, Prism and Java still use stock nixpkgs packages. The standalone desktop includes Prism; the core module does not impose any applications.

## Public binary cache

[The workflow](../.github/workflows/nixos-cache.yml) builds `kernel` (including modules and development outputs) and `mesa-ge8320` on a native GitHub Actions ARM64 runner. These are the exact derivations used by the core module. Publish the `nix/` directory alongside this workflow and set `CACHIX_AUTH_TOKEN` as a repository secret. The push to `tb-x606f` runs only on the default branch. The workflow never builds or pushes the private system or image outputs. Advance the pinned Mesa revision and lock together; CI does not follow a floating branch.

The core enables `https://tb-x606f.cachix.org` and its signing key unless `tb.binaryCache.enable = false`. On the laptop, configure the same cache first (for example `cachix use tb-x606f` with appropriate Nix daemon permissions), then check `nix build --dry-run '.#kernel^*' .#mesa-ge8320` from `nix/`. A dry run before CI publishes will still list the public packages as builds.

Set `tb.radios.wifi` and/or `tb.radios.bluetooth` to enable the stock userspace services. The driver load remains manual (`sudo systemctl start tb-radios`) because failed early firmware startup has been observed to trip the watchdog. Bring up the tablet over USB first. Keep Wi-Fi credentials in NetworkManager's local state, not in the flake. `tb.audio.enable` installs the board's `mt6765-evk` UCM routing for PipeWire.

## Optional USB development access

Import `nixosModules.development` in addition to the core and set `tb.dev.enable = true` and `tb.dev.sshUser` to an existing account. Supply authorized public keys using NixOS user options, and provision and pin the private SSH host key outside Nix. The module listens only on the direct USB address; NetworkManager leaves `usb0` to networkd. It does not grant sudo access. Set `tb.dev.packages` to the desired nixpkgs tools (for instance `grim`, `mesa-demos`, `vulkan-tools` or `glmark2`) and any separately packaged CTS build.

## Updating

A normal NixOS rebuild changes the active boot profile if the boot inputs are unchanged. For changed kernel, FDT, initrd, kernel arguments or storage, build `config.system.build.tbBootImage`; the stock-LK hook never flashes. Follow the checked MTK update and recovery runbook in the development workspace. Keep a plain copy of the active and fallback boot images outside the Nix store as well as the pinned USB identity.

Once U-Boot is proven, the Linux cutover can replace `stock-lk.nix` with NixOS `generic-extlinux-compatible` and drop `boot-image.nix`, `lk-profile.sh`, `lk-overlay.dtso`, the corresponding LK outputs in `flake.nix` and `images.nix`, and LK-only code in the recovery capsule and `./tb nixos` workflow. Keep the saved MTK rescue bytes; this module does not perform that cutover.

Workspace outputs: `boot-image`/`sd-image` are the original headless SD workflow, `emmc-boot-image` is the headless eMMC counterpart, and `desktop-boot-image` and `desktop-system` select the declarative Phosh configuration. The headless examples use the verified capsule from `TB_NIXOS_INPUTS`. The desktop obtains the SSH public key from that capsule and takes the stock extraction separately in `TB_NIXOS_FIRMWARE`; both variables are workspace conveniences, not dependencies of the importable core. `mesa-ge8320` builds just the public driver package for aarch64-linux and needs no private inputs.
