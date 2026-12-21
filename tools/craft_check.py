#!/usr/bin/env python3
"""Craft proof for the per-tier recipes (gap 6), inside the e2e game.

Called by tools/e2e.sh after arena() with the control socket. Uses the
crafting-table harness grid (`ctl screen`: slots 100-108 row-major,
result 200; the dyenamics craft_check shape). Cases, cheapest honest set
per the brief:
  0. basic_coil from iron ingot + redstone + stick (static coil recipe);
  1. wood cell x5 (result stamped ironjetpacks:wood);
  2. wrong-tier control: wood thruster pattern with an IRON-stamped cell
     in the centre -> empty result (the ingredient predicate refuses it);
  3. wood thruster x2 + wood capacitor (3 more wood cells) + wood jetpack
     self-craft -> stamped wood; pattern ingredients consumed each craft;
  4. copper chain (5 copper cells, 2 thrusters, 1 capacitor) and the
     wood->copper upgrade (centre = the crafted wood jetpack) -> stamped
     copper;
  5. iron chain (5 iron cells with the advanced coil, 2 thrusters,
     1 capacitor) and the copper->iron upgrade -> iron tier (the iron
     result may elide jetpack_id == the item default, which resolves to
     iron; absent therefore also passes for the jetpack item only);
  6. wrong-centre control: iron upgrade pattern with a wood jetpack in
     the centre -> empty result;
  7. upgrade carry-over (gap 6a): a wood jetpack carrying fuel, engine
     on, hover on and throttle 0.6 as the centre of the wood->copper
     upgrade -> the taken copper jetpack carries the same state with
     the copper tier (fuel 12345, engine 1b, hover 1b, throttle 0.6);
  8. mod-metal chain (gap 6b, bronze): the harness supplier stand-in
     (`tools/e2e-supplier`, loaded by e2e.sh with --dev-mod, never
     shipped) supplies modern_industrialization:bronze_ingot in
     #c:ingots/bronze, so the bronze cell/thruster/capacitor chain and
     the copper->bronze upgrade craft -> stamped bronze, ingots
     consumed per craft.
  9-13. the remaining mod-metal chains (silver, steel, electrum, invar,
     platinum), same shape: the supplier declares each
     modern_industrialization:<metal>_ingot in #c:ingots/<metal>, the
     tier's cell/thruster/capacitor chain crafts (advanced coil, elite
     for platinum) and its upgrade from the previous tier crafts ->
     stamped <metal>, ingot counts consumed per craft.
SELFTEST=1 inverts case 3's tier expectation (expects copper on the wood
jetpack) so the run fails there with EXIT:1, and case 7's fuel
expectation (999) so that inversion names its observed value too.
Every other tier (stone/gold/diamond/emerald) is census-proven by
recipe_census.py only; the six mod-metal tiers (bronze, silver, steel,
electrum, invar, platinum) are crafted here through the supplier
stand-in, which declares the Modern Industrialization ingot and its
#c:ingots/<metal> membership for each of them.
"""
import json
import re
import subprocess
import sys
import time

SOCK, CTL, SELFTEST = sys.argv[1], sys.argv[2], (len(sys.argv) > 3 and sys.argv[3] == "1")
TX, TY, TZ = 3, 100, 0
GRID = [100, 101, 102, 103, 104, 105, 106, 107, 108]
RESULT = 200
TIER_RE = re.compile(r'ironjetpacks:jetpack_id[":= ]*"?\{?[^,}]*?(ironjetpacks:[a-z]+)')


def run(*args):
    out = subprocess.run([CTL, "--socket", SOCK, *args], text=True, capture_output=True)
    try:
        return json.loads(out.stdout)
    except json.JSONDecodeError:
        raise SystemExit(f"ctl {' '.join(args)} failed: {out.stdout}{out.stderr}")


def wait(ticks=3):
    run("wait", str(ticks))
    time.sleep(0.3)


