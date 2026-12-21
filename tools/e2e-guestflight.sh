#!/usr/bin/env bash
# Two-client guest-flight check for Iron Jetpacks (gap 7).
#
# Host (Alice, --offscreen as in tools/e2e.sh) opens its world to LAN
# (`lan open 0 commands`); a headless guest (Bob, second socket, own scratch
# home) joins with `connect`. The host measures its own baseline windows
# first (charged iron jetpack, engine on: vertical rise with jump held, and
# forward travel with jump+forward held), then equips the guest from the
# host console and drives the guest's own keys through the guest socket:
#   * guest control: full tank, engine off -> vanilla jump only;
#   * guest charged vertical: jump key -- the guest client sends
#     PlayerInput flags (jump 16, pin protocol play.rs "forward 1, backward
#     2, left 4, right 8, jump 16, shift 32, sprint 64"), the server hook
#     `player_input` decodes them (runtime FLAG_JUMP=16) and the same
#     flight `step` pushes the guest; guest `ctl state` rise and the fuel
#     drained on the guest's own chest stack are asserted against the host
#     baseline window measured minutes earlier in the same run;
#   * guest charged forward: jump+forward keys (flags 16|1 = 17) ->
#     guest dx/dz/dist and vz_max against the host forward window;
#   * guest hover: `/ironjetpacks hover` from the guest's chat, airborne
#     fall vy_min band vs the hover-off free-fall control, and held sneak
#     in hover (shift flag 32) at the descend band;
#   * guest throttle: two `/ironjetpacks throttle down` chats -> 0.6, then
#     a jump window whose vy_max sits in the throttled band;
#   * guest flag matrix (host same-window baselines measured in-leg first,
#     expected bands printed before any guest leg plays): sprint pre-engaged
#     while moving (flags space|forward|sprint = 16|1|64 = 81), back
#     (16|2 = 18), left (16|4 = 20), right (16|8 = 24).
# `SELFTEST=1` inverts the guest sprint vz class (expects it at or below the
# host forward class), so that run must FAIL at the sprint leg.
# GAME/CTL come from launcher-game.sh's env block (the 0.2.6 game in
# ~/.cache/horizon-e2e); run under
#   BUILD_LOCAL=1 ports/tools/build-slot.sh e2e --job e2e-ironjetpacks \
#     --port ports/ironjetpacks -- bash ports/ironjetpacks/tools/e2e-guestflight.sh
set -euo pipefail

CLONE=${CLONE:-$PWD}
CTL=${CTL:-$CLONE/ports/_shared/bin/horizon-11cd443/horizon-ctl}
GAME=${GAME:-$CLONE/ports/ironjetpacks/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
HOST_SOCK=${SOCK:-/tmp/opencode/ironjetpacks-guest-host.sock}
GUEST_SOCK=${GSOCK:-/tmp/opencode/ironjetpacks-guest-guest.sock}
HOST_NAME=Alice
GUEST_NAME=Bob

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }

SCRATCH=$(mktemp -d /tmp/opencode/ironjetpacks-guest-home.XXXXXX)
HOST_ENV=(HORIZON_HOME=$SCRATCH/host/game HORIZON_LAUNCHER_HOME=$SCRATCH/host/launcher
          XDG_DATA_HOME=$SCRATCH/host/data XDG_CONFIG_HOME=$SCRATCH/host/config HORIZON_NO_AUDIO=1)
GUEST_ENV=(HORIZON_HOME=$SCRATCH/guest/game HORIZON_LAUNCHER_HOME=$SCRATCH/guest/launcher
           XDG_DATA_HOME=$SCRATCH/guest/data XDG_CONFIG_HOME=$SCRATCH/guest/config HORIZON_NO_AUDIO=1)
mkdir -p "$SCRATCH/host" "$SCRATCH/guest"
rm -f "$HOST_SOCK" "$GUEST_SOCK"

host_ctl() { ( cd "$SCRATCH/host" && env "${HOST_ENV[@]}" "$CTL" --socket "$HOST_SOCK" "$@" ); }
guest_ctl() { ( cd "$SCRATCH/guest" && env "${GUEST_ENV[@]}" "$CTL" --socket "$GUEST_SOCK" "$@" ); }
fail() { echo "FAIL: $*" >&2; exit 1; }
rise() { awk -v a="$1" -v b="$2" 'BEGIN { if (a !~ /^-?[0-9.]+$/ || b !~ /^-?[0-9.]+$/) exit 2; print a - b }'; }

cleanup() {
    guest_ctl quit >/dev/null 2>&1 || true
    host_ctl quit >/dev/null 2>&1 || true
    sleep 1
    rm -rf "$SCRATCH" 2>/dev/null || true
}
finish() { local s=$?; cleanup; echo "EXIT:$s"; }
trap finish EXIT

# --- state readers, parameterised by client fn (host_ctl|guest_ctl) --------
pos() { "$1" state | jq -r ".player.position[$2]"; }
vel() { "$1" state | jq -r ".player.velocity[$2]"; }
ground() { "$1" state | jq -r '.player.on_ground'; }
wait_ground() { # wait_ground FN LABEL
    local fn=$1 label=$2 g=
    for _ in $(seq 1 60); do
        g=$(ground "$fn")
        [ "$g" = "true" ] && return 0
        sleep 0.25
    done
    fail "$label is not on the floor (on_ground=$g)"
}
chest_energy() { # chest_energy FN
    "$1" inventory | jq -c '.armor[] | select(.part=="chest")' \
        | jq -r '.components // ""' | grep -o 'horizon_energy:[0-9]*' | head -1 | cut -d: -f2 || true
}
chest_stack() { "$1" inventory | jq -c '.armor[] | select(.part=="chest")'; }
latest_msg() { "$1" messages 40 | jq -r '.chat[]' | grep "$2" | head -1 || true; }

