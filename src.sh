#!/system/bin/sh

exec 3>&1 4>&2
exec >/dev/null 2>&1

HZ_FORCE=""
DANGEROUS_THERMAL=1
DO_RESTART_UI=1
DO_CLEANUP=1
DO_FORCESTOP_APPS=1

[ -n "$Y" ] || Y="$(printf '\033[1;33m')"
[ -n "$NC" ] || NC="$(printf '\033[0m')"

BOX_W=35
BOX_TOP="╔═══════════════════════════════════╗"
BOX_BOT="╚═══════════════════════════════════╝"

out(){ printf "%s\n" "$*" >&3; }

box_open(){ printf "%s%s%s\n" "$Y" "$BOX_TOP" "$NC" >&3; }
box_close(){ printf "%s%s%s\n" "$Y" "$BOX_BOT" "$NC" >&3; }

box_line_center(){
  s="$1"
  [ -n "$s" ] || s=""
  s="$(printf "%s" "$s" | tr '\r' ' ')"
  l="$(printf "%s" "$s" | wc -m | tr -d ' ')"
  if [ "$l" -gt "$BOX_W" ]; then
    s="$(printf "%s" "$s" | cut -c1-"$BOX_W")"
    l="$BOX_W"
  fi
  padl=$(( (BOX_W - l) / 2 ))
  padr=$(( BOX_W - l - padl ))
  printf "%s║%*s%s%*s║%s\n" "$Y" "$padl" "" "$s" "$padr" "" "$NC" >&3
}

box_blank(){ box_line_center ""; }

repeat_char(){
  ch="$1"; n="$2"; outc=""
  while [ "$n" -gt 0 ]; do outc="${outc}${ch}"; n=$((n-1)); done
  printf "%s" "$outc"
}

bar_line(){
  pct="$1"; w=22
  [ -n "$pct" ] || pct=0
  [ "$pct" -lt 0 ] && pct=0
  [ "$pct" -gt 100 ] && pct=100
  filled=$((pct*w/100))
  empty=$((w-filled))
  printf "%s %s%%" "$(repeat_char "█" "$filled")$(repeat_char "░" "$empty")" "$pct"
}

print_tweak(){
  name="$1"; pct="$2"
  box_line_center "$name"
  box_line_center "$(bar_line "$pct")"
  box_blank
}

uid_now(){ id -u 2>/dev/null | tr -d '\r'; }

has_su(){
  command -v su >/dev/null 2>&1 &&
    su -c 'id -u' 2>/dev/null | tr -d '\r' | grep -q '^0$'
}

can_root(){ [ "$(uid_now)" = "0" ] || has_su; }

r(){
  if [ "$(uid_now)" = "0" ]; then sh -c "$*" >/dev/null 2>&1
  else su -c "$*" >/dev/null 2>&1
  fi
}

gp(){ getprop "$1" 2>/dev/null | tr -d '\r'; }

sg(){ settings get "$1" "$2" 2>/dev/null | tr -d '\r'; }

sp(){ settings put "$1" "$2" "$3" >/dev/null 2>&1; }

spex(){ v="$(sg "$1" "$2")"; [ -n "$v" ] && [ "$v" != "null" ] && sp "$1" "$2" "$3"; }

try_settings(){
  k="__latopt_test"
  old="$(sg global "$k")"
  sp global "$k" 1
  new="$(sg global "$k")"
  sp global "$k" "$old"
  [ "$new" = "1" ]
}

detect_hz(){
  hz="$(dumpsys display 2>/dev/null | grep -Eo '[0-9]+(\.[0-9]+)? ?fps' | tr -d ' ' | sed 's/fps//' | sort -nr | head -n1)"
  case "$hz" in ''|*[!0-9.]* ) echo "" ;; * ) echo "$hz" ;; esac
}

cpu_last(){ ls -d /sys/devices/system/cpu/cpu[0-9]* 2>/dev/null | sed 's#.*/cpu##' | sort -n | tail -n1; }
cpu_range_full(){ last="$(cpu_last)"; [ -n "$last" ] || last=0; echo "0-$last"; }
cpu_range_little(){ last="$(cpu_last)"; [ -n "$last" ] || last=0; half=$(( last / 2 )); [ "$half" -lt 0 ] && half=0; echo "0-$half"; }

prop_set(){ command -v setprop >/dev/null 2>&1 && setprop "$1" "$2" >/dev/null 2>&1 || true; }

sysctl_set(){
  k="$1"; v="$2"
  if command -v sysctl >/dev/null 2>&1; then sysctl -w "$k=$v" >/dev/null 2>&1 && return 0; fi
  pth="/proc/sys/$(echo "$k" | tr . /)"
  [ -f "$pth" ] && r "echo '$v' > '$pth'" || true
}