def click(*args):
    run("click-slot", *args)
    wait(4)


def ensure_open():
    """The table screen (craft_size 3); re-interacts if a click closed it
    (measured flake: clicks landing before the container layout builds
    close the menu; longer settles + this check keep the fill honest)."""
    for _ in range(4):
        s = run("screen")
        if s.get("craft_size") == 3 and "slots" in s:
            return s
        run("interact", str(TX), str(TY), str(TZ))
        wait(10)
        time.sleep(1)
    raise SystemExit("crafting table never stayed open")


def slots():
    scr = run("screen")
    if "slots" not in scr:
        raise SystemExit(f"no menu open: {scr}")
    return scr["slots"]


def tier_of(stack):
    """The jetpack_id the stack carries, from its components text, or None."""
    text = json.dumps(stack)
    m = re.search(r'jetpack_id[^,}\]]*?(ironjetpacks:[a-z]+)', text)
    return m.group(1) if m else None


def count(item, tier=None):
    total = 0
    for s in slots():
        if s["slot"] in GRID or s["slot"] == RESULT:
            continue
        if s.get("item") == item and (tier is None or tier_of(s) == tier):
            total += int(s.get("count") or 0)
    return total


def find_slot(item, tier=None):
    for s in slots():
        if s["slot"] in GRID or s["slot"] == RESULT:
            continue
        if s.get("item") == item and (tier is None or tier_of(s) == tier):
            return s["slot"]
    raise SystemExit(f"no {item} (tier {tier}) in inventory; have "
                     f"{[(s.get('item'), s.get('count'), tier_of(s)) for s in slots() if s.get('item')]}")


def carried_stack():
    return run("screen").get("carried")


def place(item, tier, targets):
    """Right-place one unit into each target slot, re-picking-up whenever
    the carried stack runs out (measured: a 4-target place on a 2-stack
    silently skipped the last two cells), verifying each cell, then
    return any remainder to the inventory."""
    for t in targets:
        placed = False
        for _ in range(3):
            ensure_open()
            carried = carried_stack()
            carried_tier = tier_of(carried) if carried else None
            if not carried or carried.get("item") != item or (tier and carried_tier is not None and carried_tier != tier):
                try:
                    slot = find_slot(item, tier)
                except SystemExit:
                    print(f"place: no {item} (tier {tier}) left to pick up for slot {t}")
                    break
                click(str(slot))
                carried = carried_stack()
                if not carried or carried.get("item") != item:
                    continue
            click(str(t), "right")
            cell = [s for s in slots() if s["slot"] == t]
            if cell and cell[0].get("item") == item and (tier is None or tier_of(cell[0]) == tier):
                placed = True
                break
        if not placed:
            print(f"place: could not put {item} (tier {tier}) into slot {t}")
    ensure_open()
    carried = carried_stack()
    if carried:
        try:
            back = find_slot(item, tier)
        except SystemExit:
            inv = [s["slot"] for s in slots()
                   if s["slot"] not in GRID and s["slot"] != RESULT and not s.get("item") and s["slot"] < 100]
            back = inv[0] if inv else None
        if back is not None:
            click(str(back))


FAILURES = []


def fail(label, msg):
    FAILURES.append(f"{label}: {msg}")
    print(f"FAIL: {label}: {msg}")


