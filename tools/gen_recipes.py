#!/usr/bin/env python3
"""Generate the ironjetpacks recipe set + c: tag files (gap 6).

The table and shapes are tools/recipe_census.py's (upstream 26.1
DynamicRecipeManager / ModJetpacks / static recipe files, cited there);
this script only writes the JSON the census asserts. Run it, then
`recipe_census.py` must pass. Deterministic output (fixed key order via
constructed dicts, indent 2, trailing newline).
"""
import json
from pathlib import Path

PORT = Path(__file__).resolve().parent.parent
RECIPES = PORT / "data/ironjetpacks/recipe"
TAGS = PORT / "data/c/tags/item"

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


def write(path, obj):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(obj, indent=2) + "\n")


def shaped(name, pattern, key, res, category="misc"):
    write(RECIPES / f"{name}.json", {
        "type": "minecraft:crafting_shaped",
        "category": category,
        "key": key,
        "pattern": pattern,
        "result": res,
    })


# Replace the whole shipped set so no stale file survives.
for old in RECIPES.glob("*.json"):
    old.unlink()

for tier, (num, material, coil) in TIERS.items():
    shaped(f"{tier}_cell", [" R ", "MCM", " R "],
           {"M": material, "C": f"ironjetpacks:{coil}", "R": "minecraft:redstone"},
           result("cell", tier))
    shaped(f"{tier}_thruster", ["MCM", "CEC", "MFM"],
           {"M": material, "C": f"ironjetpacks:{coil}", "E": stamped("cell", tier), "F": "minecraft:furnace"},
           result("thruster", tier))
    shaped(f"{tier}_capacitor", ["MEM", "MEM", "MEM"],
           {"M": material, "E": stamped("cell", tier)},
           result("capacitor", tier))
    if num == LOWEST:
        shaped(f"{tier}_jetpack", ["MCM", "MSM", "T T"],
               {"M": material, "C": stamped("capacitor", tier),
                "S": "ironjetpacks:strap", "T": stamped("thruster", tier)},
               result("jetpack", tier), category="equipment")
    else:
        preds = sorted(n for n, (pn, _, _) in TIERS.items() if pn == num - 1)
        centre = {"type": "neoforge:compound",
                  "children": [stamped("jetpack", p) for p in preds]}
        shaped(f"{tier}_jetpack", ["MCM", "MJM", "T T"],
               {"M": material, "C": stamped("capacitor", tier),
                "J": centre, "T": stamped("thruster", tier)},
               result("jetpack", tier), category="equipment")

shaped("strap", [" I ", "LLL", " I "],
       {"I": "minecraft:iron_nugget", "L": "minecraft:leather"},
       {"count": 1, "id": "ironjetpacks:strap"}, category="equipment")
for coil, metal in COIL_METAL.items():
    shaped(coil, [" DR", "DSD", "RD "],
           {"D": metal, "R": "minecraft:redstone", "S": "minecraft:stick"},
           {"count": 1, "id": f"ironjetpacks:{coil}"})

for tag, values in TAG_VALUES.items():
    write(TAGS / f"{tag}.json", {"values": values})

print(f"wrote {len(list(RECIPES.glob('*.json')))} recipes and {len(TAG_VALUES)} tag files")
