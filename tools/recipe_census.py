#!/usr/bin/env python3
"""Recipe census for the ironjetpacks port (gap 6).

Asserts the shipped recipe set in data/ironjetpacks/recipe/ is exactly the
upstream set re-derived from BlakeBr0/IronJetpacks branch 26.1
(9afa24ab9e26da3648cb5484ce2b2bd02b374c01):
- DynamicRecipeManager.java:63-254 generates, per craftable tier, cell /
  thruster / capacitor shaped recipes (results stamped with that tier's
  ironjetpacks:jetpack_id, JetpackUtils.java:116-124), ingredient cells /
  thrusters / capacitors requiring the same tier stamp
  (DataComponentIngredient), the lowest tier's self jetpack recipe, and an
  upgrade recipe per other tier whose centre accepts any jetpack of the
  previous numeric tier (JetpackTierIngredient.java test(): tier == n-1).
- ModJetpacks.java:10-24 gives (numeric tier, crafting material) per tier;
  creative's material is "null" so it has no recipes.
- JetpackRegistry.java getCoilForTier: tiers list [0,1,2,3,4,5], index/6
  quartiles -> basic(0,1) advanced(2,3) elite(4) ultimate(5).
- Static strap + four coil recipes (data/ironjetpacks/recipe/*.json upstream).

Exit 0 iff the census matches exactly; prints every mismatch.
"""
import json
import sys
from pathlib import Path

PORT = Path(__file__).resolve().parent.parent
RECIPES = PORT / "data/ironjetpacks/recipe"
TAGS = PORT / "data/c/tags/item"

# name -> (numeric tier, material ingredient, coil item). Upstream
# ModJetpacks.java:10-24; c: tags resolve to the shipped tag files.
TIERS = {
    "wood": (0, "#minecraft:planks", "basic_coil"),
    "stone": (1, "#c:stones", "basic_coil"),
    "copper": (1, "minecraft:copper_ingot", "basic_coil"),
    "iron": (2, "#c:ingots/iron", "advanced_coil"),
    "bronze": (2, "#c:ingots/bronze", "advanced_coil"),
    "silver": (2, "#c:ingots/silver", "advanced_coil"),
    "gold": (3, "#c:ingots/gold", "advanced_coil"),
    "steel": (3, "#c:ingots/steel", "advanced_coil"),
    "electrum": (3, "#c:ingots/electrum", "advanced_coil"),
    "invar": (3, "#c:ingots/invar", "advanced_coil"),
    "diamond": (4, "#c:gems/diamond", "elite_coil"),
    "platinum": (4, "#c:ingots/platinum", "elite_coil"),
    "emerald": (5, "#c:gems/emerald", "ultimate_coil"),
}
LOWEST = min(t for t, _, _ in TIERS.values())
COIL_METAL = {
    "basic_coil": "minecraft:iron_ingot",
    "advanced_coil": "minecraft:gold_ingot",
    "elite_coil": "minecraft:diamond",
    "ultimate_coil": "minecraft:emerald",
}
# Upstream c: tag members shipped in data/c/tags/item/ (vanilla members).
TAG_VALUES = {
    "stones": ["minecraft:cobblestone", "minecraft:cobbled_deepslate", "minecraft:blackstone"],
    "ingots/iron": ["minecraft:iron_ingot"],
    "ingots/gold": ["minecraft:gold_ingot"],
    "ingots/bronze": [],
    "ingots/silver": [],
    "ingots/steel": [],
    "ingots/electrum": [],
    "ingots/invar": [],
    "ingots/platinum": [],
    "gems/diamond": ["minecraft:diamond"],
    "gems/emerald": ["minecraft:emerald"],
}

problems = []


def check(cond, msg):
    if not cond:
        problems.append(msg)


def stamped(item, tier):
    return {
        "type": "neoforge:components",
        "items": f"ironjetpacks:{item}",
        "components": {"ironjetpacks:jetpack_id": f"ironjetpacks:{tier}"},
    }


def result(item, tier):
    return {
        "count": 1,
        "id": f"ironjetpacks:{item}",
        "components": {"ironjetpacks:jetpack_id": f"ironjetpacks:{tier}"},
    }


