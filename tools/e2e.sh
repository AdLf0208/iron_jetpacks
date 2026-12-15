#!/usr/bin/env bash
# In-game check for Iron Jetpacks slice 2 (iron tier, item-backed tank).
#
# A high Overworld arena: stone floor at y=99 (feet 100), no nearby mobs.
# Survival, cheats on so the mod's level-2 command reaches the player. The
# same held jump key is used in every phase:
#   * no jetpack (disabled): a vanilla jump peaks about 1.25 blocks above
#     the floor and must not exceed 1.6;
#   * an equipped jetpack with an empty tank and the engine off (both are the
#     fresh item's defaults) must stay within a vanilla jump: nothing to burn;
#   * `/ironjetpacks fuel 800000`, sent as a chat line, charges the item's tank
#     and its query answers `800000 / 800000 FE` (the server's registered tree
#     is what the client completes and runs);
#   * `ctl inventory` shows that 800000 FE in the chest stack's own
#     `minecraft:custom_data` (`horizon_energy`), i.e. the tank is on the item,
#     not in a server-side map or a block entity;
#   * with a full tank and the engine still off, the jetpack must not fly: the
#     engine toggle is what arms it;
#   * `/ironjetpacks engine` flips the engine component on the item, and the
#     same held jump must then lift the player more than 2 blocks;
#   * the fuel query after that flight answers a drained tank, and the chest
#     stack's own `horizon_energy` matches that reading exactly, so the flight
#     spent the item's energy;
#   * the input edge: the rise and the drain stop when the jump key is
#     released (`ctl key space up`), so `player_input`/the sampled key gates
#     the thrust instead of a free-running tick;
#   * an empty item tank with the engine on must not thrust: the last control,
#     which isolates the fuel from the engine.
# `NO_JETPACK=1` removes the chest item before the flight phase: the same
# assertion must then fail, proving the check can fail. `SELFTEST=1` inverts
# the tier-speed expectation in the tier phase below (diamond must out-rise
# iron), so the tier check must fail first. The tier phase stamps
# `ironjetpacks:diamond` on the worn stack through `/ironjetpacks tier`,
# reads the component and the 30000000 FE capacity back, and flies the same
# one-second window as the iron control; an unknown tier name and a stack
# given an unknown `jetpack_id` component are both refused.
# The hover/throttle phases (gap 3): `/ironjetpacks hover` puts the
# `ironjetpacks:hover` component on the worn stack; airborne with no key
# held the player then settles at the slow hover fall (vy > -0.2/tick,
# fuel draining), while the hover-off control from the same height free
# falls (vy < -0.5/tick). A real `ctl key h tap` must toggle the same
# component through the registered keybind (`input_key` -> `send_chat` ->
# the hover command), and held sneak in hover falls at the descend speed.
# Two `ctl key key.keyboard.comma tap` presses step the throttle to 0.6, which the
# `ctl state` ascent vy proves (steady ~0.246/tick, not 0.41); two period
# taps restore 1.0. If `ctl` cannot send a key, these legs fail loudly
# rather than falling back silently.
# The horizontal phase (gap 5): with the engine on and jump held, held
# forward (`ctl key w down`, sampled by the mod from `key.forward`) must
# travel sideways at the tier's `speedSide` push per thrust tick — iron
# 0.14 blocks/tick, sprinting 0.14 x sprintSpeed 1.1, diamond 0.19 — while
# the no-forward control (jump only) stays put horizontally and rises as
# before. Parsed `ctl state` x/z over the same sampling window per leg;
# in hover, forward held with no jump key still travels while altitude
# holds at the slow hover fall. `SELFTEST=1` inverts the diamond-vs-iron
# horizontal expectation here, so the run fails on displacement, not on
# the older tier-rise inversion below it.
# The recipe phase (gap 6, tools/craft_check.py, this run before the
# flight legs so SELFTEST=1 fails there first): crafts the wood chain and
# its self jetpack, the wood->copper and copper->iron upgrades (iron chain
# ingredients), with wrong-tier-cell and wrong-centre controls crafting
# nothing; every taken result's parsed ironjetpacks:jetpack_id must equal
# its tier and its pattern ingredients must be consumed.
# The item-bar phase sets the tank to 400000/800000 FE, opens the inventory
# `--offscreen`, screenshots it and parses the bar's foreground run and its
# black background in the chest slot: width 7 yellow at half charge. After a
# draining flight leg it screenshots again and asserts the parsed width is
# the derived width of the drained reading, smaller than before.
# `CONTROL_GAME`, when set by launcher-game.sh's env block, is the same Nightly
# without this package: `item replace … with ironjetpacks:jetpack` must be
# refused there (Unknown item), proving the id comes from the package.
#
# The SDK package is one flat `.hmod`: the code in src/ and the content in
# assets/ and data/. A native package is compiled and installed by the
# launcher, so GAME must be a launcher-built game with this package installed
# (`horizon-launcher native-build ports/ironjetpacks --instance <i>
# --trust-native-code`). There is no `--dev-mod` leg: the game cannot compile
# native code at launch.
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/ironjetpacks
# The control binary comes from the SDK's own build; GAME must be built by the
# launcher with this package installed (see the header).
CTL=${CTL:-$CLONE/ports/_shared/bin/horizon-11cd443/horizon-ctl}
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-/tmp/opencode/ironjetpacks-e2e.sock}
WORLD=IronJetpacksE2E
# SELFTEST inverts the item-bar width assertion (below); it no longer
# removes the jetpack, which `NO_JETPACK=1` still does for the flight leg.
BAR_TAG=default
if [ "${SELFTEST:-0}" = 1 ]; then BAR_TAG=selftest; fi
CONTROL_REFUSED=none

[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }
[ -f "$PORT/horizon-mod.toml" ] || { echo "missing SDK package manifest: $PORT/horizon-mod.toml" >&2; exit 1; }

SCRATCH=$(mktemp -d /tmp/opencode/ironjetpacks-home.XXXXXX)
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "$(dirname "$SOCK")"
rm -f "$SOCK"

ctl() { "$CTL" --socket "$SOCK" "$@"; }
feet_y() { ctl state | jq -r '.player.position[1]'; }
vel_y() { ctl state | jq -r '.player.velocity[1]'; }
health() { ctl state | jq -r '.player.health'; }
# `.chat` is newest first, so `head -1` after a grep is the latest match.
messages() { ctl messages 40 | jq -r '.chat[]'; }
fail() { echo "FAIL: $*" >&2; exit 1; }
# rise ABOVE BELOW: print the difference, refusing a non-number.
rise() { awk -v a="$1" -v b="$2" 'BEGIN { if (a !~ /^-?[0-9.]+$/ || b !~ /^-?[0-9.]+$/) exit 2; print a - b }'; }
# The chest stack as one JSON line: item id, count and its components (SNBT).
chest_stack() { ctl inventory | jq -c '.armor[] | select(.part=="chest")'; }
chest_components() { chest_stack | jq -r '.components // ""'; }
# horizon_energy:N out of the stack's components, empty when there is none.
chest_energy() { chest_components | grep -o 'horizon_energy:[0-9]*' | head -1 | cut -d: -f2 || true; }
# The FE reading of the last `/ironjetpacks fuel` reply, empty if none.
query_fuel() { messages | grep 'Iron Jetpacks:.*FE, engine' | head -1 | grep -o '[0-9]* / 800000' | cut -d' ' -f1 || true; }

# Median of the vy samples passed as arguments. Sampled client vy lags the
# server's per-tick hover push-sync (target -0.075/tick for iron), so between
# syncs gravity accumulates and a single sample can excursion to about
# -0.45..-0.54 while the median stays at the push target class (-0.08..-0.23
# measured, hosted run 49450746494 + fmthover gate runs). The hover legs
# therefore assert on the median (bound -0.45, unchanged) plus a vy_min floor
# (-0.75: ~9 unsynced gravity ticks; a hover that truly does not thrust
# crosses it within the first samples, as the hover-off control's -1.02 does).
vy_median() {
    printf '%s\n' "$@" | sort -n | awk '{ a[NR] = $1 } END {
        lo = int((NR + 1) / 2); hi = int((NR + 2) / 2)
        print (a[lo] + a[hi]) / 2 }'
}