# Median of the vy samples passed as arguments (same helper as
# tools/e2e.sh since the fmthover slice): sampled client vy lags the
# per-tick push-sync target, so a window minimum measures scheduler
# jitter on an extreme-value statistic; hover legs assert on the
# median (bound -0.45 unchanged) plus a vy_min floor (-0.75).
vy_median() {
    printf '%s\n' "$@" | sort -n | awk '{ a[NR] = $1 } END {
        lo = int((NR + 1) / 2); hi = int((NR + 2) / 2)
        print (a[lo] + a[hi]) / 2 }'
}

# One sampling window: MODE vertical (space) | forward (space+w) | sprint
# (space+w+ctrl, pre-engaged while moving) | back (space+s) | left
# (space+a) | right (space+d). Echoes
# "dx dz dist rise vy_max vz_max vx_max vy_min vy_median".
flight_window() { # flight_window LABEL FN MODE
    local label=$1 fn=$2 mode=$3
    local x0 z0 y0 x z y vx vy vz peak vy_max=0 vy_min=999 vz_max=0 vx_max=0 row
    local -a vy_samples=()
    if [ "$mode" = sprint ]; then
        # Sprint engages only once already moving (e2e.sh horiz_window,
        # measured there: ctrl+w from a standstill may never engage);
        # walk first, then sprint, then start the measured window already
        # sprinting (flags 16|1|64 = 81 for a guest).
        "$fn" key w down >/dev/null
        sleep 0.5
        "$fn" key ctrl down >/dev/null
        sleep 0.4
    fi
    x0=$(pos "$fn" 0); z0=$(pos "$fn" 2); y0=$(pos "$fn" 1); peak=$y0
    echo "  $label start x=$x0 z=$z0 y=$y0" >&2
    "$fn" key space down >/dev/null
    case "$mode" in
        forward) "$fn" key w down >/dev/null ;;
        back) "$fn" key s down >/dev/null ;;
        left) "$fn" key a down >/dev/null ;;
        right) "$fn" key d down >/dev/null ;;
        sprint) : ;; # w+ctrl already down from the pre-engage above
    esac
    for tick in $(seq 1 10); do
        sleep 0.1
        # One state call per sample (position+velocity together), as in
        # fall_sample: paired reads straddled landings under two-game
        # ctl latency in attempt 4.
        row=$("$fn" state | jq -r '[.player.position[0], .player.position[1], .player.position[2], .player.velocity[0], .player.velocity[1], .player.velocity[2]] | @tsv')
        IFS=$'\t' read -r x y z vx vy vz <<<"$row"
        echo "  $label t=$tick x=$x z=$z y=$y vx=$vx vy=$vy vz=$vz" >&2
        vy_samples+=("$vy")
        peak=$(awk -v p="$peak" -v y="$y" 'BEGIN { print (y > p) ? y : p }')
        vy_max=$(awk -v m="$vy_max" -v v="$vy" 'BEGIN { print (v > m) ? v : m }')
        vy_min=$(awk -v m="$vy_min" -v v="$vy" 'BEGIN { print (v < m) ? v : m }')
        vz_max=$(awk -v m="$vz_max" -v v="$vz" 'BEGIN { a = v < 0 ? -v : v; print (a > m) ? a : m }')
        vx_max=$(awk -v m="$vx_max" -v v="$vx" 'BEGIN { a = v < 0 ? -v : v; print (a > m) ? a : m }')
    done
    "$fn" key space up >/dev/null 2>&1 || true
    "$fn" key w up >/dev/null 2>&1 || true
    "$fn" key s up >/dev/null 2>&1 || true
    "$fn" key a up >/dev/null 2>&1 || true
    "$fn" key d up >/dev/null 2>&1 || true
    "$fn" key ctrl up >/dev/null 2>&1 || true
    "$fn" key shift up >/dev/null 2>&1 || true
    local dx dz dist
    dx=$(awk -v a="$x" -v b="$x0" 'BEGIN { print a - b }')
    dz=$(awk -v a="$z" -v b="$z0" 'BEGIN { print a - b }')
    dist=$(awk -v a="$dx" -v b="$dz" 'BEGIN { print sqrt(a*a + b*b) }')
    printf '%s %s %s %s %s %s %s %s %s' "$dx" "$dz" "$dist" "$(rise "$peak" "$y0")" "$vy_max" "$vz_max" "$vx_max" "$vy_min" "$(vy_median "${vy_samples[@]}")"
}

