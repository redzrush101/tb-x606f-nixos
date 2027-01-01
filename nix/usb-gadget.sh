# Sourced by the Nix-generated script. No secrets, DHCP, routing, or shell on USB.
set -eu
G=/sys/kernel/config/usb_gadget/tb-nixos
# MUSB may register after the systemd uevent trigger returns. Bound the wait.
controller=
for ((i=0; i<12; i++)); do
    set -- /sys/class/udc/*
    if [[ -e $1 ]]; then
        [[ $# == 1 ]] || { echo 'TB NCM: multiple UDCs' >&2; exit 1; }
        controller=${1##*/}
        break
    fi
    sleep 1
done
[[ -n $controller ]] || { echo 'TB NCM: no tablet UDC' >&2; exit 1; }
if [[ -f $G/UDC ]] && [[ $(<"$G/UDC") == "$controller" ]]; then exit 0; fi
mkdir -p "$G/strings/0x409" "$G/configs/c.1/strings/0x409" "$G/functions/ncm.usb0"
printf '0x1d6b\n' > "$G/idVendor"
printf '0x0103\n' > "$G/idProduct"
printf 'TB-X606F NixOS\n' > "$G/strings/0x409/product"
printf 'NCM\n' > "$G/configs/c.1/strings/0x409/configuration"
printf '02:00:00:60:6f:11\n' > "$G/functions/ncm.usb0/dev_addr"
printf '02:00:00:60:6f:12\n' > "$G/functions/ncm.usb0/host_addr"
[[ -L $G/configs/c.1/ncm.usb0 ]] || ln -s "$G/functions/ncm.usb0" "$G/configs/c.1/"
printf '%s\n' "$controller" > "$G/UDC"