# Sample vy and feet-y N times with no key held; echo "vy_min vy_median y_start y_end".
fall_sample() { # fall_sample LABEL N
    local label=$1 n=$2 i y0 y1 v vmin=999
    local -a samples=()
    y0=$(feet_y)
    y1=$y0
    for i in $(seq 1 "$n"); do
        sleep 0.2
        v=$(vel_y)
        y1=$(feet_y)
        echo "  fall[$label] t=$i y=$y1 vy=$v" >&2
        samples+=("$v")
        vmin=$(awk -v a="$vmin" -v b="$v" 'BEGIN { print (b < a) ? b : a }')
    done
    echo "$vmin $(vy_median "${samples[@]}") $y0 $y1"
}

# Hold the jump key for one second; echo "peak_rise vy_max".
hold_and_sample_vy() { # hold_and_sample_vy PHASE
    local phase=$1
    local start
    start=$(feet_y)
    local peak=$start
    local vy_max=0
    ctl key space down >/dev/null
    for tick in $(seq 1 10); do
        sleep 0.1
        local y v
        y=$(feet_y)
        v=$(vel_y)
        echo "  $phase t=${tick} y=$y vy=$v" >&2
        peak=$(awk -v p="$peak" -v y="$y" 'BEGIN { print (y > p) ? y : p }')
        vy_max=$(awk -v m="$vy_max" -v v="$v" 'BEGIN { print (v > m) ? v : m }')
    done
    ctl key space up >/dev/null
    printf '%s %s' "$(rise "$peak" "$start")" "$vy_max"
}

feet_x() { ctl state | jq -r '.player.position[0]'; }
feet_z() { ctl state | jq -r '.player.position[2]'; }
vel_z() { ctl state | jq -r '.player.velocity[2]'; }

# Back on the arena floor, facing south (yaw 0), healed, keys released.
horiz_reset() {
    ctl release >/dev/null 2>&1 || true
    ctl command "tp @s 0.5 100.5 0.5 0 0" >/dev/null
    ctl look 0 0 >/dev/null 2>&1 || true
    sleep 1
    ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
    ctl wait 5 >/dev/null
    local ground=
    for _ in $(seq 1 40); do
        ground=$(ctl state | jq -r '.player.on_ground')
        [ "$ground" = "true" ] && break
        sleep 0.25
    done
    [ "$ground" = "true" ] || fail "the player is not back on the floor for the horizontal leg"
}

# One horizontal sampling window (10 samples, 0.1 s apart, as the vertical
# windows). MODE: none (jump only) | forward (jump+w) | sprint (jump+w+ctrl)
# | hoverfwd (w only, hover holds the altitude). Echoes
# "dx dz dist rise vy_max vy_min vz_max vy_median" from the start position. Cross-leg
# ratios are asserted on vz_max, not on dist: the window is wall-clock and
# ctl latency varies run to run (measured: one run's diamond forward
# travelled 66.4801 blocks against iron's 75.4284 while reaching the
# higher terminal velocity class), so endpoint displacement ratios between
# legs minutes apart are variance, not signal. vz_max is the push class.
horiz_window() { # horiz_window PHASE MODE
    local phase=$1 mode=$2
    local x0 z0 y0 x z y v vz peak vy_max=0 vy_min=999 vz_max=0
    local -a vy_samples=()
    if [ "$mode" = sprint ]; then
        # Sprint engages only once already moving forward (measured: ctrl+w
        # from a standstill engaged in the default run — ~2x the forward
        # leg's per-sample increments — and not in the selftest run, which
        # stayed at forward class and failed the leg). Walk first, then
        # sprint, then start the measured window already sprinting.
        ctl key w down >/dev/null
        sleep 0.5
        ctl key ctrl down >/dev/null
        sleep 0.4
    fi
    x0=$(feet_x); z0=$(feet_z); y0=$(feet_y); peak=$y0
    echo "  $phase start x=$x0 z=$z0 y=$y0 yaw=$(ctl state | jq -r '.player.yaw // "?"')" >&2
    if [ "$mode" != hoverfwd ]; then ctl key space down >/dev/null; fi
    if [ "$mode" = forward ] || [ "$mode" = hoverfwd ]; then
        ctl key w down >/dev/null
    fi
    for tick in $(seq 1 10); do
        sleep 0.1
        x=$(feet_x); z=$(feet_z); y=$(feet_y); v=$(vel_y); vz=$(vel_z)
        echo "  $phase t=${tick} x=$x z=$z y=$y vy=$v vz=$vz" >&2
        vy_samples+=("$v")
        peak=$(awk -v p="$peak" -v y="$y" 'BEGIN { print (y > p) ? y : p }')
        vy_max=$(awk -v m="$vy_max" -v v="$v" 'BEGIN { print (v > m) ? v : m }')
        vy_min=$(awk -v m="$vy_min" -v v="$v" 'BEGIN { print (v < m) ? v : m }')
        vz_max=$(awk -v m="$vz_max" -v v="$vz" 'BEGIN { a = v < 0 ? -v : v; print (a > m) ? a : m }')
    done
    ctl key space up >/dev/null 2>&1 || true
    ctl key w up >/dev/null 2>&1 || true
    ctl key ctrl up >/dev/null 2>&1 || true
    local dx dz dist
    dx=$(awk -v a="$x" -v b="$x0" 'BEGIN { print a - b }')
    dz=$(awk -v a="$z" -v b="$z0" 'BEGIN { print a - b }')
    dist=$(awk -v a="$dx" -v b="$dz" 'BEGIN { print sqrt(a*a + b*b) }')
    printf '%s %s %s %s %s %s %s %s' "$dx" "$dz" "$dist" "$(rise "$peak" "$y0")" "$vy_max" "$vy_min" "$vz_max" "$(vy_median "${vy_samples[@]}")"
}

# Hold the jump key and sample the feet for one second; echo the peak.
hold_and_sample() { # hold_and_sample PHASE
    local phase=$1
    local start
    start=$(feet_y)
    local peak=$start
    ctl key space down >/dev/null
    for tick in $(seq 1 10); do
        sleep 0.1
        local y v
        y=$(feet_y)
        v=$(vel_y)
        echo "  $phase t=${tick} y=$y vy=$v" >&2
        peak=$(awk -v p="$peak" -v y="$y" 'BEGIN { print (y > p) ? y : p }')
    done
    ctl key space up >/dev/null
    printf '%s' "$peak"
}

cleanup() {
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    rm -rf "$SCRATCH" 2>/dev/null || true
}
# Print the run's real exit status: `PASS:` alone is not exit-status evidence.
finish() {
    local status=$?
    cleanup
    echo "EXIT:$status"
}
trap finish EXIT

# --creative creates the world with Allow Commands (owner permission 4); the
# gamemode is switched to survival below, so the tank really drains. The
# installed package supplies the item; nothing is loaded as a dev mod.
# --offscreen (not --headless) so the inventory screenshots have a frame.
launch() { # launch [WORLD]
    local world=${1:-$WORLD}
    rm -f "$SOCK"
    cd "$SCRATCH"
    "$CTL" --socket "$SOCK" launch --game "$GAME" --world "$world" \
        --seed 20261103 --offscreen --wait --creative --resources "$RES"
    ctl wait-ready 120
}

