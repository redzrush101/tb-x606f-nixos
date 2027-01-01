# Build locally from the owner's stock extraction. Do not binary-cache this
# output, the initrd or any system closure that contains these blobs.
{ pkgs, source }:
pkgs.runCommand "tb-x606f-private-firmware" {
  preferLocalBuild = true;
  allowSubstitutes = false;
} ''
  (
    cd ${source}
    sha256sum --strict -c ${./firmware.sha256}
    while read -r _ path; do
      case "$path" in
        firmware/powervr/*) install -Dm644 "$path" "$out/lib/$path" ;;
        *) install -Dm644 "$path" "$out/lib/firmware/mediatek/consys/''${path##*/}" ;;
      esac
    done < ${./firmware.sha256}
  )
''