detect_gpu(){
  b="$(gp ro.board.platform | tr '[:upper:]' '[:lower:]')"
  s="$(gp ro.product.board | tr '[:upper:]' '[:lower:]')"
  if echo "$b $s" | grep -qE "sm[0-9]+|sdm|msm|qcom"; then echo "adreno"; return; fi
  if echo "$b $s" | grep -qE "mt[0-9]+|mediatek|exynos|samsung|kirin"; then echo "mali"; return; fi
  [ -d /sys/class/kgsl/kgsl-3d0 ] && { echo "adreno"; return; }
  echo "unknown"
}

detect_skin_line(){
  oneui="$(gp ro.build.version.oneui)"; [ -n "$oneui" ] && [ "$oneui" != "unknown" ] && { echo "One UI: $oneui"; return; }
  sep="$(gp ro.build.version.sep)"; [ -n "$sep" ] && [ "$sep" != "unknown" ] && { echo "One UI: $sep"; return; }
  coloros="$(gp ro.build.version.opporom)"; [ -n "$coloros" ] && [ "$coloros" != "unknown" ] && { echo "ColorOS: $coloros"; return; }
  realmeui="$(gp ro.build.version.realmeui)"; [ -n "$realmeui" ] && [ "$realmeui" != "unknown" ] && { echo "realme UI: $realmeui"; return; }
  miui="$(gp ro.miui.ui.version.name)"; [ -n "$miui" ] && [ "$miui" != "unknown" ] && { echo "MIUI: $miui"; return; }
  hyperos="$(gp ro.mi.os.version.name)"; [ -n "$hyperos" ] && [ "$hyperos" != "unknown" ] && { echo "HyperOS: $hyperos"; return; }
  emui="$(gp ro.build.version.emui)"; [ -n "$emui" ] && [ "$emui" != "unknown" ] && { echo "EMUI: $emui"; return; }
  oxygen="$(gp ro.oxygen.version)"; [ -n "$oxygen" ] && [ "$oxygen" != "unknown" ] && { echo "OxygenOS: $oxygen"; return; }
  rom="$(gp ro.build.display.id)"; [ -n "$rom" ] && { echo "ROM: $rom"; return; }
  echo "ROM: Unknown"
}

get_cpu_line(){
  c="$(grep -m1 -E 'model name|Hardware|Processor' /proc/cpuinfo 2>/dev/null | cut -d: -f2- | sed 's/^ *//')"
  [ -n "$c" ] || c="$(gp ro.hardware)"
  [ -n "$c" ] || c="$(gp ro.product.cpu.abi)"
  [ -n "$c" ] || c="Unknown"
  echo "$c"
}

get_gpu_line(){
  if [ -f /sys/class/kgsl/kgsl-3d0/gpu_model ]; then
    g="$(cat /sys/class/kgsl/kgsl-3d0/gpu_model 2>/dev/null)"
    [ -n "$g" ] && { echo "$g"; return; }
  fi
  g="$(gp ro.hardware.egl)"
  [ -n "$g" ] || g="$(detect_gpu)"
  [ -n "$g" ] || g="Unknown"
  echo "$g"
}

apply_common(){
  hz="$HZ_FORCE"; [ -n "$hz" ] || hz="$(detect_hz)"; [ -n "$hz" ] || hz="120.0"
  sp global window_animation_scale 0.25
  sp global transition_animation_scale 0.25
  sp global animator_duration_scale 0.25
  spex system peak_refresh_rate "$hz"
  spex system min_refresh_rate "$hz"
  spex system user_refresh_rate "$hz"
  sp system pointer_speed 7
  spex secure long_press_timeout 200
  spex secure multi_press_timeout 200
  spex secure key_repeat_delay 150
  spex secure key_repeat_timeout 300
  spex system touch_sensitivity_enabled 1
  spex secure touch_sensitivity_enabled 1
  spex global disable_window_blurs 1
  spex global accessibility_reduce_transparency 1
  cmd power set-adaptive-power-saver-enabled false >/dev/null 2>&1 || true
  cmd power set-fixed-performance-mode-enabled true >/dev/null 2>&1 || true
  cmd power set-mode 0 true >/dev/null 2>&1 || true
}

