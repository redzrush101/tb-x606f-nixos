{ pkgs }:
let
  inherit (pkgs) lib;
  files = lib.filter (file: file != null) (
    map (builtins.match "([0-9a-f]{64})  (.+)") (lib.splitString "\n" (builtins.readFile ./firmware.sha256))
  );
  filename = file: baseNameOf (lib.last file);
  install = file:
    let
      name = filename file;
      dir = if lib.hasPrefix "firmware/powervr/" (lib.last file) then "powervr" else "mediatek/consys";
      source = (pkgs.requireFile {
        inherit name;
        sha256 = lib.head file;
        message = "Add the matching TB-X606F firmware file: nix-store --add-fixed sha256 path/to/${name}\n";
      }).overrideAttrs { allowSubstitutes = false; };
    in ''install -Dm644 ${source} "$out/lib/firmware/${dir}/${name}"'';
in {
  names = map filename files;
  package = pkgs.runCommand "tb-x606f-private-firmware" {
    preferLocalBuild = true;
    allowSubstitutes = false;
  } (lib.concatMapStringsSep "\n" install files);
}
