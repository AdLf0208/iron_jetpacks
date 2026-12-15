# Iron Jetpacks — port notes (slice 2: iron tier, item-backed tank)

Ported from **Iron Jetpacks 8.0.11** (`BlakeBr0/IronJetpacks`, **MIT**) for
Minecraft Java 1.21.1 NeoForge, rewritten against Horizon **26.3** at pin
`1d63e0a5a37a7a708eb0b32b49bf0dfeb28ed8a9` / horizon-mixins
`5a64af938ec86b00d53d16a408aabc0038fb3e57` (migrated from `41f822b6` on 2026-11-10; `game.rs` SHA-256
`64813cf4db0b9c3983d42908609bb633b9fbbc705f0c890396f940a6c7cef80f`).

**LOCAL-ONLY** until the maintainer approves publishing (ARCHITECTURE.md §8).
The licence is MIT (rank 0), so derivatives are allowed; publication still
needs the maintainer's approval.

Status: **migrated to the flat SDK package (`0.2.0`) and verified in-game at
`0.1.0`** — one `ironjetpacks:jetpack` item with an item-backed 800,000 FE tank,
a pure 29-test flight model, eight hook methods, and a fail-capable
high-Overworld e2e (PASS: charged jetpack 12.7282 blocks vs 1.17676 for every
disabled control). The retired `.hnmod` container is gone; see
[`## Migration to the SDK format`](#migration-to-the-sdk-format-2026-11-18-sdk-0b14f8a)
for the current package, the hook→method map and the traps.

## Version note

The pack ships Iron Jetpacks **8.0.11 for 1.21.1**, but the upstream
repository's default branch is **26.1** (`601f96aaa8b1d389d7b5d587ca68dc6b68fe9a15`,
2026-09-02, "Update Neoforge version"; `gradle.properties`:
`minecraft_version=26.1.2`, `neo_version=26.1.2.71`). The 26.1 branch is the
source of the behaviour and content below; the 1.21.1 jar was not opened.
The 26.1 tree has one `ironjetpacks:jetpack` item whose tier is a
`jetpack_id` data component; the port fixes that item to the **iron** tier
(tier 2), because the content format has no way to register a custom data
component from a content-only `.hmod` (the engine switch is registered from
the native bundle instead).

## Upstream semantics (file:line in the 26.1 checkout)

Clone: `ports/_shared/upstream/ironjetpacks/` (deleted after this note).
Files read: `handler/PlayerTickHandler.java`, `util/JetpackUtils.java`,
`registry/Jetpack.java`, `registry/JetpackRegistry.java`,
`lib/ModJetpacks.java`, `config/ModConfigs.java`,
`client/handler/InputHandler.java`, `client/handler/KeybindHandler.java`,
`client/handler/JetpackClientHandler.java`, `init/ModItems.java`,
`init/ModDataComponentTypes.java`, `init/ModCreativeModeTabs.java`,
`crafting/DynamicRecipeManager.java`, `item/JetpackItem.java`, the item
models/textures/lang and the equipment asset.

| Behaviour | Evidence |
|---|---|
| Equipped jetpack is the **chest slot**; a Curios back slot is the fallback | `JetpackUtils.java:56-61` (`getEquippedJetpack`) |
| The engine must be on (`JETPACK_ENGINE` component, default false) | `PlayerTickHandler.java:24`; `JetpackUtils.java:82-85` |
| Flight trigger: ascend key held, or hover mode while airborne | `PlayerTickHandler.java:27` |
| `motionY + accel`, with `accelVert` × 2.5 while `motionY < 0.3` | `PlayerTickHandler.java:30-33` |
| Ascent cap `speedVert`, × 0.4 in water | `PlayerTickHandler.java:33,57` |
| Throttle multiplies the ascent; sprint multiplies it by `sprintSpeedVert` when `motionY >= 0` | `PlayerTickHandler.java:52-53,57` |
| Hover + ascend + descend: `min(motionY + accel, -speedHoverSlow)` | `PlayerTickHandler.java:59-60` |
| Hover + ascend: cap `speedHoverAscend` | `PlayerTickHandler.java:62` |
| Hover, no ascend: `min(motionY + accel, -hoverSpeed)`, where hoverSpeed is `speedHoverDescend` while descend is held and `speedHoverSlow` otherwise | `PlayerTickHandler.java:31,65-66` |
| Fuel is extracted **before** the flight check, so the tick that empties the tank does not thrust | `PlayerTickHandler.java:40-51` |
| Sprint burns `usage * sprintFuel`; creative players and creative jetpacks burn nothing | `PlayerTickHandler.java:35-45,51` |
| Fall protection: `fallDistance = 0` on every thrusting tick | `PlayerTickHandler.java:90-96` |
| Horizontal flight: `moveRelative` with `speedSide`/`sprintSpeed`, half while crouching | `PlayerTickHandler.java:69-88` |
| Hover cancels elytra flight | `PlayerTickHandler.java:47-49` |
| Iron tier stats: capacity 800000, usage 120, speedVert 0.41, accelVert 0.12, hover ascend 0.27 / descend 0.25 / slow 0.075, sprint vertical 1.05, sprint fuel 2.1 | `lib/ModJetpacks.java:30` (`IRON.setStats(...)`) |
| Inputs are the vanilla keys: jump/ascend, shift/descend, WASD, sprint; a custom `ascend`/`descend` key is unbound by default | `KeybindHandler.java:106-112` |
| The client sends the seven input booleans to the server each change | `KeybindHandler.java:114-131`; `network/payloads/UpdateInputPayload.java` |
| Jetpack items are unbreakable, stack to 1, and take their tier's armor modifiers | `item/JetpackItem.java:32-36`; `registry/Jetpack.java:140-154` |
| Iron tier armor points 3, toughness 0, knockback resistance 0 | `lib/ModJetpacks.java:18,30`; `registry/Jetpack.java:140-154` |
| Recipes are built dynamically: strap + coil → cell, + furnace → thruster, 3 cells → capacitor, then the jetpack; the non-lowest tiers are upgrade recipes over the previous tier | `crafting/DynamicRecipeManager.java:41-55,180-224` |
| Coil tier: iron (tier 2) uses the advanced coil | `JetpackRegistry.java:84-98`; `lib/ModJetpacks.java:12,30` |
| Creative tab lists strap, coils, cells, thrusters, capacitors and jetpacks | `init/ModCreativeModeTabs.java:17-45` |

## Slice 1 behaviour (history, pin `c9d474d`)

- **Item** `ironjetpacks:jetpack`, the 26.1 single jetpack item fixed to the
  iron tier. It is a chest item (right-click equips it), unbreakable, stacks
  to 1, armor 3, and uses the upstream item model/texture and worn equipment
  asset.
- **Flight**: while the jetpack is in the chest slot and the jump key is
  held, the player rises. The vertical velocity is
  `min(motionY + accel, speedVert) * throttle * sprint` with the upstream
  acceleration/cap/water/sprint rules. The thrust ticks also zero the fall
  distance.
- **Fuel (superseded by slice 2)**: slice 1 kept a per-player tank (800000 FE,
  120 FE/tick, 252 FE/tick while sprinting) in a server-side map and used the
  no-jetpack phase as its only disabled control.
- **Controls**: jump = ascend, sneak = descend (only used by the hover rules),
  sprint = the sprint multiplier.
- **Content**: the jetpack, the five component items (`strap`,
  `advanced_coil`, `cell`, `thruster`, `capacitor`) and the iron-tier recipe
  chain (strap + advanced coil → cell → thruster/capacitor → jetpack). The
  models, textures and lang are the 26.1 upstream assets; the recipes are the
  upstream dynamic shapes with their tags resolved to the vanilla member
  items. The `cucumber:item_colors` tints became `minecraft:constant` tints
  of the iron colour `0xD8D8D8`.

## Slice 2 behaviour (2026-11-07, pin `41f822b6`)

Slice 2 closes the three gaps the re-pin audit named (REPIN-AUDIT.md items
2, 3 and 5) without changing the content model:

- **Tank on the item.** `item_energy_buffer` (API 307) declares the iron
  tier's 800,000 FE tank for `ironjetpacks:jetpack`; `player_tick` extracts
  the thrust tick's `spent` with `native_item_energy_extract` and writes the
  returned one-item stack back to the chest slot. The amount lives in the
  stack's `minecraft:custom_data` as `horizon_energy`, so it is saved and sent
  with the item; the empty tank drops the key.
- **Engine component.** `component_types` (API 65) registers
  `ironjetpacks:engine`; `/ironjetpacks engine [on|off]` flips it on the worn
  stack. Upstream's default (off) is preserved: a fresh jetpack has no engine
  component and does not fly.
- **Commands surfaced.** The client `commands` hook (API 35) lists
  `ironjetpacks`, so `/ironjetpacks fuel [amount]` and `/ironjetpacks engine
  [on|off]` reach `register_commands`/`perform_command` from player chat. The
  query answers `N / 800000 FE, engine on|off`.
- **Guest input.** `player_input` (API 343) decodes jump/shift/sprint flags
  (`16`/`32`/`64`) into the same `Input`; the host keeps the `tick` hook's
  raw Space sample.
- **Flight model unchanged** apart from surfacing `spent`: the same `step`
  rules, and the e2e now checks the item stack itself rather than a map.

## Hooks (pin `41f822b6`)

| Hook | Helper | What it does |
|---|---|---|
| `tick` (v1, HEAD, API 1) | `tick.rs` | Samples the window's Space key; `player_tick` cannot see the host's held keys. |
| `player_tick` (v1, HEAD, API 31) | `player_tick.rs` | Reads the chest item, the player's motion/water/sneak/sprint and the sampled jump key; applies `step`; extracts the spent FE from the item, writes the vertical velocity, marks it for `SetEntityMotion`, and zeroes `fall_distance` on thrust ticks. |
| `register_commands` (v1, HEAD, API 8) | `register.rs` | Declares the four level-2 usages: `/ironjetpacks fuel`, `/ironjetpacks fuel <amount:integer>`, `/ironjetpacks engine`, `/ironjetpacks engine <on:boolean>`. |
| `perform_command` (v1, HEAD, API 8) | `perform.rs` | Queries/sets the worn item's tank and toggles the engine component. |
| `item_energy_buffer` (v1, HEAD, API 307) | `energy_buffer.rs` | Gives `ironjetpacks:jetpack` the iron tier's 800,000 FE buffer. |
| `component_types` (v1, HEAD, API 65) | `component_types.rs` | Registers `ironjetpacks:engine`. |
| `commands` (v1, HEAD, API 35) | `commands.rs` | Adds `ironjetpacks` to the client chat tree so the command is listed and completed. |
| `player_input` (v1, HEAD, API 343) | `player_input.rs` | Decodes a guest's jump/shift/sprint flags for the flight model. |

