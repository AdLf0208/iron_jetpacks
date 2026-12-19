//! Iron Jetpacks — the one `impl Hooks` at the crate root.
//!
//! The pure flight model, the command parser and the guest-flag decoder live in
//! [`runtime`], a plain module with no `mod_api` types, so `cargo test` exercises
//! the numbers without the game. This file is the glue: it reads the game through
//! typed hosts, calls the runtime, and writes the result back.
//!
//! The tank is on the **item** (the chest stack's `minecraft:custom_data`
//! `horizon_energy`, the same place the retired bundle's item-energy helper
//! used), and the engine is the mod's own `ironjetpacks:engine` component.
use std::collections::BTreeMap;
use std::sync::{Mutex, MutexGuard};

use mod_api::{
    self, ClientHost, ClientTickPreEvent, Command, CommandArgumentValue, CommandInvocation,
    CommandSource, Component, ComponentTypesEvent, Compound, Config as ModConfig, ConfigFile,
    ConfigKind, ConfigLoadingEvent, ConfigReloadingEvent, DataLoadContext, EnergyHandler,
    EquipmentSlot, Flow, GameMode, Hooks, HostSide, ITEM_ENERGY, Identifier, InputKeyEvent,
    ItemBarEvent, ItemCraftedEvent, ItemPart, ItemPlace, ItemStack, KeyAction, KeyRegistration,
    ModifyDefaultComponentsEvent, ParticleKey, ParticleOptions, PlayerInputEvent, PlayerRef,
    PlayerTickPostEvent, RegisterCommandsEvent, RegisterConfigsEvent, Registrar,
    RegistrationContext, RenderGuiPostEvent, RunModCommandEvent, ServerHost, SoundPlay, SoundRef,
    SoundSource, SoundState, Tag, Text, Transaction,
};
use runtime::{
    Action, CONFIG_FILE, ClientConfig, Flags, HUD_TEXT_LINE_STEPS, HudSide, IRON, Input, State,
    Tier, clamp_fuel, engine_sound_wanted, exhaust_count, format_client_config, hud_animation_step,
    hud_bar_height, hud_fuel_text, hud_layout, hud_toggle, input_from_flags, item_bar, key_presses,
    nozzle_offsets, parse, parse_client_config, resolve_tier, set_hover, step, throttle_down,
    throttle_up, tier_by_id, toggle_hover, upgrade_target,
};

/// The single 26.1 jetpack item; its tier is the `ironjetpacks:jetpack_id`
/// component on the stack (upstream `JETPACK_ID`).
const ITEM: &str = "ironjetpacks:jetpack";
/// The tier selector (upstream `JETPACK_ID`, an Identifier value).
const JETPACK_ID: &str = "ironjetpacks:jetpack_id";
/// The mod's own item component: the engine switch (upstream `JETPACK_ENGINE`).
const ENGINE: &str = "ironjetpacks:engine";
/// The hover-mode switch (upstream `JETPACK_HOVER`, default off).
const HOVER: &str = "ironjetpacks:hover";
/// The throttle (upstream `JETPACK_THROTTLE`, default 1.0).
const THROTTLE: &str = "ironjetpacks:throttle";
/// Registered keybind ids and upstream defaults (`KeybindHandler` in the
/// 1.21.1 jar: hover GLFW 72 = H, increment 46 = `.`, decrement 44 = `,`).
const HOVER_KEY: &str = "hover";
const HOVER_KEY_DEFAULT: &str = "key.keyboard.h";
const THROTTLE_UP_KEY: &str = "increment_throttle";
const THROTTLE_UP_DEFAULT: &str = "key.keyboard.period";
const THROTTLE_DOWN_KEY: &str = "decrement_throttle";
const THROTTLE_DOWN_DEFAULT: &str = "key.keyboard.comma";
/// The HUD switch (upstream `JETPACK_HUD`, default on), its keybind id
/// (upstream `keyHUD`, unbound by default) and the carried HUD texture.
const HUD: &str = "ironjetpacks:jetpack_hud";
const HUD_KEY: &str = "hud";
const HUD_KEY_DEFAULT: &str = "key.keyboard.unknown";
const HUD_SPRITE: &str = "ironjetpacks:gui/hud";
/// Where the item's energy lives, as the retired bundle's item-energy buffer kept it.
const CUSTOM_DATA: &str = "minecraft:custom_data";
const ENERGY_KEY: &str = "horizon_energy";
/// The engine loop sound event (`ModSounds.java`: `ironjetpacks:jetpack`,
/// carried in `assets/ironjetpacks/sounds.json` + `jetpack.ogg`).
const SOUND_ID: &str = "ironjetpacks:jetpack";

/// Load-time keys a hook cannot resolve itself (registration-time acts,
/// as fluxnetworks' creation keys): the jetpack item and the two vanilla
/// exhaust particle types the thrust tick sends.
struct Keys {
    smoke: ParticleKey,
}

static KEYS: std::sync::OnceLock<Keys> = std::sync::OnceLock::new();

#[derive(Default)]
struct Mod;

/// What one process remembers between hooks: the window's jump key and the
/// flags a guest last sent (`player_input`). Both are keyed by player UUID.
#[derive(Default)]
struct Store {
    jump_held: BTreeMap<u128, bool>,
    sneak_held: BTreeMap<u128, bool>,
    forward_held: BTreeMap<u128, bool>,
    back_held: BTreeMap<u128, bool>,
    left_held: BTreeMap<u128, bool>,
    right_held: BTreeMap<u128, bool>,
    guest_input: BTreeMap<u128, Flags>,
    /// The local player's looping engine sound while it plays
    /// (`JetpackSound.java`'s per-player instance, client-side only).
    engine_sound: Option<SoundRef>,
    /// Previous client-tick feet Y for the airborne delta (client-side
    /// `on_ground` reads measured always-false at this pin).
    prev_y: Option<f64>,
    /// Consecutive ticks in the bounded-fall (hover-slow) band.
    hover_sustain: u32,
    /// Upgrade carries whose taken stack has not reached the inventory
    /// yet (gap 6a), keyed by crafting player UUID.
    pending_upgrades: BTreeMap<u128, Vec<PendingUpgrade>>,
    /// The client toggles as last loaded from
    /// `config/ironjetpacks-client.toml` (upstream defaults until then).
    client_config: ClientConfig,
    /// The HUD's last good view of each player's jetpack, keyed by player
    /// UUID: the pin's client equipment read is unreliable (0.2.8
    /// measurement), so the server tick publishes the authoritative values
    /// and the HUD draws the local player's snapshot.
    hud: BTreeMap<u128, HudView>,
    /// The HUD slide animation progress (0 shown .. 1 hidden).
    hud_anim: f64,
}