# Airborne fall sample with no key held; echoes "vy_min vy_median y_start y_end".
# One state call per sample (position+velocity together): with two games
# running each `ctl state` call takes a noticeable slice of a second, and
# paired pos/vel reads straddled the landing in attempt 4 (y0 read at 110,
# the velocity read already on the floor at vy -0.0784). vy_min counts only
# airborne samples (y > 101, above the y=99 floor).
fall_sample() { # fall_sample LABEL FN N
    local label=$1 fn=$2 n=$3 i y0 y1 v vmin=999 pair
    local -a samples=()
    y0=$(pos "$fn" 1); y1=$y0
    for i in $(seq 1 "$n"); do
        sleep 0.2
        pair=$("$fn" state | jq -r '[.player.position[1], .player.velocity[1]] | @tsv')
        y1=${pair%%	*}
        v=${pair##*	}
        echo "  fall[$label] t=$i y=$y1 vy=$v" >&2
        awk -v y="$y1" 'BEGIN { exit !(y > 101.0) }' || continue
        samples+=("$v")
        vmin=$(awk -v a="$vmin" -v b="$v" 'BEGIN { print (b < a) ? b : a }')
    done
    if [ "${#samples[@]}" -eq 0 ]; then
        echo "$vmin 999 $y0 $y1"
    else
        echo "$vmin $(vy_median "${samples[@]}") $y0 $y1"
    fi
}

host_reset() {
    host_ctl release >/dev/null 2>&1 || true
    host_ctl command "tp @s 0.5 100.5 0.5 0 0" >/dev/null
    host_ctl look 0 0 >/dev/null 2>&1 || true
    sleep 1
    host_ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
    wait_ground host_ctl host
}
guest_reset() {
    # A dead guest chats from the death screen and nothing runs (attempt 6:
    # Bob died on the hover-off landing, so his throttle chats vanished).
    if [ "$(guest_ctl state 2>/dev/null | jq -r '.player.health // 20')" = "0" ] \
        || [ "$(guest_ctl state 2>/dev/null | jq -r '.player.health // 20')" = "0.0" ]; then
        echo "  guest is dead; respawning" >&2
        guest_ctl respawn >/dev/null 2>&1 || true
        sleep 2
    fi
    guest_ctl release >/dev/null 2>&1 || true
    host_ctl command "tp $GUEST_NAME 0.5 100.5 0.5 0 0" >/dev/null
    guest_ctl look 0 0 >/dev/null 2>&1 || true
    sleep 1
    host_ctl command "effect give $GUEST_NAME minecraft:instant_health 1 10" >/dev/null 2>&1 || true
    wait_ground guest_ctl guest
}
# Equip FN's player (host: @s, guest: by name from the host console) with a
# charged engine-on iron jetpack (or, with ENGINE_OFF=1, a full but off one).
equip() { # equip TARGET(engine-on|engine-off)
    local target=$1 kind=$2 spec
    if [ "$kind" = engine-on ]; then
        spec='ironjetpacks:jetpack[ironjetpacks:jetpack_id="ironjetpacks:iron",ironjetpacks:engine=1b,minecraft:custom_data={horizon_energy:800000}]'
    else
        spec='ironjetpacks:jetpack[ironjetpacks:jetpack_id="ironjetpacks:iron",minecraft:custom_data={horizon_energy:800000}]'
    fi
    host_ctl command "item replace entity $target armor.chest with $spec"
    host_ctl wait 10
}

echo "== launch host (Alice, offscreen) and build the arena =="
rm -f "$HOST_SOCK"
( cd "$SCRATCH/host" && env "${HOST_ENV[@]}" "$CTL" --socket "$HOST_SOCK" launch \
    --game "$GAME" --world IronJetpacksGuestE2E --seed 20261103 --offscreen \
    --wait --creative --name "$HOST_NAME" --resources "$RES" ) >/dev/null \
    || fail "host launch failed"
host_ctl wait-ready 180 >/dev/null
# Arena as in tools/e2e.sh: the fills can race chunk generation, so verify
# the floor block exists (refilling) before standing the player on it --
# attempt 1 skipped this and the player fell to the terrain and died.
host_ctl command "gamemode survival @s" >/dev/null
host_ctl command "tp @s 0.5 100 0.5" >/dev/null
host_ctl wait 5
host_ctl command "fill -8 99 -8 8 99 8 minecraft:stone" >/dev/null
host_ctl command "fill -8 100 -8 8 150 8 minecraft:air" >/dev/null
host_ctl command "kill @e[type=!player]" >/dev/null
floor=
for _ in $(seq 1 40); do
    floor=$(host_ctl command "execute if block 0 99 0 minecraft:stone run say FLOOR_OK")
    case "$floor" in *FLOOR_OK*) break ;; esac
    host_ctl command "fill -8 99 -8 8 99 8 minecraft:stone" >/dev/null
    sleep 0.25
done
case "$floor" in *FLOOR_OK*) ;; *) fail "the stone floor did not appear" ;; esac
host_ctl command "tp @s 0.5 100 0.5" >/dev/null
wait_ground host_ctl host
awk -v y="$(pos host_ctl 1)" 'BEGIN { exit !(y > 99.5) }' \
    || fail "the host is not on the stone floor (y=$(pos host_ctl 1))"
host_ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
host_ctl wait 5
echo "  host start y=$(pos host_ctl 1) health=$(host_ctl state | jq -r '.player.health') floor_ok=yes"

echo "== host baseline: charged engine-on, jump only (flags 16) =="
host_reset
equip @s engine-on
echo "  host chest: $(chest_stack host_ctl)"
read -r h_v_dx h_v_dz h_v_dist h_v_rise h_v_vy h_v_vz h_v_vx h_v_vymin h_v_vymed <<<"$(flight_window host-vertical host_ctl vertical)"
echo "  HOST vertical: dx $h_v_dx dz $h_v_dz dist $h_v_dist, rise $h_v_rise, vy_max $h_v_vy, vz_max $h_v_vz"
awk -v r="$h_v_rise" 'BEGIN { exit !(r > 2.0) }' || fail "host baseline did not fly (rose $h_v_rise)"
host_fuel_after_v=$(chest_energy host_ctl)
echo "  host chest energy after vertical: ${host_fuel_after_v:-none}"

echo "== host baseline: charged engine-on, jump+forward (flags 16|1=17) =="
host_reset
equip @s engine-on
read -r h_f_dx h_f_dz h_f_dist h_f_rise h_f_vy h_f_vz h_f_vx h_f_vymin h_f_vymed <<<"$(flight_window host-forward host_ctl forward)"
echo "  HOST forward: dx $h_f_dx dz $h_f_dz dist $h_f_dist, rise $h_f_rise, vy_max $h_f_vy, vz_max $h_f_vz"
awk -v d="$h_f_dist" 'BEGIN { exit !(d > 4.0) }' || fail "host forward baseline travelled only $h_f_dist blocks"

