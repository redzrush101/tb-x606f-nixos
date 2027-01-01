{ pkgs }:
let
  inherit (pkgs) lib;
  entries = lib.filter (m: m != null) (
    map (builtins.match "([0-9a-f]{64})  (.+)") (
      lib.splitString "\n" (builtins.readFile ./firmware.sha256)
    )
  );
  install =
    entry:
    let
      rel = lib.last entry;
      name = baseNameOf rel;
      source =
        (pkgs.requireFile {
          inherit name;
          sha256 = lib.head entry;
          message = "Add TB-X606F firmware to the Nix store: nix-store --add-fixed sha256 path/to/${name}\n";
        }).overrideAttrs
          { allowSubstitutes = false; };
    in
    ''install -Dm644 ${source} "$out/lib/firmware/${rel}"'';
in
{
  names = map (entry: baseNameOf (lib.last entry)) entries;
  package = pkgs.runCommand "tb-x606f-private-firmware" {
    preferLocalBuild = true;
    allowSubstitutes = false;
  } (lib.concatMapStringsSep "\n" install entries);
}