apply_props_and_net(){
  prop_set debug.hwui.renderer skiagl
  prop_set debug.hwui.use_buffer_age false
  prop_set debug.composition.type gpu
  prop_set debug.egl.swapinterval 0
  prop_set debug.sf.disable_backpressure 1
  prop_set debug.sf.latch_unsignaled 1
  prop_set persist.vendor.qti.inputopts.enable true
  prop_set persist.vendor.qti.inputopts.movetouchslop 0.6
  prop_set ro.input.no_resample 1
  prop_set ro.input.noresample 1
  prop_set debug.input.latency 1
  prop_set touch.pressure.scale 0.001
  sysctl_set net.ipv4.tcp_congestion_control bbr
  sysctl_set net.ipv4.tcp_congestion_control cubic
  sysctl_set net.ipv4.tcp_low_latency 1
  sysctl_set net.ipv4.tcp_fastopen 3
  sysctl_set net.ipv4.tcp_timestamps 1
  sysctl_set net.ipv4.tcp_slow_start_after_idle 0
  sysctl_set net.ipv4.tcp_no_metrics_save 1
  sysctl_set net.ipv4.tcp_tw_reuse 1
}

apply_root_core(){
  full="$(cpu_range_full)"; little="$(cpu_range_little)"
  for f in /dev/cpuset/top-app/cpus /dev/cpuset/foreground/cpus; do r "[ -f '$f' ] && echo '$full' > '$f' || true"; done
  for f in /dev/cpuset/background/cpus /dev/cpuset/system-background/cpus; do r "[ -f '$f' ] && echo '$little' > '$f' || true"; done
  for f in /dev/stune/top-app/schedtune.boost /dev/stune/foreground/schedtune.boost; do r "[ -f '$f' ] && echo '15' > '$f' || true"; done
  for f in /dev/stune/top-app/schedtune.prefer_idle /dev/stune/foreground/schedtune.prefer_idle; do r "[ -f '$f' ] && echo '1' > '$f' || true"; done
  for f in /dev/stune/background/schedtune.boost /dev/stune/system-background/schedtune.boost; do r "[ -f '$f' ] && echo '0' > '$f' || true"; done
  for p in /sys/module/cpu_boost/parameters/input_boost_ms /sys/module/cpu_boost/parameters/input_boost_duration_ms /sys/module/msm_performance/parameters/touchboost_ms /sys/module/msm_performance/parameters/touchboost_duration /sys/kernel/touch_boost/duration; do r "[ -f '$p' ] && echo '450' > '$p' || true"; done
  for p in /sys/module/cpu_boost/parameters/input_boost_enabled /sys/module/msm_performance/parameters/touchboost /sys/kernel/touch_boost/enabled; do r "[ -f '$p' ] && echo '1' > '$p' || true"; done
  r "[ -f /proc/sys/kernel/sched_boost ] && echo 1 > /proc/sys/kernel/sched_boost || true"
  for gov in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do r "[ -f '$gov' ] || continue; base='${gov%/scaling_governor}'; av=\$(cat \"\$base/scaling_available_governors\" 2>/dev/null); g=\$(printf '%s\n' \"\$av\" | tr ' ' '\n' | grep -x performance | head -n1); [ -z \"\$g\" ] && g=\$(printf '%s\n' \"\$av\" | tr ' ' '\n' | grep -x schedutil | head -n1); [ -n \"\$g\" ] && echo \"\$g\" > '$gov' || true"; done
  for minf in /sys/devices/system/cpu/cpu*/cpufreq/scaling_min_freq; do r "[ -f '$minf' ] || continue; base='${minf%/scaling_min_freq}'; max=\$(cat \"\$base/cpuinfo_max_freq\" 2>/dev/null); cur=\$(cat '$minf' 2>/dev/null); case \"\$max\" in ''|*[!0-9]*) continue;; esac; up=\$(( max*30/100 )); case \"\$cur\" in ''|*[!0-9]*) cur=0;; esac; [ \"\$cur\" -gt \"\$up\" ] && up=\"\$cur\"; echo \"\$up\" > '$minf' || true"; done
  for q in /sys/block/*/queue; do r "[ -d '$q' ] || continue; sch='$q/scheduler'; ra='$q/read_ahead_kb'; if [ -f \"\$sch\" ]; then av=\$(cat \"\$sch\" 2>/dev/null); echo \"\$av\" | grep -q mq-deadline && echo mq-deadline > \"\$sch\" || (echo \"\$av\" | grep -q deadline && echo deadline > \"\$sch\" || (echo \"\$av\" | grep -q noop && echo noop > \"\$sch\" || true)); fi; [ -f \"\$ra\" ] && echo 128 > \"\$ra\" || true; [ -f '$q/iostats' ] && echo 0 > '$q/iostats' || true; [ -f '$q/add_random' ] && echo 0 > '$q/add_random' || true; [ -f '$q/rq_affinity' ] && echo 2 > '$q/rq_affinity' || true; [ -f '$q/nr_requests' ] && echo 1024 > '$q/nr_requests' || true; [ -f '$q/nomerges' ] && echo 2 > '$q/nomerges' || true"; done
  r "[ -f /proc/sys/vm/swappiness ] && echo 20 > /proc/sys/vm/swappiness || true"
  r "[ -f /proc/sys/vm/vfs_cache_pressure ] && echo 100 > /proc/sys/vm/vfs_cache_pressure || true"
  r "[ -f /proc/sys/vm/dirty_background_ratio ] && echo 3 > /proc/sys/vm/dirty_background_ratio || true"
  r "[ -f /proc/sys/vm/dirty_ratio ] && echo 10 > /proc/sys/vm/dirty_ratio || true"
  r "[ -f /proc/sys/vm/overcommit_memory ] && echo 1 > /proc/sys/vm/overcommit_memory || true"
  r "[ -f /proc/sys/vm/page-cluster ] && echo 0 > /proc/sys/vm/page-cluster || true"
  gpu="$(detect_gpu)"
  if [ "$gpu" = "adreno" ] && [ -d /sys/class/kgsl/kgsl-3d0 ]; then
    r "[ -f /sys/class/kgsl/kgsl-3d0/devfreq/governor ] && echo performance > /sys/class/kgsl/kgsl-3d0/devfreq/governor || true"
    r "[ -f /sys/class/kgsl/kgsl-3d0/force_clk_on ] && echo 1 > /sys/class/kgsl/kgsl-3d0/force_clk_on || true"
    r "[ -f /sys/class/kgsl/kgsl-3d0/force_bus_on ] && echo 1 > /sys/class/kgsl/kgsl-3d0/force_bus_on || true"
    r "[ -f /sys/class/kgsl/kgsl-3d0/force_rail_on ] && echo 1 > /sys/class/kgsl/kgsl-3d0/force_rail_on || true"
    r "[ -f /sys/class/kgsl/kgsl-3d0/throttling ] && echo 0 > /sys/class/kgsl/kgsl-3d0/throttling || true"
    r "[ -f /sys/module/adreno_idler/parameters/adreno_idler_active ] && echo N > /sys/module/adreno_idler/parameters/adreno_idler_active || true"
  elif [ "$gpu" = "mali" ]; then
    for mp in /sys/devices/platform/*/mali /sys/devices/*.mali /sys/devices/platform/*/*mali*; do
      r "[ -f '$mp/devfreq/mali/governor' ] && echo performance > '$mp/devfreq/mali/governor' || true"
      r "[ -f '$mp/power_policy' ] && echo always_on > '$mp/power_policy' || true"
    done
  fi
  r "[ -f /sys/module/usbhid/parameters/mousepoll ] && echo 1 > /sys/module/usbhid/parameters/mousepoll || true"
  for poll_file in /sys/class/input/input*/poll_delay; do r "[ -f '$poll_file' ] && echo 1 > '$poll_file' || true"; done
  r "for is in /sys/devices/system/cpu/cpu*/cpuidle/state*/disable; do [ -f \"\$is\" ] && echo 1 > \"\$is\" 2>/dev/null; done || true"
  r "for pq in /sys/class/devfreq/*/pm_qos_latency_us; do [ -f \"\$pq\" ] && echo 0 > \"\$pq\" 2>/dev/null; done || true"
  r "find /sys/class /sys/devices -maxdepth 6 -type f 2>/dev/null | grep -Ei '(touch|touchpanel|tp|synaptics|goodix|focal|ft|sec_touch)' | grep -Ei '(rate|hz|sampling|report|game|boost|switch|mode|latency|poll)' | head -n 80 | while IFS= read -r n; do [ -f \"\$n\" ] || continue; cur=\$(cat \"\$n\" 2>/dev/null); [ -n \"\$cur\" ] || continue; max=\$(echo \"\$cur\" | tr -c '0-9' ' ' | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -n | tail -n1); if [ -z \"\$max\" ]; then b=\$(basename \"\$n\"); echo \"\$b\" | grep -Eq '(enable|switch|game|boost|mode)' && max=1 || continue; fi; echo \"\$max\" > \"\$n\" 2>/dev/null || true; done"
}

