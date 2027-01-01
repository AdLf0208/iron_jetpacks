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
    CommandSource, Component, ComponentTypesEvent, Compound, ConfigPath, ServerAboutToStartEvent, DataLoadContext, EnergyHandler,
    EquipmentSlot, Flow, GameMode, Hooks, HostSide, ITEM_ENERGY, Identifier, InputKeyEvent,
    ItemBarEvent, ItemPart, ItemPlace, ItemStack, KeyAction, KeyRegistration,
    ModifyDefaultComponentsEvent, PlayerInputEvent, PlayerRef, PlayerTickPostEvent,
    RegisterCommandsEvent, Registrar, RegistrationContext, RunModCommandEvent, ServerHost, Tag,
    Text, Transaction,
};
use runtime::{
    Action, Flags, IRON, Input, State, Tier, clamp_fuel, input_from_flags, item_bar, key_presses,
    parse, resolve_tier, set_hover, step, throttle_down, throttle_up, tier_by_id, toggle_hover,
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
const ENGINE_KEY: &str = "engine";
const ENGINE_KEY_DEFAULT: &str = "key.keyboard.v";
const HOVER_KEY: &str = "hover";
const HOVER_KEY_DEFAULT: &str = "key.keyboard.h";
const THROTTLE_UP_KEY: &str = "increment_throttle";
const THROTTLE_UP_DEFAULT: &str = "key.keyboard.period";
const THROTTLE_DOWN_KEY: &str = "decrement_throttle";
const THROTTLE_DOWN_DEFAULT: &str = "key.keyboard.comma";
/// Where the item's energy lives, as the retired bundle's item-energy buffer kept it.
const CUSTOM_DATA: &str = "minecraft:custom_data";
const ENERGY_KEY: &str = "horizon_energy";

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
}

static STORE: Mutex<Option<Store>> = Mutex::new(None);

fn store() -> MutexGuard<'static, Option<Store>> {
    STORE.lock().expect("ironjetpacks store lock poisoned")
}

/// Where upstream keeps one file per tier, in the game's `config/`.
const TIER_FOLDER: &str = "ironjetpacks/jetpacks";

/// Reads upstream's tier files. A folder that isn't there changes nothing; a file that can't be
/// read is left out, with a line in the log.
fn load_tiers(host: &dyn mod_api::Host) {
    let files = host.config_files();
    let Ok(folder) = ConfigPath::new(TIER_FOLDER) else {
        return;
    };
    let mut tiers = Vec::new();
    // Far more than anybody has; upstream ships 14.
    for entry in files.list(&folder, None, 100).unwrap_or_default() {
        if !entry.name.ends_with(".json") {
            continue;
        }
        let parsed = ConfigPath::new(&format!("{TIER_FOLDER}/{}", entry.name))
            .and_then(|path| files.read(&path))
            .ok()
            .and_then(|bytes| mod_api::serde_json::from_slice::<mod_api::serde_json::Value>(&bytes).ok());
        let tier = parsed.as_ref().and_then(|tier| {
            runtime::configured_tier(
                tier.get("name")?.as_str()?,
                tier.get("creative").and_then(|v| v.as_bool()).unwrap_or(false),
                |key| tier.get(key)?.as_f64(),
            )
        });
        match tier {
            Some(tier) => tiers.push(tier),
            None => eprintln!("[ironjetpacks] {TIER_FOLDER}/{} is not a jetpack tier", entry.name),
        }
    }
    runtime::configure(tiers);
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

/// The stack's throttle; upstream's default is 1.0.
fn throttle_of(stack: &ItemStack) -> f64 {
    stack
        .get(&Throttle)
        .filter(|value: &f64| value.is_finite())
        .unwrap_or(1.0)
}

/// Whether the stack is this port's jetpack item.
fn is_jetpack(host: &dyn ServerHost, stack: &ItemStack) -> bool {
    Identifier::parse_namespaced(ITEM).and_then(|id| host.item_key(&id)) == Some(stack.item())
}

fn with_engine(stack: &mut ItemStack, on: bool) {
    let _ = stack.set(&Engine, on);
}

fn with_hover(stack: &mut ItemStack, on: bool) {
    let _ = stack.set(&Hover, on);
}

fn with_throttle(stack: &mut ItemStack, throttle: f64) {
    let _ = stack.set(&Throttle, throttle);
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
    let stepped = step(&tier, before, input_for(&*host, player), velocity[1]);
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
    let Some((living, stack)) = worn(host, player) else {
        feedback(
            host,
            "Iron Jetpacks: wear the jetpack in the chest slot".to_owned(),
        );
        return;
    };
    match action {
        Action::Unknown => {}
        Action::Bad => feedback(
            host,
            "Usage: /ironjetpacks fuel [amount] | /ironjetpacks engine [on|off] | /ironjetpacks hover [on|off] | /ironjetpacks throttle [up|down] | /ironjetpacks tier [name]"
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
        r.item_part(jetpack, JetpackBar);
        // Upstream's keybinds (`KeybindHandler`): hover toggle and the two
        // throttle steps. A press sends the matching command as the player's
        // own chat (see `input_key`), the route utilityvest proved at this
        // pin; the labels are the carried lang keys.
        r.register_key_mapping(
            KeyRegistration::new(ENGINE_KEY, ENGINE_KEY_DEFAULT)
                .label("keybind.ironjetpacks.engine"),
        );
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

    /// The tiers of this game before its world opens.
    fn server_about_to_start(
        &self,
        host: &mut dyn ServerHost,
        _event: &mut ServerAboutToStartEvent,
    ) {
        load_tiers(&*host);
    }

    fn component_types(&self, _cx: &RegistrationContext, event: &mut ComponentTypesEvent<'_>) {
        event.types.push(ENGINE.to_owned());
        event.types.push(HOVER.to_owned());
        event.types.push(THROTTLE.to_owned());
        event.types.push(JETPACK_ID.to_owned());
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
        store.jump_held.insert(player.uuid(), jump);
        store.sneak_held.insert(player.uuid(), sneak);
        store.forward_held.insert(player.uuid(), forward);
        store.back_held.insert(player.uuid(), back);
        store.left_held.insert(player.uuid(), left);
        store.right_held.insert(player.uuid(), right);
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
        if key_presses(bound(ENGINE_KEY).as_deref(), event.key, layout, true) {
            let _ = host.send_chat("/ironjetpacks engine");
        } else if key_presses(bound(HOVER_KEY).as_deref(), event.key, layout, true) {
            let _ = host.send_chat("/ironjetpacks hover");
        } else if key_presses(bound(THROTTLE_UP_KEY).as_deref(), event.key, layout, true) {
            let _ = host.send_chat("/ironjetpacks throttle up");
        } else if key_presses(bound(THROTTLE_DOWN_KEY).as_deref(), event.key, layout, true) {
            let _ = host.send_chat("/ironjetpacks throttle down");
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

    fn player_tick_post(&self, host: HostSide, event: &mut PlayerTickPostEvent) {
        if let HostSide::Server(host) = host {
            fly(host, event.player);
        }
    }

    fn register_commands(&self, _host: &mut dyn ServerHost, event: &mut RegisterCommandsEvent<'_>) {
        event.commands.push(Command::op("ironjetpacks fuel", 2));
        event
            .commands
            .push(Command::op("ironjetpacks fuel <amount:integer>", 2));
        event.commands.push(Command::new("ironjetpacks engine"));
        event
            .commands
            .push(Command::new("ironjetpacks engine <on:boolean>"));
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
