let
  tools = import ./toolchain.nix { system = builtins.currentSystem; };
in tools.pkgs.mkShell {
  packages = tools.nativeBuildInputs ++ [ tools.cc ];
  CROSS_COMPILE = tools.crossCompile;
}
