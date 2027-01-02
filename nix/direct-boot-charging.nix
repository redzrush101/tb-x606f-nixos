{ pkgs }:
let
  chargeTarget = pkgs.writeShellScript "tb-charge-generator" ''
    read -r cmdline < /proc/cmdline
    case " $cmdline " in
      *" systemd.unit="*) exit 0 ;;
    esac
    case " $cmdline " in
      *" androidboot.mode=charger "*)
        # The early generator directory takes precedence over NixOS's default.target.
        ${pkgs.coreutils}/bin/ln -s /etc/systemd/system/tb-charge.target "$2/default.target"
        ;;
    esac
  '';
  watchInput = pkgs.writeShellScript "tb-charge-watch" ''
    online=/sys/class/power_supply/bq256xx-charger/online
    seen_online=0
    offline=0
    while :; do
      state=
      if [ -r "$online" ]; then
        read -r state < "$online" || state=
      fi
      case "$state" in
        1) seen_online=1; offline=0 ;;
        0) offline=$((offline + seen_online)) ;;
        *) offline=0 ;;
      esac
      if [ "$offline" -ge 3 ]; then
        exec ${pkgs.systemd}/bin/systemctl --no-block poweroff
      fi
      ${pkgs.coreutils}/bin/sleep 2
    done
  '';
in
{
  generators.tb-charge = chargeTarget;
  targets.tb-charge = {
    description = "TB-X606F charge without starting the desktop";
    requires = [ "basic.target" ];
    after = [ "basic.target" ];
  };
  services.tb-charge-watch = {
    description = "Power off when the charging cable is removed";
    wantedBy = [ "tb-charge.target" ];
    unitConfig.ConditionKernelCommandLine = "androidboot.mode=charger";
    serviceConfig.ExecStart = watchInput;
  };
}