echo "== host baseline: charged engine-on, sprint pre-engaged (flags 16|1|64=81) =="
host_reset
equip @s engine-on
read -r h_s_dx h_s_dz h_s_dist h_s_rise h_s_vy h_s_vz h_s_vx h_s_vymin h_s_vymed <<<"$(flight_window host-sprint host_ctl sprint)"
echo "  HOST sprint: dx $h_s_dx dz $h_s_dz dist $h_s_dist, rise $h_s_rise, vy_max $h_s_vy, vz_max $h_s_vz"
awk -v d="$h_s_dist" 'BEGIN { exit !(d > 4.0) }' || fail "host sprint baseline travelled only $h_s_dist blocks"

echo "== host baseline: charged engine-on, back (flags 16|2=18) =="
host_reset
equip @s engine-on
read -r h_b_dx h_b_dz h_b_dist h_b_rise h_b_vy h_b_vz h_b_vx h_b_vymin h_b_vymed <<<"$(flight_window host-back host_ctl back)"
echo "  HOST back: dx $h_b_dx dz $h_b_dz dist $h_b_dist, rise $h_b_rise, vy_max $h_b_vy, vz_max $h_b_vz"
awk -v dz="$h_b_dz" -v dx="$h_b_dx" 'BEGIN { a = dx < 0 ? -dx : dx; exit !(dz < 0 && -dz > 2*a) }' \
    || fail "host back baseline is not -z dominant at yaw 0 (dx $h_b_dx dz $h_b_dz)"

echo "== host baseline: charged engine-on, left (flags 16|4=20) =="
host_reset
equip @s engine-on
read -r h_l_dx h_l_dz h_l_dist h_l_rise h_l_vy h_l_vz h_l_vx h_l_vymin h_l_vymed <<<"$(flight_window host-left host_ctl left)"
echo "  HOST left: dx $h_l_dx dz $h_l_dz dist $h_l_dist, rise $h_l_rise, vy_max $h_l_vy, vx_max $h_l_vx"
awk -v dx="$h_l_dx" -v dz="$h_l_dz" 'BEGIN { a = dz < 0 ? -dz : dz; exit !(dx > 0 && dx > 2*a) }' \
    || fail "host left baseline is not +x dominant at yaw 0 (dx $h_l_dx dz $h_l_dz)"

echo "== host baseline: charged engine-on, right (flags 16|8=24) =="
host_reset
equip @s engine-on
read -r h_r_dx h_r_dz h_r_dist h_r_rise h_r_vy h_r_vz h_r_vx h_r_vymin h_r_vymed <<<"$(flight_window host-right host_ctl right)"
echo "  HOST right: dx $h_r_dx dz $h_r_dz dist $h_r_dist, rise $h_r_rise, vy_max $h_r_vy, vx_max $h_r_vx"
awk -v dx="$h_r_dx" -v dz="$h_r_dz" 'BEGIN { a = dz < 0 ? -dz : dz; exit !(-dx > 2*a && dx < 0) }' \
    || fail "host right baseline is not -x dominant at yaw 0 (dx $h_r_dx dz $h_r_dz)"

echo "== host baseline: hover slow fall and held-sneak descend (flag 32) =="
host_reset
equip @s engine-on
host_ctl chat "/ironjetpacks hover" >/dev/null
host_ctl wait 20
host_ctl inventory | jq -r '.armor[] | select(.part=="chest") | .components // ""' \
    | grep -q 'ironjetpacks:hover.:1b' \
    || fail "the host chest stack carries no hover:1b after the toggle: $(chest_stack host_ctl)"
host_ctl command "tp @s 0.5 125 0.5" >/dev/null
sleep 2
read -r h_hov_vmin h_hov_vmed h_hov_y0 h_hov_y1 <<<"$(fall_sample host-hover host_ctl 10)"
echo "  HOST hover fall: vy_min $h_hov_vmin, vy_median $h_hov_vmed, y $h_hov_y0 -> $h_hov_y1"
awk -v m="$h_hov_vmed" -v v="$h_hov_vmin" 'BEGIN { exit !(m > -0.45 && v > -0.75) }' \
    || fail "host hover baseline did not slow the fall: vy_median $h_hov_vmed, vy_min $h_hov_vmin"
# Re-drop from 140 for the descend sample (guestmatrix attempt 1: the
# continuing fall truncated on the floor inside the window), same method
# for host and guest so the band below compares like with like.
host_ctl command "tp @s 0.5 140 0.5" >/dev/null
sleep 0.5
host_ctl key shift down >/dev/null
sleep 0.4
read -r h_desc_vmin h_desc_vmed h_desc_y0 h_desc_y1 <<<"$(fall_sample host-descend host_ctl 8)"
host_ctl key shift up >/dev/null 2>&1 || true
echo "  HOST descend fall: vy_min $h_desc_vmin, vy_median $h_desc_vmed, y $h_desc_y0 -> $h_desc_y1"
awk -v v="$h_desc_vmin" 'BEGIN { exit !(v < -0.2 && v > -0.75) }' \
    || fail "host held-sneak descend baseline outside the descend band (target -0.25/tick, sampled lag): vy_min $h_desc_vmin"
host_ctl chat "/ironjetpacks hover off" >/dev/null
host_ctl wait 20
host_reset