apply_dangerous_thermal(){
  [ "$DANGEROUS_THERMAL" = "1" ] || return 0
  r "stop thermal-engine 2>/dev/null || true"
  r "stop thermald 2>/dev/null || true"
  r "stop mi_thermald 2>/dev/null || true"
  r "stop thermanager 2>/dev/null || true"
  for z in /sys/class/thermal/thermal_zone*/mode /sys/devices/virtual/thermal/thermal_zone*/mode; do r "[ -f '$z' ] && echo disabled > '$z' || true"; done
  for tp in /sys/devices/virtual/thermal/thermal_zone*/trip_point_*_temp; do r "[ -f '$tp' ] && echo 120000 > '$tp' || true"; done
  for cd in /sys/devices/virtual/thermal/cooling_device*/cur_state; do r "[ -f '$cd' ] && echo 0 > '$cd' || true"; done
}

cleanup_optional(){
  [ "$DO_CLEANUP" = "1" ] || return 0
  command -v fstrim >/dev/null 2>&1 && r "fstrim -v /data >/dev/null 2>&1 || true"
  command -v fstrim >/dev/null 2>&1 && r "fstrim -v /cache >/dev/null 2>&1 || true"
  r "[ -f /proc/sys/vm/drop_caches ] && echo 3 > /proc/sys/vm/drop_caches || true"
}