/// One snapshot of the worn jetpack as the HUD reads it.
#[derive(Clone, Copy, Debug, Default)]
struct HudView {
    energy: u32,
    capacity: u32,
    engine: bool,
    hover: bool,
    throttle: f64,
    hud: bool,
}

/// One in-flight upgrade carry: the centre jetpack's stack with its tier
/// component overridden to the target, waiting to be written over the
/// fresh taken stack in its owner's inventory.
#[derive(Clone)]
struct PendingUpgrade {
    prepared: ItemStack,
    ticks_left: u32,
}

/// How long a carry may wait for the taken stack to reach the inventory
/// (30 s at 20 TPS): a player who keeps the result on the cursor past
/// this loses the carry, exactly as the plain recipe lost the state
/// before — never a partial or misdirected write (utilityvest's bound).
const UPGRADE_PENDING_TICKS: u32 = 600;

static STORE: Mutex<Option<Store>> = Mutex::new(None);

fn store() -> MutexGuard<'static, Option<Store>> {
    STORE.lock().expect("ironjetpacks store lock poisoned")
}

/// `ModConfigEvent.Loading`/`Reloading` for this mod's client file:
/// keep the toggles the game just read (upstream's defaults until the
/// first load).
fn read_client_config(file: &ConfigFile) {
    if file.mod_id != "ironjetpacks" || file.file != CONFIG_FILE {
        return;
    }
    let parsed = parse_client_config(&file.text);
    let mut guard = store();
    guard.get_or_insert_with(Store::default).client_config = parsed;
}

/// `minecraft:custom_data`, read and written as the compound it is.
struct CustomData;

impl Component for CustomData {
    type Value = Compound;

    fn id(&self) -> &str {
        CUSTOM_DATA
    }

    fn decode(&self, value: &Tag) -> Option<Compound> {
        match value {
            Tag::Compound(data) => Some(data.clone()),
            _ => None,
        }
    }

    fn encode(&self, value: Compound) -> Tag {
        Tag::Compound(value)
    }
}

/// The mod's `ironjetpacks:engine` switch, kept as a byte (`1b` on, `0b` off).
struct Engine;

impl Component for Engine {
    type Value = bool;

    fn id(&self) -> &str {
        ENGINE
    }

    fn decode(&self, value: &Tag) -> Option<bool> {
        match value {
            Tag::Byte(on) => Some(*on != 0),
            _ => None,
        }
    }

    fn encode(&self, value: bool) -> Tag {
        Tag::Byte(i8::from(value))
    }
}

/// The energy one jetpack stack holds; a missing or malformed key is empty.
fn energy(stack: &ItemStack) -> u32 {
    let Some(data) = stack.get(&CustomData) else {
        return 0;
    };
    let data = Tag::Compound(data);
    match data.get(ENERGY_KEY) {
        Some(Tag::Int(value)) => u32::try_from(*value).unwrap_or(0),
        Some(Tag::Long(value)) => u32::try_from(*value).unwrap_or(0),
        _ => 0,
    }
}

/// Writes the stack's energy; zero removes the key, as the retired tank did.
fn with_energy(stack: &mut ItemStack, amount: u32) {
    let mut kept: Compound = stack
        .get(&CustomData)
        .unwrap_or_default()
        .into_iter()
        .filter(|(key, _)| key.to_string_lossy() != ENERGY_KEY)
        .collect();
    if amount > 0 {
        let amount = i32::try_from(amount).unwrap_or(i32::MAX);
        kept.insert(ENERGY_KEY.into(), Tag::Int(amount));
    }
    if kept.is_empty() {
        stack.remove(&CustomData);
    } else {
        let _ = stack.set(&CustomData, kept);
    }
}

/// The hover-mode switch, kept as a byte like the engine (`1b` on).
struct Hover;

impl Component for Hover {
    type Value = bool;

    fn id(&self) -> &str {
        HOVER
    }

    fn decode(&self, value: &Tag) -> Option<bool> {
        match value {
            Tag::Byte(on) => Some(*on != 0),
            _ => None,
        }
    }

    fn encode(&self, value: bool) -> Tag {
        Tag::Byte(i8::from(value))
    }
}

/// The HUD switch, kept as a byte like the engine (`1b` on, `0b` off);
/// upstream reads it with a default of true (`JetpackUtils.java:106-107`).
struct JetpackHud;

impl Component for JetpackHud {
    type Value = bool;

    fn id(&self) -> &str {
        HUD
    }

    fn decode(&self, value: &Tag) -> Option<bool> {
        match value {
            Tag::Byte(on) => Some(*on != 0),
            _ => None,
        }
    }

    fn encode(&self, value: bool) -> Tag {
        Tag::Byte(i8::from(value))
    }
}

/// The throttle, kept as a double (upstream `JETPACK_THROTTLE`); a float
/// tag reads the same way.
struct Throttle;

impl Component for Throttle {
    type Value = f64;

    fn id(&self) -> &str {
        THROTTLE
    }

    fn decode(&self, value: &Tag) -> Option<f64> {
        match value {
            Tag::Double(bits) => Some(f64::from_bits(*bits)),
            Tag::Float(bits) => Some(f64::from(f32::from_bits(*bits))),
            _ => None,
        }
    }

    fn encode(&self, value: f64) -> Tag {
        Tag::Double(value.to_bits())
    }
}

/// The tier id, kept as a string (`ironjetpacks:diamond`); upstream's
/// component is an `Identifier` (`ModDataComponentTypes.java:15-16`).
struct JetpackTier;

impl Component for JetpackTier {
    type Value = String;

    fn id(&self) -> &str {
        JETPACK_ID
    }