echo "== expected guest bands, stated before playing (from the host legs above, same run) =="
spr_vz_lo=$(awk -v h="$h_s_vz" 'BEGIN { print h * 0.80 }')
spr_vz_hi=$(awk -v h="$h_s_vz" 'BEGIN { print h * 1.35 }')
back_vz_lo=$(awk -v h="$h_b_vz" 'BEGIN { print h * 0.45 }')
back_vz_hi=$(awk -v h="$h_b_vz" 'BEGIN { print h * 1.60 }')
left_vx_lo=$(awk -v h="$h_l_vx" 'BEGIN { print h * 0.45 }')
left_vx_hi=$(awk -v h="$h_l_vx" 'BEGIN { print h * 1.60 }')
right_vx_lo=$(awk -v h="$h_r_vx" 'BEGIN { print h * 0.45 }')
right_vx_hi=$(awk -v h="$h_r_vx" 'BEGIN { print h * 1.60 }')
desc_vy_lo=$(awk -v h="$h_desc_vmin" 'BEGIN { print h * 1.70 }')
desc_vy_hi=$(awk -v h="$h_desc_vmin" 'BEGIN { print h * 0.50 }')
echo "  guest sprint (16|1|64=81): vz_max in ($spr_vz_lo, $spr_vz_hi) [host sprint $h_s_vz, iron sprintSpeed 1.1 class; host forward $h_f_vz] and > 1.04x the guest's own forward vz_max from its leg earlier in this run (same two-game rig)"
echo "  guest back (16|2=18): vz_max in ($back_vz_lo, $back_vz_hi) [host back $h_b_vz], dz<0 dominant"
echo "  guest left (16|4=20): vx_max in ($left_vx_lo, $left_vx_hi) [host left $h_l_vx], dx>0 dominant"
echo "  guest right (16|8=24): vx_max in ($right_vx_lo, $right_vx_hi) [host right $h_r_vx], dx<0 dominant"
echo "  guest sneak-descend (hover+32): vy_min in ($desc_vy_lo, $desc_vy_hi) [host descend $h_desc_vmin, target -0.25/tick] and a fall rate > 1.25x the guest's own hover-slow fall rate (the guest's sampled vy oscillates around the hover target, attempt 1: hover vy_min -0.4361 vs descend -0.4294 while the descend fall rate was double)"

echo "== open the world to LAN and join the headless guest (Bob) =="
port=$(host_ctl lan open 0 commands | jq -r '.port')
[ -n "$port" ] && [ "$port" != null ] || fail "LAN did not report a port: $(host_ctl lan status)"
echo "  LAN port: $port; lan status: $(host_ctl lan status)"
rm -f "$GUEST_SOCK"
( cd "$SCRATCH/guest" && env "${GUEST_ENV[@]}" "$CTL" --socket "$GUEST_SOCK" launch \
    --game "$GAME" --headless --name "$GUEST_NAME" --resources "$RES" ) >/dev/null \
    || fail "guest launch failed"
guest_ctl connect "127.0.0.1:$port" "$GUEST_NAME" >/dev/null
guest_ctl wait-for loaded --timeout 300
guest_ctl wait 60
guest_state0=$(guest_ctl state)
echo "  guest state after join: $(echo "$guest_state0" | jq -c '{player:.player.position, creative:.creative, dimension:.dimension}')"
echo "$guest_state0" | jq -e '.player != null' >/dev/null || fail "the guest did not join: $guest_state0"
host_ctl command "gamemode survival $GUEST_NAME" >/dev/null
guest_ctl wait 20
echo "  guest creative after host gamemode survival: $(guest_ctl state | jq -r '.creative')"
guest_reset

echo "== guest control: full tank, engine off, jump only (flags 16) =="
equip "$GUEST_NAME" engine-off
guest_ctl wait 10
echo "  guest chest (control): $(chest_stack guest_ctl)"
read -r g_c_dx g_c_dz g_c_dist g_c_rise g_c_vy g_c_vz g_c_vx g_c_vymin g_c_vymed <<<"$(flight_window guest-control guest_ctl vertical)"
echo "  GUEST control: dx $g_c_dx dz $g_c_dz dist $g_c_dist, rise $g_c_rise, vy_max $g_c_vy, vz_max $g_c_vz"
awk -v r="$g_c_rise" 'BEGIN { exit !(r <= 1.6) }' \
    || fail "the guest rose $g_c_rise blocks with the engine off (vanilla jump band is <=1.6)"

echo "== guest charged vertical: engine on, jump only (flags 16) =="
guest_reset
equip "$GUEST_NAME" engine-on
guest_ctl wait 10
echo "  guest chest (charged): $(chest_stack guest_ctl)"
guest_fuel_before=$(chest_energy guest_ctl)
[ "$guest_fuel_before" = "800000" ] || fail "guest chest carries ${guest_fuel_before:-no horizon_energy} before the charged window, not 800000"
read -r g_v_dx g_v_dz g_v_dist g_v_rise g_v_vy g_v_vz g_v_vx g_v_vymin g_v_vymed <<<"$(flight_window guest-vertical guest_ctl vertical)"
guest_fuel_after=$(chest_energy guest_ctl)
echo "  GUEST vertical: dx $g_v_dx dz $g_v_dz dist $g_v_dist, rise $g_v_rise, vy_max $g_v_vy, vz_max $g_v_vz; fuel $guest_fuel_before -> ${guest_fuel_after:-none}"
# SELFTEST=1 no longer inverts this rise: it inverts the guest sprint vz
# class below (the guest-matrix slice's counterfactual), failing there.
awk -v r="$g_v_rise" 'BEGIN { exit !(r > 2.0) }' \
    || fail "the charged guest rose only $g_v_rise blocks with jump held (flags 16; fuel ${guest_fuel_before} -> ${guest_fuel_after:-none}, host baseline rose $h_v_rise)"
awk -v g="$g_v_rise" -v h="$h_v_rise" 'BEGIN { exit !(g > h * 0.35 && g < h * 3.0) }' \
    || fail "guest rise $g_v_rise is outside the host baseline class $h_v_rise (0.35x..3x)"
awk -v a="$guest_fuel_before" -v b="${guest_fuel_after:-0}" 'BEGIN { exit !(b < a) }' \
    || fail "the guest's chest stack did not drain during guest flight ($guest_fuel_before -> ${guest_fuel_after:-none})"