def setup(gives, keep=False):
    """Fresh table + the given stacks; clears the inventory unless keep
    (chain continuity: crafted stacks stay for the next stage).
    gives: list of (item, count) or ('stamped', item, tier_id, count)."""
    try:
        run("close")
    except SystemExit:
        pass
    wait(3)
    run("command", f"setblock {TX} {TY} {TZ} minecraft:air")
    run("command", f"setblock {TX} {TY} {TZ} minecraft:crafting_table")
    run("command", f"tp @s {TX - 0.5} {TY} {TZ + 0.5}")
    wait(3)
    if not keep:
        run("command", "clear @s")
    for spec in gives:
        if spec[0] == "statejetpack":
            # A jetpack carrying upgrade state (case 7): tier, fuel,
            # engine on, hover on, throttle 0.6 as one SNBT give.
            _, tier = spec
            run("command",
                f'give @s ironjetpacks:jetpack[ironjetpacks:jetpack_id="{tier}",'
                f'ironjetpacks:engine=1b,ironjetpacks:hover=1b,'
                f'ironjetpacks:throttle=0.6d,'
                f'minecraft:custom_data={{horizon_energy:12345}}] 1')
        elif spec[0] == "stamped":
            _, item, tier, n = spec
            run("command", f'give @s {item}[ironjetpacks:jetpack_id="{tier}"] {n}')
        else:
            item, n = spec
            run("command", f"give @s {item} {n}")
    wait(5)
    run("interact", str(TX), str(TY), str(TZ))
    wait(10)
    time.sleep(1)
    ensure_open()


def result_stack():
    for s in slots():
        if s["slot"] == RESULT and s.get("item"):
            return s
    return None


def grid_empty():
    return all(not s.get("item") for s in slots() if s["slot"] in GRID)


def craft(label, pattern, key, want_item, want_tier, expect_empty=False):
    """Fill the 3x3 grid from `pattern` (chars -> key entries
    (item, tier|None)), assert the result, take it, assert the grid was
    consumed and the result stack left the result slot. Returns the
    taken stack's tier."""
    before = {v: count(v[0], v[1]) for v in set(key.values())}
    wait(2)
    by_char = {}
    for ch, v in key.items():
        by_char[ch] = v
    targets = {}
    for i, ch in enumerate("".join(pattern)):
        if ch != " ":
            targets.setdefault(key[ch], []).append(GRID[i])
    want_grid = {}
    for (item, tier), cells in targets.items():
        for c in cells:
            want_grid[c] = (item, tier)

    def grid_ok():
        have = {}
        for s in slots():
            if s["slot"] in GRID and s.get("item"):
                have[s["slot"]] = (s["item"], tier_of(s), int(s.get("count") or 1))
        want = {c: (i, t, 1) for c, (i, t) in want_grid.items()}
        return have == want, have

    for (item, tier), cells in targets.items():
        place(item, tier, cells)
    wait(5)
    ok, have = grid_ok()
    if not ok:
        # One retry: close (grid returns to inventory), reopen, refill.
        print(f"{label}: grid mismatch {have}, want {want_grid}; retrying once")
        try:
            run("close")
        except SystemExit:
            pass
        wait(5)
        ensure_open()
        for (item, tier), cells in targets.items():
            place(item, tier, cells)
        wait(5)
        ok, have = grid_ok()
        if not ok:
            fail(label, f"grid fill mismatch after retry: {have} != {want_grid}")
            try:
                run("close")
            except SystemExit:
                pass
            wait(3)
            return None
    got = result_stack()
    print(f"{label} result:", json.dumps(got))
    # Consumed: take the result (or not), then grid cells must be used up
    # only when a result was taken.
    if expect_empty:
        if got is not None:
            fail(label, f"expected empty result, got {json.dumps(got)}")
        # Closing the menu returns the grid contents to the inventory.
        try:
            run("close")
        except SystemExit:
            pass
        wait(3)
        return None
    if got is None:
        fail(label, "result slot is empty")
        return None
    if got.get("item") != want_item:
        fail(label, f"result item {got.get('item')} != {want_item}")
    got_tier = tier_of(got)
    effective = got_tier or ("ironjetpacks:iron" if want_item == "ironjetpacks:jetpack" else None)
    if effective != want_tier:
        fail(label, f"result jetpack_id {got_tier} (effective {effective}) != {want_tier}")
    # Shift-take sends the result straight to the inventory.
    click(str(RESULT), "shift")
    if result_stack() is not None:
        fail(label, "result slot still holds a stack after taking it")
    if not grid_empty():
        fail(label, "grid not consumed after taking the result")
    for (item, tier), n in before.items():
        used = len(targets.get((item, tier), []))
        now = count(item, tier)
        # The taken result may itself be counted when item==result item.
        if item == want_item and (tier is None or tier == got_tier):
            now -= int(got.get("count") or 1)
        if now != n - used:
            fail(label, f"{item} tier={tier}: inventory {n} -> {now}, expected {n - used} (grid used {used})")
    return got_tier


