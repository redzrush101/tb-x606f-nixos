{
  pkgs,
  src,
  kernel,
}:
let
  cc =
    if pkgs.stdenv.hostPlatform.isAarch64 then
      pkgs.stdenv.cc
    else
      pkgs.pkgsCross.aarch64-multiplatform.stdenv.cc;
  uboot = pkgs.stdenv.mkDerivation {
    pname = "tb-x606f-uboot";
    version = "2027.01-rc1-${builtins.substring 0 12 src.rev}";
    inherit src;
    nativeBuildInputs = with pkgs; [
      bc
      bison
      dtc
      flex
      gnutls
      openssl
      perl
      pkg-config
      swig
      cc
      (python3.withPackages (p: [
        p.libfdt
        p.pyelftools
        p.setuptools
      ]))
    ];
    CROSS_COMPILE = "${cc}/bin/${cc.targetPrefix}";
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
    makeFlags = [
      "u-boot.bin"
      "u-boot.dtb"
    ];
    installPhase = ''
      runHook preInstall
      install -Dm644 u-boot.bin "$out/share/tb-x606f/u-boot.bin"
      install -Dm644 u-boot.dtb "$out/share/tb-x606f/u-boot.dtb"
      install -Dm644 doc/board/mediatek/tb-x606f.rst "$out/share/doc/tb-x606f/board.rst"
      runHook postInstall
    '';

    passthru.bootImage =
      pkgs.runCommand "tb-x606f-uboot-boot"
        {
          nativeBuildInputs = with pkgs; [
            android-tools
            cpio
            dtc
            gzip
          ];
        }
        ''
          image=${uboot}/share/tb-x606f/u-boot.bin
          dtc -q -@ -I dts -O dtb -o lk.dtbo ${./lk-overlay.dtso}
          fdtoverlay -i ${kernel}/dtbs/mediatek/mt6765-lenovo-tab-m10-fhd-plus.dtb -o board.dtb lk.dtbo

          read -r arm_magic < <(od --endian=little -An -tx4 -j56 -N4 "$image")
          fdt_size=$(stat -c %s board.dtb)
          [[ $arm_magic == 644d5241 ]]
          (( $(stat -c %s "$image") <= 120 * 1024 * 1024 ))
          (( fdt_size >= 40 && fdt_size <= 512 * 1024 - 2047 ))
          [[ $(fdtget -t s board.dtb / compatible) == 'lenovo,tab-m10-fhd-plus mediatek,mt6765' ]]
          fdtget -t s board.dtb /chosen bootargs >/dev/null

          gzip -9n < "$image" > kernel
          min=$((512 * 1024 - fdt_size))
          if (( $(stat -c %s kernel) < min )); then
            truncate -s "$min" kernel
          fi
          cat board.dtb >> kernel
          cpio --quiet -o -H newc </dev/null | gzip -n -9 > ramdisk.gz
          mkdir -p "$out"
          mkbootimg --header_version 1 --pagesize 2048 --base 0x40000000 \
            --kernel_offset 0x80000 --ramdisk_offset 0x11b00000 --tags_offset 0x7880000 \
            --cmdline 'bootopt=64S3,32N2,64N2' --kernel kernel --ramdisk ramdisk.gz -o "$out/boot.img"
          (( $(stat -c %s "$out/boot.img") <= 32 * 1024 * 1024 ))
          install -m644 board.dtb "$out/board.dtb"
        '';
  };
in
uboot
