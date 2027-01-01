{ system }:
let
  tools = import ./toolchain.nix { inherit system; };
  inherit (tools) pkgs;
  rev = "dbd279d9766e2f177901446dbe087cded46154b7";
  pack = pkgs.writeShellApplication {
    name = "tb-pack-lk-uboot";
    runtimeInputs = with pkgs; [ android-tools coreutils cpio dtc gzip ];
    text = ''
      if (( $# != 3 )); then
        echo "Usage: tb-pack-lk-uboot u-boot.bin lenovo-lk.dtb boot.img" >&2
        exit 2
      fi
      read -r arm_magic < <(od --endian=little -An -tx4 -j56 -N4 -- "$1")
      read -r fdt_magic fdt_size < <(od --endian=big -An -tu4 -N8 -- "$2")
      image_size=$(stat -Lc %s -- "$1")
      if [[ $arm_magic != 644d5241 ]] ||
         (( image_size < 64 || image_size > 120 * 1024 * 1024 ||
            fdt_magic != 0xd00dfeed || fdt_size < 40 ||
            fdt_size > 512 * 1024 - 2047 || fdt_size != $(stat -Lc %s -- "$2") )) ||
         [[ $(fdtget -t s "$2" / compatible) != "lenovo,tab-m10-fhd-plus mediatek,mt6765" ]] ||
         ! fdtget -t s "$2" /chosen bootargs >/dev/null; then
        echo "Expected a TB-X606F ARM64 Image and a complete LK DTB within the LK windows" >&2
        exit 1
      fi

      umask 077
      work=$(mktemp -d)
      trap 'rm -rf -- "$work"' EXIT
      gzip -9n < "$1" > "$work/kernel"
      min=$((512 * 1024 - fdt_size))
      if (( $(stat -c %s -- "$work/kernel") < min )); then
        truncate -s "$min" "$work/kernel"
      fi
      cat -- "$2" >> "$work/kernel"
      cpio --quiet -o -H newc </dev/null | gzip -n -9 > "$work/ramdisk.gz"
      mkbootimg --header_version 1 --pagesize 2048 --base 0x40000000 \
        --kernel_offset 0x80000 --ramdisk_offset 0x11b00000 --tags_offset 0x7880000 \
        --cmdline 'bootopt=64S3,32N2,64N2' --kernel "$work/kernel" \
        --ramdisk "$work/ramdisk.gz" -o "$work/boot.img"
      if (( $(stat -c %s -- "$work/boot.img") > 33554432 )); then
        echo "Image exceeds the TB-X606F 32 MiB boot partition" >&2
        exit 1
      fi
      cp -T --update=none-fail -- "$work/boot.img" "$3"
    '';
  };
in pkgs.stdenv.mkDerivation {
  pname = "tb-x606f-uboot";
  version = "2027.01-rc1-${builtins.substring 0 12 rev}";
  src = pkgs.fetchgit {
    name = "u-boot-mt6765-source";
    url = "https://github.com/Linux-Mainline-on-MT6765/u-boot-mt6765.git";
    inherit rev;
    hash = "sha256-59aOmLKHgLmSLLPeWWXaBnkOI5huca9ZY9QU8Y/VfCQ=";
  };
  nativeBuildInputs = tools.nativeBuildInputs ++ [ tools.cc ];
  CROSS_COMPILE = tools.crossCompile;
  SOURCE_DATE_EPOCH = "1798805079";
  enableParallelBuilding = true;
  hardeningDisable = [ "all" ];
  dontStrip = true;

  postPatch = ''
    patchShebangs --build scripts tools
  '';
  configurePhase = ''
    runHook preConfigure
    make mt6765_lenovo_tb_x606f_defconfig
    runHook postConfigure
  '';
  makeFlags = [ "u-boot.bin" "u-boot.dtb" ];
  installPhase = ''
    runHook preInstall
    install -Dm644 u-boot.bin "$out/share/tb-x606f/u-boot.bin"
    install -Dm644 u-boot.dtb "$out/share/tb-x606f/u-boot.dtb"
    install -Dm644 doc/board/mediatek/tb-x606f.rst "$out/share/doc/tb-x606f/board.rst"
    install -Dm755 ${pack}/bin/tb-pack-lk-uboot "$out/bin/tb-pack-lk-uboot"
    runHook postInstall
  '';
}