    fn decode(&self, value: &Tag) -> Option<String> {
        match value {
            Tag::String(text) => Some(text.to_string_lossy()),
            _ => None,
        }
    }

    fn encode(&self, value: String) -> Tag {
        Tag::String(value.as_str().into())
    }
}

/// The tier a stack flies as: its `jetpack_id` component resolved by the
/// runtime (absent = iron, for pre-component stacks; unknown = refused).
fn tier_of(stack: &ItemStack) -> Option<Tier> {
    resolve_tier(stack.get(&JetpackTier).as_deref())
}

fn with_tier(stack: &mut ItemStack, tier: Tier) {
    let _ = stack.set(&JetpackTier, tier.id.to_owned());
}

fn engine_on(stack: &ItemStack) -> bool {
    stack.get(&Engine).unwrap_or(false)
}

fn hover_on(stack: &ItemStack) -> bool {
    stack.get(&Hover).unwrap_or(false)
}

/// The HUD switch; upstream's default is on (`JetpackUtils.java:106-107`).
fn hud_on(stack: &ItemStack) -> bool {
    stack.get(&JetpackHud).unwrap_or(true)
}

/// The stack's throttle; upstream's default is 1.0.
fn throttle_of(stack: &ItemStack) -> f64 {
    stack
        .get(&Throttle)
        .filter(|value: &f64| value.is_finite())
        .unwrap_or(1.0)
}

/// Whether the stack is this port's jetpack item.
fn is_jetpack(host: &dyn mod_api::Host, stack: &ItemStack) -> bool {
    Identifier::parse_namespaced(ITEM).and_then(|id| host.item_key(&id)) == Some(stack.item())
}

fn with_engine(stack: &mut ItemStack, on: bool) {
    let _ = stack.set(&Engine, on);
}

fn with_hover(stack: &mut ItemStack, on: bool) {
    let _ = stack.set(&Hover, on);
}

fn with_hud(stack: &mut ItemStack, on: bool) {
    let _ = stack.set(&JetpackHud, on);
}

/// One HUD snapshot from a worn jetpack stack: the values the bar and the
/// four text lines show.
fn hud_view(stack: &ItemStack) -> HudView {
    let capacity = tier_of(stack).map_or(0, |tier| tier.capacity);
    HudView {
        energy: energy(stack).min(capacity),
        capacity,
        engine: engine_on(stack),
        hover: hover_on(stack),
        throttle: throttle_of(stack),
        hud: hud_on(stack),
    }
}

/// Keeps the HUD's snapshot current from the authoritative server stack:
/// the client's own equipment read is unreliable at this pin (0.2.8
/// measured ~3% of worn ticks), while the server half sees the worn stack
/// every tick, so the render hook draws the last snapshot.
fn publish_hud(host: &mut dyn ServerHost, player: PlayerRef) {
    let view = host
        .living(player.entity())
        .and_then(|living| living.equipment(host, EquipmentSlot::Chest))
        .filter(|stack| is_jetpack(&*host, stack))
        .map(|stack| hud_view(&stack));
    let mut guard = store();
    let store = guard.get_or_insert_with(Store::default);
    match view {
        Some(view) => {
            store.hud.insert(player.uuid(), view);
        }
        None => {
            store.hud.remove(&player.uuid());
        }
    }
}

fn with_throttle(stack: &mut ItemStack, throttle: f64) {
    let _ = stack.set(&Throttle, throttle);
}

/// Whether a jetpack stack carries any state an upgrade must preserve:
/// fuel, engine, hover or an explicit throttle. A fresh crafted stack
/// carries none of these, which is also the shape the carry writes onto.
fn carries_state(stack: &ItemStack) -> bool {
    energy(stack) > 0 || engine_on(stack) || hover_on(stack) || stack.get(&Throttle).is_some()
}

/// The slot of a fresh jetpack of tier `target` in `player`'s inventory:
/// right item and tier, and no carried state yet. A stack already
/// loaded with fuel/engine/hover/throttle never matches, so an applied
/// carry cannot be applied twice; a pre-existing fresh target stack is
/// indistinguishable from the taken one (utilityvest's accepted edge).
fn fresh_target_slot(host: &dyn ServerHost, player: PlayerRef, target: Tier) -> Option<u32> {
    player
        .inventory_slots(host)?
        .iter()
        .find_map(|(slot, stack)| {
            (is_jetpack(host, stack) && tier_of(stack) == Some(target) && !carries_state(stack))
                .then_some(*slot)
        })
}

/// Write `prepared` over the fresh target jetpack in `player`'s
/// inventory. Returns whether the write landed.
fn apply_prepared(
    host: &mut dyn ServerHost,
    player: PlayerRef,
    prepared: &ItemStack,
    target: Tier,
) -> bool {
    let Some(slot) = fresh_target_slot(host, player, target) else {
        return false;
    };
    player
        .set_inventory_slot(host, slot, Some(prepared.clone()))
        .is_ok()
}

/// Land every pending carry of `player` whose taken stack has reached
/// their inventory, expiring carries whose wait ran out. Runs at the
/// player's server tick, before flight reads the worn stack.
fn apply_pending(host: &mut dyn ServerHost, player: PlayerRef) {
    let uuid = player.uuid();
    // Snapshot under the lock, apply unlocked (host writes must not run
    // under the store lock; `fly` locks it again this same tick).
    let snapshot: Vec<PendingUpgrade> = {
        let mut guard = store();
        guard
            .get_or_insert_with(Store::default)
            .pending_upgrades
            .get(&uuid)
            .cloned()
            .unwrap_or_default()
    };
    if snapshot.is_empty() {
        return;
    }
    let mut remaining: Vec<PendingUpgrade> = Vec::new();
    for mut carry in snapshot {
        carry.ticks_left = carry.ticks_left.saturating_sub(1);
        if let Some(target) = tier_of(&carry.prepared)
            && apply_prepared(host, player, &carry.prepared, target)
        {
            continue;
        }
        if carry.ticks_left > 0 {
            remaining.push(carry);
        }
    }
    let mut guard = store();
    let store = guard.get_or_insert_with(Store::default);
    if remaining.is_empty() {
        store.pending_upgrades.remove(&uuid);
    } else {
        store.pending_upgrades.insert(uuid, remaining);
    }
}