def load(name):
    path = RECIPES / f"{name}.json"
    if not path.exists():
        problems.append(f"missing recipe {name}.json")
        return None
    return json.loads(path.read_text())


def shaped(name, pattern, key, res, category="misc"):
    r = load(name)
    if r is None:
        return
    check(r.get("type") == "minecraft:crafting_shaped", f"{name}: type {r.get('type')}")
    check(r.get("category") == category, f"{name}: category {r.get('category')} != {category}")
    check(r.get("pattern") == pattern, f"{name}: pattern {r.get('pattern')} != {pattern}")
    check(r.get("key") == key, f"{name}: key {r.get('key')} != {key}")
    check(r.get("result") == res, f"{name}: result {r.get('result')} != {res}")


for tier, (num, material, coil) in TIERS.items():
    shaped(
        f"{tier}_cell",
        [" R ", "MCM", " R "],
        {"M": material, "C": f"ironjetpacks:{coil}", "R": "minecraft:redstone"},
        result("cell", tier),
    )
    shaped(
        f"{tier}_thruster",
        ["MCM", "CEC", "MFM"],
        {
            "M": material,
            "C": f"ironjetpacks:{coil}",
            "E": stamped("cell", tier),
            "F": "minecraft:furnace",
        },
        result("thruster", tier),
    )
    shaped(
        f"{tier}_capacitor",
        ["MEM", "MEM", "MEM"],
        {"M": material, "E": stamped("cell", tier)},
        result("capacitor", tier),
    )
    if num == LOWEST:
        shaped(
            f"{tier}_jetpack",
            ["MCM", "MSM", "T T"],
            {
                "M": material,
                "C": stamped("capacitor", tier),
                "S": "ironjetpacks:strap",
                "T": stamped("thruster", tier),
            },
            result("jetpack", tier),
            category="equipment",
        )
    else:
        preds = sorted(n for n, (pn, _, _) in TIERS.items() if pn == num - 1)
        centre = {
            "type": "neoforge:compound",
            "children": [stamped("jetpack", p) for p in preds],
        }
        shaped(
            f"{tier}_jetpack",
            ["MCM", "MJM", "T T"],
            {
                "M": material,
                "C": stamped("capacitor", tier),
                "J": centre,
                "T": stamped("thruster", tier),
            },
            result("jetpack", tier),
            category="equipment",
        )

# Static recipes (upstream data files; tags resolved to vanilla members,
# the port's pre-existing convention).
shaped(
    "strap",
    [" I ", "LLL", " I "],
    {"I": "minecraft:iron_nugget", "L": "minecraft:leather"},
    {"count": 1, "id": "ironjetpacks:strap"},
    category="equipment",
)
for coil, metal in COIL_METAL.items():
    shaped(
        coil,
        [" DR", "DSD", "RD "],
        {"D": metal, "R": "minecraft:redstone", "S": "minecraft:stick"},
        {"count": 1, "id": f"ironjetpacks:{coil}"},
    )

# Nothing else may ship (in particular no creative-tier recipe and no
# flattened iron self-jetpack under the old name).
expected = {"strap", *COIL_METAL}
for tier in TIERS:
    expected |= {f"{tier}_cell", f"{tier}_thruster", f"{tier}_capacitor", f"{tier}_jetpack"}
actual = {p.stem for p in RECIPES.glob("*.json")}
check(actual == expected, f"recipe file set differs: extra={sorted(actual - expected)} missing={sorted(expected - actual)}")
check("creative_cell" not in actual and "creative_jetpack" not in actual, "creative tier must have no recipes")

for tag, values in TAG_VALUES.items():
    path = TAGS / f"{tag}.json"
    if not path.exists():
        problems.append(f"missing tag file c:{tag}")
        continue
    got = json.loads(path.read_text()).get("values")
    check(got == values, f"tag c:{tag} values {got} != {values}")

if problems:
    print(f"RECIPE CENSUS FAIL ({len(problems)} problem(s)):")
    for p in problems:
        print(f"  - {p}")
    sys.exit(1)
print(f"RECIPE CENSUS OK: {len(actual)} recipes "
      f"(13 tiers x cell/thruster/capacitor + wood self + 12 upgrades + strap + 4 coils), "
      f"{len(TAG_VALUES)} c: tag files")