# --- case 0: basic coil (static recipe) -----------------------------------
setup([("minecraft:iron_ingot", 4), ("minecraft:redstone", 4), ("minecraft:stick", 2)])
craft("basic_coil",
      [" DR", "DSD", "RD "],
      {"D": ("minecraft:iron_ingot", None), "R": ("minecraft:redstone", None),
       "S": ("minecraft:stick", None)},
      "ironjetpacks:basic_coil", None)

# Wrong-tier control first: iron-stamped cell centre, wood thruster
# pattern -> empty (case 2, before the wood chain setup clears).
setup([("ironjetpacks:basic_coil", 3), ("minecraft:oak_planks", 4), ("minecraft:furnace", 1),
       ("stamped", "ironjetpacks:cell", "ironjetpacks:iron", 1)])
craft("wood_thruster_wrong_tier_cell",
      ["MCM", "CEC", "MFM"],
      {"M": ("minecraft:oak_planks", None), "C": ("ironjetpacks:basic_coil", None),
       "E": ("ironjetpacks:cell", "ironjetpacks:iron"), "F": ("minecraft:furnace", None)},
      "ironjetpacks:thruster", "ironjetpacks:wood", expect_empty=True)
print("wrong-tier cell control: empty result as expected")

# --- case 1+3: wood chain (continuous: crafted cells feed thrusters) -------
setup([("ironjetpacks:basic_coil", 16), ("minecraft:oak_planks", 32), ("minecraft:redstone", 16),
       ("minecraft:furnace", 2), ("ironjetpacks:strap", 2)])
WOOD = "ironjetpacks:wood"
for i in range(5):
    craft(f"wood_cell[{i}]",
          [" R ", "MCM", " R "],
          {"M": ("minecraft:oak_planks", None), "C": ("ironjetpacks:basic_coil", None),
           "R": ("minecraft:redstone", None)},
          "ironjetpacks:cell", WOOD)
for i in range(2):
    craft(f"wood_thruster[{i}]",
          ["MCM", "CEC", "MFM"],
          {"M": ("minecraft:oak_planks", None), "C": ("ironjetpacks:basic_coil", None),
           "E": ("ironjetpacks:cell", WOOD), "F": ("minecraft:furnace", None)},
          "ironjetpacks:thruster", WOOD)
craft("wood_capacitor",
      ["MEM", "MEM", "MEM"],
      {"M": ("minecraft:oak_planks", None), "E": ("ironjetpacks:cell", WOOD)},
      "ironjetpacks:capacitor", WOOD)
want = "ironjetpacks:copper" if SELFTEST else WOOD
if SELFTEST:
    print("SELFTEST=1: inverting the wood jetpack tier expectation to copper")
wood_seen = craft("wood_jetpack",
      ["MCM", "MSM", "T T"],
      {"M": ("minecraft:oak_planks", None), "C": ("ironjetpacks:capacitor", WOOD),
       "S": ("ironjetpacks:strap", None), "T": ("ironjetpacks:thruster", WOOD)},
      "ironjetpacks:jetpack", want)
if SELFTEST:
    # The hosted inverted-leg gate greps for this marker: the inverted
    # expectation was exercised; the run's exit code says whether it failed
    # as required (non-zero, accepted) or passed (an error in the gate).
    print(f"wood_jetpack: inverted expectation exercised (taken {wood_seen}, want {want}) (selftest, must fail)")

