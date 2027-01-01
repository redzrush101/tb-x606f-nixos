{ pkgs, cfg }:
let
  lib = pkgs.lib;
  system = cfg.system.build.toplevel;
  bootArgs = lib.concatStringsSep " " ([ "root=${cfg.tb.rootDevice}" ] ++ cfg.boot.kernelParams);
in pkgs.runCommand "tb-x606f-lk-boot" {
  nativeBuildInputs = [ pkgs.android-tools pkgs.gzip ];
} ''
  export LC_ALL=C
  source ${./lk-profile.sh}
  init=$(tb_lk_init ${system})
  args="bootopt=64S3,32N2,64N2 init=$init "${lib.escapeShellArg bootArgs}
  [[ $args =~ ^[[:print:]]+$ && ''${#args} -le 511 ]]
  read -r arm_magic < <(od --endian=little -An -tx4 -j56 -N4 ${system}/kernel)
  read -r fdt_magic fdt_size < <(od --endian=big -An -tu4 -N8 ${system}/tb-lk-dtb)
  [[ $arm_magic == 644d5241 ]] && (( $(stat -Lc %s ${system}/kernel) <= 120 * 1024 * 1024 &&
    fdt_magic == 0xd00dfeed && fdt_size >= 40 && fdt_size <= 512 * 1024 - 2047 &&
    fdt_size == $(stat -Lc %s ${system}/tb-lk-dtb) ))
  gzip -9n < ${system}/kernel > kernel
  # Linux uses its real, non-empty initrd. Only the U-Boot payload uses a dummy.
  [[ -s ${system}/initrd ]] && (( $(stat -c %s kernel) + fdt_size >= 512 * 1024 ))
  cat ${system}/tb-lk-dtb >> kernel
  mkdir -p "$out"
  mkbootimg --header_version 1 --pagesize 2048 --base 0x40000000 \
    --kernel_offset 0x80000 --ramdisk_offset 0x11b00000 --tags_offset 0x7880000 \
    --cmdline "$args" --kernel kernel --ramdisk ${system}/initrd -o "$out/boot.img"
  (( $(stat -c %s "$out/boot.img") <= 32 * 1024 * 1024 ))
  printf '%s\n' ${lib.escapeShellArg (toString system)} > "$out/system-path"
  (cd "$out"; sha256sum boot.img system-path > SHA256SUMS)
''
