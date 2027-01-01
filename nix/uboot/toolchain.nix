# Use the same freestanding cross compiler for the tablet and the QEMU build.
# This separate pin is the workspace's already built AArch64 GCC toolchain.
{ system }:
let
  src = builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6.tar.gz";
    sha256 = "sha256-NxW4dvb9hbBje56jymYsBWiG0ychvcbDJknuLDnO7zE=";
  };
  pkgs = import src { inherit system; };
  cc = pkgs.pkgsCross.aarch64-multiplatform-musl.stdenv.cc;
in {
  inherit pkgs cc;
  crossCompile = "${cc}/bin/${cc.targetPrefix}";
  nativeBuildInputs = with pkgs; [
    bc bison dtc flex gnutls openssl perl pkg-config swig
    (python3.withPackages (p: [ p.libfdt p.pyelftools p.setuptools ]))
  ];
}
