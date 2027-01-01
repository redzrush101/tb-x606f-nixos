{ pkgs, src }:
let
  inherit (pkgs) lib;
  llvm = pkgs.mesa.llvmPackages;
  gcc = "${lib.getBin pkgs.stdenv.cc.cc}/bin/${pkgs.stdenv.cc.targetPrefix}gcc";
in
pkgs.stdenv.mkDerivation {
  pname = "mesa-tb-x606f";
  version = "${lib.removeSuffix "\n" (builtins.readFile "${src}/VERSION")}-${
    builtins.substring 0 11 src.rev
  }";
  inherit src;
  strictDeps = true;
  dontUseCmakeConfigure = true;
  mesonBuildDir = "../build"; # PDSC uses absolute paths for generated headers.
  nativeBuildInputs = with pkgs; [
    bison
    cmake
    flex
    (lib.getBin glslang)
    meson
    ninja
    pkg-config
    wayland-scanner
    python3
    python3Packages.mako
    python3Packages.packaging
    python3Packages.ply
    python3Packages.pycparser
    python3Packages.pyyaml
  ];
  buildInputs = with pkgs; [
    elfutils
    expat
    libdrm
    libgbm
    libglvnd
    libx11
    libxcb
    libxext
    libxfixes
    libxrandr
    libxshmfence
    libxxf86vm
    libxcb-keysyms
    libdisplay-info
    spirv-tools
    spirv-llvm-translator
    udev
    vulkan-loader
    wayland
    wayland-protocols
    xorgproto
    zlib
    zstd
    llvm.clang
    llvm.clang-unwrapped
    llvm.libllvm
  ];
  postPatch = ''
    # Clang and LLVM are separate Nix outputs; Mesa searches LLVM's libdir.
    substituteInPlace meson.build --replace-fail \
      'dirs : llvm_libdir' "dirs : [llvm_libdir, '${lib.getLib llvm.clang-unwrapped}/lib']"
  '';
  preConfigure = ''
    export PATH=${lib.getDev llvm.libllvm}/bin:$PATH
    export AR=${gcc}-ar NM=${gcc}-nm RANLIB=${gcc}-ranlib
  '';
  mesonFlags = [
    "-Dauto_features=auto"
    "-Db_lto=true"
    "-Dallow-broken-lto=true"
    "-Db_ndebug=true"
    "-Dplatforms=wayland,x11"
    "-Dgallium-drivers=powervr,zink,llvmpipe"
    "-Dvulkan-drivers=imagination"
    "-Dvulkan-layers="
    "-Dglvnd=enabled"
    "-Degl=enabled"
    "-Dgles2=enabled"
    "-Dglx=dri"
    "-Dgbm=enabled"
    "-Dlibgbm-external=true"
    "-Dllvm=enabled"
    "-Dshared-llvm=enabled"
    "-Dgallium-va=disabled"
    "-Dgallium-rusticl=false"
    "-Dvalgrind=disabled"
    "-Dshader-cache=enabled"
  ];
  postInstall = ''
    for json in "$out"/share/glvnd/egl_vendor.d/*.json; do
      substituteInPlace "$json" --replace-fail '"libEGL_' '"'"$out"'/lib/libEGL_'
    done
  '';
  postFixup = ''
    # Zink dlopens libvulkan.so.1 at runtime, after shrink-rpath runs.
    patchelf --add-rpath ${pkgs.vulkan-loader}/lib "$out"/lib/libgallium*.so
  '';
  passthru.commit = src.rev;
  meta = {
    description = "Mesa PowerVR GE8320 drivers for the Lenovo TB-X606F";
    homepage = "https://github.com/redzrush101/mesa-tb-x606f";
    inherit (pkgs.mesa.meta) license;
    platforms = [ "aarch64-linux" ];
  };
}