# The derived bar for a charge: upstream's width round(13 - missing*13/cap)
# and hsv(charge/cap/3, 1, 1). Prints "width r g b".
bar_expected() { # bar_expected FUEL
    python3 - "$1" <<'PY'
import sys
fuel = min(int(sys.argv[1]), 800000)
cap = 800000
width = int(13.0 - (cap - fuel) * 13.0 / cap + 0.5)
hue = (fuel / cap) / 3.0
h = int(hue * 6.0) % 6
f = hue * 6.0 - h
r, g, b = [(1, f, 0), (1 - f, 1, 0), (0, 1, f), (0, 1 - f, 1), (f, 0, 1), (1, 0, 1 - f)][h]
print(width, int(r * 255), int(g * 255), int(b * 255))
PY
}

# Parse one screenshot for the bar foreground of the expected colour:
# the longest near-colour horizontal run, plus the black bar background
# below it (13 GUI px wide) starting at the same x, which gives the scale.
# Prints "width_gui run_px scale x y bg_px".
parse_bar() { # parse_bar PNG R G B
    python3 - "$1" "$2" "$3" "$4" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
w, h = im.size
tr, tg, tb = (int(sys.argv[i]) for i in (2, 3, 4))
px = im.load()
def near(p):
    return abs(p[0] - tr) <= 40 and abs(p[1] - tg) <= 40 and abs(p[2] - tb) <= 40
best = (0, 0, 0)
for y in range(h):
    run = 0
    start = 0
    for x in range(w + 1):
        if x < w and near(px[x, y]):
            if run == 0:
                start = x
            run += 1
        else:
            if run > best[0]:
                best = (run, start, y)
            run = 0
run_px, x0, y0 = best
if run_px == 0:
    print("0 0 0 0 0 0")
    raise SystemExit
# Black background: longest pure-black run starting exactly at x0 in the
# rows just below the foreground (its lower half is all black, 13*scale).
bg = 0
for y in range(max(0, y0 - 2), min(h, y0 + 24)):
    n = 0
    while x0 + n < w and px[x0 + n, y] == (0, 0, 0):
        n += 1
    bg = max(bg, n)
scale = bg // 13 if bg >= 13 else 0
width = run_px // scale if scale else 0
print(width, run_px, scale, x0, y0, bg)
PY
}

# Open the inventory, screenshot it to the evidence dir, close it, and
# print the parsed bar as "width_gui run_px scale x y bg_px".
bar_screenshot() { # bar_screenshot TAG EXPECTED_R EXPECTED_G EXPECTED_B
    local tag=$1 er=$2 eg=$3 eb=$4
    local dir="$CLONE/ports/_shared/evidence/ironjetpacks/itembar"
    local png="$dir/bar-$tag-$BAR_TAG.png"
    mkdir -p "$dir"
    ctl open-inventory >/dev/null || fail "open-inventory failed ($tag)"
    ctl wait-for screen inventory --timeout 15 >/dev/null \
        || fail "the inventory screen never opened ($tag)"
    ctl wait 5 >/dev/null
    ctl screenshot "$png" >/dev/null || fail "ctl screenshot failed ($tag)"
    echo "  bar screenshot ($tag): $png" >&2
    parse_bar "$png" "$er" "$eg" "$eb"
}

# A high Overworld arena: clear of the surface mobs and of the End's exit
# portal/dragon breath. The chunks around 0,0 are loaded by the spawn.
arena() {
    ctl command "gamemode survival @s"
    ctl command "tp @s 0.5 100 0.5"
    ctl wait 5
    ctl command "fill -8 99 -8 8 99 8 minecraft:stone"
    ctl command "fill -8 100 -8 8 150 8 minecraft:air"
    ctl command "kill @e[type=!player]"
    floor=
    for _ in $(seq 1 40); do
        floor=$(ctl command "execute if block 0 99 0 minecraft:stone run say FLOOR_OK")
        case "$floor" in *FLOOR_OK*) break ;; esac
        ctl command "fill -8 99 -8 8 99 8 minecraft:stone" >/dev/null
        sleep 0.25
    done
    case "$floor" in *FLOOR_OK*) ;; *) fail "the stone floor did not appear" ;; esac
    ctl command "tp @s 0.5 100 0.5"
    ground=
    for _ in $(seq 1 80); do
        ground=$(ctl state | jq -r '.player.on_ground')
        [ "$ground" = "true" ] && break
        sleep 0.25
    done
    [ "$ground" = "true" ] || fail "the player is not on the floor"
    awk -v y="$(feet_y)" 'BEGIN { exit !(y > 99.5) }' || fail "the player is not on the stone floor (y=$(feet_y))"
    [ "$(ctl state | jq -r '.player.flying')" = "false" ] || fail "the player starts flying"
    echo "  start y=$(feet_y) health=$(health)"
}

# Unmodded control: the same Nightly without the package must refuse the id.
if [ -n "${CONTROL_GAME:-}" ] && [ -x "${CONTROL_GAME:-}" ]; then
    echo "== control: unmodded game refuses ironjetpacks:jetpack =="
    SAVED_GAME=$GAME
    GAME=$CONTROL_GAME
    launch
    ctl command "gamemode survival @s" >/dev/null || true
    ctl wait 2
    control_reply=$(ctl command "item replace entity @s armor.chest with ironjetpacks:jetpack" 2>&1 || true)
    echo "  control item reply: $control_reply"
    ctl wait 2
    control_chest=$(chest_stack)
    echo "  control chest stack: $control_chest"
    case "$control_reply" in
        *"Unknown item 'ironjetpacks:jetpack'"*)
            CONTROL_REFUSED=yes ;;
        *)
            case "$control_chest" in
                *ironjetpacks:jetpack*) fail "the unmodded control accepted ironjetpacks:jetpack" ;;
                *) CONTROL_REFUSED=yes ;;
            esac ;;
    esac
    echo "  control refused the jetpack id: $CONTROL_REFUSED"
    ctl quit >/dev/null 2>&1 || true
    sleep 2
    GAME=$SAVED_GAME
fi

echo "== launch (high Overworld, cheats on so a level-2 mod command runs) =="
launch
arena

echo "== recipes: per-tier chains and upgrades crafted in a table =="
craft_out=$(python3 "$PORT/tools/craft_check.py" "$SOCK" "$CTL" "${SELFTEST:-0}" 2>&1) \
    || { echo "$craft_out"; fail "the recipe craft check failed"; }
echo "$craft_out"
craft_verdict=$(echo "$craft_out" | grep '^CRAFT OK' || true)
[ -n "$craft_verdict" ] || fail "the recipe craft check printed no CRAFT OK verdict"
echo "  $craft_verdict"

echo "== control: no jetpack (disabled), jump held =="
ctl command "item replace entity @s armor.chest with minecraft:air"
ctl wait 2
start=$(feet_y)
peak=$(hold_and_sample no-jetpack)
sleep 1.5
plain=$(rise "$peak" "$start")
echo "  no-jetpack peak rise: $plain"
awk -v r="$plain" 'BEGIN { exit !(r <= 1.6) }' || fail "a plain jump rose $plain blocks (sampling or physics changed)"

echo "== a fresh jetpack: empty tank, engine off, jump held =="
ctl command "item replace entity @s armor.chest with ironjetpacks:jetpack"
ctl wait 2
echo "  fresh chest: $(chest_stack)"
start=$(feet_y)
peak=$(hold_and_sample empty-tank)
sleep 1.5
empty=$(rise "$peak" "$start")
echo "  empty-tank peak rise: $empty"
awk -v r="$empty" 'BEGIN { exit !(r <= 1.6) }' || fail "the uncharged jetpack rose $empty blocks"

ctl chat "/ironjetpacks fuel" >/dev/null
ctl wait 3
charge_query=$(messages | grep 'Iron Jetpacks:' | head -1 || true)
echo "  fresh tank query: ${charge_query:-none}"
case "$charge_query" in
    *"0 / 800000"*) ;;
    *) fail "a fresh jetpack's tank is not 0/800000: ${charge_query:-no answer}" ;;