/// Hear a crafting take and, when it is a tier upgrade whose centre
/// jetpack carries state, land that state on the upgraded stack.
/// Upstream's `JetpackUpgradeRecipe.assemble` copies the input
/// jetpack's components onto the result, then overrides `jetpack_id`
/// (`JetpackUpgradeRecipe.java:56-66`); the pin's shaped assemble
/// returns only the recipe result, so the copy lands here, after the
/// take, on the fresh stack (gap 6a). A centre with no carried state
/// produces exactly the fresh result upstream describes, so nothing
/// is written then.
fn on_item_crafted(host: &mut dyn ServerHost, event: &ItemCraftedEvent<'_>) {
    // The upgrade pattern is 3×3 with the jetpack in the centre cell.
    let Some(centre) = event.inputs.get(4).and_then(|cell| cell.as_ref()) else {
        return;
    };
    if !is_jetpack(host, centre) || !carries_state(centre) {
        return;
    }
    let Some(target) = upgrade_target(event.recipe, centre.get(&JetpackTier).as_deref()) else {
        return;
    };
    if !is_jetpack(host, event.stack) || tier_of(event.stack) != Some(target) {
        return;
    }
    let mut prepared = centre.clone();
    with_tier(&mut prepared, target);
    let Some(player) = host.player(event.player) else {
        return;
    };
    // A shift-click put the taken stack straight into the inventory; a
    // normal click leaves it on the cursor, where the pending queue
    // finds it once the player sets it down.
    if apply_prepared(host, player, &prepared, target) {
        return;
    }
    let mut guard = store();
    guard
        .get_or_insert_with(Store::default)
        .pending_upgrades
        .entry(event.player)
        .or_default()
        .push(PendingUpgrade {
            prepared,
            ticks_left: UPGRADE_PENDING_TICKS,
        });
}

/// `ITEM_ENERGY` for the jetpack: the iron tier's tank, read and written in the
/// stack's own custom data through the place the game asked about.
struct JetpackTank {
    place: ItemPlace,
}

impl EnergyHandler for JetpackTank {
    fn amount(&self, host: &mut dyn ServerHost) -> u32 {
        self.place.stack(host).map_or(0, |stack| energy(&stack))
    }

    fn capacity(&self, host: &mut dyn ServerHost) -> u32 {
        self.place
            .stack(host)
            .and_then(|stack| tier_of(&stack))
            .map_or(0, |tier| tier.capacity)
    }

    fn insert(&self, host: &mut dyn ServerHost, tx: &Transaction, amount: u32) -> u32 {
        let Some(stack) = self.place.stack(host) else {
            return 0;
        };
        let Some(tier) = tier_of(&stack) else {
            return 0;
        };
        let before = energy(&stack);
        let moved = amount.min(tier.capacity.saturating_sub(before));
        if moved == 0
            || !self
                .place
                .edit(host, tx, |stack| with_energy(stack, before + moved))
        {
            return 0;
        }
        moved
    }

    fn extract(&self, host: &mut dyn ServerHost, tx: &Transaction, amount: u32) -> u32 {
        let Some(stack) = self.place.stack(host) else {
            return 0;
        };
        let before = energy(&stack);
        let moved = amount.min(before);
        if moved == 0
            || !self
                .place
                .edit(host, tx, |stack| with_energy(stack, before - moved))
        {
            return 0;
        }
        moved
    }
}

/// The input one player's tick uses: a guest's own flags, else the window's
/// jump key for the local player.
fn input_for(host: &dyn ServerHost, player: PlayerRef) -> Input {
    let entity = player.entity();
    let sprinting = entity.is_sprinting(host).unwrap_or(false);
    let on_ground = entity.on_ground(host).unwrap_or(false);
    let in_water = entity.is_in_water(host).unwrap_or(false);
    // Horizontal flight reads the body too: crouching halves the sideways
    // speed, gliding suppresses it, and the push follows the facing yaw
    // (`PlayerTickHandler.java:69-72`).
    let crouching = entity.is_crouching(host).unwrap_or(false);
    let fall_flying = host
        .living(entity)
        .and_then(|living| living.is_gliding(host))
        .unwrap_or(false);
    let yaw_deg = entity
        .rotation(host)
        .map_or(0.0, |[yaw, _pitch]| f64::from(yaw));
    let mut guard = store();
    let store = guard.get_or_insert_with(Store::default);
    let held = |map: &BTreeMap<u128, bool>| map.get(&player.uuid()).copied().unwrap_or(false);
    match store.guest_input.get(&player.uuid()).copied() {
        Some(flags) => Input {
            up: flags.up,
            down: flags.down,
            sprint: flags.sprint || sprinting,
            forward: flags.forward,
            back: flags.back,
            left: flags.left,
            right: flags.right,
            crouching,
            fall_flying,
            yaw_deg,
            on_ground,
            in_water,
        },
        None => Input {
            up: held(&store.jump_held),
            down: held(&store.sneak_held),
            sprint: sprinting,
            forward: held(&store.forward_held),
            back: held(&store.back_held),
            left: held(&store.left_held),
            right: held(&store.right_held),
            crouching,
            fall_flying,
            yaw_deg,
            on_ground,
            in_water,
        },
    }
}