# --- case 4: copper chain + wood->copper upgrade ---------------------------
COPPER = "ironjetpacks:copper"
setup([("ironjetpacks:basic_coil", 16), ("minecraft:copper_ingot", 32), ("minecraft:redstone", 16),
       ("minecraft:furnace", 2)], keep=True)
for i in range(5):
    craft(f"copper_cell[{i}]",
          [" R ", "MCM", " R "],
          {"M": ("minecraft:copper_ingot", None), "C": ("ironjetpacks:basic_coil", None),
           "R": ("minecraft:redstone", None)},
          "ironjetpacks:cell", COPPER)
for i in range(2):
    craft(f"copper_thruster[{i}]",
          ["MCM", "CEC", "MFM"],
          {"M": ("minecraft:copper_ingot", None), "C": ("ironjetpacks:basic_coil", None),
           "E": ("ironjetpacks:cell", COPPER), "F": ("minecraft:furnace", None)},
          "ironjetpacks:thruster", COPPER)
craft("copper_capacitor",
      ["MEM", "MEM", "MEM"],
      {"M": ("minecraft:copper_ingot", None), "E": ("ironjetpacks:cell", COPPER)},
      "ironjetpacks:capacitor", COPPER)
craft("copper_jetpack_upgrade",
      ["MCM", "MJM", "T T"],
      {"M": ("minecraft:copper_ingot", None), "C": ("ironjetpacks:capacitor", COPPER),
       "J": ("ironjetpacks:jetpack", WOOD), "T": ("ironjetpacks:thruster", COPPER)},
      "ironjetpacks:jetpack", COPPER)

# --- case 5: iron chain + copper->iron upgrade -----------------------------
IRON = "ironjetpacks:iron"
setup([("ironjetpacks:advanced_coil", 16), ("minecraft:iron_ingot", 48), ("minecraft:redstone", 16),
       ("minecraft:furnace", 2)], keep=True)
for i in range(5):
    craft(f"iron_cell[{i}]",
          [" R ", "MCM", " R "],
          {"M": ("minecraft:iron_ingot", None), "C": ("ironjetpacks:advanced_coil", None),
           "R": ("minecraft:redstone", None)},
          "ironjetpacks:cell", IRON)
for i in range(2):
    craft(f"iron_thruster[{i}]",
          ["MCM", "CEC", "MFM"],
          {"M": ("minecraft:iron_ingot", None), "C": ("ironjetpacks:advanced_coil", None),
           "E": ("ironjetpacks:cell", IRON), "F": ("minecraft:furnace", None)},
          "ironjetpacks:thruster", IRON)
craft("iron_capacitor",
      ["MEM", "MEM", "MEM"],
      {"M": ("minecraft:iron_ingot", None), "E": ("ironjetpacks:cell", IRON)},
      "ironjetpacks:capacitor", IRON)
craft("iron_jetpack_upgrade",
      ["MCM", "MJM", "T T"],
      {"M": ("minecraft:iron_ingot", None), "C": ("ironjetpacks:capacitor", IRON),
       "J": ("ironjetpacks:jetpack", COPPER), "T": ("ironjetpacks:thruster", IRON)},
      "ironjetpacks:jetpack", IRON)
# --- case 6: wrong centre (wood jetpack into the iron upgrade) -------------
setup([("stamped", "ironjetpacks:capacitor", IRON, 1), ("stamped", "ironjetpacks:thruster", IRON, 2),
       ("minecraft:iron_ingot", 4), ("stamped", "ironjetpacks:jetpack", WOOD, 1)])
craft("iron_upgrade_wrong_centre",
      ["MCM", "MJM", "T T"],
      {"M": ("minecraft:iron_ingot", None), "C": ("ironjetpacks:capacitor", IRON),
       "J": ("ironjetpacks:jetpack", WOOD), "T": ("ironjetpacks:thruster", IRON)},
      "ironjetpacks:jetpack", IRON, expect_empty=True)