esac

if [ "${NO_JETPACK:-0}" != 1 ]; then
    echo "== charge the item: /ironjetpacks fuel 800000 (sent as chat) =="
    ctl chat "/ironjetpacks fuel 800000" >/dev/null
    ctl wait 3
    charged=$(messages | grep 'fuel set to 800000 / 800000' | head -1 || true)
    echo "  charge reply: ${charged:-none}"
    [ -n "$charged" ] || fail "the fuel command did not fill the item's tank"
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    full=$(messages | grep '800000 / 800000 FE, engine off' | head -1 || true)
    echo "  query reply: ${full:-none}"
    [ -n "$full" ] || fail "the query did not report a full tank with the engine off"

    echo "== the tank is on the chest stack, not in a map =="
    charged_stack=$(chest_stack)
    charged_energy=$(chest_energy)
    echo "  chest stack: $charged_stack"
    [ "$(chest_stack | jq -r '.item')" = "ironjetpacks:jetpack" ] \
        || fail "the chest slot does not hold the jetpack: $charged_stack"
    [ "$charged_energy" = "800000" ] \
        || fail "the chest stack carries ${charged_energy:-no horizon_energy}, not 800000"

    echo "== the engine is still off: a full tank alone must not fly =="
    start=$(feet_y)
    peak=$(hold_and_sample engine-off)
    sleep 1.5
    engine_off=$(rise "$peak" "$start")
    echo "  engine-off peak rise: $engine_off"
    awk -v r="$engine_off" 'BEGIN { exit !(r <= 1.6) }' || fail "the jetpack flew $engine_off blocks with the engine off"

    echo "== toggle the engine on: the same jump must now thrust =="
    ctl chat "/ironjetpacks engine" >/dev/null
    ctl wait 3
    toggled=$(messages | grep 'engine on' | head -1 || true)
    echo "  toggle reply: ${toggled:-none}"
    [ -n "$toggled" ] || fail "the engine toggle did not turn the engine on"
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    armed=$(messages | grep '800000 / 800000 FE, engine on' | head -1 || true)
    echo "  query reply: ${armed:-none}"
    [ -n "$armed" ] || fail "the query did not report the engine on"
fi

echo "== jetpack: iron tier, charged, engine on, jump held =="
if [ "${NO_JETPACK:-0}" = 1 ]; then
    echo "  NO_JETPACK=1: removing the jetpack for the counterfactual"
    ctl command "item replace entity @s armor.chest with minecraft:air"
    ctl wait 2
fi
start=$(feet_y)
peak=$(hold_and_sample jetpack)
sleep 1.5
thrust=$(rise "$peak" "$start")
echo "  jetpack peak rise: $thrust"
echo "  health after landing: $(health)"
awk -v r="$thrust" 'BEGIN { exit !(r > 2.0) }' || fail "the jetpack rose only $thrust blocks"