/// One player's server tick end: thrust while a jetpack is worn in the
/// chest slot, its engine is on and the ascend key is held. The worn
/// stack's tier component selects the flight numbers; an unknown tier
/// id thrusts not at all.
fn fly(host: &mut dyn ServerHost, player: PlayerRef) {
    let Some(living) = host.living(player.entity()) else {
        return;
    };
    let Some(stack) = living.equipment(host, EquipmentSlot::Chest) else {
        return;
    };
    if !is_jetpack(&*host, &stack) {
        return;
    }
    let Some(tier) = tier_of(&stack) else {
        return;
    };
    let Some(mode) = player.game_mode(host) else {
        return;
    };
    if mode == GameMode::Spectator {
        return;
    }
    let velocity = player.entity().velocity(host).unwrap_or([0.0; 3]);
    let before = State {
        engine_on: engine_on(&stack),
        hover: hover_on(&stack),
        // A creative-tier jetpack burns nothing and flies empty, as a
        // creative player does (`PlayerTickHandler.java:40-51`).
        creative: mode == GameMode::Creative || tier.creative,
        throttle: throttle_of(&stack),
        fuel: energy(&stack),
    };
    let input = input_for(&*host, player);
    let stepped = step(&tier, before, input, velocity[1]);
    if stepped.spent > 0 {
        let mut one = stack;
        with_energy(&mut one, stepped.fuel);
        let _ = living.set_equipment(host, EquipmentSlot::Chest, Some(one));
    }
    let Some(target) = stepped.velocity_y else {
        return;
    };
    // `entity_set_velocity` refuses a player (its client moves it); `Entity.push`
    // does not, and adding the difference lands exactly at the runtime's target
    // while leaving the other axes alone. The server's next tick sends the change
    // to the player's client as `SetEntityMotion`. The horizontal push rides
    // the same call: it is an added delta (upstream `moveRelative`), not a
    // velocity set.
    let delta = target - velocity[1];
    let [push_x, push_z] = stepped.velocity_xz.unwrap_or([0.0, 0.0]);
    let _ = player.entity().push(host, [push_x, delta, push_z]);
    // `PlayerTickHandler.java:91`: fall protection on every thrust tick.
    player.entity().reset_fall_distance(host);
}

/// The command line the runtime's parser understands, rebuilt from the parsed
/// invocation (literals plus resolved arguments).
fn command_line(invocation: &CommandInvocation) -> String {
    let mut parts = invocation.literals.clone();
    for argument in &invocation.arguments {
        match &argument.value {
            CommandArgumentValue::Integer(value) => parts.push(value.to_string()),
            CommandArgumentValue::Boolean(value) => {
                parts.push(if *value { "on" } else { "off" }.to_owned());
            }
            CommandArgumentValue::String(value) => parts.push(value.clone()),
            _ => {}
        }
    }
    parts.join(" ")
}

fn feedback(host: &mut dyn ServerHost, line: String) {
    let _ = host.commands().feedback(Text::literal(line));
}

/// The worn jetpack the command acts on, or the feedback saying there is none.
fn worn(host: &mut dyn ServerHost, player: PlayerRef) -> Option<(mod_api::LivingRef, ItemStack)> {
    let living = host.living(player.entity())?;
    let stack = living.equipment(host, EquipmentSlot::Chest)?;
    is_jetpack(&*host, &stack).then_some((living, stack))
}

fn perform(host: &mut dyn ServerHost, source: &CommandSource, action: Action) {
    let player = match source {
        CommandSource::Player { player, .. } => *player,
        _ => {
            feedback(
                host,
                "Iron Jetpacks: wear the jetpack in the chest slot".to_owned(),
            );
            return;
        }
    };
    if action == Action::ConfigQuery {
        let cfg = {
            let mut guard = store();
            guard.get_or_insert_with(Store::default).client_config
        };
        feedback(
            host,
            format!(
                "Iron Jetpacks: sounds {}, particles {}",
                if cfg.jetpack_sounds { "on" } else { "off" },
                if cfg.jetpack_particles { "on" } else { "off" },
            ),
        );
        return;
    }
    let Some((living, stack)) = worn(host, player) else {
        feedback(
            host,
            "Iron Jetpacks: wear the jetpack in the chest slot".to_owned(),
        );
        return;
    };
    match action {
        // Answered before the worn check above (no jetpack needed).
        Action::ConfigQuery => {}
        Action::Unknown => {}
        Action::Bad => feedback(
            host,
            "Usage: /ironjetpacks fuel [amount] | /ironjetpacks engine [on|off] | /ironjetpacks hover [on|off] | /ironjetpacks throttle [up|down] | /ironjetpacks tier [name] | /ironjetpacks hud [on|off] | /ironjetpacks config"
                .to_owned(),
        ),
        Action::Query => match tier_of(&stack) {
            Some(tier) => feedback(
                host,
                format!(
                    "Iron Jetpacks: {} / {} FE, engine {}",
                    energy(&stack),
                    tier.capacity,
                    if engine_on(&stack) { "on" } else { "off" }
                ),
            ),
            None => feedback(
                host,
                format!(
                    "Iron Jetpacks: unknown jetpack tier '{}'",
                    stack.get(&JetpackTier).unwrap_or_default()
                ),
            ),
        },
        Action::Set(amount) => match tier_of(&stack) {
            Some(tier) => {
                let mut one = stack;
                with_energy(&mut one, clamp_fuel(amount, &tier));
                let after = energy(&one);
                let _ = living.set_equipment(host, EquipmentSlot::Chest, Some(one));
                feedback(
                    host,
                    format!("Iron Jetpacks: fuel set to {after} / {}", tier.capacity),
                );
            }
            None => feedback(
                host,
                format!(
                    "Iron Jetpacks: unknown jetpack tier '{}'",
                    stack.get(&JetpackTier).unwrap_or_default()
                ),
            ),
        },
        Action::QueryTier => match tier_of(&stack) {
            Some(tier) => feedback(host, format!("Iron Jetpacks: tier {}", tier.id)),
            None => feedback(
                host,
                format!(
                    "Iron Jetpacks: unknown jetpack tier '{}'",
                    stack.get(&JetpackTier).unwrap_or_default()
                ),
            ),
        },
        Action::SetTier(id) => {
            let Some(tier) = tier_by_id(id) else {
                // `parse` only yields known ids; unreachable in practice.
                feedback(host, format!("Iron Jetpacks: unknown jetpack tier '{id}'"));
                return;
            };
            let mut one = stack;
            with_tier(&mut one, tier);
            let kept = clamp_fuel(energy(&one), &tier);
            with_energy(&mut one, kept);
            let _ = living.set_equipment(host, EquipmentSlot::Chest, Some(one));
            feedback(host, format!("Iron Jetpacks: tier set to {}", tier.id));
        }
        Action::ToggleEngine | Action::SetEngine(_) => {
            let on = match action {
                Action::SetEngine(on) => on,
                _ => !engine_on(&stack),
            };
            let mut one = stack;
            with_engine(&mut one, on);
            let _ = living.set_equipment(host, EquipmentSlot::Chest, Some(one));
            feedback(
                host,
                format!("Iron Jetpacks: engine {}", if on { "on" } else { "off" }),
            );
        }
        Action::ToggleHover | Action::SetHover(_) => {
            let creative = player.game_mode(host) == Some(GameMode::Creative);
            let on = match action {
                Action::SetHover(target) => set_hover(
                    hover_on(&stack),
                    target,
                    engine_on(&stack),
                    energy(&stack),
                    creative,
                ),
                _ => toggle_hover(
                    hover_on(&stack),
                    engine_on(&stack),
                    energy(&stack),
                    creative,
                ),
            };
            let mut one = stack;
            with_hover(&mut one, on);
            let _ = living.set_equipment(host, EquipmentSlot::Chest, Some(one));
            feedback(
                host,
                format!("Iron Jetpacks: hover {}", if on { "on" } else { "off" }),
            );
        }
        Action::QueryThrottle => feedback(
            host,
            format!("Iron Jetpacks: throttle {:.1}", throttle_of(&stack)),
        ),
        Action::ToggleHud | Action::SetHud(_) => {
            let requested = match action {
                Action::SetHud(on) => Some(on),
                _ => None,
            };
            let on = hud_toggle(hud_on(&stack), requested);
            let mut one = stack;
            with_hud(&mut one, on);
            let _ = living.set_equipment(host, EquipmentSlot::Chest, Some(one));
            feedback(
                host,
                format!("Iron Jetpacks: hud {}", if on { "on" } else { "off" }),
            );
        }
        Action::ThrottleUp | Action::ThrottleDown => {
            let stepped = match action {
                Action::ThrottleUp => throttle_up(throttle_of(&stack)),
                _ => throttle_down(throttle_of(&stack)),
            };
            let mut one = stack;
            with_throttle(&mut one, stepped);
            let _ = living.set_equipment(host, EquipmentSlot::Chest, Some(one));
            feedback(
                host,
                format!("Iron Jetpacks: throttle {stepped:.1}"),
            );
        }
    }
}