print("wrong-centre control: empty result as expected")

# --- case 7: upgrade carry-over (gap 6a) -----------------------------------
setup([("minecraft:copper_ingot", 4), ("stamped", "ironjetpacks:capacitor", COPPER, 1),
       ("stamped", "ironjetpacks:thruster", COPPER, 2), ("statejetpack", WOOD)])
craft("copper_upgrade_carry",
      ["MCM", "MJM", "T T"],
      {"M": ("minecraft:copper_ingot", None), "C": ("ironjetpacks:capacitor", COPPER),
       "J": ("ironjetpacks:jetpack", WOOD), "T": ("ironjetpacks:thruster", COPPER)},
      "ironjetpacks:jetpack", COPPER)
wait(10)
carry_slot = find_slot("ironjetpacks:jetpack", COPPER)
taken = [s for s in slots() if s["slot"] == carry_slot][0]
print("copper_upgrade_carry taken stack:", json.dumps(taken))
text = json.dumps(taken)
m = re.search(r'horizon_energy\D{0,4}(\d+)', text)
fuel_seen = int(m.group(1)) if m else None
want_fuel = 999 if SELFTEST else 12345
if fuel_seen != want_fuel:
    fail("copper_upgrade_carry_state",
         f"horizon_energy {fuel_seen} != {want_fuel} on the taken copper jetpack"
         + (" (selftest, must fail)" if SELFTEST else ""))
m = re.search(r'engine\D{0,4}([01])b', text)
if not m or m.group(1) != "1":
    fail("copper_upgrade_carry_state", f"engine component not 1b on the taken stack: {text}")
m = re.search(r'hover\D{0,4}([01])b', text)
if not m or m.group(1) != "1":
    fail("copper_upgrade_carry_state", f"hover component not 1b on the taken stack: {text}")
m = re.search(r'throttle\D{0,6}([0-9]*\.?[0-9]+)', text)
if not m or abs(float(m.group(1)) - 0.6) > 0.01:
    fail("copper_upgrade_carry_state", f"throttle not ~0.6 on the taken stack: {text}")
print(f"copper_upgrade_carry: taken stack carries horizon_energy {fuel_seen}, "
      "engine 1b, hover 1b, throttle ~0.6 at tier copper")

# --- case 8: mod-metal supplier chain (gap 6b, bronze) ---------------------
# The harness supplier stand-in supplies modern_industrialization:bronze_ingot
# in #c:ingots/bronze (the MI port's own declaration), so the bronze tier's
# tag-keyed recipes craft like the wood/copper/iron chains above.
BRONZE = "ironjetpacks:bronze"
setup([("ironjetpacks:advanced_coil", 16), ("modern_industrialization:bronze_ingot", 32),
       ("minecraft:redstone", 16), ("minecraft:furnace", 2),
       ("stamped", "ironjetpacks:jetpack", COPPER, 1)])
for i in range(5):
    craft(f"bronze_cell[{i}]",
          [" R ", "MCM", " R "],
          {"M": ("modern_industrialization:bronze_ingot", None),
           "C": ("ironjetpacks:advanced_coil", None), "R": ("minecraft:redstone", None)},
          "ironjetpacks:cell", BRONZE)
for i in range(2):
    craft(f"bronze_thruster[{i}]",
          ["MCM", "CEC", "MFM"],
          {"M": ("modern_industrialization:bronze_ingot", None),
           "C": ("ironjetpacks:advanced_coil", None),
           "E": ("ironjetpacks:cell", BRONZE), "F": ("minecraft:furnace", None)},
          "ironjetpacks:thruster", BRONZE)
craft("bronze_capacitor",
      ["MEM", "MEM", "MEM"],
      {"M": ("modern_industrialization:bronze_ingot", None), "E": ("ironjetpacks:cell", BRONZE)},
      "ironjetpacks:capacitor", BRONZE)