echo "== guest charged forward: jump+forward (flags 16|1=17) =="
guest_reset
equip "$GUEST_NAME" engine-on
guest_ctl wait 10
read -r g_f_dx g_f_dz g_f_dist g_f_rise g_f_vy g_f_vz g_f_vx g_f_vymin g_f_vymed <<<"$(flight_window guest-forward guest_ctl forward)"
guest_fuel_after_fwd=$(chest_energy guest_ctl)
echo "  GUEST forward: dx $g_f_dx dz $g_f_dz dist $g_f_dist, rise $g_f_rise, vy_max $g_f_vy, vz_max $g_f_vz; fuel -> ${guest_fuel_after_fwd:-none}"
awk -v d="$g_f_dist" 'BEGIN { exit !(d > 4.0) }' \
    || fail "guest forward flight travelled only $g_f_dist blocks (flags 17; host forward baseline $h_f_dist)"
awk -v dz="$g_f_dz" -v dx="$g_f_dx" 'BEGIN { a = dx < 0 ? -dx : dx; exit !(dz > 2*a && dz > 0) }' \
    || fail "guest forward flight is not z-dominant at yaw 0 (dx $g_f_dx dz $g_f_dz)"
awk -v g="$g_f_vz" -v h="$h_f_vz" 'BEGIN { exit !(g > 0.5 && g > h * 0.45 && g < h * 2.2) }' \
    || fail "guest vz_max $g_f_vz is outside the host forward class $h_f_vz (0.45x..2.2x, the iron speedSide 0.14 push)"
awk -v r="$g_f_rise" 'BEGIN { exit !(r > 2.0) }' \
    || fail "guest forward flight did not rise (rose $g_f_rise; host forward baseline rose $h_f_rise)"

echo "== guest sprint: jump+forward+sprint pre-engaged (flags 16|1|64=81) =="
guest_reset
equip "$GUEST_NAME" engine-on
guest_ctl wait 10
read -r g_s_dx g_s_dz g_s_dist g_s_rise g_s_vy g_s_vz g_s_vx g_s_vymin g_s_vymed <<<"$(flight_window guest-sprint guest_ctl sprint)"
guest_fuel_after_spr=$(chest_energy guest_ctl)
echo "  GUEST sprint: dx $g_s_dx dz $g_s_dz dist $g_s_dist, rise $g_s_rise, vy_max $g_s_vy, vz_max $g_s_vz; fuel -> ${guest_fuel_after_spr:-none}"
if [ "${SELFTEST:-0}" = 1 ]; then
    # Inverted sprint class: at or below the guest's own forward class
    # (1.04x its forward vz_max). Attempt 1 measured the host forward leg
    # anomalously high solo (1.4447 vs the guest's own forward 1.3415), so
    # the same-rig own-forward ratio is the class boundary here.
    echo "  SELFTEST=1: inverting the guest sprint vz class (expects it at or below 1.04x the guest forward class)"
    awk -v g="$g_s_vz" -v f="$g_f_vz" 'BEGIN { exit !(g <= f * 1.04) }' \
        || fail "SELFTEST guest-sprint inversion: guest sprint vz_max $g_s_vz vs guest forward vz_max $g_f_vz (host sprint $h_s_vz, host forward $h_f_vz; iron sprintSpeed 1.1 class)"
fi
awk -v d="$g_s_dist" 'BEGIN { exit !(d > 4.0) }' \
    || fail "guest sprint flight travelled only $g_s_dist blocks (flags 81; host sprint baseline $h_s_dist)"
awk -v dz="$g_s_dz" -v dx="$g_s_dx" 'BEGIN { a = dx < 0 ? -dx : dx; exit !(dz > 2*a && dz > 0) }' \
    || fail "guest sprint flight is not z-dominant at yaw 0 (dx $g_s_dx dz $g_s_dz)"
awk -v g="$g_s_vz" -v lo="$spr_vz_lo" -v hi="$spr_vz_hi" -v f="$g_f_vz" 'BEGIN { exit !(g > lo && g < hi && g > f * 1.04) }' \
    || fail "guest sprint vz_max $g_s_vz outside the stated sprint band ($spr_vz_lo, $spr_vz_hi) from host sprint $h_s_vz, or not past 1.04x the guest forward vz_max $g_f_vz (flags 81; host forward $h_f_vz)"
awk -v r="$g_s_rise" 'BEGIN { exit !(r > 2.0) }' \
    || fail "guest sprint flight did not rise (rose $g_s_rise)"

echo "== guest back: jump+back (flags 16|2=18) =="
guest_reset
equip "$GUEST_NAME" engine-on
guest_ctl wait 10
read -r g_b_dx g_b_dz g_b_dist g_b_rise g_b_vy g_b_vz g_b_vx g_b_vymin g_b_vymed <<<"$(flight_window guest-back guest_ctl back)"
echo "  GUEST back: dx $g_b_dx dz $g_b_dz dist $g_b_dist, rise $g_b_rise, vy_max $g_b_vy, vz_max $g_b_vz"
awk -v d="$g_b_dist" 'BEGIN { exit !(d > 4.0) }' \
    || fail "guest back flight travelled only $g_b_dist blocks (flags 18; host back baseline $h_b_dist)"
awk -v dz="$g_b_dz" -v dx="$g_b_dx" 'BEGIN { a = dx < 0 ? -dx : dx; exit !(dz < 0 && -dz > 2*a) }' \
    || fail "guest back flight is not -z dominant at yaw 0 (dx $g_b_dx dz $g_b_dz)"
awk -v g="$g_b_vz" -v lo="$back_vz_lo" -v hi="$back_vz_hi" 'BEGIN { exit !(g > lo && g < hi) }' \
    || fail "guest back vz_max $g_b_vz outside the stated back band ($back_vz_lo, $back_vz_hi) from host back $h_b_vz (flags 18)"