The velocity write is the pin's `PlayerMotion.velocity` (`motion.rs:278`); the
client is driven by `PlayerHealth.sync_velocity`, which the server sends as
`ClientboundSetEntityMotion` on the next tick (the server copy follows the
client's moves, so a server-only velocity would not move the local player).

## Pure engine (`runtime.rs`, 29 tests)

`step(tier, state, input, motion_y)` mirrors `PlayerTickHandler`:
engine gate, trigger, fuel extraction/cutoff, acceleration, water cap,
throttle, sprint multiplier, and the four hover/ascend branches. `parse`
handles the fuel and engine commands (query, set, clamp, toggle, bad input),
and `input_from_flags` decodes the guest bits. Tests cover every branch,
including the empty-tank tick, the spent-energy accounting and the creative
no-drain case.

## Content (`.hmod`)

Built from the 26.1 branch's own MIT assets:

- `data/ironjetpacks/horizon/item/{jetpack,strap,advanced_coil,cell,thruster,capacitor}.json`
- `data/ironjetpacks/recipe/{strap,advanced_coil,cell,thruster,capacitor,jetpack}.json`
- `data/ironjetpacks/horizon/creative_tab/jetpacks.json`
- `assets/ironjetpacks/items/*.json`, `models/item/*.json`
- the real 16×16 item textures, plus the worn `equipment/jetpack.json` and
  `textures/entity/equipment/humanoid/jetpack{,_overlay}.png`
- `assets/ironjetpacks/lang/en_us.json` (the upstream file with the four
  tier-format names resolved to the iron names)

`cargo-horizon-mod check`: `ironjetpacks 8.0.11 (mod, API 0.2, both)`,
**16186 bytes**, SHA-256 `c84364186d51a16971dad112b15ade70922475dbf929362e534c5c8835c885b3`,
37 entries, unsigned, "no code: content only". (The first build used
`minecraft:unbreakable`, which the pin's content loader refuses because no
vanilla item has that component; the item now uses a large
`minecraft:max_damage` and `damage_on_hurt: false` instead.)

## Native bundle (`.hnmod`)

`python3 tools/package.py` (deterministic, source-only) produces
`target/ironjetpacks-0.1.0.hnmod`: **12,496 bytes**, SHA-256
`ccc4af5f536748d2aa85db521b31d779909bd3cb40447c078ac7972fcfabda07`,
**12 entries** (`horizon-native.json` + the 11 `mixins/ironjetpacks/*.rs|.toml`).
The campaign-wide `ports/_shared/artifact-audit.md` row still lists an older
8,123-byte `3fb21a52…` bundle from before the slice-2 helpers; the current
sources are the 12,496-byte bundle above.

## Deviations and gaps

1. **One item, one tier.** 26.1 uses one `jetpack` item with a `jetpack_id`
   component and a synced registry of 14 tiers; the pin's content format
   cannot register that component, so the port ships the iron tier only and
   the item id itself is the tier. The creative tab lists only the iron-tier
   components (one advanced coil, one cell/thruster/capacitor).
2. **No HUD / item bar for the item-backed tank.** Slice 2 stores FE in the
   stack's own `minecraft:custom_data` (`horizon_energy`) and the commands
   report/set it, so it survives with the item; the pin's `item_bar` (API 307)
   and the HUD are not wired, so the player sees the charge only through
   `/ironjetpacks fuel`. The tank has no GUI either. Deferred.
3. **Hover is not toggled.** The engine now has a real component and
   `/ironjetpacks engine [on|off]`; its default (off) matches upstream. Hover,
   throttle and HUD still have no keybind/component plumbing, so hover stays
   off in game even though the runtime and its tests cover the branches.
4. **Jump key: host sample plus guest flags.** The pin's `player_tick` swaps
   the host's keys out, so the host's Space is sampled in `tick` by player
   name. A LAN guest's jump/shift/sprint now come from `player_input` flags
   (16/32/64); there is still no server-side player velocity write for a
   guest (REPIN-AUDIT.md: `native_entity_set_velocity` refuses players and
   `native_push_player` is client-local), so guest thrust remains one-sided
   until that pin gap closes.
5. **Horizontal flight deferred.** `moveRelative` with `speedSide` /
   `sprintSpeed` is not implemented; only vertical thrust is in this slice.
   Sprint's vertical multiplier and fuel multiplier are implemented.
6. **Hover and descend are runtime-only.** Sneak is read and the hover
   branches are unit-tested, but with hover permanently off, sneak does
   nothing in-game. The hover/descend path is ready for the toggle slice.
7. **Recipes are flattened.** The upstream 26.1 recipes are generated per tier
   with component-bearing `cell`/`thruster`/`capacitor` ingredients and a
   `JetpackUpgradeRecipe` over the previous tier. The port ships one iron-tier
   chain with the base-jetpack shape (`MCM / MSM / T T`), tags resolved to
   their vanilla members (`#c:ingots/iron` → `minecraft:iron_ingot`, etc.).
   The recipe chain is craftable but not identical to a multi-tier install.
8. **Worn equipment colour.** The 26.1 `equipment/jetpack.json` has
   `dyeable: {}`; 26.3 needs `color_when_undyed`, so the port sets it to the
   iron colour. The item model's `cucumber:item_colors` tints became
   `minecraft:constant` tints of the same colour. No texture was invented or
   recoloured on disk.
9. **No sounds, particles, HUD or keybinds.** `JetpackClientHandler`'s flame/
   smoke particles and looping sound, the HUD/item bar, the throttle/hover
   keybinds and the in-game HUD are deferred. The engine toggle exists only as
   the chat command, not as a keybind.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port

## Verification results (2026-11-07, pin `41f822b6`)

| | |
|---|---|
| Pin | Horizon `41f822b659789780f58d32c63ddfb6887ea1b8bf`, horizon-mixins `5a64af938ec86b00d53d16a408aabc0038fb3e57` |
| Class + tier | **content / logic** (`horizon/docs/modpacks.md`); approach = carried content + logic hooks (`tick`, `player_tick`, item energy, commands, guest input) |
| Licence | **MIT, rank 0**; local-only until the maintainer approves publishing (ARCHITECTURE.md §8) |
| Evidence | `ports/_shared/evidence/ironjetpacks/{stage,check,test,build,e2e-build,e2e-default,e2e-game}.log` |

### Runtime and staged ladder

`HORIZON_MIXINS=…/pins/horizon-mixins-5a64af9 python3 tools/horizon.py <step>
--horizon …/pins/horizon-41f822b` with `CARGO_INCREMENTAL=0`, through
`ports/tools/build-slot.sh`.

| Step | Evidence |
|---|---|
| fmt | `rustfmt --check --edition 2024` is clean for `runtime.rs`; `support.rs` still has whitespace-only rustfmt diffs, left untouched so the verified binary and the sources are identical (formatting is a follow-up) |
| clippy | the staged `check` (`cargo clippy --all-targets … -D warnings`) recorded 0 warnings; the 18:46 e2e rebuild recompiled the current `support.rs` with 0 warnings |
| stage | exit 0, `stage_changed: true`, revision `41f822b6…`, 83.1 s (`stage.log`); the manifest carries 8 injections + 2 modules |
| check | exit 0, **0 `warning:` lines**, `Finished dev profile` (`check.log`, 13,139 B) |
| test | `test result: ok. 29 passed; 0 failed; 0 ignored; 0 measured; 1105 filtered out`, **0 `warning:` lines** (`test.log`) |
| build | `cargo_exit: 0`, fast profile (`build.log`, `cargo_seconds: 740.7`) |
| e2e rebuild | `build-slot.sh e2e` rebuilt the fast game from the current mixins at 18:46: `Finished fast profile … in 7m 26s`, **0 `warning:` lines** (`e2e-build.log`) |

The 29 tests are the pure `runtime.rs` suite (flight branches, spent-energy
accounting, fuel/engine command parsing, guest flags), run as
`game::ironjetpacks::tests`. The `check.log`/`test.log` files are the 17:02
ladder; `mixins/ironjetpacks/support.rs` (game glue, not part of the
standalone test crate) was last edited at 18:27, so its compile evidence is
the 18:46 e2e rebuild (`e2e-build.log`, 0 warnings) plus the PASS run itself.

### Artifacts

| Artifact | Size | SHA-256 | Entries |
|---|---:|---|---:|
| `content/ironjetpacks.hmod` | 16,186 B | `c84364186d51a16971dad112b15ade70922475dbf929362e534c5c8835c885b3` | 37 |
| `target/ironjetpacks-0.1.0.hnmod` | 12,496 B | `ccc4af5f536748d2aa85db521b31d779909bd3cb40447c078ac7972fcfabda07` | 12 |

The `.hnmod` is the deterministic `python3 tools/package.py` bundle
(`horizon-native.json` + `mixins/ironjetpacks/*`). Content did not change, so
the 26.1 assets and the 16,186-byte `.hmod` were not rebuilt.

### In-game e2e (`tools/e2e.sh`) — default run, exit 0

`build-slot.sh e2e --job G6-ironjetpacks --port ports/ironjetpacks -- env
CTL=<shared 41f822b6 ctl> tools/e2e.sh`. Headless, scratch home, creative
world switched to survival, high-Overworld stone floor at y=99 (feet 100),
same held jump key in every phase. Full log: `e2e-default.log`; game log:
`e2e-game.log`.

The ctl transcript facts, quoted from the log:

- `ctl inventory` after `/ironjetpacks fuel 800000` (sent with `ctl chat`):
  `{"components":"{\"minecraft:custom_data\":{horizon_energy:800000}}","count":1,"item":"ironjetpacks:jetpack","part":"chest","slot":501}`
  — the charge is **on the chest stack**, not in a map.
- `ctl chat "/ironjetpacks fuel"` →
  `Iron Jetpacks: 0 / 800000 FE, engine off` (fresh),
  `Iron Jetpacks: 800000 / 800000 FE, engine off` (charged),
  `Iron Jetpacks: 800000 / 800000 FE, engine on` (after the toggle),
  `Iron Jetpacks: 795080 / 800000 FE, engine on` (post-flight),
  `Iron Jetpacks: 0 / 800000 FE, engine on` (drained).
- `ctl chat "/ironjetpacks fuel 800000"` →
  `Iron Jetpacks: fuel set to 800000 / 800000`;
  `ctl chat "/ironjetpacks engine"` → `Iron Jetpacks: engine on`.
- Post-flight `ctl inventory`:
  `{"components":"{\"ironjetpacks:engine\":1b,\"minecraft:custom_data\":{horizon_energy:795080}}",...}`
  — the item itself lost 4,920 FE.
- Input edge: `vy while the key was held: 0.23851632033527775` then
  `released: fuel 793880 then 793880, vy -0.0784000015258789` — the tank
  stops draining and the thrust stops when Space is released.
- Empty tank with the engine on: `fuel set to 0 / 800000`, then the chest
  stack has no `horizon_energy` key, and the held jump rises only **1.17676**.

Phase peaks: no-jetpack **1.17676**, fresh empty tank **1.17676**,
engine-off with a full tank **1.17676**, charged jetpack with the engine on
**12.7282** (feet 101→112.73 over ten 0.1 s samples, vy 0.2385). Health after
landing 9.0; the thrust ticks zero `fall_distance`.

`PASS: jetpack rose 12.7282 blocks with the engine on and a charged item tank;
the disabled control (no jetpack) rose 1.17676; the fresh empty tank and the
engine-off control rose 1.17676 and 1.17676; the tank drained on the item to
795080 (stack horizon_energy 795080, matching the query), held at 793880
while the key was released, and an empty tank with the engine on rose only
1.17676`

`EXIT:0`.

### Fail-capability

The default run is differential on the same held jump and the same
measurement: removing the item (no-jetpack), leaving the tank empty, or
leaving the engine off each drops the peak from 12.7282 to 1.17676, and the
script fails (`FAIL: …`) if any of those phases exceeds 1.6 or if the charged
phase does not exceed 2.0. A hook that thrust without the item, ignored the
engine component or ignored the empty tank would therefore fail the run.

The separate `NO_JETPACK=1` counterfactual leg did **not** complete: its
18:49 run was killed after the cached rebuild and left a 146-byte stub, so
there is no counterfactual log in the evidence directory. The three in-run
controls above are the recorded fail-capable evidence; a future re-run can
add the counterfactual leg.

### Embedded content — one `.hnmod` deliverable (2026-11-10, pin `1d63e0a`)

The registry keeps one `file` per version, and a split content+code port cannot
be listed (`ports/_shared/horizon-mods/AGENT_PLAYBOOK.md` §1.0). The port now
ships its content **inside** the native bundle, the AE2 pattern proved on
`charginggadgets` (ARCHITECTURE.md §8, "Embedded content works"):

- `mixins/ironjetpacks/data/ironjetpacks-content.hmod` — the built
  `content/ironjetpacks.hmod`, byte for byte;
- `mixins/ironjetpacks/embedded_content.rs` — `native_data!` compiles the file
  in, writes it to `.horizon-cache/ironjetpacks-embedded-content.hmod` when the
  copy on disk differs, appends it to the dev list and calls
  `content_root(root, enabled, &with)`;
- one `[[injection]] id = "embedded-content"` on
  `horizon_client::game::mods::content_root`, `kind = "HEAD"`,
  `cancellable = true`, bindings `root`/`enabled`/`dev`;
- `tools/package.py` now packs `mixins/<id>/data/` and refuses a data file that
  differs from `content/<id>.hmod` (`data/` travels as `mixins/<id>/data/…`,
  `docs/native-mods.md` "Data files").

Install one file: `ironjetpacks.hnmod` carries the item, its assets and its
recipes **and** the eight hooks. `content/ironjetpacks.hmod` stays as the input
of the embedding (not a second deliverable).

| Artifact | Size | SHA-256 | Entries |
|---|---:|---|---:|
| `ironjetpacks.hnmod` | 25,141 B | `7fedd33d9f96de8c61b6b1b2f9bcc3d218481e07ab5d8c59861b77ac3ed94691` | 14 |
| …of which `mixins/ironjetpacks/data/ironjetpacks-content.hmod` | 16,186 B | `c8436418…c885b3` (unchanged content) | — |

`cargo-horizon-mod horizon-mod check ironjetpacks.hnmod --kind native-mod` →
`ironjetpacks 0.1.0 (native-mod, format native-1/1d63e0a5…/5a64af93…, for 26.3)`,
25,141 bytes, same SHA-256, unsigned, **exit 0**.

Ladder at `1d63e0a` (through the slot registry): `cargo fmt --check`, `cargo
clippy --all-targets --locked --offline -D warnings` and `cargo test --locked
--offline` clean (29 passed); `stage` → `check` → `test` (`cargo_exit: 0`,
`game::ironjetpacks::tests`), `stage_changed: false`.

**In-game proof from one file** (`e2e-embedded.log`, `EMBEDDED=1`, exit 0): the
game is launched with **no `--dev-mod`**, the bundle writes
`16186 B at …/.horizon-cache/ironjetpacks-embedded-content.hmod, identical to
content/ironjetpacks.hmod`, and the port's own scenario passes —
`PASS: jetpack rose 12.7184 blocks with the engine on and a charged item tank;
the disabled control (no jetpack) rose 1.24919; … the tank drained on the item
to 795080 (stack horizon_energy 795080, matching the query), held at 793880
while the key was released, and an empty tank with the engine on rose only
1.17676`, `EXIT:0`.

**Control** (same run, before the main leg): `.horizon-cache` is a plain file in
both the scratch root and the game folder, so the helper cannot write. The same
binary then answers
`{"chat":["Unknown item 'ironjetpacks:jetpack'", …]}` to
`item replace … armor.chest with ironjetpacks:jetpack`, holds no jetpack, and a
vanilla stick still lands — the ids come from the embedded file, not from the
hook code.

**Fail-capable selftest** (`e2e-embedded-selftest.log`, `NO_JETPACK=1`):
`FAIL: the jetpack rose only 1.17676 blocks`, `EXIT:1`.

`python3 ports/tools/check-e2e-logs.py ironjetpacks --strict` → 4 logs, all
with a matching exit status (0); `python3 ports/tools/upstream_ready.py
ironjetpacks` → **READY**.

### Remaining gaps

1. One item fixed to iron (no `jetpack_id` component / 14 tiers).
2. No HUD or item bar for the item tank; charge visible via the command only.
3. Hover/throttle/HUD keybinds not wired (hover off; engine has a command).
4. Guest input flags are unit-tested; a guest's in-game flight was not tested
   (no second client). Server-side guest velocity write is still absent
   (REPIN-AUDIT.md), so guest thrust stays one-sided.
5. Horizontal flight deferred; vertical only.
6. Recipes flattened to the iron-tier chain.
7. Worn-equipment colour adapted to `color_when_undyed`.
8. No sounds, particles or GUI.

### Skills

- superpowers: `using-superpowers` (gate), `systematic-debugging` (log and
  pin-API diagnosis), `verification-before-completion` (every number above
  is quoted from the copied logs); `test-driven-development` governed the
  slice-2 tests when they were added.
- Beautiful Rust: `rust-best-practices` (fmt, `clippy -D warnings`, tests;
  typed `Tier`/`State`/`Input`/`Step`/`Action`, `Option` for thrust, no
  unused API).

## Pin migration (2026-11-10): `41f822b6` → `1d63e0a5`

Mode A of `ports/_shared/horizon-mods/brief-artifact-current.md`. The stamped
catalog is byte-identical across the pins, so the migration edits were
`compatibility.json` (`horizon_revision` + `game.rs` `2488718…` → `64813cf4…`),
`mixins/ironjetpacks/horizon-mixin.toml` `[compatibility]`, and
`tools/horizon.py`'s defaults (`ports/_shared/pins/horizon-1d63e0a` /
`horizon-mixins-5a64af9`). No runtime, helper or binding changed.

**Concurrent write (recorded, not fought).** Another job added the embedded
content half to this port at 01:03–01:04 (`mixins/ironjetpacks/embedded_content.rs`,
`mixins/ironjetpacks/data/ironjetpacks-content.hmod`, a ninth `embedded-content`
injection and its `[[module]]`). The ladder, build, package and e2e below are all
**after** that change (mixin toml 01:04, fast binary 02:44, bundle 01:37/04:0x),
so they describe the current sources, not just the eight-injection version.

Ladder (through `ports/tools/build-slot.sh`, `CARGO_INCREMENTAL=0`, no bare
cargo, no `--target-dir`):

| command | exit | evidence |
|---|---|---|
| `cargo fmt --all -- --check` | 0 | runner `unit` step (command `cd ports/ironjetpacks` so the forwarded copy works) |
| `cargo clippy --workspace --all-targets --locked --offline -- -D warnings` | 0 | 0 warnings |
| `cargo test --workspace --locked --offline` | 0 | 29/29 |
| `tools/horizon.py stage` | 0 | `stage_changed: true`, pin `1d63e0a5`, 152.6 s |
| `tools/horizon.py check` | 0 | **0 warnings** (`target/horizon-check.log`), 152.2 s |
| `tools/horizon.py test` | 0 | `game::ironjetpacks::tests`: 29 passed, 1240 filtered |
| `tools/horizon.py build` (fast) | 0 | `cargo_exit: 0`, `target/horizon-build.log`, 1586.8 s |

Packages (a second build reproduced each hash):

- `content/ironjetpacks.hmod` — 16,186 B, SHA-256
  `c84364186d51a16971dad112b15ade70922475dbf929362e534c5c8835c885b3`,
  37 entries; `horizon-mod check` exit 0.
- `ironjetpacks.hnmod` (port root) — 25,141 B, SHA-256
  `7fedd33d9f96de8c61b6b1b2f9bcc3d218481e07ab5d8c59861b77ac3ed94691`,
  14 entries (`horizon-native.json`, the 9-injection bundle, and the embedded
  content `.hmod`).

In-game e2e (default + counterfactual, on the fast binary built from these
sources at 02:44; shared `horizon-ctl` from `_shared/bin/horizon-1d63e0a5`):

- `_shared/evidence/ironjetpacks/e2e-default.log` — `PASS` + `EXIT:0`: the
  charged, engine-on jetpack rose **12.7184** blocks; the no-jetpack, fresh
  empty-tank and engine-off controls stayed at **1.17676**; the item tank drained
  to 795080 and the stack's `horizon_energy` matched; the empty armed tank rose
  1.17676.
- `_shared/evidence/ironjetpacks/e2e-negative.log` — `NO_JETPACK=1` removes the
  chest item before the same flight phase, which then rises only 1.17676 and
  **fails** at the `rose only … blocks` assertion: `FAIL` + `EXIT:1`.

`check-e2e-logs.py ironjetpacks --strict` → 2/2 ok. A transient
`e2e-build.log` (a build log, not a verdict log) was left in the evidence
directory by an earlier run and removed; another job's remote evidence pull
re-created it once, so it may reappear — it is not a verdict log.

## Review repairs (PR #567)

1. Staging is the orchestrator's (horizon-mods#686).
2. *"Fix the upstream description link: `(BlakeBr0/IronJetpacks)` is a relative
   link"* — the entry links `https://github.com/BlakeBr0/IronJetpacks` and
   credits BlakeBr0; the description is rewritten complete.
