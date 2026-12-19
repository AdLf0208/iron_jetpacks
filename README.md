# Iron Jetpacks for Horizon

A clean-room Rust port of **Iron Jetpacks 8.0.11** (`BlakeBr0/IronJetpacks`,
MIT) for Horizon (Minecraft 26.3). One `ironjetpacks:jetpack` chest item whose
`ironjetpacks:jetpack_id` component selects among the fourteen upstream tiers;
wear it, switch its engine on and hold jump to fly, with vertical thrust,
WASD horizontal flight, hover and a throttle.

**Version 0.2.13 - the flat SDK package (mod API 0.2).** One `.hmod` carries
the code (`src/`) and the content (`assets/`, `data/`). The retired `.hnmod`
container and its mixin plan are not part of this package; the history is in
`notes.md`.

**LOCAL-ONLY** until the maintainer approves publishing (ARCHITECTURE.md §8).

## Features

- **Flight:** vertical thrust with the tier's `speedVert`/`accelVert`, water
  cap, throttle and sprint multipliers, hover (ascend/descend/slow), and
  horizontal WASD flight at `speedSide`/`sprintSpeed` with the crouch half.
  Thrusting ticks zero the fall distance. The tank drains per thrust tick
  (`usage`, × `sprintFuel` while sprinting) and the emptying tick does not
  thrust.
- **Tank and engine:** an item-backed FE tank in the stack's own
  `minecraft:custom_data` (`horizon_energy`) exposed as an item energy
  capability; `ironjetpacks:engine`, `hover`, `throttle` and `jetpack_id`
  components; creative players and the creative tier burn nothing.
- **Readouts:** the item bar under the drawn stack, and the HUD overlay - the
  energy bar plus fuel/throttle/engine/hover lines, at six configurable
  positions, with a slide animation and a per-stack HUD switch.
- **Commands:** `/ironjetpacks fuel [amount]` (op), `engine [on|off]`,
  `hover [on|off]`, `throttle [up|down]`, `tier [name]`, `hud [on|off]`,
  `config`.
- **Keybinds:** hover (`H`), throttle `,`/`.`, HUD (unbound by default).
- **Content:** the jetpack, nine component items (strap, four coils, cell,
  thruster, capacitor), the 57 upstream-shaped recipes (13 tiers ×
  cell/thruster/capacitor, the wood self-craft, 12 upgrades, strap, four
  coils) with their `c:` tags, the creative tab, models, textures, lang, the
  worn equipment asset and the HUD texture.

## Layout

```
horizon-mod.toml           the only manifest: id, version, api 0.2, [native] pin
Cargo.toml                 one crate; the only dependency is horizon-mod-api
src/lib.rs                 the one #[mod_api::horizon_mod] impl Hooks
src/runtime.rs             pure rules: flight, tiers, commands, bar, HUD, config (78 tests)
assets/ironjetpacks/       item definitions, models, textures, lang, equipment, HUD
data/ironjetpacks/         item behaviour, recipes, tags, creative tab
tools/e2e.sh               fail-capable in-game check (ctl-driven)
tools/craft_check.py       the recipe-crafting phase driven by e2e.sh
tools/e2e-guestflight.sh    the two-client guest harness
ironjetpacks.hmod          the delivered package
notes.md                   semantics, verification, deviations, gaps
```

## Commands

```sh
# pure runtime + glue tests
cargo test
cargo clippy --all-targets -- -D warnings
cargo fmt --check                      # not --all: .horizon/sdk is not ours

# package (no Cargo.lock: it would be packed and change the hash)
rm -f Cargo.lock
cargo horizon-mod build                # -> target/horizon-mod/ironjetpacks.hmod
cp target/horizon-mod/ironjetpacks.hmod ./ironjetpacks.hmod
cargo horizon-mod check ironjetpacks.hmod
cargo horizon-mod fits ironjetpacks.hmod --build 7ec3f5b46c2cd06bff377e8080bffef3e7edff19
```

`cargo horizon-mod` fetches the pinned SDK into `.horizon/sdk/` (gitignored,
never packed). The game binary that runs the mod is built by the launcher
(`horizon-launcher native-build`), and `tools/e2e.sh` takes that binary as
`GAME=`; the hosted pipeline in the author repo builds and runs both.
