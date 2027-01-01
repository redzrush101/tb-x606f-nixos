# Sourced by the image builder and NixOS external bootloader hook.
# Identical boot inputs share a profile; changed inputs never overwrite it.
tb_lk_init() {
    local generation=$1 kernel initrd dtb params root key
    kernel=$(readlink "$generation/kernel") &&
    initrd=$(readlink "$generation/initrd") &&
    dtb=$(readlink "$generation/tb-lk-dtb") &&
    params=$(<"$generation/kernel-params") &&
    root=$(<"$generation/tb-lk-root") || return 1
    key=$(printf '%s\0' tb-lk-v1 "$kernel" "$initrd" "$dtb" "$params" "$root" | sha256sum) || return 1
    printf '/nix/var/nix/profiles/tb-lk-%s/init\n' "${key%% *}"
}
