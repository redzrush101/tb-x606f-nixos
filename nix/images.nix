{ pkgs, cfg, nixpkgsSource }:
let
  lib = pkgs.lib;
  layout = import ./layout.nix;
  system = cfg.system.build.toplevel;
  # The host builds filesystems and assembles LK bytes, but the closure is
  # native ARM to share cache.nixos.org paths, not a fully cross-built desktop.
  ext4 = pkgs.callPackage (nixpkgsSource + "/nixos/lib/make-ext4-fs.nix") {
    volumeLabel = layout.sdRootLabel;
    uuid = layout.sdFsId;
    storePaths = [ system ];
    populateImageCommands = ''mkdir -p files/etc files/var/lib'';
  };
in {
  inherit system;
  inherit (cfg.system.build) initialRamdisk;
  boot-image = import ./boot-image.nix { inherit pkgs cfg; };
  sd-image = assert cfg.tb.rootDevice == layout.sdRootDevice;
    pkgs.runCommand "tb-x606f-sd-image" {
      nativeBuildInputs = [ pkgs.e2fsprogs pkgs.gzip pkgs.util-linux ];
    } ''
      mkdir -p "$out"
      cp --sparse=always ${ext4} root.img
      chmod u+w root.img
      truncate -s +256M root.img
      E2FSPROGS_FAKE_TIME=1 resize2fs root.img
      e2fsck -fn root.img
      bytes=$(stat -c %s root.img)
      if (( bytes % 512 )); then echo 'Unaligned root image' >&2; exit 1; fi
      truncate -s $((bytes + 2 * 1024 * 1024)) sd.img
      sfdisk --no-reread --no-tell-kernel sd.img <<EOF
      label: gpt
      label-id: ${layout.sdDiskId}
      unit: sectors

      start=2048, size=$((bytes / 512)), type=linux, uuid=${layout.sdPartitionId}, name="${layout.sdRootLabel}"
      EOF
      dd if=root.img of=sd.img bs=1M seek=1 conv=notrunc,sparse status=none
      sfdisk --verify sd.img
      sfdisk --json sd.img > "$out/partition.json"
      sha256sum sd.img > "$out/raw.sha256"
      stat -c %s sd.img > "$out/raw.bytes"
      printf '%s\n' ${lib.escapeShellArg layout.sdFsId} > "$out/fs-uuid"
      printf '%s\n' ${lib.escapeShellArg (toString system)} > "$out/system-path"
      gzip -3n < sd.img > "$out/sd.img.gz"
      (cd "$out"; sha256sum sd.img.gz partition.json raw.sha256 raw.bytes fs-uuid system-path > SHA256SUMS)
    '';
}