/// The jetpack's charge bar, attached to the jetpack item only: wherever
/// the game draws that stack (worn in the chest slot, held, or in any
/// inventory) the bar shows the stack's own `horizon_energy` fraction.
/// The part is scoped to the item, so no other stack is asked.
struct JetpackBar;

#[mod_api::horizon_part]
impl ItemPart for JetpackBar {
    fn item_bar(&self, _host: &dyn ClientHost, event: &mut ItemBarEvent<'_>) {
        *event.bar = tier_of(event.stack)
            .and_then(|tier| item_bar(Some(energy(event.stack)), tier.capacity));
    }
}

#[mod_api::horizon_mod]
impl Hooks for Mod {
    fn register(&self, r: &mut dyn Registrar, _cx: &RegistrationContext) {
        let jetpack = r.item_key(ITEM);
        let _ = KEYS.set(Keys {
            smoke: r.particle_key("minecraft:smoke"),
        });
        r.item_part(jetpack, JetpackBar);
        // Upstream's keybinds (`KeybindHandler`): hover toggle and the two
        // throttle steps. A press sends the matching command as the player's
        // own chat (see `input_key`), the route utilityvest proved at this
        // pin; the labels are the carried lang keys.
        r.register_key_mapping(
            KeyRegistration::new(HOVER_KEY, HOVER_KEY_DEFAULT).label("keybind.ironjetpacks.hover"),
        );
        r.register_key_mapping(
            KeyRegistration::new(THROTTLE_UP_KEY, THROTTLE_UP_DEFAULT)
                .label("keybind.ironjetpacks.increment_throttle"),
        );
        r.register_key_mapping(
            KeyRegistration::new(THROTTLE_DOWN_KEY, THROTTLE_DOWN_DEFAULT)
                .label("keybind.ironjetpacks.decrement_throttle"),
        );
        // Upstream's `keyHUD` is unbound by default (`KeybindHandler`:
        // `InputConstants.UNKNOWN`), so the default is the unknown key.
        r.register_key_mapping(
            KeyRegistration::new(HUD_KEY, HUD_KEY_DEFAULT).label("keybind.ironjetpacks.hud"),
        );
        r.item_capability(
            &ITEM_ENERGY,
            ITEM,
            |_host: &mut dyn ServerHost, place: &ItemPlace| {
                Some(Box::new(JetpackTank {
                    place: place.clone(),
                }) as Box<dyn EnergyHandler>)
            },
        );
    }

    /// The client toggles live in `config/ironjetpacks-client.toml`
    /// (upstream's CLIENT spec, `ModConfigs.java:21-59`): the game
    /// writes the defaults when the file is missing and hands the text
    /// back at `config_loading`.
    fn register_configs(&self, _host: HostSide, event: &mut RegisterConfigsEvent<'_>) {
        event.configs.push(ModConfig::new(
            "ironjetpacks",
            ConfigKind::Client,
            &format_client_config(&ClientConfig::default()),
        ));
    }

    fn config_loading(&self, _host: HostSide, event: &mut ConfigLoadingEvent<'_>) {
        read_client_config(event.config);
    }

    fn config_reloading(&self, _host: HostSide, event: &mut ConfigReloadingEvent<'_>) {
        read_client_config(event.config);
    }

    fn component_types(&self, _cx: &RegistrationContext, event: &mut ComponentTypesEvent<'_>) {
        event.types.push(ENGINE.to_owned());
        event.types.push(HOVER.to_owned());
        event.types.push(THROTTLE.to_owned());
        event.types.push(JETPACK_ID.to_owned());
        event.types.push(HUD.to_owned());
    }

    /// A fresh jetpack stack carries the iron tier id by default, as
    /// every stack this port made before the component existed behaved;
    /// the tier command (or a stamped give) re-stamps it.
    fn modify_default_components(
        &self,
        _context: &dyn DataLoadContext,
        event: &mut ModifyDefaultComponentsEvent<'_>,
    ) {
        if event.item == ITEM {
            event
                .components
                .insert(JETPACK_ID.into(), mod_api::serde_json::json!(IRON.id));
        }
    }