if [ "${NO_JETPACK:-0}" != 1 ]; then
    echo "== the flight burns the tank on the item =="
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    after=$(messages | grep 'Iron Jetpacks:' | head -1 || true)
    echo "  post-flight query: ${after:-none}"
    fuel_after=$(echo "$after" | grep -o '[0-9]* / 800000' | cut -d' ' -f1 || true)
    [ -n "$fuel_after" ] || fail "the post-flight query gave no reading: ${after:-none}"
    awk -v f="$fuel_after" 'BEGIN { exit !(f > 0 && f < 800000) }' \
        || fail "the tank did not drain during the flight (reported $fuel_after)"
    post_stack=$(chest_stack)
    post_energy=$(chest_energy)
    echo "  chest stack after the flight: $post_stack"
    [ "$post_energy" = "$fuel_after" ] \
        || fail "the chest stack holds ${post_energy:-no horizon_energy} but the query said $fuel_after"

    echo "== input edge: releasing the jump key stops thrust and drain =="
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    before_edge=$(query_fuel)
    [ -n "$before_edge" ] || fail "no fuel reading before the input-edge phase"
    ctl key space down >/dev/null
    sleep 0.4
    vy_held=$(vel_y)
    ctl key space up >/dev/null
    echo "  vy while the key was held: $vy_held (fuel $before_edge)"
    awk -v v="$vy_held" 'BEGIN { exit !(v > 0.2) }' || fail "no thrust while the jump key was held (vy=$vy_held)"
    sleep 0.4
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    released_one=$(query_fuel)
    sleep 1.4
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    released_two=$(query_fuel)
    vy_rest=$(vel_y)
    echo "  released: fuel $released_one then $released_two, vy $vy_rest"
    [ -n "$released_one" ] && [ -n "$released_two" ] || fail "no fuel reading after the key release"
    [ "$released_one" = "$released_two" ] \
        || fail "the tank kept draining with the key released ($released_one -> $released_two)"
    awk -v v="$vy_rest" 'BEGIN { exit !(v < 0.2) }' || fail "the jetpack still thrusts with the key released (vy=$vy_rest)"
    awk -v a="$before_edge" -v b="$released_one" 'BEGIN { exit !(b < a) }' \
        || fail "the held edge did not spend fuel ($before_edge -> $released_one)"

    echo "== horizontal: iron tier, no-forward control, forward, sprint =="
    # Expected bands, stated before playing, from the tier numbers
    # (`PlayerTickHandler.java:69-75`, iron speedSide 0.14, sprintSpeed
    # 1.1): every thrust tick adds 0.14 blocks/tick of velocity along the
    # facing (0.154 sprinting). The vertical iron window below drains
    # ~4900 FE = ~41 thrust ticks, so the same window must carry the
    # forward leg several blocks (assert > 4, z-dominant at yaw 0, vz
    # class asserted in the diamond legs where the ratios are 1.36/1.8);
    # the no-forward control must stay under 1 block horizontally and
    # under vz 0.1 while rising as before (assert rise > 2 blocks).
    ctl chat "/ironjetpacks fuel 800000" >/dev/null
    ctl wait 3
    horiz_reset
    read -r nf_dx nf_dz nf_dist nf_rise nf_vy nf_vymin nf_vz nf_vymed <<<"$(horiz_window horiz-none none)"
    echo "  iron no-forward control: dx $nf_dx dz $nf_dz dist $nf_dist, rise $nf_rise, vy_max $nf_vy, vz_max $nf_vz"
    awk -v d="$nf_dist" 'BEGIN { exit !(d < 1.0) }' \
        || fail "the no-forward control travelled $nf_dist blocks horizontally (dx $nf_dx dz $nf_dz)"
    awk -v v="$nf_vz" 'BEGIN { exit !(v < 0.1) }' \
        || fail "the no-forward control reached vz $nf_vz with no forward input"
    awk -v r="$nf_rise" 'BEGIN { exit !(r > 2.0) }' \
        || fail "the no-forward control did not rise as before (rose $nf_rise)"
    horiz_reset
    read -r fwd_dx fwd_dz fwd_dist fwd_rise fwd_vy fwd_vymin fwd_vz fwd_vymed <<<"$(horiz_window horiz-forward forward)"
    echo "  iron forward: dx $fwd_dx dz $fwd_dz dist $fwd_dist, rise $fwd_rise, vy_max $fwd_vy, vz_max $fwd_vz"
    awk -v d="$fwd_dist" 'BEGIN { exit !(d > 4.0) }' \
        || fail "forward flight at iron speedSide 0.14 travelled only $fwd_dist blocks in the window"
    awk -v dz="$fwd_dz" -v dx="$fwd_dx" 'BEGIN { a = dx < 0 ? -dx : dx; exit !(dz > 2*a && dz > 0) }' \
        || fail "forward flight is not z-dominant at yaw 0 (dx $fwd_dx dz $fwd_dz)"
    horiz_reset
    read -r spr_dx spr_dz spr_dist spr_rise spr_vy spr_vymin spr_vz spr_vymed <<<"$(horiz_window horiz-sprint sprint)"
    echo "  iron sprint: dx $spr_dx dz $spr_dz dist $spr_dist, rise $spr_rise, vy_max $spr_vy, vz_max $spr_vz"
    # Class check only here: iron's sprintSpeed is 1.1, inside this
    # window's run-to-run variance (the unengaged selftest run measured
    # sprint 59.8163 vs forward 70.1011 — kept as e2e-selftest-attempt1).
    # The multiplier proof is the diamond sprint leg below (1.8x).
    awk -v s="$spr_dist" 'BEGIN { exit !(s > 4.0) }' \
        || fail "sprint flight travelled only $spr_dist blocks in the window (sprintSpeed class 0.154/tick)"
    horiz_reset
    ctl chat "/ironjetpacks fuel 800000" >/dev/null
    ctl wait 3

    echo "== tiers: the jetpack_id component selects capacity, speed and drain =="
    # The earlier flight legs left the player at low health; a tier-window
    # fall would kill them and clear the chest slot before the query.
    ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
    ctl wait 5
    echo "  chest stack before tiering: $(chest_stack)"
    ctl chat "/ironjetpacks tier" >/dev/null
    ctl wait 3
    iron_tier_reply=$(messages | grep 'Iron Jetpacks: tier ironjetpacks:iron' | head -1 || true)
    echo "  tier query (fresh stack): ${iron_tier_reply:-none}"
    [ -n "$iron_tier_reply" ] || fail "a fresh jetpack does not report the iron tier: ${iron_tier_reply:-no answer}"
    # Iron control: the same one-second held-jump window the diamond leg uses.
    ctl chat "/ironjetpacks fuel 800000" >/dev/null
    ctl wait 3
    iron_set=$(messages | grep 'fuel set to 800000 / 800000' | head -1 || true)
    echo "  iron charge reply: ${iron_set:-none}"
    [ -n "$iron_set" ] || fail "the iron tier did not take a full 800000 FE charge"
    read -r iron_rise iron_vymax <<<"$(hold_and_sample_vy tier-iron)"
    # Back on the floor (no fall damage) and healed before the query.
    ctl command "tp @s 0.5 100.5 0.5" >/dev/null
    sleep 1
    ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
    ctl wait 5
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    iron_after_reply=$(messages | grep 'Iron Jetpacks:' | head -1 || true)
    iron_after=$(echo "$iron_after_reply" | grep -o '[0-9]* / 800000' | cut -d' ' -f1 || true)
    [ -n "$iron_after" ] || fail "no iron fuel reading after the control window: ${iron_after_reply:-none}"
    iron_delta=$((800000 - iron_after))
    echo "  iron control: rose $iron_rise, vy_max $iron_vymax, drained $iron_delta FE (800000 -> $iron_after)"
    awk -v r="$iron_rise" 'BEGIN { exit !(r > 2.0) }' || fail "the iron control did not fly in its window (rose $iron_rise)"

    echo "== tiers: an unknown tier name is refused and changes nothing =="
    ctl chat "/ironjetpacks tier bogus" >/dev/null
    ctl wait 3
    bogus_reply=$(messages | grep 'Usage: /ironjetpacks' | head -1 || true)
    echo "  bogus tier reply: ${bogus_reply:-none}"
    [ -n "$bogus_reply" ] || fail "an unknown tier name was not refused with the usage reply"
    ctl chat "/ironjetpacks tier" >/dev/null
    ctl wait 3
    still_iron=$(messages | grep 'Iron Jetpacks: tier ironjetpacks:iron' | head -1 || true)
    [ -n "$still_iron" ] || fail "the refused tier command changed the worn tier: $(chest_stack)"
    echo "  worn tier unchanged after the refusal: $still_iron"

    echo "== tiers: stamp diamond and fly the same window =="
    ctl chat "/ironjetpacks tier diamond" >/dev/null
    ctl wait 3
    dia_set=$(messages | grep 'tier set to ironjetpacks:diamond' | head -1 || true)
    echo "  tier set reply: ${dia_set:-none}"
    [ -n "$dia_set" ] || fail "the tier command did not stamp the diamond tier"
    echo "  chest stack with diamond: $(chest_stack)"
    chest_components | grep -q 'ironjetpacks:jetpack_id' \
        || fail "the chest stack carries no jetpack_id component after stamping: $(chest_stack)"
    chest_components | grep -q 'ironjetpacks:diamond' \
        || fail "the chest stack's jetpack_id is not the diamond tier: $(chest_stack)"
    ctl chat "/ironjetpacks tier" >/dev/null
    ctl wait 3
    dia_query=$(messages | grep 'Iron Jetpacks: tier ironjetpacks:diamond' | head -1 || true)
    echo "  tier query (diamond): ${dia_query:-none}"
    [ -n "$dia_query" ] || fail "the tier query does not report diamond after stamping"
    ctl chat "/ironjetpacks fuel 30000000" >/dev/null
    ctl wait 3
    dia_charge=$(messages | grep 'fuel set to 30000000 / 30000000' | head -1 || true)
    echo "  diamond charge reply: ${dia_charge:-none}"
    [ -n "$dia_charge" ] || fail "the diamond tier did not take its 30000000 FE capacity"
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    dia_full=$(messages | grep '30000000 / 30000000 FE, engine on' | head -1 || true)
    echo "  diamond fuel query: ${dia_full:-none}"
    [ -n "$dia_full" ] || fail "the fuel query does not report the diamond capacity: ${dia_full:-none}"
    echo "== horizontal: diamond forward vs the iron forward leg =="
    # Diamond speedSide 0.19/tick against iron 0.14 in the same window
    # shape: displacement must clear the iron leg by its 1.36x accel
    # ratio (assert > x1.15). SELFTEST inverts this expectation, so the
    # selftest run fails here on displacement.
    horiz_reset
    read -r diah_dx diah_dz diah_dist diah_rise diah_vy diah_vymin diah_vz diah_vymed <<<"$(horiz_window horiz-diamond forward)"
    echo "  diamond forward: dx $diah_dx dz $diah_dz dist $diah_dist, rise $diah_rise, vy_max $diah_vy, vz_max $diah_vz"
    if [ "${SELFTEST:-0}" = 1 ]; then
        echo "  SELFTEST=1: inverting the horizontal expectation (diamond must not out-run iron)"
        awk -v d="$diah_vz" -v i="$fwd_vz" 'BEGIN { exit !(d <= i * 1.05) }' \
            || fail "SELFTEST horizontal inversion: diamond vz_max $diah_vz vs iron forward vz_max $fwd_vz (expected at most the iron class; travelled $diah_dist vs $fwd_dist blocks)"
    fi
    awk -v d="$diah_vz" -v i="$fwd_vz" 'BEGIN { exit !(d > i * 1.15) }' \
        || fail "diamond forward vz_max $diah_vz is not past the iron forward leg $fwd_vz at speedSide 0.19 vs 0.14 (travelled $diah_dist vs $fwd_dist blocks)"
    awk -v d="$diah_dist" 'BEGIN { exit !(d > 4.0) }' \
        || fail "diamond forward travelled only $diah_dist blocks in the window"
    echo "== horizontal: diamond sprint vs diamond forward (sprintSpeed 1.8) =="
    horiz_reset
    read -r dias_dx dias_dz dias_dist dias_rise dias_vy dias_vymin dias_vz dias_vymed <<<"$(horiz_window horiz-diamond-sprint sprint)"
    echo "  diamond sprint: dx $dias_dx dz $dias_dz dist $dias_dist, rise $dias_rise, vy_max $dias_vy, vz_max $dias_vz"
    awk -v s="$dias_vz" -v f="$diah_vz" 'BEGIN { exit !(s > f * 1.3) }' \
        || fail "diamond sprint vz_max $dias_vz is not past diamond forward $diah_vz at sprintSpeed 1.8 (0.342/tick; travelled $dias_dist vs $diah_dist blocks)"
    # Distance is a class check only: measured cross-window ratios are
    # wall-clock variance (one run: diamond sprint 202.323 blocks vs
    # diamond forward 200.223 across two windows, at vz_max 3.793 vs
    # 2.111 — the 1.8x sprintSpeed class in velocity, kept as
    # e2e-attempt3-dist-ratios.log).
    awk -v s="$dias_dist" 'BEGIN { exit !(s > 4.0) }' \
        || fail "diamond sprint travelled only $dias_dist blocks in the window"
    horiz_reset
    read -r dia_rise dia_vymax <<<"$(hold_and_sample_vy tier-diamond)"
    ctl command "tp @s 0.5 100.5 0.5" >/dev/null
    sleep 1
    ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
    ctl wait 5
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    dia_after_reply=$(messages | grep 'Iron Jetpacks:' | head -1 || true)
    dia_after=$(echo "$dia_after_reply" | grep -o '[0-9]* / 30000000' | cut -d' ' -f1 || true)
    [ -n "$dia_after" ] || fail "no diamond fuel reading after the flight window: ${dia_after_reply:-none}"
    dia_delta=$((30000000 - dia_after))
    echo "  diamond: rose $dia_rise, vy_max $dia_vymax, drained $dia_delta FE (30000000 -> $dia_after)"
    if [ "${SELFTEST:-0}" = 1 ]; then
        echo "  SELFTEST=1: inverting the tier-speed expectation (diamond must not out-rise iron)"
        awk -v d="$dia_rise" -v i="$iron_rise" 'BEGIN { exit !(d <= i * 1.05) }' \
            || fail "SELFTEST tier-speed inversion: diamond rose $dia_rise blocks vs iron $iron_rise (expected at most the iron rise)"
    fi
    awk -v d="$dia_rise" -v i="$iron_rise" 'BEGIN { exit !(d > i * 1.3 && d > 2.0) }' \
        || fail "diamond rose $dia_rise blocks, not properly above the iron control $iron_rise at its own speedVert 0.90"
    awk -v d="$dia_vymax" -v i="$iron_vymax" 'BEGIN { exit !(d > 0.45 && d > i + 0.15) }' \
        || fail "diamond vy_max $dia_vymax is not above the iron vy_max $iron_vymax at its own speedVert 0.90 (iron cap 0.41)"
    awk -v d="$dia_delta" -v i="$iron_delta" 'BEGIN { exit !(i > 0 && d > i * 2.5) }' \
        || fail "diamond drained $dia_delta FE in the window, not properly above iron $iron_delta FE at usage 650 vs 120 FE/t"
    echo "  tier verdict: diamond rose $dia_rise vs iron $iron_rise, vy_max $dia_vymax vs $iron_vymax, drained $dia_delta vs $iron_delta FE"

    echo "== tiers: a stack stamped with an unknown tier id is refused =="
    bogus_give=$(ctl command "item replace entity @s armor.chest with ironjetpacks:jetpack[ironjetpacks:jetpack_id=\"ironjetpacks:bogus\",ironjetpacks:engine=1b,minecraft:custom_data={horizon_energy:800000}]" 2>&1 || true)
    echo "  bogus give reply: $bogus_give"
    ctl wait 2
    echo "  chest stack with bogus tier: $(chest_stack)"
    chest_components | grep -q 'ironjetpacks:bogus' \
        || fail "the bogus tier stack did not land on the chest slot: $(chest_stack)"
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    bogus_query=$(messages | grep 'unknown jetpack tier' | head -1 || true)
    echo "  bogus tier fuel query: ${bogus_query:-none}"
    [ -n "$bogus_query" ] || fail "the fuel query did not refuse the unknown tier stack"
    start=$(feet_y)
    peak=$(hold_and_sample bogus-tier)
    sleep 1.5
    bogus_rise=$(rise "$peak" "$start")
    echo "  bogus-tier peak rise: $bogus_rise"
    awk -v r="$bogus_rise" 'BEGIN { exit !(r <= 1.6) }' || fail "a jetpack with an unknown tier id thrust $bogus_rise blocks"

    echo "== tiers: restore a fresh iron jetpack for the hover/bar legs =="
    ctl command "item replace entity @s armor.chest with ironjetpacks:jetpack" >/dev/null
    ctl wait 2
    ctl chat "/ironjetpacks fuel 800000" >/dev/null
    ctl wait 3
    ctl chat "/ironjetpacks engine" >/dev/null
    ctl wait 3
    restored=$(messages | grep '800000 / 800000 FE, engine on' | head -1 || true)
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    restored=$(messages | grep '800000 / 800000 FE, engine on' | head -1 || true)
    echo "  restored iron stack: $(chest_stack)"
    [ -n "$restored" ] || fail "the restored iron jetpack is not charged with its engine on: ${restored:-no answer}"

    echo "== hover: the command puts ironjetpacks:hover on the worn stack =="
    ctl chat "/ironjetpacks fuel 800000" >/dev/null
    ctl wait 3
    ctl chat "/ironjetpacks hover" >/dev/null
    ctl wait 3
    hover_reply=$(messages | grep 'Iron Jetpacks: hover on' | head -1 || true)
    echo "  hover reply: ${hover_reply:-none}"
    [ -n "$hover_reply" ] || fail "the hover toggle did not turn hover on"
    echo "  chest stack with hover: $(chest_stack)"
    chest_components | grep -q 'ironjetpacks:hover.:1b' \
        || fail "the chest stack carries no ironjetpacks:hover:1b after the toggle: $(chest_stack)"

    echo "== hover: airborne with no key held settles at the slow hover fall =="
    ctl command "tp @s 0.5 125 0.5" >/dev/null
    sleep 2
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    hover_fuel_before=$(query_fuel)
    [ -n "$hover_fuel_before" ] || fail "no fuel reading before the hover phase"
    read -r hover_vmin hover_vmed hover_y0 hover_y1 <<<"$(fall_sample hover 10)"
    hover_fall=$(rise "$hover_y0" "$hover_y1")
    echo "  hover fall: vy_min $hover_vmin, vy_median $hover_vmed, y $hover_y0 -> $hover_y1 (fell $hover_fall), fuel before $hover_fuel_before"
    if [ "${SELFTEST:-0}" = 1 ]; then
        echo "  SELFTEST=1: inverting the hover expectation to a free-fall vy_median < -0.6"
        awk -v v="$hover_vmed" 'BEGIN { exit !(v < -0.6) }' \
            || fail "SELFTEST hover inversion: vy_median $hover_vmed, expected < -0.6 (slow hover fell $hover_fall blocks)"
    fi
    awk -v m="$hover_vmed" -v v="$hover_vmin" 'BEGIN { exit !(m > -0.45 && v > -0.75) }' \
        || fail "hover did not slow the fall: vy_median $hover_vmed, vy_min $hover_vmin (target -0.075/tick; sampled vy lags the push-sync target, free fall passes -0.6)"
    awk -v f="$hover_fall" 'BEGIN { exit !(f > 0.5 && f < 14) }' \
        || fail "hover fall distance $hover_fall is outside the slow-hover window"
    awk -v y="$(feet_y)" 'BEGIN { exit !(y > 102) }' \
        || fail "the hover leg landed (y=$(feet_y)); the fall was not held airborne long enough to measure"
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    hover_fuel_after=$(query_fuel)
    [ -n "$hover_fuel_after" ] || fail "no fuel reading after the hover phase"
    awk -v a="$hover_fuel_before" -v b="$hover_fuel_after" 'BEGIN { exit !(b < a) }' \
        || fail "hovering did not drain fuel ($hover_fuel_before -> $hover_fuel_after)"
    echo "  hover drained fuel $hover_fuel_before -> $hover_fuel_after"

    echo "== hover + forward: sideways travel while hover holds altitude =="
    ctl command "tp @s 0.5 125 0.5 0 0" >/dev/null
    ctl look 0 0 >/dev/null 2>&1 || true
    sleep 2
    read -r hov_dx hov_dz hov_dist hov_rise hov_vy hov_vymin hov_vz hov_vymed <<<"$(horiz_window hover-forward hoverfwd)"
    echo "  hover+forward: dx $hov_dx dz $hov_dz dist $hov_dist, vy_min $hov_vymin, vy_median $hov_vymed, vz_max $hov_vz"
    awk -v m="$hov_vymed" -v v="$hov_vymin" 'BEGIN { exit !(m > -0.45 && v > -0.75) }' \
        || fail "hover with forward held did not hold altitude: vy_median $hov_vymed, vy_min $hov_vymin"
    awk -v d="$hov_dist" 'BEGIN { exit !(d > 3.0) }' \
        || fail "hover with forward held travelled only $d blocks horizontally at speedSide 0.14"

    echo "== hover-off control: the same fall from the same height is free fall =="
    ctl chat "/ironjetpacks hover off" >/dev/null
    ctl wait 3
    hover_off_reply=$(messages | grep 'Iron Jetpacks: hover off' | head -1 || true)
    echo "  hover-off reply: ${hover_off_reply:-none}"
    [ -n "$hover_off_reply" ] || fail "the hover-off command did not answer"
    ctl command "tp @s 0.5 110 0.5" >/dev/null
    sleep 0.5
    read -r control_vmin control_vmed control_y0 control_y1 <<<"$(fall_sample hover-off 10)"
    control_fall=$(rise "$control_y0" "$control_y1")
    echo "  hover-off fall: vy_min $control_vmin, y $control_y0 -> $control_y1 (fell $control_fall)"
    awk -v v="$control_vmin" 'BEGIN { exit !(v < -0.6) }' \
        || fail "the hover-off control did not free-fall: vy_min $control_vmin"
    for _ in $(seq 1 40); do
        [ "$(ctl state | jq -r '.player.on_ground')" = "true" ] && break
        sleep 0.25
    done
    ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
    ctl wait 5
    echo "  landed, health $(health)"

    echo "== keybind: a real ctl key h tap toggles hover on the stack =="
    ctl chat "/ironjetpacks fuel 800000" >/dev/null
    ctl wait 3
    ctl key h tap >/dev/null || fail "ctl key h tap was refused"
    sleep 1
    ctl wait 5
    key_hover_reply=$(messages | grep 'Iron Jetpacks: hover on' | head -1 || true)
    echo "  chest stack after ctl key h: $(chest_stack)"
    chest_components | grep -q 'ironjetpacks:hover.:1b' \
        || fail "ctl key h did not turn hover on through the keybind (latest reply: ${key_hover_reply:-none})"
    ctl command "tp @s 0.5 120 0.5" >/dev/null
    sleep 2
    read -r key_vmin key_vmed key_y0 key_y1 <<<"$(fall_sample key-hover 6)"
    key_fall=$(rise "$key_y0" "$key_y1")
    echo "  key-hover fall: vy_min $key_vmin, vy_median $key_vmed, y $key_y0 -> $key_y1 (fell $key_fall)"
    awk -v m="$key_vmed" -v v="$key_vmin" 'BEGIN { exit !(m > -0.45 && v > -0.75) }' \
        || fail "the key-enabled hover did not slow the fall: vy_median $key_vmed, vy_min $key_vmin"

    echo "== hover descend: held sneak in hover falls at the descend speed =="
    ctl key shift down >/dev/null || fail "ctl key shift down was refused"
    sleep 0.4
    read -r desc_vmin desc_vmed desc_y0 desc_y1 <<<"$(fall_sample hover-descend 6)"
    ctl key shift up >/dev/null || true
    echo "  hover-descend fall: vy_min $desc_vmin, y $desc_y0 -> $desc_y1"
    awk -v v="$desc_vmin" 'BEGIN { exit !(v < -0.2 && v > -0.75) }' \
        || fail "held sneak in hover did not fall at the descend speed (target -0.25/tick): vy_min $desc_vmin"
    ctl key h tap >/dev/null || fail "ctl key h tap (off) was refused"
    sleep 1
    ctl wait 5
    if chest_components | grep -q 'ironjetpacks:hover.:1b'; then
        fail "the second ctl key h tap did not turn hover off: $(chest_stack)"
    fi
    echo "  second ctl key h tap turned hover off: $(chest_stack)"
    ctl command "tp @s 0.5 100.5 0.5" >/dev/null
    sleep 1.5

    echo "== throttle: ctl key comma/period step the worn stack's throttle =="
    ctl chat "/ironjetpacks fuel 800000" >/dev/null
    ctl wait 3
    ctl key key.keyboard.comma tap >/dev/null || fail "ctl key key.keyboard.comma tap was refused"
    sleep 1
    ctl key key.keyboard.comma tap >/dev/null || fail "ctl key key.keyboard.comma tap (2) was refused"
    sleep 1
    ctl wait 5
    thr_reply=$(messages | grep 'Iron Jetpacks: throttle' | head -1 || true)
    thr_val=$(echo "$thr_reply" | grep -o 'throttle [0-9.]*' | cut -d' ' -f2 || true)
    echo "  throttle after two comma taps: ${thr_reply:-none} (value ${thr_val:-none})"
    [ -n "$thr_val" ] || fail "no throttle reading after the comma taps"
    awk -v v="$thr_val" 'BEGIN { d = v - 0.6; if (d < 0) d = -d; exit !(d < 0.01) }' \
        || fail "throttle is $thr_val after two decrement steps, expected 0.6"
    thr_vmax=0
    ctl key space down >/dev/null
    for tick in $(seq 1 10); do
        sleep 0.1
        thr_vy=$(vel_y)
        echo "  throttle-ascent t=$tick vy=$thr_vy" >&2
        thr_vmax=$(awk -v a="$thr_vmax" -v b="$thr_vy" 'BEGIN { print (b > a) ? b : a }')
    done
    ctl key space up >/dev/null
    sleep 1.5
    echo "  throttle 0.6 ascent vy_max $thr_vmax (steady-state expectation 0.246, full throttle 0.41)"
    awk -v v="$thr_vmax" 'BEGIN { exit !(v > 0.1 && v < 0.3) }' \
        || fail "the ascent at throttle 0.6 peaked at vy $thr_vmax, expected the throttled band (0.1, 0.3)"
    ctl key key.keyboard.period tap >/dev/null || fail "ctl key key.keyboard.period tap was refused"
    sleep 1
    ctl key key.keyboard.period tap >/dev/null || fail "ctl key key.keyboard.period tap (2) was refused"
    sleep 1
    ctl wait 5
    thr_restored=$(messages | grep 'Iron Jetpacks: throttle' | head -1 || true)
    thr_restored_val=$(echo "$thr_restored" | grep -o 'throttle [0-9.]*' | cut -d' ' -f2 || true)
    echo "  throttle after two period taps: ${thr_restored:-none} (value ${thr_restored_val:-none})"
    awk -v v="$thr_restored_val" 'BEGIN { d = v - 1.0; if (d < 0) d = -d; exit !(d < 0.01) }' \
        || fail "throttle is ${thr_restored_val:-unread} after two increment steps, expected 1.0"

    echo "== item bar: half charge (400000/800000) shows the derived bar =="
    ctl chat "/ironjetpacks fuel 400000" >/dev/null
    ctl wait 3
    bar_set=$(messages | grep 'fuel set to 400000 / 800000' | head -1 || true)
    echo "  set-charge reply: ${bar_set:-none}"
    [ -n "$bar_set" ] || fail "the fuel command did not set 400000 FE for the bar phase"
    bar_fuel_before=$(chest_energy)
    echo "  chest stack at bar phase: $(chest_stack)"
    [ "$bar_fuel_before" = "400000" ] \
        || fail "the chest stack carries ${bar_fuel_before:-no horizon_energy} at the bar phase, not 400000"
    read -r bar_want_before bar_r_before bar_g_before bar_b_before <<<"$(bar_expected "$bar_fuel_before")"
    bar_parse_before=$(bar_screenshot half "$bar_r_before" "$bar_g_before" "$bar_b_before")
    read -r bar_parsed_before bar_run_before bar_scale_before bar_x_before bar_y_before bar_bg_before <<<"$bar_parse_before"
    echo "  bar at $bar_fuel_before FE: parsed width ${bar_parsed_before} GUI px (run ${bar_run_before}px, scale ${bar_scale_before}, bg ${bar_bg_before}px at x=$bar_x_before y=$bar_y_before), expected $bar_want_before (rgb $bar_r_before,$bar_g_before,$bar_b_before)"
    [ "$bar_scale_before" -ge 1 ] \
        || fail "no black bar background under the parsed bar at $bar_fuel_before FE (bg ${bar_bg_before}px)"
    bar_expect_assert=$bar_want_before
    if [ "${SELFTEST:-0}" = 1 ]; then
        bar_expect_assert=$((bar_want_before + 1))
        echo "  SELFTEST=1: inverting the expected bar width to $bar_expect_assert"
    fi
    [ "$bar_parsed_before" = "$bar_expect_assert" ] \
        || fail "the item bar at $bar_fuel_before FE parsed ${bar_parsed_before} GUI px wide, expected $bar_expect_assert"
    ctl key esc tap >/dev/null
    ctl wait 3
    [ "$(ctl state | jq -r '.screen // ""')" = "playing" ] \
        || fail "the inventory did not close after the first bar screenshot"

    echo "== item bar shrinks after a draining flight leg =="
    bar_drained=""
    for attempt in 1 2 3; do
        start=$(feet_y)
        peak=$(hold_and_sample bar-drain)
        sleep 1.5
        ctl chat "/ironjetpacks fuel" >/dev/null
        ctl wait 3
        bar_now=$(query_fuel)
        [ -n "$bar_now" ] || fail "no fuel reading during the bar drain leg"
        echo "  bar drain attempt $attempt: fuel $bar_now FE (rose $(rise "$peak" "$start") blocks)"
        awk -v f="$bar_now" -v b="$bar_fuel_before" 'BEGIN { exit !(f < b - 2000) }' && { bar_drained=$bar_now; break; }
    done
    [ -n "$bar_drained" ] || fail "the bar drain leg did not spend fuel below $bar_fuel_before FE"
    bar_fuel_after=$(chest_energy)
    [ "$bar_fuel_after" = "$bar_drained" ] \
        || fail "after draining, the chest stack holds ${bar_fuel_after:-no horizon_energy} but the query said $bar_drained"
    read -r bar_want_after bar_r_after bar_g_after bar_b_after <<<"$(bar_expected "$bar_fuel_after")"
    bar_parse_after=$(bar_screenshot drained "$bar_r_after" "$bar_g_after" "$bar_b_after")
    read -r bar_parsed_after bar_run_after bar_scale_after bar_x_after bar_y_after bar_bg_after <<<"$bar_parse_after"
    echo "  bar at $bar_fuel_after FE: parsed width ${bar_parsed_after} GUI px (run ${bar_run_after}px, scale ${bar_scale_after}, bg ${bar_bg_after}px at x=$bar_x_after y=$bar_y_after), expected $bar_want_after (rgb $bar_r_after,$bar_g_after,$bar_b_after)"
    [ "$bar_parsed_after" = "$bar_want_after" ] \
        || fail "the drained item bar at $bar_fuel_after FE parsed ${bar_parsed_after} GUI px wide, expected $bar_want_after"
    awk -v a="$bar_parsed_after" -v b="$bar_parsed_before" 'BEGIN { exit !(a < b) }' \
        || fail "the item bar did not shrink after draining ($bar_parsed_before -> $bar_parsed_after GUI px, fuel $bar_fuel_before -> $bar_fuel_after)"
    ctl key esc tap >/dev/null
    ctl wait 3
    [ "$(ctl state | jq -r '.screen // ""')" = "playing" ] \
        || fail "the inventory did not close after the drained bar screenshot"
    bar_delta=$((bar_fuel_before - bar_fuel_after))

    echo "== empty tank, engine on: still no thrust =="
    ctl chat "/ironjetpacks fuel 0" >/dev/null
    ctl wait 3
    drained=$(messages | grep 'fuel set to 0 / 800000' | head -1 || true)
    echo "  drain reply: ${drained:-none}"
    [ -n "$drained" ] || fail "the fuel command did not empty the item's tank"
    ctl chat "/ironjetpacks fuel" >/dev/null
    ctl wait 3
    empty_armed=$(messages | grep '0 / 800000 FE, engine on' | head -1 || true)
    echo "  query reply: ${empty_armed:-none}"
    [ -n "$empty_armed" ] || fail "the query did not report 0 / 800000 FE with the engine on"
    # An empty battery carries no custom data at all: the pin drops the key
    # (`with_energy` removes `horizon_energy` at 0), so absent means empty.
    empty_stack_energy=$(chest_energy)
    echo "  chest stack after draining: $(chest_stack)"
    { [ -z "$empty_stack_energy" ] || [ "$empty_stack_energy" = "0" ]; } \
        || fail "the chest stack still carries horizon_energy=$empty_stack_energy after draining it"
    start=$(feet_y)
    peak=$(hold_and_sample empty-tank-armed)
    sleep 1.5
    empty_armed_rise=$(rise "$peak" "$start")
    echo "  empty-tank-armed peak rise: $empty_armed_rise"
    awk -v r="$empty_armed_rise" 'BEGIN { exit !(r <= 1.6) }' \
        || fail "an empty item tank still thrust $empty_armed_rise blocks with the engine on"

    echo "PASS: jetpack rose $thrust blocks with the engine on and a charged item tank; the disabled control (no jetpack) rose $plain; the fresh empty tank and the engine-off control rose $empty and $engine_off; the tank drained on the item to $fuel_after (stack horizon_energy $post_energy, matching the query), held at $released_one while the key was released, and an empty tank with the engine on rose only $empty_armed_rise; tiers: diamond rose $dia_rise vs iron $iron_rise in the same window, vy_max $dia_vymax vs $iron_vymax, drained $dia_delta vs $iron_delta FE, an unknown tier name and an unknown tier component were refused; hover fell $hover_fall blocks at vy_min $hover_vmin vs the hover-off control vy_min $control_vmin, key-enabled hover fell $key_fall at vy_min $key_vmin and sneak-descend vy_min $desc_vmin, throttle $thr_val gave ascent vy_max $thr_vmax (restored $thr_restored_val); horizontal: iron forward travelled $fwd_dist blocks (dx $fwd_dx dz $fwd_dz, vz_max $fwd_vz) vs the no-forward control $nf_dist (vz_max $nf_vz), iron sprint $spr_dist at sprintSpeed 1.1 (vz_max $spr_vz), diamond forward $diah_dist at speedSide 0.19 (vz_max $diah_vz), diamond sprint $dias_dist at sprintSpeed 1.8 (vz_max $dias_vz), hover+forward $hov_dist at vy_min $hov_vymin; the item bar parsed ${bar_parsed_before} GUI px at $bar_fuel_before FE and ${bar_parsed_after} GUI px at $bar_fuel_after FE after a $bar_delta FE drain (expected $bar_want_before -> $bar_want_after); unmodded control refused the jetpack id: $CONTROL_REFUSED; recipes: $craft_verdict"
else
    fail "the counterfactual rose $thrust blocks without a jetpack: the flight check is not fail-capable"
fi