echo "== guest left: jump+left (flags 16|4=20) =="
guest_reset
equip "$GUEST_NAME" engine-on
guest_ctl wait 10
read -r g_l_dx g_l_dz g_l_dist g_l_rise g_l_vy g_l_vz g_l_vx g_l_vymin g_l_vymed <<<"$(flight_window guest-left guest_ctl left)"
echo "  GUEST left: dx $g_l_dx dz $g_l_dz dist $g_l_dist, rise $g_l_rise, vy_max $g_l_vy, vx_max $g_l_vx"
awk -v d="$g_l_dist" 'BEGIN { exit !(d > 4.0) }' \
    || fail "guest left flight travelled only $g_l_dist blocks (flags 20; host left baseline $h_l_dist)"
awk -v dx="$g_l_dx" -v dz="$g_l_dz" 'BEGIN { a = dz < 0 ? -dz : dz; exit !(dx > 0 && dx > 2*a) }' \
    || fail "guest left flight is not +x dominant at yaw 0 (dx $g_l_dx dz $g_l_dz)"
awk -v g="$g_l_vx" -v lo="$left_vx_lo" -v hi="$left_vx_hi" 'BEGIN { exit !(g > lo && g < hi) }' \
    || fail "guest left vx_max $g_l_vx outside the stated left band ($left_vx_lo, $left_vx_hi) from host left $h_l_vx (flags 20)"

echo "== guest right: jump+right (flags 16|8=24) =="
guest_reset
equip "$GUEST_NAME" engine-on
guest_ctl wait 10
read -r g_r_dx g_r_dz g_r_dist g_r_rise g_r_vy g_r_vz g_r_vx g_r_vymin g_r_vymed <<<"$(flight_window guest-right guest_ctl right)"
echo "  GUEST right: dx $g_r_dx dz $g_r_dz dist $g_r_dist, rise $g_r_rise, vy_max $g_r_vy, vx_max $g_r_vx"
awk -v d="$g_r_dist" 'BEGIN { exit !(d > 4.0) }' \
    || fail "guest right flight travelled only $g_r_dist blocks (flags 24; host right baseline $h_r_dist)"
awk -v dx="$g_r_dx" -v dz="$g_r_dz" 'BEGIN { a = dz < 0 ? -dz : dz; exit !(-dx > 2*a && dx < 0) }' \
    || fail "guest right flight is not -x dominant at yaw 0 (dx $g_r_dx dz $g_r_dz)"
awk -v g="$g_r_vx" -v lo="$right_vx_lo" -v hi="$right_vx_hi" 'BEGIN { exit !(g > lo && g < hi) }' \
    || fail "guest right vx_max $g_r_vx outside the stated right band ($right_vx_lo, $right_vx_hi) from host right $h_r_vx (flags 24)"

echo "== guest hover: guest chat toggles hover on its own stack =="
guest_reset
equip "$GUEST_NAME" engine-on
guest_ctl chat "/ironjetpacks hover" >/dev/null
guest_ctl wait 20
hover_reply=$(latest_msg guest_ctl 'Iron Jetpacks: hover on' || true)
echo "  guest hover reply: ${hover_reply:-none}; chest: $(chest_stack guest_ctl)"
[ -n "$hover_reply" ] || fail "the guest hover command did not answer: $(chest_stack guest_ctl)"
# Components greps read the unescaped SNBT (jq -r), not the inventory JSON.
guest_ctl inventory | jq -r '.armor[] | select(.part=="chest") | .components // ""' \
    | grep -q 'ironjetpacks:hover.:1b' \
    || fail "the guest chest stack carries no hover:1b after the toggle: $(chest_stack guest_ctl)"
host_ctl command "tp $GUEST_NAME 0.5 125 0.5" >/dev/null
sleep 2
read -r g_hov_vmin g_hov_vmed g_hov_y0 g_hov_y1 <<<"$(fall_sample guest-hover guest_ctl 10)"
g_hov_fall=$(rise "$g_hov_y0" "$g_hov_y1")
echo "  GUEST hover fall: vy_min $g_hov_vmin, vy_median $g_hov_vmed, y $g_hov_y0 -> $g_hov_y1 (fell $g_hov_fall)"
awk -v m="$g_hov_vmed" -v v="$g_hov_vmin" 'BEGIN { exit !(m > -0.45 && v > -0.75) }' \
    || fail "guest hover did not slow the fall: vy_median $g_hov_vmed, vy_min $g_hov_vmin (host band median > -0.45)"
# Held sneak in hover (shift flag 32): the descend branch. Re-drop from
# 140 under the same method as the host descend leg (attempt 1: the
# continuing fall truncated on the floor, and the guest's sampled vy
# oscillates around the hover target, so vy_min alone cannot separate
# hover-slow from descend for the guest — the fall rate does: attempt 1
# hover-slow fell 7.09 blocks over 10 samples, descend 8.53 over 6).
host_ctl command "tp $GUEST_NAME 0.5 140 0.5" >/dev/null
sleep 0.5
guest_ctl key shift down >/dev/null
sleep 0.4
read -r g_desc_vmin g_desc_vmed g_desc_y0 g_desc_y1 <<<"$(fall_sample guest-descend guest_ctl 8)"
guest_ctl key shift up >/dev/null 2>&1 || true
echo "  GUEST descend fall: vy_min $g_desc_vmin, vy_median $g_desc_vmed, y $g_desc_y0 -> $g_desc_y1 (hover-slow vy_min $g_hov_vmin)"
awk -v v="$g_desc_vmin" -v lo="$desc_vy_lo" -v hi="$desc_vy_hi" 'BEGIN { exit !(v > lo && v < hi) }' \
    || fail "guest sneak-descend vy_min $g_desc_vmin outside the stated descend band ($desc_vy_lo, $desc_vy_hi) from host descend $h_desc_vmin (target -0.25/tick, flag 32)"