    fn client_tick_pre(&self, host: &mut dyn ClientHost, _event: &mut ClientTickPreEvent) {
        let Some(player) = host.local_player() else {
            return;
        };
        let held = |name: &str| {
            host.mapping(name)
                .ok()
                .flatten()
                .is_some_and(|mapping| mapping.down)
        };
        let jump = held("key.jump");
        let sneak = held("key.shift");
        // The horizontal keys ride the same window sample: the host's
        // WASD reaches the server tick only through what the client
        // reports here (a guest's come through `player_input` flags).
        let forward = held("key.forward");
        let back = held("key.back");
        let left = held("key.left");
        let right = held("key.right");
        let mut guard = store();
        let store = guard.get_or_insert_with(Store::default);
        let cfg = store.client_config;
        store.jump_held.insert(player.uuid(), jump);
        store.sneak_held.insert(player.uuid(), sneak);
        store.forward_held.insert(player.uuid(), forward);
        store.back_held.insert(player.uuid(), back);
        store.left_held.insert(player.uuid(), left);
        store.right_held.insert(player.uuid(), right);
        // Engine loop (`JetpackClientHandler.java:47-48`,
        // `JetpackSound.java:44-49`): start on the flying edge, follow
        // the player 10 blocks below each tick, stop when flight stops.
        // Client-side worn-stack reads measured unreliable at this pin
        // (gate log: equipment ~3% of worn ticks, inventory scan never
        // matched, `on_ground` always false), so the flying inputs are
        // derived from observed motion and fed to the same pure rule:
        // the server thrusts only when every upstream gate holds, so
        // rising while jump is held, or a sustained bounded fall
        // (hover-slow band, 10 ticks), is observable `isFlying`.
        let spectator = player.game_mode(host) == Some(GameMode::Spectator);
        let pos = player.entity().position(host).unwrap_or([0.0, 0.0, 0.0]);
        let rising = store.prev_y.is_some_and(|prev| pos[1] > prev);
        let airborne = store.prev_y.is_some_and(|prev| pos[1] != prev);
        store.prev_y = Some(pos[1]);
        let vy = player.entity().velocity(host).map(|v| v[1]).unwrap_or(0.0);
        if airborne && vy < 0.0 && vy > -0.45 {
            store.hover_sustain = store.hover_sustain.saturating_add(1);
        } else {
            store.hover_sustain = 0;
        }
        let hovering = store.hover_sustain >= 10;
        let holding_up = jump && rising;
        // Upstream gates the loop on `ENABLE_JETPACK_SOUNDS`
        // (`JetpackClientHandler.java:47-48`); the exhaust below rides
        // the same flying edge, gated by `jetpackParticles` instead.
        let flying =
            engine_sound_wanted(spectator, true, true, true, hovering, airborne, holding_up);
        let wanted = cfg.jetpack_sounds && flying;
        let follow = [pos[0], pos[1] - 10.0, pos[2]];
        if wanted {
            let playing = store
                .engine_sound
                .is_some_and(|sound| sound.state(&*host) != Some(SoundState::Stopped));
            if playing {
                if let Some(sound) = store.engine_sound {
                    sound.set_position(host, follow);
                }
            } else {
                let play = SoundPlay::at(SOUND_ID, SoundSource::Players, follow).looping(0);
                store.engine_sound = host.play_local_sound(&play, 0);
            }
        } else if let Some(sound) = store.engine_sound.take() {
            sound.stop(host);
        }
        // Exhaust (`JetpackClientHandler.java:39-44`): one flame and one
        // smoke at each nozzle per flying tick, client-local like
        // upstream. Flame rides the pin's dedicated local flame spawn;
        // smoke rides the generic_add with upstream's −0.2 downward
        // velocity (no per-particle random jitter — stated subset).
        // The server-side send route measured as not delivering to the
        // integrated client at this pin (cumulative counts stayed 0
        // across runs 49555706787/49559685472 while thrusting).
        if let Some(keys) = KEYS.get() {
            let yaw = player
                .entity()
                .rotation(host)
                .map_or(0.0, |[yaw, _pitch]| f64::from(yaw));
            let crouching = player.entity().is_crouching(host).unwrap_or(false);
            for _ in 0..exhaust_count(flying && cfg.jetpack_particles) {
                for offset in nozzle_offsets(yaw, crouching) {
                    let at = [
                        pos[0] + offset[0],
                        pos[1] + 1.5 + offset[1],
                        pos[2] + offset[2],
                    ];
                    host.flame_particle(at, false);
                    host.add_particle(&ParticleOptions::simple(keys.smoke), at, [0.0, -0.2, 0.0]);
                }
            }
        }
    }

    /// The jetpack HUD (`HudHandler.java`): the worn jetpack's energy bar and
    /// its fuel/throttle/engine/hover lines at the `[HUD]` config position,
    /// slid by the animation. Values come from the shared snapshot - the
    /// server tick publishes the authoritative stack, the client read is
    /// refreshed here when this pin returns it.
    fn render_gui_post(&self, host: &dyn ClientHost, event: &mut RenderGuiPostEvent<'_>) {
        let cfg = {
            let mut guard = store();
            guard.get_or_insert_with(Store::default).client_config
        };
        if !cfg.hud_enabled {
            return;
        }
        // The client's own copy of the worn stack, when this pin lets us
        // read it (0.2.8 measured ~3% of worn ticks, so usually it does not).
        let direct = host.local_player().and_then(|player| {
            let living = host.living(player.entity())?;
            let stack = living.equipment(host, EquipmentSlot::Chest)?;
            is_jetpack(&*host, &stack).then(|| (player.uuid(), hud_view(&stack)))
        });
        let (view, progress) = {
            let mut guard = store();
            let store = guard.get_or_insert_with(Store::default);
            if let Some((uuid, view)) = direct {
                store.hud.insert(uuid, view);
            }
            let local = host.local_player().map(|player| player.uuid());
            let view = local.and_then(|uuid| store.hud.get(&uuid).copied());
            let shown = view.is_some_and(|view| view.hud);
            store.hud_anim = hud_animation_step(store.hud_anim, !shown, cfg.hud_animation_speed);
            (view, store.hud_anim)
        };
        let size = event.draw.size();
        let Some(view) = view else {
            return;
        };
        // Progress 1 is fully hidden (upstream returns before drawing).
        if !view.hud || progress >= 1.0 {
            return;
        }
        let Some(place) = hud_layout(
            size[0] as i32,
            size[1] as i32,
            cfg.hud_position,
            cfg.hud_offset_x,
            cfg.hud_offset_y,
            progress,
        ) else {
            return;
        };
        // The bar's frame from the carried texture. Upstream's blit names a
        // 256x256 texture over the real 128x128 file, so only half the art
        // was ever sampled; the port samples the actual art (left half is
        // the frame, right half the fill strip). Recorded as a fix.
        let _ = event
            .draw
            .sprite(HUD_SPRITE, [0.0, 0.0, 14.0, 78.0], place.bar, None);
        let height = hud_bar_height(view.energy, view.capacity);
        if height > 0.0 {
            let colour = item_bar(Some(view.energy), view.capacity)
                .map_or(0xFFFF_0000, |(_, rgb)| 0xFF00_0000 | rgb);
            event.draw.fill(
                [
                    place.bar[0],
                    place.bar[1] + place.bar[3] - height,
                    place.bar[2],
                    height,
                ],
                colour,
            );
        }
        let lines = [
            hud_fuel_text(view.energy),
            format!("T: {}%", (view.throttle * 100.0) as i32),
            format!("E: {}", if view.engine { "ON" } else { "OFF" }),
            format!("H: {}", if view.hover { "ON" } else { "OFF" }),
        ];
        let mut y = place.text_y;
        for (index, line) in lines.iter().enumerate() {
            let x = if place.side == HudSide::Left {
                place.text_x
            } else {
                place.text_x - event.draw.text_width(line)
            };
            event.draw.text(line, [x, y], 0xFF40_4040, false);
            if let Some(step) = HUD_TEXT_LINE_STEPS.get(index) {
                y += step;
            }
        }
    }

