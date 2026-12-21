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
# ingredients), then the mod-metal chains and their upgrades (bronze,
# silver, steel, electrum, invar, platinum) against the supplier
# stand-in below (gap 6b), with wrong-tier-cell and wrong-centre controls
# crafting nothing; every taken result's parsed ironjetpacks:jetpack_id
# must equal its tier and its pattern ingredients must be consumed.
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
# --trust-native-code`). The package itself is never a `--dev-mod`: the game
# cannot compile native code at launch. The one dev mod this harness loads is
# content-only: `tools/e2e-supplier` (assembled into the scratch world at
# launch), a stand-in for the Modern Industrialization metal ingots; it is
# harness-only and never shipped.
set -euo pipefail

CLONE=${CLONE:-$PWD}
PORT=${PORT:-$CLONE}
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
# The hosted inverted-leg gate accepts a SELFTEST run only when the failing
# assertion names the inversion: this exact marker is what it greps for.
selftest_fail() { fail "$* (selftest, must fail)"; }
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
# gamemode is switched to survival below, so the tank really drains.
# The installed package supplies the item. One content dev mod is assembled
# and loaded: the harness-only supplier stand-in (`tools/e2e-supplier`, never
# shipped) that declares the Modern Industrialization ingot + c: tag the
# mod-metal recipes need; the real MI port cannot be co-installed in a
# one-package native build. Its manifest is a template (`.in`) because the
# package build refuses a second horizon-mod.toml anywhere in the tree.
# --offscreen (not --headless) so the inventory screenshots have a frame.
launch() { # launch [WORLD]
    local world=${1:-$WORLD}
    rm -f "$SOCK"
    cd "$SCRATCH"
    # The vanilla movement tutorial toast draws in the top-right corner,
    # over HUD preset 3's bar, and stays until its move+look steps finish;
    # start the tutorial at "none" so no toast covers the fill. The game
    # reads options.txt from its run directory (the config phase shows the
    # run dir is $SCRATCH) and keeps every other option at its default.
    [ -f options.txt ] || printf 'tutorialStep:none\n' > options.txt
    local supplier="$SCRATCH/e2e-supplier"
    rm -rf "$supplier"
    mkdir -p "$supplier"
    cp -a "$PORT/tools/e2e-supplier/." "$supplier/"
    cp "$supplier/horizon-mod.toml.in" "$supplier/horizon-mod.toml"
    "$CTL" --socket "$SOCK" launch --game "$GAME" --world "$world" \
        --seed 20261103 --offscreen --wait --creative --resources "$RES" \
        --dev-mod "$supplier"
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
    # Hostile mobs respawn around the open arena between legs and have hit the
    # player mid-measurement (knockback drift, post-landing deaths that clear
    # the chest slot: runs 50444108708, 50446264230, 50451939444). Peaceful
    # removes them and stops new ones; keep_inventory keeps a death from
    # costing the worn stack. Neither is asserted anywhere.
    ctl command "difficulty peaceful"
    ctl command "gamerule keep_inventory true"
    # A death before the arena is ready (measured run 50810404248: health 0.0
    # at the config leg, whose `/ironjetpacks fuel` reply then never came, the
    # death screen swallowing chat) leaves every later leg silently starved.
    # Respawn, heal, and let the floor/ground checks below re-place and
    # re-validate the player.
    if awk -v h="$(health)" 'BEGIN { exit !(h <= 0) }'; then
        echo "  the player died during setup (health 0.0); respawning and healing" >&2
        ctl respawn >/dev/null 2>&1 || true
        ctl wait 5 >/dev/null
        ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
        ctl command "tp @s 0.5 100 0.5" >/dev/null
        ctl wait 5 >/dev/null
    fi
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
echo "  tutorial step at launch: $(ctl options-get tutorialStep 2>/dev/null | jq -r '.options.tutorialStep.value' 2>/dev/null || true)"
arena

echo "== config: client toggles gate sound/particles, thrust unaffected =="
# Upstream's CLIENT defaults (`ModConfigs.java:28,31`): the game writes
# config/ironjetpacks-client.toml at startup; flipping both toggles off
# in that file must reload (the pin polls mtimes once a second) and the
# /ironjetpacks config read-back must show them off, while a charged
# engine-on jump still thrusts and drains the tank. The loop's own
# start/stop is unobservable under HORIZON_NO_AUDIO=1 (0.2.8 measured:
# sound channels 0 in every dump), so the read-back of the loaded
# config plus the gated call site is the observable; the toggles are
# restored on afterwards as the reopening control.
cfg_file=$(find "$SCRATCH" -name 'ironjetpacks-client.toml' 2>/dev/null | head -1)
[ -n "$cfg_file" ] || fail "the game wrote no ironjetpacks-client.toml under $SCRATCH"
echo "  config file: $cfg_file"
cat "$cfg_file" >&2
cfg_reply() { ctl chat "/ironjetpacks config" >/dev/null; ctl wait 3 >/dev/null; messages | grep 'Iron Jetpacks: sounds' | head -1 || true; }
cfg0=$(cfg_reply)
echo "  config query (defaults): ${cfg0:-none}"
[ "$cfg0" = "Iron Jetpacks: sounds on, particles on" ] \
    || fail "default config read-back: ${cfg0:-no answer} (expected sounds on, particles on)"
sed -i 's/^jetpackSounds = true/jetpackSounds = false/; s/^jetpackParticles = true/jetpackParticles = false/' "$cfg_file"
grep -E '^jetpack' "$cfg_file" >&2 || true
sleep 2
ctl wait 30
cfg1=$(cfg_reply)
echo "  config query (toggles off): ${cfg1:-none}"
cfg1_want="Iron Jetpacks: sounds off, particles off"
cfg_marker=""
if [ "${SELFTEST:-0}" = 1 ]; then
    echo "  SELFTEST=1: inverting the config-off expectation (must read on)"
    cfg1_want="Iron Jetpacks: sounds on, particles on"
    cfg_marker=" (selftest, must fail)"
fi
[ "$cfg1" = "$cfg1_want" ] \
    || fail "config toggles-off read-back: observed '${cfg1:-none}', expected '$cfg1_want'$cfg_marker"
ctl command "item replace entity @s armor.chest with ironjetpacks:jetpack" >/dev/null
ctl wait 5
[ "$(chest_stack | jq -r '.item')" = "ironjetpacks:jetpack" ] \
    || fail "the config leg could not wear the jetpack: $(chest_stack)"
ctl chat "/ironjetpacks fuel 800000" >/dev/null
ctl wait 3
cfg_charged=$(messages | grep 'fuel set to 800000 / 800000' | head -1 || true)
echo "  charge reply: ${cfg_charged:-none}"
[ -n "$cfg_charged" ] || fail "the fuel command did not fill the tank in the config leg"
ctl chat "/ironjetpacks engine" >/dev/null
ctl wait 3
cfg_toggled=$(messages | grep 'engine on' | head -1 || true)
echo "  engine reply: ${cfg_toggled:-none}"
[ -n "$cfg_toggled" ] || fail "the engine toggle did not turn on in the config leg"
cfg_y0=$(feet_y)
ctl key space down >/dev/null
cfg_rise=0
for cfg_poll in $(seq 1 25); do
    sleep 0.2
    cfg_y=$(feet_y)
    cfg_rise=$(rise "$cfg_y" "$cfg_y0" || echo 0)
    awk -v r="$cfg_rise" 'BEGIN { exit !(r > 2.0) }' && break
done
ctl key space up >/dev/null
sleep 1.5
echo "  toggles-off flight: rose $cfg_rise blocks over $cfg_poll polls (start y $cfg_y0)"
awk -v r="$cfg_rise" 'BEGIN { exit !(r > 2.0) }' \
    || fail "thrust died with the toggles off (rose only $cfg_rise blocks in $cfg_poll polls)"
ctl chat "/ironjetpacks fuel" >/dev/null
ctl wait 3
cfg_fuel=$(query_fuel)
echo "  fuel after toggles-off flight: ${cfg_fuel:-none}"
[ -n "$cfg_fuel" ] && [ "$cfg_fuel" -lt 800000 ] && [ "$cfg_fuel" -gt 0 ] \
    || fail "the tank did not drain while thrusting with the toggles off (fuel ${cfg_fuel:-none})"
sed -i 's/^jetpackSounds = false/jetpackSounds = true/; s/^jetpackParticles = false/jetpackParticles = true/' "$cfg_file"
sleep 2
ctl wait 30
cfg2=$(cfg_reply)
echo "  config query (restored): ${cfg2:-none}"
[ "$cfg2" = "Iron Jetpacks: sounds on, particles on" ] \
    || fail "restored config read-back: ${cfg2:-none} (expected sounds on, particles on)"

echo "== hud: the worn jetpack's energy bar and readout lines =="
# Upstream `HudHandler`: a 28x156 texture bar at the 0.33 pose plus four
# text lines (fuel, throttle, engine, hover), at six position presets with
# offsets. The port draws the frame from the carried texture and the
# energy fill as a flat hsv rectangle (the item bar's colour rule), from
# the snapshot the server tick publishes (the pin's client worn-stack
# read is unreliable: 0.2.8 measured ~3% of ticks). The differential is
# the parse at the same rectangle: charged vs lower charge (fewer rows)
# and config-off vs config-on (no rows at all).
hud_rect() { # hud_rect W H POSITION OFFSET_X OFFSET_Y -> "x y w h side"
    python3 - "$@" <<'PY'
import sys
W, H, position, ox, oy = (int(v) for v in sys.argv[1:6])
x, y, side = {
    0: (10 + ox, 30 + oy, 0), 1: (10 + ox, H // 2 + oy, 0), 2: (10 + ox, H - 30 + oy, 0),
    3: (W - 8 - ox, 30 + oy, 1), 4: (W - 8 - ox, H // 2 + oy, 1), 5: (W - 8 - ox, H - 30 + oy, 1),
}[position]
print(x - 18 * 0.33, y - 78 * 0.33, 28 * 0.33, 156 * 0.33, side)
PY
}
hud_expected_rows() { # hud_expected_rows ENERGY CAPACITY SCALE -> expected PNG rows (float)
    python3 - "$@" <<'PY'
import sys
energy, cap, scale = (float(v) for v in sys.argv[1:4])
texels = 0 if cap <= 0 or energy <= 0 else min(energy, cap) * 156 // cap
print(texels * 0.33 * scale)
PY
}
parse_hud() { # parse_hud PNG X Y W H SCALE R G B [MODE] -> fill rows at the bar's centre column
    python3 - "$@" <<'PY'
import sys
from PIL import Image
png = sys.argv[1]
x, y, w, h, scale = (float(v) for v in sys.argv[2:7])
r, g, b = (int(v) for v in sys.argv[7:10])
mode = sys.argv[10] if len(sys.argv) > 10 else "contiguous"
im = Image.open(png).convert("RGB")
px = im.load()
cx = int((x + w / 2) * scale)
def near(p):
    return abs(p[0] - r) <= 24 and abs(p[1] - g) <= 24 and abs(p[2] - b) <= 24
# The energy fill grows from the bar's bottom: the longest matching run
# counted upward from the bottom edge is its drawn height, and a stray
# background pixel above it cannot inflate the count. Mode `any` counts
# every matching row in the column instead: at the default preset the
# chat overlay darkens the fill's lowest rows, so a bottom-up run would
# undercount there.
top = max(0, int(y * scale))
bottom = min(im.size[1] - 1, int((y + h) * scale) - 1)
rows = 0
if mode == "any":
    rows = sum(1 for yy in range(top, bottom + 1) if near(px[cx, yy]))
else:
    for yy in range(bottom, top - 1, -1):
        if near(px[cx, yy]):
            rows += 1
        else:
            break
print(rows)
PY
}
hud_shot() { # hud_shot TAG [WAIT_TICKS] -> the PNG path
    local tag=$1 wait=${2:-5}
    local dir=${SHOT_DIR:-$CLONE/ports/_shared/evidence/ironjetpacks/hud}
    local png="$dir/hud-$tag-${BAR_TAG:-default}.png"
    mkdir -p "$dir"
    if [ "$wait" -gt 0 ]; then ctl wait "$wait" >/dev/null; fi
    ctl screenshot "$png" >/dev/null || fail "ctl screenshot failed (hud $tag)"
    echo "  hud screenshot ($tag): $png" >&2
    echo "$png"
}
hud_component() { chest_components | grep -o 'ironjetpacks:jetpack_hud[^,}]*' | head -1 | grep -o '[01]b$' || true; }
ctl chat "/ironjetpacks fuel 400000" >/dev/null
ctl wait 3
hud_png_pos1=$(hud_shot half)
# The GUI size comes from the rendered frame (its pixel size over the GUI
# scale) rather than from a state field: the state reads used elsewhere in
# this script proved unreliable for the display block in the hosted run.
read -r hud_fb_w hud_fb_h <<<"$(python3 - "$hud_png_pos1" <<'PY'
import sys
from PIL import Image
print(*Image.open(sys.argv[1]).size)
PY
)"
# The state's display block answered scale 1.0 for a frame that is
# measurably drawn at 3 (the HUD bar's own pixel geometry), so a state
# scale is trusted only when it is an integer above 1; otherwise derive
# vanilla's auto-scale choice from the frame: the largest integer scale
# that keeps 320x240 GUI pixels on screen.
hud_state_scale=$(ctl state 2>/dev/null | jq -r '.display.scale // empty' 2>/dev/null | awk '/^[2-9][0-9]*(\.0+)?$/ { printf "%d", $1; exit }')
if [ -n "$hud_state_scale" ]; then
    hud_scale=$hud_state_scale
    echo "  hud GUI scale: $hud_scale (from the state)"
else
    hud_scale=$(awk -v w="$hud_fb_w" -v h="$hud_fb_h" 'BEGIN { s=1; while ((w/(s+1) >= 320) && (h/(s+1) >= 240)) s++; print s }')
    echo "  hud GUI scale: the state gave no usable scale, vanilla auto scale $hud_scale for ${hud_fb_w}x${hud_fb_h}"
fi
hud_win_w=$(awk -v a="$hud_fb_w" -v b="$hud_scale" 'BEGIN { print int(a / b) }')
hud_win_h=$(awk -v a="$hud_fb_h" -v b="$hud_scale" 'BEGIN { print int(a / b) }')
# One PNG row of slack plus one GUI row: the fill's fractional edges.
hud_tol=$(awk -v s="$hud_scale" 'BEGIN { print s + 1 }')
echo "  hud window: ${hud_fb_w}x${hud_fb_h} px at GUI scale $hud_scale = ${hud_win_w}x${hud_win_h} GUI px"
[ "$hud_win_w" -ge 320 ] && [ "$hud_win_h" -ge 240 ] \
    || fail "the window size is unreadable for the hud phase ($hud_win_w x $hud_win_h)"
# The exact fill rows are parsed at preset 0 (top left): at the default
# middle-left preset the chat overlay covers the bottom of the bar and
# darkens the fill's lowest rows, so a bottom-up run there undercounts
# (measured on the 0.2.11 frames: 49 pure rows of a drawn 77). The
# default preset keeps a positive-count smoke below.
sed -i 's/^position = 1/position = 0/' "$cfg_file"
sleep 2
ctl wait 30
read -r hud_x hud_y hud_bw hud_bh hud_side <<<"$(hud_rect "$hud_win_w" "$hud_win_h" 0 0 0)"
read -r _ hud_r hud_g hud_b <<<"$(bar_expected 400000)"
hud_want_half=$(hud_expected_rows 400000 800000 "$hud_scale")
hud_rows_half=$(parse_hud "$(hud_shot half0)" "$hud_x" "$hud_y" "$hud_bw" "$hud_bh" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud at 400000 FE (preset 0): parsed $hud_rows_half rows (rect $hud_x,$hud_y ${hud_bw}x${hud_bh}, side $hud_side), expected $hud_want_half (rgb $hud_r,$hud_g,$hud_b)"
awk -v p="$hud_rows_half" -v e="$hud_want_half" -v t="$hud_tol" 'BEGIN { d = p - e; if (d < 0) d = -d; exit !(d <= t) }' \
    || fail "the hud energy fill at 400000 FE parsed $hud_rows_half rows, expected $hud_want_half (+-$hud_tol)"
ctl chat "/ironjetpacks fuel 100000" >/dev/null
ctl wait 3
read -r _ hud_r2 hud_g2 hud_b2 <<<"$(bar_expected 100000)"
hud_want_quarter=$(hud_expected_rows 100000 800000 "$hud_scale")
hud_rows_quarter=$(parse_hud "$(hud_shot quarter)" "$hud_x" "$hud_y" "$hud_bw" "$hud_bh" "$hud_scale" "$hud_r2" "$hud_g2" "$hud_b2")
echo "  hud at 100000 FE (preset 0): parsed $hud_rows_quarter rows, expected $hud_want_quarter (rgb $hud_r2,$hud_g2,$hud_b2)"
awk -v p="$hud_rows_quarter" -v e="$hud_want_quarter" -v t="$hud_tol" 'BEGIN { d = p - e; if (d < 0) d = -d; exit !(d <= t) }' \
    || fail "the hud energy fill at 100000 FE parsed $hud_rows_quarter rows, expected $hud_want_quarter (+-$hud_tol)"
[ "$hud_rows_quarter" -lt "$hud_rows_half" ] \
    || fail "the hud fill did not shrink with the charge ($hud_rows_half -> $hud_rows_quarter)"
sed -i 's/^enable = true/enable = false/' "$cfg_file"
sleep 2
ctl wait 30
hud_rows_off=$(parse_hud "$(hud_shot config-off)" "$hud_x" "$hud_y" "$hud_bw" "$hud_bh" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud with [HUD] enable=false: parsed $hud_rows_off rows (expected 0)"
[ "$hud_rows_off" -le 1 ] || fail "the hud still drew $hud_rows_off fill rows with [HUD] enable=false"
sed -i 's/^enable = false/enable = true/; s/^position = 0/position = 1/' "$cfg_file"
sleep 2
ctl wait 30
ctl chat "/ironjetpacks fuel 400000" >/dev/null
ctl wait 3
read -r hud_x1 hud_y1 hud_bw1 hud_bh1 hud_side1 <<<"$(hud_rect "$hud_win_w" "$hud_win_h" 1 0 0)"
# The first frame was taken at the default preset with 400000 FE: its bottom
# is under the chat overlay, so only a positive row count is asserted here.
hud_rows_pos1=$(parse_hud "$hud_png_pos1" "$hud_x1" "$hud_y1" "$hud_bw1" "$hud_bh1" "$hud_scale" "$hud_r" "$hud_g" "$hud_b" any)
echo "  hud at position 1 (default preset): parsed $hud_rows_pos1 rows (rect $hud_x1,$hud_y1, side $hud_side1), smoke > 0 (the chat overlay cuts the fill's bottom)"
[ "$hud_rows_pos1" -ge 5 ] || fail "the hud drew no fill rows at the default preset ($hud_rows_pos1)"
ctl chat "/ironjetpacks hud off" >/dev/null
ctl wait 3
hud_off_reply=$(messages | grep 'Iron Jetpacks: hud off' | head -1 || true)
echo "  hud off reply: ${hud_off_reply:-none} component $(hud_component)"
[ -n "$hud_off_reply" ] || fail "the hud off command did not answer"
[ "$(hud_component)" = "0b" ] || fail "the worn stack does not carry ironjetpacks:jetpack_hud:0b after hud off ($(chest_components))"
sleep 2
ctl wait 10
hud_rows_hudoff=$(parse_hud "$(hud_shot hud-off)" "$hud_x1" "$hud_y1" "$hud_bw1" "$hud_bh1" "$hud_scale" "$hud_r" "$hud_g" "$hud_b" any)
echo "  hud with the stack switch off: parsed $hud_rows_hudoff rows (expected 0)"
[ "$hud_rows_hudoff" -le 1 ] || fail "the hud still drew $hud_rows_hudoff fill rows with the stack switch off"
ctl chat "/ironjetpacks hud on" >/dev/null
ctl wait 3
[ "$(hud_component)" = "1b" ] || fail "the worn stack does not carry ironjetpacks:jetpack_hud:1b after hud on ($(chest_components))"
sleep 2
ctl wait 10
hud_rows_hudon=$(parse_hud "$(hud_shot hud-on)" "$hud_x1" "$hud_y1" "$hud_bw1" "$hud_bh1" "$hud_scale" "$hud_r" "$hud_g" "$hud_b" any)
echo "  hud with the stack switch back on: parsed $hud_rows_hudon rows (smoke > 0)"
[ "$hud_rows_hudon" -ge 5 ] || fail "the hud did not come back after hud on ($hud_rows_hudon rows)"

echo "== hud placement matrix: preset 2 + offsets, live animation speed =="
# The remaining upstream CLIENT HUD keys (`ModConfigs.java`): position,
# offsetX/offsetY and animationSpeed. The pin polls the config file's mtime
# once a second, so every sed edit is followed by the same `sleep 2` +
# `ctl wait 30` as the toggles above. Preset 2 is bottom left, where the
# chat overlay sits over the bar, so the last command feedback is waited
# out (200 ticks of chat lifetime) before the frame is parsed.
ctl wait 220
sed -i 's/^position = 1/position = 2/; s/^offsetX = 0/offsetX = 7/; s/^offsetY = 0/offsetY = -5/; s/^animationSpeed = 0.1/animationSpeed = 1.0/' "$cfg_file"
grep -E '^(position|offsetX|offsetY|animationSpeed)' "$cfg_file" >&2 || true
sleep 2
ctl wait 30
read -r mx my mw mh mside <<<"$(hud_rect "$hud_win_w" "$hud_win_h" 2 7 -5)"
m_want=$(hud_expected_rows 400000 800000 "$hud_scale")
m_rows=$(parse_hud "$(hud_shot matrix-p2)" "$mx" "$my" "$mw" "$mh" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud at preset 2 + offsets (7,-5): parsed $m_rows rows (rect $mx,$my ${mw}x${mh}, side $mside), expected $m_want"
awk -v p="$m_rows" -v e="$m_want" -v t="$hud_tol" 'BEGIN { d = p - e; if (d < 0) d = -d; exit !(d <= t) }' \
    || fail "the preset-2 fill with offsets parsed $m_rows rows, expected $m_want (+-$hud_tol)"
read -r m0x m0y m0w m0h _ <<<"$(hud_rect "$hud_win_w" "$hud_win_h" 0 0 0)"
m0_rows=$(parse_hud "$(hud_shot matrix-p0)" "$m0x" "$m0y" "$m0w" "$m0h" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud at the preset-0 rectangle while drawn at preset 2: parsed $m0_rows rows (expected 0)"
[ "$m0_rows" -le 1 ] || fail "the hud drew $m0_rows rows at preset 0 while configured at preset 2"

# The slide animation: at animationSpeed 1.0 one frame after `hud on` is
# already at rest; at the default 0.1 the same frame is still slid out.
# Parsed at preset 5 (bottom right) so the command feedback in the chat
# overlay cannot cut the fill's column; the offsets go back to 0 so the
# parsed rectangle is the drawn one.
sed -i 's/^position = 2/position = 5/; s/^offsetX = 7/offsetX = 0/; s/^offsetY = -5/offsetY = 0/' "$cfg_file"
sleep 2
ctl wait 30
read -r ax ay aw ah _ <<<"$(hud_rect "$hud_win_w" "$hud_win_h" 5 0 0)"
ctl chat "/ironjetpacks hud off" >/dev/null
ctl wait 60
ctl chat "/ironjetpacks hud on" >/dev/null
ctl wait 1
fast_rows=$(parse_hud "$(hud_shot matrix-fast 0)" "$ax" "$ay" "$aw" "$ah" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud one frame after hud on at animationSpeed 1.0: parsed $fast_rows rows (expected $m_want)"
awk -v p="$fast_rows" -v e="$m_want" -v t="$hud_tol" 'BEGIN { d = p - e; if (d < 0) d = -d; exit !(d <= t) }' \
    || fail "the instant animation parsed $fast_rows rows one frame after hud on, expected $m_want (+-$hud_tol)"
sed -i 's/^animationSpeed = 1.0/animationSpeed = 0.1/' "$cfg_file"
sleep 2
ctl wait 30
ctl chat "/ironjetpacks hud off" >/dev/null
ctl wait 60
ctl chat "/ironjetpacks hud on" >/dev/null
ctl wait 1
slow_rows=$(parse_hud "$(hud_shot matrix-slow 0)" "$ax" "$ay" "$aw" "$ah" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud one frame after hud on at animationSpeed 0.1: parsed $slow_rows rows (fewer than $fast_rows expected)"
[ "$slow_rows" -lt "$fast_rows" ] \
    || fail "the default animation speed parsed $slow_rows rows one frame after hud on, not fewer than the instant $fast_rows"
# Back to the upstream defaults for the legs after this phase.
sed -i 's/^position = 5/position = 1/' "$cfg_file"
sleep 2
ctl wait 30

echo "== hud placement matrix: presets 3 and 4 (right side) =="
# Presets 3 (top right) and 4 (middle right) are the right-side branch the
# text alignment shares with preset 5: the bar anchors at width - 8 - offsetX
# and the text is right-aligned at the bar's left. Each preset's frame must
# hold the 77-row half fill at 400000 FE while the other right-side preset's
# rectangle and preset 2 (bottom left) hold 0 - the preset-2 leg's
# differential mirrored. The animation leg's chat feedback is waited out
# first (200-tick chat lifetime) so the empty rectangles are empty because
# the HUD is not there, not because chat covers them.
ctl wait 220
read -r p2x p2y p2w p2h p2side <<<"$(hud_rect "$hud_win_w" "$hud_win_h" 2 0 0)"
read -r p3x p3y p3w p3h p3side <<<"$(hud_rect "$hud_win_w" "$hud_win_h" 3 0 0)"
read -r p4x p4y p4w p4h p4side <<<"$(hud_rect "$hud_win_w" "$hud_win_h" 4 0 0)"
sed -i 's/^position = 1/position = 3/' "$cfg_file"
grep -E '^position' "$cfg_file" >&2 || true
sleep 2
ctl wait 30
p3_png=$(hud_shot matrix-p3)
p3_rows=$(parse_hud "$p3_png" "$p3x" "$p3y" "$p3w" "$p3h" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud at preset 3 (top right): parsed $p3_rows rows (rect $p3x,$p3y ${p3w}x${p3h}, side $p3side), expected $m_want"
awk -v p="$p3_rows" -v e="$m_want" -v t="$hud_tol" 'BEGIN { d = p - e; if (d < 0) d = -d; exit !(d <= t) }' \
    || fail "the preset-3 fill parsed $p3_rows rows, expected $m_want (+-$hud_tol)"
p4_at_p3=$(parse_hud "$p3_png" "$p4x" "$p4y" "$p4w" "$p4h" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud at the preset-4 rectangle while drawn at preset 3: parsed $p4_at_p3 rows (expected 0)"
[ "$p4_at_p3" -le 1 ] || fail "the hud drew $p4_at_p3 rows at preset 4 while configured at preset 3"
p2_at_p3=$(parse_hud "$p3_png" "$p2x" "$p2y" "$p2w" "$p2h" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud at the preset-2 rectangle while drawn at preset 3: parsed $p2_at_p3 rows (expected 0)"
[ "$p2_at_p3" -le 1 ] || fail "the hud drew $p2_at_p3 rows at preset 2 while configured at preset 3"
sed -i 's/^position = 3/position = 4/' "$cfg_file"
grep -E '^position' "$cfg_file" >&2 || true
sleep 2
ctl wait 30
p4_png=$(hud_shot matrix-p4)
p4_rows=$(parse_hud "$p4_png" "$p4x" "$p4y" "$p4w" "$p4h" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud at preset 4 (middle right): parsed $p4_rows rows (rect $p4x,$p4y ${p4w}x${p4h}, side $p4side), expected $m_want"
awk -v p="$p4_rows" -v e="$m_want" -v t="$hud_tol" 'BEGIN { d = p - e; if (d < 0) d = -d; exit !(d <= t) }' \
    || fail "the preset-4 fill parsed $p4_rows rows, expected $m_want (+-$hud_tol)"
p3_at_p4=$(parse_hud "$p4_png" "$p3x" "$p3y" "$p3w" "$p3h" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud at the preset-3 rectangle while drawn at preset 4: parsed $p3_at_p4 rows (expected 0)"
[ "$p3_at_p4" -le 1 ] || fail "the hud drew $p3_at_p4 rows at preset 3 while configured at preset 4"
p2_at_p4=$(parse_hud "$p4_png" "$p2x" "$p2y" "$p2w" "$p2h" "$hud_scale" "$hud_r" "$hud_g" "$hud_b")
echo "  hud at the preset-2 rectangle while drawn at preset 4: parsed $p2_at_p4 rows (expected 0)"
[ "$p2_at_p4" -le 1 ] || fail "the hud drew $p2_at_p4 rows at preset 2 while configured at preset 4"
# Back to the upstream default for the legs after this phase.
sed -i 's/^position = 4/position = 1/' "$cfg_file"
sleep 2
ctl wait 30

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

    echo "== engine subcommands: literal on/off, the kept boolean argument, the bare toggle =="
    # The worn stack's engine component as 1b/0b (empty when absent).
    engine_state() { chest_components | grep -o 'ironjetpacks:engine.:[01]b' | head -1 | grep -o '[01]b' || true; }
    # engine_form CHAT WANT REPLY: send it, then assert the reply, the
    # component and the fuel query's engine word.
    engine_form() {
        local line=$1 want=$2 word reply armed
        if [ "$want" = 1b ]; then word=on; else word=off; fi
        ctl chat "$line" >/dev/null
        ctl wait 3
        reply=$(messages | grep 'Iron Jetpacks: engine' | head -1 || true)
        echo "  $line -> ${reply:-none} (component $(engine_state))"
        [ -n "$reply" ] || fail "$line was refused by the command tree"
        [ "$(engine_state)" = "$want" ] \
            || fail "$line left the engine component at $(engine_state), not $want"
        ctl chat "/ironjetpacks fuel" >/dev/null
        ctl wait 3
        armed=$(messages | grep "FE, engine $word" | head -1 || true)
        [ -n "$armed" ] || fail "the query did not read engine $word after $line"
    }
    engine_form "/ironjetpacks engine on" 1b
    engine_form "/ironjetpacks engine off" 0b
    engine_form "/ironjetpacks engine true" 1b
    engine_form "/ironjetpacks engine false" 0b
    engine_form "/ironjetpacks engine" 1b
    engine_form "/ironjetpacks engine" 0b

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
# The measured peak (and so the fall after the key release) varies with the
# runner's tick/wall ratio - 12.8 to 20.6 blocks between runs - and a landing
# death clears the chest slot, failing the post-flight drain query
# (measured run 50446264230). Resistance changes only the damage the fall
# deals, never velocity or height (the hover family's shield, same reason).
ctl command "effect give @s minecraft:resistance 600 4" >/dev/null 2>&1 || true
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
    edge_y0=$(feet_y)
    ctl key space down >/dev/null
    # Bounded poll for the thrust edge: sampled client vy lags the
    # per-tick push target (iron steady sampled thrust is 0.24019 locally,
    # but on the slow hosted runner a single read at +0.4 s caught the
    # oscillation trough 0.1552 while the flight leg in the same run rose
    # 12.8084 and drained 5160 FE). Predicate: vy > 0.2 AND feet_y above
    # start+2.0 on some poll every 0.2 s starting 0.4 s after key-down, at
    # most 25 polls (~5 s + ctl latency). The y term is what keeps a dead
    # thrust failing: a held jump key rejumps on landing, and a vanilla
    # arc peaks at 1.25 blocks (the no-jetpack control's rise) with vy
    # through 0.2 in ~0.15 s, but it never sustains y > start+2.0, while
    # thrust rises through it within about a second (hosted flight leg:
    # +12.8084 in its 1 s window). The released-side vy and fuel-held/
    # spent asserts after this block are unchanged.
    vy_held=0
    edge_ok=0
    sleep 0.4
    for edge_poll in $(seq 1 25); do
        sleep 0.2
        vy_held=$(vel_y)
        edge_y=$(feet_y)
        echo "  input-edge poll $edge_poll vy=$vy_held y=$edge_y (start $edge_y0)" >&2
        if awk -v v="$vy_held" -v y="$edge_y" -v y0="$edge_y0" 'BEGIN { exit !(v > 0.2 && y > y0 + 2.0) }'; then
            edge_ok=1
            break
        fi
    done
    ctl key space up >/dev/null
    echo "  vy while the key was held: $vy_held (fuel $before_edge, polls $edge_poll/25, y $edge_y vs start $edge_y0)"
    [ "$edge_ok" = 1 ] || fail "no thrust while the jump key was held within 25 polls (vy=$vy_held y=$edge_y start=$edge_y0)"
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

    echo "== exhaust: thrust emits flame/smoke particles, idle emits none =="
    # Parsed routes, measured gates first (soundparticles gate log):
    # ctl state's cumulative per-type counts stayed 0 for flame/smoke
    # across server-send, forced-send and client-spawn attempts while
    # thrusting (ambient types count fine), and posed-camera/FP pixel
    # counts stayed 0 across framing attempts — emission observation
    # is blocked(hosted-integrated) at this pin (see the audit-close
    # note at the assert below). This leg asserts the idle differential
    # on the counts map (exactly zero) and the thrust y-guard, and
    # logs every emission metric. The engine-loop sound starts/stops
    # on the same flying edge in the client hook; under the harness's
    # NO_AUDIO env the sound channels count stays 0, so channels are
    # logged for the record only and carry no assert (pure-rule unit
    # tests cover the trigger).
    particle_counts() {
        ctl state | jq -r '[.particles.flame // .particles["minecraft:flame"] // 0, .particles.smoke // .particles["minecraft:smoke"] // 0, .sounds.channels // 0] | @tsv'
    }
    # Cumulative fall damage from the flight/input-edge legs can kill the
    # player before this leg (measured run 49582337168: death screen at
    # the idle frame, polls stuck at respawn height). Respawn if dead,
    # heal, and reset to the arena floor — the tiers leg's pattern.
    if awk -v h="$(health)" 'BEGIN { exit !(h <= 0) }'; then
        ctl respawn >/dev/null 2>&1 || true
        ctl wait 5 >/dev/null
    fi
    ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
    # A death before this leg also clears the worn stack (measured run
    # 50444108708: "fell from a high place", then the exhaust held jump with
    # no jetpack and only hopped). Re-assert the worn charged jetpack with
    # its engine on so the thrust poll below is deterministic.
    ctl command "item replace entity @s armor.chest with ironjetpacks:jetpack" >/dev/null
    ctl wait 2
    ctl chat "/ironjetpacks fuel 800000" >/dev/null
    ctl wait 3
    # The engine is set by its literal subcommand (the boolean argument takes
    # true/false only, the mod's parser reads on/off). The fresh stack starts
    # engine-off, so `engine on` is deterministic where a toggle is not.
    ctl chat "/ironjetpacks engine on" >/dev/null
    ctl wait 3
    echo "  exhaust stack: $(chest_stack)"
    chest_components | grep -q 'ironjetpacks:engine.:1b' \
        || fail "the exhaust setup could not turn the engine on: $(chest_stack)"
    ctl command "tp @s 0.5 100.5 0.5 0 0" >/dev/null
    ctl wait 5 >/dev/null
    echo "  exhaust setup: health $(health) at y=$(feet_y)"
    flame_pixels() { # PNG -> flame-orange pixel count (hotbar torch control)
        python3 - "$1" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
print(sum(1 for p in im.getdata() if p[0] > 200 and 90 <= p[1] <= 210 and p[2] < 110))
PY
    }
    exhaust_warm() { # PNG -> warm exhaust-sprite px in the framed region below the player
        python3 - "$1" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
px = im.load()
w, h = im.size
# The posed exhaust camera frames the player at the crosshair; the region
# below it is sky in the idle frame and the two nozzle columns in the
# thrust frame. It excludes the chat text and the hotbar HUD. A warm
# sprite is red-dominant (flame orange/yellow, smoke brown-grey edges).
# The screen-space crosshair sits at the region's centre and its vertical
# arm renders amber (measured run 50796661317: exactly 33 px at x 639-641,
# y 346-356, rgb (109,80,0), the same colour sampled at x=640). It is a
# fixed UI element, not an exhaust sprite, so a 21x41 box around it is
# excluded: the idle frame then counts 0 and the thrust frame 1825.
x0, x1, y0, y1 = 560, 740, 260, 480
n = 0
for y in range(y0, min(y1, h)):
    for x in range(x0, min(x1, w)):
        if 630 <= x <= 650 and 340 <= y <= 380:
            continue
        r, g, b = px[x, y]
        if r > 90 and r > b + 40 and g > 30:
            n += 1
print(n)
PY
    }
    exhaust_shot() { # TAG X Y Z -> "flame-orange warm" px counts (posed camera behind player)
        local tag=$1 x=$2 y=$3 z=$4
        local dir="$CLONE/ports/_shared/evidence/ironjetpacks/soundparticles"
        local png="$dir/exhaust-$tag.png"
        mkdir -p "$dir"
        ctl camera pose "$x" "$y" "$z" 0 -18 >/dev/null || fail "camera pose failed ($tag)"
        ctl wait 2 >/dev/null
        ctl screenshot "$png" >/dev/null || fail "exhaust screenshot failed ($tag)"
        echo "  exhaust screenshot ($tag): $png" >&2
        echo "$(flame_pixels "$png") $(exhaust_warm "$png")"
    }
    read -r exh_f0 exh_s0 exh_ch0 <<<"$(particle_counts)"
    sleep 1.2
    read -r exh_f1 exh_s1 exh_ch1 <<<"$(particle_counts)"
    echo "  particles idle: flame $exh_f0->$exh_f1 smoke $exh_s0->$exh_s1 (sound channels $exh_ch0->$exh_ch1)"
    [ "$exh_f0" = "$exh_f1" ] && [ "$exh_s0" = "$exh_s1" ] \
        || fail "particles emitted while idle (flame $exh_f0->$exh_f1, smoke $exh_s0->$exh_s1)"
    read -r exh_idle_px exh_idle_warm <<<"$(exhaust_shot idle "$(feet_x)" "$(awk -v y="$(feet_y)" 'BEGIN { print y + 2.6 }')" "$(awk -v z="$(feet_z)" 'BEGIN { print z - 5.0 }')")"
    ctl camera off >/dev/null 2>&1 || true
    echo "  exhaust idle frame: flame-orange px $exh_idle_px warm px $exh_idle_warm"
    exh_y0=$(feet_y)
    exh_thrust_px=0
    exh_thrust_warm=0
    exh_fd=0
    exh_sd=0
    exh_ch=$exh_ch1
    exh_f=$exh_f1
    exh_s=$exh_s1
    ctl key space down >/dev/null
    for exh_poll in $(seq 1 25); do
        sleep 0.2
        read -r exh_f exh_s exh_ch <<<"$(particle_counts)"
        exh_y=$(feet_y)
        echo "  exhaust poll $exh_poll flame=$exh_f smoke=$exh_s y=$exh_y (start $exh_y0) channels=$exh_ch" >&2
        if awk -v y="$exh_y" -v y0="$exh_y0" 'BEGIN { exit !(y > y0 + 2.0) }'; then
            read -r exh_thrust_px exh_thrust_warm <<<"$(exhaust_shot thrust "$(feet_x)" "$(awk -v y="$exh_y" 'BEGIN { print y + 3.4 }')" "$(awk -v z="$(feet_z)" 'BEGIN { print z - 5.0 }')")"
            ctl camera off >/dev/null 2>&1 || true
            break
        fi
    done
    ctl key space up >/dev/null
    ctl camera off >/dev/null 2>&1 || true
    exh_fd=$(awk -v a="$exh_f" -v b="$exh_f1" 'BEGIN { print a - b }')
    exh_sd=$(awk -v a="$exh_s" -v b="$exh_s1" 'BEGIN { print a - b }')
    echo "  exhaust while held: flame-orange px idle $exh_idle_px -> thrust $exh_thrust_px, warm px idle $exh_idle_warm -> thrust $exh_thrust_warm (made-map deltas flame +$exh_fd smoke +$exh_sd, polls $exh_poll/25, sound channels $exh_ch)"
    awk -v y="$exh_y" -v y0="$exh_y0" 'BEGIN { exit !(y > y0 + 2.0) }' \
        || fail "the exhaust leg never left the ground (y $exh_y vs start $exh_y0)"
    # Emission is proven on the framed visual route (read-open, run
    # 50746331152): the thrust frame shows the two nozzle columns as warm
    # sprites while the idle frame at the same camera has none. The
    # cumulative made-map counter does NOT see these client-spawned types
    # (flame/smoke deltas stay +0 while the frame shows them), so it stays
    # logged only - the counter is the limited instrument, not the
    # delivery. The idle frame is the control; SELFTEST=exhaust inverts the
    # thrust expectation so the counterfactual run must fail here.
    if [ "${SELFTEST:-0}" = "exhaust" ]; then
        [ "$exh_thrust_warm" -eq 0 ] \
            || fail "SELFTEST exhaust inversion: thrust frame shows $exh_thrust_warm warm px, expected 0 (selftest: must fail)"
    else
        [ "$exh_idle_warm" -eq 0 ] \
            || fail "the idle exhaust frame shows $exh_idle_warm warm px (expected none)"
        [ "$exh_thrust_warm" -gt 100 ] \
            || fail "the thrust exhaust frame shows only $exh_thrust_warm warm px (expected the two nozzle columns, > 100)"
    fi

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
            || selftest_fail "SELFTEST horizontal inversion: diamond vz_max $diah_vz vs iron forward vz_max $fwd_vz (expected at most the iron class; travelled $diah_dist vs $fwd_dist blocks)"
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
            || selftest_fail "SELFTEST tier-speed inversion: diamond rose $dia_rise blocks vs iron $iron_rise (expected at most the iron rise)"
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
    # The whole hover family drops from height several times; a death at any
    # landing clears the chest slot and fails every later leg (measured run
    # 50201717598: the hover-off control killed the player). Resistance does
    # not change velocity or height, only the damage the drops deal.
    ctl command "effect give @s minecraft:resistance 600 4" >/dev/null 2>&1 || true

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
            || selftest_fail "SELFTEST hover inversion: vy_median $hover_vmed, expected < -0.6 (slow hover fell $hover_fall blocks)"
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
    # The control drop is a real free fall: a lethal landing clears the
    # chest slot and kills every leg after it (measured run 50201717598:
    # health 0.0 after the control, keybind then read an empty chest).
    # Respawn if already dead (the exhaust setup's pattern), then heal
    # and shield the fall so it cannot kill.
    if awk -v h="$(health)" 'BEGIN { exit !(h <= 0) }'; then
        ctl respawn >/dev/null 2>&1 || true
        ctl wait 5 >/dev/null
    fi
    ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
    # The drop must be caught airborne: from y=110 the fall lasts about 0.8 s,
    # and on a loaded runner the ctl round trips before the first sample can
    # outlast it (measured run 50441910202: every sample was already on the
    # floor). Re-drop, bounded, until a sample sees the free fall; the
    # assertion below is unchanged.
    control_vmin=999
    for control_try in 1 2 3; do
        if awk -v h="$(health)" 'BEGIN { exit !(h <= 0) }'; then
            ctl respawn >/dev/null 2>&1 || true
            ctl wait 5 >/dev/null
        fi
        ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
        # Resistance so the longer drop cannot kill, and a drop-start check:
        # a dead player ignores the tp, and from y=110 the whole fall can be
        # over before the first sample on a loaded runner (measured run
        # 50468553524: all ten samples read the floor, three tries). The
        # free-fall assertion below is unchanged.
        ctl command "effect give @s minecraft:resistance 30 5" >/dev/null 2>&1 || true
        ctl command "tp @s 0.5 140 0.5" >/dev/null
        sleep 0.3
        drop_y=$(feet_y)
        echo "  hover-off drop (try $control_try): y $drop_y"
        awk -v y="$drop_y" 'BEGIN { exit !(y > 110) }' || continue
        read -r control_vmin control_vmed control_y0 control_y1 <<<"$(fall_sample hover-off 10)"
        control_fall=$(rise "$control_y0" "$control_y1")
        echo "  hover-off fall (try $control_try): vy_min $control_vmin, y $control_y0 -> $control_y1 (fell $control_fall)"
        if awk -v v="$control_vmin" 'BEGIN { exit !(v < -0.6) }'; then break; fi
    done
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
    thr_dpeak=0
    thr_guard=0
    thr_ok=0
    thr_y0=$(feet_y)
    thr_prev_y=$thr_y0
    thr_prev_ticks=$(ctl state | jq -r '.launch.ticks // .ticks // 0')
    thr_poll=0
    ctl key space down >/dev/null
    # Bounded poll window for the throttle peak (replaces the fixed 1 s
    # window + tick-wait extension): poll every 0.2 s from key-down, at
    # most 25 polls, key held throughout. Sampled vel_y can freeze at a
    # trough constant for a whole ascent (hosted ironproof: 0.08263 for
    # +98 ticks while y rose 16.1 blocks = 0.1643/tick displacement), so
    # the peak is tracked on two channels from the same state snapshot:
    # sampled vy, and position-derived vy (dy per elapsed ticks). Pass
    # at the first poll where either channel's peak is in the (0.1, 0.3)
    # band and neither channel has exceeded 0.3 — the band assert is
    # unchanged. Peaks count only after the y-rise guard (feet_y above
    # start+2.0, mirroring the input-edge poll: a vanilla rejump arc
    # peaks at 1.25 blocks) sets a fresh baseline, so arc transients
    # never enter either channel and a dead thrust exhausts the budget
    # and fails below.
    for thr_poll in $(seq 1 25); do
        sleep 0.2
        read -r thr_vy thr_y thr_ticks <<<"$(ctl state | jq -r '[.player.velocity[1], .player.position[1], (.launch.ticks // .ticks // 0)] | @tsv')"
        if [ "$thr_guard" = 0 ]; then
            if awk -v y="$thr_y" -v y0="$thr_y0" 'BEGIN { exit !(y > y0 + 2.0) }'; then
                thr_guard=1
                thr_prev_y=$thr_y
                thr_prev_ticks=$thr_ticks
                echo "  throttle-ascent poll $thr_poll vy=$thr_vy y=$thr_y ticks=$thr_ticks (y-guard set, baseline reset)" >&2
            else
                echo "  throttle-ascent poll $thr_poll vy=$thr_vy y=$thr_y ticks=$thr_ticks (pre-guard)" >&2
                thr_prev_y=$thr_y
                thr_prev_ticks=$thr_ticks
            fi
            continue
        fi
        thr_vmax=$(awk -v a="$thr_vmax" -v b="$thr_vy" 'BEGIN { print (b > a) ? b : a }')
        thr_derived=0
        if [ "$thr_ticks" -gt "$thr_prev_ticks" ] 2>/dev/null; then
            thr_derived=$(awk -v dy="$thr_y" -v py="$thr_prev_y" -v dt="$thr_ticks" -v pt="$thr_prev_ticks" 'BEGIN { print (dy - py) / (dt - pt) }')
            thr_dpeak=$(awk -v a="$thr_dpeak" -v b="$thr_derived" 'BEGIN { print (b > a) ? b : a }')
        fi
        echo "  throttle-ascent poll $thr_poll vy=$thr_vy y=$thr_y ticks=$thr_ticks derived=$thr_derived peak=$thr_vmax dpeak=$thr_dpeak" >&2
        thr_prev_y=$thr_y
        thr_prev_ticks=$thr_ticks
        if awk -v p="$thr_vmax" -v d="$thr_dpeak" 'BEGIN { exit !(((p > 0.1 && p < 0.3) || (d > 0.1 && d < 0.3)) && p <= 0.3 && d <= 0.3) }'; then
            thr_ok=1
            break
        fi
        if awk -v p="$thr_vmax" -v d="$thr_dpeak" 'BEGIN { exit !(p > 0.3 || d > 0.3) }'; then
            break
        fi
    done
    ctl key space up >/dev/null
    sleep 1.5
    echo "  throttle 0.6 ascent vy_max $thr_vmax derived_peak $thr_dpeak (steady-state expectation 0.246, full throttle 0.41, polls $thr_poll/25, y-guard $thr_guard)"
    [ "$thr_ok" = 1 ] \
        || fail "the ascent at throttle 0.6 peaked at vy $thr_vmax (derived $thr_dpeak, polls $thr_poll/25, y-guard $thr_guard), expected the throttled band (0.1, 0.3)"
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
    bar_marker=""
    if [ "${SELFTEST:-0}" = 1 ]; then
        bar_expect_assert=$((bar_want_before + 1))
        bar_marker=" (selftest, must fail)"
        echo "  SELFTEST=1: inverting the expected bar width to $bar_expect_assert"
    fi
    [ "$bar_parsed_before" = "$bar_expect_assert" ] \
        || fail "the item bar at $bar_fuel_before FE parsed ${bar_parsed_before} GUI px wide, expected $bar_expect_assert$bar_marker"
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

    echo "PASS: jetpack rose $thrust blocks with the engine on and a charged item tank; the disabled control (no jetpack) rose $plain; the fresh empty tank and the engine-off control rose $empty and $engine_off; the tank drained on the item to $fuel_after (stack horizon_energy $post_energy, matching the query), held at $released_one while the key was released, and an empty tank with the engine on rose only $empty_armed_rise; tiers: diamond rose $dia_rise vs iron $iron_rise in the same window, vy_max $dia_vymax vs $iron_vymax, drained $dia_delta vs $iron_delta FE, an unknown tier name and an unknown tier component were refused; hover fell $hover_fall blocks at vy_min $hover_vmin vs the hover-off control vy_min $control_vmin, key-enabled hover fell $key_fall at vy_min $key_vmin and sneak-descend vy_min $desc_vmin, throttle $thr_val gave ascent vy_max $thr_vmax (restored $thr_restored_val); horizontal: iron forward travelled $fwd_dist blocks (dx $fwd_dx dz $fwd_dz, vz_max $fwd_vz) vs the no-forward control $nf_dist (vz_max $nf_vz), iron sprint $spr_dist at sprintSpeed 1.1 (vz_max $spr_vz), diamond forward $diah_dist at speedSide 0.19 (vz_max $diah_vz), diamond sprint $dias_dist at sprintSpeed 1.8 (vz_max $dias_vz), hover+forward $hov_dist at vy_min $hov_vymin; the item bar parsed ${bar_parsed_before} GUI px at $bar_fuel_before FE and ${bar_parsed_after} GUI px at $bar_fuel_after FE after a $bar_delta FE drain (expected $bar_want_before -> $bar_want_after); hud (preset 0) parsed $hud_rows_half fill rows at 400000 FE (expected $hud_want_half) and $hud_rows_quarter at 100000 FE (expected $hud_want_quarter), 0 with [HUD] enable=false, the default preset parsed $hud_rows_pos1 rows, the stack switch off read 0 rows (component 0b) and back on $hud_rows_hudon rows (1b), the preset-2 placement with offsets (7,-5) parsed $m_rows rows (preset-0 rectangle $m0_rows), one frame after hud on the instant animation parsed $fast_rows rows while the default speed parsed $slow_rows, and the right-side presets parsed $p3_rows rows at preset 3 and $p4_rows at preset 4 (the other right-side rectangle $p4_at_p3/$p3_at_p4 rows, preset 2 $p2_at_p3/$p2_at_p4); unmodded control refused the jetpack id: $CONTROL_REFUSED; exhaust flame-orange px idle $exh_idle_px thrust $exh_thrust_px and warm exhaust px idle $exh_idle_warm thrust $exh_thrust_warm (made-map flame +$exh_fd smoke +$exh_sd, the counter misses client-spawned types); recipes: $craft_verdict; client config: defaults read back on/on, toggles-off read back '$cfg1' while thrust rose $cfg_rise and the tank drained to $cfg_fuel, restored on/on (loop start itself unobservable under NO_AUDIO)"
else
    fail "the counterfactual rose $thrust blocks without a jetpack: the flight check is not fail-capable"
fi