g_hov_rate=$(awk -v a="$g_hov_y0" -v b="$g_hov_y1" 'BEGIN { print (a - b) / 10 }')
g_desc_rate=$(awk -v a="$g_desc_y0" -v b="$g_desc_y1" 'BEGIN { print (a - b) / 8 }')
echo "  fall rates per sample: guest hover-slow $g_hov_rate, guest descend $g_desc_rate"
awk -v d="$g_desc_rate" -v h="$g_hov_rate" 'BEGIN { exit !(d > h * 1.25) }' \
    || fail "guest sneak-descend fall rate $g_desc_rate/sample is not past 1.25x the guest hover-slow rate $g_hov_rate/sample (flag 32 did not engage)"
guest_ctl chat "/ironjetpacks hover off" >/dev/null
guest_ctl wait 20
# Drop from high: from 110 the guest lands inside the settle sleep
# (attempt 3), and paired reads straddled the landing (attempt 4). The
# 40-block landing would kill Bob (attempt 6), so resistance rides along;
# the fall itself is unmodified (resistance changes damage, not gravity).
host_ctl command "effect give $GUEST_NAME minecraft:resistance 30 5" >/dev/null
host_ctl command "tp $GUEST_NAME 0.5 140 0.5" >/dev/null
sleep 0.5
read -r g_off_vmin g_off_vmed g_off_y0 g_off_y1 <<<"$(fall_sample guest-hover-off guest_ctl 8)"
echo "  GUEST hover-off fall: vy_min $g_off_vmin, vy_median $g_off_vmed, y $g_off_y0 -> $g_off_y1"
awk -v m="$g_off_vmed" -v v="$g_off_vmin" 'BEGIN { exit !(m < -0.6 && v < -0.6) }' \
    || fail "the guest hover-off control did not free-fall: vy_median $g_off_vmed, vy_min $g_off_vmin"

echo "== guest throttle: two guest throttle-down chats step to 0.6 =="
guest_reset
equip "$GUEST_NAME" engine-on
# wait-for chat, not a bare wait: under box load the server's reply to a
# guest chat can land well past 20 guest ticks (attempt 5 read no reply).
guest_ctl chat "/ironjetpacks throttle down" >/dev/null
guest_ctl wait-for chat "Iron Jetpacks: throttle 0.8" --timeout 180 \
    || fail "no throttle 0.8 reply to the first guest throttle-down"
guest_ctl chat "/ironjetpacks throttle down" >/dev/null
guest_ctl wait-for chat "Iron Jetpacks: throttle 0.6" --timeout 180 \
    || fail "no throttle 0.6 reply to the second guest throttle-down"
thr_reply=$(latest_msg guest_ctl 'Iron Jetpacks: throttle' || true)
echo "  guest throttle reply: ${thr_reply:-none}; chest: $(chest_stack guest_ctl)"
echo "$thr_reply" | grep -q 'throttle 0.6' \
    || fail "guest throttle is not 0.6 after two steps: ${thr_reply:-no answer}"
# Bounded retry (same freeze class as e2e.sh's throttleband leg): a
# fixed 1 s window can read only frozen trough samples under load.
# Up to 3 windows, pass at the first whose vy_max is in band; the
# band assert itself is unchanged.
g_t_vy=0
for g_t_try in 1 2 3; do
    read -r g_t_dx g_t_dz g_t_dist g_t_rise g_t_vy g_t_vz g_t_vx g_t_vymin g_t_vymed <<<"$(flight_window guest-throttle guest_ctl vertical)"
    echo "  GUEST throttle 0.6 vertical try $g_t_try: rise $g_t_rise, vy_max $g_t_vy, vy_median $g_t_vymed"
    if awk -v v="$g_t_vy" 'BEGIN { exit !(v > 0.1 && v < 0.3) }'; then
        break
    fi
    guest_reset
    equip "$GUEST_NAME" engine-on
done
awk -v v="$g_t_vy" 'BEGIN { exit !(v > 0.1 && v < 0.3) }' \
    || fail "guest ascent at throttle 0.6 peaked at vy $g_t_vy, expected the throttled band (0.1, 0.3)"

echo "PASS: guest charged vertical rose $g_v_rise blocks (flags 16) vs host baseline $h_v_rise and guest engine-off control $g_c_rise, fuel drained on the guest chest stack $guest_fuel_before -> $guest_fuel_after; guest forward (flags 17) travelled $g_f_dist blocks (dx $g_f_dx dz $g_f_dz, vz_max $g_f_vz) vs host forward $h_f_dist (vz_max $h_f_vz); guest sprint (flags 81) travelled $g_s_dist blocks (dx $g_s_dx dz $g_s_dz, vz_max $g_s_vz) vs host sprint $h_s_dist (vz_max $h_s_vz); guest back (flags 18) travelled $g_b_dist (dx $g_b_dx dz $g_b_dz, vz_max $g_b_vz) vs host back $h_b_dist (vz_max $h_b_vz); guest left (flags 20) $g_l_dist (dx $g_l_dx dz $g_l_dz, vx_max $g_l_vx) vs host left $h_l_dist (vx_max $h_l_vx); guest right (flags 24) $g_r_dist (dx $g_r_dx dz $g_r_dz, vx_max $g_r_vx) vs host right $h_r_dist (vx_max $h_r_vx); guest hover fell at vy_min $g_hov_vmin vy_median $g_hov_vmed vs hover-off $g_off_vmin/$g_off_vmed, guest sneak-descend (flag 32) vy_min $g_desc_vmin vy_median $g_desc_vmed vs host descend $h_desc_vmin/$h_desc_vmed; guest throttle 0.6 ascent vy_max $g_t_vy vy_median $g_t_vymed"