    /// A press of a registered keybind sends its command as the player's own
    /// chat, so the server runs it acting-player-scoped (`run_mod_command`).
    /// `input_key` fires for window and control-socket keys alike at this
    /// pin; the bound key is read back with `mod_key` (the player's saved
    /// binding or the declared default), as utilityvest does.
    fn input_key(&self, host: &mut dyn ClientHost, event: &mut InputKeyEvent<'_>) {
        if event.action != KeyAction::Press {
            return;
        }
        let bound = |id: &str| host.mod_key("ironjetpacks", id).map(|(key, _mods)| key);
        let layout = event.layout_key;
        if key_presses(bound(HOVER_KEY).as_deref(), event.key, layout, true) {
            let _ = host.send_chat("/ironjetpacks hover");
        } else if key_presses(bound(THROTTLE_UP_KEY).as_deref(), event.key, layout, true) {
            let _ = host.send_chat("/ironjetpacks throttle up");
        } else if key_presses(bound(THROTTLE_DOWN_KEY).as_deref(), event.key, layout, true) {
            let _ = host.send_chat("/ironjetpacks throttle down");
        } else if key_presses(bound(HUD_KEY).as_deref(), event.key, layout, true) {
            let _ = host.send_chat("/ironjetpacks hud");
        }
    }

    fn player_input(&self, _host: &mut dyn ServerHost, event: &mut PlayerInputEvent<'_>) {
        let flags = input_from_flags(event.flags);
        let mut guard = store();
        guard
            .get_or_insert_with(Store::default)
            .guest_input
            .insert(event.player, flags);
    }

    /// A crafting take: when it upgrades a jetpack whose centre stack
    /// carried fuel/engine/hover/throttle, land that state on the
    /// upgraded stack (see `on_item_crafted`).
    fn item_crafted(&self, host: &mut dyn ServerHost, event: &mut ItemCraftedEvent<'_>) {
        on_item_crafted(host, event);
    }

    fn player_tick_post(&self, host: HostSide, event: &mut PlayerTickPostEvent) {
        if let HostSide::Server(host) = host {
            publish_hud(host, event.player);
            apply_pending(host, event.player);
            fly(host, event.player);
        }
    }

    fn register_commands(&self, _host: &mut dyn ServerHost, event: &mut RegisterCommandsEvent<'_>) {
        event.commands.push(Command::op("ironjetpacks fuel", 2));
        event
            .commands
            .push(Command::op("ironjetpacks fuel <amount:integer>", 2));
        event.commands.push(Command::new("ironjetpacks engine"));
        // Literal on/off forms like hover's: the game's boolean parser takes
        // only true/false, so `engine on` was refused by the tree before the
        // mod saw it (measured in game, run 50448077643). The boolean
        // argument stays for compatibility under its own name: same-named
        // children merge in the session's command tree, so it cannot be
        // called `on` beside the literal.
        event.commands.push(Command::new("ironjetpacks engine on"));
        event.commands.push(Command::new("ironjetpacks engine off"));
        event
            .commands
            .push(Command::new("ironjetpacks engine <value:boolean>"));
        event.commands.push(Command::new("ironjetpacks hover"));
        // Literal on/off subcommands, not a boolean argument: the game's
        // boolean parser takes true/false, so `hover off` was refused by
        // the tree before our parser ever saw it (measured in game).
        event.commands.push(Command::new("ironjetpacks hover on"));
        event.commands.push(Command::new("ironjetpacks hover off"));
        event.commands.push(Command::new("ironjetpacks throttle"));
        event
            .commands
            .push(Command::new("ironjetpacks throttle up"));
        event
            .commands
            .push(Command::new("ironjetpacks throttle down"));
        event.commands.push(Command::new("ironjetpacks tier"));
        event
            .commands
            .push(Command::op("ironjetpacks tier <name:word>", 2));
        event.commands.push(Command::new("ironjetpacks hud"));
        // Literal forms for the same reason as hover: the boolean parser
        // takes true/false, so `hud off` would be refused by the tree.
        event.commands.push(Command::new("ironjetpacks hud on"));
        event.commands.push(Command::new("ironjetpacks hud off"));
        event.commands.push(Command::new("ironjetpacks config"));
    }

    fn run_mod_command(
        &self,
        host: &mut dyn ServerHost,
        event: &mut RunModCommandEvent<'_>,
    ) -> Flow {
        let action = parse(&command_line(event.command));
        if action == Action::Unknown {
            return Flow::Continue;
        }
        perform(host, event.source, action);
        Flow::Cancel
    }
}

pub mod runtime;
