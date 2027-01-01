#!/usr/bin/env bash
# Invoke as root (sudo -S reads only from the caller's password file).
# Keep a single temporary binfmt registration for the lifetime of the build.
set -euo pipefail
[[ $EUID == 0 && $# -ge 5 && $4 == -- ]] || {
    echo 'usage (root): with-arm-builder.sh QEMU_EXE INPUTS FLAKE -- NIX_BUILD_ARGS...' >&2; exit 2;
}
qemu=$(realpath -e -- "$1")
export TB_NIXOS_INPUTS
TB_NIXOS_INPUTS=$(realpath -e -- "$2")
flake=$(realpath -e -- "$3")
shift 4
[[ $qemu == /nix/store/*/bin/qemu-aarch64 && -x $qemu ]] || exit 2
[[ $(uname -m) == x86_64 ]] || exit 2
path=/proc/sys/fs/binfmt_misc
entry=$path/tb-nixos-arm64
mounted=0
registered=0
cleanup() {
    if ((registered)); then printf '%s\n' -1 > "$entry"; fi
    if ((mounted)); then umount "$path"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
if [[ ! -e $path/register ]]; then
    mount -t binfmt_misc binfmt_misc "$path"
    mounted=1
fi
[[ ! -e $entry && $(<"$path/status") == enabled ]] || exit 1
# ELF64 little-endian EM_AARCH64, ET_EXEC or ET_DYN. F pins the emulator.
magic='\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\xb7\x00'
mask='\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff'
printf ':tb-nixos-arm64:M::%s:%s:%s:F\n' "$magic" "$mask" "$qemu" > "$path/register"
registered=1
qemuStore=${qemu%/bin/qemu-aarch64}
qemuDeps=$(nix-store --query --requisites "$qemuStore" | paste -sd ' ')
# The host QEMU binary may be dynamically linked; expose only its public
# dependency closure to the Nix sandbox, not the host filesystem.
cd "$flake"
nix build --impure --max-jobs 2 --cores 3 \
    --option extra-platforms 'aarch64-linux' \
    --option extra-sandbox-paths "$qemuDeps" \
    --option substituters 'https://cache.nixos.org/' "$@"