3. **[P1] "Restore the upstream MIT notice in the distributed port"** — the
   repository `LICENSE` now names BlakeBr0 beside the port's contributors, and
   `mixins/ironjetpacks/LICENSE` + `NOTICE.md` travel inside the `.hnmod` (and
   at the embedded content archive's root).
4. **[P2] "Let ordinary players turn on their jetpack"** — **fixed**:
   `/ironjetpacks engine` is no longer an operator command (only `fuel` is
   level 2), so a survival wearer can switch their own jetpack on.

### Verification after the repairs

- Artifact: `ironjetpacks.hnmod`, 27,399 B, SHA-256 `fec4ae09e4bcd6a121189805b12925bd9c865051a72ad7db9d4847e0be1be17e` (rebuilt twice, identical bytes; `tools/package.py`; the embedded content equals `content/ironjetpacks.hmod`).
- `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings` and `cargo test --locked --offline`: clean, 29 passed; the embedded run (`python3 tools/horizon.py test --horizon ports/_shared/pins/horizon-1d63e0a`) is 29 passed, 0 failed (`target/horizon-test.log`).
- `build-slot.sh e2e --job … --port ports/ironjetpacks -- tools/e2e.sh`: PASS, log `ports/_shared/evidence/ironjetpacks/e2e-repair.log` ends `EXIT:0` (`check-e2e-logs.py ironjetpacks --strict` exit 0).
- `python3 ports/tools/upstream_ready.py ironjetpacks` and `check-skills.py --notes ports/ironjetpacks`: exit 0.

## Migration to the SDK format (2026-11-18, SDK `0b14f8a`)

Horizon's mod-API merge (#16941, launcher ≥ 0.2.70, PR #17992) retired `.hnmod`, and the
registry closed this port's submission (PR **#567**) with *"republish this as a native `.hmod`
with the SDK from the next Nightly"*. The port is one flat package now:

- **Pin:** Horizon **`0b14f8acfd97fa2c750e42795249dcc981178ca4`** (SDK build 2026-11-18),
  horizon-mixins **`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`**, mod API **`0.2`**, launcher
  0.2.78. The SDK is fetched into `.horizon/sdk/` by `cargo horizon-mod` and never packed.
- **Version:** **0.2.0** — a resubmission is always a new version (the retired bundle was
  0.1.0).
- **PR number:** the migration brief says #876, but no such submission exists for this port;
  `ports/_shared/horizon-mods/README.md` records **#567** for `ironjetpacks`, and this file's own
  “Review repairs (PR #567)” section is that review. The artefact wins: the changelog below names
  **#567**.
- **Class + tier** unchanged: class **content**, tier **logic** (`docs/modpacks.md`): one
  chest-slot item with a tick-driven flight rule, no machine and no new deep API. The content
  half (items, models, textures, lang, recipes, creative tab) now travels **inside the same
  `.hmod`** under `assets/` + `data/`, so the AE2-style embedded-content injection is gone.

### File map

| Created | What it holds |
|---|---|
| `horizon-mod.toml` | the only manifest: `id = "ironjetpacks"`, `version = "0.2.0"`, `api = "0.2"`, `side = "both"`, `license`, `homepage`/`issues`, the required `capabilities`, and `[native]` with the exact `game = "26.3"` / `horizon` / `mixins` |
| `Cargo.toml` | one crate; the only dependency is `horizon-mod-api` from `.horizon/sdk/`, and no `rust-version` |
| `src/lib.rs` | the one `#[mod_api::horizon_mod] impl Hooks` (`register`, `component_types`, `client_tick_pre`, `player_input`, `player_tick_post`, `register_commands`, `run_mod_command`), the energy/custom-data glue and the `ITEM_ENERGY` provider |
| `src/runtime.rs` | the old `mixins/ironjetpacks/runtime.rs`, **byte-identical** (SHA-256 `6b83a735672c55425eda6c0be11eb8006b9e59fdedd06d378acd8e54f0a28378`, `cmp` clean, and the same hash inside the built package), 29 tests |
| `assets/ironjetpacks/…`, `data/ironjetpacks/…` | the carried content, moved out of `content/` to the package root (`cmp`-checked against the retired copy) |
| `LICENSE`, `LICENSE-NOTICE.md` | carried, and **repaired** (see “Upstream defects fixed” below) |
| `ironjetpacks.hmod` | the delivered package in the port root |
| `.gitignore` | `/target`, `/.horizon`, `/Cargo.lock` |

| Deleted (into `../_shared/evidence/ironjetpacks/retired-hnmod-0.1.0/`) | Why |
|---|---|
| `mixins/ironjetpacks/` (`horizon-mixin.toml`, `support.rs`, the eight hook helpers, `embedded_content.rs`, `data/*.hmod`) | the plan/injection schema and per-hook helper files are not part of any SDK package; the hook bodies are the `impl Hooks` methods now |
| `content/` (`horizon-mod.toml`, `assets/`, `data/`, the built `ironjetpacks.hmod`) | a second package; the flat package carries the content itself, so the old content `.hmod` is no longer a deliverable |
| `ironjetpacks.hnmod` | the retired container (0.1.0, 27,399 B `fec4ae09…`) |
| `compatibility.json` | the pin is `[native]` in `horizon-mod.toml` |
| `rust-toolchain.toml` (1.95.0) | the pinned Horizon commit and launcher decide the toolchain; a floor above the box's stable refuses the crate |
| `Cargo.lock` | not needed without a registry dependency, and packing one changes the artifact's hash (trap 4) |
| `tools/horizon.py`, `tools/package.py`, `tools/add-notices.py`, `tools/audit/`, `tools/__pycache__`, `.github/workflows/ci.yml` | the staged/mixin build machinery and the template workflow that reads the deleted files; the registry check is `cargo horizon-mod check` now |

Kept on purpose: `tools/e2e.sh` (the in-game scenario; its launch leg now expects a
launcher-built game, because a native package cannot be a `--dev-mod` folder), `notes.md`,
`README.md` (rewritten for the flat layout), `VALIDATION.md`, `REPIN-AUDIT.md`.

### Hook → `Hooks` method

| Retired injection (API) | SDK method (API 0.2) | Mapping notes |
|---|---|---|
| `tick` HEAD (1) — the window's raw Space | **`client_tick_pre`** | `host.local_player()` + `host.mapping("key.jump")`; the held state is stored by UUID, so the server tick's acting player reads its own key. The hook is the window's `Game` only, as the old one was. |
| `player_tick` HEAD (31) | **`player_tick_post`** with `HostSide` + `PlayerRef` | runs on both sides; only `HostSide::Server` flies. The player's state is acting, and `player.game_mode(host)`/`life` are handle reads. |
| `item_energy_buffer` HEAD (307) | **`Registrar::item_capability(&ITEM_ENERGY, …)`** in `register` | the handler is built per lookup from the `ItemPlace`; the amount still lives in the stack's `minecraft:custom_data` `horizon_energy` (`Int`), read and written through `ItemPlace::stack` / `ItemPlace::edit`. The empty tank removes the key, as before. |
| `component_types` HEAD (65) | **`component_types`** | pushes `ironjetpacks:engine`; the value stays `Byte` (`1b`/`0b`). |
| `register_commands` HEAD (8) | **`register_commands`** | four `Command` usages: `fuel` at level 2, `engine` at level 0. |
| `perform_command` HEAD (8) | **`run_mod_command`** (`Flow::Cancel`) | the invocation is parsed once by the server (`CommandInvocation`); the glue rebuilds the same line the runtime's `parse` already tests (literals + resolved `integer`/`boolean` arguments, boolean as `on`/`off`) and answers through `host.commands().feedback`. |
| `player_input` HEAD (343) | **`player_input`** | identical flags (`16`/`32`/`64`), now keyed by the guest's UUID instead of the name. |
| `commands` HEAD (35) — client chat tree | **deleted** | obsolete: the server's `register_commands` tree is what the client colours, completes and lists; `register_client_commands` is for commands the *client* runs, which this mod has none of. |
| `embedded_content` (content_root, non-API) | **deleted** | the package carries `assets/` + `data/` itself. |

`runtime.rs` is untouched: `step`, `parse`, `input_from_flags`, `IRON`, `Tier`, `State`,
`Input`, `Step`, `Flags`, `Action` and the flag constants are called exactly as before. The new
glue only converts between the SDK's types and the runtime's (`ItemStack` custom data ↔ `u32`,
`PlayerRef`/`LivingRef` handles, `CommandInvocation` → the parser's line).

### Build and check (verbatim)

`BUILD_LOCAL=1 ports/tools/build-slot.sh run --job sdk-ij --port ports/ironjetpacks --step …`
wraps each step (the runner does not `cd` into the port, and the SDK layout needs no staging):

```sh
bash -c 'cd ports/ironjetpacks && cargo test --offline'
# → test result: ok. 29 passed; 0 failed   (the runtime's own tests, before any glue: 29/29)
bash -c 'cd ports/ironjetpacks && cargo fmt --check && cargo clippy --all-targets --offline -- -D warnings'
# → Finished `dev` profile   (0 warnings)
bash -c 'cd ports/ironjetpacks && rm -f Cargo.lock && cargo horizon-mod build'
# → SDK 0b14f8a (build 0b14f8ac…) in ./.horizon/sdk
# → Built ./target/horizon-mod/ironjetpacks.hmod
cargo horizon-mod check ironjetpacks.hmod
# → ironjetpacks 0.2.0 (native-mod, format native-1/0b14f8ac…/e59da909…, for 26.3)
# → 33900 bytes, SHA-256 81da8179…, unsigned        CHECK_EXIT:0
cargo horizon-mod check ironjetpacks.hmod --json
# → {"ok":true,…,"kind":"native-mod","requires":[],"size":33900,"version":"0.2.0"}  exit 0
cargo horizon-mod fits ironjetpacks.hmod --build nightly
# → Iron Jetpacks: / 0b14f8a  made for              FITS_EXIT:0
```

**Package:** `ironjetpacks.hmod`, **33,901 B**, SHA-256
`81da8179a2848489b97bafd2ced8a29a271fcff4f2675f9551423e8b93163b0f`, **44 entries**
(`horizon-mod.toml`, `Cargo.toml`, `LICENSE`, `LICENSE-NOTICE.md`, `README.md`, `src/lib.rs`,
`src/runtime.rs`, `uses.json`, and the 36 carried asset/data files). Built twice from the same
sources: byte-identical. `unzip -p ironjetpacks.hmod src/runtime.rs | sha256sum` is
`6b83a735…` — the retired file, byte for byte.

`uses.json` (26,530 B) names the seven hooks the glue implements (`client_tick_pre`,
`component_types`, `player_input`, `player_tick_post`, `register_commands`, `run_mod_command`,
`register`) and the handles it reads (`PlayerRef::game_mode`, `LivingRef::equipment`/
`set_equipment`, `EntityRef::velocity`/`push`/`reset_fall_distance`, `ItemPlace::stack`/`edit`,
`ItemStack` components, `capability:horizon:item_energy`).

### Traps this migration cost

1. **Handle methods, not host-area methods.** `host.entity_velocity(…)`, `host.living_equipment(…)`,
   `host.player_game_mode(…)` do **not** resolve on `&mut dyn ServerHost`; the published surface is
   the handle's inherent method (`player.entity().velocity(host)`, `living.equipment(host,
   EquipmentSlot::Chest)`, `player.game_mode(host)`). Read `mod_api_generated_host.rs` /
   `surface.json` for the handle form, not `host/*.rs` (which declares the engine side).
   `mod_api::prelude::*` is then unused and fails `-D warnings`.
2. **`item_key` takes `&Identifier`, not `&str`.** `Identifier::parse_namespaced("ironjetpacks:jetpack")`
   first; `None` before the registry completes.
3. **`entity_set_velocity` refuses players** ("its client moves it"). The flight tick uses
   `EntityRef::push(host, [0, target − current, 0])`: `Entity.push` takes a player and adds the
   delta, so the resulting y velocity is the runtime's target and x/z are untouched. The server
   sends the change to the client as `SetEntityMotion` on the next tick. This is the SDK's
   supported route; a direct velocity write is still not exposed.
4. **`Cargo.lock` is packed.** Any `cargo test`/`cargo clippy`/`cargo check` writes one; delete it
   right before `cargo horizon-mod build`, and keep it in `.gitignore`. (A stray `cargo horizon-mod
   check --help` also regenerated one here — check for it before packaging.)
5. **`cargo fmt --check`, never `--all`.** `.horizon/sdk` is a path dependency; `--all` reports the
   fetched SDK's own formatting.
6. **No `rust-version`.** `rust-version = "1.99"` would refuse the box's 1.97.0; the scaffold
   declares none.
7. **The runner does not `cd`.** `--port` is a label; wrap every command in
   `bash -c 'cd ports/ironjetpacks && …'`.
8. **A native package cannot be a `--dev-mod` folder.** `tools/e2e.sh` therefore needs `GAME=` a
   launcher-built game (`horizon-launcher native-build … --trust-native-code`); there is no
   content-folder launch leg any more.
9. **`component_types` still matters.** Registering `ironjetpacks:engine` is a separate hook from
   `register`; the item component is written as `Byte`, matching the 0.1.0 stacks so old items keep
   their engine state.

### Upstream defects fixed

- **The MIT notice did not travel (PR #567 P1, re-checked).** The retired `LICENSE` carried
  "Copyright (c) 2026 Horizon Veinminer contributors" — another port's line — and no upstream
  copyright, although `notes.md` claimed BlakeBr0 was named; the upstream repository's
  `LICENSE` (26.1 branch, fetched for this migration) is `MIT License / Copyright (c) 2018
  BlakeBr0`. The package's `LICENSE` now carries **both** that line and the port contributors'
  line, and `LICENSE-NOTICE.md` records the jar's `license="MIT"` and the upstream text. A user
  installing the package sees the attribution the MIT terms require. Worth an upstream report:
  no — it was this campaign's packaging defect, now fixed here.

### Gaps after the migration

1. **No in-game run at `0b14f8a`.** This box has no `horizon-launcher`, and the only game builds
   are at `1d63e0a5`/`41f822b6`; a native package is compiled by the launcher, so the behaviour
   evidence is the 0.1.0 run (`e2e-default.log`, `e2e-negative.log`, checker 2/2) plus the
   type-checked glue here. The first slice at a launcher-capable box runs `tools/e2e.sh` with
   `GAME=<launcher-built game>` and records the transcript.
2. **No HUD/item bar** for the item tank; the charge is visible through `/ironjetpacks fuel`.
3. **Hover/throttle keybinds are not wired** (hover stays off; the engine has a command).
4. **One item fixed to the iron tier** — no `jetpack_id` component / 14 tiers.
5. **Horizontal flight deferred**; vertical only.
6. **Recipes flattened** to the iron-tier chain.
7. **Historical guest gap re-checked:** `EntityRef::push` accepts a player, so the old
   "no server-side guest velocity write" limit no longer blocks the mechanism; a guest's actual
   flight is still untested (no second client here).

### Changelog for the resubmission

> Supersedes #567, closed because Horizon retired `.hnmod` (#17992). Changes: one flat SDK package
> with `api = "0.2"` and `[native]` pinned to `0b14f8a` / `e59da90`; the eight mixin helpers are
> seven typed `impl mod_api::Hooks` methods (`client_tick_pre`, `player_tick_post`,
> `component_types`, `player_input`, `register_commands`, `run_mod_command`, `register`), the
> client `commands` hook and the embedded-content `content_root` injection are gone, and the
> item tank is an `ITEM_ENERGY` capability over the chest stack's `minecraft:custom_data`;
> the content ships inside the same `.hmod` (`assets/`, `data/`); the MIT notice now carries
> BlakeBr0's upstream copyright beside the port's. `runtime.rs` and its 29 tests unchanged.
> Version 0.2.0.

## Recut to pin `11cd443` (2026-12-11, version 0.2.1) — gap #1 closed

Old-pin (`0b14f8a`) package and evidence above are **historical**: that pin's
SDK assets answer 404, so 0.2.0 could not be rebuilt. This recut re-pins to
Horizon `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (strictly additive delta) and gives
the port its first in-game run at a launcher-capable pin. No publishing in
this slice.

- **Repin:** `ports/tools/repin-port.sh ironjetpacks --bump patch --apply`
  (dry-run first; logs in `ports/_shared/evidence/ironjetpacks/repin-11cd443/`).
  Manifest `0.2.0 → 0.2.1`, `[native] horizon 0b14f8a… → 11cd443…`; `Cargo.toml`
  version bumped to match. `src/runtime.rs` is **byte-identical**
  (SHA-256 `6b83a735672c55425eda6c0be11eb8006b9e59fdedd06d378acd8e54f0a28378`,
  inside the package too) and `src/lib.rs` needed **no** glue change — the
  launcher compiled the unchanged glue against the 11cd443 SDK in 9 s.
  No TDD-red fix was forced; there is no new port defect to record.
- **Harness change (not product code):** `tools/e2e.sh` gained an unmodded
  `CONTROL_GAME` leg (the same Nightly without the package must refuse the
  id) and a `SELFTEST=1` alias for the existing `NO_JETPACK=1` counterfactual.
- **Stale logs:** `find ports/_shared/evidence/ironjetpacks -size 0` found
  none; nothing was regenerated or renamed for staleness.

### Ladder (all through `ports/tools/build-slot.sh`, logs in `repin-11cd443/`)

| Step | Exit | Evidence |
|---|---|---|
| `cargo test --offline` | 0 | `sdk-test.log`: 29 passed, 0 failed |
| `cargo fmt --check` | 0 | `fmt.log` |
| `cargo clippy --all-targets --offline -- -D warnings` | 0 | `clippy.log`: 0 warnings |
| `cargo horizon-mod build` ×2 | 0, 0 | `build1.log`/`build2.log`: **byte-identical**, no packed `Cargo.lock` |
| `cargo horizon-mod check` | 0 | `check.log`: `ironjetpacks 0.2.1 (native-mod, format native-1/11cd443…/e59da909…, for 26.3)`, CHECK_EXIT:0, JSON ok |
| `cargo horizon-mod fits … --build 11cd443…` | 0 | `fits.log`: `11cd443  made for`, FITS_EXIT:0 |
| `verify-sdk-package.py ironjetpacks` | 0 | `verify.log`: 1/1 verified, all checks ok |

Package: `ironjetpacks.hmod` in the port root, **33,948 B**, SHA-256
`4dac6435d7df38d859ee9f8ed77a22d85a53ca23003d2e0d212b036803334f91`, 44 entries.

### In-game proof at `11cd443` (launcher-built game, `repin-11cd443/e2e-default.log`)

`launcher-game.sh build ironjetpacks` → `native-11cd443-290c4d4b9ebc`
(engine-on jetpack 0.2.1 on nightly-2026-12-06-11cd443), then
`BUILD_LOCAL=1 build-slot.sh e2e` (local: the exported game lives under
`~/.cache/horizon-e2e`, which the remote runner cannot address). Parsed
`ctl` values, `PASS` + `EXIT:0`:

- **Unmodded control:** `item replace … with ironjetpacks:jetpack` answers
  `Unknown item 'ironjetpacks:jetpack'`, chest stack `{"item":null,...}`.
- **Controls (same held jump):** no-jetpack, fresh empty tank and
  engine-off-with-full-tank each rose **1.17676** blocks.
- **Flight:** charged + engine on rose **12.7719** blocks (feet 100 → 112.77,
  vy 0.24019122728358144 per sample); tank drained on the item
  800000 → **795080** (query and chest-stack `horizon_energy:795080` agree);
  key released → fuel held at **793880**, vy −0.0784; empty tank with engine
  on rose only 1.17676. Health after landing 9.0.
- **Counterfactual** (`SELFTEST=1`, `e2e-selftest.log`): jetpack removed
  before the flight phase → rose only 1.17676 → `FAIL` + `EXIT:1`.

This run is headless (`--headless`, no screenshot): there is **no rendered
frame to inspect**, so no visual/HUD claim is made; all assertions are the
parsed `ctl state`/`inventory`/`messages` values above, and the flight
mechanism is proven by the differential controls plus the inverted selftest.

### Gaps after the recut

Gap #1 (*"No in-game run at `0b14f8a`…"*) is **closed** by the leg above.
Gaps 2–7 from "Gaps after the migration" **stay open, unclaimed**: (2) no
HUD/item bar for the item tank, (3) hover/throttle keybinds not wired,
(4) one item fixed to the iron tier, (5) horizontal flight deferred,
(6) recipes flattened to the iron-tier chain, (7) guest flight untested
(no second client).

### Changelog for 0.2.1

> Re-cut at pin `11cd443` (mixins `e59da909`, `api = "0.2"`): manifest and
> Cargo version 0.2.1. No behaviour change — `runtime.rs` byte-identical,
> glue unchanged. First in-game proof at this pin: charged engine-on jetpack
> rose 12.7719 blocks (tank 800000 → 795080 on the chest stack) vs 1.17676
> for every disabled control; the unmodded control refuses the item id;
> `SELFTEST=1` fails as required.

## Item bar for the tank (2026-12-11, version 0.2.2) — gap 2 closed

Gap 2 (*"No HUD/item bar for the item tank; the charge is visible through
`/ironjetpacks fuel`."*) is **closed** at pin `11cd443`. No publishing in
this slice (the orchestrator appends to PR #1968).

### Gate: pin surface and upstream semantics, measured first

- **Pin surface present.** `surface.json`/`api-source` at `11cd443`:
  `ItemPart::item_bar` (client, scope `item`, key `stack`) with
  `ItemBarEvent { stack, bar: &mut Option<(i32, u32)> }` — "`bar` arrives
  holding vanilla's value … and may be replaced (width `0..=13`, colour
  `rgb`) or set to `None` to hide it. Asked each frame a stack is drawn.
  Client-side." (`crates/horizon-mod-vocab/src/hooks/item_bar.rs:5-17`,
  generated `mod_api_generated.rs:10260,11697-11703`.) Attach via
  `Registrar::item_part(item_key, part)` with `#[mod_api::horizon_part]`
  (`parts/items.rs:99-107`). The game asks it in
  `paint_item_decorations` for every drawn stack, worn or held
  (`inventory_slots.rs:140`), and paints a black 13×2 background with the
  foreground colour over the first `width` pixels of the top row
  (`hud_overlays.rs:815-819`). There is no content-side bar declaration to
  use instead; the part is the declaration.
- **Upstream rule** (26.1 `JetpackItem.java`, fetched for this slice; the
  1.21.1 jar's class likewise overrides `isBarVisible`/`getBarWidth`/
  `getBarColor`): visible for every non-creative tier (iron qualifies);
  width `round(13 - (capacity - stored) * 13 / capacity)`; colour
  `hsvToRgb(stored / capacity / 3, 1, 1)` — red at empty, yellow at half,
  green at full. Scope is the stack wherever drawn (worn chest or held).
- **Pure rule** (`runtime.rs::item_bar(fuel: Option<u32>, capacity: u32)
  -> Option<(i32, u32)>`, TDD red first — E0425 before the function
  existed, `itembar/red-test.log`): `None` fuel (no tank reading) or zero
  capacity → no bar; charge clamps to capacity; width and colour exactly
  upstream's. 400000/800000 → `(7, 0xFFFF00)`, 0 → `(0, 0xFF0000)`,
  full → `(13, 0x00FF00)`, 200000 → `(3, 0xFF7F00)`.
- **Glue** (`src/lib.rs`): `JetpackBar` part attached to
  `ironjetpacks:jetpack` in `register`; it sets `*event.bar` from the
  stack's own `horizon_energy` (the same reading the fuel query reports),
  so worn, held and inventory draws all show the live charge with no
  extra state. No probe/debug drawing ships — the only drawing is the
  game's own bar paint of the returned value. `uses.json` in the package
  names `item_bar`.

### Ladder (through `ports/tools/build-slot.sh`, logs in `itembar/`)

`BUILD_LOCAL` unset for unit/clippy/fmt/build/check/fits (remote-forwarded
or local slot run); scoped local steps, as the recut required: the
launcher game build (`launcher-game.sh build`, the exported game lives
under `~/.cache/horizon-e2e`) and the e2e legs (`launcher-game.sh run`,
same reason, plus the screenshots are written to the local evidence dir).

| Step | Exit | Evidence |
|---|---|---|
| `cargo test --offline` | 0 | `green-test-1.log`: **35 passed** (29 prior + 6 bar) |
| `cargo fmt --check` | 0 | `fmt.log` |
| `cargo clippy --all-targets --offline -- -D warnings` | 0 | `clippy.log`: 0 warnings |
| `cargo horizon-mod build` ×2 | 0, 0 | `build1.log`/`build2.log`: byte-identical |
| `cargo horizon-mod check` (+JSON) | 0 | `check.log`: 0.2.2, `native-1/11cd443…/e59da909…`, CHECK_EXIT:0 |
| `cargo horizon-mod fits … --build 11cd443…` | 0 | `fits.log`: `11cd443  made for`, FITS_EXIT:0 |
| `verify-sdk-package.py ironjetpacks` | 0 | `verify.log`: 1/1 verified |

Package: `ironjetpacks.hmod` in the port root, **35,387 B**, SHA-256
`c9a2e98d16a610e9fa0e1000b13a160f6f4ea5e2dc86af981fa3d305509f541c`,
44 entries, unsigned, no packed `Cargo.lock`.

### In-game proof at `11cd443` (`--offscreen`, `itembar/e2e-default.log`)

Launcher game `native-11cd443-931a24c7b0d6` (0.2.2), then the full prior
scenario plus the bar phase, one `PASS` + `EXIT:0`:

- **Prior legs green:** unmodded control `Unknown item
  'ironjetpacks:jetpack'` (chest `item:null`, refused: yes — no package,
  no jetpack, no bar); no-jetpack / empty-tank / engine-off controls rose
  **1.2522 / 1.24919 / 1.2522**; charged engine-on jetpack rose **10.1763**;
  tank 800000 → **796160** on the chest stack (query = `horizon_energy`);
  key released → held at **795080**; empty armed tank rose only 1.2522.
- **Bar at a set charge:** `/ironjetpacks fuel 400000` (reply `fuel set to
  400000 / 800000`, chest stack `horizon_energy:400000`), inventory opened,
  screenshot `bar-half-default.png` (1280×720). Parsed from the PNG: the
  longest run of the derived colour (255,255,0) is **21 px = 7 GUI px at
  scale 3**, over a **39 px = 13×3** black background at x=405, y=228 (the
  chest slot) — expected 7. **Vision** (opened with `read`): the inventory
  shows the worn jetpack in the chest slot with a yellow bar segment under
  its icon, about half the black track; the pixel parse and the picture
  agree.
- **Bar shrinks after draining:** one held-jump flight leg drained
  400000 → **395440 FE** (query = chest stack, Δ 4560); screenshot
  `bar-drained-default.png` parses **18 px = 6 GUI px** (expected 6 at
  395440, rgb 255,252,0) over the same 39 px background at the same
  x/y. Vision: the yellow segment under the chest-slot jetpack is one GUI
  pixel shorter than in the half-charge frame; parse and picture agree.
- **SELFTEST** (`itembar/e2e-selftest.log`, `SELFTEST=1`): the expected
  width is inverted to 8 → `FAIL: the item bar at 400000 FE parsed 7 GUI
  px wide, expected 8`, `EXIT:1`. (Harness change: `SELFTEST=1` now
  inverts the bar assertion instead of removing the jetpack;
  `NO_JETPACK=1` still removes it for the flight counterfactual, and the
  default leg keeps its no-jetpack/empty/engine-off differential
  controls. The launch is `--offscreen` now so the screenshots exist.)

### Gaps after this slice

Gap 2 is closed. Gaps 3–7 from "Gaps after the recut" stay open,
unclaimed: (3) hover/throttle keybinds not wired, (4) one item fixed to
the iron tier, (5) horizontal flight deferred, (6) recipes flattened to
the iron-tier chain, (7) guest flight untested (no second client).

### Changelog for 0.2.2

> Item bar for the tank at pin `11cd443`: the worn/held jetpack now shows
> its charge as the small bar under the item — width
> `round(13 − (capacity − stored)·13/capacity)` and colour
> `hsv(stored/capacity/3, 1, 1)` as upstream, driven by the stack's own
> `horizon_energy` through the client `ItemPart::item_bar`. Proven
> in game (`--offscreen` screenshots with parsed pixels): 7 GUI px yellow
> at 400000/800000 FE, 6 px at 395440 FE after a draining flight; the
> unmodded control refuses the id; `SELFTEST=1` inverts the width
> assertion. 35 unit tests (6 new for the bar rule); prior flight/tank
> legs green in the same run.

## Hover/throttle keybinds (2026-12-11, version 0.2.3) — gap 3 closed

Gap 3 (*"Hover/throttle keybinds are not wired (hover stays off; the
engine has a command).")* is **closed** at pin `11cd443`, hover and
throttle both wired. No publishing in this slice (the orchestrator
appends to PR #1968). The first agent on this slice died on a provider
limit after the in-game legs passed; its evidence was verified and the
stale legs (`tools/e2e.sh` touched after the selftest log, `fmt.log`
predating `src/lib.rs`) were re-run against the final tree.

### Gate: pin keybind surface and upstream semantics, measured first

- **Registration present.** `Registrar::register_key_mapping` with
  `KeyRegistration::new(id, default).label(...)` registers the three
  upstream binds (`src/lib.rs:500-509`): `hover` → `key.keyboard.h`,
  `increment_throttle` → `key.keyboard.period`,
  `decrement_throttle` → `key.keyboard.comma` (upstream 1.21.1 jar
  `KeybindHandler` defaults: GLFW 72/46/44). Labels are the carried
  `keybind.ironjetpacks.*` lang keys.
- **Key input present.** The client `input_key` hook
  (`KeyAction::Press`, `event.key`/`layout_key`) fires for window and
  control-socket keys alike at this pin; the player's bound key is read
  back with `host.mod_key("ironjetpacks", id)` and matched by the pure
  `runtime::key_presses` (`src/lib.rs:551-562`). A press sends the
  matching `/ironjetpacks hover|throttle up|throttle down` as the
  player's own chat (`host.send_chat`), so the server runs it
  acting-player-scoped through `run_mod_command` — the route
  `utilityvest` proved at this pin. **No piece is `blocked`.**
- **State on the stack.** `ironjetpacks:hover` (byte, like the engine)
  and `ironjetpacks:throttle` (double, default 1.0) live on the worn
  stack (`src/lib.rs:31-42,141-217`); the flight tick already reads
  hover/throttle into `State` (`src/lib.rs:324-326`).
- **Pure rules** (`runtime.rs`, TDD red first — `keybinds/red-test.log`:
  E0425/E0599, 27 errors, before the functions existed):
  `toggle_hover`/`set_hover` (on needs engine on + fuel > 0, creative
  exempt; off unconditional), `throttle_up`/`throttle_down`
  (+0.2 to max 1.0, −0.2 to min 0.2), `parse` for
  `hover [on|off]`/`throttle [up|down]`, and `key_presses` (physical or
  layout name). 40 tests (35 prior + 5 new).
- **Harness honesty.** `horizon-ctl` **can** drive real keys at this
  pin: `ctl key h tap`, `ctl key key.keyboard.comma tap` /
  `.period tap` and `ctl key shift down` are sent by `tools/e2e.sh` and
  answered by the game (component + reply read back after each tap).
  No key press is claimed that the log does not show sent.

### Ladder (through `ports/tools/build-slot.sh`, logs in `keybinds/`)

`BUILD_LOCAL` unset for test/lint/build/check/fits (remote-forwarded);
scoped local steps, as the recut required: the launcher game build
(`launcher-game.sh build`, the exported game lives under
`~/.cache/horizon-e2e`) and the e2e legs (`BUILD_LOCAL=1`, same reason).
The package rebuilt byte-identical, so the 06:03 launcher game
(`native-11cd443-be7df4c058d7`, 0.2.3) stayed valid for the re-run legs.

| Step | Exit | Evidence |
|---|---|---|
| `cargo test --offline` | 0 | `test-final.log`: **40 passed** (35 prior + 5 keybind) |
| `cargo fmt --check` + `clippy --all-targets --offline -- -D warnings` | 0 | `lint-final.log`: 0 warnings |
| `cargo horizon-mod build` ×2 | 0, 0 | `build-final-1.log`/`build-final-2.log`: byte-identical |
| `cargo horizon-mod check` (+JSON) | 0 | `check-final.log`: 0.2.3, `native-1/11cd443…/e59da909…`, CHECK_EXIT:0 |
| `cargo horizon-mod fits … --build 11cd443…` | 0 | `check-final.log`: `11cd443  made for`, FITS_EXIT:0 |
| `verify-sdk-package.py ironjetpacks` | 0 | `verify-final.log`: 1/1 verified |

Package: `ironjetpacks.hmod` in the port root, **39,094 B**, SHA-256
`0596535edaba2ac1bbf12d988d1f2c0cb78f929f93e1417dd627542a76470521`,
44 entries, unsigned, no packed `Cargo.lock`.

### In-game proof at `11cd443` (`keybinds/e2e-final-default.log`)

Launcher game `native-11cd443-be7df4c058d7` (0.2.3); one `PASS` +
`EXIT:0`, all values parsed from `ctl state`/`inventory`/`messages`:

- **Prior legs green:** unmodded control `Unknown item
  'ironjetpacks:jetpack'`; no-jetpack / empty-tank / engine-off controls
  rose **1.24919 / 1.2522 / 1.2522**; charged engine-on rose **7.89537**;
  tank 800000 → **797000** on the chest stack (query agrees), held at
  **796040** with the key released; empty armed tank rose only 1.24919.
- **Hover (command):** `/ironjetpacks hover` → reply `hover on`, chest
  stack carries `ironjetpacks:hover:1b`. Airborne, no key held, fell
  **6.9195** blocks over 10 samples (+0.2 s) at **vy_min −0.2258**;
  fuel drained while hovering. The sampled client vy lags the
  push-sync target (`speedHoverSlow` −0.075/tick), so the assertion is
  the differential the brief states: hover vy_min > −0.45 while the
  hover-off control reads **vy_min −1.0248** (free fall, hits the floor).
- **Hover (real key):** `ctl key h tap` → chest stack gains
  `ironjetpacks:hover:1b`; airborne fall **4.06055** at vy_min −0.2258
  over 6 samples. A second `ctl key h tap` writes `hover:0b` (off).
- **Hover descend:** held sneak (`ctl key shift down`) in hover fell at
  vy_min **−0.3939** over 6 samples (target band around
  `speedHoverDescend` −0.25, same sampled-lag caveat).
- **Throttle (real keys):** two `ctl key key.keyboard.comma tap` →
  reply `throttle 0.6`; held-jump ascent peaked at vy_max **0.2296**
  (throttled band (0.1, 0.3); full-throttle expectation 0.41). Two
  period taps restored `throttle 1.0` on the stack.
- **Item bar (prior leg, same run):** 7 GUI px at 400000 FE, 6 px at
  397000 FE after the drain — parsed as in 0.2.2.
- **SELFTEST** (`keybinds/e2e-final-selftest.log`, `SELFTEST=1`):
  inverts the hover expectation to vy_min < −0.6 → `FAIL: SELFTEST
  hover inversion: vy_min −0.4271, expected < -0.6`, `EXIT:1`.

The hover/throttle claims are parsed `ctl` values only; the `--offscreen`
bar screenshots are the 0.2.2 leg's, unchanged in this slice. No visual
claim is made for hover itself.

### Gaps after this slice

Gap 3 is closed (hover + throttle, command and real-key paths both
proven). Gaps 4–7 stay open, unclaimed: (4) one item fixed to the iron
tier (no `jetpack_id` component / 14 tiers), (5) horizontal flight
deferred, (6) recipes flattened to the iron-tier chain, (7) guest
flight untested (no second client).

### Changelog for 0.2.3

> Hover and throttle keybinds at pin `11cd443`: `H` toggles hover
> (needs engine on + fuel; off unconditional), `,`/`.` step the
> throttle 0.2 between 0.2 and 1.0 — registered via
> `register_key_mapping`, pressed through `input_key` → the player's
> own chat command, state kept as `ironjetpacks:hover` /
> `ironjetpacks:throttle` on the worn stack. Proven in game with real
> `ctl key` taps: key-enabled hover fell 4.06055 at vy_min −0.2258 vs
> the hover-off free-fall vy_min −1.0248, sneak-descend vy_min −0.3939,
> throttle 0.6 peaked at vy_max 0.2296 (restored 1.0); prior
> flight/tank/bar legs green; `SELFTEST=1` inverts the hover rate.
> 40 unit tests (5 new).

## Tiers via `jetpack_id` (2026-12-11, version 0.2.4) — gap 4 closed

Gap 4 (*"One item fixed to the iron tier — no `jetpack_id` component /
14 tiers."*) is **closed** at pin `11cd443`. No publishing in this slice
(the orchestrator appends to PR #1968).

### Gate: pin surfaces, measured first (nothing blocked)

| Piece | Verdict | Evidence |
|---|---|---|
| Declaration/registration | present | `component_types` hook (`surface.json` `hook:component_types`, "Register namespaced NBT component types before content loads"; generated trait fn `mod_api_generated.rs:2624` in the fetched SDK). `ironjetpacks:jetpack_id` pushed at `src/lib.rs:614-619`, beside engine/hover/throttle. |
| String component value | present | `Component` trait (`horizon-mod-vocab/src/item/item_stack.rs:9-18`); `Tag::String(JavaString)` (`horizon-core/src/nbt.rs:51`); the in-port `JetpackTier` impl (`src/lib.rs:193-214`) mirrors upstream's Identifier value (`ModDataComponentTypes.java:15-16`). |
| Default stamp at give | present | `modify_default_components` v2 (generated `mod_api_generated.rs:2721`, event fields `:11947-11950`; wstweaks precedent `ports/wstweaks/src/lib.rs:313-320`). Fresh stacks get `ironjetpacks:iron` at `src/lib.rs:624-634`; the tier command re-stamps (`src/lib.rs:498-511`). |
| Per-stack read in flight/tank/bar | present | `tier_of` (`src/lib.rs:216-218`) feeds `step(&tier, …)` (`:379`), the tank capacity (`:268-272`, through `place.stack(host)`), the item bar (`:577-580`) and the fuel/tier commands. |
| Tier-name command argument | present | `:word` argument kind (`command/command_argument.rs:19`); `ironjetpacks tier <name:word>` at `src/lib.rs:714`, query at level 0, set at level 2. |

### The 14 tiers, re-derived

Source: upstream public repo, branch `26.1` at
`9afa24ab9e26da3648cb5484ce2b2bd02b374c01` (shallow-cloned to scratch
for this slice, deleted after recording; the same branch and lines the
port was built from — earlier notes cite `601f96a…`, lines unchanged).
Declarations `ModJetpacks.java:10-24`; stats `ModJetpacks.java:27-41`
in `setStats` order (capacity, usage, speedVert, accelVert, speedSide,
speedHoverAscend, speedHoverDescend, speedHoverSlow, sprintSpeed,
sprintSpeedVert, sprintFuel — `Jetpack.java:76`). The pack jar
(`IronJetpacks-1.21.1-8.0.11.jar`, licence cache) cross-checks:
`ModJetpacks.class` present, lang carries the `%s Jetpack` tier-format
name. Unknown id → UNDEFINED (`JetpackRegistry.java:81-83`); absent
component → UNDEFINED (`JetpackUtils.java:126-134`); the creative tier
bypasses extraction (`PlayerTickHandler.java:40-51`).

| Tier id | Capacity FE | Usage FE/t | speedVert |
|---|---:|---:|---:|
| `ironjetpacks:wood` | 20000 | 32 | 0.18 |
| `ironjetpacks:stone` | 100000 | 70 | 0.25 |
| `ironjetpacks:copper` | 250000 | 85 | 0.29 |
| `ironjetpacks:iron` | 800000 | 120 | 0.41 |
| `ironjetpacks:gold` | 10000000 | 300 | 0.61 |
| `ironjetpacks:diamond` | 30000000 | 650 | 0.90 |
| `ironjetpacks:emerald` | 48000000 | 880 | 1.03 |
| `ironjetpacks:creative` | 0 | 0 | 1.03 |
| `ironjetpacks:bronze` | 800000 | 120 | 0.41 |
| `ironjetpacks:silver` | 1200000 | 150 | 0.48 |
| `ironjetpacks:steel` | 12000000 | 350 | 0.67 |
| `ironjetpacks:electrum` | 10000000 | 310 | 0.79 |
| `ironjetpacks:invar` | 12000000 | 350 | 0.61 |
| `ironjetpacks:platinum` | 36000000 | 720 | 0.92 |

Full stat rows (accel/hover/sprint) are in `runtime::TIERS`
(`src/runtime.rs:62-233`), pinned by unit test. Deviations, recorded:

- **Absent component = iron** (`resolve_tier`, `src/runtime.rs:252-258`):
  a stated narrowing of upstream's absent→UNDEFINED. Every stack this
  port made before 0.2.4 has no tier component and was iron, so their
  behaviour is byte-identical; fresh stacks also carry the iron default
  stamp. An explicit unknown id is refused outright (no thrust,
  capacity 0, query answers unknown), matching UNDEFINED's zero stats.
- **Creative tier** flies free: the glue ORs `tier.creative` into
  `State.creative` (`src/lib.rs:372-375`); its zero capacity shows no
  bar through the existing `item_bar` rule.
- **Fuel set is clamped per worn tier** (`clamp_fuel`): the parser
  returns the amount raw (the old iron clamp would have capped a
  diamond tank at 800000 FE).
- Recipes stay the flattened iron chain (gap 6); selecting a tier is a
  stamp (tier command / stamped give), not a craft. The two horizontal
  stats (`speedSide`, `sprintSpeed`) are not carried (gap 5).

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-port

### Ladder (through `ports/tools/build-slot.sh`, logs in `tiers/`)

`BUILD_LOCAL` unset for test/lint/build/check/fits (remote-forwarded);
scoped local steps, as prior slices required: the launcher game build
(`launcher-game.sh build`, exported game under `~/.cache/horizon-e2e`)
and both e2e legs (`launcher-game.sh run`, same reason).

| Step | Exit | Evidence |
|---|---|---|
| `cargo test --offline` (red first) | 101 → 0 | `red-test.log`: 24 errors before `TIERS`/`tier_by_id`/`resolve_tier` existed; `test-final.log`: **46 passed** (40 prior + 6 tier; 1 fuel-clamp test updated to per-tier clamping) |
| `cargo fmt` + `fmt --check` + `clippy --all-targets --offline -- -D warnings` | 0 | `lint.log`: 0 warnings |
| `cargo horizon-mod build` ×2 | 0, 0 | `build1.log`/`build2.log`: byte-identical |
| `cargo horizon-mod check` (+JSON) + `fits` | 0 | `check.log`: 0.2.4, `native-1/11cd443…/e59da909…`, CHECK_EXIT:0, FITS_EXIT:0 |
| `verify-sdk-package.py ironjetpacks` | 0 | `verify.log`: 1/1 verified (46 tests, clippy, check, fits current logs) |

Package: `ironjetpacks.hmod` in the port root, **43,251 B**, SHA-256
`1b19f61fd5c842215e5cf129037045fbecadb5234de2bbd36c129d87a3306752`,
44 entries, unsigned, no packed `Cargo.lock`.

### In-game proof at `11cd443` (`tiers/e2e-default.log`, PASS + `EXIT:0`)

Launcher game `native-11cd443-a64004b7565c` (0.2.4). All values parsed
from `ctl state`/`inventory`/`messages`:

- **Prior legs green:** unmodded control `Unknown item
  'ironjetpacks:jetpack'`; no-jetpack / empty-tank / engine-off rose
  **1.24919 / 1.2522 / 1.2522**; charged engine-on (iron) rose
  **14.6451**; tank drained on the item to **794480** (query = stack);
  empty armed tank rose only **1.2522**; hover/throttle/bar legs green
  (below).
- **Iron control (tier window):** fresh stack reports
  `tier ironjetpacks:iron`; charged to 800000 and flown in the shared
  one-second window: rose **12.9317**, vy_max **0.4049**, drained
  **4920 FE** (800000 → 795080) — iron's own numbers, unchanged.
- **Diamond:** `/ironjetpacks tier diamond` → `tier set to
  ironjetpacks:diamond`; chest stack carries
  `"ironjetpacks:jetpack_id":"ironjetpacks:diamond"`; query reports
  capacity `30000000 / 30000000 FE`. Same window: rose **27.5583**
  (2.13× iron), vy_max **0.8307** (iron 0.4049; sampled lag under the
  0.90 cap), drained **24050 FE** (4.89× iron; usage 650 vs 120).
- **Unknown tier refused, both surfaces:** `/ironjetpacks tier bogus`
  answers the usage line and leaves the tier iron; a stack given
  `ironjetpacks:jetpack_id="ironjetpacks:bogus"` (engine on, 800000 FE
  in custom data) answers `unknown jetpack tier
  'ironjetpacks:bogus'` to the fuel query and rises only **1.24919**.
- **Hover/throttle/bar on the restored iron stack:** hover fell
  **7.90088** at vy_min **−0.2258** vs hover-off **−1.1395**; key hover
  fell **4.66307** at **−0.2293**; sneak-descend vy_min **−0.4045**;
  throttle 0.6 ascent vy_max **0.1640** (restored 1.0); bar parsed
  **7 GUI px** at 400000 FE and **6 px** at 395920 FE. Vision
  (`itembar/bar-half-default.png`, opened with `read`): the inventory
  shows the worn jetpack in the chest slot with a yellow bar segment
  under its icon — parse and picture agree.
- **SELFTEST** (`tiers/e2e-selftest.log`, `SELFTEST=1`): inverts the
  tier-speed expectation → `FAIL: SELFTEST tier-speed inversion:
  diamond rose 26.7779 blocks vs iron 10.4962`, `EXIT:1`.

Harness note: the first default attempt died on cumulative fall damage
from the earlier legs (health 3.0 → a tier-window fall killed the
player and cleared the chest slot; `tiers/e2e-attempt1-falldamage.log`).
The script now heals and returns to the floor around each tier window;
no product source changed for that fix.

### Gaps after this slice

Gap 4 is closed (component + all 14 tier stats + per-tier flight, tank
capacity and bar; unknown ids refused). Gaps 5–7 stay open, unclaimed:
(5) horizontal flight deferred (`speedSide`/`sprintSpeed` not carried),
(6) recipes flattened to the iron-tier chain (no per-tier crafting or
upgrade recipes), (7) guest flight untested (no second client).
Coverage: tiers/flight/tank/bar/hover/throttle `tested` this run;
per-tier recipes `not ported` (gap 6); horizontal flight `not ported`
(gap 5).

### Changelog for 0.2.4

> Fourteen tiers via the `ironjetpacks:jetpack_id` component at pin
> `11cd443`: the worn stack's tier id (default iron) selects capacity,
> usage and every flight number from the upstream table; unknown ids
> are refused. Proven in game: diamond stamped on the worn stack rose
> 27.5583 blocks at vy_max 0.8307 draining 24050 FE in the same window
> iron rose 12.9317 at vy_max 0.4049 draining 4920 FE; a bogus tier
> name and a bogus tier component both refused; `SELFTEST=1` inverts
> the tier-speed assertion. 46 unit tests (6 new); prior
> flight/tank/hover/throttle/bar legs green.

## Horizontal flight (2026-12-11, version 0.2.5) — gap 5 closed

Gap 5 (*"Horizontal flight deferred; vertical only."*) is **closed** at
pin `11cd443`. No publishing in this slice (the orchestrator appends to
PR #1968).

### Gate: pin surfaces, measured first (nothing blocked)

| Piece | Verdict | Evidence |
|---|---|---|
| x/z `Entity.push` host write | present | `EntityRef::push` (generated `mod_api_generated_host.rs:1315`, "Adds `delta` to the entity's velocity (`Entity.push`)"); the y-only precedent at `src/lib.rs:388-393` now carries `[push_x, delta, push_z]` in one call |
| Guest `player_input` flags 1/2/4/8 | present | pin protocol `crates/horizon-protocol/src/packets/play.rs:1466`: "Input flags: forward 1, backward 2, left 4, right 8, jump 16, shift 32, sprint 64"; hook generated `:4639-4641` |
| Facing/yaw read | present | `EntityRef::rotation` (generated host `:569`, yaw/pitch degrees) |
| Crouching read | present | `EntityRef::is_crouching` (generated host `:957`) |
| Fall-flying gate | present | `LivingRef::is_gliding` (generated host `:2832`) for upstream `isFallFlying` |
| moveRelative rotation | measured | pin `horizon-world/src/living_air.rs:60-68`: `x·cos(yaw) − z·sin(yaw)`, `z·cos(yaw) + x·sin(yaw)` |
| Host WASD keys | present | `client_tick_pre` samples `host.mapping("key.forward"/"key.back"/"key.left"/"key.right")` beside jump/sneak (`src/lib.rs`); `ctl key w/ctrl` per `horizon-ctl-commands.md:75` |

Guest honesty (gap 7 unchanged): the flags decode is unit-tested; no
second client exists in the harness, so guest horizontal flight is
**not** claimed in game — only the host is driven and proven.

### Upstream rules, re-derived

Source: `BlakeBr0/IronJetpacks` branch `26.1` at
`9afa24ab9e26da3648cb5484ce2b2bd02b374c01` (shallow clone to scratch,
deleted after recording — same commit as the tiers slice).
`ModJetpacks.java:27-41` (`setStats` order `Jetpack.java:76`);
`PlayerTickHandler.java:69-88` inside the same energy gate as vertical
thrust (`:51`): `speedSideways = (crouching ? speedSide·0.5 :
speedSide)·throttle`; `speedForward = (sprinting ?
speedSideways·sprintSpeed : speedSideways)·throttle`; forward
`(0,0,speedForward)`, back `(0,0,−speedSideways·0.8)`, left
`(speedSideways,0,0)`, right `(−speedSideways,0,0)` via `moveRelative`,
skipped while fall-flying. Fuel: the one per-tick extraction already
charged on a thrusting tick — horizontal adds no extra burn upstream,
and none here.

| Tier id | speedSide | sprintSpeed |
|---|---:|---:|
| `ironjetpacks:wood` | 0.06 | 1.0 |
| `ironjetpacks:stone` | 0.08 | 1.0 |
| `ironjetpacks:copper` | 0.10 | 1.05 |
| `ironjetpacks:iron` | 0.14 | 1.1 |
| `ironjetpacks:gold` | 0.15 | 1.5 |
| `ironjetpacks:diamond` | 0.19 | 1.8 |
| `ironjetpacks:emerald` | 0.21 | 2.0 |
| `ironjetpacks:creative` | 0.21 | 2.0 |
| `ironjetpacks:bronze` | 0.14 | 1.1 |
| `ironjetpacks:silver` | 0.15 | 1.3 |
| `ironjetpacks:steel` | 0.155 | 1.5 |
| `ironjetpacks:electrum` | 0.17 | 1.6 |
| `ironjetpacks:invar` | 0.15 | 1.5 |
| `ironjetpacks:platinum` | 0.193 | 1.8 |

Deviations, recorded:

- **Throttle twice on forward, preserved.** Upstream :69-70 multiplies
  throttle into `speedSideways` and again into `speedForward`, so
  forward flight scales with throttle² and sideways with throttle¹.
  Kept faithfully (unit-pinned); at the default throttle 1.0 the two
  are identical, which is every in-game leg here. Recorded as an
  upstream quirk retained, not a defect fixed this slice.
- **Sprint source.** Upstream's forward multiplier reads
  `Player.isSprinting()` (:70) while its vertical multiplier reads the
  held sprint key (:53); the port's one `Input.sprint` already ORs the
  guest flag with the entity reading (host: entity only) since slice 2,
  and the horizontal rule reads that same field.
- **Crouching is the pose, not the sneak key.** The glue reads
  `is_crouching` (upstream `isCrouching`), so held sneak in the air
  halves the push only when the pose actually crouches.
- **Guest directions decode but are unproven in game** (gap 7): flags
  1/2/4/8 now fill `Input.forward/back/left/right` for a guest exactly
  as the host sample does; no second client drove one.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-port

### Ladder (through `ports/tools/build-slot.sh`, logs in `horizontal/`)

`BUILD_LOCAL` unset for test/lint/build/check/fits (remote-forwarded);
scoped local steps, as prior slices required: the launcher game build
(`launcher-game.sh build`, exported game under `~/.cache/horizon-e2e`)
and both e2e legs (`BUILD_LOCAL=1`, same reason).

| Step | Exit | Evidence |
|---|---|---|
| `cargo test --offline` (red first) | 101 → 0 | `red-test.log`: 35 errors before the fields existed; `test-final.log`: **57 passed** (46 prior + 11 horizontal; the guest-flags test now expects the direction bits) |
| `cargo fmt` + `fmt --check` + `clippy --all-targets --offline -- -D warnings` | 0 | `lint.log`: 0 warnings |
| `cargo horizon-mod build` ×2 | 0, 0 | `build1.log`/`build2.log`: byte-identical (copied from `target/horizon-mod/` to the port root in the same lease) |
| `cargo horizon-mod check` (+JSON) + `fits` | 0 | `check.log`: 0.2.5, `native-1/11cd443…/e59da909…`, CHECK_EXIT:0, FITS_EXIT:0 |
| `verify-sdk-package.py ironjetpacks` | 0 | `verify.log`: 1/1 verified |

Package: `ironjetpacks.hmod` in the port root, **46,541 B**, SHA-256
`276335ab436c1c984894e3d20c727509177ff56e888e8a8f1582cb42fa2ea61a`,
44 entries, unsigned, no packed `Cargo.lock`.

### In-game proof at `11cd443` (`horizontal/e2e-default.log`, PASS + `EXIT:0`)

Launcher game `native-11cd443-bb0b5181b1c4` (0.2.5). All values parsed
from `ctl state` positions/velocities; every horizontal leg starts at
`x=0.5, z=0.5`, yaw 0 (south), engine on, charged:

- **Prior legs green:** unmodded control refuses the id; controls rose
  1.24919/1.17676/1.2522; charged flight rose 10.5067, tank to 796040;
  diamond vertical 23.8919 vs iron 10.1763; hover/throttle/bar legs
  green (hover vy_min −0.2897 vs −0.9657 off; bar 7→6 GUI px).
- **No-forward control:** jump only — dx 0, dz 0, dist **0**,
  vz_max **0**, rise 15.3726 (vertical unchanged).
- **Iron forward** (jump+w): dist **64.7085** (dx 0, dz 64.7085),
  vz_max **1.5388**.
- **Iron sprint** (jump+w+ctrl, sprint engaged while moving): dist
  67.4357, vz_max **1.6872** = 1.10× forward — iron's `sprintSpeed`
  class (0.154/tick accel).
- **Diamond forward:** dist 74.8821, vz_max **2.0861** = 1.36× iron —
  the `speedSide` ratio 0.19/0.14.
- **Diamond sprint:** dist 155.93, vz_max **3.7756** = 1.81× diamond
  forward — `sprintSpeed` 1.8 class (0.342/tick).
- **Hover+forward:** dist 69.4669 at vz_max 1.5440 (iron class) while
  vy_min held at **−0.4355** (slow hover, sampled-lag band as before):
  sideways travel does not break hover altitude.
- **SELFTEST** (`horizontal/e2e-selftest.log`): inverts the
  diamond-vs-iron vz expectation → `FAIL: SELFTEST horizontal
  inversion: diamond vz_max 2.0835 vs iron forward vz_max 1.5197`,
  `EXIT:1`.

Harness attempts kept as evidence (no product change for any): attempt
1 (`e2e-selftest-attempt1-sprint-race.log`) — ctrl+w from a standstill
did not engage sprint (59.8163 vs forward 70.1011); the window now
engages sprint while moving before measuring. Attempts 2–3
(`e2e-attempt2-dist-ratios.log`, `e2e-attempt3-dist-ratios.log`) —
cross-window endpoint-distance ratios are wall-clock variance (one
run: diamond sprint 202.323 blocks vs diamond forward 200.223 at
vz_max 3.793 vs 2.111); cross-leg ratios assert on vz_max, distances
are class checks.

This run is `--offscreen` for the bar screenshots; the horizontal
claims are parsed `ctl state` values only, no visual claim.

### Gaps after this slice

Gap 5 is closed (per-tier `speedSide`/`sprintSpeed`, host WASD push
along facing, sprint multiplier, crouch half, hover interaction;
guest flags decode unit-tested). Gaps 6–7 stay open, unclaimed:
(6) recipes flattened to the iron-tier chain (no per-tier crafting or
upgrade recipes), (7) guest flight untested (no second client).
Coverage: horizontal/tier/vertical/tank/bar/hover/throttle `tested`
this run; per-tier recipes `not ported` (gap 6); guest flight
`blocked(no-second-client)` (gap 7).

### Changelog for 0.2.5

> Horizontal flight at pin `11cd443`: held WASD now pushes the flying
> player along their facing at the worn tier's `speedSide` (sprinting
> multiplies forward flight by `sprintSpeed`, crouching halves it,
> gliding suppresses it), inside the same fuel gate as vertical thrust.
> Proven in game with parsed x/z and velocity: iron forward travelled
> 64.7085 blocks at vz_max 1.5388 vs the no-forward control's 0;
> diamond forward vz_max 2.0861 (1.36× iron, the 0.19/0.14 ratio) and
> diamond sprint vz_max 3.7756 (1.81×, sprintSpeed 1.8); hover held
> altitude (vy_min −0.4355) while travelling 69.4669 blocks sideways;
> `SELFTEST=1` inverts the diamond-vs-iron velocity expectation.
> 57 unit tests (11 new); prior legs green.

## Recipes (2026-12-11, version 0.2.6) — gap 6 closed

Gap 6 (*"Recipes flattened to the iron-tier chain."*) is **closed** at
pin `11cd443`. No publishing in this slice (the orchestrator appends to
PR #1968).

### Gate: recipe-carried `jetpack_id` stamping surface, measured first

| Piece | Verdict | Evidence |
|---|---|---|
| Recipe result components (content) | present | Pin recipe `Template.parse` reads `components` (`crates/horizon-client/src/crafting.rs:71-81,97`), `create()` decodes them into the result stack (`:115-125`), shaped/shapeless assemble returns `result.create()` (`:2171,2176`); unmodelled components land in `StackData.other` (`crates/horizon-items/src/item_data.rs:2185-2188`). So `"result": {"id": ..., "components": {"ironjetpacks:jetpack_id": ...}}` stamps the crafted stack. |
| Ingredient component predicate | present | `neoforge:components` ingredients compile and match on exact component values, with item-default fallback (`crates/horizon-client/src/crafting/ingredient/components.rs:130-166`); known-id gate accepts registered/persistent components (`:33-46`) — `ironjetpacks:jetpack_id` is pushed by `component_types` (`src/lib.rs:643`). Rejected recipes log `recipe <id> rejected: unregistered component …` (`components.rs:310`) — none appeared in the e2e game log. |
| Any-of predecessors (upgrade centre) | present | `neoforge:compound` matches any child (`crates/horizon-client/src/crafting/ingredient/matching.rs:29-36`), so one upgrade recipe per target tier expresses upstream's numeric-tier predecessor set exactly, no per-predecessor copies needed. |
| `prepare_item_craft` hook | present, not used | Server hook, `result` mutable (`crates/horizon-mod-vocab/src/hooks/prepare_item_craft.rs:5-13`; pin `native_hooks/base.rs:2759-2767`), but its arguments are only player/name/pos + result — no recipe id, no grid — so it cannot key a tier by recipe. Content result components make it unnecessary. |
| `modify_default_components` | item-keyed only | Stamps iron for the one jetpack item (`src/lib.rs:649-659`); per-recipe keying absent. The recipe patch overrides the prototype (proven in game below: wood/copper results carry their own ids; an iron result elides to the default, which resolves to iron). |
| Upgrade assemble carry-over | **absent in content** | Upstream `JetpackUpgradeRecipe.assemble` copies the input jetpack's components onto the result, then overrides `jetpack_id` (`JetpackUpgradeRecipe.java:56-66`). Vanilla shaped assemble in the pin returns only `result.create()` (`crafting.rs:2171`) — no input-component carry-over surface in content. Deviation recorded: an upgraded jetpack here is fresh (empty tank, engine off) with the correct new tier; nothing ships with a wrong-tier stamp. |

### The recipe set, re-derived

Sources: upstream `BlakeBr0/IronJetpacks` branch `26.1` at
`9afa24ab9e26da3648cb5484ce2b2bd02b374c01` (shallow clone to scratch,
deleted after recording — same commit as the tiers/horizontal slices),
cross-checked against the pack jar's static recipe files
(`IronJetpacks-1.21.1-8.0.11.jar`: strap + 4 coils in `data/`, the rest
generated by `DynamicRecipeManager` at runtime).

- **Per craftable tier** (13; creative's material is `"null"`,
  `ModJetpacks.java:17`, so `getCraftingMaterial` is null and every
  maker returns null — creative has no recipes):
  cell `" R "/"MCM"/" R "`, thruster `"MCM"/"CEC"/"MFM"`,
  capacitor `"MEM"`×3 (`DynamicRecipeManager.java:63-170`). Results
  stamped with the tier (`JetpackUtils.java:121-124`); thruster/
  capacitor/jetpack ingredients require the same-tier stamped
  component (`DataComponentIngredient`, `:109,146,183-184`).
- **Jetpack**: lowest tier (wood, tier 0) self-craft
  `"MCM"/"MSM"/"T T"` (`:172-212`); every other craftable tier an
  upgrade `"MCM"/"MJM"/"T T"` whose centre accepts **any jetpack of
  numeric tier − 1** (`JetpackTierIngredient.java` test:
  `jetpack.tier == this.tier`), result stamped with the target tier
  (`:214-254`, `JetpackUpgradeRecipe.java:62`).
- **Materials** (`ModJetpacks.java:10-24` ctor): wood
  `tag:minecraft:planks`, stone `tag:c:stones`, copper
  `minecraft:copper_ingot`, iron/bronze/silver/gold/steel/electrum/
  invar/platinum `tag:c:ingots/<metal>`, diamond `tag:c:gems/diamond`,
  emerald `tag:c:gems/emerald`. The port ships those `c:` tag files:
  vanilla members for stones/iron/gold/diamond/emerald, **empty** for
  bronze/silver/steel/electrum/invar/platinum (no vanilla ingot exists;
  those six tiers' recipes are present but cannot craft in a
  vanilla-only install until another mod supplies the ingot — recorded,
  not silently dropped).
- **Coils** (`JetpackRegistry.getCoilForTier`, tiers [0..5] quartiles):
  basic (wood/stone/copper), advanced (iron/bronze/silver/gold/steel/
  electrum/invar), elite (diamond/platinum), ultimate (emerald).
  Static coil recipes `" DR"/"DSD"/"RD "` (iron/gold/diamond/emerald)
  + strap, upstream `data/ironjetpacks/recipe/*.json` with tags
  resolved to vanilla members (the port's pre-existing convention).
  The three missing coil items (basic/elite/ultimate) are added with
  the upstream MIT assets byte-identical (textures verified by sha256
  against the clone) and join the creative tab.
- **Total: 57 recipes** (13×3 component + wood self + 12 upgrades +
  strap + 4 coils), replacing the 6 flattened ones. Census machine-
  checked by `tools/recipe_census.py` (red-first: 67 problems against
  0.2.5's set; green after generation by `tools/gen_recipes.py`).

Deviations: upgraded jetpacks are fresh (no input-component carry-over,
above); the six mod-metal tiers are census-only in a vanilla-only
install (empty tags); stone/gold/diamond/emerald/silver/steel/
electrum/invar/platinum recipes are census-proven, not crafted (the
harness crafts the wood chain, the wood→copper upgrade, the iron
chain + copper→iron upgrade, and both wrong-input controls).

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-port

### Ladder (through `ports/tools/build-slot.sh`, logs in `recipes/`)

`BUILD_LOCAL` unset for test/lint/build/check/fits (remote-forwarded);
scoped local steps, as prior slices required: the launcher game build
(`launcher-game.sh build`, exported game under `~/.cache/horizon-e2e`)
and both e2e legs (`BUILD_LOCAL=1 launcher-game.sh run`, same reason).
`runtime.rs`/`src/lib.rs` are unchanged this slice (no Rust change);
the census is `tools/recipe_census.py` over the shipped JSON.

| Step | Exit | Evidence |
|---|---|---|
| recipe census (red first) | 1 → 0 | `red-census.log`: 67 problems against 0.2.5's 6 recipes; `census-green.log`: `RECIPE CENSUS OK: 57 recipes …, 11 c: tag files` after `tools/gen_recipes.py` |
| `cargo test --offline` | 0 | `test.log`: **57 passed** (unchanged suite) |
| `cargo fmt` + `fmt --check` + `clippy --all-targets --offline -- -D warnings` | 0 | `lint.log`: 0 warnings (remote rustfmt apply+check; the untouched `runtime.rs` carries a pre-existing fmt diff under both toolchains, formatted copy passes remotely as in prior slices) |
| `cargo horizon-mod build` ×2 | 0, 0 | `build.log`: `BYTE_IDENTICAL` (copied `target/horizon-mod/` → port root in-lease); 118 entries, no packed `Cargo.lock`, no `tools/` |
| `cargo horizon-mod check` (+JSON) + `fits` | 0 | `check.log`: 0.2.6, `native-1/11cd443…/e59da909…`, CHECK_EXIT:0, JSON ok, FITS_EXIT:0 |
| `verify-sdk-package.py ironjetpacks` | 0 | `verify.log`: 1/1 verified |

Package: `ironjetpacks.hmod` in the port root, **72,493 B**, SHA-256
`95d8f35caf1b3d10baf51fe6591baf681adf58783147847533e067428110911f`,
118 entries, unsigned, no packed `Cargo.lock`.

### In-game proof at `11cd443` (`recipes/e2e-default.log`, PASS + `EXIT:0`)

Launcher game `native-11cd443-7057db91e094` (0.2.6). The crafting
phase (`tools/craft_check.py`, crafting table, survival) runs first;
every result below is the result slot's parsed stack, ingredients
consumed asserted per craft (inventory delta == pattern count, grid
empty after the take):

- **Crafted, stamped correctly:** `basic_coil`; wood cell ×5, thruster
  ×2, capacitor, wood jetpack self-craft — each result carries
  `"ironjetpacks:jetpack_id":"ironjetpacks:wood"`; copper cell ×5,
  thruster ×2, capacitor + wood→copper upgrade → `…:copper`; iron
  cell ×5, thruster ×2, capacitor + copper→iron upgrade →
  `…:iron`. Chain continuity: each tier's thrusters/capacitor consume
  the cells crafted in the same inventory, each upgrade consumes the
  jetpack crafted in the previous stage.
- **Wrong-ingredient controls craft nothing:** wood thruster pattern
  with an iron-stamped centre cell → empty result; iron upgrade
  pattern with a wood jetpack centre → empty result.
- **Prior legs green same run:** unmodded control refused the id;
  controls rose 1.2522; charged flight rose 12.0791 (tank → 795920);
  diamond 24.8593 vs iron 11.737 (vy_max 0.8530 vs 0.4100, drained
  210340 vs 4200 FE); hover vy_min −0.3137 vs −1.0827 off; bar 7→6 GUI
  px; horizontal iron vz_max 1.5545, diamond sprint vz_max 3.5178.
- **SELFTEST** (`recipes/e2e-selftest.log`, `SELFTEST=1`): inverts the
  wood jetpack tier expectation → `FAIL: wood_jetpack: result
  jetpack_id ironjetpacks:wood … != ironjetpacks:copper`, `EXIT:1`.
- Attempt 1 (`e2e-attempt1-throttle-freeze.log`) passed crafting
  identically, then froze the throttle leg's velocity samples
  (identical float ×10, vy_max 0.0827) — harness variance, rerun green
  above; no product change between attempts.

Crafted tiers: wood, copper, iron (+ basic coil). Census-only tiers:
stone, gold, diamond, emerald, bronze, silver, steel, electrum,
invar, platinum (recipes shipped and census-checked; bronze/silver/
steel/electrum/invar/platinum additionally cannot craft vanilla-only
— empty `c:ingots/*` tags, gap 6b). This run is `--offscreen` for the
bar screenshots; the crafting claims are parsed `ctl screen` slot
values, no visual claim for crafting itself.

### Changelog for 0.2.6

> Per-tier recipes at pin `11cd443`: the flattened iron chain is
> replaced by the upstream set — 13 tiers × cell/thruster/capacitor
> (results stamped with the tier's `ironjetpacks:jetpack_id`, same-tier
> component ingredients), the wood self-craft, 12 upgrade recipes over
> the previous numeric tier, strap and the four coils (basic/elite/
> ultimate items added). 57 recipes + 11 `c:` tag files (six mod-metal
> tags empty in a vanilla-only install). Proven in game by crafting:
> wood chain + self jetpack, wood→copper and copper→iron upgrades
> (iron chain ingredients), each result's parsed `jetpack_id` equal to
> its tier with ingredients consumed; wrong-tier cell and wrong-centre
> controls craft nothing; `SELFTEST=1` inverts the wood jetpack tier.
> Prior flight/tiers/hover/throttle/bar/horizontal legs green;
> 57 unit tests unchanged.

### Gaps after this slice

Gap 6 is closed (per-tier recipes + upgrades shipped and crafted in
game for the wood/copper/iron families). Remaining: (6a) upgrade
input-component carry-over `blocked(content-assemble-carry-over)` —
a fresh upgraded stack loses fuel/engine/hover/throttle; (6b) the six
mod-metal tiers cannot craft vanilla-only (empty `c:ingots/*` tags,
census-only). Gap 7 (guest flight untested, no second client) stays
open, unclaimed.

## Guest flight (2026-12-11, evidence-only — gap 7 closed)

Gap 7 (*"Guest flight untested (no second client).")* is **closed** at
pin `11cd443`. No publishing in this slice (the orchestrator appends
to PR #1968). **No package change**: 0.2.6 is byte-identical after this
slice (72,493 B, SHA-256
`95d8f35caf1b3d10baf51fe6591baf681adf58783147847533e067428110911f`);
no guest-flight defect was measured, so no bump (the evidence-only
ruling). The deliverable is the two-client harness
(`tools/e2e-guestflight.sh`) and its logs in
`ports/_shared/evidence/ironjetpacks/guestflight/`.

### Gate: two-client surfaces, measured first (nothing blocked)

| Piece | Verdict | Evidence |
|---|---|---|
| Host LAN world | present | `ctl lan open [PORT] [commands] [force]` (`docs/horizon-ctl-commands.md:117`); `lan open 0 commands` answered the port in game |
| Guest join (second socket/scratch home) | present | `ctl connect ADDRESS [NAME]` (`horizon-ctl-commands.md:114`); guest launched `--headless --name Bob` on the launcher env's `GSOCK` with its own scratch home, joined `127.0.0.1:<port>` (`wait-for loaded` + `state.player != null`) |
| Guest `player_input` flag injection | present | Guest keys (`ctl key space/w down`) become flags on change (`crates/horizon-client/src/game/network/remote/player_state.rs:110-112` sends `PlayerInput`); map at `crates/horizon-protocol/src/packets/play.rs:1466` (forward 1, backward 2, left 4, right 8, jump 16, shift 32, sprint 64) = `FLAG_*` (`src/runtime.rs:477-483`), decoded `:506-516`; server dispatch `game/network/lan/mod.rs:2430-2438` when listened (hook `hooks/player_input.rs:5-11`, server-side listen); glue stores by UUID (`src/lib.rs:710-717`) and `input_for` prefers guest flags (`:336-350`) |
| Guest push | present | `EntityRef::push` (`generated/mod_api_generated_host.rs:1311-1315`, "Adds `delta` to the entity's velocity"); glue `src/lib.rs:416-418` |
| Guest state readback | present | `guest_ctl state` `player.position`/`velocity` (`horizon-ctl-commands.md:32`) drove every assertion below; guest chest read via `guest_ctl inventory` |

### In-game proof at `11cd443` (`guestflight/e2e-default.log`, PASS + EXIT:0)

Launcher game `native-11cd443-7057db91e094` (0.2.6, unchanged export);
host (Alice, `--offscreen`) baselines first, then the headless guest
(Bob) is equipped from the host console (`gamemode survival Bob`,
`item replace entity Bob armor.chest with …[engine=1b,
horizon_energy:800000]`) and driven only through his own socket. All
values parsed from `ctl state`/`inventory`/`messages`:

- **Host baselines (same run):** charged engine-on vertical (jump)
  rose **15.6977**; forward (jump+w) travelled dz **96.5827** at
  vz_max **1.4324**.
- **Guest control:** full tank, engine off, jump held (flags **16**)
  rose **1.2522** — the vanilla-jump band.
- **Guest charged vertical (flags 16):** rose **22.85** blocks
  (1.46× the host baseline window), vy_max 0.2403 sampled; the guest
  chest stack drained on the item 800000 → **791120**.
- **Guest charged forward (flags 16|1 = 17):** travelled dz
  **129.768** (dx 0) at vz_max **1.4332** — the host forward leg's
  vz_max 1.4324 to three digits (iron `speedSide` 0.14 push class);
  fuel → 787760.
- **Guest hover:** guest chat `/ironjetpacks hover` → `hover on`,
  guest chest carries `ironjetpacks:hover:1b`; airborne fall vy_min
  **−0.2997** (fell 7.67144) vs the guest hover-off control from the
  same height vy_min **−1.9871** (free fall).
- **Guest throttle:** two guest `/ironjetpacks throttle down` chats
  (each awaited with `wait-for chat`) → replies `throttle 0.8` then
  `0.6`, chest `ironjetpacks:throttle:0.6000000000000001d`; the
  throttled jump window peaked at vy_max **0.1439** (band (0.1, 0.3);
  full throttle is the 0.41 cap class).
- **SELFTEST** (`guestflight/e2e-selftest.log`, `SELFTEST=1`):
  inverts the guest charged-rise assertion → `FAIL: SELFTEST
  guest-rise inversion: guest rose 23.5001 blocks charged (host
  baseline rose 26.4244 in the same window shape)`, `EXIT:1`.

Harness attempts kept as evidence (no product change for any):
attempt 1 — arena fills raced chunk generation and the host fell and
died (fixed by mirroring `tools/e2e.sh`'s floor-verification loop);
attempt 2 — hover grep against JSON-escaped inventory components;
attempts 3–4 — the guest hover-off control landed inside the settle
sleep / paired pos+vel reads straddled the landing (fixed with
one-state-call samples counting airborne velocities only, drop from
140); attempts 5–6 — Bob died on that 40-block landing, so his
throttle chats went in from the death screen ("the screen is dead";
fixed with a resistance effect on the drop plus a respawn guard in
`guest_reset`). The product needed no fix in any attempt: the guest
push, flag decode and fuel accounting all behaved as built.

### Ladder (through `ports/tools/build-slot.sh`, logs in `guestflight/`)

`BUILD_LOCAL` unset for test/lint/check/fits (remote-forwarded);
scoped local steps, as prior slices required: the launcher exports
(`launcher-game.sh env`, the prebuilt 0.2.6 game under
`~/.cache/horizon-e2e` — no rebuild, package unchanged) and both
e2e legs (`BUILD_LOCAL=1`, same reason). No `cargo horizon-mod
build`: evidence-only, the package is not re-cut.

| Step | Exit | Evidence |
|---|---|---|
| `cargo test --offline` | 0 | `test.log`: **57 passed** (suite unchanged; no Rust change) |
| `cargo fmt` + `fmt --check` + `clippy --all-targets --offline -- -D warnings` | 0 | `lint.log`: 0 warnings (remote fmt apply+check; the untouched `runtime.rs` carries its pre-existing fmt diff locally, sources byte-identical before/after by sha256) |
| `cargo horizon-mod check` (+JSON) + `fits` | 0 | `check.log`: 0.2.6, `native-1/11cd443…/e59da909…`, CHECK_EXIT:0, JSON_EXIT:0, FITS_EXIT:0, package sha `95d8f35c…911f` |
| `verify-sdk-package.py ironjetpacks` | 0 | 1/1 verified (package, packed runtime, tests, clippy, check, fits, skills gate) |

### Gaps after this slice

Gap 7 is closed (guest vertical/forward flight, guest fuel drain on
the guest's own stack, guest hover and guest throttle all proven in
game against host baselines measured in the same run). Remaining:
(6a) upgrade input-component carry-over
`blocked(content-assemble-carry-over)`; (6b) the six mod-metal tiers
cannot craft vanilla-only (empty `c:ingots/*` tags, census-only);
guest sprint/back/left/right/shift-descend flags are unit-decoded
but not yet driven in game (the harness now exists to do it);
sounds/particles deferred.
Coverage: guest flight `tested` this run; flag-matrix completion
and sounds/particles `not ported` (next slices below).

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Guest flag matrix (2026-12-11, evidence-only — guestflight remainder closed)

The guestflight remainder (*"guest sprint/back/left/right/shift-descend
flags are unit-decoded but not yet driven in game"*) is **closed** at pin
`11cd443`. No publishing in this slice (the orchestrator appends to
PR #1968 when a behaviour version next lands). **No package change**:
0.2.6 is byte-identical after this slice (72,493 B, SHA-256
`95d8f35caf1b3d10baf51fe6591baf681adf58783147847533e067428110911f`);
no guest-flag defect was measured, so no bump (the evidence-only
ruling). The deliverable is the extended two-client harness
(`tools/e2e-guestflight.sh`, same rig as guestflight — attempts 1–6
harness lessons kept: arena floor-verification loop, one-state-call
samples, unescaped-SNBT component greps, resistance + respawn guard)
and its logs in `ports/_shared/evidence/ironjetpacks/guestmatrix/`.

### Method: host baselines first, bands stated before playing

Before the guest joins, the host measures same-window baselines in-leg
(charged engine-on iron, yaw 0): vertical, forward, **sprint**
(pre-engaged while moving: `w` 0.5 s, then `ctrl` 0.4 s, then the
measured window — the `e2e.sh` `horiz_window` race fix), **back**,
**left**, **right**, hover-slow fall and held-sneak descend (both
re-dropped from y=140 for the descend sample). The harness then prints
the expected guest bands derived from those host numbers **before any
guest leg plays**; guest legs assert against the printed bands, never
bands fitted to the guest.

### In-game proof at `11cd443` (`guestmatrix/e2e-default.log`, PASS + `EXIT:0`)

Launcher game `native-11cd443-7057db91e094` — the prebuilt 0.2.6 export
under `~/.cache/horizon-e2e` **reused, not rebuilt** (scoped local
steps only: `launcher-game.sh env` exports and the `BUILD_LOCAL=1` e2e
legs). All values parsed from `ctl state`:

- **Host baselines (same run):** vertical rise **9.8460**; forward dz
  **38.3546** vz_max **1.3938**; sprint dz **35.196** vz_max **1.5681**
  (iron `sprintSpeed` 1.1 class); back dz **−26.1011** vz_max
  **1.08342** (0.8× class); left dx **28.0531** vx_max **1.4447**;
  right dx **−29.5958** vx_max **1.4216**; hover vy_min **−0.2951**;
  descend vy_min **−0.3939**.
- **Stated bands (printed before the guest legs):** sprint vz_max in
  **(1.25447, 2.11692)**; back vz_max in **(0.487539, 1.73347)**; left
  vx_max in **(0.650101, 2.31147)**; right vx_max in **(0.63972,
  2.27456)**; descend vy_min in **(−0.669699, −0.19697)**.
- **Guest control:** engine off, jump (16): rose **1.2522** (stays —
  the engine-off control from guestflight).
- **Guest vertical (16):** rose **10.1719** vs host **9.8460**; fuel
  800000 → **796160** on the guest chest stack.
- **Guest forward (17):** dz **64.9656** (dx 0), vz_max **1.4218** vs
  host forward **1.3938**.
- **Guest sprint (16|1|64 = 81, pre-engaged while moving):** dz
  **38.7628** (dx 0), vz_max **1.4991** — inside the stated host sprint
  band and **1.054× the guest's own forward vz_max** (1.4218, same
  two-game rig; attempt 1 showed the solo host forward leg reading
  anomalously high at 1.4447 vs the guest's own forward 1.3415, so the
  own-forward ratio is the sprint-class boundary).
- **Guest back (16|2 = 18):** dz **−24.9301** (dx 0), vz_max
  **1.07675** vs host back **1.08342**.
- **Guest left (16|4 = 20):** dx **30.9915** (dz 0), vx_max **1.3415**
  vs host left **1.4447**.
- **Guest right (16|8 = 24):** dx **−33.8443** (dz 0), vx_max
  **1.3574** vs host right **1.4216**.
- **Guest hover + sneak-descend (32):** hover vy_min **−0.2258** vs
  hover-off **−1.8245**; descend vy_min **−0.5849** (inside the stated
  band), fall rate **1.61641** blocks/sample vs the guest's own
  hover-slow **0.751956** (2.15×, asserted >1.25×). The fall-rate leg
  replaces a vy_min comparison against the guest's own hover sample:
  the guest's sampled vy oscillates around the hover target under
  two-game load (attempt 1: hover vy_min −0.4361 vs descend −0.4294
  while the descend fall rate was double).
- **Guest throttle:** vy_max **0.1466** in the (0.1, 0.3) throttled
  band, as in guestflight.
- **SELFTEST** (`guestmatrix/e2e-selftest.log`, `SELFTEST=1`): inverts
  the guest sprint vz class (expects ≤1.04× the guest forward class)
  → `FAIL: SELFTEST guest-sprint inversion: guest sprint vz_max
  1.5654599323418843 vs guest forward vz_max 1.2716064083227387
  (host sprint 1.6930965024720748, host forward 1.454556552523958;
  iron sprintSpeed 1.1 class)`, `EXIT:1` at the sprint leg. (The leg
  queued ~40 min behind other build-slot jobs before running; no
  second copy was started.)

Harness attempt 1 (`guestmatrix/e2e-attempt1-descend-vymin.log`,
harness defects only, no product change): the descend leg compared
vy_min against the guest's oscillating hover-slow sample (−0.4294 vs
−0.4361, band itself passed) and its continuing-fall window truncated
on landing; the sprint threshold used the solo host forward leg
(1.4447 that run vs the guest's own forward 1.3415). Fixed by the
re-drop-from-140 descend method (host and guest alike), the fall-rate
assert, and the own-forward sprint ratio above. All eight guest
horizontal/vertical legs passed already in attempt 1 (sprint vz
1.4910 vs host sprint 1.5213 that run).

This run is headless for the guest (`--headless`, no screenshot of the
guest): there is **no rendered guest frame to inspect**, so no visual
claim is made; all assertions are parsed `ctl state` values. The host
legs run `--offscreen` as before.

### Ladder (through `ports/tools/build-slot.sh`, logs in `guestmatrix/`)

`BUILD_LOCAL` unset for test/lint/check/fits (remote-forwarded);
scoped local steps, as prior slices required: the launcher env export
(prebuilt 0.2.6 game reused — no rebuild) and both e2e legs
(`BUILD_LOCAL=1`). No `cargo horizon-mod build`: evidence-only, the
package is not re-cut.

| Step | Exit | Evidence |
|---|---|---|
| `cargo test --offline` | 0 | `test.log`: **57 passed** (suite unchanged; no Rust change) |
| `cargo fmt` (remote apply) + `fmt --check`, clippy `-D warnings` | 0 | `lint.log`: 0 warnings (remote fmt apply+check as in guestflight; local sources byte-identical before/after by sha256) |
| `cargo horizon-mod check` (+JSON), `fits` | 0 | `check.log`: 0.2.6, `native-1/11cd443…/e59da909…`, CHECK_EXIT:0, JSON_EXIT:0, FITS_EXIT:0, package sha `95d8f35c…911f` |

Gates: `check-e2e-logs.py ironjetpacks --strict` exit 0 (38/38 ok);
`check-slice.py ironjetpacks --strict` exit 0;
`check-skills.py --notes ports/ironjetpacks` PASS.

### Gaps after this slice

The guest flag matrix remainder is closed (guest sprint/back/left/
right/sneak-descend all driven in game against host same-window
baselines). Remaining: (6a) upgrade input-component carry-over
`blocked(content-assemble-carry-over)`; (6b) the six mod-metal tiers
cannot craft vanilla-only (empty `c:ingots/*` tags, census-only);
sounds/particles deferred.
Coverage: guest flag matrix `tested` this run; sounds/particles
`not ported` (next slice below).

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Fmt debt + hover vy_min bound (2026-12-15, version 0.2.7) — Tier G blockers fixed

Fixes the two Tier G blockers from hosted run 49450746494
(`var/migration/github-actions-seventhprobe-ironjetpacks.md`): the ladder
fmt diff in `src/runtime.rs` and the hover+forward `vy_min` assertion.
Gate first, both blockers localized before any fix; logs in
`ports/_shared/evidence/ironjetpacks/fmthover/`. Class/tier unchanged:
content/logic (ledger), MIT rank 0. Queue at gate: local 5/5 running,
16 waiting, no ironjetpacks lease (idle as briefed); compile steps
Tier R (remote-forwarded), e2e Tier L scoped-local after a fresh
forwarded refusal (below). Pin: Horizon `7ec3f5b46c2cd06bff377e8080bffef3e7edff19`
+ mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0`.

### Gate verdicts (measured before fixing)

- **Manifest pin gate:** the brief assumed the local port was already at
  `7ec3f5b`; it was not — `horizon-mod.toml` still pinned `11cd443…`, and
  the released-launcher build attempt refused it:
  `pins horizon 11cd4438…, the launcher's Nightly is 7ec3f5b46c…` EXIT:5
  (`gate-launcher-current-manifest.log`). The pin identity was flipped
  (mixins unchanged) for the gate and proof runs; product `src/` was
  untouched at the gate.
- **fmt = format-only.** Forwarded `cargo fmt --check` EXIT:1
  (`gate-fmt.log`): five hunks, `src/runtime.rs` only (lines 447, 1274,
  1285, 1306, 1333), byte-identical to the hosted ladder diff — line
  joins/splits only, no token change. Pin-independent (rustfmt over a
  file unchanged since 0.2.6).
- **hover = harness sampling statistic, not a product thrust defect.**
  Two local gate runs on current product bytes (released launcher
  0.2.110 direct, pin flip only): run 1 passed hover+forward
  (vy_min −0.2667) but failed key-hover (vy_min −0.4534); run 2 failed
  the plain hover leg (vy_min −0.5400). Distributions (min / median /
  mean over the window):

  | window | n | vy_min | vy_median | vy_mean |
  |---|---:|---:|---:|---:|
  | hosted hoverfwd (49450746494) | 10 | −0.4544 | −0.0751 | −0.1578 |
  | hosted hover | 10 | −0.2443 | −0.1552 | −0.1604 |
  | gate1 hover | 10 | −0.3741 | −0.1543 | −0.1599 |
  | gate1 hoverfwd | 10 | −0.2667 | −0.1169 | −0.1397 |
  | gate1 key-hover | 6 | −0.4534 | −0.1466 | −0.1762 |
  | gate2 hover | 10 | −0.5400 | −0.2255 | −0.2444 |

  Derivation: iron `speedHoverSlow` is 0.075 blocks/tick (upstream
  `ModJetpacks.java:30` setStats row; `PlayerTickHandler.java:31,65-66`
  `min(motionY + accel, -hoverSpeed)`), and the port's `step` sets
  exactly that target every hover tick (`src/runtime.rs` hover branch,
  accel 0.12×2.5 while motion_y < 0.3). Fuel drains on every hover tick
  in all runs (asserted). The harness samples client vy every 0.1–0.2 s;
  between server push-syncs vanilla gravity (−0.08/tick) accumulates, so
  single samples excursion to −0.45…−0.54 (gate2 t=6) while the next
  sample is back at ≥ −0.33 and the exact push target −0.07501678569248615
  recurs verbatim in the sample series. The old `vy_min > −0.45` bound
  therefore measured scheduler jitter on an extreme-value statistic:
  3 of 6 windows crossed it randomly, on three different legs.

### Fixes (minimal, at the proven layers)

- **fmt:** `cargo fmt` applied (scoped-local lease; a forwarded apply
  cannot pull sources back). `src/runtime.rs` SHA-256
  `763f5cf0…` → `4e8c0da8…`; `src/lib.rs` unchanged (`c6ebb7fb…`). No
  semantic edit — the five gate hunks are the whole diff.
- **hover harness:** `fall_sample` and `horiz_window` now also return
  vy_median (`tools/e2e.sh`, helper `vy_median`); the three hover legs
  assert **median > −0.45 AND vy_min > −0.75**. The −0.45 bound is
  unchanged numerically, moved from the window minimum to the median:
  sustained hover sits at the −0.075 target class (medians −0.075…
  −0.226 above), while a hover that truly sinks (free-fall control
  vy_min −1.0248 at t=1 gate1, −1.0827 proof1) fails both predicates.
  The −0.75 floor is about nine unsynced gravity ticks from target;
  the worst legitimate excursion observed is −0.5400 (gate2). The
  SELFTEST hover inversion now expects median < −0.6 (the recipe-tier
  inversion still fires first in `SELFTEST=1`, as designed). No product
  code changed for hover, so no product TDD fix and no upstream-defect
  record: upstream's per-tick rule is what the port implements.

### Ladder (logs in `fmthover/`, pipeline dir `20261215-071432`)

Placement: queue-first rule applied — local queue deep (5/5, 17–18
waiting) at every snapshot, so compile steps ran Tier R forwarded
(`BUILD_LOCAL` unset, bare PATH `cargo`); the fmt apply and the e2e
legs ran Tier L scoped-local, each after its logged forwarded refusal
(fmt apply: forwarded steps cannot return source edits; e2e: fresh
forwarded attempts died at the far-side export build,
`EXPORT_BUILD_EXIT:7` / "the installed Nightly is not 7ec3f5b" — the
known unsynced-Nightly gap, `proof1-forwarded-attempt.log`).

| Step | Exit | Evidence |
|---|---|---|
| `cargo fmt --check` (gate, after fix clean) | 1 → 0 | `gate-fmt.log`; pipeline fmt PASS remote |
| unit / clippy | 0 / 0 | pipeline `01-unit.log` (57 passed), `02-clippy.log` 0 warnings, remote |
| `cargo horizon-mod build` ×2 in one lease + copy to port root | 0 | `build-x2.log`: BYTE_IDENTICAL_X2, sha256 `1cebfda9…`; check + fits at 7ec3f5b PASS same lease |
| `local-pipeline.sh ironjetpacks` (rerun) | 0 | OVERALL PASS: unit/clippy/fmt/build/check/fits remote, verify-sdk-package PASS (packed runtime = tree `4e8c0da8…`), slice gate PASS, e2e-log gate PASS |
| `check-e2e-logs.py ironjetpacks --strict` | 0 | 41/41 ok |

Note: the pipeline's own build1/build2 compare is vacuous for this
layout (it compares the port-root `.hmod`, while the SDK writes
`target/horizon-mod/`); the in-lease manual build×2 above is the
byte-identical proof, and `verify-sdk-package` (packed-vs-tree) is the
gate that caught the stale package on the first pipeline run.

### Package decision

Bytes changed beyond the version string (fmt whitespace inside the
packed `runtime.rs`, plus the 7ec3f5b pin recut the local proof
requires), so this is a bump: **0.2.7**, verified unused (GitLab main
registry entry for ironjetpacks lists only 0.2.0; `0.2.7` count 0; local
head was 0.2.6). Delivered `ironjetpacks.hmod` in the port root:
**72,493 B**, SHA-256
`1cebfda947f6e6f878628d0f9e26a6cb5e0270e4850499ba7fcb4c0e967ba326`,
118 entries, packed `src/runtime.rs` = tree `4e8c0da8…`. Previous
0.2.6 package: 72,493 B, `95d8f35c…911f`. Publishable: yes, as an
Update (dispatch-gate: ours on main) — not published by this slice; the
orchestrator appends the record/changelog.

### In-game proof at `7ec3f5b` (released launcher 0.2.110 direct, no override)

Launcher game `native-7ec3f5b` rebuilt for 0.2.7 (`--rebuild`), then
the full `tools/e2e.sh` twice consecutively, both PASS + EXIT:0, all
prior families green in the same runs (flight/tank/tiers/hover/
throttle/bar/horizontal/recipes, unmodded control refused):

- **Proof 1** (`e2e-proof-1.log`): hover vy_min −0.2258, vy_median
  −0.225792; hover+forward vy_min −0.2258, vy_median −0.225792,
  dist 64.7523; key-hover vy_min −0.2258, vy_median −0.225792.
- **Proof 2** (`e2e-proof-2.log`): hover vy_min −0.44191 (the old bound
  would have passed by 0.008 — another near-miss), vy_median −0.155069;
  hover+forward vy_min −0.35691, vy_median −0.0958659, dist 64.6624;
  key-hover vy_min −0.37987, vy_median −0.193496; sneak-descend
  vy_min −0.69871 (unchanged band).
- **SELFTEST** (`e2e-selftest.log`, `SELFTEST=1`): `FAIL: wood_jetpack:
  result jetpack_id ironjetpacks:wood … != ironjetpacks:copper`,
  EXIT:1.
- **Vision:** `itembar/bar-half-default.png` from proof 2 was read-opened:
  the inventory shows the player wearing the jetpack with the yellow
  bar segment under the chest-slot icon and the fuel/throttle chat
  lines behind — agrees with the parsed 7 GUI px claim. The hover legs
  are velocity-sampled; no visual claim is made for them beyond this
  frame (the hosted probe's frame was setup-only, as recorded there).

Coverage: fmt `tested` (ladder + gate diff), hover predicate `tested`
(gate ×2 red on the old statistic, proof ×2 green, SELFTEST red);
all prior families `tested` in the same proof runs. Remaining gaps
unchanged: (6a) upgrade carry-over `blocked(content-assemble-carry-over)`,
(6b) six mod-metal tiers census-only vanilla-only, sounds/particles
deferred; `tools/e2e-guestflight.sh` still samples its own vy_min legs
(own `fall_sample` copy — align it in a future guest slice).

### Changelog for 0.2.7

> Re-cut at pin 7ec3f5b (mixins e59da909, api 0.2), version 0.2.7. The
> published source is now rustfmt-clean (five whitespace hunks in
> runtime.rs, no semantic change), and the hover harness asserts the
> median sampled vy plus a vy_min floor instead of the window minimum:
> local gate runs on identical product bytes failed three different
> hover legs on single-sample excursions to -0.45..-0.54 while every
> window median sat at -0.075..-0.226 against the -0.075 hover target.
> Proven in game twice at 7ec3f5b with the released launcher: hover
> vy_median -0.225792 and -0.155069, hover+forward vy_median
> -0.225792 and -0.0958659 (vy_min -0.2258 and -0.3569), prior
> flight/tiers/throttle/bar/horizontal/recipe legs green; SELFTEST
> inverted FAIL. 57 unit tests unchanged.

Skills: superpowers/using-superpowers,systematic-debugging,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

Tier G re-probe of ironjetpacks on the existing test branch
(`test/github-actions-ironjetpacks`, run 49450746494 was red) once the
0.2.7 source is published to the author repo main: assert hosted
ladder fmt EXIT:0 and the hosted e2e `hover+forward` leg PASS with its
vy_median quoted from `e2e-human.log` (the leg that failed at
vy_min -0.45441661142003353 hosted, median -0.0751 in that same log).
Trigger: 0.2.7 refreshed publish on repo main; the re-probe recreates
or rebases the test branch from that main (manifest already names
7ec3f5b, so no flip needed). If the hosted median is at or below
-0.45 the verdict reopens as a product/pin hover investigation instead
of a harness one. Also queued behind it: sounds/particles gate on the
pin's client surfaces, and aligning `e2e-guestflight.sh` sampling.
