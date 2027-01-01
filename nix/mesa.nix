# Only the driver set changes. Pinned nixpkgs still provides libgbm,
# libglvnd, Wayland, Phosh and application libraries.
{ pkgs, src }:
let
  inherit (pkgs) lib;
  llvm = pkgs.mesa.llvmPackages;
  gcc = "${lib.getBin pkgs.stdenv.cc.cc}/bin/${pkgs.stdenv.cc.targetPrefix}gcc";
in pkgs.stdenv.mkDerivation {
  pname = "mesa-tb-x606f";
  version = "27.0.0-devel-4461946b58a";
  inherit src;
  strictDeps = true;
  dontUseCmakeConfigure = true; # Meson may use CMake for LLVM discovery, not to configure Mesa.
  mesonBuildDir = "../build"; # PDSC adds generated include directories by absolute path.
  nativeBuildInputs = with pkgs; [
    bison cmake flex (lib.getBin glslang) meson ninja pkg-config wayland-scanner
    python3 python3Packages.mako python3Packages.packaging python3Packages.ply
    python3Packages.pycparser python3Packages.pyyaml
  ];
  buildInputs = with pkgs; [
    elfutils expat libdrm libgbm libglvnd libx11 libxcb libxext libxfixes
    libxrandr libxshmfence libxxf86vm libxcb-keysyms libdisplay-info spirv-tools
    spirv-llvm-translator udev vulkan-loader wayland wayland-protocols xorgproto zlib zstd
    llvm.clang llvm.clang-unwrapped llvm.libllvm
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
    "-Dallow-broken-lto=true" # Explicit downstream opt-in; upstream does not support LTO.
    "-Db_ndebug=true"
    "-Dplatforms=wayland,x11"
    "-Dgallium-drivers=powervr,llvmpipe"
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
  passthru.commit = "4461946b58a9eb1bad604b4ad364848d5ba7d57f";
  meta = {
    description = "Mesa PowerVR GE8320 drivers for the Lenovo TB-X606F";
    homepage = "https://github.com/redzrush101/mesa-tb-x606f";
    inherit (pkgs.mesa.meta) license;
    platforms = [ "aarch64-linux" ];
  };
}