craft("bronze_jetpack_upgrade",
      ["MCM", "MJM", "T T"],
      {"M": ("modern_industrialization:bronze_ingot", None),
       "C": ("ironjetpacks:capacitor", BRONZE),
       "J": ("ironjetpacks:jetpack", COPPER), "T": ("ironjetpacks:thruster", BRONZE)},
      "ironjetpacks:jetpack", BRONZE)

# --- cases 9-13: the remaining mod-metal supplier chains -------------------
# Same shape as the bronze case: the supplier stand-in supplies the MI ingot in
# #c:ingots/<metal>, so the tier's cell/thruster/capacitor chain and its
# upgrade from the previous tier craft. `craft` asserts the result slot's
# parsed jetpack_id and the per-ingredient consumption on every craft.
def mod_metal_chain(metal, tier_id, prev_tier, coil):
    ingot = f"modern_industrialization:{metal}_ingot"
    setup([(coil, 16), (ingot, 32), ("minecraft:redstone", 16),
           ("minecraft:furnace", 2), ("stamped", "ironjetpacks:jetpack", prev_tier, 1)])
    for i in range(5):
        craft(f"{metal}_cell[{i}]",
              [" R ", "MCM", " R "],
              {"M": (ingot, None), "C": (coil, None), "R": ("minecraft:redstone", None)},
              "ironjetpacks:cell", tier_id)
    for i in range(2):
        craft(f"{metal}_thruster[{i}]",
              ["MCM", "CEC", "MFM"],
              {"M": (ingot, None), "C": (coil, None),
               "E": ("ironjetpacks:cell", tier_id), "F": ("minecraft:furnace", None)},
              "ironjetpacks:thruster", tier_id)
    craft(f"{metal}_capacitor",
          ["MEM", "MEM", "MEM"],
          {"M": (ingot, None), "E": ("ironjetpacks:cell", tier_id)},
          "ironjetpacks:capacitor", tier_id)
    craft(f"{metal}_jetpack_upgrade",
          ["MCM", "MJM", "T T"],
          {"M": (ingot, None), "C": ("ironjetpacks:capacitor", tier_id),
           "J": ("ironjetpacks:jetpack", prev_tier), "T": ("ironjetpacks:thruster", tier_id)},
          "ironjetpacks:jetpack", tier_id)

mod_metal_chain("silver", "ironjetpacks:silver", COPPER, "ironjetpacks:advanced_coil")
# The tier-2 predecessor for the tier-3 upgrades is silver, not iron: iron is
# the jetpack item's default tier, so the pin elides its component and the
# harness's tier_of cannot address it (craft() compensates for results only).
# The pin's recipe predicate has item-default fallback, so a plain iron
# jetpack would match in game; the harness just cannot name it.
mod_metal_chain("steel", "ironjetpacks:steel", "ironjetpacks:silver", "ironjetpacks:advanced_coil")
mod_metal_chain("electrum", "ironjetpacks:electrum", "ironjetpacks:silver", "ironjetpacks:advanced_coil")
mod_metal_chain("invar", "ironjetpacks:invar", "ironjetpacks:silver", "ironjetpacks:advanced_coil")
mod_metal_chain("platinum", "ironjetpacks:platinum", "ironjetpacks:gold", "ironjetpacks:elite_coil")

try:
    run("close")
except SystemExit:
    pass

if FAILURES:
    print("CRAFT FAILURES:")
    for f in FAILURES:
        print(" ", f)
    sys.exit(1)
print("CRAFT OK: basic_coil, wood chain + self jetpack, copper upgrade, iron upgrade, "
      "bronze chain + upgrade, silver/steel/electrum/invar/platinum chains + upgrades "
      "(supplier stand-in); "
      "wrong-tier cell and wrong centre crafted nothing; ingredients consumed per craft; "
      "upgrade carry-over landed fuel/engine/hover/throttle on the copper jetpack")