forcestop_optional(){
  [ "$DO_FORCESTOP_APPS" = "1" ] || return 0
  KA="systemui|gms|launcher|inputmethod|phone"
  r "for pk in \$(pm list packages -e 2>/dev/null | cut -d: -f2); do echo \"\$pk\" | grep -qE \"$KA\" || am force-stop \"\$pk\" 2>/dev/null; done || true"
}

restart_ui_optional(){
  [ "$DO_RESTART_UI" = "1" ] || return 0
  prop_set ctl.restart surfaceflinger
  prop_set ctl.restart zygote
}

print_header_boxes(){
  box_open
  box_blank
  box_line_center "Developer: Nguyễn Cường Thịnh"
  box_line_center "( Cthinhdzs1tg )"
  box_line_center "Version: 3.6.7.9"
  box_line_center "OS Support: Android"
  box_blank
  box_close

  cpu="$(get_cpu_line)"
  gpu="$(get_gpu_line)"
  skin="$(detect_skin_line)"
  av="$(gp ro.build.version.release)"; [ -n "$av" ] || av="Unknown"
  kv="$(uname -r 2>/dev/null)"; [ -n "$kv" ] || kv="$(cat /proc/version 2>/dev/null | cut -d' ' -f3)"; [ -n "$kv" ] || kv="Unknown"
  bn="$(gp ro.build.display.id)"; [ -n "$bn" ] || bn="$(gp ro.build.id)"; [ -n "$bn" ] || bn="Unknown"

  box_open
  box_blank
  box_line_center "DEVICE INFORMATION"
  box_blank
  box_line_center "CPU: $cpu"
  box_line_center "GPU: $gpu"
  box_line_center "$skin"
  box_line_center "Android: $av"
  box_line_center "Kernel: $kv"
  box_line_center "Build: $bn"
  box_blank
  box_close

  ROOT=0; can_root && ROOT=1
  if [ "$ROOT" = "1" ]; then
    cpu_p=100; gpu_p=100; scr_p=95; touch_p=100; net_p=90; mem_p=95; io_p=95; thr_p=100
  else
    cpu_p=70; gpu_p=70; scr_p=90; touch_p=85; net_p=85; mem_p=80; io_p=75; thr_p=50
  fi

  box_open
  box_blank
  print_tweak "CPU Tweak" "$cpu_p"
  print_tweak "GPU Tweak" "$gpu_p"
  print_tweak "Screen Tweak" "$scr_p"
  print_tweak "Touch Tweak" "$touch_p"
  print_tweak "Network Tweak" "$net_p"
  print_tweak "Memory Tweak" "$mem_p"
  print_tweak "I/O Tweak" "$io_p"
  print_tweak "Thermal Tweak" "$thr_p"
  box_close
}

print_footer_box(){
  box_open
  box_blank
  box_line_center "THANKS FOR USING TWEAK"
  box_blank
  box_line_center "Tiktok: @cthinhhhhh"
  box_line_center "Facebook: cthinhhhh"
  box_line_center "Discord: D4PpvHbW"
  box_line_center "Telegram: Cthinhdzs1tg"
  box_line_center "Zalo: 84965168228"
  box_blank
  box_close
}

main(){
  print_header_boxes
  if try_settings; then
    apply_common
    apply_props_and_net
  fi
  if can_root; then
    apply_root_core
    apply_dangerous_thermal
    forcestop_optional
    cleanup_optional
    restart_ui_optional
  fi
  sync >/dev/null 2>&1 || true
  print_footer_box
}

main
echo "Done" >&3
